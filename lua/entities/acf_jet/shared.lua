DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 8
ENT.ACF_NoAeroBake = true -- the exhaust fills the nozzle, there's no dead air behind it to drag

local Types = {
	Turbojet   = { Bypass = 0, Turbine = true },
	LowBypass  = { Bypass = 0.5, Turbine = true },
	HighBypass = { Bypass = 5, Turbine = true },
	Pulsejet   = { Bypass = 0 },
	Motorjet   = { Bypass = 0 },
	Ramjet     = { Bypass = 0 },
}

local Eras = {
	-- Thrust per weight, fuel per thrust (kg per N per hour), seconds idle to full, how thick for the thrust, and what a
	-- centrifugal compressor does to the weight then. Jumo 004 1.2 and 0.14, Nene 3.1 and 0.11, J79 3.1 and 0.085, F100 4.7 and F135 7.7
	Early   = { Weight = 1.25, Fuel = 0.14,  Spool = 12, Girth = 0.25, Flow = 420, Centrifugal = 2.4 },
	ColdWar = { Weight = 3.0,  Fuel = 0.088, Spool = 6,  Girth = 0.14, Flow = 650, Centrifugal = 0.8 },
	Modern  = { Weight = 5.5,  Fuel = 0.075, Spool = 4,  Girth = 0.11, Flow = 800, Centrifugal = 0.7 },
}

ACF.JetTypes = Types
ACF.JetEras  = Eras

--- Everything about a jet from its five settings, the same numbers in the menu and in flight
--- Thrust in kN at sea level standing still (at Mach 1 for a ramjet). Returns a table in SI units
function ACF.JetSpecs(Type, Bypass, Thrust, Era, Afterburner, Compressor)
	local T = Types[Type] or Types.Turbojet
	local E = Eras[Era] or Eras.ColdWar
	local B = T.Turbine and math.Clamp(Bypass or T.Bypass, 0, 10) or 0

	if Type == "Turbojet" then B = 0 end

	local Burner = Afterburner and T.Turbine and B <= 1.0 or false
	local Static = Thrust * 1000
	local Weight, Fuel, Spool, Girth, Flow = E.Weight * (1 + 0.04 * B), E.Fuel / (1 + 0.22 * B), E.Spool + 0.4 * B, E.Girth, E.Flow / (1 + 0.35 * B)

	-- Centrifugal compressors: small and early by default. Short and fat, cheap and tough, and early on the lighter kind
	local Centrifugal = Compressor == "Centrifugal" or (Compressor ~= "Axial" and T.Turbine and (Era == "Early" or Thrust < 5) and B < 0.5)

	if Type == "Pulsejet" then
		Weight, Fuel, Spool, Girth, Flow = 2.1, 0.4, 0.3, 0.32, 300 -- Argus As 014: 2.9 kN, 138 kg, thirsty
	elseif Type == "Motorjet" then
		Weight, Fuel, Spool, Girth, Flow = 1.0, 0.25, 6, 0.3, 300 -- a piston engine turning a ducted fan, with a burner behind
	elseif Type == "Ramjet" then
		Weight, Fuel, Spool, Girth, Flow = 10, 0.2, 0.5, 0.12, 700 -- nothing turning, nothing standing still
	end

	if Centrifugal and T.Turbine then
		Weight = Weight * E.Centrifugal

		if Era == "Early" then Fuel = Fuel * 0.8 end
	end

	local Mass = Static / (9.81 * Weight) * (Burner and 1.05 or 1)
	local Diameter = Girth * math.sqrt(Thrust) * (1 + B) ^ 0.25 * (Centrifugal and 1.3 or 1)
	local Length = Diameter * (T.Turbine and 4.5 / (1 + 0.3 * B) or Type == "Pulsejet" and 6 or 4) * (Burner and 1.15 or 1) * (Centrifugal and 0.4 or 1)

	return {
		Type = Type, Bypass = B, Static = Static, Fuel = Fuel, Mass = Mass, Diameter = Diameter, Length = Length,
		Spool = Spool, Afterburner = Burner, Centrifugal = Centrifugal, Turbine = T.Turbine,
		Flow = Static / Flow, -- kg of air a second at full thrust
	}
end

-- Priced like a piston engine that gives the same thrust through a propeller at about 100 m/s
ACF.JetKwPerKN = 80

--- Points for a jet, from its thrust. The afterburner adds a quarter
function ACF.JetCost(Specs)
	return 5 + Specs.Static / 1000 * (Specs.Afterburner and 1.25 or 1) * ACF.JetKwPerKN / ACF.EngineKwPerPoint
end

--- Thrust share at Mach M against standing still, more ram for jets, less for big fans
function ACF.JetLapse(Specs, M)
	local Type = Specs.Type

	if Type == "Ramjet" then
		local Start = math.Clamp((M - 0.25) / 0.75, 0, 1)

		return Start * Start * (3 - 2 * Start) * (1 + 0.5 * math.max(M - 1, 0))
	elseif Type == "Pulsejet" then
		return math.max(1 + 0.2 * M - 0.9 * M * M, 0)
	end

	local B = Specs.Bypass

	return math.max(1 - (0.15 + 0.08 * B) * M + math.max(0.45 - 0.03 * B, 0.1) * M * M, 0.05)
end

ACF.Entities.AutoRegister(2026112204, function()
	MENU_FIELD("String",  "Type",        {Title = "#acf.menu.fields.acf_jet.type", Default = "Turbojet", Choices = {
		{ Value = "Turbojet", Label = "#acf.menu.jets.turbojet" },
		{ Value = "LowBypass", Label = "#acf.menu.jets.low_bypass" },
		{ Value = "HighBypass", Label = "#acf.menu.jets.high_bypass" },
		{ Value = "Pulsejet", Label = "#acf.menu.jets.pulsejet" },
		{ Value = "Motorjet", Label = "#acf.menu.jets.motorjet" },
		{ Value = "Ramjet", Label = "#acf.menu.jets.ramjet" },
	}})
	MENU_FIELD("Number",  "Bypass",      {Title = "#acf.menu.fields.acf_jet.bypass", Min = 0, Max = 10, Default = 0, Decimals = 1})
	MENU_FIELD("Number",  "Thrust",      {Title = "#acf.menu.fields.acf_jet.thrust", Min = 1, Max = 200, Default = 20, Decimals = 1})
	MENU_FIELD("String",  "Era",         {Title = "#acf.menu.fields.acf_jet.era", Default = "ColdWar", Choices = {
		{ Value = "Early", Label = "#acf.menu.jets.early" },
		{ Value = "ColdWar", Label = "#acf.menu.jets.cold_war" },
		{ Value = "Modern", Label = "#acf.menu.jets.modern" },
	}})
	MENU_FIELD("Boolean", "Afterburner", {Title = "#acf.menu.fields.acf_jet.afterburner", Default = false})
	MENU_FIELD("String",  "Compressor",  {Title = "#acf.menu.fields.acf_jet.compressor", Default = "Auto", Choices = {
		{ Value = "Auto", Label = "#acf.menu.jets.auto" },
		{ Value = "Centrifugal", Label = "#acf.menu.jets.centrifugal" },
		{ Value = "Axial", Label = "#acf.menu.jets.axial" },
	}})
	MENU_FIELD("String",  "Nozzle",      {Title = "#acf.menu.fields.acf_jet.nozzle", Default = "Fixed", Choices = ACF.NozzleChoices})
	MENU_FIELD("String",  "Design",      {Title = "#acf.menu.fields.design", Default = "US", Choices = ACF.AircraftDesignChoices})
end, "Jet")

-- Thrust along Up, the exhaust comes out the bottom
function ACF.AircraftLooks.acf_jet(Get)
	local Era, Design = Get("Era"), Get("Design")
	local Specs = ACF.JetSpecs(Get("Type"), Get("Bypass"), Get("Thrust"), Era, Get("Afterburner"), Get("Compressor"))

	return ACF.GetJetModel(Specs), Vector(Specs.Diameter, Specs.Diameter, Specs.Length) / 0.0254, Design, ACF.GetJetGroups(Specs, Era, Get("Nozzle"), Design)
end

ENT.ACF_StaticWireInputs = {
	"Active (Starts the engine when 1. It takes a while to spool up.)",
	"Throttle (0 to 100.)",
	"Afterburner (Lights the afterburner at full throttle when 1, if it has one.)",
	"NozzlePitch (Turns the exhaust, in degrees, as far as the nozzle allows.)",
	"NozzleYaw (Turns the exhaust sideways, in degrees, as far as the nozzle allows.)",
}

ENT.ACF_StaticWireOutputs = {
	"Thrust (Thrust in newtons.)",
	"Spool (How far up to speed, in percent.)",
	"Fuel Use (Fuel burned, in liters per minute.)",
	"Entity (The jet itself.) [ENTITY]",
}
