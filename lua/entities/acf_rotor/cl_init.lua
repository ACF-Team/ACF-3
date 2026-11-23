include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local abs, min, max, sin, cos, rad = math.abs, math.min, math.max, math.sin, math.cos, math.rad

local Models = {}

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
	local RPM  = self:GetNW2Float("ACF_RotorRPM", 0)
	local Spin = self:GetNW2Int("ACF_RotorSpin", 1)

	self.SpinAngle = ((self.SpinAngle or 0) + RPM * 6 * Spin * FrameTime()) % 360

	local D = self:GetNW2Float("ACF_RotorDiameter", 302)

	if D ~= self.DrawnDiameter then
		self.DrawnDiameter = D

		local R = D * 0.5
		self:SetRenderBounds(Vector(-R, -R, -R * 0.25), Vector(R, R, R * 0.25))
	end

	return BaseClass.Think(self, ...)
end

local BladeScale = Vector()
local DiscScale  = Vector()

function ENT:DrawTranslucent(...)
	BaseClass.Draw(self, ...)

	local D      = self:GetNW2Float("ACF_RotorDiameter", 302)
	local Chord  = self:GetNW2Float("ACF_RotorChord", 7)
	local Blades = self:GetNW2Int("ACF_RotorBlades", 2)
	local Pitch  = self:GetNW2Float("ACF_RotorCollective", 0)
	local RPM    = abs(self:GetNW2Float("ACF_RotorRPM", 0))
	local TiltX  = rad(self:GetNW2Float("ACF_RotorTiltX", 0))
	local TiltY  = rad(self:GetNW2Float("ACF_RotorTiltY", 0))
	local Coning = rad(self:GetNW2Float("ACF_RotorConing", 0))
	local Radius = D * 0.5
	local Root   = max(D * 0.05, 4) * 0.4
	local Length = Radius - Root
	local Pos    = self:GetPos()
	local Up     = self:GetUp()
	local Fwd    = self:GetForward()
	local Left   = -self:GetRight()

	-- Big slow rotors stay visible longer than props before they blur
	local Blur  = math.Clamp((RPM - 150) / 600, 0, 0.8)
	local Blade = GetModel("Blade", "models/holograms/cube.mdl")
	local Scale = Matrix()

	BladeScale:SetUnpacked(Length / 12, Chord / 12, max(Chord * 0.12, 0.5) / 12)
	Scale:Scale(BladeScale)
	Blade:EnableMatrix("RenderMultiply", Scale)

	render.SetBlend(1 - Blur)

	for I = 1, Blades do
		local Psi = rad((self.SpinAngle or 0) + I * 360 / Blades)
		local C, S = cos(Psi), sin(Psi)

		-- The disc leans the way the thrust does, so the blade is low on that side
		local Flap = Coning - (TiltX * C + TiltY * S)
		local Dir  = (Fwd * C + Left * S) * cos(Flap) + Up * sin(Flap)
		local Ang  = Dir:Angle()

		Ang:RotateAroundAxis(Dir, Pitch)

		Blade:SetRenderOrigin(Pos + Dir * (Root + Length * 0.5))
		Blade:SetRenderAngles(Ang)
		Blade:SetupBones()
		Blade:DrawModel()
	end

	if Blur > 0 then
		local Disc = GetModel("Disc", "models/holograms/hq_cylinder.mdl")
		local DiscMatrix = Matrix()
		local Normal  = (Up + Fwd * TiltX + Left * TiltY):GetNormalized()
		local Along   = (Fwd - Normal * Fwd:Dot(Normal)):GetNormalized()
		local DiscAng = Along:AngleEx(Normal)

		DiscScale:SetUnpacked(D / 12, D / 12, min(D * 0.004, 1) / 12)
		DiscMatrix:Scale(DiscScale)
		Disc:EnableMatrix("RenderMultiply", DiscMatrix)
		Disc:SetRenderOrigin(Pos + Normal * Radius * sin(Coning))
		Disc:SetRenderAngles(DiscAng)
		Disc:SetupBones()

		render.SetBlend(Blur * 0.2)
		Disc:DrawModel()
	end

	render.SetBlend(1)
end
