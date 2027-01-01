local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local abs, min, max = math.abs, math.min, math.max
local Round         = math.Round

local RPM_TO_RADS  = ACF.RPMToRadS
local PAST_TOP     = 1.05 -- Top gear reaches this much more than the speed asked for, to still pull there
local NEAR_REDLINE = 0.97 -- Share of the redline to count on, as an engine makes nothing past it
local CLIMB        = math.sin(math.rad(45)) -- Steepest slope the lowest gear is for. Tires hold on nothing steeper
local MIN_SPREAD   = 3 -- Times that the lowest gear multiplies torque over the highest, at least and at most
local MAX_SPREAD   = 15
local STEP         = 0.005 -- To try the last gearbox's ratio in

local function GetSign(Number) return Number < 0 and -1 or 1 end

local function RoundUp(Ratio) return math.ceil(Ratio * 100 - 1e-6) * 0.01 end

do -- MARK: One gearbox
	-- Gives its highest gear a ratio, as much of it in the final drive as that can have. Any others keep their steps to it
	local function SetRatio(Settings, Ratio)
		local Gears   = Settings.Gears
		local Forward = Tuning.GetForwardGears(Settings)
		local Size    = abs(Gears[Forward[#Forward]])
		local Final   = ACF.ClampGearRatio(Ratio, Settings.FinalRatios)

		Settings.FinalDrive = GetSign(Settings.FinalDrive) * Final

		if Settings.IsCVT then return end

		for Index, Gear in ipairs(Gears) do Gears[Index] = ACF.ClampGearRatio(Gear / Size * Ratio / Final, Settings.GearRatios) end
	end

	-- Spreads the gears evenly from Low times Top to Top, in the order they were
	local function SetGears(Settings, Low, Top)
		local Gears   = Settings.Gears
		local Limits  = Settings.GearRatios
		local Forward = Tuning.GetForwardGears(Settings)

		Low = max(Low, 1 / Limits.Max / Top) -- So they stay evenly spread

		local Reverse = ACF.ClampGearRatio(Round(Low * Top, 2), Limits)

		for Index, Gear in ipairs(Gears) do
			if Gear ~= 0 then Gears[Index] = GetSign(Gear) * Reverse end
		end

		for Rank, Index in ipairs(Forward) do
			local Share = #Forward > 1 and (#Forward - Rank) / (#Forward - 1) or 0

			Gears[Index] = GetSign(Gears[Index]) * ACF.ClampGearRatio(Round(Top * Low ^ Share, 2), Limits)
		end

		if not Settings.IsAutomatic then return end

		table.sort(Gears, function(A, B) return abs(A) < abs(B) end) -- It shifts through them in order

		Settings.Reverse = -GetSign(Gears[1]) * Reverse
	end

	local function SetCVT(Settings, Limits, Low)
		Settings.MinRPM   = Round(Limits.PeakMin)
		Settings.MaxRPM   = max(Round(Limits.PeakMax), Settings.MinRPM + 100)
		Settings.Gears[2] = -Round(math.Clamp(Low * 2, 0.1, 0.5), 2)
	end

	-- Gives one that shifts its gears, from Low times its highest ratio up to that. Gears are kept to two decimals, as the
	-- menu shows them, so the final drive takes as much as leaves the top gear at its largest, where those cost the least
	local function SetShifter(Settings, Limits, Highest, Low)
		local Top   = Settings.IsCVT and 1 or 1 / Settings.GearRatios.Min
		local Final = ACF.ClampGearRatio(Settings.IsCVT and Highest or RoundUp(Highest / Top), Settings.FinalRatios) -- Its top gear makes up for the rest

		Settings.FinalDrive = GetSign(Settings.FinalDrive) * Final

		if Settings.IsCVT then
			SetCVT(Settings, Limits, Low)
		else
			SetGears(Settings, Low, Highest / Final)
		end
	end

	--- @param Settings table # Of the gearbox
	--- @param Limits table # Of its engines
	--- @param Highest number
	--- @param Low number? # Lowest ratio as a share of the highest, for one that shifts for speed
	function Tuning.SetGearbox(Settings, Limits, Highest, Low)
		if Low and Tuning.IsShifter(Settings) then
			SetShifter(Settings, Limits, Highest, Low)
		else
			SetRatio(Settings, Highest)
		end
	end
end

do -- MARK: Sizes
	--- Gives gearboxes the scale that their overlay would ask for.
	function Tuning.SetScales(Train, Settings)
		for _, Level in ipairs(Train.Levels) do
			for _, Gearbox in ipairs(Level) do
				local Own = Settings[Gearbox]

				Own.Scale, Own.Rating = Mobility.Sizing.GetScaleFor(Gearbox, Tuning.GetMostInput(Gearbox, Settings))
			end
		end
	end

	--- @return number # How many gearboxes get more torque than they can take
	function Tuning.GetTooSmall(Settings)
		local Count = 0

		for Gearbox, Own in pairs(Settings) do
			if not Own.IsAside and Tuning.GetMostInput(Gearbox, Settings) > Own.Rating then Count = Count + 1 end
		end

		return Count
	end
end

do -- MARK: A drivetrain
	local function SetLevel(Train, Settings, Index, ...)
		for _, Gearbox in ipairs(Train.Levels[Index]) do Tuning.SetGearbox(Settings[Gearbox], Train.Limits, ...) end
	end

	-- Reversers, and what is before a CVT, as its target RPM is for its own input. Anything else between the one that shifts
	-- and the last keeps its ratio, as there is no telling what it is for
	local function SetPassing(Train, Settings, Main)
		for Index = 1, #Train.Levels - 1 do
			local Own        = Settings[Train.Levels[Index][1]]
			local IsReverser = Own.Gears[1] == -(Own.Gears[2] or 0) and not Tuning.IsShifter(Own)
			local IsBefore   = Main and Main.IsCVT and Index < Train.Main

			if Index ~= Train.Main and (IsReverser or IsBefore) then SetLevel(Train, Settings, Index, 1) end
		end
	end

	-- Ratio of the levels after From, other than the last and the one that shifts
	local function GetPassing(Train, Settings, From)
		local Ratio = 1

		for Index = From + 1, #Train.Levels - 1 do
			if Index ~= Train.Main then Ratio = Ratio * Tuning.GetLowest(Settings[Train.Levels[Index][1]]) end
		end

		return Ratio
	end

	-- Of its top gear, from the engine
	local function GetTop(Gearbox, Settings)
		local Own     = Settings[Gearbox]
		local Forward = Tuning.GetForwardGears(Own)
		local Top     = (Own.IsCVT and 1 or Own.Gears[Forward[#Forward]]) * Own.FinalDrive
		local Source  = next(Gearbox.GearboxIn)

		return Source and Top * GetTop(Source, Settings) or Top
	end

	--- @return number # Ratio from engine to wheels that reaches the speed in top gear
	--- @return number # Lowest ratio worth having as a share of that. It spins the wheels, or climbs the steepest slope and turns in place
	local function GetEnds(Vehicle, Train, Settings, Main, Speed)
		local Limits     = Train.Limits
		local TopRPM     = Main and Main.IsCVT and Limits.PeakMax or Limits.Limit * NEAR_REDLINE
		local Top        = Speed * PAST_TOP / Train.Radius / (TopRPM * RPM_TO_RADS)
		local Torque     = 0
		local Efficiency = 1

		for _, Other in ipairs(Vehicle.Trains) do Torque = Torque + Other.Limits.Launch end
		for _, Level in ipairs(Train.Levels) do Efficiency = Efficiency * Settings[Level[1]].Efficiency end

		local Climb = Vehicle.Mass * Mobility.Estimates.GetGravity() * CLIMB
		local Push  = min(Vehicle.Grip, max(Climb, Vehicle.Pivot) + Vehicle.Rolling)

		return Top, math.Clamp(Torque * Efficiency / (Push * Train.Radius) / Top, 1 / MAX_SPREAD, 1 / MIN_SPREAD)
	end

	-- Shares a ratio between the one that shifts and the last. The more the first has, the less torque the others carry
	local function Split(Train, Settings, Main, Ratio, Low, Resizes)
		local Least, Most = Tuning.GetReach(Settings[Train.Levels[#Train.Levels][1]])
		local _, Highest  = Tuning.GetReach(Main)
		local Last        = math.Clamp(Ratio / (Main.IsCVT and Highest or 1), Least, Most) -- A CVT's lowest ratio multiplies torque a lot

		while true do
			SetLevel(Train, Settings, Train.Main, Ratio / Last, Low)
			SetLevel(Train, Settings, #Train.Levels, Last)

			local Next = Last - STEP

			if Resizes or Tuning.GetTooSmall(Settings) == 0 or Next < Least or Ratio / Next > Highest then return end

			Last = Next
		end
	end

	-- Where the engine leaves its powerband
	local function SetShiftPoints(Train, Settings)
		local Last  = Train.Main < #Train.Levels and Tuning.GetLowest(Settings[Train.Levels[#Train.Levels][1]]) or 1
		local After = GetPassing(Train, Settings, Train.Main) * Last
		local Speed = Train.Limits.PeakMax * RPM_TO_RADS * After * Train.Radius / ACF.InchToMeter

		for _, Gearbox in ipairs(Train.Levels[Train.Main]) do
			local Own = Settings[Gearbox]

			for Index, Gear in ipairs(Own.Gears) do Own.ShiftPoints[Index] = Round(Speed * abs(Gear * Own.FinalDrive)) end
		end
	end

	--- Has what gearboxes without wheels drive, such as waterjets, turn as before.
	--- @param Old table # Settings by gearbox, as they are
	--- @param New table # As they should be, changed in place
	function Tuning.KeepAside(Old, New)
		for Gearbox, Own in pairs(New) do
			local Source = next(Gearbox.GearboxIn)

			if Own.IsAside and Source and not New[Source].IsAside then
				local Final = Own.FinalDrive * GetTop(Source, Old) / GetTop(Source, New)

				Own.FinalDrive = ACF.ClampGearRatio(Final, Own.FinalRatios)
			end
		end
	end

	--- @param Vehicle table # From GetVehicle
	--- @param Speed number # Top speed to gear for, m/s
	--- @param Resizes boolean # Whether gearboxes may change their scale
	--- @return table # New settings by gearbox
	--- @return boolean # Whether they reduce as much as that takes
	function Tuning.GetGearing(Vehicle, Speed, Resizes)
		local Settings = table.Copy(Vehicle.Settings)
		local Suffices = true

		for _, Train in ipairs(Vehicle.Trains) do
			local Main = Train.Main and Settings[Train.Levels[Train.Main][1]]

			SetPassing(Train, Settings, Main)

			local Top, Low = GetEnds(Vehicle, Train, Settings, Main, Speed)
			local Ratio    = Top / GetPassing(Train, Settings, 0)

			if Main and Train.Main < #Train.Levels then
				Split(Train, Settings, Main, Ratio, Low, Resizes)
			else
				SetLevel(Train, Settings, #Train.Levels, Round(Ratio, 3), Low)
			end

			if abs(GetTop(Train.Levels[#Train.Levels][1], Settings)) > Top * 1.05 then Suffices = false end
			if Main and Main.IsAutomatic then SetShiftPoints(Train, Settings) end
			if Resizes then Tuning.SetScales(Train, Settings) end
		end

		return Settings, Suffices
	end
end
