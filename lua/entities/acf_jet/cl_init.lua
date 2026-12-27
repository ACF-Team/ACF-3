include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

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

	ACF.RunAircraftEffects(self, Lit or Spool > 0.02, 400000)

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

local Soot  = Color(64, 60, 57)
local Down4 = { 0.11, -0.145 }

-- Nozzle radius for the engine's diameter
local Exits = { Turbojet = 0.34, LowBypass = 0.34, HighBypass = 0.15, Pulsejet = 0.17, Motorjet = 0.25, Ramjet = 0.3 }
local Flames = { Pulsejet = "Pulse", Ramjet = "Ram", Motorjet = "Pulse" }

function ENT:DriveEffects(Fx, Eye, Distance)
	local Lit    = self:GetNW2Bool("ACF_JetLit", false)
	local Spool  = self:GetNW2Float("ACF_JetSpool", 0)
	local Type   = self:GetNW2String("ACF_JetType", "Turbojet")
	local Kind   = self:GetNW2String("ACF_JetNozzle", "Fixed")
	local Burner = Lit and self:GetNW2Bool("ACF_JetBurning", false)
	local Always = Flames[Type]
	local Want   = Always and Lit and Spool or Burner and 1 or 0
	local Shown  = math.Approach(self.FlameShown or 0, Want, FrameTime() * (Want > (self.FlameShown or 0) and 4 or 6))

	if Burner and not self.WasBurning then self.LightUp = CurTime() + 0.35 end

	self.FlameShown, self.WasBurning = Shown, Burner

	if not Lit and Spool < 0.02 and Shown <= 0 then return false end

	local D = self:GetNW2Float("ACF_JetDiameter", 20)
	local L = self:GetNW2Float("ACF_JetLength", 60)

	-- Where the nozzle points, from its joint a quarter up the engine
	local Out  = -self:LocalToWorldAngles(Angle(self:GetNW2Float("ACF_JetNozzlePitch", 0), 0, -self:GetNW2Float("ACF_JetNozzleYaw", 0))):Up()
	local Heat = Lit and 0.3 + 0.7 * Spool or 0
	local Blow = Lit and Spool * Spool or 0

	ACF.DriveContrail(Fx, "Contrail", self:GetPos() + Out * L * 0.5, Out, D * 0.3, Heat)

	-- Only that shows from far off
	if Distance > 15000 then
		Fx:Clear("Contrail")

		return true
	end

	if Kind == "MultiNozzle" then
		local R = D * 0.14

		for I = 0, 3 do
			local Side = I < 2 and -1 or 1
			local At   = self:LocalToWorld(Vector(0, Side * D * 0.58, Down4[I % 2 + 1] * L)) + Out * D * 0.3

			ACF.DriveHeat(Fx, "Heat" .. I, At, Out, R, Heat, Distance)
			if I % 2 == 0 then ACF.DriveWash(Fx, "Wash" .. I, At, Out, D * 1.4, D * 14, 620, Blow) end
		end

		return true
	end

	local R    = D * (Exits[Type] or 0.3)
	local Back = self:GetPos() - self:GetUp() * L * 0.27 + Out * (L * 0.23 - R * 0.5)

	-- The flat nozzle's flame is twice as wide as it's tall
	local Wide = R

	if self.NozzleOf ~= self:GetModel() then
		self.NozzleOf    = self:GetModel()
		self.NozzleGroup = self:FindBodygroupByName("nozzle")
	end

	local Flat = self:GetBodygroup(self.NozzleGroup) == 4

	if Flat then
		local Across = (Eye - Back):GetNormalized():Dot(self:GetRight()) ^ 2
		Wide = R * Lerp(Across, 1.15, 0.7)
	end

	ACF.DriveFlame(Fx, "Flame", self, Always or "Afterburner", Back, Out, Wide, Shown, Eye, Distance, Flat)
	ACF.DriveHeat(Fx, "Heat", Back + Out * R, Out, R, Heat, Distance)

	local Puff = Fx:Set("LightUp", (self.LightUp or 0) > CurTime() and "acf_afterburner_light" or nil, Back, Out)

	if Puff then
		Puff:SetControlPoint(0, Back)
		Puff:SetControlPoint(2, Vector(R, R, R))
	end

	-- The burner eats the soot, an engine smokes without it
	ACF.DriveSmoke(Fx, "Smoke", "acf_exhaust_trail", Back + Out * R * 2, Out, R, Soot, self:GetNW2Float("ACF_JetSmoke", 0) * Blow * (1 - Shown))
	ACF.DriveWash(Fx, "Wash", Back, Out, R * 4, R * 26, 760, Blow)

	return true
end
