local ACF     = ACF
local Classes = ACF.Classes

-- Each optic's Thermal and NightVision tables are OpticSensor settings, described in lua/acf/optics/optics_sh.lua
-- MinFOV is the narrowest view, matching the vertical narrow field of view of a real sight of each generation
-- Lens is the model's main window in its head's space, where the view starts, TiltAxis the height a tilting head turns about
local Green = Vector(0.35, 1, 0.3) -- P43 phosphor
local Yellow = Vector(0.6, 1, 0.2) -- Early converter tube phosphor

Classes.DefineClass("ACF.Sensors.Optic.Camera", "ACF.Sensors.Optic", function(CLASS)
	CLASS.Name       = "Optic"
	CLASS.ID         = "Optic"
	CLASS.Entity     = "acf_optic"
	CLASS.SpawnModel = "models/acf/optics/optic_gen2.mdl"
	CLASS.Model      = "models/acf/optics/optic_gen2.mdl"
	CLASS.Preview    = { FOV = 100 }

	-- The optic entity's own settings, below the class description
	function CLASS.CreateMenu(Item, Menu, Ctx)
		local Zoom = { Min = Item.MinFOV } -- The zoom sliders stop at the generation's narrowest view

		for _, Name in ipairs({ "ZoomMin", "ZoomMax", "ZoomSpeed", "SlewMin", "SlewMax", "GimbalCone", "MinElevation", "MaxElevation", "MinAzimuth", "MaxAzimuth", "Priority" }) do
			ACF.Menu.AddField(Menu, Ctx, Name, (Name == "ZoomMin" or Name == "ZoomMax") and Zoom or nil)
		end
	end
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen0", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 0 Optic"
	CLASS.ID          = "Optic-Gen0"
	CLASS.Description = "#acf.descs.sensors.optic.camera.gen0"
	CLASS.Model       = "models/acf/optics/optic_gen0.mdl" -- The TPN-1 night sight
	CLASS.Mass        = 60
	CLASS.Cost        = 2
	CLASS.MinFOV      = 8 -- The TPN-1 night sight's fixed 6 degree view
	CLASS.Lens        = Vector(6, 0, 6.6)
	CLASS.NightVision = { MaxGain = 1.5, Blur = 3, Grain = 0.2, Smudge = 0.5, Distortion = 0.5, Color = Yellow, Bloom = { 0.5, 1.8, 12, 12, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen1", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 1 Optic"
	CLASS.ID          = "Optic-Gen1"
	CLASS.Description = "#acf.descs.sensors.optic.camera.gen1"
	CLASS.Model       = "models/acf/optics/optic_gen1.mdl" -- The M1's gunner's primary sight
	CLASS.Mass        = 40
	CLASS.Cost        = 5
	CLASS.MinFOV      = 3.4 -- The M60A3 TTS thermal sight's 5 by 2.58 degree narrow view
	CLASS.Lens        = Vector(8, 3.2, 6.4)
	CLASS.NightVision = { MaxGain = 4, Blur = 2, Grain = 0.16, Smudge = 0.4, Distortion = 0.3, Color = Green, Bloom = { 0.55, 1.6, 10, 10, 2 } }
	CLASS.Thermal     = { Rows = 240, Blur = 0.6, Grain = 0.02, Banding = 0.02, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen2", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 2 Optic"
	CLASS.ID          = "Optic-Gen2"
	CLASS.Description = "#acf.descs.sensors.optic.camera.gen2"
	CLASS.Model       = "models/acf/optics/optic_gen2.mdl" -- The PERI-R17A2 commander's sight
	CLASS.Mass        = 30
	CLASS.Cost        = 10
	CLASS.MinFOV      = 3 -- The Catherine-XP thermal camera's 3 by 2.25 degree narrow view
	CLASS.Lens        = Vector(6.5, -2, 11.3)
	CLASS.NightVision = { MaxGain = 16, Blur = 1.5, Grain = 0.06, Sparkle = 50, Smudge = 0.3, Distortion = 0.1, Color = Green, Bloom = { 0.65, 1.4, 8, 8, 2 } }
	CLASS.Thermal     = { Rows = 480, Blur = 0.5, Grain = 0.01, Banding = 0.008, Bloom = { 0.6, 1, 2, 2, 2 } }
end)

Classes.DefineClass("ACF.Sensors.Optic.Camera.Gen3", "ACF.Sensors.Optic.Camera", function(CLASS)
	CLASS.Name        = "Gen 3 Optic"
	CLASS.ID          = "Optic-Gen3"
	CLASS.Description = "#acf.descs.sensors.optic.camera.gen3"
	CLASS.Model       = "models/acf/optics/optic_gen3.mdl" -- The SEOSS 300 sensor head
	CLASS.Mass        = 20
	CLASS.Cost        = 20
	CLASS.MinFOV      = 2.45 -- The Catherine MP thermal camera's narrow view, 2.3 degrees across a 5:4 frame
	CLASS.Lens        = Vector(6, 1.2, 9.7)
	CLASS.TiltAxis    = 9.4 -- The sensor bone
	CLASS.NightVision = { MaxGain = 32, Blur = 1, Grain = 0.03, Sparkle = 80, Smudge = 0.2, Color = Green, Bloom = { 0.65, 1.4, 8, 8, 2 } }
	CLASS.Thermal     = { Rows = 720, Blur = 0.5, Grain = 0.005, Bloom = { 0.6, 1, 2, 2, 2 } }
end)
