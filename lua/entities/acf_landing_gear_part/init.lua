AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

-- Size is set by the gear before Spawn. Something to see and shoot at, the gear holds the aircraft up
function ENT:Initialize()
	self:SetModel(ACF.AircraftModels.gear_wheel)

	local Size = self.Size or 4

	self:PhysicsInitSphere(Size, "friction_00")
	self:SetCollisionBounds(Vector(-Size, -Size, -Size), Vector(Size, Size, Size))
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)

	local Phys = self:GetPhysicsObject()

	if IsValid(Phys) then
		Phys:SetMass(1) -- the gear has its weight
		Phys:EnableMotion(false)
	end

	self:SetNW2String("ACF_GearPart", "Wheel")
end

-- Hits on the wheel come off the gear's health
function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	local Gear = self.Gear

	if not IsValid(Gear) or not ACF.Check(Gear) then return DmgResult:GetBlank() end

	local Result = ACF.Damage.doPropDamage(Gear, DmgResult, DmgInfo)

	if Gear.ACF_PostDamage then Gear:ACF_PostDamage(DmgResult, DmgInfo) end

	return Result
end

function ENT:OnRemove()
	local Gear = self.Gear

	if IsValid(Gear) and Gear.OnPartRemoved then Gear:OnPartRemoved(self) end
end
