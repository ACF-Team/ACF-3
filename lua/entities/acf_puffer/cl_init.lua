include("shared.lua")

DEFINE_BASECLASS("acf_base_scalable")

ENT.RenderGroup = RENDERGROUP_BOTH

local Glow = Material("sprites/light_glow02_add")
local Haze = Color(220, 230, 255, 60)

function ENT:DrawTranslucent(...)
	BaseClass.DrawTranslucent(self, ...)

	local Puff = self:GetNW2Float("ACF_PufferThrust", 0)
	if Puff == 0 then return end

	-- Blows out the opposite way to the push
	local Out = self:GetPos() - self:GetUp() * (Puff > 0 and 6 or -6)

	render.SetMaterial(Glow)
	render.DrawSprite(Out, 14 * math.abs(Puff), 14 * math.abs(Puff), Haze)
end
