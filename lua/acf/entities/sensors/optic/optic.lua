local ACF     = ACF
local Classes = ACF.Classes

-- Each optic's Thermal and NightVision tables are OpticSensor settings, described in lua/acf/optics/optics_sh.lua
-- MinFOV is the narrowest view, matching the vertical narrow field of view of a real sight of each generation
local Green = Vector(0.35, 1, 0.3) -- P43 phosphor
local White = Vector(0.8, 0.95, 1) -- P45 phosphor
local Yellow = Vector(0.6, 1, 0.2) -- Early converter tube phosphor

Classes.DefineClass("ACF.Sensors.Optic.Camera", "ACF.Sensors.Optic", function(CLASS)
	CLASS.Name       = "Optic"
	CLASS.ID         = "Optic"
	CLASS.Entity     = "acf_optic"
	CLASS.SpawnModel = "models/maxofs2d/camera.mdl"
	CLASS.Model      = "models/maxofs2d/camera.mdl" -- Of every generation
	CLASS.Preview    = { FOV = 100 }

	-- The optic entity's own settings, below the class description
	function CLASS.CreateMenu(Item, Menu, Ctx)
		local Zoom = { Min = Item.MinFOV } -- The zoom sliders stop at the generation's narrowest view

		for _, Name in ipairs({ "ZoomMin", "ZoomMax", "ZoomSpeed", "SlewMin", "SlewMax", "GimbalCone", "Priority" }) do
			ACF.Menu.AddField(Menu, Ctx, Name, (Name == "ZoomMin" or Name == "ZoomMax") and Zoom or nil)
		end
	end
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen0", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 0 Optic"
	CLASS.ID          = "Optic-Gen0"
	CLASS.Description = "An active infrared sight from the 1940s and 50s. It doesn't amplify light, so at night it only sees what an IR lamp lights, with a dim, blurry image. It has no thermal imager, so FLIR shows the same image as night vision."
	CLASS.Mass        = 60
	CLASS.Cost        = 2
	CLASS.MinFOV      = 8 -- The TPN-1 night sight's fixed 6 degree view
	CLASS.NightVision = { MaxGain = 1.5, Blur = 3, Grain = 0.2, Smudge = 0.5, Distortion = 0.5, Color = Yellow, Bloom = { 0.5, 1.8, 12, 12, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen1", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 1 Optic"
	CLASS.ID          = "Optic-Gen1"
	CLASS.Description = "A first generation sight. Night vision needs moonlight and is grainy with large halos. Thermal is coarse, noisy and striped."
	CLASS.Mass        = 40
	CLASS.Cost        = 5
	CLASS.MinFOV      = 3.4 -- The M60A3 TTS thermal sight's 5 by 2.58 degree narrow view
	CLASS.NightVision = { MaxGain = 4, Blur = 2, Grain = 0.16, Smudge = 0.4, Distortion = 0.3, Color = Green, Bloom = { 0.55, 1.6, 10, 10, 2 } }
	CLASS.Thermal     = { Rows = 240, Blur = 0.6, Grain = 0.02, Banding = 0.02, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen2", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 2 Optic"
	CLASS.ID          = "Optic-Gen2"
	CLASS.Description = "A second generation sight. Night vision works by starlight with less grain. Thermal is sharper and less noisy."
	CLASS.Mass        = 30
	CLASS.Cost        = 10
	CLASS.MinFOV      = 3 -- The Catherine-XP thermal camera's 3 by 2.25 degree narrow view
	CLASS.NightVision = { MaxGain = 16, Blur = 1.5, Grain = 0.06, Sparkle = 50, Smudge = 0.3, Distortion = 0.1, Color = Green, Bloom = { 0.65, 1.4, 8, 8, 2 } }
	CLASS.Thermal     = { Rows = 480, Blur = 0.5, Grain = 0.01, Banding = 0.008, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen3", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 3 Optic"
	CLASS.ID          = "Optic-Gen3"
	CLASS.Description = "A third generation sight. The most sensitive night vision, on a white screen. Thermal is sharp and almost free of noise."
	CLASS.Mass        = 20
	CLASS.Cost        = 20
	CLASS.MinFOV      = 2.45 -- The Catherine MP thermal camera's narrow view, 2.3 degrees across a 5:4 frame
	CLASS.NightVision = { MaxGain = 32, Blur = 1, Grain = 0.03, Sparkle = 80, Smudge = 0.2, Color = White, Bloom = { 0.65, 1.4, 8, 8, 2 } }
	CLASS.Thermal     = { Rows = 720, Blur = 0.5, Grain = 0.005, Bloom = { 0.6, 1, 2, 2, 2 } }
end)
