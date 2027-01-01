local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_landing_gear",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.landing_gear",
	Icon     = "car",
	Order    = 9,

	Contexts = { Gear = "acf_landing_gear" },

	Actions = {
		{ Bind = "left", Context = "Gear", Preview = true, Desc = "Spawn new landing gear, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Gear = Contexts.Gear

		Menu:AddTitle("#acf.menu.landing_gear.settings")
		Menu:AddLabel("#acf.menu.landing_gear.desc")
		Menu:AddPresets(Gear)
		ACF.GhostAircraftPart(Gear)

		Menu:AddField(Gear, "Kind")
		Menu:AddField(Gear, "WheelDiameter")
		Menu:AddField(Gear, "StrutLength")

		local Reach = Menu:AddField(Gear, "Reach")

		Menu:AddField(Gear, "Stroke")
		Menu:AddField(Gear, "Retract")
		local Swing = Menu:AddField(Gear, "RetractAngle")

		Menu:AddField(Gear, "RetractTime")
		Menu:AddField(Gear, "StartRetracted")

		local WheelOnly = {
			Menu:AddField(Gear, "Steerable"),
			Menu:AddField(Gear, "MaxSteer"),
			Menu:AddField(Gear, "Camber"),
			Menu:AddLabel("#acf.menu.landing_gear.camber_desc"),
			Menu:AddField(Gear, "TaxiDrive"),
		}

		Menu:AddField(Gear, "Design")

		local Stats = Menu:AddLabel()

		local function Update()
			if not IsValid(Stats) then return end

			local S = ACF.LandingGearSpecs(Gear:Get("WheelDiameter"), Gear:Get("StrutLength"), Gear:Get("Stroke"), Gear:Get("Kind"), Gear:Get("Reach"))

			Stats:SetText(language.GetPhrase("acf.menu.landing_gear.stats"):format(S.Rated / 1000, S.Mass, ACF.FormatCost(1 + S.Rated / 1000 * 0.4)))
		end

		local function UpdateKind()
			local IsLeg = Gear:Get("Kind") == "Leg"

			if IsValid(Reach) then Reach:SetVisible(IsLeg) end
			if IsValid(Swing) then Swing:SetVisible(not IsLeg) end

			for _, Panel in ipairs(WheelOnly) do
				if IsValid(Panel) then Panel:SetVisible(not IsLeg) end
			end

			Menu:InvalidateLayout()
		end

		Gear:OnChange("GearKind", "Kind", UpdateKind)
		UpdateKind()

		Gear:OnChange("GearStats", nil, Update)
		Update()
	end,
})
