include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

local EnableMatrix = FindMetaTable("Entity").EnableMatrix
-- How far the leg has swung up, as a rotation about where it meets the airframe
local function Swing(self)
	local Extend = self:GetExtend()
	local Full   = ACF.LandingGearSwing[self:GetNW2String("ACF_GearSwing", "Backward")]

	if not Full or Extend >= 1 then return angle_zero, Extend end

	return Full * (self:GetNW2Float("ACF_GearSwingAngle", 90) / 90 * (1 - Extend)), Extend
end

function ENT:UpdateLeg()
	local Turn, Extend = Swing(self)
	local Scale = self.Matrix

	if Extend == self.ACF_DrawnExtend and Scale == self.ACF_DrawnScale then return end

	self.ACF_DrawnExtend, self.ACF_DrawnScale = Extend, Scale

	local Top = Vector(0, 0, self:GetSize().z * 0.5)
	local M = Matrix()

	M:Translate(Top)
	M:Rotate(Turn)
	M:Translate(-Top)
	M:Scale(Scale:GetScale())

	EnableMatrix(self, "RenderMultiply", M)
end

-- They go back to the size of its armor whenever that gets updated
function ENT:Think(...)
	if (self.NextBounds or 0) < RealTime() then
		self.NextBounds = RealTime() + 0.5

		local Reach = Vector(1, 1, 1) * (self:GetNW2Float("ACF_GearLength", 30) + self:GetNW2Float("ACF_GearReach", 0) + 20)

		self:SetRenderBounds(-Reach, Reach)
	end

	return BaseClass.Think(self, ...)
end

local FoldedPitch = -90
local StrutStages = 4

-- A rocket's leg, folded up against the body or out on its foot. The strut's tubes slide out of each other between the two
function ENT:DrawFoldingLeg()
	local Length = self:GetNW2Float("ACF_GearLength", 30)
	local Reach  = self:GetNW2Float("ACF_GearReach", 90)
	local Color_ = self:GetColor()
	local Skin   = self:GetSkin()
	local Pos    = self:GetPos()
	local Ang    = self:GetAngles()
	local Push   = self:GetNW2Float("ACF_GearPush", 0)

	local Span  = math.sqrt(Reach * Reach + Length * Length)
	local Girth = Span / 100
	local Down  = math.deg(math.atan2(Length, Reach))
	local Pitch = Lerp(self:GetExtend(), FoldedPitch, Down)
	local Long  = Span

	-- On the ground the foot pushes it up
	if Push > 0 then
		self.ACF_Push = Lerp(math.min(FrameTime() * 12, 1), self.ACF_Push or 0, Push)

		Pitch = math.deg(math.atan2(Length - self.ACF_Push, Reach))
		Long  = math.sqrt(Reach * Reach + (Length - self.ACF_Push) ^ 2)
	end

	local _, LegAng = LocalToWorld(vector_origin, Angle(Pitch, 0, 0), Pos, Ang)

	ACF.DrawAircraftModel("rocket_leg", Pos, LegAng, Long / 100, Girth, Girth, Color_, Skin)

	local FootPos, FootAng = LocalToWorld(Vector(Long, 0, 0), Angle(Push > 0 and -Pitch or -Down, 0, 0), Pos, LegAng)
	local Scale = self:GetNW2Float("ACF_GearDiameter", 16) / 16

	ACF.DrawAircraftModel("rocket_leg_foot", FootPos, FootAng, Scale, Scale, Scale, Color_, Skin)

	-- Strut, the fat end sits in the leg
	local Radius = 3.1 * Girth
	local Ball   = LocalToWorld(Vector(Long * 0.85, 0, Girth), angle_zero, Pos, LegAng)
	local Upper  = LocalToWorld(Vector(-6 * Girth, 0, Span * 0.5), angle_zero, Pos, Ang)
	local Dir    = Upper - Ball
	local Gap    = Dir:Length() - Radius * 2.4

	Dir:Normalize()

	local StrutAng = Dir:AngleEx(self:GetRight())
	StrutAng:RotateAroundAxis(StrutAng:Right(), -90)

	local Stage = Span * 0.29
	local Step  = math.max(Gap - Stage, 0) / (StrutStages - 1)

	ACF.DrawAircraftModel("rocket_leg_ball", Ball, StrutAng, Radius, Radius, Radius, Color_, Skin)

	for I = 0, StrutStages - 1 do
		local R = Radius * (0.95 - I * 0.1)

		ACF.DrawAircraftModel("rocket_leg_strut", Ball + Dir * (Radius * 2.4 + Step * I), StrutAng, R, R, math.min(Stage, Gap) / 10, Color_, Skin)
	end
end

local Groups = {}

-- Stand ins for the leg and wheel while there's no real one
function ENT:DrawStandIns()
	local Size = self:GetSize()
	if not Size then return end -- not networked yet

	local Turn = Swing(self)
	local Top  = Vector(0, 0, Size.z * 0.5)

	local Length = self:GetNW2Float("ACF_GearLength", 30)
	local Radius = self:GetNW2Float("ACF_GearDiameter", 16) * 0.5
	local Width  = self:GetNW2Float("ACF_GearWidth", 5) / 5.12

	local Pose = Matrix()
	Pose:SetTranslation(self:GetPos())
	Pose:SetAngles(self:GetAngles())
	Pose:Translate(Top)
	Pose:Rotate(Turn)
	Pose:Translate(Vector(0, 0, -Length))

	local Pos, Ang = Pose:GetTranslation(), Pose:GetAngles()

	ACF.DrawGearLeg(self, Pos, Ang, 0, Size.x * 0.7, Length - Size.z * 0.936)

	Groups[1] = self:GetNW2Int("ACF_GearTyres", 0)
	local WheelPos, WheelAng = ACF.PoseGearWheel(self, Pos, Ang, 0)

	ACF.DrawAircraftModel("gear_wheel", WheelPos, WheelAng, Radius / 8, Width, Radius / 8, self:GetColor(), 0, Groups)
end

function ENT:Draw(...)
	if self.Matrix then self:UpdateLeg() end

	BaseClass.Draw(self, ...)

	if self:GetNW2Float("ACF_GearReach", 0) > 0 then self:DrawFoldingLeg() return end

	-- The real wheel and piston draw themselves once it's down
	if not self:GetNW2Bool("ACF_GearBuilt", false) then self:DrawStandIns() end
end
