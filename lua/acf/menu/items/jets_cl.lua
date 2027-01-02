local ACF = ACF

local NToLbf = 0.224809

local DryColor    = Color(65, 65, 255)
local BurnerColor = Color(255, 65, 65)
local SoundColor  = Color(127, 127, 127)

local function Phrase(Name) return language.GetPhrase("acf.menu.jets." .. Name) end

local function GetSpecs(Jet)
	return ACF.JetSpecs(Jet:Get("Type"), Jet:Get("Bypass"), Jet:Get("Thrust"), Jet:Get("Era"), Jet:Get("Afterburner"), Jet:Get("Compressor"))
end

-- Thrust in newtons, both ways people know it
local function FormatThrust(Newtons)
	return Phrase("thrust"):format(string.Comma(math.Round(Newtons * NToLbf)), Newtons / 1000)
end

local function FormatFuel(Liters)
	return Phrase("fuel"):format(Liters * ACF.LToGal, Liters)
end

-- Rows for everything about the engine, each with a function that fills it in
local function AddStats(Card)
	local Thrust, Burner, Fuel, Lit = Card:AddRow(Phrase("stats_static")), Card:AddRow(Phrase("stats_burner")), Card:AddRow(Phrase("stats_fuel")), Card:AddRow(Phrase("stats_fuel_burner"))
	local Spool, Intake, Size       = Card:AddRow(Phrase("stats_spool")), Card:AddRow(Phrase("stats_intake")), Card:AddRow(Phrase("stats_size"))
	local Mass, Cost                = Card:AddRow(Phrase("stats_mass")), Card:AddRow(Phrase("stats_cost"))

	return function(Specs)
		local Burn = Specs.Static * Specs.Fuel / 3600 / 0.8 * 60 -- L/min
		local Area = ACF.JetIntakeArea(Specs)

		Thrust:SetValue(FormatThrust(Specs.Static), Specs.Type == "Ramjet" and Phrase("note_ram") or Phrase("note_static"))
		Fuel:SetValue(FormatFuel(Burn), Phrase("note_fuel"))

		if Specs.Afterburner then
			Burner:SetValue(FormatThrust(Specs.Static * Specs.Boost), Phrase(Specs.Bypass > 0 and "note_boost" or "note_boost_turbojet"):format(Specs.Boost, Specs.Bypass))
			Lit:SetValue(FormatFuel(Burn * Specs.BurnerFuel), Phrase("note_fuel_burner"):format(Specs.BurnerFuel))
		end

		Burner:SetVisible(Specs.Afterburner)
		Lit:SetVisible(Specs.Afterburner)

		Spool:SetValue(Phrase("seconds"):format(Specs.Spool), Phrase("note_spool"))
		Intake:SetValue(Phrase("area"):format(Area * 1550, Area), Phrase("note_intake"))
		Size:SetValue(Phrase("size"):format(Specs.Diameter * 39.37, Specs.Length * 39.37))
		Mass:SetValue(Phrase("mass"):format(string.Comma(math.Round(Specs.Mass * 2.20462)), ACF.FormatMass(Specs.Mass)))
		Cost:SetValue(ACF.FormatCost(ACF.JetCost(Specs)))
	end
end

local function PlotThrust(Graph, Specs)
	local Most = Specs.Turbine and 2 or Specs.Type == "Ramjet" and 3 or 1
	local Peak = 0

	local function GetThrust(Mach, Boost)
		return Specs.Static * ACF.JetLapse(Specs, Mach) * Boost * NToLbf
	end

	for Mach = 0, Most, 0.1 do Peak = math.max(Peak, GetThrust(Mach, Specs.Boost)) end

	Graph:Clear()
	Graph:SetXRange(0, Most)
	Graph:SetXSpacing(Most > 1 and 0.5 or 0.25)
	Graph:SetYRange(0, Peak * 1.15)
	Graph:SetYSpacing(10 ^ math.floor(math.log10(Peak * 0.7)))

	-- One value on each line, or there's no telling which is which
	local Mark = Most > 1 and 1 or 0.5

	local function PlotMark(Name, Boost, Tint)
		local Thrust = GetThrust(Mark, Boost)

		Graph:PlotPoint(Phrase("mark"):format(Phrase(Name), string.Comma(math.Round(Thrust)), Mark), Mark, Thrust, Tint)
	end

	Graph:PlotLimitFunction(Phrase("dry"), 0, Most, DryColor, function(Mach) return GetThrust(Mach, 1) end)
	PlotMark("dry", 1, DryColor)

	if Specs.Afterburner then
		Graph:PlotLimitFunction(Phrase("burner"), 0, Most, BurnerColor, function(Mach) return GetThrust(Mach, Specs.Boost) end)
		PlotMark("burner", Specs.Boost, BurnerColor)
	end

	if Most > 1 then Graph:PlotLimitLine("Mach 1", false, 1, SoundColor) end
end

local Air  = { 1, 0.8, 0.64, 0.5, 0.38 } -- How thick it is on GMX maps, every 10,000 ft from sea level
local Rows = 5

local function GetAir(Feet)
	local Step = math.min(Feet / 10000, #Air - 1)
	local Low  = math.floor(Step)

	return Lerp(Step - Low, Air[Low + 1], Air[Low + 2] or Air[#Air])
end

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

		local Width = Menu:GetWide() - 24 -- what the cards leave

		local Intro = Menu:AddCard("#acf.menu.jets.settings", "#acf.menu.jets.desc")
		Intro:AddPresets(Jet)
		ACF.GhostAircraftPart(Jet)

		local Kind     = Menu:AddCard("#acf.menu.jets.kind")
		ACF.Menu.AddTitledField(Kind, Jet, "Type")
		local TypeDesc = Kind:AddNote()
		local Drawing  = Kind:AddVisualizer()

		Drawing:SetTall(Width * 0.5)
		Drawing:SetDrawFunc(function(Panel, W, H) ACF.DrawJet(Panel, W, H, GetSpecs(Jet)) end)

		local Setup  = Menu:AddCard("#acf.menu.jets.setup")
		Setup:AddField(Jet, "Thrust")
		local Bypass = Setup:AddField(Jet, "Bypass")
		local Burner = Setup:AddField(Jet, "Afterburner")
		local Compressor = ACF.Menu.AddTitledField(Setup, Jet, "Compressor")

		ACF.Menu.AddTitledField(Setup, Jet, "Era")
		ACF.Menu.AddTitledField(Setup, Jet, "Nozzle")
		ACF.Menu.AddTitledField(Setup, Jet, "Design")

		local Stats     = Menu:AddCard("#acf.menu.jets.info")
		local ShowStats = AddStats(Stats)

		local Speed     = Menu:AddCard("#acf.menu.jets.graph")
		local GraphDesc = Speed:AddNote()
		local Graph     = Speed:AddPaddedGraph(Width * 0.58)

		Graph:SetXLabel("#acf.menu.jets.mach")
		Graph:SetYLabel("#acf.menu.jets.lbf")
		Graph:SetFidelity(8)

		local High  = Menu:AddCard("#acf.menu.jets.height", "#acf.menu.jets.height_desc")
		local Table = High:AddTable(4, Rows + 1)

		Table.SetCellsSize(math.floor(Width / 4) - 6, 22)
		Table:DockMargin(12, 8, 0, 0)
		Table:GetParent():SetTall((Rows + 1) * 22 + 16)

		for X, Name in ipairs({ "height_title", "height_air", "dry", "burner" }) do Table.SetCellValue(X, 1, Phrase(Name), "ACF_Bold") end

		local function Update()
			if not IsValid(Stats) then return end

			local Specs  = GetSpecs(Jet)
			local Range  = ACF.JetTypes[Jet:Get("Type")]

			-- Only what does something for this kind of engine
			Bypass:SetVisible(Range and Range.Min ~= nil or false)
			Burner:SetVisible(Specs.Turbine and Specs.Type ~= "HighBypass" or false)
			Compressor:SetShown(Specs.Turbine or false)

			TypeDesc:SetText(Phrase("types." .. Specs.Type))
			ShowStats(Specs)
			GraphDesc:SetText(Phrase("graph_desc_" .. (Specs.Turbine and "turbine" or Specs.Type:lower())))

			PlotThrust(Graph, Specs)

			local Unit = ACF.GetAltitudeUnit()

			for Y = 1, Rows do
				local Height = (Y - 1) * Unit.Step
				local Share  = GetAir(Height / Unit.Scale)
				local Left   = Specs.Static * ACF.JetAltitude(Specs.Turbine, Share) * NToLbf

				Table.SetCellValue(1, Y + 1, ("%s %s"):format(string.Comma(Height), Unit.Name))
				Table.SetCellValue(2, Y + 1, math.Round(Share * 100) .. "%")
				Table.SetCellValue(3, Y + 1, string.Comma(math.Round(Left)))
				Table.SetCellValue(4, Y + 1, Specs.Afterburner and string.Comma(math.Round(Left * Specs.Boost)) or "-")
			end

			Menu:InvalidateLayout()
		end

		-- Each kind of turbofan has its own range, sliding one into the other would take its afterburner away
		local function SetRange()
			local Now = Jet:Get("Bypass")

			-- What both were called once
			if Jet:Get("Type") == "Turbofan" then return Jet:Set("Type", ACF.JetFanType(Now)) end

			local Type = ACF.JetTypes[Jet:Get("Type")]
			if not (Type and Type.Min) then return end

			Bypass:SetMinMax(Type.Min, Type.Max)

			if Now < Type.Min or Now > Type.Max then Now = Type.Bypass end

			Jet:Set("Bypass", Now)
		end

		-- One set up before that can have more than its kind goes up to now
		if Jet:Get("Type") == "LowBypass" and Jet:Get("Bypass") > ACF.JetBurnerBypass then Jet:Set("Type", "HighBypass") end

		Jet:OnChange("JetType", "Type", SetRange)
		SetRange()

		cvars.AddChangeCallback("acf_altitude_unit", Update, "ACF_JetStats")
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
