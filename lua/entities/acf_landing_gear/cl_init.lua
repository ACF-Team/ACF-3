include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

local EnableMatrix = FindMetaTable("Entity").EnableMatrix
-- How far the leg has swung up, as a rotation about where it meets the airframe
local function Swing(self)
	local Extend = self:GetExtend()
	local Full   = ACF.LandingGearSwing[self:GetNW2String("ACF_GearSwing", "Backward")]

	if not Full or Extend >= 1 then return angle_zero, Extend end

	return Full * (1 - Extend), Extend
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

	local Reach = Vector(1, 1, 1) * (self:GetNW2Float("ACF_GearLength", 30) + 20)

	self:SetRenderBounds(-Reach, Reach)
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
	ACF.DrawAircraftModel("gear_wheel", Pos, Ang, Radius / 8, Width, Radius / 8, self:GetColor(), 0, Groups)
end

function ENT:Draw(...)
	if self.Matrix then self:UpdateLeg() end

	BaseClass.Draw(self, ...)

	-- The real wheel and piston draw themselves once it's down
	if not self:GetNW2Bool("ACF_GearBuilt", false) then self:DrawStandIns() end
end
