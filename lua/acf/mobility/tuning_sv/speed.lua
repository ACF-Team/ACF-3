local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local MS_TO_KMH = 3.6
local MIN_SPEED = 20 -- km/h, as the window's slider starts at
local MAX_SPEED = 300
local STEP      = 5
local SENSIBLE  = 15 -- Seconds a vehicle should take to its top speed

--- @return number # A sensible top speed to gear for, km/h
--- @return number # The fastest its engines can hold on flat ground, km/h
--- @return number # The slowest to gear for, km/h
function Tuning.GetSpeeds(Vehicle)
	local Most  = math.Clamp(math.floor(Vehicle.Power / Vehicle.Rolling * MS_TO_KMH / STEP) * STEP, MIN_SPEED, MAX_SPEED)
	local Speed = MIN_SPEED

	while Speed + STEP <= Most do
		local Times = Mobility.Estimates.GetTimes(Vehicle.Mass, Vehicle.Grip, Vehicle.Power, Vehicle.Rolling,
			(Speed + STEP) / MS_TO_KMH, true)

		if not Times or Times[#Times] > SENSIBLE then break end

		Speed = Speed + STEP
	end

	return Speed, Most, MIN_SPEED
end

--- @param Speed number # km/h that the gearboxes can't reduce enough for
--- @param Resizes boolean
--- @return number? # The slowest they can, nil if there is none or it's fine as it is
function Tuning.GetSlowestSpeed(Vehicle, Speed, Resizes)
	local _, High = Tuning.GetSpeeds(Vehicle)
	local Low     = math.floor(Speed)

	local function Suffices(Value) return select(2, Tuning.GetGearing(Vehicle, Value / MS_TO_KMH, Resizes)) end

	if Low >= High or Suffices(Low) or not Suffices(High) then return end

	while High - Low > 1 do
		local Middle = math.floor((Low + High) / 2)

		if Suffices(Middle) then High = Middle else Low = Middle end
	end

	return High
end
