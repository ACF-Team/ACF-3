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

	MENU_FIELD("String", "Kind", {Title = "#acf.menu.fields.acf_control_rod.kind", Default = "Steering", Choices = {
		{ Value = "Steering", Label = "#acf.menu.control_rods.steering" },
		{ Value = "Airbrake", Label = "#acf.menu.control_rods.airbrake" },
		{ Value = "Sweep", Label = "#acf.menu.control_rods.sweep" },
	}})

	-- What the AIO steers with it. None of them leaves it to the AIO to work out
	MENU_FIELD("Boolean", "Pitch", {Title = "#acf.menu.fields.acf_control_rod.pitch", Default = false})
	MENU_FIELD("Boolean", "Roll",  {Title = "#acf.menu.fields.acf_control_rod.roll", Default = false})
	MENU_FIELD("Boolean", "Yaw",   {Title = "#acf.menu.fields.acf_control_rod.yaw", Default = false})
	MENU_FIELD("Boolean", "Flaps", {Title = "#acf.menu.fields.acf_control_rod.flaps", Default = false})

	-- How far each of those may turn it
	MENU_FIELD("Number", "PitchTravel", {Title = "#acf.menu.fields.acf_control_rod.pitch_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})
	MENU_FIELD("Number", "RollTravel",  {Title = "#acf.menu.fields.acf_control_rod.roll_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})
	MENU_FIELD("Number", "YawTravel",   {Title = "#acf.menu.fields.acf_control_rod.yaw_travel", Min = 1, Max = 90, Default = 20, Decimals = 1})

	-- Lists of steps, see ACF.ReadRodSteps
	MENU_FIELD("String", "FlapSteps",  {Title = "#acf.menu.control_rods.flap_steps", Default = "15;35"})
	MENU_FIELD("String", "SweepSteps", {Title = "#acf.menu.control_rods.sweep_steps", Default = "0@0;25@350;50@550"})
end, "Control Rod")

-- Limits of the lists of steps. Angles in degrees, speeds in knots
ACF.RodFlapSteps  = { Min = -60, Max = 60, Most = 8 }
ACF.RodSweepSteps = { Min = -45, Max = 75, Most = 12, Speed = 2000 }

--- Reads a list of steps: angles with a ; between them, a swing wing's each with @ and the speed it starts at.
--- Those come back slowest first, and the first one always starts at 0
function ACF.ReadRodSteps(Text, Limits)
	local Steps = {}

	for Part in tostring(Text or ""):gmatch("[^;]+") do
		local Angle, Speed = Part:match("^%s*(%-?[%d%.]+)%s*@?%s*([%d%.]*)%s*$")

		Angle = tonumber(Angle)

		if Angle and #Steps < Limits.Most then
			Steps[#Steps + 1] = { Angle = math.Clamp(Angle, Limits.Min, Limits.Max), Speed = Limits.Speed and math.Clamp(tonumber(Speed) or 0, 0, Limits.Speed) or nil }
		end
	end

	if not Steps[1] then Steps[1] = { Angle = 0, Speed = Limits.Speed and 0 or nil } end

	if Limits.Speed then
		table.sort(Steps, function(A, B) return A.Speed < B.Speed end)

		Steps[1].Speed = 0
	end

	return Steps
end

--- The other way round
function ACF.WriteRodSteps(Steps)
	local Parts = {}

	for I, Step in ipairs(Steps) do Parts[I] = Step.Speed and ("%s@%s"):format(Step.Angle, Step.Speed) or tostring(Step.Angle) end

	return table.concat(Parts, ";")
end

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
