local ACF      = ACF
local Mobility = ACF.Mobility
local Sizing   = Mobility.Sizing or {}

Mobility.Sizing = Sizing

-- A gearbox's rating caps the torque at its input, so it is sized for the most torque that can reach it

local min   = math.min
local floor = math.floor
local Round = math.Round
local Clamp = math.Clamp
local Seen  = {}
local Path  = {}

-- Engines on one shaft turn as one, so any of them can push its torque into anything on it. Sums the peak
-- torque of every engine sharing a shaft with those driving the gearbox.
local function GetShaftTorque(Gearbox)
	local GetShaft = Mobility.Drivetrain.GetShaft
	local Total    = 0

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) and not Seen[Engine] then
			for _, Member in ipairs(GetShaft(Engine, Seen)) do
				Total = Total + Member.PeakTorqueHeld
			end
		end
	end

	table.Empty(Seen)

	return Total
end

--- @param Gearbox entity
--- @param Input number # Nm reaching its input, which its rating caps
--- @return number # Nm it passes on in its lowest gear, 0 in neutral
--- @return number # How many times it multiplies torque there, losses included
function Sizing.GetLowGearOutput(Gearbox, Input)
	local Ratio = Gearbox:GetLowestRatio()

	if Ratio <= Mobility.Drivetrain.MinRatio then return 0, 0 end

	local Efficiency = Gearbox:GetRatedEfficiency()

	return min(Input, Gearbox.MaxTorque) * Efficiency / Ratio, Efficiency / Ratio
end

--- Most torque that can reach a gearbox's input: every engine on its shaft at peak and every gearbox ahead in
--- its lowest gear, capped at its rating, all landing here as when the other side of a split is declutched to
--- steer. A gearbox reached by two paths counts on both, which errs large. A flywheel's kick as a clutch bites
--- is left out, as it lasts a moment.
--- @param Gearbox entity
--- @return number # Nm
function Sizing.GetMostInput(Gearbox)
	if Path[Gearbox] then return 0 end -- A loop of links back to this gearbox adds nothing

	Path[Gearbox] = true

	local Total = next(Gearbox.Engines) and GetShaftTorque(Gearbox) or 0

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then
			Total = Total + Sizing.GetLowGearOutput(Source, Sizing.GetMostInput(Source))
		end
	end

	Path[Gearbox] = nil

	return Total
end

--- The gearbox linked ahead whose reduction multiplies the most torque into this one.
--- @param Gearbox entity
--- @return entity|nil # None if no gearbox ahead multiplies torque
--- @return number|nil # How many times it multiplies torque in its lowest gear, losses included
function Sizing.GetMultiplier(Gearbox)
	local Best, BestTorque, BestMult = nil, 0, nil

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then
			local Torque, Mult = Sizing.GetLowGearOutput(Source, Sizing.GetMostInput(Source))

			if Mult > 1 and Torque > BestTorque then Best, BestTorque, BestMult = Source, Torque, Mult end
		end
	end

	return Best, BestMult
end

--- Smallest allowed scale, to the menu's two decimals, whose rating takes the torque. The largest allowed if
--- none does.
--- @param Gearbox entity
--- @param Torque number Nm
--- @return number # Scale
--- @return number # Its rating, Nm
function Sizing.GetScaleFor(Gearbox, Torque)
	local Exponent = ACF.GearboxTorqueScale
	local MaxSize  = ACF.GearboxMaxSize
	local Base     = Gearbox.BaseTorque
	local Scale    = Clamp(floor((Torque / Base) ^ (1 / Exponent) * 100) / 100, ACF.GearboxMinSize, MaxSize)
	local _, _, Rating = ACF.GetGearboxStats(0, Scale, Base)

	-- The scale rounds down to two decimals and the rating to tens, so the root alone can fall just short
	while Rating < Torque and Scale < MaxSize do
		Scale = Round(Scale + 0.01, 2)

		_, _, Rating = ACF.GetGearboxStats(0, Scale, Base)
	end

	return Scale, Rating
end
