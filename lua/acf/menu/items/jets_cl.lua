local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_jet",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.jets",
	Icon     = "weather_sun",
	Order    = 4,

	Contexts = { Jet = "acf_jet" },

	Actions = {
		{ Bind = "left",  Context = "Jet", Preview = true, Desc = "Spawn a new jet engine, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Jet = Contexts.Jet

		Menu:AddTitle("#acf.menu.jets.settings")
		Menu:AddLabel("#acf.menu.jets.desc")
		Menu:AddPresets(Jet)
		ACF.GhostAircraftPart(Jet)

		Menu:AddField(Jet, "Type")
		Menu:AddField(Jet, "Bypass")
		Menu:AddField(Jet, "Thrust")
		Menu:AddField(Jet, "Era")
		Menu:AddField(Jet, "Afterburner")
		Menu:AddField(Jet, "Compressor")
		Menu:AddField(Jet, "Nozzle")
		Menu:AddField(Jet, "Design")

		Menu:AddLabel("#acf.menu.jets.boost_desc")

		local Stats = Menu:AddLabel()

		local function Update()
			if not IsValid(Stats) then return end

			local S = ACF.JetSpecs(Jet:Get("Type"), Jet:Get("Bypass"), Jet:Get("Thrust"), Jet:Get("Era"), Jet:Get("Afterburner"), Jet:Get("Compressor"))
			local Cruise = S.Static * ACF.JetLapse(S, 0.8)
			local Burn = S.Static * S.Fuel / 3600 / 0.8 * 60
			local Lit = ""

			if S.Afterburner then
				Lit = language.GetPhrase("acf.menu.jets.with_burner"):format(S.Static * S.Boost / 1000, S.Boost, Burn * S.BurnerFuel)
			elseif Jet:Get("Afterburner") then
				Lit = language.GetPhrase("acf.menu.jets.no_burner"):format(ACF.JetBurnerBypass)
			end

			Stats:SetText(language.GetPhrase("acf.menu.jets.stats"):format(
				S.Static / 1000, Cruise / 1000, Burn, Lit,
				S.Mass, S.Diameter * 39.37, S.Length * 39.37, ACF.FormatCost(ACF.JetCost(S))))
		end

		-- Picking a type puts the bypass where engines of that kind have it
		local Defaults = { Turbojet = 0, LowBypass = 0.5, HighBypass = 5 }

		Jet:OnChange("JetType", "Type", function()
			local Bypass = Defaults[Jet:Get("Type")]
			if Bypass then Jet:Set("Bypass", Bypass) end
		end)

		Jet:OnChange("JetStats", nil, Update)
		Update()
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_intake",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.intakes",
	Icon     = "weather_clouds",
	Order    = 5,

	Contexts = { Intake = "acf_intake" },

	Actions = {
		{ Bind = "left",  Context = "Intake", Preview = true, Desc = "Spawn a new intake, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select an intake, then a jet engine, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Intake = Contexts.Intake

		Menu:AddTitle("#acf.menu.intakes.settings")
		Menu:AddLabel("#acf.menu.intakes.desc")
		Menu:AddPresets(Intake)
		ACF.GhostAircraftPart(Intake)

		Menu:AddField(Intake, "Shape")
		Menu:AddField(Intake, "Width")
		Menu:AddField(Intake, "Height")
		Menu:AddField(Intake, "Thickness")
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_rocket_engine",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.rocket_engines",
	Icon     = "lightning",
	Order    = 6,

	Contexts = { Rocket = "acf_rocket_engine" },

	Actions = {
		{ Bind = "left",  Context = "Rocket", Preview = true, Desc = "Spawn a new rocket engine, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Rocket = Contexts.Rocket

		Menu:AddTitle("#acf.menu.rocket_engines.settings")
		Menu:AddLabel("#acf.menu.rocket_engines.desc")
		Menu:AddPresets(Rocket)
		ACF.GhostAircraftPart(Rocket)

		Menu:AddField(Rocket, "Type")
		Menu:AddField(Rocket, "Thrust")
		Menu:AddField(Rocket, "BurnTime")
		Menu:AddField(Rocket, "Nozzle")
		Menu:AddField(Rocket, "Design")

		local Stats = Menu:AddLabel()

		local function Update()
			if not IsValid(Stats) then return end

			local S = ACF.RocketSpecs(Rocket:Get("Type"), Rocket:Get("Thrust"), Rocket:Get("BurnTime"))

			Stats:SetText(language.GetPhrase("acf.menu.rocket_engines.stats"):format(S.Propellant, S.Dry, S.Isp, S.Diameter * 39.37, S.Length * 39.37, ACF.FormatCost(ACF.RocketCost(S))))
		end

		Rocket:OnChange("RocketStats", nil, Update)
		Update()
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_puffer",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.puffers",
	Icon     = "weather_rain",
	Order    = 7,

	Contexts = { Puffer = "acf_puffer" },

	Actions = {
		{ Bind = "left",  Context = "Puffer", Preview = true, Desc = "Spawn a new puffer, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select a puffer, then a jet engine, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Puffer = Contexts.Puffer

		Menu:AddTitle("#acf.menu.puffers.settings")
		Menu:AddLabel("#acf.menu.puffers.desc")
		Menu:AddPresets(Puffer)
		ACF.GhostAircraftPart(Puffer)

		Menu:AddField(Puffer, "Share")
		Menu:AddField(Puffer, "TwoWay")
	end,
})

ACF.Menu.RegisterPage({
	ID       = "acf_burner",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.burners",
	Icon     = "fire",
	Order    = 8,

	Contexts = { Burner = "acf_burner" },

	Actions = {
		{ Bind = "left",  Context = "Burner", Preview = true, Desc = "Spawn a new burner, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Burner = Contexts.Burner

		Menu:AddTitle("#acf.menu.burners.settings")
		Menu:AddLabel("#acf.menu.burners.desc")
		Menu:AddPresets(Burner)
		ACF.GhostAircraftPart(Burner)

		Menu:AddField(Burner, "Power")
	end,
})
