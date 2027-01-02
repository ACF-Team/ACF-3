AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Contraption = ACF.Contraption
local Damage      = ACF.Damage
local Class       = ACF.Classes.GetTypeByName("ACF.Components.IRLamp")
local ThinkDelay  = 0.25

--===============================================================================================--
-- Local Funcs and Vars
--===============================================================================================--

local function SetLit(Entity, Lit)
	if Entity.Lit == Lit then return end

	Entity.Lit = Lit
	Entity:SetNW2Bool("ACF_LampLit", Lit) -- Clients looking through night vision or thermal draw its light
	WireLib.TriggerOutput(Entity, "Lit", Lit and 1 or 0)
	Entity:UpdateOverlay()
end

ACF.AddInputAction("acf_ir_lamp", "Active", function(Entity, Value)
	Entity.Active = tobool(Value)
	SetLit(Entity, Entity.Active and ACF.IsOperational(Entity))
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
		self.Active = false
		self.Lit    = false
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		Contraption.SetModel(self, Class.Model)
		self:SetSkin(1) -- The skin with a dark lens, as the lit one glows to bare eyes and night vision even when off
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name      = Class.Name
		self.ShortName = Class.Name
		self.EntType   = Class.Name

		self:ACF_SetEntityName("ACF " .. self.Name)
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

-- Goes out while destroyed or disabled, and comes back on with them
function ENT:Think()
	SetLit(self, self.Active and ACF.IsOperational(self))
	self:NextThink(CurTime() + ThinkDelay)

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	if self.Lit then
		State:AddSuccess("Lit")
	elseif self.Active then
		State:AddWarning("Not working")
	end

	State:AddKeyValue("Beam Width", Class.BeamWidth .. " degrees")
	State:AddKeyValue("Lighting Range", Class.Range .. " m")
end
