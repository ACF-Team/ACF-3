include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local abs = math.abs

function ENT:Think(...)
	local RPM  = self:GetNW2Float("ACF_PropRPM", 0)
	local Spin = self:GetNW2Int("ACF_PropSpin", 1)

	self.SpinAngle = ((self.SpinAngle or 0) + RPM * 6 * Spin * FrameTime()) % 360

	local D = self:GetNW2Float("ACF_PropDiameter", 72)

	if D ~= self.DrawnDiameter or self.Matrix ~= self.DrawnMatrix then
		self.DrawnDiameter, self.DrawnMatrix = D, self.Matrix

		local R = D * 0.5
		self:SetRenderBounds(Vector(-R, -R, -R * 0.3), Vector(R, R, R * 0.3))
	end

	ACF.RunAircraftEffects(self, abs(RPM) > 200)

	return BaseClass.Think(self, ...)
end

-- Dust off the ground under it
function ENT:DriveEffects(Fx)
	local RPM = abs(self:GetNW2Float("ACF_PropRPM", 0))
	if RPM < 200 or self:GetNW2Int("ACF_PropBlades", 2) <= 0 then return false end

	local D     = self:GetNW2Float("ACF_PropDiameter", 100)
	local Tip   = D * math.pi * RPM / 60 / 7000 -- against about 180 m/s
	local Pitch = math.Clamp(self:GetNW2Float("ACF_PropPitch", 14) / 16, 0.3, 1)
	local Power = math.Clamp(Tip * Tip * Pitch, 0, 1)

	ACF.DriveWash(Fx, "Wash", self:GetPos(), -self:GetUp(), D * 0.5, D * 1.6, 420 + 420 * Power, Power)

	return true
end

local Turn   = Angle()
local Groups = {}

function ENT:DrawTranslucent(...)
	local Spin = self.SpinAngle or 0

	Turn:SetUnpacked(0, Spin, 0)
	ACF.TurnBone(self, "spin", Turn)

	BaseClass.Draw(self, ...)

	local D      = self:GetNW2Float("ACF_PropDiameter", 72)
	local Blades = self:GetNW2Int("ACF_PropBlades", 2)
	local Pitch  = self:GetNW2Float("ACF_PropPitch", 14)
	local RPM    = abs(self:GetNW2Float("ACF_PropRPM", 0))
	local Flip   = self:GetNW2Int("ACF_PropSpin", 1) < 0
	local Color_ = self:GetColor()
	local Scale  = D / 72 -- the models are for a 72 inch one
	local Width  = self:GetNW2Float("ACF_PropWidth", 1)
	local Root   = math.max(D * 0.12, 3) * 0.4
	local Pos    = self:GetPos()
	local Up     = self:GetUp()

	-- Blades blur out as it spins up
	local Blur = math.Clamp((RPM - 300) / 1500, 0, 0.85)

	Groups[1] = self:GetNW2Int("ACF_PropStyle", 0)

	render.SetBlend(1 - Blur)

	for I = 1, Blades do
		local Ang = self:GetAngles()

		Ang:RotateAroundAxis(Up, Spin + I * 360 / Blades)
		Ang:RotateAroundAxis(Ang:Forward(), Flip and -Pitch or Pitch)

		ACF.DrawAircraftModel("prop_blade", Pos + Ang:Forward() * Root, Ang, Scale, Scale * Width, Scale, Color_, 0, Groups, Flip)
	end

	render.SetBlend(1)

	-- The shroud round a ducted fan
	if self:GetNW2Bool("ACF_PropDucted", false) then
		ACF.DrawAircraftModel("prop_duct", Pos, self:GetAngles(), Scale, Scale, Scale, Color_, self:GetSkin())
	end

	if Blur > 0 then ACF.DrawBlurDisc(Pos, Up, D, Blur * 0.5, Spin * 0.3) end
end
