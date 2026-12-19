jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Pivoting   = Drivetrain.Pivoting or {}

Drivetrain.Pivoting = Pivoting

local abs  = math.abs
local huge = math.huge

local TOLERANCE  = 1e-12 -- Relative overshoot of its capacity before a locked clutch counts as slipping
local NOISE      = 1e-12 -- Relative to the clutch's speeds. A slip reversal smaller than this is rounding
local MAX_STALLS = 3     -- Rounds without fewer violations before only one clutch is flipped per round

--- Before each solve. A clutch that ended the last one slipping most likely still does, so it starts at its
--- capacity again. One a limit fixed keeps its impulse. One made rigid since, such as a differential locked
--- while it slipped, has no capacity to start at.
--- @param Clutches table
--- @param Bound table # Whether each clutch ended the last solve at its capacity
--- @param BoundSign table # Which way it pushed there
function Pivoting.WarmStart(Clutches, Bound, BoundSign)
	for C = 1, #Clutches do
		local Clutch = Clutches[C]
		local Max    = Clutch.MaxImpulse

		if Bound[C] and BoundSign[C] and Max > 0 and Max < huge and not Clutch.Fixed then
			Clutch.Impulse = BoundSign[C] * Max
		else
			Bound[C] = false
		end
	end
end

--- @param State table
function Pivoting.Begin(State)
	State.Best   = huge
	State.Stalls = 0
	State.Single = false
end

--- Flips every violating clutch between locked and slipping while that keeps reducing the violations, then
--- only the first one each round, which cannot cycle when the answer is unique.
--- @param State table
--- @param Clutches table
--- @param Free table
--- @param Bound table
--- @param After table
--- @param Wants table
--- @return boolean # Whether another round is needed
function Pivoting.Settle(State, Clutches, Free, Bound, After, Wants)
	local Count      = #Clutches
	local Violations = 0
	local First      = 0

	for C = 1, Count do
		local Clutch = Clutches[C]
		local Flip   = false

		if Free[C] then
			Flip = abs(Clutch.Impulse) > Clutch.MaxImpulse * (1 + TOLERANCE)
		elseif Bound[C] then
			-- Positive impulse lowers the slip, so a clutch at capacity that reverses it pushes too hard
			local Slip  = After[C]
			local Noise = 0

			for Terminal = 1, Clutch.Terminals do
				Noise = Noise + abs(Clutch:GetSense(Terminal) * Clutch:GetBody(Terminal).Omega)
			end

			Noise = NOISE * Noise

			Flip = Clutch.Impulse > 0 and Slip < -Noise or Clutch.Impulse < 0 and Slip > Noise
		end

		Wants[C] = Flip

		if Flip then
			Violations = Violations + 1

			if First == 0 then First = C end
		end
	end

	if Violations == 0 then return false end

	if Violations < State.Best then
		State.Best   = Violations
		State.Stalls = 0
	else
		State.Stalls = State.Stalls + 1

		if State.Stalls >= MAX_STALLS then State.Single = true end
	end

	for C = State.Single and First or 1, State.Single and First or Count do
		if Wants[C] then
			local Clutch = Clutches[C]

			if Bound[C] then
				Bound[C] = false
			else
				local Max = Clutch.MaxImpulse

				Clutch.Impulse = Clutch.Impulse > 0 and Max or -Max
				Bound[C]       = true
			end
		end
	end

	return true
end

--- For when the rounds run out. Clamps every impulse to its clutch's capacity and marks those at capacity as
--- slipping, so nothing over capacity is committed or read as locked.
--- @param Clutches table
--- @param Bound table
function Pivoting.Project(Clutches, Bound)
	for C = 1, #Clutches do
		local Clutch = Clutches[C]
		local Max    = Clutch.MaxImpulse

		if Max > 0 and not Clutch.Fixed and abs(Clutch.Impulse) >= Max * (1 - TOLERANCE) then
			Clutch.Impulse = Clutch.Impulse > 0 and Max or -Max
			Bound[C]       = true
		end
	end
end

--- After a solve: marks every clutch at its capacity or fixed by a limit as slipping, and keeps which way it
--- pushed for the next warm start.
--- @param Clutches table
--- @param Bound table
--- @param BoundSign table
function Pivoting.Finish(Clutches, Bound, BoundSign)
	for C = 1, #Clutches do
		local Clutch = Clutches[C]

		Clutch.Saturated = Bound[C] or Clutch.Fixed

		if Bound[C] then BoundSign[C] = Clutch.Impulse < 0 and -1 or 1 end
	end
end
