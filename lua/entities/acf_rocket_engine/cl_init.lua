include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_BOTH

local Glow  = Material("sprites/light_glow02_add")
local Plume = Color(255, 170, 90)
local Core  = Color(255, 240, 220)

function ENT:Think(...)
	local Thrust = self:GetNW2Float("ACF_RocketThrust", 0)

	if Thrust > 0 then
		if not self.Roar then
			self.Roar = CreateSound(self, "acf_base/engines/turbine_large.wav")
			self.Roar:PlayEx(0.8, 60)
		end

		self.Roar:ChangeVolume(0.5 + 0.5 * Thrust, 0.1)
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

local Turn = Angle()

function ENT:Draw(...)
	Turn:SetUnpacked(self:GetNW2Float("ACF_RocketNozzlePitch", 0), 0, -self:GetNW2Float("ACF_RocketNozzleYaw", 0))
	ACF.TurnBone(self, "gimbal", Turn)

	return BaseClass.Draw(self, ...)
end

function ENT:DrawTranslucent(...)
	BaseClass.DrawTranslucent(self, ...)

	local Thrust = self:GetNW2Float("ACF_RocketThrust", 0)
	if Thrust <= 0 then return end

	local D    = self:GetNW2Float("ACF_RocketDiameter", 10)
	local L    = self:GetNW2Float("ACF_RocketLength", 50)
	local Up   = self:GetUp()
	local Back = self:GetPos() - Up * (L * 0.5 + D * 0.3)
	local Size = D * (1.5 + Thrust)

	render.SetMaterial(Glow)
	render.DrawSprite(Back - Up * D, Size * 1.6, Size * 1.6, Plume)
	render.DrawSprite(Back, Size, Size, Core)
end
