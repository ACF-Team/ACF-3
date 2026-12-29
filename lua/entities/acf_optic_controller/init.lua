AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Contraption = ACF.Contraption
local ClampToCone = ACF.ClampToCone
local Heat        = ACF.Heat
local Modes       = ACF.Optics.Modes
local Class       = ACF.Classes.GetTypeByName("ACF.Components.OpticController")
local MaxDistance = ACF.LinkDistance * ACF.LinkDistance
local ThinkDelay  = 0.25
local MaxRange    = ACF.MaxTraceLength
local Forward     = Vector(1, 0, 0)
local Cameras     = {} -- Controllers with their Active input on, aimed every tick
local Watched     = {} -- Player -> controller -> when they stop counting as watching its feed

util.AddNetworkString("ACF_Optic_Aim")
util.AddNetworkString("ACF_Optic_Input")
util.AddNetworkString("ACF_Optic_Filter")
util.AddNetworkString("ACF_Optic_Watch")

--===============================================================================================--
-- Local Funcs and Vars
--===============================================================================================--

local function SetMode(Entity, Mode)
	if Entity.Mode == Mode then return end

	Entity.Mode = Mode
	Entity:SetNW2Int("ACF_OpticMode", Mode)
	WireLib.TriggerOutput(Entity, "Mode", Mode)
	Entity:UpdateOverlay()
end

-- Thermal takes precedence over night vision when both inputs are on
local function UpdateMode(Entity)
	if not ACF.IsOperational(Entity) then return SetMode(Entity, Modes.Off) end
	if not Entity.Active or not Entity.Optic then return SetMode(Entity, Modes.Off) end -- Neither works while inactive or without an optic

	SetMode(Entity, Entity.FLIR and Modes.Thermal or Entity.NVG and Modes.NightVision or Modes.Off)
end

local function UpdateCamera(Entity)
	Cameras[Entity] = Entity.Active and ACF.IsOperational(Entity) or nil
end

-- Damage never calls Enable or Disable, so breaking and repairing are picked up here
local function OnConditionChanged(Entity)
	if Entity:GetClass() ~= "acf_optic_controller" then return end

	UpdateMode(Entity)
	UpdateCamera(Entity)
end

hook.Add("ACF_OnEntityDestroyed", "ACF Optic Controller", OnConditionChanged)
hook.Add("ACF_OnEntityRestored", "ACF Optic Controller", OnConditionChanged)

local function SetFOV(Entity, FOV)
	if Entity.FOV == FOV then return end

	Entity.FOV = FOV
	Entity:SetNW2Float("ACF_OpticViewFOV", FOV) -- Read by the clients rendering its feed
	WireLib.TriggerOutput(Entity, "FOV", FOV)
end

-- The FOV input overrides the viewer's zoom while non-zero, both within the optic's zoom range
local function UpdateFOV(Entity)
	local Optic = Entity.Optic

	if not Optic then return end

	local Forced = Entity.InputFOV ~= 0 and math.Clamp(Entity.InputFOV, Optic.ZoomMin, Optic.ZoomMax) or 0

	Entity:SetNW2Float("ACF_OpticFOV", Forced)
	SetFOV(Entity, Forced ~= 0 and Forced or math.Clamp(Entity.ViewerFOV or Optic.ZoomMax, Optic.ZoomMin, Optic.ZoomMax))
end

-- Traces pass through the Filter input's entities, or the optic's contraption while it is empty, as the AIO's do
local function UpdateFilter(Entity)
	local Optic       = Entity.Optic
	local Contraption = Optic and Optic:CFW_GetContraption()

	Entity.Filter       = Entity.InputFilter or Contraption and table.GetKeys(Contraption.ents) or { Optic }
	Entity.FilterViewer = nil -- Sent again to whoever looks through it
end

local function IsWorking(Optic)
	return IsValid(Optic) and ACF.IsOperational(Optic)
end

-- The linked optics in priority order, the lowest first, ties broken by spawn order
local function SortOptics(Entity)
	local Order = {}

	for Optic in pairs(Entity:ACF_GetUserVar("Optics")) do
		if IsValid(Optic) then Order[#Order + 1] = Optic end
	end

	table.sort(Order, function(A, B)
		if A.Priority ~= B.Priority then return A.Priority < B.Priority end

		return A:EntIndex() < B:EntIndex()
	end)

	Entity.Order = Order
end

--- @return entity|nil # The next working optic in priority order after From, wrapping around, or the first without From
--- @return boolean|nil # Whether it wrapped around past the last one
local function NextOptic(Entity, From)
	local Order = Entity.Order
	local Count = #Order
	local Start = 0

	for Index = 1, Count do
		if Order[Index] == From then Start = Index break end
	end

	for Step = 1, Count do
		local Index = (Start + Step - 1) % Count + 1

		if IsWorking(Order[Index]) then return Order[Index], Index <= Start end
	end
end

local function SetOptic(Entity, Optic)
	local Last = Entity.Optic

	-- Whether stepping on would wrap around, read by a linked AIO's client to leave the optics after the last one
	local _, Wrapped = NextOptic(Entity, Optic)

	Entity:SetNW2Bool("ACF_OpticLast", Wrapped ~= false)

	if Last == Optic then return end

	Entity.Optic = Optic
	UpdateFilter(Entity)
	Entity:SetNW2Entity("ACF_OpticCurrent", Optic or NULL)
	WireLib.TriggerOutput(Entity, "Optic", Optic or NULL)
	UpdateFOV(Entity)
	UpdateMode(Entity)
	Entity:UpdateOverlay()

	if IsValid(Last) then Last:UpdateOverlay() end
	if Optic then Optic:UpdateOverlay() end
end

-- Falls back to the next working optic once the one in use breaks or goes
local function CheckOptic(Entity)
	SetOptic(Entity, IsWorking(Entity.Optic) and Entity.Optic or (NextOptic(Entity, Entity.Optic)))
end

-- The most recent of the Active input or an AIO switching its camera onto or off the optics decides whether it is active
local function SetActive(Entity, Active, ByAIO)
	Entity.Active = Active
	Entity.ByAIO  = ByAIO

	-- Each activation starts on the working optic with the lowest priority, its contraption as it is now filtered
	if Active then SetOptic(Entity, NextOptic(Entity)) UpdateFilter(Entity) end

	-- Tells the viewer's client that the input just took the camera
	if Active and not ByAIO then Entity:SetNW2Float("ACF_OpticActiveTime", CurTime()) end

	UpdateMode(Entity)
	UpdateCamera(Entity)
	Entity:UpdateOverlay()
end

local function SetSeat(Entity, Seat)
	Entity:ACF_SetUserVar("Seat", Seat)
	Entity:UpdateOverlay()
end

local function SetLinked(Controller, Optic, Linked)
	Controller:ACF_GetUserVar("Optics")[Optic] = Linked or nil
	Optic.Controller = Linked and Controller or nil
	SortOptics(Controller)
	CheckOptic(Controller)
	Controller:UpdateOverlay()
	Optic:UpdateOverlay()
end

-- Watched by the link system, which unlinks and warns the owner once out of range
for Class, Name in pairs({ prop_vehicle_prisoner_pod = "seat", acf_optic = "optic" }) do
	ACF.RegisterClassLinkCheck("acf_optic_controller", Class, function(Controller, Target)
		if Controller:GetPos():DistToSqr(Target:GetPos()) <= MaxDistance then return true end

		return false, "The optic controller is too far from this " .. Name .. "."
	end)
end

ACF.RegisterClassLink("acf_optic_controller", "prop_vehicle_prisoner_pod", function(Controller, Seat)
	local Linked = Controller:ACF_GetUserVar("Seat")

	if Linked == Seat then return false, "This optic controller is already linked to this seat." end
	if IsValid(Linked) then return false, "This optic controller is already linked to another seat." end
	if Controller:GetPos():DistToSqr(Seat:GetPos()) > MaxDistance then return false, "The optic controller is too far from this seat." end

	SetSeat(Controller, Seat)

	return true, "Seat linked successfully!"
end)

ACF.RegisterClassUnlink("acf_optic_controller", "prop_vehicle_prisoner_pod", function(Controller, Seat)
	if Controller:ACF_GetUserVar("Seat") ~= Seat then return false, "This optic controller is not linked to this seat." end

	SetSeat(Controller, nil)

	return true, "Seat unlinked successfully!"
end)

ACF.RegisterClassLink("acf_optic_controller", "acf_optic", function(Controller, Optic)
	if Controller:ACF_GetUserVar("Optics")[Optic] then return false, "This optic controller is already linked to this optic." end
	if IsValid(Optic.Controller) then return false, "This optic is already linked to another optic controller." end
	if Controller:GetPos():DistToSqr(Optic:GetPos()) > MaxDistance then return false, "The optic controller is too far from this optic." end

	SetLinked(Controller, Optic, true)

	return true, "Optic linked successfully!"
end)

ACF.RegisterClassUnlink("acf_optic_controller", "acf_optic", function(Controller, Optic)
	if not Controller:ACF_GetUserVar("Optics")[Optic] then return false, "This optic controller is not linked to this optic." end

	SetLinked(Controller, Optic, false)

	return true, "Optic unlinked successfully!"
end)

ACF.RegisterLinkSource("acf_optic_controller", "Optics", nil, true)

ACF.AddInputAction("acf_optic_controller", "Active", function(Entity, Value)
	local Active = tobool(Value)

	if Entity.InputActive == Active then return end -- Only a change counts as the most recent input

	Entity.InputActive = Active
	SetActive(Entity, Active, false)
end)

-- While on, Active doesn't take anyone's camera, for watching the optic on screens or from chips
ACF.AddInputAction("acf_optic_controller", "Remote", function(Entity, Value)
	Entity.Remote = tobool(Value)
end)

ACF.AddInputAction("acf_optic_controller", "Cycle", function(Entity, Value)
	local Cycle = tobool(Value)

	if Entity.InputCycle == Cycle then return end

	Entity.InputCycle = Cycle

	if Cycle then Entity:CycleOptic() end
end)

ACF.AddInputAction("acf_optic_controller", "PointTrack", function(Entity, Value)
	Entity.PointTrack = tobool(Value)
	Entity:SetNW2Bool("ACF_OpticPointTrack", Entity.PointTrack) -- Read by the viewer's client, which does the tracking
end)

ACF.AddInputAction("acf_optic_controller", "FLIR", function(Entity, Value)
	Entity.FLIR = tobool(Value)
	UpdateMode(Entity)
end)

ACF.AddInputAction("acf_optic_controller", "NVG", function(Entity, Value)
	Entity.NVG = tobool(Value)
	UpdateMode(Entity)
end)

ACF.AddInputAction("acf_optic_controller", "Angle", function(Entity, Value)
	Entity.InputAngle = Value
end)

ACF.AddInputAction("acf_optic_controller", "HitPos", function(Entity, Value)
	Entity.InputHitPos = Value
	Entity:SetNW2Vector("ACF_OpticHitPos", Value) -- The viewer's client aims at the point from the optic as it draws it, instead of the mouse
end)

ACF.AddInputAction("acf_optic_controller", "FOV", function(Entity, Value)
	Entity.InputFOV = Value
	UpdateFOV(Entity)
end)

ACF.AddInputAction("acf_optic_controller", "Filter", function(Entity, Value)
	local Filter = {}

	if istable(Value) then
		for _, Ent in ipairs(Value) do
			if isentity(Ent) and IsValid(Ent) then Filter[#Filter + 1] = Ent end
		end
	end

	Entity.InputFilter = Filter[1] and Filter or nil
	UpdateFilter(Entity)
end)

--===============================================================================================--
-- Aiming
--===============================================================================================--

local function AimAlong(Optic, Dir)
	Optic.LookDir = ClampToCone(Optic:WorldToLocalDir(Dir), Optic.GimbalCone)
end

local function AimTowards(Optic, Pos)
	local Dir = Pos - Optic:GetPivot()

	if Dir:IsZero() then return end

	Dir:Normalize()
	AimAlong(Optic, Dir)
end

local function SetLocked(Entity, Locked)
	if Entity.Locked == Locked then return end

	Entity.Locked = Locked
	WireLib.TriggerOutput(Entity, "PointTracking", Locked and 1 or 0)
end

--- @return entity|nil # The driver of an AIO controller whose camera looked through the optics in the last half second
local function GetAIOViewer(Entity)
	if not Entity.AIOTime or CurTime() - Entity.AIOTime > 0.5 then return end

	return IsValid(Entity.AIOViewer) and Entity.AIOViewer or nil
end

--- @return boolean # Whether an AIO controller's driver aims the optics, the standalone camera's viewer coming first
local function IsAIOAiming(Entity)
	return GetAIOViewer(Entity) ~= nil and not Entity.CameraViewer
end

-- The viewer's client aims, the standalone camera's over an AIO's, sending the direction it shows; without one the HitPos input comes first, then the Angle input
local function UpdateTarget(Entity, Optic)
	local HitPos = not Entity.InputHitPos:IsZero()
	local Aim, Locked

	if IsAIOAiming(Entity) then
		Aim, Locked = Entity.AIOAim, Entity.AIOLocked
	else
		Aim, Locked = Entity.ViewerAim, Entity.ViewerLocked
	end

	SetLocked(Entity, Locked and not HitPos or false) -- The HitPos input overrides point tracking

	if Aim then return AimAlong(Optic, Aim) end
	if HitPos then return AimTowards(Optic, Entity.InputHitPos) end

	-- A zero Angle input looks straight ahead
	if not Entity.InputAngle:IsZero() then return AimAlong(Optic, Entity.InputAngle:Forward()) end

	Optic.LookDir = Vector(Forward)
end

--- Called every tick by an AIO controller whose camera looks through the optics, with the direction its driver's view shows and the entities its traces pass through
function ENT:SetAIOAim(Viewer, Aim, Locked, FOV, Filter)
	self.AIOViewer = Viewer
	self.AIOAim    = Aim
	self.AIOLocked = Locked
	self.AIOFilter = Filter
	self.AIOTime   = CurTime()

	if FOV and FOV ~= self.ViewerFOV then
		self.ViewerFOV = FOV
		UpdateFOV(self)
	end

	if ACF.IsOperational(self) then Cameras[self] = true end
end

--- Called by an AIO controller when its camera switches onto or off the optics, which activates or deactivates the controller
function ENT:SetAIOActive(Controller, Active)
	self.AIOViewer = Controller.Driver
	self.AIOTime   = Active and CurTime() or nil

	SetActive(self, Active, true)
end

--- Switches to the next working optic in priority order, wrapping around
function ENT:CycleOptic()
	SetOptic(self, NextOptic(self, self.Optic))
end

--- Steps from off to night vision, thermal and back to off, as the most recent change to the NVG and FLIR inputs
function ENT:CycleVision()
	local NVG, FLIR = self.NVG, self.FLIR

	self.NVG  = not NVG and not FLIR
	self.FLIR = NVG and not FLIR
	UpdateMode(self)
end

--- Flips the PointTrack input, as the most recent change to it
function ENT:TogglePointTrack()
	self:TriggerInput("PointTrack", self.PointTrack and 0 or 1)
end

--- Called by a linked optic when its priority changes
function ENT:SortOptics()
	SortOptics(self)
	SetOptic(self, self.Optic)
end

local Trace = {}

-- The gimbal turns at once, slewing is only the viewer's mouse sensitivity
hook.Add("ACF_OnTick", "ACF Optic Aim", function()
	for Entity in pairs(Cameras) do
		if not IsValid(Entity) then Cameras[Entity] = nil continue end
		if Entity.ByAIO and Entity.Active and not GetAIOViewer(Entity) then SetActive(Entity, false, true) end -- Its AIO's driver left
		if not Entity.Active and not GetAIOViewer(Entity) then Cameras[Entity] = nil SetLocked(Entity, false) continue end

		CheckOptic(Entity)

		local Optic = Entity.Optic

		if not Optic then continue end

		local LastDir = Optic.LookDir

		UpdateTarget(Entity, Optic)

		if Optic.LookDir ~= LastDir then Optic:SetNW2Vector("ACF_OpticDir", Optic.LookDir) end

		local Dir = Optic:LocalToWorldDir(Optic.LookDir)

		Trace.start  = Optic:GetLensPos(Dir)
		Trace.endpos = Trace.start + Dir * MaxRange
		Trace.filter = IsAIOAiming(Entity) and Entity.AIOFilter or Entity.Filter

		local HitPos = util.TraceLine(Trace).HitPos

		-- Only written when it changes, as the AIO does
		if Entity.Outputs.HitPos.Value ~= HitPos then WireLib.TriggerOutput(Entity, "HitPos", HitPos) end
	end
end)

-- Sent by the viewer's client every 0.05 seconds, unreliably: whether it is point tracking and the world angle it shows
net.Receive("ACF_Optic_Aim", function(_, Player)
	local Controller = Entity(net.ReadUInt(MAX_EDICT_BITS))
	local Locked     = net.ReadBool()
	local Pitch      = net.ReadFloat()
	local Yaw        = net.ReadFloat()
	local FOV        = net.ReadFloat()

	if not IsValid(Controller) or Controller:GetClass() ~= "acf_optic_controller" then return end
	if Controller.CameraViewer ~= Player then return end
	if not ACF.IsNumberFinite(Pitch) or not ACF.IsNumberFinite(Yaw) or not ACF.IsNumberFinite(FOV) then return end

	Controller.ViewerAim    = Angle(Pitch, Yaw, 0):Forward()
	Controller.ViewerLocked = Locked
	Controller.ViewerFOV    = FOV

	UpdateFOV(Controller)
end)

local ChipInputs = { Active = true, PointTrack = true, FLIR = true, NVG = true } -- Inputs the owner's client chips may set

-- A client chip of the controller's owner sets one of its inputs, as the most recent input to it like a wire change
net.Receive("ACF_Optic_Input", function(_, Player)
	local Controller = Entity(net.ReadUInt(MAX_EDICT_BITS))
	local Name       = net.ReadString()
	local Value      = net.ReadBool()

	if not ChipInputs[Name] then return end
	if not IsValid(Controller) or Controller:GetClass() ~= "acf_optic_controller" then return end
	if Controller:CPPIGetOwner() ~= Player then return end

	Controller:TriggerInput(Name, Value and 1 or 0)
end)

-- Sent by a client rendering the controller's feed, only its owner, so asking doesn't reveal other players' optics
net.Receive("ACF_Optic_Watch", function(_, Player)
	local Controller = Entity(net.ReadUInt(MAX_EDICT_BITS))

	if not IsValid(Controller) or Controller:GetClass() ~= "acf_optic_controller" then return end
	if Controller:CPPIGetOwner() ~= Player then return end

	Watched[Player]             = Watched[Player] or {}
	Watched[Player][Controller] = CurTime() + 1.5
end)

hook.Add("PlayerDisconnected", "ACF Optic Watch", function(Player) Watched[Player] = nil end)

-- The server sends its viewer what the optic sees, wherever it is
hook.Add("SetupPlayerVisibility", "ACF Optic Camera", function(Player)
	for Entity in pairs(Cameras) do
		if Entity.PVSViewer == Player and IsValid(Entity) and IsValid(Entity.Optic) then AddOriginToPVS(Entity.Optic:GetPos()) end
	end

	for Entity, Expires in pairs(Watched[Player] or {}) do
		if not IsValid(Entity) or Expires < CurTime() then Watched[Player][Entity] = nil continue end
		if IsValid(Entity.Optic) then AddOriginToPVS(Entity.Optic:GetPos()) end
	end
end)

--===============================================================================================--
-- Spawning and Updating
--===============================================================================================--

do -- Spawning
	function ENT:ACF_PreSpawn()
		self.ACF = {}
		Contraption.SetModel(self, Class.Model)
	end

	function ENT:ACF_OnSpawn()
		self.Mode    = Modes.Off
		self.FLIR    = false
		self.NVG     = false
		self.Viewing = false
		self.Order   = {}

		-- Inactive, its optics looking straight ahead
		self.Active      = false
		self.Remote      = false
		self.InputActive = false
		self.InputCycle  = false
		self.InputAngle  = Angle()
		self.InputHitPos = Vector()
		self.InputFOV    = 0
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		Contraption.SetModel(self, Class.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name      = Class.Name
		self.ShortName = Class.Name
		self.EntType   = Class.Name

		self:ACF_SetEntityName("ACF " .. Class.Name)

		-- ACF.Activate(self, true) is invoked automatically by ACF_UpdateEntityData after this.

		Contraption.SetMass(self, 1) -- Weightless and free like the AIO controller, which has no GetCost either
	end
end

--===============================================================================================--
-- Meta Funcs
--===============================================================================================--

function ENT:Enable()
	if not ACF.CheckLegal(self) then return end

	UpdateMode(self)
	UpdateCamera(self)
	self:UpdateOverlay()
end

function ENT:Disable()
	SetMode(self, Modes.Off)
	self:SetNW2Bool("ACF_OpticOn", false)
	Cameras[self] = nil
end

-- The driver of the linked seat looks through the optics, or its owner while no seat is linked
local function GetViewer(Entity)
	local Seat = Entity:ACF_GetUserVar("Seat")

	if IsValid(Seat) then return Seat:GetDriver() end

	return Entity:CPPIGetOwner()
end

-- The thermal view's fullbright lighting turns anything drawn in flashlight mode white, so its viewer can't use one
hook.Add("PlayerSwitchFlashlight", "ACF Thermal Optic", function(Player, Enabled)
	if not Enabled then return end

	local Feeds = Watched[Player]

	for Controller in pairs(Heat.Watchers) do
		if Controller:GetNW2Entity("ACF_OpticViewer") == Player then return false end
		if Feeds and (Feeds[Controller] or 0) > CurTime() then return false end
	end
end)

--- @return table # The players watching the controller's feed
local function GetFeedWatchers(Entity)
	local Players = {}

	for Player, List in pairs(Watched) do
		if (List[Entity] or 0) > CurTime() then Players[#Players + 1] = Player end
	end

	return Players
end

-- Heat is only networked while somebody looks through an optic in thermal, or watches its feed
function ENT:Think()
	CheckOptic(self) -- Keeps the Optic output current while inactive too

	local AIOViewer = GetAIOViewer(self)
	local Holder    = GetViewer(self)
	local Camera    = self.Active and not self.Remote and not self.ByAIO and Cameras[self] ~= nil and IsValid(Holder)
	local Viewer    = Camera and Holder or AIOViewer or NULL
	local Viewing   = IsValid(Viewer) and self.Optic ~= nil

	self:SetNW2Entity("ACF_OpticViewer", Viewer)
	self:SetNW2Bool("ACF_OpticCamera", Camera) -- Only the standalone camera, an AIO's client switches to the optics on its own

	-- A new standalone viewer starts from the Angle input until its client aims
	if self.CameraViewer ~= (Camera and Viewer or nil) then
		self.CameraViewer = Camera and Viewer or nil
		self.ViewerAim    = nil
		self.ViewerLocked = nil
	end

	-- Its Filter input goes to whoever looks through it, whose client traces with it too
	if self.FilterViewer ~= Viewer then
		self.FilterViewer = Viewer

		if IsValid(Viewer) then
			net.Start("ACF_Optic_Filter")
			net.WriteUInt(self:EntIndex(), MAX_EDICT_BITS)
			net.WriteTable(self.Filter or {})
			net.Send(Viewer)
		end
	end

	self.PVSViewer = AIOViewer or self.CameraViewer
	self:SetNW2Bool("ACF_OpticOn", Cameras[self] ~= nil and self.Optic ~= nil) -- Feeds show while the optic is aimed
	local FeedWatchers = GetFeedWatchers(self)

	Heat.Watchers[self] = (Viewing or FeedWatchers[1] ~= nil) and self.Mode == Modes.Thermal or nil

	-- Neither a direct view nor a feed in thermal can have the watcher's flashlight on
	if Heat.Watchers[self] then
		if Viewing then FeedWatchers[#FeedWatchers + 1] = Viewer end

		for _, Player in ipairs(FeedWatchers) do
			if IsValid(Player) and Player:FlashlightIsOn() then Player:Flashlight(false) end
		end
	end

	if self.Viewing ~= Viewing then
		self.Viewing = Viewing
		WireLib.TriggerOutput(self, "Viewing", Viewing and 1 or 0)
	end

	self:NextThink(CurTime() + ThinkDelay)

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	if self.Mode == Modes.Thermal then
		State:AddSuccess("Thermal")
	elseif self.Mode == Modes.NightVision then
		State:AddSuccess("Night vision")
	else
		State:AddWarning("Off")
	end

	State:AddKeyValue("Camera", Cameras[self] and "On" or "Off")

	if self.Optic then
		State:AddKeyValue("Optic", self.Optic.Name .. ", priority " .. self.Optic.Priority)
	else
		State:AddWarning("No working optic")
	end

	State:AddNumber("Optics", #self.Order)
	State:AddKeyValue("Seat", IsValid(self:ACF_GetUserVar("Seat")) and "Linked" or "None, the owner views")
end

-- AutoRegister runs the ACF_OnEntityLast hook, unlinks the optics and seat and calls WireLib.Remove around this
function ENT:OnRemove()
	Heat.Watchers[self] = nil
	Cameras[self]       = nil
end
