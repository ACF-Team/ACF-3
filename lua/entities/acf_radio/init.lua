AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF             = ACF
local Classes         = ACF.Classes
local Contraption     = ACF.Contraption
local Damage          = ACF.Damage
local Radios          = {}
local MaxDistance     = ACF.LinkDistance * ACF.LinkDistance
local DefaultType     = "ACF.Components.Radio.Gen0"
local CalloutLife     = ENT.CalloutLife
local CalloutCooldown = { [0] = 5, 1, 1 } -- Seconds between callouts, by generation
local MaxCallouts     = 4 -- Per radio
local CalloutCount    = 0
local Kinds           = { Friendly = 0, Callout = 1, Contraption = 2, Missile = 3, Player = 4 }
local MaxMarkers      = 48 -- Closest entries drawn on a HUD
local ListOutputs     = { IDs = "ID", Types = "Type", Positions = "Position", Velocities = "Velocity", Senders = "Sender", Ages = "Age" } -- Wire output -> the entry field it lists

util.AddNetworkString("ACF_Radio_Picture")

--===============================================================================================--
-- Local Funcs and Vars
--===============================================================================================--

local function IsOn(Radio)
	return Radio.Active and ACF.IsOperational(Radio)
end

-- Each player's own list of who receives what their radios know, apart from prop protection
local Friends = ACF.DatalinkFriends or {} -- Player -> SteamID64 or bot name -> true
ACF.DatalinkFriends = Friends

util.AddNetworkString("ACF_Datalink_Friends")

net.Receive("ACF_Datalink_Friends", function(_, Player)
	local List = {}

	for _ = 1, net.ReadUInt(8) do
		List[net.ReadString()] = true
	end

	Friends[Player] = List
end)

hook.Add("PlayerDisconnected", "ACF Datalink Friends", function(Player) Friends[Player] = nil end)

-- Tells the sharing panel that a gamemode has a say, checked now and then as it may add its hook at any time
timer.Create("ACF Datalink Override", 5, 0, function()
	local Hooks = hook.GetTable().ACF_PreShareDatalink

	SetGlobalBool("ACF_DatalinkOverridden", (Hooks and next(Hooks) or GAMEMODE.ACF_PreShareDatalink) ~= nil)
end)

--- Gamemodes decide IFF with hook ACF_PreShareDatalink(Sender, Receiver, From, To): true shares, false doesn't, nil leaves it to Sender's list
--- @return boolean # Whether To's owner receives what From knows: by default their own radios, and those of players who listed them
local function CanShare(From, To)
	local Sender, Receiver = From:CPPIGetOwner(), To:CPPIGetOwner()

	if not (IsValid(Sender) and IsValid(Receiver)) then return Sender == Receiver end

	local Override = hook.Run("ACF_PreShareDatalink", Sender, Receiver, From, To)

	if Override ~= nil then return Override == true end
	if Sender == Receiver then return true end

	local List = Friends[Sender]

	return List ~= nil and List[Receiver:IsBot() and "BOT " .. Receiver:Nick() or Receiver:SteamID64()] == true
end

local function CanHear(Radio, Other)
	return Other ~= Radio and IsOn(Other) and CanShare(Other, Radio)
end

--- @return Vector # A random horizontal offset no longer than Radius
local function Scatter(Radius)
	if Radius == 0 then return Vector() end

	local Angle, Length = math.Rand(0, math.pi * 2), math.sqrt(math.random()) * Radius

	return Vector(math.cos(Angle) * Length, math.sin(Angle) * Length, 0)
end

--- @return string # The name of the radio's owner
local function GetSender(Radio)
	local Owner = Radio:CPPIGetOwner()

	return IsValid(Owner) and Owner:GetName() or "Unknown"
end

--- Adds From's callouts, each off by up to Error
local function AddCallouts(From, Error, Add)
	local Sender = GetSender(From)
	local Now    = CurTime()

	for _, Callout in ipairs(From.Callouts) do
		local Age = Now - Callout.Time

		if Age <= CalloutLife then
			Add({ ID = Callout.ID, Type = "Callout", Position = Callout.Position + Callout.Offset * Error, Velocity = Vector(), Error = Error, Sender = Sender, Age = Age })
		end
	end
end

-- Adds Other's callouts and its own position
local function ReceiveMessages(Radio, Other, Known, Add)
	local Generation = math.min(Radio.Generation, Other.Generation)
	local Error      = math.max(Radio.Error, Other.Error)
	local Sender     = GetSender(Other)

	AddCallouts(Other, Error, Add)

	local Key = Other:CFW_GetContraption() or Other

	if Known[Key] then return end

	Known[Key] = true

	local Report = Other.Report

	if not Report then return end -- Just spawned

	local Velocity = Generation >= 2 and Report.Velocity or Vector()

	Add({ ID = ACF.RadarHelpers.GetTargetIndex(Other), Type = "Friendly", Position = Report.Position + Report.Offset * Error, Velocity = Velocity, Error = Error, Sender = Sender, Age = 0 })
end

--- @return table # What the radio's linked sensors see right now
local function GetTracks(Radio)
	local Tracks  = {}
	local Sensors = Radio:ACF_GetUserVar("Sensors")

	for Sensor in pairs(Sensors) do
		if not IsValid(Sensor) then Sensors[Sensor] = nil continue end

		for Target, Data in pairs(Sensor.GetTargets and Sensor:GetTargets() or Sensor.Targets) do
			if not IsValid(Target) then continue end

			local Seer = IsValid(Data.Sensor) and Data.Sensor or Sensor

			Tracks[#Tracks + 1] = { Key = Target:CFW_GetContraption() or Target, ID = Data.Index, Type = Data.Type, Position = Vector(Data.Position), Velocity = Vector(Data.Velocity), Offset = Scatter(1), IRST = Seer:GetClass() == "acf_irst" }
		end
	end

	return Tracks
end

-- Adds what Other's linked sensors saw at its last update, both radios being generation 1 or newer
local function ReceiveTracks(Radio, Other, Known, Add)
	local Generation = math.min(Radio.Generation, Other.Generation)

	if Generation < 1 or not Other.Report then return end

	local Error  = math.max(Radio.Error, Other.Error)
	local Sender = GetSender(Other)

	for _, Track in ipairs(Other.Report.Tracks) do
		if Known[Track.Key] then continue end

		local Velocity = Generation >= 2 and Track.Velocity or Vector()

		Add({ ID = Track.ID, Type = Track.Type, Position = Track.Position + Track.Offset * Error, Velocity = Velocity, Error = Error, Sender = Sender, Age = 0, IRST = Track.IRST })
	end
end

local function SendPicture(Radio, List)
	local Seat   = Radio:ACF_GetUserVar("Seat")
	local Viewer = IsValid(Seat) and Seat:GetDriver()

	if not IsValid(Viewer) then return end -- Only whoever sits in the linked seat sees it

	local Count = math.min(#List, MaxMarkers)

	net.Start("ACF_Radio_Picture", Radio.Interval < 1) -- Fast pictures may drop one, the next is right behind
	net.WriteUInt(Radio.Generation, 2)
	net.WriteFloat(Radio.Interval)
	net.WriteUInt(Count, 6)

	for Index = 1, Count do
		local Entry = List[Index]

		net.WriteInt(Entry.ID, 32)
		net.WriteUInt(Kinds[Entry.Type] or Kinds.Contraption, 3)
		net.WriteBool(Entry.IRST or false)

		-- Floats, as net.WriteVector can't reach past 16384 units
		for _, Vec in ipairs({ Entry.Position, Entry.Velocity }) do
			net.WriteFloat(Vec.x)
			net.WriteFloat(Vec.y)
			net.WriteFloat(Vec.z)
		end

		net.WriteUInt(Entry.Error, 12)
		net.WriteFloat(Entry.Age)
		net.WriteString(Entry.Sender)
	end

	net.Send(Viewer)
end

local function Publish(Radio)
	local List, Added, Heard = {}, {}, {}
	local Known  = { [Radio:CFW_GetContraption() or Radio] = true } -- Own and friendly contraptions, which aren't listed as tracks
	local Origin = Radio:GetPos()

	-- What other radios hear of this one and its sensors, refreshed at its own rate
	Radio.Report = { Position = Origin, Velocity = Contraption.GetAncestor(Radio):GetVelocity(), Offset = Scatter(1), Tracks = GetTracks(Radio) }

	local function Add(Entry)
		if Added[Entry.ID] then return end

		Added[Entry.ID] = true
		Entry.Distance  = Origin:DistToSqr(Entry.Position)
		List[#List + 1] = Entry
	end

	if IsOn(Radio) then
		AddCallouts(Radio, 0, Add) -- Its own, which it knows exactly

		for Other in pairs(Radios) do
			if CanHear(Radio, Other) then Heard[#Heard + 1] = Other end
		end
	end

	-- Every friendly is known before any tracks are read
	for _, Other in ipairs(Heard) do ReceiveMessages(Radio, Other, Known, Add) end
	for _, Other in ipairs(Heard) do ReceiveTracks(Radio, Other, Known, Add) end

	table.sort(List, function(A, B) return A.Distance < B.Distance end)

	local Nearest

	for _, Entry in ipairs(List) do
		if Entry.Type ~= "Friendly" then Nearest = Entry.Position break end
	end

	WireLib.TriggerOutput(Radio, "TargetCount", #List)
	WireLib.TriggerOutput(Radio, "NearestTarget", Nearest or Vector())

	for Output, Key in pairs(ListOutputs) do
		local Values = {}

		for Index, Entry in ipairs(List) do Values[Index] = Entry[Key] end

		WireLib.TriggerOutput(Radio, Output, Values)
	end

	SendPicture(Radio, List)

	if Radio.TargetCount == #List then return end

	Radio.TargetCount = #List
	Radio:UpdateOverlay()
end

-- Calls out Position, or else CalloutPos or what the owner aims at
local function SendCallout(Radio, Position)
	if not IsOn(Radio) or CurTime() < Radio.NextCallout then return end

	Position = Position or Radio.CalloutPos

	if Position:IsZero() then
		local Owner = Radio:CPPIGetOwner()

		Position = IsValid(Owner) and Owner:GetEyeTrace().HitPos or Radio:GetPos()
	end

	Radio.NextCallout = CurTime() + CalloutCooldown[Radio.Generation]
	CalloutCount      = CalloutCount + 1

	table.insert(Radio.Callouts, { ID = -CalloutCount, Position = Vector(Position), Offset = Scatter(1), Time = CurTime() })

	if #Radio.Callouts > MaxCallouts then table.remove(Radio.Callouts, 1) end

	Radio:NextThink(CurTime()) -- Shows the sender its callout right away
end

ENT.SendCallout = SendCallout

ACF.AddInputAction("acf_radio", "Active", function(Entity, Value)
	Entity.Active = tobool(Value)
	Entity:UpdateOverlay()
end)

ACF.AddInputAction("acf_radio", "SendCallout", function(Entity, Value)
	local Send = tobool(Value)

	if Send and not Entity.InputCallout then SendCallout(Entity) end

	Entity.InputCallout = Send
end)

ACF.AddInputAction("acf_radio", "CalloutPos", function(Entity, Value)
	Entity.CalloutPos = Value
end)

--===============================================================================================--
-- Linking
--===============================================================================================--

local function CheckLinkDistance(Radio, Target)
	if Radio:GetPos():DistToSqr(Target:GetPos()) <= MaxDistance then return true end

	return false, "The radio is too far from this entity."
end

ACF.RegisterClassLink("acf_radio", "prop_vehicle_prisoner_pod", function(Radio, Seat)
	if IsValid(Radio:ACF_GetUserVar("Seat")) then return false, "This radio is already linked to a seat." end

	local Near, Reason = CheckLinkDistance(Radio, Seat)
	if not Near then return false, Reason end

	Radio:ACF_SetUserVar("Seat", Seat)

	return true, "Seat linked successfully!"
end)

ACF.RegisterClassUnlink("acf_radio", "prop_vehicle_prisoner_pod", function(Radio, Seat)
	if Radio:ACF_GetUserVar("Seat") ~= Seat then return false, "This radio is not linked to this seat." end

	Radio:ACF_SetUserVar("Seat", nil)

	return true, "Seat unlinked successfully!"
end)

ACF.RegisterClassLinkCheck("acf_radio", "prop_vehicle_prisoner_pod", CheckLinkDistance)

-- A baseplate's own seat is hidden inside it, so linking the baseplate links that seat
for _, Method in ipairs({ "Link", "Unlink" }) do
	ACF["RegisterClass" .. Method]("acf_radio", "acf_baseplate", function(Radio, Baseplate)
		local Seat = Baseplate:ACF_GetUserVar("Seat")

		if not IsValid(Seat) then return false, "This baseplate has no seat." end

		return Radio[Method](Radio, Seat)
	end)
end

for _, Class in ipairs({ "acf_radar", "acf_irst", "acf_sensorsync" }) do
	ACF.RegisterClassLink("acf_radio", Class, function(Radio, Sensor)
		local Sensors = Radio:ACF_GetUserVar("Sensors")

		if Radio.Generation < 1 then return false, "Only generation 1 and newer radios share sensor targets." end
		if Sensors[Sensor] then return false, "This sensor is already linked to this radio." end

		local Near, Reason = CheckLinkDistance(Radio, Sensor)
		if not Near then return false, Reason end

		Sensors[Sensor] = true
		Radio:UpdateOverlay()

		return true, "Sensor linked successfully!"
	end)

	ACF.RegisterClassUnlink("acf_radio", Class, function(Radio, Sensor)
		local Sensors = Radio:ACF_GetUserVar("Sensors")

		if not Sensors[Sensor] then return false, "This sensor is not linked to this radio." end

		Sensors[Sensor] = nil
		Radio:UpdateOverlay()

		return true, "Sensor unlinked successfully!"
	end)

	ACF.RegisterClassLinkCheck("acf_radio", Class, CheckLinkDistance)
end

ACF.RegisterLinkSource("acf_radio", "Sensors", nil, true)

--===============================================================================================--
-- Spawning and Updating
--===============================================================================================--

do -- Spawning
	function ENT:ACF_PreSpawn(_, _, _, Data)
		self.ACF = {}

		local Radio = Data and Data.Radio
		local Class = Classes.GetTypeByName(Radio and Radio.Type or DefaultType) or Classes.GetTypeByName(DefaultType)

		Contraption.SetModel(self, Class.Model)
	end

	function ENT:ACF_OnSpawn()
		self.Active       = false
		self.InputCallout = false
		self.CalloutPos   = Vector()
		self.NextCallout  = 0
		self.Callouts     = {}
		self.TargetCount  = 0

		Radios[self] = true
	end

	function ENT:ACF_PostSpawn()
		self:TriggerInput("Active", 1)
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		local Radio = self:ACF_GetUserVar("Radio")

		Contraption.SetModel(self, Radio.Model)

		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name        = Radio.Name
		self.ShortName   = Radio.Name
		self.EntType     = "Radio"
		self.Generation  = Radio.Generation
		self.Interval    = Radio.Interval
		self.Error       = Radio.Error
		self.BaseCost    = Radio.Cost

		self:ACF_SetEntityName("ACF " .. self.Name)
		Contraption.SetMass(self, Radio.Mass)
	end
end

--===============================================================================================--
-- Meta Funcs
--===============================================================================================--

function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	return Damage.doPropDamage(self, DmgResult, DmgInfo)
end

function ENT:GetCost()
	return self.BaseCost or 0
end

function ENT:Think()
	Publish(self)
	self:NextThink(CurTime() + self.Interval)

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	if self.Active then
		State:AddSuccess("Active")
	else
		State:AddWarning("Idle")
	end

	State:AddNumber("Entries", self.TargetCount)

	if self.Generation >= 1 then
		State:AddNumber("Linked sensors", table.Count(self:ACF_GetUserVar("Sensors")))
	end
end

function ENT:OnRemove()
	Radios[self] = nil
end
