DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 16

-- Specific impulse in seconds, propellant density kg/L, structure as a share of the propellant, engine thrust per weight
-- Cold gas: nitrogen let out of a bottle, no fire and little push for its weight. What turns a Falcon 9 around up high
-- Solid: a cased grain that burns till it's gone. Liquid: throttles and restarts. Hypergolic: lights on contact, throttles, and goes up in a flash when hit (Me 163)
ACF.RocketTypes = {
	Solid      = { Isp = 240, Density = 1.8, Structure = 0.12, Weight = 60, Throttle = false, Boom = 0.3 },
	Liquid     = { Isp = 310, Density = 1.0, Structure = 0.10, Weight = 80, Throttle = true, Boom = 0.15 },
	Hypergolic = { Isp = 280, Density = 1.25, Structure = 0.08, Weight = 100, Throttle = true, Boom = 0.6 },
	ColdGas    = { Isp = 70, Density = 0.4, Structure = 0.8, Weight = 60, Throttle = true, Boom = 0 },
}

--- Mass and size of a rocket motor holding enough to burn Seconds at Thrust kN, SI units
function ACF.RocketSpecs(Type, Thrust, Seconds)
	local R = ACF.RocketTypes[Type] or ACF.RocketTypes.Solid
	local Force = Thrust * 1000
	local Propellant = Force * Seconds / (R.Isp * 9.81)
	local Dry = Propellant * R.Structure + Force / (9.81 * R.Weight)
	local Volume = Propellant / R.Density / 1000 + Dry / 3000
	local Diameter = (4 * Volume / (math.pi * 5)) ^ (1 / 3)

	return { Type = Type, Force = Force, Seconds = Seconds, Propellant = Propellant, Dry = Dry, Diameter = Diameter, Length = Diameter * 5, Isp = R.Isp, Throttle = R.Throttle, Boom = R.Boom }
end

--- Points for a rocket motor. Priced off its thrust like a jet, a short boost costs about a third of that
function ACF.RocketCost(Specs)
	local Endurance = 0.3 + 0.7 * math.min(Specs.Seconds / 120, 1)

	return 2 + Specs.Force / 1000 * Endurance * ACF.JetKwPerKN / ACF.EngineKwPerPoint
end

ACF.Entities.AutoRegister(2026112206, function()
	MENU_FIELD("String", "Type",     {Title = "#acf.menu.fields.acf_rocket_engine.type", Default = "Solid", Choices = {
		{ Value = "Solid", Label = "#acf.menu.rocket_engines.solid" },
		{ Value = "Liquid", Label = "#acf.menu.rocket_engines.liquid" },
		{ Value = "Hypergolic", Label = "#acf.menu.rocket_engines.hypergolic" },
		{ Value = "ColdGas", Label = "#acf.menu.rocket_engines.cold_gas" },
	}})
	MENU_FIELD("Number", "Thrust",   {Title = "#acf.menu.fields.acf_rocket_engine.thrust", Min = 0.5, Max = 1000, Default = 10, Decimals = 1})
	MENU_FIELD("Number", "BurnTime", {Title = "#acf.menu.fields.acf_rocket_engine.burn_time", Min = 1, Max = 600, Default = 10, Decimals = 0})
	MENU_FIELD("String", "Nozzle",   {Title = "#acf.menu.fields.acf_rocket_engine.nozzle", Default = "Fixed", Choices = ACF.NozzleChoices})
	MENU_FIELD("String", "Design",   {Title = "#acf.menu.fields.design", Default = "US", Choices = ACF.AircraftDesignChoices})
end, "Rocket Engine")

-- Thrust along Up, the exhaust comes out the bottom
function ACF.AircraftLooks.acf_rocket_engine(Get)
	local Specs  = ACF.RocketSpecs(Get("Type"), Get("Thrust"), Get("BurnTime"))
	local Design = Get("Design")
	local Look   = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US

	return ACF.AircraftModels.rocket_engine, Vector(Specs.Diameter, Specs.Diameter, Specs.Length) / 0.0254, Design, {
		motor = Specs.Type == "Liquid" and 1 or Specs.Type == "Hypergolic" and 2 or 0,
		bell  = Specs.Type ~= "Solid" and Look.Bell or 0, -- solid motors have the one nozzle at the end of the grain
	}
end

ENT.ACF_StaticWireInputs = {
	"Ignite (Lights it. A solid motor burns until it's empty, liquid and hypergolic ones go out again at 0.)",
	"Throttle (10 to 100, liquid and hypergolic only.)",
	"NozzlePitch (Turns the exhaust, in degrees, as far as the nozzle allows.)",
	"NozzleYaw (Turns the exhaust sideways, in degrees, as far as the nozzle allows.)",
}

ENT.ACF_StaticWireOutputs = {
	"Thrust (Thrust in newtons.)",
	"Propellant (What's left, in percent.)",
	"Burning (1 while it's lit.)",
	"Entity (The rocket engine itself.) [ENTITY]",
}
