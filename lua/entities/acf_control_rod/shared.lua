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
	MENU_FIELD("Number", "Rate",     {Title = "#acf.menu.fields.acf_control_rod.rate", Min = 1, Max = 120, Default = 60, Decimals = 0})

	-- What the AIO uses it for. None of them leaves it to the AIO to work out
	MENU_FIELD("Boolean", "Pitch",    {Title = "#acf.menu.fields.acf_control_rod.pitch", Default = false})
	MENU_FIELD("Boolean", "Roll",     {Title = "#acf.menu.fields.acf_control_rod.roll", Default = false})
	MENU_FIELD("Boolean", "Yaw",      {Title = "#acf.menu.fields.acf_control_rod.yaw", Default = false})
	MENU_FIELD("Boolean", "Flaps",    {Title = "#acf.menu.fields.acf_control_rod.flaps", Default = false})
	MENU_FIELD("Boolean", "Airbrake", {Title = "#acf.menu.fields.acf_control_rod.airbrake", Default = false})
	MENU_FIELD("Boolean", "Sweep",    {Title = "#acf.menu.fields.acf_control_rod.sweep", Default = false})

	-- How far each of those may turn it
	MENU_FIELD("Number", "PitchTravel",  {Title = "#acf.menu.fields.acf_control_rod.pitch_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})
	MENU_FIELD("Number", "RollTravel",   {Title = "#acf.menu.fields.acf_control_rod.roll_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})
	MENU_FIELD("Number", "YawTravel",    {Title = "#acf.menu.fields.acf_control_rod.yaw_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})
	MENU_FIELD("Number", "TakeoffAngle", {Title = "#acf.menu.fields.acf_control_rod.takeoff_angle", Min = -60, Max = 60, Default = 15, Decimals = 1})
	MENU_FIELD("Number", "LandingAngle", {Title = "#acf.menu.fields.acf_control_rod.landing_angle", Min = -60, Max = 60, Default = 35, Decimals = 1})

	-- A swing wing goes through these as it gets faster, degrees back from how it was built and knots
	MENU_FIELD("Number", "SweepSteps", {Title = "#acf.menu.fields.acf_control_rod.sweep_steps", Min = 2, Max = 4, Default = 3, Decimals = 0})
	MENU_FIELD("Number", "Sweep1",     {Title = "#acf.menu.fields.acf_control_rod.sweep1", Min = -45, Max = 75, Default = 0, Decimals = 1})
	MENU_FIELD("Number", "Sweep2",     {Title = "#acf.menu.fields.acf_control_rod.sweep2", Min = -45, Max = 75, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "Speed2",     {Title = "#acf.menu.fields.acf_control_rod.speed2", Min = 50, Max = 1500, Default = 350, Decimals = 0})
	MENU_FIELD("Number", "Sweep3",     {Title = "#acf.menu.fields.acf_control_rod.sweep3", Min = -45, Max = 75, Default = 50, Decimals = 1})
	MENU_FIELD("Number", "Speed3",     {Title = "#acf.menu.fields.acf_control_rod.speed3", Min = 50, Max = 1500, Default = 550, Decimals = 0})
	MENU_FIELD("Number", "Sweep4",     {Title = "#acf.menu.fields.acf_control_rod.sweep4", Min = -45, Max = 75, Default = 50, Decimals = 1})
	MENU_FIELD("Number", "Speed4",     {Title = "#acf.menu.fields.acf_control_rod.speed4", Min = 50, Max = 1500, Default = 700, Decimals = 0})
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

-- How far flaps go down on a rod that also steers: no further than leaves the steering its own travel
function ACF.ControlRodFlap(Angle, Steering, MaxUp, MaxDown)
	local Lo, Hi = math.min(Steering - MaxUp, 0), math.max(MaxDown - Steering, 0)

	return math.Clamp(Angle, Lo, Hi)
end

--- The widest steering travel a rod is set up for, in degrees. 0 if it doesn't steer
function ACF.ControlRodSteering(Get)
	return math.max(Get("Pitch") and Get("PitchTravel") or 0, Get("Roll") and Get("RollTravel") or 0, Get("Yaw") and Get("YawTravel") or 0)
end

ENT.ACF_StaticWireInputs = {
	"Deflection (Angle to turn to, in degrees. Positive moves the trailing edge down, or right on an upright rod. Zero gives it back to the controller.)",
}

ENT.ACF_StaticWireOutputs = {
	"Deflection (Current angle, in degrees.)",
	"Load (How much of its strength is used, in percent. The air pushes it back from 70, and it snaps at 150.)",
	"Entity (The control rod itself.) [ENTITY]",
}
