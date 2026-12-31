local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local min      = math.min
local Round    = math.Round
local SAMPLES  = 16 -- Even speed steps up to the top speed, each with its time to reach
local SUBSTEPS = 8
local REACHED  = 0.99 -- A power-limited top speed is only ever approached, so the last step stops at this share

local STANDARD_GRAVITY = 9.81 -- m/s^2 the drivetrain counts rolling resistance with

--- m/s^2 that physics pulls with, so what tires press on the ground with and slopes hold back with. The default
--- sv_gravity is about 1.55 times Earth's.
--- @return number
function Estimates.GetGravity()
	return physenv.GetGravity():Length() * ACF.InchToMeter
end

--- @param Mass number # kg
--- @return number # N of rolling resistance, as the drivetrain applies it
function Estimates.GetRolling(Mass)
	return ACF.RollingResistance * Mass * STANDARD_GRAVITY
end

--- On flat ground, pushed by the least of what the lowest gear, the best tire grip and the power allow, less
--- rolling resistance.
--- @param Mass number # kg
--- @param Force number # N the gearing and grip allow
--- @param Power number # W
--- @param Rolling number # N
--- @param Speed number # m/s, the top speed
--- @param Gearing boolean # Whether the gearing caps the top speed, which is then reached
--- @return table? # s to reach each of SAMPLES even steps up to the top speed, math.huge from the first it can't
function Estimates.GetTimes(Mass, Force, Power, Rolling, Speed, Gearing)
	if Mass <= 0 or Speed <= 0 then return end

	local Times      = {}
	local Time, From = 0, 0

	for Sample = 1, SAMPLES do
		local To   = Speed * (Sample == SAMPLES and not Gearing and REACHED or Sample / SAMPLES)
		local Step = (To - From) / SUBSTEPS

		for I = 1, SUBSTEPS do
			local Mid = From + Step * (I - 0.5)
			local Net = min(Force, Power / Mid) - Rolling

			Time = Net > 0 and Time + Mass * Step / Net or math.huge
		end

		Times[Sample] = Round(Time, 1) -- Coarse like the mass, so burning fuel doesn't refresh the overlay
		From          = To
	end

	return Times
end
