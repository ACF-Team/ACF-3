DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 8

ACF.Entities.AutoRegister(2027010101, function()
	MENU_FIELD("Number",  "Diameter",    {Title = "#acf.menu.fields.acf_propeller.diameter", Min = 20, Max = 200, Default = 72, Decimals = 1})
	MENU_FIELD("Number",  "Blades",      {Title = "#acf.menu.fields.acf_propeller.blades", Min = 2, Max = 6, Default = 2, Decimals = 0})
	MENU_FIELD("Number",  "BladeWidth",  {Title = "#acf.menu.fields.acf_propeller.blade_width", Min = 0.5, Max = 2, Default = 1, Decimals = 1})
	MENU_FIELD("String",  "PitchMode",   {Title = "#acf.menu.fields.acf_propeller.pitch_mode", Default = "Fixed", Choices = {
		{ Value = "Fixed", Label = "#acf.menu.propellers.fixed" },
		{ Value = "Variable", Label = "#acf.menu.propellers.variable" },
		{ Value = "ConstantSpeed", Label = "#acf.menu.propellers.constant_speed" },
	}})
	MENU_FIELD("Number",  "Pitch",       {Title = "#acf.menu.fields.acf_propeller.pitch", Min = 0, Max = 60, Default = 14, Decimals = 1})
	MENU_FIELD("Number",  "PitchMin",    {Title = "#acf.menu.fields.acf_propeller.pitch_min", Min = 0, Max = 60, Default = 12, Decimals = 1})
	MENU_FIELD("Number",  "PitchMax",    {Title = "#acf.menu.fields.acf_propeller.pitch_max", Min = 0, Max = 60, Default = 40, Decimals = 1})
	MENU_FIELD("Number",  "PitchRate",   {Title = "#acf.menu.fields.acf_propeller.pitch_rate", Min = 1, Max = 30, Default = 8, Decimals = 1})
	MENU_FIELD("Number",  "GovernorRPM", {Title = "#acf.menu.fields.acf_propeller.governor_rpm", Min = 500, Max = 4000, Default = 2400, Decimals = 0})
	MENU_FIELD("Boolean", "Reverse",     {Title = "#acf.menu.fields.acf_propeller.reverse", Default = false})
	MENU_FIELD("Boolean", "Pusher",      {Title = "#acf.menu.fields.acf_propeller.pusher", Default = false})
	MENU_FIELD("Boolean", "Ducted",      {Title = "#acf.menu.fields.acf_propeller.ducted", Default = false})
	MENU_FIELD("String",  "Design",      {Title = "#acf.menu.fields.design", Default = "US", Choices = ACF.AircraftDesignChoices})
end, "Propeller")

-- The hub, the blades get drawn on it
function ACF.AircraftLooks.acf_propeller(Get)
	local D, Mode, Design = Get("Diameter"), Get("PitchMode"), Get("Design")
	local Look   = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US
	local Moving = Mode == "Variable" or Mode == "ConstantSpeed"
	local Hub    = math.max(D * 0.12, 3)

	return ACF.AircraftModels.prop_hub, Vector(Hub, Hub, math.max(D * 0.1, 3)), Design, { spinner = Get("Pusher") and 3 or Moving and Look.Spinner or 2 }
end

ENT.ACF_StaticWireInputs = {
	"Pitch (Blade angle to move to, in degrees at three quarters of the radius. Variable pitch only.)",
	"RPM (Speed for the governor to hold. Constant speed only.)",
}

ENT.ACF_StaticWireOutputs = {
	"RPM (How fast the propeller turns.)",
	"Thrust (Thrust in newtons.)",
	"Pitch (Current blade angle, in degrees.)",
	"Entity (The propeller itself.) [ENTITY]",
}
