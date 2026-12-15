local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local min      = math.min
local Round    = math.Round
local SAMPLES  = 16 -- Even speed steps up to the top speed, each with its time to reach
local SUBSTEPS = 8
local REACHED  = 0.99 -- A power-limited top speed is only ever approached, so the last step stops at this share

--- @param Power number # W reaching the wheels
--- @param Rolling number # N
--- @param Drag number # N at 1 m/s
--- @return number # m/s where the power meets rolling resistance and drag: Drag * v^3 + Rolling * v = Power
function Estimates.SolveSpeed(Power, Rolling, Drag)
	if Drag <= 0 then return Rolling > 0 and Power / Rolling or math.huge end

	local P = Rolling / Drag
	local Q = -Power / Drag
	local Root = math.sqrt(Q * Q * 0.25 + P * P * P / 27)
	local A, B = -Q * 0.5 + Root, -Q * 0.5 - Root

	return (A < 0 and -(-A) ^ (1 / 3) or A ^ (1 / 3)) + (B < 0 and -(-B) ^ (1 / 3) or B ^ (1 / 3))
end

--- On flat ground, pushed by the least of what the lowest gear, the best tire grip and the power allow, less
--- rolling resistance and drag.
--- @param Mass number # kg
--- @param Force number # N the gearing and grip allow
--- @param Power number # W
--- @param Rolling number # N
--- @param Drag number # N at 1 m/s
--- @param Speed number # m/s, the top speed
--- @param Gearing boolean # Whether the gearing caps the top speed, which is then reached
--- @return table? # s to reach each of SAMPLES even steps up to the top speed, math.huge from the first it can't
function Estimates.GetTimes(Mass, Force, Power, Rolling, Drag, Speed, Gearing)
	if Mass <= 0 or Speed <= 0 then return end

	local Times      = {}
	local Time, From = 0, 0

	for Sample = 1, SAMPLES do
		local To   = Speed * (Sample == SAMPLES and not Gearing and REACHED or Sample / SAMPLES)
		local Step = (To - From) / SUBSTEPS

		for I = 1, SUBSTEPS do
			local Mid = From + Step * (I - 0.5)
			local Net = min(Force, Power / Mid) - Rolling - Drag * Mid * Mid

			Time = Net > 0 and Time + Mass * Step / Net or math.huge
		end

		Times[Sample] = Round(Time, 1) -- Coarse like the mass, so burning fuel doesn't refresh the overlay
		From          = To
	end

	return Times
end
