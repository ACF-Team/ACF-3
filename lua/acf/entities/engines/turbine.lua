local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Engines.Turbine", "ACF.Engines.BaseEngine", function(CLASS, BASE)
	CLASS.Name        = "Gas Turbine"
	CLASS.Description = "#acf.descs.engines.turbine"
	CLASS.EngineTypes = { "ACF.EngineTypes.Turbine" }
	-- Footprint in m by kW, fitted to 12 APUs and turboshafts of 75 to 1210 kW, rms 11%
	CLASS.SizeLaw     = { 0.362, 0.134 }
	-- Geared, with the recuperator and reduction gearbox of the AGT1500, 1.4 times the fitted footprint at
	-- its power
	CLASS.SizeFactor  = 1.4

	MENU_FIELD("ACF.EngineTypes.BaseEngineType", "EngineType", { OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.EngineTypes.Turbine" })
	MENU_FIELD("Boolean", "Geared", { Default = false })

	function CLASS:GetFootprint(Size)
		return BASE.GetFootprint(self, Size) * (self.Geared and self.SizeFactor or 1)
	end

	function CLASS:GetName(Size)
		return ("%d kW %s%s"):format(Size, self.Name, self.Geared and " (Geared)" or "")
	end

	function CLASS:GetStatsKey()
		return BASE.GetStatsKey(self) .. (self.Geared and "|Geared" or "")
	end
end)

do -- Gas Turbine
	Classes.DefineClass("ACF.Engines.GT", "ACF.Engines.Turbine", function(CLASS)
		CLASS.Name      = "Gas Turbine"
		CLASS.Order     = 1
		CLASS.Model     = { Model = "models/engines/gasturbine_m.mdl", Footprint = 1.276, Volume = 1.1781, FOV = 100 }
		CLASS.Sounds    = {
			{ Size = 228, Sound = "acf_base/engines/turbine_small.wav", Sounds = { Turbine = "acf_base/engines/turbine_small.wav" } },
			{ Size = 485, Sound = "acf_base/engines/turbine_medium.wav", Sounds = { Turbine = "acf_base/engines/turbine_medium.wav" } },
			{ Size = 1083, Sound = "acf_base/engines/turbine_large.wav", Sounds = { Turbine = "acf_base/engines/turbine_large.wav" } },
		}

		-- Up to the Abrams' AGT1500
		MENU_FIELD("Number", "Power", { Min = 128, Max = 1120, Default = 485, Decimals = 0 })
	end)
end

do -- Transaxial Gas Turbine
	Classes.DefineClass("ACF.Engines.GT-T", "ACF.Engines.Turbine", function(CLASS)
		CLASS.Name      = "Transaxial Gas Turbine"
		CLASS.Order     = 2
		CLASS.IsTrans   = true -- Driveshaft out of the side
		CLASS.Model     = { Model = "models/engines/turbine_m.mdl", Footprint = 0.982, Volume = 0.5118, FOV = 75 }
		CLASS.Sounds    = {
			{ Size = 128, Sound = "acf_base/engines/turbine_small.wav", Sounds = { Turbine = "acf_base/engines/turbine_small.wav" } },
			{ Size = 272, Sound = "acf_base/engines/turbine_medium.wav", Sounds = { Turbine = "acf_base/engines/turbine_medium.wav" } },
			{ Size = 591, Sound = "acf_base/engines/turbine_large.wav", Sounds = { Turbine = "acf_base/engines/turbine_large.wav" } },
		}

		-- Down to the legacy small geared turbine it converts, up to the Abrams' AGT1500
		MENU_FIELD("Number", "Power", { Min = 116, Max = 1120, Default = 272, Decimals = 0 })
	end)
end
