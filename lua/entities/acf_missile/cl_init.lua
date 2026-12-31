include("shared.lua")

local ACF        = ACF
local LightColor = Color(255, 128, 48)
local FlareMat   = Material("sprites/orangeflare1")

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

	if Size <= 0 then return end

	-- nil until the model loads, or forever if the client doesnt have it
	local Exhaust = Entity:GetAttachment(1)
	if not Exhaust then return end

	render.SetMaterial(FlareMat)
	render.DrawSprite(Exhaust.Pos, Size, Size, color_white)
end

function ENT:Draw()
	self:DrawModel()

	RenderMotorLight(self)
	RenderFlare(self)
end
