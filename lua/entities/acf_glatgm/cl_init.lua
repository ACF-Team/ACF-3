include("shared.lua")

DEFINE_BASECLASS("base_wire_entity")

local ACF = ACF

function ENT:DriveEffects(...)
	return ACF.DriveMotor(self, ...)
end

function ENT:Think(...)
	ACF.SmoothFlight(self)
	ACF.RunAircraftEffects(self, self:GetMotorSize() > 0, 250000)

	return BaseClass.Think(self, ...)
end

function ENT:Draw()
	self:DrawModel()
end
