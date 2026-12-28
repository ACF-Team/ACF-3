AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Contraption = ACF.Contraption
local Damage      = ACF.Damage
local Class       = ACF.Classes.GetTypeByName("ACF.Components.SuspensionController")
local ThinkDelay  = 0.05
local IdleDelay   = 0.5
local ScanDelay   = 1    -- How often the hydraulics are looked up again while leaning
local Epsilon     = 0.05 -- Smaller length changes than this aren't sent to the hydraulic
local MinUpright  = 0.2  -- Sliding hydraulics lying flatter than this would need huge length changes

--===============================================================================================--
-- Local Funcs and Vars
--===============================================================================================--

-- Every hydraulic on the vehicle that has a wire controller, which holds the length it returns to
local function GetHydraulics(Vehicle)
	local Hydraulics = {}

	for Entity in pairs(Vehicle.ents) do
		if not IsValid(Entity) or not Entity.Constraints then continue end

		for _, Constraint in pairs(Entity.Constraints) do
			if not IsValid(Constraint) or Constraint.Type ~= "WireHydraulic" or Constraint.stretchonly then continue end

			local Controller = ents.GetByIndex(Constraint.MyCrtl or 0)

			if IsValid(Controller) and Controller.TargetLength then Hydraulics[Constraint] = Controller end
		end
	end

	return Hydraulics
end

local function SetLength(Constraint, Controller, Length)
	Constraint:Fire("SetSpringLength", Length, 0)

	if IsValid(Controller.rope) then Controller.rope:Fire("SetLength", Length, 0) end
end

local function ResetHydraulics(Entity)
	local Vehicle = Entity:CFW_GetContraption()
	if not Vehicle then return end

	for Constraint, Controller in pairs(GetHydraulics(Vehicle)) do
		SetLength(Constraint, Controller, Controller.TargetLength)
	end
end

-- The end on the body is the one on the baseplate, or the higher one when neither is. Nil when both ends are on the body
local function GetAnchors(Constraint, Baseplate, Frame)
	local Ent1, Ent2 = Constraint.Ent1, Constraint.Ent2
	if not IsValid(Ent1) or not IsValid(Ent2) then return end

	local Pos1 = Frame:WorldToLocal(Ent1:LocalToWorld(Constraint.LPos1))
	local Pos2 = Frame:WorldToLocal(Ent2:LocalToWorld(Constraint.LPos2))
	local On1  = Baseplate ~= nil and Ent1:GetAncestor() == Baseplate
	local On2  = Baseplate ~= nil and Ent2:GetAncestor() == Baseplate

	if On1 and On2 then return end
	if On2 or (not On1 and Pos2.z > Pos1.z) then return Pos2, Pos1 end

	return Pos1, Pos2
end

-- Each hydraulic's place around the middle of the body, and its direction in the body's frame
local function ScanSprings(Entity, Vehicle)
	local Baseplate = next(Vehicle.entsbyclass.acf_baseplate or {})
	local Frame     = IsValid(Baseplate) and Baseplate or Entity
	local Springs   = {}
	local Pivot     = Vector()

	for Constraint, Controller in pairs(GetHydraulics(Vehicle)) do
		local Body, Wheel = GetAnchors(Constraint, Baseplate, Frame)
		if not Body then continue end

		local Dir    = (Body - Wheel):GetNormalized()
		local Slides = Constraint.fixed == 1 -- Wire's "fixed" option, the wheel slides along the hydraulic's own axis
		if Slides and Dir.z < MinUpright then continue end

		Springs[#Springs + 1] = { Constraint = Constraint, Controller = Controller, Body = Body, Dir = Dir, Slides = Slides }
		Pivot = Pivot + Body
	end

	Pivot = Pivot / math.max(#Springs, 1)

	for _, Spring in ipairs(Springs) do
		Spring.Offset = Spring.Body - Pivot
	end

	return Springs
end

local function ApplyLean(Entity)
	local Vehicle = Entity:CFW_GetContraption()
	if not Vehicle then return end

	if not Entity.Springs or CurTime() >= Entity.NextScan then
		Entity.Springs  = ScanSprings(Entity, Vehicle)
		Entity.NextScan = CurTime() + ScanDelay
	end

	local Lift  = Entity.Lift
	local Pitch = math.tan(math.rad(Entity.LeanPitch))
	local Roll  = math.tan(math.rad(Entity.LeanRoll))

	for _, Spring in ipairs(Entity.Springs) do
		local Constraint, Controller = Spring.Constraint, Spring.Controller
		if not IsValid(Constraint) or not IsValid(Controller) then continue end

		local Height = Lift + Spring.Offset.y * Roll - Spring.Offset.x * Pitch -- How far this corner of the body has to rise
		local Dir    = Spring.Dir
		local Length = Controller.TargetLength + Height * Dir.z -- A wheel moving straight down only stretches the upright part

		-- A sliding wheel drops away along the slant, which the lean itself tips further over or more upright
		if Spring.Slides then
			local Upright = math.max(Dir.z + Dir.y * Roll - Dir.x * Pitch, MinUpright)
			Length = (Controller.TargetLength * Dir.z + Height) / Upright
		end

		Length = math.max(Length, 1)

		if not Spring.Length or math.abs(Length - Spring.Length) > Epsilon then
			Spring.Length = Length
			SetLength(Constraint, Controller, Length)
		end
	end
end

-- Where the inputs want the body, in degrees of pitch and roll and units of height
local function GetTargets(Entity)
	local Front = Entity.FrontLean
	local Side  = Entity.SideLean

	return Front * Entity:ACF_GetUserVar(Front >= 0 and "MaxForwardLean" or "MaxBackwardLean"),
		Side * Entity:ACF_GetUserVar(Side >= 0 and "MaxRightLean" or "MaxLeftLean"),
		Entity.Height * Entity:ACF_GetUserVar("MaxHeight")
end

ACF.AddInputAction("acf_suspension_controller", "Active", function(Entity, Value)
	Entity.LeanActive = tobool(Value)

	Entity:NextThink(CurTime())
end)

ACF.AddInputAction("acf_suspension_controller", "FrontLean", function(Entity, Value)
	Entity.FrontLean = math.Clamp(Value, -1, 1)
end)

ACF.AddInputAction("acf_suspension_controller", "SideLean", function(Entity, Value)
	Entity.SideLean = math.Clamp(Value, -1, 1)
end)

ACF.AddInputAction("acf_suspension_controller", "Height", function(Entity, Value)
	Entity.Height = math.Clamp(Value, -1, 1)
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
		self.LeanActive = false
		self.Leaning    = false
		self.FrontLean  = 0
		self.SideLean   = 0
		self.Height     = 0
		self.LeanPitch  = 0
		self.LeanRoll   = 0
		self.Lift       = 0
		self.LastThink  = CurTime()
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		Contraption.SetModel(self, Class.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name      = "Suspension Controller"
		self.ShortName = "Suspension"
		self.EntType   = "Suspension Controller"

		self:ACF_SetEntityName("ACF Suspension Controller")
		Contraption.SetMass(self, Class.Mass)
	end
end

--===============================================================================================--
-- Meta Funcs
--===============================================================================================--

function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	return Damage.doPropDamage(self, DmgResult, DmgInfo)
end

function ENT:GetCost()
	return Class.Cost
end

function ENT:Think()
	local Now         = CurTime()
	local Delta       = math.min(Now - self.LastThink, ThinkDelay * 2) -- Idle thinks are far apart
	local Operational = ACF.IsOperational(self)
	local Pitch, Roll, Lift = 0, 0, 0

	if self.LeanActive and Operational then Pitch, Roll, Lift = GetTargets(self) end

	self.LastThink = Now
	self.LeanPitch = math.Approach(self.LeanPitch, Pitch, self:ACF_GetUserVar("FrontLeanSpeed") * Delta)
	self.LeanRoll  = math.Approach(self.LeanRoll, Roll, self:ACF_GetUserVar("SideLeanSpeed") * Delta)
	self.Lift      = math.Approach(self.Lift, Lift, self:ACF_GetUserVar("HeightSpeed") * Delta)

	-- Turning Active off eases back to ride height before letting go
	local Leaning = Operational and (self.LeanActive or self.LeanPitch ~= 0 or self.LeanRoll ~= 0 or self.Lift ~= 0)

	if Leaning then
		ApplyLean(self)
	elseif self.Leaning then
		ResetHydraulics(self)
		self.Springs = nil
		self.LeanPitch, self.LeanRoll, self.Lift = 0, 0, 0
	end

	if Leaning ~= self.Leaning then
		self.Leaning = Leaning
		self:UpdateOverlay()
	end

	self:NextThink(Now + (Leaning and ThinkDelay or IdleDelay))

	return true
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	if self.Leaning then ResetHydraulics(self) end
end

function ENT:ACF_UpdateOverlayState(State)
	if self.Leaning then
		State:AddSuccess("Leaning")
	else
		State:AddLabel("Idle")
	end
end
