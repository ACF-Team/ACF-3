include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local abs, max, min = math.abs, math.max, math.min

local Models = {}

-- One blade and one disc model shared by every propeller, drawn by hand
local function GetModel(Name, Path)
	local Model = Models[Name]

	if not IsValid(Model) then
		Model = ClientsideModel(Path, RENDERGROUP_BOTH)
		Model:SetNoDraw(true)
		Model:SetMaterial("phoenix_storms/metalset_1-2")
		Models[Name] = Model
	end

	return Model
end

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

	return BaseClass.Think(self, ...)
end

local BladeScale = Vector()
local DiscScale  = Vector()

function ENT:DrawTranslucent(...)
	BaseClass.Draw(self, ...)

	local D      = self:GetNW2Float("ACF_PropDiameter", 72)
	local Blades = self:GetNW2Int("ACF_PropBlades", 2)
	local Pitch  = self:GetNW2Float("ACF_PropPitch", 14)
	local RPM    = abs(self:GetNW2Float("ACF_PropRPM", 0))
	local Radius = D * 0.5
	local Root   = max(D * 0.12, 3) * 0.4
	local Length = Radius - Root
	local Pos    = self:GetPos()
	local Up     = self:GetUp()

	-- Blades blur out as it spins up
	local Blur = math.Clamp((RPM - 300) / 1500, 0, 0.85)
	local Blade = GetModel("Blade", "models/holograms/cube.mdl")
	local Scale = Matrix()

	BladeScale:SetUnpacked(Length / 12, D * 0.0625 / 12, D * 0.012 / 12)
	Scale:Scale(BladeScale)
	Blade:EnableMatrix("RenderMultiply", Scale)

	render.SetBlend(1 - Blur)

	for I = 1, Blades do
		local Ang = self:GetAngles()

		Ang:RotateAroundAxis(Up, (self.SpinAngle or 0) + I * 360 / Blades)
		Ang:RotateAroundAxis(Ang:Forward(), Pitch)

		Blade:SetRenderOrigin(Pos + Ang:Forward() * (Root + Length * 0.5))
		Blade:SetRenderAngles(Ang)
		Blade:SetupBones()
		Blade:DrawModel()
	end

	if Blur > 0 then
		local Disc = GetModel("Disc", "models/holograms/hq_cylinder.mdl")
		local DiscMatrix = Matrix()

		DiscScale:SetUnpacked(D / 12, D / 12, min(D * 0.01, 1) / 12)
		DiscMatrix:Scale(DiscScale)
		Disc:EnableMatrix("RenderMultiply", DiscMatrix)
		Disc:SetRenderOrigin(Pos)
		Disc:SetRenderAngles(self:GetAngles())
		Disc:SetupBones()

		render.SetBlend(Blur * 0.25)
		Disc:DrawModel()
	end

	render.SetBlend(1)

	-- The shroud round a ducted fan
	if self:GetNW2Bool("ACF_PropDucted", false) then
		local Duct = GetModel("Duct", "models/holograms/hq_tube.mdl")
		local DuctMatrix = Matrix()

		DiscScale:SetUnpacked(D * 1.06 / 12, D * 1.06 / 12, D * 0.3 / 12)
		DuctMatrix:Scale(DiscScale)
		Duct:EnableMatrix("RenderMultiply", DuctMatrix)
		Duct:SetRenderOrigin(Pos)
		Duct:SetRenderAngles(self:GetAngles())
		Duct:SetupBones()
		Duct:DrawModel()
	end
end
