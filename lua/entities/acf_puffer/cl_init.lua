include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

local Fog = Color(226, 232, 240)

function ENT:Think(...)
	ACF.RunAircraftEffects(self, self:GetNW2Float("ACF_PufferThrust", 0) ~= 0)

	return BaseClass.Think(self, ...)
end

function ENT:DriveEffects(Fx)
	local Puff = self:GetNW2Float("ACF_PufferThrust", 0)

	if Puff == 0 then return false end

	-- Blows out the opposite way to the push
	local Out = self:GetUp() * (Puff > 0 and -1 or 1)

	ACF.DriveSmoke(Fx, Puff > 0 and "Down" or "Up", "acf_puffer", self:GetPos() + Out * 3, Out, 1, Fog, 0.35 + 0.65 * math.abs(Puff))
	Fx:Set(Puff > 0 and "Up" or "Down")

	return true
end
