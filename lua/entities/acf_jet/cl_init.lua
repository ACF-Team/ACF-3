include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_BOTH

local Glow = Material("sprites/light_glow02_add")
local Flame = Color(255, 150, 60)
local Heat  = Color(255, 220, 180)

local function SoundFor(D)
	if D < 20 then return "acf_base/engines/turbine_small.wav" end
	if D < 40 then return "acf_base/engines/turbine_medium.wav" end

	return "acf_base/engines/turbine_large.wav"
end

function ENT:Think(...)
	local Spool = self:GetNW2Float("ACF_JetSpool", 0)
	local Lit   = self:GetNW2Bool("ACF_JetLit", false)

	if Lit and Spool > 0.02 then
		if not self.Whine then
			self.Whine = CreateSound(self, SoundFor(self:GetNW2Float("ACF_JetDiameter", 20)))
			self.Whine:PlayEx(0, 100)
		end

		self.Whine:ChangePitch(60 + 80 * Spool, 0.1)
		self.Whine:ChangeVolume(0.3 + 0.7 * Spool, 0.1)
	elseif self.Whine then
		self.Whine:Stop()
		self.Whine = nil
	end

	return BaseClass.Think(self, ...)
end

function ENT:OnRemove(...)
	if self.Whine then self.Whine:Stop() end

	return BaseClass.OnRemove and BaseClass.OnRemove(self, ...)
end

function ENT:DrawTranslucent(...)
	BaseClass.DrawTranslucent(self, ...)

	if not self:GetNW2Bool("ACF_JetLit", false) then return end

	local D     = self:GetNW2Float("ACF_JetDiameter", 20)
	local L     = self:GetNW2Float("ACF_JetLength", 60)
	local Spool = self:GetNW2Float("ACF_JetSpool", 0)
	local Back  = self:GetPos() - self:GetUp() * (L * 0.5 + 2)

	render.SetMaterial(Glow)

	if self:GetNW2Bool("ACF_JetBurning", false) then
		render.DrawSprite(Back - self:GetUp() * D * 0.3, D * 2.2, D * 2.2, Flame)
		render.DrawSprite(Back, D * 1.2, D * 1.2, Heat)
	else
		render.DrawSprite(Back, D * 0.8 * Spool, D * 0.8 * Spool, Color(255, 120, 60, 80 * Spool))
	end
end
