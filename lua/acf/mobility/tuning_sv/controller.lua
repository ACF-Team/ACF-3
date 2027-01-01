local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local Defaults = include("entities/acf_controller/modules/defaults.lua")

local SHIFT_MARGIN = 100 -- RPM inside the powerband that a controller shifts at, as it sets for itself
local SHIFT_ROOM   = 1.05 -- Share past the largest gear step that the window spans, so an upshift lands inside it
local PERCENT      = 0 -- Its brake unit
local MPH          = 1 -- Its speed unit
local KMH_PER_MPH  = 1.609344
local CAR_STEERING = { SteerPercent1 = 1, SteerRate = 2 }

--- @return boolean # Whether anything changed
local function Set(Controller, Name, Value)
	if Controller["Get" .. Name](Controller) == Value then return false end

	Controller["Set" .. Name](Controller, Value)

	return true
end

local function FixBrakes(Controller)
	local Strength = Set(Controller, "BrakeStrength", Defaults.BrakeStrength)
	local Top      = Set(Controller, "BrakeStrengthTop", Defaults.BrakeStrengthTop)
	local Unit     = Set(Controller, "BrakeUnit", PERCENT)

	return Strength or Top or Unit
end

-- Of the engines that drive a gearbox
local function GetLimits(Vehicle, Gearbox)
	for _, Train in ipairs(Vehicle.Trains) do
		for _, Level in ipairs(Train.Levels) do
			if table.HasValue(Level, Gearbox) then return Train.Limits end
		end
	end
end

-- Most that one forward gear multiplies the next one's ratio by
local function GetLargestStep(Gearbox)
	local Forward = {}

	for _, Ratio in pairs(Gearbox:ACF_GetUserVar("Gears")) do
		if Ratio > 0 then Forward[#Forward + 1] = Ratio end
	end

	table.sort(Forward)

	local Step = 1

	for Index = 2, #Forward do Step = math.max(Step, Forward[Index] / Forward[Index - 1]) end

	return Step
end

-- Only if they don't suit the engine, or are closer together than the gears, which would leave no gear in between
local function FixShifting(Vehicle, Controller)
	local Main   = Controller:ACF_GetUserVar("Gearbox")
	local Limits = IsValid(Main) and GetLimits(Vehicle, Main)

	if not Limits or Main.ClassData.ShiftsItself or Controller:GetDisableAutoShifter() then return false end

	local Min, Max = Controller:GetShiftMinRPM(), Controller:GetShiftMaxRPM()
	local Step     = GetLargestStep(Main) * SHIFT_ROOM

	if Min < Max and Min < Limits.PeakMax and Max > Limits.PeakMin and Max < Limits.Limit and Max >= Min * Step then return false end

	local Margin = math.min((Limits.PeakMax - Limits.PeakMin) * 0.25, SHIFT_MARGIN)
	local Top    = Limits.PeakMax - Margin

	Set(Controller, "ShiftMinRPM", math.Round(math.min(Limits.PeakMin + Margin, Top / Step)))
	Set(Controller, "ShiftMaxRPM", math.Round(Top))

	return true
end

-- Only if its steer plates never turn
local function FixSteering(Controller)
	if not next(Controller:ACF_GetUserVar("SteerPlates")) then return false end

	local Turns = false

	for Index = 1, 4 do Turns = Turns or Controller["GetSteerPercent" .. Index](Controller) ~= 0 end

	local Percent = not Turns and Set(Controller, "SteerPercent1", CAR_STEERING.SteerPercent1)
	local Rate    = Controller:GetSteerRate() == 0 and Set(Controller, "SteerRate", CAR_STEERING.SteerRate)

	return Percent or Rate
end

-- Where its brake and steering settings reach their Top values, at the speed geared for
local function FixSpeedTop(Controller, Speed)
	local Own = Controller:GetSpeedUnit() == MPH and Speed / KMH_PER_MPH or Speed

	return Set(Controller, "SpeedTop", math.max(math.Round(Own), Controller:GetSpeedLow() + 1))
end

--- @param Done table # Gets a line for each thing that changed
--- @param Speed number # km/h geared for
function Tuning.FixControllers(Vehicle, Done, Speed)
	for _, Controller in ipairs(Vehicle.Controllers) do
		if FixBrakes(Controller) then Done[#Done + 1] = "Set your AIO controller's brakes to default values." end
		if FixShifting(Vehicle, Controller) then Done[#Done + 1] = "Optimized your AIO controller's shift RPM values." end
		if FixSteering(Controller) then Done[#Done + 1] = "Enabled your AIO controller's car steering." end
		if FixSpeedTop(Controller, Speed) then Done[#Done + 1] = "Set your AIO controller's top speed for braking and steering." end
	end
end
