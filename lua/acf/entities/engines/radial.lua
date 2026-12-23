local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Engines.Radial", "ACF.Engines.BaseEngine", function(CLASS)
	CLASS.Name        = "Radial Engine"
	CLASS.Description = "#acf.descs.engines.radial"
	CLASS.EngineTypes = { "ACF.EngineTypes.Radial", "ACF.EngineTypes.GenericDiesel" }
	-- Diameter in m by litre, fitted to the Warner Scarab, Continental R-670 and Jacobs R-755 within 1%
	CLASS.SizeLaw     = { 0.515, 0.306 }

	MENU_FIELD("ACF.EngineTypes.BaseEngineType", "EngineType", { OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.EngineTypes.Radial" })
end)

do -- Radial 7
	Classes.DefineClass("ACF.Engines.R7", "ACF.Engines.Radial", function(CLASS)
		CLASS.Name       = "Radial 7"
		CLASS.Order      = 1
		CLASS.Cylinders  = 7
		CLASS.MassFactor = 0.6 -- Lightens a diesel radial, still an aero engine; the Radial type ignores it
		CLASS.Model      = { Model = "models/engines/radial7m.mdl", Footprint = 0.963, Volume = 0.3295, FOV = 105 }
		CLASS.Sounds     = {
			{ Size = 3.80, Sound = "acf_base/engines/r7_petrolsmall.wav", Sounds = { GenericDiesel = "acf_base/engines/r7_petrolmedium.wav", Radial = "acf_base/engines/r7_petrolsmall.wav" } },
			{ Size = 9.38, Sound = "acf_base/engines/r7_petrolmedium.wav", Sounds = { GenericDiesel = "acf_base/engines/r7_petrolmedium.wav", Radial = "acf_base/engines/r7_petrolmedium.wav" } },
			{ Size = 24.00, Sound = "acf_base/engines/r7_petrollarge.wav", Sounds = { GenericDiesel = "acf_base/engines/r7_petrolmedium.wav", Radial = "acf_base/engines/r7_petrollarge.wav" } },
		}

		MENU_FIELD("Number", "Displacement", { Min = 3.80, Max = 24.00, Default = 9.50, Decimals = 2 })
	end)
end
