include("shared.lua")

local ACF        = ACF
local LightColor = Color(255, 128, 48)
local FlareMat   = Material("sprites/orangeflare1")

-- Where the tail of a missile with a shape is, as far back as the shape is long
local function GetTail(Entity)
	return Vector(ACF.Projectiles.GetSize(Entity.Shape).x * -0.5)
end

local function RenderMotorLight(Entity)
	local Size = Entity:GetNW2Float("LightSize")

	if Size <= 0 then return end

	local Index = Entity:EntIndex()
	local Pos = Entity:GetPos() - Entity:GetForward() * 64

	ACF.RenderLight(Index, Size * 175, LightColor, Pos)
end

-- The beacon on the back of gun launched missiles
local function RenderFlare(Entity)
	local Size = Entity:GetNW2Float("FlareSize")

	if Size <= 0 or not Entity.Shape then return end

	render.SetMaterial(FlareMat)
	render.DrawSprite(Entity:LocalToWorld(GetTail(Entity)), Size, Size, color_white)
end

-- The motor of missiles that have a shape
local function UpdateMotorEffect(Entity)
	local Effect = Entity:GetNW2String("MotorEffect", "")

	if Effect == (Entity.MotorEffect or "") then return end

	if IsValid(Entity.Motor) then Entity.Motor:StopEmission() end

	Entity.MotorEffect = Effect
	Entity.Motor       = nil

	if Effect == "" or not Entity.Shape then return end

	Entity.Motor = CreateParticleSystem(Entity, Effect, PATTACH_ABSORIGIN_FOLLOW, 0, GetTail(Entity))
end

local function UpdateShape(Entity)
	local Shape = Entity:GetNW2String("Shape", "")

	if Shape == (Entity.Shape or "") then return end

	Entity.Shape = Shape ~= "" and Shape or nil

	if not Entity.Shape then return end

	local Half = ACF.Projectiles.GetSize(Shape) * 0.5

	Entity:SetRenderBounds(-Half, Half)
end

function ENT:Think()
	UpdateShape(self)
	UpdateMotorEffect(self)
end

function ENT:GetRenderMesh()
	if self.Shape then return ACF.Projectiles.GetRenderMesh(self.Shape) end
end

function ENT:Draw()
	self:DrawModel()

	RenderMotorLight(self)
	RenderFlare(self)
end
