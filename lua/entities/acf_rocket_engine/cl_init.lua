include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

function ENT:Think(...)
	local Thrust = self:GetNW2Float("ACF_RocketThrust", 0)

	if Thrust > 0 then
		if not self.Roar then
			local Cold = self:GetNW2String("ACF_RocketType") == "ColdGas"

			self.Roar = CreateSound(self, Cold and "ambient/gas/steam_loop1.wav" or "acf_base/engines/turbine_large.wav")
			self.Roar:PlayEx(0.8, Cold and 130 or 60)
		end

		self.Roar:ChangeVolume(0.5 + 0.5 * Thrust, 0.1)
	elseif self.Roar then
		self.Roar:Stop()
		self.Roar = nil
	end

	ACF.RunAircraftEffects(self, Thrust > 0, 250000)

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

local White = Color(255, 254, 250)
local Brown = Color(170, 150, 135)
local Fog   = Color(232, 237, 244)
local Smoke = { Solid = 1, Liquid = 0.16, Hypergolic = 0.1 }

function ENT:DriveEffects(Fx, Eye, Distance)
	local Thrust = self:GetNW2Float("ACF_RocketThrust", 0)
	local Type   = self:GetNW2String("ACF_RocketType", "Solid")
	local Shown  = math.Approach(self.FlameShown or 0, Thrust > 0 and 0.35 + 0.65 * Thrust or 0, FrameTime() * 5)

	self.FlameShown = Shown

	if Shown <= 0 then return false end

	local D    = self:GetNW2Float("ACF_RocketDiameter", 10)
	local L    = self:GetNW2Float("ACF_RocketLength", 50)
	local Out  = -self:LocalToWorldAngles(Angle(self:GetNW2Float("ACF_RocketNozzlePitch", 0), 0, -self:GetNW2Float("ACF_RocketNozzleYaw", 0))):Up()
	local R    = D * 0.42

	if Type == "ColdGas" then
		ACF.DriveSmoke(Fx, "Puff", "acf_puffer", self:GetPos() - self:GetUp() * L * 0.5, Out, D * 0.18, Fog, Shown, true)

		return true
	end

	local Back = self:GetPos() - self:GetUp() * L * 0.3 + Out * (L * 0.2 - R * 0.4)

	ACF.DriveFlame(Fx, "Flame", self, Type, Back, Out, R, Shown, Eye, Distance)
	-- Only the flame shows from far off
	if Distance > 40000 then
		for _, Key in ipairs({ "Heat", "Smoke", "SmokeRibbon", "Wash", "Sparks" }) do Fx:Set(Key) end

		return true
	end

	ACF.DriveHeat(Fx, "Heat", Back + Out * R * 3, Out, R, Shown, Distance)
	ACF.DriveSmoke(Fx, "Smoke", Type == "Solid" and "acf_rocket_trail" or "acf_exhaust_trail", Back + Out * R * (Type == "Solid" and 7 or 14), Out, R, Type == "Solid" and White or Brown, (Smoke[Type] or 0) * Shown)
	ACF.DriveWash(Fx, "Wash", Back, Out, R * 5, R * 34, 900, Shown)

	local Sparks = Fx:Set("Sparks", Type == "Solid" and Distance < 5000 and "acf_rocket_sparks" or nil, Back, Out)

	if Sparks then
		Sparks:SetControlPoint(0, Back + Out * R * 2)
		Sparks:SetControlPointOrientation(0, Out:Angle():Forward(), Out:Angle():Right(), Out:Angle():Up())
		Sparks:SetControlPoint(2, Vector(R, R, R))
	end

	return true
end
