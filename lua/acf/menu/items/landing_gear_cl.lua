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

		Menu:AddField(Gear, "WheelDiameter")
		Menu:AddField(Gear, "StrutLength")
		Menu:AddField(Gear, "Stroke")
		Menu:AddField(Gear, "Retract")
		Menu:AddField(Gear, "RetractTime")
		Menu:AddField(Gear, "StartRetracted")
		Menu:AddField(Gear, "Steerable")
		Menu:AddField(Gear, "MaxSteer")
		Menu:AddField(Gear, "TaxiDrive")
		Menu:AddField(Gear, "Design")

		local Stats = Menu:AddLabel()

		local function Update()
			if not IsValid(Stats) then return end

			local S = ACF.LandingGearSpecs(Gear:Get("WheelDiameter"), Gear:Get("StrutLength"), Gear:Get("Stroke"))

			Stats:SetText(language.GetPhrase("acf.menu.landing_gear.stats"):format(S.Rated / 1000, S.Mass, ACF.FormatCost(1 + S.Rated / 1000 * 0.4)))
		end

		Gear:OnChange("GearStats", nil, Update)
		Update()
	end,
})
