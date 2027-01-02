DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit           = 40
ENT.ACF_PreventArmoring = false
ENT.ACF_ControlRod      = true
ENT.ACF_NoLift          = true

ACF.Entities.AutoRegister(2027010101, function()
	MENU_FIELD("Number", "Diameter", {Title = "#acf.menu.fields.acf_control_rod.diameter", Min = 0.5, Max = 12, Default = 2, Decimals = 2})
	MENU_FIELD("Number", "Length",   {Title = "#acf.menu.fields.acf_control_rod.length", Min = 4, Max = 240, Default = 36, Decimals = 2})
	MENU_FIELD("Number", "MaxDown",  {Title = "#acf.menu.fields.acf_control_rod.max_down", Min = 0, Max = 90, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "MaxUp",    {Title = "#acf.menu.fields.acf_control_rod.max_up", Min = 0, Max = 90, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "Rate",     {Title = "#acf.menu.fields.acf_control_rod.rate", Min = 5, Max = 120, Default = 60, Decimals = 0})

	-- What the AIO uses it for. None of them leaves it to the AIO to work out
	MENU_FIELD("Boolean", "Pitch",    {Title = "#acf.menu.fields.acf_control_rod.pitch", Default = false})
	MENU_FIELD("Boolean", "Roll",     {Title = "#acf.menu.fields.acf_control_rod.roll", Default = false})
	MENU_FIELD("Boolean", "Yaw",      {Title = "#acf.menu.fields.acf_control_rod.yaw", Default = false})
	MENU_FIELD("Boolean", "Flaps",    {Title = "#acf.menu.fields.acf_control_rod.flaps", Default = false})
	MENU_FIELD("Boolean", "Airbrake", {Title = "#acf.menu.fields.acf_control_rod.airbrake", Default = false})
end, "Control Rod")

ACF.ControlRodModel = "models/holograms/cylinder.mdl"

local InchToMeter = 0.0254
local Yield       = 700e6 -- Pa, alloy steel
local Density     = 7850  -- kg/m^3

--- Mass in kg, and the bending and twisting moment in N m a rod of this size (inches) holds
function ACF.ControlRodSpecs(Diameter, Length)
	local D, L    = Diameter * InchToMeter, Length * InchToMeter
	local Section = math.pi * D ^ 3 / 32

	return math.pi * 0.25 * D * D * L * Density, Yield * Section, Yield * Section * 2 / math.sqrt(3)
end

function ACF.AircraftLooks.acf_control_rod(Get)
	local Diameter = Get("Diameter")

	return ACF.ControlRodModel, Vector(Diameter, Diameter, Get("Length"))
end

ENT.ACF_StaticWireInputs = {
	"Deflection (Angle to turn to, in degrees. Positive moves the trailing edge down, or right on an upright rod. Zero gives it back to the controller.)",
}

ENT.ACF_StaticWireOutputs = {
	"Deflection (Current angle, in degrees.)",
	"Load (How much of its strength is used, in percent. The air pushes it back from 70, and it snaps at 150.)",
	"Entity (The control rod itself.) [ENTITY]",
}
