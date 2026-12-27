include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

function ENT:Think(...)
	local Burn = self:GetNW2Float("ACF_BurnerFlame", 0)

	if Burn > 0 then
		if not self.Roar then
			self.Roar = CreateSound(self, "ambient/fire/fire_big_loop1.wav")
			self.Roar:Play()
		end

		self.Roar:ChangeVolume(0.4 + 0.6 * Burn, 0.1)
	elseif self.Roar then
		self.Roar:Stop()
		self.Roar = nil
	end

	ACF.RunAircraftEffects(self, Burn > 0)

	return BaseClass.Think(self, ...)
end

function ENT:OnRemove(...)
	if self.Roar then self.Roar:Stop() end

	return BaseClass.OnRemove and BaseClass.OnRemove(self, ...)
end

local Warm = Vector(255, 175, 90)

function ENT:DriveEffects(Fx, _, Distance)
	local Burn = self:GetNW2Float("ACF_BurnerFlame", 0)
	if Burn <= 0 then return false end

	local Up   = self:GetUp()
	local Size = self:BoundingRadius() / 9.9
	local Pos  = self:GetPos() + Up * 13 * Size

	ACF.DriveBurner(Fx, Pos, Up, Size, Burn)
	ACF.DriveHeat(Fx, "Heat", Pos + Up * 150 * Size, Up, 14 * Size, Burn, Distance)

	local Day = Fx:GetDay(Pos)
	if Day < 0.7 and Distance < 6000 then Fx:Light(self, Pos + Up * 70 * Size, Warm, 520, Burn * (1 - Day)) end

	return true
end
