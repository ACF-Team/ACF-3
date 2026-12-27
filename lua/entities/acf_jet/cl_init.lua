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

-- How far the swivel nozzle's slanted joints turn, for each 9.5 degrees of exhaust angle, and where the bend points then
local JointTurn = { 0, 39.2, 56.5, 70.6, 83.3, 95.3, 107.1, 119.2, 132.1, 147.3, 180 }
local JointAim  = { 180, 144.5, 129.3, 117, 106, 95.3, 84.5, 72.9, 59.6, 42.3, 0 }

local function Lookup(List, Degrees)
	local At = math.Clamp(Degrees / 9.5, 0, 9.999)
	local I  = math.floor(At)

	return Lerp(At - I, List[I + 1], List[I + 2])
end

local Turn = Angle()
local TurnBone = ACF.TurnBone

-- The fan, the petals and the nozzle all follow what the engine is doing
function ENT:PoseEngine()
	local Spool = self:GetNW2Float("ACF_JetSpool", 0)

	if Spool > 0.001 then
		self.FanAngle = ((self.FanAngle or 0) + Spool * 2600 * RealFrameTime()) % 360

		Turn:SetUnpacked(0, self.FanAngle, 0)
		TurnBone(self, "fan", Turn)
	end

	-- Wide open at idle and with the burner lit, closed in between
	-- Long petals swing out as far with half the angle
	local Most   = self:GetBodygroup(self:FindBodygroupByName("nozzle")) == 2 and 4 or 7
	local Wanted = self:GetNW2Bool("ACF_JetBurning", false) and Most or Most * 0.6 * math.Clamp(1 - Spool * 1.4, 0, 1)
	local Open   = math.Approach(self.PetalOpen or Wanted, Wanted, RealFrameTime() * 6)
	local Pitch  = self:GetNW2Float("ACF_JetNozzlePitch", 0)
	local Yaw    = self:GetNW2Float("ACF_JetNozzleYaw", 0)
	local Kind   = self:GetNW2String("ACF_JetNozzle", "Fixed")
	local Model  = self:GetModel()

	if Open == self.PetalOpen and Pitch == self.PosedPitch and Yaw == self.PosedYaw and Kind == self.PosedKind and Model == self.PosedModel then return end

	self.PetalOpen, self.PosedPitch, self.PosedYaw, self.PosedKind, self.PosedModel = Open, Pitch, Yaw, Kind, Model

	Turn:SetUnpacked(-Open, 0, 0)

	for I = 0, 9 do TurnBone(self, "petal" .. I, Turn) end

	if Kind == "Swivel" then
		Turn:SetUnpacked(0, Lookup(JointAim, Pitch), 0)
		TurnBone(self, "swivel1", Turn)

		Turn:SetUnpacked(0, Lookup(JointTurn, Pitch), 0)
		TurnBone(self, "swivel2", Turn)
		TurnBone(self, "swivel3", Turn)
	elseif Kind == "MultiNozzle" then
		Turn:SetUnpacked(Pitch, 0, 0)

		for I = 0, 1 do
			TurnBone(self, "cold" .. I .. "l", Turn)
			TurnBone(self, "cold" .. I .. "r", Turn)
		end
	else
		Turn:SetUnpacked(Pitch, 0, -Yaw)
		TurnBone(self, "gimbal", Turn)

		Turn:SetUnpacked(Pitch - Open * 0.6, 0, 0)
		TurnBone(self, "flap_a", Turn)
		Turn:SetUnpacked(Pitch + Open * 0.6, 0, 0)
		TurnBone(self, "flap_b", Turn)
	end
end

function ENT:Draw(...)
	-- Too small to see it move past this
	if self:GetPos():DistToSqr(EyePos()) < 16000000 then self:PoseEngine() end

	return BaseClass.Draw(self, ...)
end

function ENT:DrawTranslucent(...)
	BaseClass.DrawTranslucent(self, ...)

	if not self:GetNW2Bool("ACF_JetLit", false) then return end

	local D     = self:GetNW2Float("ACF_JetDiameter", 20)
	local L     = self:GetNW2Float("ACF_JetLength", 60)
	local Spool = self:GetNW2Float("ACF_JetSpool", 0)
	local Kind  = self:GetNW2String("ACF_JetNozzle", "Fixed")

	-- Where the nozzle points, from its joint a quarter up the engine
	local Out = self:LocalToWorldAngles(Angle(self:GetNW2Float("ACF_JetNozzlePitch", 0), 0, -self:GetNW2Float("ACF_JetNozzleYaw", 0))):Up()
	local Back = self:GetPos() - self:GetUp() * L * 0.27 - Out * (L * 0.23 + 2)

	render.SetMaterial(Glow)

	if Kind == "MultiNozzle" then
		local Heat4 = Color(255, 120, 60, 80 * Spool)

		for Side = -1, 1, 2 do
			for _, Along in ipairs({ 0.11, -0.145 }) do
				local At = self:LocalToWorld(Vector(0, Side * D * 0.58, Along * L)) - Out * D * 0.32

				render.DrawSprite(At, D * 0.35 * Spool, D * 0.35 * Spool, Heat4)
			end
		end

		return
	end

	if self:GetNW2Bool("ACF_JetBurning", false) then
		render.DrawSprite(Back - Out * D * 0.3, D * 2.2, D * 2.2, Flame)
		render.DrawSprite(Back, D * 1.2, D * 1.2, Heat)
	else
		render.DrawSprite(Back, D * 0.8 * Spool, D * 0.8 * Spool, Color(255, 120, 60, 80 * Spool))
	end
end
