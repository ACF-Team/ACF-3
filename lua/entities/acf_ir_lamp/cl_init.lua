include("shared.lua")

-- Light of acf_ir_lamp entities, unseen by bare eyes: a night vision view sees what each lamp lights, and night vision or thermal sees a glare from any lamp shining near it
local ACF    = ACF
local Optics = ACF.Optics

Optics.LampGlareSize  = 0.012 -- Glare sprite size per unit of distance, so it covers the same part of the view however far away it is
Optics.LampGlareNight = 2 -- Glare size multiplier in night vision, whose processing dims the sprite
Optics.LampGlareRange = 4 -- How many times its lighting range a lamp's glare is seen from
Optics.LampSpill      = 1.5 -- Beam widths past the edge of its beam where a lamp's glare fades out
Optics.LampTexture    = "effects/flashlight001"

local Glow    = Material("sprites/light_glow02_add") -- Depth tested, so whatever stands in front of the lens hides the glare
local Class   = ACF.Classes.GetTypeByName("ACF.Components.IRLamp")
local Lamps   = {} -- Lamp -> true, for every lamp on the client
local Lit     = {} -- Lamp -> true, for every lit lamp while the local player looks through night vision or thermal
local Lights  = {} -- Lamp -> the projected texture lighting its beam while the local player looks through night vision

-- Turns off the lights made by the previous copy of this file
if Optics.StopLamps then Optics.StopLamps() end

function ENT:Initialize()
	Lamps[self] = true
end

function ENT:OnRemove()
	Lamps[self] = nil
end

local function CreateLight()
	local Light = ProjectedTexture()

	Light:SetTexture(Optics.LampTexture)
	Light:SetFOV(Class.BeamWidth)
	Light:SetNearZ(8)
	Light:SetFarZ(Class.Range * ACF.MeterToInch)
	Light:SetBrightness(Class.Brightness)
	Light:SetEnableShadows(true)

	return Light
end

local function RemoveLight(Lamp)
	Lights[Lamp]:Remove()
	Lights[Lamp] = nil
end

-- Refreshed a few times a second, near infrared lights the scene only in night vision, thermal sees just the glare
timer.Create("ACF IR Lamps", 0.2, 0, function()
	local Modes = Optics.Modes
	local Mode  = Optics.ViewMode or Modes.Off
	local Found = {}

	if Mode ~= Modes.Off then
		for Lamp in pairs(Lamps) do
			if not Lamp:IsDormant() and Lamp:GetNW2Bool("ACF_LampLit") then
				Found[Lamp] = true
			end
		end
	end

	Lit = Found

	for Lamp in pairs(Lights) do
		if Mode ~= Modes.NightVision or not Found[Lamp] then RemoveLight(Lamp) end
	end

	if Mode ~= Modes.NightVision then return end

	for Lamp in pairs(Found) do
		if not Lights[Lamp] then Lights[Lamp] = CreateLight() end
	end
end)

-- Projected textures stay where they were last updated, so they follow their lamps every frame
hook.Add("Think", "ACF IR Lamps", function()
	for Lamp, Light in pairs(Lights) do
		if IsValid(Lamp) then
			Light:SetPos(Lamp:GetLens())
			Light:SetAngles(Lamp:GetAngles())
			Light:Update()
		end
	end
end)

-- Full inside its beam, fading out past its edge and with distance, nothing from behind
local function GetGlare(Lamp, Lens, Eye)
	local Offset   = Eye - Lens
	local Distance = Offset:Length()
	local Reach    = Class.Range * ACF.MeterToInch * Optics.LampGlareRange

	if Distance >= Reach or Distance == 0 then return 0, Distance end

	local Angle = math.deg(math.acos(math.Clamp(Lamp:GetForward():Dot(Offset / Distance), -1, 1)))

	if Angle >= 90 then return 0, Distance end

	local Beam = math.Clamp(1 - (Angle - Class.BeamWidth * 0.5) / (Class.BeamWidth * Optics.LampSpill), 0, 1)

	return Beam * (1 - Distance / Reach), Distance
end

hook.Add("PostDrawTranslucentRenderables", "ACF IR Lamps", function(Depth, Skybox, Skybox3D)
	if Depth or Skybox or Skybox3D or not next(Lit) then return end

	local Eye   = EyePos()
	local Scale = Optics.ViewMode == Optics.Modes.NightVision and Optics.LampGlareNight or 1

	render.SetMaterial(Glow)

	for Lamp in pairs(Lit) do
		if IsValid(Lamp) then
			local Lens            = Lamp:GetLens()
			local Glare, Distance = GetGlare(Lamp, Lens, Eye)

			if Glare > 0 then
				local Size = math.max(Lamp:BoundingRadius() * 1.5, Distance * Optics.LampGlareSize) * Glare * Scale

				render.DrawSprite(Lens, Size, Size)
				render.DrawSprite(Lens, Size * 0.4, Size * 0.4) -- A hot core inside the halo
			end
		end
	end
end)

function Optics.StopLamps()
	timer.Remove("ACF IR Lamps")
	hook.Remove("Think", "ACF IR Lamps")
	hook.Remove("PostDrawTranslucentRenderables", "ACF IR Lamps")

	for Lamp in pairs(Lights) do RemoveLight(Lamp) end
end
