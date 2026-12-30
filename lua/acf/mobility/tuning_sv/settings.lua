local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local abs = math.abs

-- What tuning works on: a gearbox's settings as plain data, so they can be worked out before anything changes. Ratios are
-- legacy ones.

--- @param Gearbox entity
--- @return table # Its settings as saved, the kind of gearbox and its rating
function Tuning.GetSettings(Gearbox)
	return {
		Gears       = table.Copy(Gearbox:ACF_GetUserVar("Gears")), -- A CVT's own table changes as it drives
		FinalDrive  = Gearbox.FinalDrive,
		Reverse     = Gearbox.Reverse,
		MinRPM      = Gearbox:ACF_GetUserVar("MinRPM"),
		MaxRPM      = Gearbox:ACF_GetUserVar("MaxRPM"),
		ShiftPoints = table.Copy(Gearbox:ACF_GetUserVar("ShiftPoints")),
		DiffSlip    = Gearbox.DiffSlip,
		Scale       = Gearbox.ScaleMult,
		Rating      = Gearbox.MaxTorque,
		Efficiency  = Gearbox:GetRatedEfficiency(),
		Lowest      = Gearbox.CVT and Gearbox.ClassData.LowestRatio or nil,
		GearRatios  = Gearbox.ClassData.GearRatios,
		FinalRatios = Gearbox.ClassData.FinalRatios,
		IsCVT       = Gearbox.CVT and true or false,
		IsAutomatic = Gearbox.Automatic and true or false,
	}
end

--- @return table # Index of each gear that drives forward, lowest first. Those are the positive ones, if it has any
function Tuning.GetForwardGears(Settings)
	local Gears   = Settings.Gears
	local Sign    = math.max(unpack(Gears)) > 0 and 1 or -1
	local Forward = {}

	for Index, Gear in ipairs(Gears) do
		if Gear * Sign > 0 then Forward[#Forward + 1] = Index end
	end

	table.sort(Forward, function(A, B) return abs(Gears[A]) < abs(Gears[B]) end)

	return Forward
end

--- Whether it changes its ratio as the vehicle speeds up.
function Tuning.IsShifter(Settings)
	if Settings.IsCVT or Settings.IsAutomatic then return true end

	local Forward = Tuning.GetForwardGears(Settings)

	return #Forward > 1 and Settings.Gears[Forward[1]] ~= Settings.Gears[Forward[#Forward]]
end

--- @return number # Ratio of its lowest gear forward with the final drive, 0 if it only has neutral
function Tuning.GetLowest(Settings)
	local Low = Settings.Lowest or abs(Settings.Gears[Tuning.GetForwardGears(Settings)[1]] or 0)

	return Low * abs(Settings.FinalDrive)
end

-- Of any gear, as reversing counts for how much torque it passes on
local function GetStrongest(Settings)
	local Lowest = Settings.Lowest or math.huge

	for Index, Gear in ipairs(Settings.Gears) do
		if Gear ~= 0 and not (Settings.IsCVT and Index == 1) then Lowest = math.min(Lowest, abs(Gear)) end
	end

	return Lowest * abs(Settings.FinalDrive)
end

--- What its highest gear can be with the final drive.
--- @return number # Lowest ratio
--- @return number # Highest ratio
function Tuning.GetReach(Settings)
	local Gears, Final = Settings.GearRatios, Settings.FinalRatios

	if Settings.IsCVT then return 1 / Final.Max, 1 / Final.Min end -- Its own ratio always goes up to 1

	return 1 / (Gears.Max * Final.Max), 1 / (Gears.Min * Final.Min)
end

--- Most torque that can reach a gearbox, as Sizing works it out, but with other settings.
--- @param Gearbox entity
--- @param Settings table # By gearbox
--- @return number # Nm
function Tuning.GetMostInput(Gearbox, Settings)
	if not next(Gearbox.GearboxIn) then return Mobility.Sizing.GetMostInput(Gearbox) end

	local Total = 0

	for Source in pairs(Gearbox.GearboxIn) do
		local Before = Settings[Source]

		Total = Total + math.min(Tuning.GetMostInput(Source, Settings), Before.Rating) * Before.Efficiency / GetStrongest(Before)
	end

	return Total
end
