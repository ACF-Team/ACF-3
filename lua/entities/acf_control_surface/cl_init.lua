include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

-- The scalable base's own EnableMatrix keeps only the scale, this one has a rotation in it too
local EnableMatrix = FindMetaTable("Entity").EnableMatrix

-- Turns the model about its hinge. The armor and physics stay where they are, the lift is worked out from the angle
function ENT:UpdateHinge()
	local Deflection = self:GetDeflection()
	local Scale      = self.Matrix
	local Fold       = self:GetFold()
	local Width      = self:GetNW2Float("ACF_GridWidth", 0)

	if Deflection == self.ACF_DrawnDeflection and Scale == self.ACF_DrawnScale and Width == self.ACF_DrawnWidth and Fold == self.ACF_DrawnFold then return end

	self.ACF_DrawnDeflection, self.ACF_DrawnScale, self.ACF_DrawnWidth, self.ACF_DrawnFold = Deflection, Scale, Width, Fold

	local Size  = self:GetSize()
	local Hinge = Size.x * (0.5 - self:GetNW2Float("ACF_Hinge", 0))
	local M     = Matrix()

	-- About the pin in its arms
	if Fold > 0 then
		local Pin = Vector(0, Size.y * -0.43, 0)

		M:Translate(Pin)
		M:Rotate(Angle(0, 90 * Fold, 0))
		M:Translate(-Pin)
	end

	M:Translate(Vector(Hinge, 0, 0))
	M:Rotate(Angle(-Deflection, 0, 0))
	M:Translate(Vector(-Hinge, 0, 0))

	local Factor = Scale:GetScale()

	-- The model is 30 wide, the armor of a grid fin is only a plate along its middle
	if Width > 0 then Factor.z = Width / 30 end

	M:Scale(Factor)

	EnableMatrix(self, "RenderMultiply", M)
end

-- They go back to the size of its armor whenever that gets updated
function ENT:Think(...)
	local Size = self:GetSize()

	if Size and (self.NextBounds or 0) < RealTime() then
		self.NextBounds = RealTime() + 0.5

		local Width = self:GetNW2Float("ACF_GridWidth", 0)
		local Reach = Width > 0 and Vector(1, 1, 1) * math.max(Size.y, Width) or Vector(0, 0, Size.x)
		local Half  = Size * 0.5 + Reach

		self:SetRenderBounds(-Half, Half)
	end

	return BaseClass.Think(self, ...)
end

function ENT:Draw(...)
	if self.Matrix then self:UpdateHinge() end

	BaseClass.Draw(self, ...)
end
