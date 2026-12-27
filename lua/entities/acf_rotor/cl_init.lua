include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local abs, sin, cos, rad = math.abs, math.sin, math.cos, math.rad

function ENT:Think(...)
	local RPM  = self:GetNW2Float("ACF_RotorRPM", 0)
	local Spin = self:GetNW2Int("ACF_RotorSpin", 1)

	self.SpinAngle = ((self.SpinAngle or 0) + RPM * 6 * Spin * FrameTime()) % 360

	local D = self:GetNW2Float("ACF_RotorDiameter", 302)

	if D ~= self.DrawnDiameter then
		self.DrawnDiameter = D

		local R = D * 0.5
		self:SetRenderBounds(Vector(-R, -R, -R * 0.25), Vector(R, R, R * 0.25))
	end

	ACF.RunAircraftEffects(self, abs(RPM) > 40)

	return BaseClass.Think(self, ...)
end

-- Dust off the ground under it
function ENT:DriveEffects(Fx)
	local RPM = abs(self:GetNW2Float("ACF_RotorRPM", 0))
	if RPM < 40 or self:GetNW2Int("ACF_RotorBlades", 2) <= 0 then return false end

	local D     = self:GetNW2Float("ACF_RotorDiameter", 100)
	local Tip   = D * math.pi * RPM / 60 / 7000 -- against about 180 m/s
	local Pitch = 0.3 + 0.7 * math.Clamp(self:GetNW2Float("ACF_RotorCollective", 0) / 9, 0, 1)
	local Power = math.Clamp(Tip * Tip * Pitch, 0, 1)

	ACF.DriveWash(Fx, "Wash", self:GetPos(), -self:GetUp(), D * 0.5, D * 1.6, 420 + 420 * Power, Power)

	return true
end

local Turn   = Angle()
local Shift  = Vector()
local Groups = {}

function ENT:DrawTranslucent(...)
	local D      = self:GetNW2Float("ACF_RotorDiameter", 302)
	local Chord  = self:GetNW2Float("ACF_RotorChord", 7)
	local Blades = self:GetNW2Int("ACF_RotorBlades", 2)
	local Pitch  = self:GetNW2Float("ACF_RotorCollective", 0)
	local RPM    = abs(self:GetNW2Float("ACF_RotorRPM", 0))
	local LeanX  = self:GetNW2Float("ACF_RotorTiltX", 0)
	local LeanY  = self:GetNW2Float("ACF_RotorTiltY", 0)
	local TiltX  = rad(LeanX)
	local TiltY  = rad(LeanY)
	local Coning = rad(self:GetNW2Float("ACF_RotorConing", 0))
	local Flip   = self:GetNW2Int("ACF_RotorSpin", 1) < 0
	local Spin   = self.SpinAngle or 0

	-- The swashplate goes up with the collective and leans with the cyclic
	Turn:SetUnpacked(LeanX, 0, -LeanY)
	Shift:SetUnpacked(0, 0, math.Clamp(Pitch * 0.06, -0.6, 1))
	ACF.TurnBone(self, "swash", Turn, Shift)

	Turn:SetUnpacked(0, Spin, 0)
	ACF.TurnBone(self, "swash_spin", Turn)
	ACF.TurnBone(self, "spin", Turn)

	BaseClass.Draw(self, ...)

	local Hub    = self:GetNW2Float("ACF_RotorHub", 15) / 15 -- the hub models are 15 across
	local Radius = D * 0.5
	local Root   = 12.8 * Hub
	local Length = (Radius - Root) / 140
	local Wide   = Chord / 7.2
	local Color_ = self:GetColor()
	local Pos    = self:GetPos()
	local Up     = self:GetUp()
	local Fwd    = self:GetForward()
	local Left   = -self:GetRight()

	-- Big slow rotors stay visible longer than props before they blur
	local Blur = math.Clamp((RPM - 150) / 600, 0, 0.8)

	Groups[1] = self:GetNW2Int("ACF_RotorTip", 0)

	for I = 1, Blades do
		local Psi = rad(Spin + I * 360 / Blades)
		local C, S = cos(Psi), sin(Psi)

		-- The disc leans the way the thrust does, so the blade is low on that side
		local Flap = Coning - (TiltX * C + TiltY * S)
		local Dir  = (Fwd * C + Left * S) * cos(Flap) + Up * sin(Flap)
		local Ang  = Dir:AngleEx(Up)

		Ang:RotateAroundAxis(Dir, Flip and -Pitch or Pitch)

		ACF.DrawAircraftModel("rotor_grip", Pos, Ang, Hub, Hub, Hub, Color_, 0, nil, Flip)

		render.SetBlend(1 - Blur)
		ACF.DrawAircraftModel("rotor_blade", Pos + Dir * Root + Ang:Up() * 1.4 * Hub, Ang, Length, Wide, Wide, Color_, 0, Groups, Flip)
		render.SetBlend(1)
	end

	if Blur > 0 then
		local Normal = (Up + Fwd * TiltX + Left * TiltY):GetNormalized()

		ACF.DrawBlurDisc(Pos + Normal * (Radius * sin(Coning) + 1.4 * Hub), Normal, D, Blur * 0.4, Spin * 0.3)
	end
end
