AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Contraption = ACF.Contraption
local Damage      = ACF.Damage
local Class       = ACF.Classes.GetTypeByName("ACF.Components.SuspensionController")
local ThinkDelay  = 0.05
local IdleDelay   = 0.5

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

local function ApplyLean(Entity)
	local Vehicle = Entity:CFW_GetContraption()
	if not Vehicle then return end

	local Baseplate = next(Vehicle.entsbyclass.acf_baseplate or {})
	local Frame     = IsValid(Baseplate) and Baseplate or Entity
	local Springs   = {}
	local Pivot     = Vector()

	for Constraint, Controller in pairs(GetHydraulics(Vehicle)) do
		local Body, Wheel = GetAnchors(Constraint, Baseplate, Frame)
		if not Body then continue end

		Springs[#Springs + 1] = { Constraint = Constraint, Controller = Controller, Body = Body, Wheel = Wheel }
		Pivot = Pivot + Body
	end

	if #Springs == 0 then return end

	Pivot = Pivot / #Springs

	local Front = Entity.FrontLean
	local Side  = Entity.SideLean
	local Pitch = math.tan(math.rad(Front * Entity:ACF_GetUserVar(Front >= 0 and "MaxForwardLean" or "MaxBackwardLean")))
	local Roll  = math.tan(math.rad(Side * Entity:ACF_GetUserVar(Side >= 0 and "MaxRightLean" or "MaxLeftLean")))

	for _, Spring in ipairs(Springs) do
		local Offset = Spring.Body - Pivot
		local Height = Offset.y * Roll - Offset.x * Pitch -- How far this corner of the body has to rise
		local Delta  = Height * (Spring.Body - Spring.Wheel):GetNormalized().z -- Angled springs need less travel

		SetLength(Spring.Constraint, Spring.Controller, math.max(Spring.Controller.TargetLength + Delta, 1))
	end
end

ACF.AddInputAction("acf_suspension_controller", "Active", function(Entity, Value)
	Entity.LeanActive = tobool(Value)

	Entity:NextThink(CurTime())
end)

ACF.AddInputAction("acf_suspension_controller", "FrontLean", function(Entity, Value)
	Entity.FrontLean = math.Clamp(Value, -100, 100) * 0.01
end)

ACF.AddInputAction("acf_suspension_controller", "SideLean", function(Entity, Value)
	Entity.SideLean = math.Clamp(Value, -100, 100) * 0.01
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
	local Leaning = self.LeanActive and ACF.IsOperational(self)

	if Leaning then
		ApplyLean(self)
	elseif self.Leaning then
		ResetHydraulics(self)
	end

	if Leaning ~= self.Leaning then
		self.Leaning = Leaning
		self:UpdateOverlay()
	end

	self:NextThink(CurTime() + (Leaning and ThinkDelay or IdleDelay))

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
