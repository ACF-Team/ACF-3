include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

local EnableMatrix = FindMetaTable("Entity").EnableMatrix
local Unit = 12 -- hologram models are 12 units across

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

-- Stand ins for the piston and wheel while there's no real one
local function Stand(self, Key, Material, Color_)
	local Model = self[Key]

	if not IsValid(Model) then
		Model = ClientsideModel("models/holograms/hq_cylinder.mdl", RENDERGROUP_OPAQUE)
		Model:SetNoDraw(true)
		Model:SetMaterial(Material)
		if Color_ then Model:SetColor(Color_) end
		self[Key] = Model
	end

	return Model
end

local Tyre = Color(45, 45, 45)

function ENT:DrawStandIns()
	local Size = self:GetSize()
	if not Size then return end -- not networked yet

	local Turn = Swing(self)
	local Top  = Vector(0, 0, Size.z * 0.5)

	local Length = self:GetNW2Float("ACF_GearLength", 30)
	local Radius = self:GetNW2Float("ACF_GearDiameter", 16) * 0.5
	local Width  = self:GetNW2Float("ACF_GearWidth", 5)
	local Piston = self:GetNW2Float("ACF_GearPiston", 10)

	local Pose = Matrix()
	Pose:SetTranslation(self:GetPos())
	Pose:SetAngles(self:GetAngles())
	Pose:Translate(Top)
	Pose:Rotate(Turn)
	Pose:Translate(Vector(0, 0, -Length))

	-- Piston, up from the wheel's middle
	local P = Stand(self, "ACF_StandPiston", "phoenix_storms/metalset_1-2")
	local PM = Matrix()
	PM:Translate(Vector(0, 0, Piston * 0.5))
	PM:Scale(Vector(Size.x * 0.7 / Unit, Size.y * 0.7 / Unit, Piston / Unit))
	P:SetPos(Pose:GetTranslation()) P:SetAngles(Pose:GetAngles())
	P:EnableMatrix("RenderMultiply", PM)
	P:DrawModel()

	local W = Stand(self, "ACF_StandWheel", "phoenix_storms/car_tire", Tyre)
	local WM = Matrix()
	WM:Rotate(Angle(0, 0, 90))
	WM:Scale(Vector(Radius * 2 / Unit, Radius * 2 / Unit, Width / Unit))
	W:SetPos(Pose:GetTranslation()) W:SetAngles(Pose:GetAngles())
	W:EnableMatrix("RenderMultiply", WM)
	W:DrawModel()
end

function ENT:Draw(...)
	if self.Matrix then self:UpdateLeg() end

	BaseClass.Draw(self, ...)

	-- The real wheel and piston draw themselves once it's down
	if not self:GetNW2Bool("ACF_GearBuilt", false) then self:DrawStandIns() end
end

function ENT:OnRemove(...)
	if IsValid(self.ACF_StandPiston) then self.ACF_StandPiston:Remove() end
	if IsValid(self.ACF_StandWheel) then self.ACF_StandWheel:Remove() end

	return BaseClass.OnRemove and BaseClass.OnRemove(self, ...)
end
