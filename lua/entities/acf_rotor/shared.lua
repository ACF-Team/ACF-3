DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 4

ACF.Entities.AutoRegister(2026112203, function()
	MENU_FIELD("Number",  "Diameter",      {Title = "#acf.menu.fields.acf_rotor.diameter", Min = 36, Max = 900, Default = 302, Decimals = 1})
	MENU_FIELD("Number",  "Blades",        {Title = "#acf.menu.fields.acf_rotor.blades", Min = 2, Max = 8, Default = 2, Decimals = 0})
	MENU_FIELD("Number",  "Chord",         {Title = "#acf.menu.fields.acf_rotor.chord", Min = 2, Max = 40, Default = 7.2, Decimals = 1})
	MENU_FIELD("Number",  "Twist",         {Title = "#acf.menu.fields.acf_rotor.twist", Min = -16, Max = 0, Default = -8, Decimals = 1})
	MENU_FIELD("String",  "Hub",           {Title = "#acf.menu.fields.acf_rotor.hub", Default = "Teetering", Choices = {
		{ Value = "Teetering", Label = "#acf.menu.rotors.teetering" },
		{ Value = "Articulated", Label = "#acf.menu.rotors.articulated" },
		{ Value = "Hingeless", Label = "#acf.menu.rotors.hingeless" },
	}})
	MENU_FIELD("Number",  "CollectiveMin", {Title = "#acf.menu.fields.acf_rotor.collective_min", Min = -12, Max = 10, Default = 0, Decimals = 1})
	MENU_FIELD("Number",  "CollectiveMax", {Title = "#acf.menu.fields.acf_rotor.collective_max", Min = 0, Max = 24, Default = 14, Decimals = 1})
	MENU_FIELD("Number",  "CyclicMax",     {Title = "#acf.menu.fields.acf_rotor.cyclic_max", Min = 0, Max = 16, Default = 10, Decimals = 1})
	MENU_FIELD("Number",  "RatedRPM",      {Title = "#acf.menu.fields.acf_rotor.rated_rpm", Min = 100, Max = 8000, Default = 530, Decimals = 0})
	MENU_FIELD("Boolean", "Reverse",       {Title = "#acf.menu.fields.acf_rotor.reverse", Default = false})
	MENU_FIELD("String",  "Design",        {Title = "#acf.menu.fields.design", Default = "US", Choices = ACF.AircraftDesignChoices})
end, "Rotor")

-- The hub, the blades get drawn on it
function ACF.AircraftLooks.acf_rotor(Get)
	local D, Hub, Design = Get("Diameter"), Get("Hub"), Get("Design")
	local Look = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US
	local Wide = math.max(D * 0.05, 4)

	return ACF.AircraftModels.rotor_hub, Vector(Wide, Wide, math.max(D * 0.03, 4)), Design, {
		hub = Hub == "Articulated" and 2 or Hub == "Hingeless" and 3 or math.Round(Get("Blades")) == 2 and Look.TwoBladeHub or 0,
	}
end

ENT.ACF_StaticWireInputs = {
	"Collective (Blade angle at three quarters of the radius, in degrees.)",
	"CyclicPitch (Tilts the rotor forward, in degrees. Negative tilts it back.)",
	"CyclicRoll (Tilts the rotor right, in degrees. Negative tilts it left.)",
}

ENT.ACF_StaticWireOutputs = {
	"RPM (How fast the rotor turns.)",
	"Thrust (Thrust in newtons.)",
	"Torque (Torque the rotor takes to turn, in newton meters. Negative while the air drives it.)",
	"Collective (Current collective, in degrees.)",
	"Entity (The rotor itself.) [ENTITY]",
}
