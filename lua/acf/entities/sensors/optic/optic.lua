local ACF     = ACF
local Classes = ACF.Classes

-- Each optic's Thermal and NightVision tables are OpticSensor settings, described in lua/acf/optics/optics_sh.lua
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
	function CLASS.CreateMenu(_, Menu, Ctx)
		for _, Name in ipairs({ "ZoomMin", "ZoomMax", "ZoomSpeed", "SlewMin", "SlewMax", "GimbalCone", "Priority" }) do
			ACF.Menu.AddField(Menu, Ctx, Name)
		end
	end
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen0", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 0 Optic"
	CLASS.ID          = "Optic-Gen0"
	CLASS.Description = "An active infrared sight of the late Second World War and early Cold War. Its image converter tube doesn't amplify light, so it sees only what an IR lamp lights, which it needs to see anything at night, and the image is dim, soft and warped at the edges with heavy halos around lights. Without a thermal imager, its FLIR and night vision inputs both show the same image."
	CLASS.Mass        = 60
	CLASS.Cost        = 2
	CLASS.NightVision = { MaxGain = 1.5, Blur = 3, Grain = 0.2, Distortion = 0.5, Color = Yellow, Bloom = { 0.5, 1.8, 12, 12, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen1", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 1 Optic"
	CLASS.ID          = "Optic-Gen1"
	CLASS.Description = "A first generation sight. Its image intensifier needs moonlight to see much, with grain, blurry warped edges and wide halos around lights. Its thermal imager scans the scene with a single row of detectors, so the image is coarse, noisy and striped."
	CLASS.Mass        = 40
	CLASS.Cost        = 5
	CLASS.NightVision = { MaxGain = 8, Blur = 2, Grain = 0.16, Distortion = 0.3, Color = Green, Bloom = { 0.55, 1.6, 10, 10, 2 } }
	CLASS.Thermal     = { Rows = 240, Blur = 0.6, Grain = 0.02, Banding = 0.02, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen2", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 2 Optic"
	CLASS.ID          = "Optic-Gen2"
	CLASS.Description = "A second generation sight. A microchannel plate lets its image intensifier see by starlight, with less grain and distortion. Its thermal imager scans several rows of detectors at once for a sharper, quieter image."
	CLASS.Mass        = 30
	CLASS.Cost        = 10
	CLASS.NightVision = { MaxGain = 16, Blur = 1.5, Grain = 0.12, Distortion = 0.1, Color = Green, Bloom = { 0.65, 1.4, 8, 8, 2 } }
	CLASS.Thermal     = { Rows = 480, Blur = 0.5, Grain = 0.01, Banding = 0.008, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen3", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 3 Optic"
	CLASS.ID          = "Optic-Gen3"
	CLASS.Description = "A third generation sight. Its gallium arsenide image intensifier is the most sensitive, with fine grain on a white phosphor and auto-gating that keeps halos small. Its thermal imager is a staring array, sharp and nearly free of noise."
	CLASS.Mass        = 20
	CLASS.Cost        = 20
	CLASS.NightVision = { MaxGain = 32, Blur = 1, Grain = 0.08, Color = White, Bloom = { 0.75, 1, 4, 4, 2 } }
	CLASS.Thermal     = { Rows = 720, Blur = 0.5, Grain = 0.005, Bloom = { 0.6, 1, 2, 2, 2 } }
end)
