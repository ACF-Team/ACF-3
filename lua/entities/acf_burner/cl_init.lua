include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_BOTH

local Glow  = Material("sprites/light_glow02_add")
local Flame = Color(255, 160, 60)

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

	return BaseClass.Think(self, ...)
end

function ENT:OnRemove(...)
	if self.Roar then self.Roar:Stop() end

	return BaseClass.OnRemove and BaseClass.OnRemove(self, ...)
end

function ENT:DrawTranslucent(...)
	BaseClass.DrawTranslucent(self, ...)

	local Burn = self:GetNW2Float("ACF_BurnerFlame", 0)
	if Burn <= 0 then return end

	local Up = self:GetUp()
	local Size = 30 + 50 * Burn

	render.SetMaterial(Glow)
	render.DrawSprite(self:GetPos() + Up * Size * 0.6, Size, Size * 1.6, Flame)
end
