include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

-- The scalable base's own EnableMatrix keeps only the scale, this one has a rotation in it too
local EnableMatrix = FindMetaTable("Entity").EnableMatrix

-- Turns the model about its hinge. The armor and physics stay where they are, the lift is worked out from the angle
function ENT:UpdateHinge()
	local Deflection = self:GetDeflection()
	local Scale      = self.Matrix

	if Deflection == self.ACF_DrawnDeflection and Scale == self.ACF_DrawnScale then return end

	self.ACF_DrawnDeflection, self.ACF_DrawnScale = Deflection, Scale

	local Size  = self:GetSize()
	local Hinge = Size.x * (0.5 - self:GetNW2Float("ACF_Hinge", 0))
	local M     = Matrix()

	M:Translate(Vector(Hinge, 0, 0))
	M:Rotate(Angle(-Deflection, 0, 0))
	M:Translate(Vector(-Hinge, 0, 0))
	M:Scale(Scale:GetScale())

	EnableMatrix(self, "RenderMultiply", M)

	local Reach = Vector(0, 0, Size.x)
	local Mins, Maxs = self:GetCollisionBounds()

	self:SetRenderBounds(Mins - Reach, Maxs + Reach)
end

function ENT:Draw(...)
	if self.Matrix then self:UpdateHinge() end

	BaseClass.Draw(self, ...)
end
