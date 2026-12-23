local ACF     = ACF
local Classes = ACF.Classes

-- Missile and targeting radars are one group. What a radar detects is per entity, driven by the
-- DetectMissiles and DetectContraptions flags, rather than baked into a separate class tree.
Classes.DefineClass("ACF.Sensors.Radar.Standard", "ACF.Sensors.Radar", function(CLASS)
	CLASS.Name        = "Radar"
	CLASS.ID          = "Radar"
	CLASS.Entity      = "acf_radar"
	CLASS.SpawnModel  = "models/radar/radar_sml.mdl"
	CLASS.LimitConVar = {
		Name          = "_acf_radar",
		Amount        = 6,
		LegacyDefault = 4,
		Text          = "Maximum amount of ACF radars a player can create."
	}

	-- Radars count against both this and the shared sensor limit, see acf_radar's ACF_CheckSpawnLimit
	Classes.AddSboxLimit(CLASS.LimitConVar)

	local Text            = "acf.menu.components.radar_stats"
	local SizeColor       = Color(255, 0, 0)
	local FormulaText     = "#acf.menu.components.radar_formula"
	local DetectTypesText = "#acf.menu.components.radar_types"

	-- Mirrors GetMinDetectableSize in helpers_sv.lua; a target smaller than this, at this distance, won't be seen.
	local MinSizeExponent = 2
	local function MinDetectableSize(MinSizeAtRange, Range, Dist)
		if not MinSizeAtRange or not Range or Range <= 0 then return 0 end

		return MinSizeAtRange * (Dist / Range) ^ MinSizeExponent
	end

	--- @param Item table The selected radar class
	--- @param Menu userdata The collapsible the sensor page builds into
	--- @param Ctx table The acf_radar entity's spawn context
	function CLASS.CreateMenu(Item, Menu, Ctx)
		local ViewCone  = (Item.ViewCone or 180) * 2
		local ViewRange = Item.Range and (math.Round(Item.Range * ACF.InchToMeter) .. " m") or language.GetPhrase("acf.menu.components.unlimited")
		local MinSize   = Item.MinSizeAtRange and (Item.MinSizeAtRange .. " in") or language.GetPhrase("acf.menu.components.not_available")

		local Stats = Menu:AddLabel("")

		-- A radar detecting only one target type is discounted, so cost follows the checkboxes.
		local function UpdateStats()
			local Cost = Item.Cost or 0

			if Ctx:Get("DetectContraptions") ~= Ctx:Get("DetectMissiles") then
				Cost = Cost - ACF.RadarSingleTypeDiscount
			end

			Stats:SetText(language.GetPhrase(Text):format(ViewCone, ViewRange, MinSize, Item.Mass, ACF.FormatCost(Cost)))
		end

		UpdateStats()

		if Item.Range then
			local RangeMeters   = Item.Range * ACF.InchToMeter
			local MaxSizeInches = Item.MinSizeAtRange or 0

			Menu:AddHelp(FormulaText)

			local SizeGraph = Menu:AddGraph()
			-- The collapsible has no width of its own yet, so size off the page like the ammo graph does
			local Wide      = Menu:GetParent():GetParent():GetWide()

			SizeGraph:SetSize(Wide, Wide / 2)
			SizeGraph:SetXLabel("#acf.menu.components.distance")
			SizeGraph:SetYLabel("#acf.menu.components.min_target_size")
			SizeGraph:SetXRange(0, RangeMeters)
			SizeGraph:SetYRange(0, math.max(MaxSizeInches, 1))
			SizeGraph:SetXSpacing(math.max(math.Round(RangeMeters / 10, -1), 10))
			SizeGraph:SetYSpacing(math.max(math.Round(MaxSizeInches / 5, 1), 1))
			SizeGraph:SetFidelity(8)

			SizeGraph:PlotFunction(language.GetPhrase("acf.menu.components.min_size"), SizeColor, function(X)
				local DistInches = (X / ACF.InchToMeter)

				return MinDetectableSize(Item.MinSizeAtRange, Item.Range, DistInches)
			end)
		end

		Menu:AddHelp(DetectTypesText)

		-- A radar must detect at least one target type. Turning the last one off switches the other back on.
		local DetectContraptions = Menu:AddCheckBox("#acf.menu.components.detect_contraptions")
		local DetectMissiles     = Menu:AddCheckBox("#acf.menu.components.detect_missiles")

		function DetectContraptions:OnChange(Value)
			if not Value and not DetectMissiles:GetChecked() then
				DetectMissiles:SetValue(true)
			end

			Ctx:Set("DetectContraptions", Value)
			UpdateStats()
		end

		function DetectMissiles:OnChange(Value)
			if not Value and not DetectContraptions:GetChecked() then
				DetectContraptions:SetValue(true)
			end

			Ctx:Set("DetectMissiles", Value)
			UpdateStats()
		end

		-- Triggered once on menu creation and every time either checkbox is toggled.
		DetectContraptions:SetValue(Ctx:Get("DetectContraptions"))
		DetectMissiles:SetValue(Ctx:Get("DetectMissiles"))
	end
end)

do -- Directional radars
	Classes.DefineClass("ACF.Sensors.Radar.Standard.SmallDirectional", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Small Directional Radar"
		CLASS.Label           = "#acf.names.sensor.radar_small_directional"
		CLASS.ID             = "SmallDIR"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.smalldirectional"
		CLASS.Model          = "models/radar/radar_sml.mdl"
		CLASS.Mass           = 35
		CLASS.Cost           = 12.5
		CLASS.ViewCone       = 60
		CLASS.Range          = 23622 -- ~600m
		CLASS.MinSizeAtRange = 24
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 3
		CLASS.Preview        = { FOV = 105 }
	end)

	Classes.DefineClass("ACF.Sensors.Radar.Standard.MediumDirectional", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Medium Directional Radar"
		CLASS.Label           = "#acf.names.sensor.radar_medium_directional"
		CLASS.ID             = "MediumDIR"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.mediumdirectional"
		CLASS.Model          = "models/radar/radar_mid.mdl"
		CLASS.Mass           = 120
		CLASS.Cost           = 25
		CLASS.ViewCone       = 60
		CLASS.Range          = 31496 -- ~800m
		CLASS.MinSizeAtRange = 14
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 3
		CLASS.Preview        = { FOV = 110 }
	end)

	Classes.DefineClass("ACF.Sensors.Radar.Standard.LargeDirectional", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Large Directional Radar"
		CLASS.Label           = "#acf.names.sensor.radar_large_directional"
		CLASS.ID             = "LargeDIR"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.largedirectional"
		CLASS.Model          = "models/radar/radar_big.mdl"
		CLASS.Mass           = 220
		CLASS.Cost           = 50
		CLASS.ViewCone       = 60
		CLASS.Range          = 39370 -- ~1000m
		CLASS.MinSizeAtRange = 7
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 3
		CLASS.Preview        = { FOV = 110 }
	end)

	ACF.SetCustomAttachment("models/radar/radar_sml.mdl", "radar", Vector(5.5, 0, 6.1), Angle(0, 0, 0))
	ACF.SetCustomAttachment("models/radar/radar_mid.mdl", "radar", Vector(13.1, 0, 11.4), Angle(0, 0, 0))
	ACF.SetCustomAttachment("models/radar/radar_big.mdl", "radar", Vector(17.5, 0, 15.1), Angle(0, 0, 0))
end

do -- Spherical radars
	Classes.DefineClass("ACF.Sensors.Radar.Standard.SmallSpherical", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Small Spherical Radar"
		CLASS.Label           = "#acf.names.sensor.radar_small_spherical"
		CLASS.ID             = "SmallOMNI"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.smallspherical"
		CLASS.Model          = "models/radar/radar_sp_sml.mdl"
		CLASS.Mass           = 80
		CLASS.Cost           = 20
		CLASS.Range          = 18898 -- ~480m
		CLASS.MinSizeAtRange = 24
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 10
		CLASS.Preview        = { FOV = 120 }
	end)

	Classes.DefineClass("ACF.Sensors.Radar.Standard.MediumSpherical", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Medium Spherical Radar"
		CLASS.Label           = "#acf.names.sensor.radar_medium_spherical"
		CLASS.ID             = "MediumOMNI"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.mediumspherical"
		CLASS.Model          = "models/radar/radar_sp_mid.mdl"
		CLASS.Mass           = 210
		CLASS.Cost           = 40
		CLASS.Range          = 25197 -- ~640m
		CLASS.MinSizeAtRange = 14
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 10
		CLASS.Preview        = { FOV = 120 }
	end)

	Classes.DefineClass("ACF.Sensors.Radar.Standard.LargeSpherical", "ACF.Sensors.Radar.Standard", function(CLASS)
		CLASS.Name           = "Large Spherical Radar"
		CLASS.Label           = "#acf.names.sensor.radar_large_spherical"
		CLASS.ID             = "LargeOMNI"
		CLASS.Description    = "#acf.descs.sensors.radar.standard.largespherical"
		CLASS.Model          = "models/radar/radar_sp_big.mdl"
		CLASS.Mass           = 540
		CLASS.Cost           = 80
		CLASS.Range          = 31496 -- ~800m
		CLASS.MinSizeAtRange = 7
		CLASS.Origin         = "radar"
		CLASS.ThinkTicks     = 10
		CLASS.Preview        = { FOV = 120 }
	end)

	ACF.SetCustomAttachment("models/radar/radar_sp_sml.mdl", "radar", Vector(0, 0, 23.5), Angle(0, 0, 0))
	ACF.SetCustomAttachment("models/radar/radar_sp_mid.mdl", "radar", Vector(0, 0, 37.5), Angle(0, 0, 0))
	ACF.SetCustomAttachment("models/radar/radar_sp_big.mdl", "radar", Vector(0, 0, 60), Angle(0, 0, 0))
end
