local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local Layout = Mobility.Drivetrain.Layout

local function Refuse(Text, Title) return { Title = Title or "Can't fix this vehicle", Text = Text } end

local BASEPLATE = Refuse("ACF relies on the presence of an ACF baseplate entity to properly calculate the physical / parented mass ratio of vehicles. Your wheels will not get the correct amount of torque without one. Go to the ACF Menu, then Entities, and finally Baseplates; all you need to do from there is right click your prop baseplate to seamlessly convert it into an ACF baseplate.", "Missing ACF baseplate")
local AIRCRAFT  = Refuse("This troubleshooter only works on ground vehicles.")
local UNLINKED  = Refuse("This troubleshooter only works if the engines drive wheels; link your engines, gearboxes, and wheels together first.")
local DIRECT    = Refuse("Your engine is linked straight to a wheel, so there is nothing to gear. Put a gearbox between them first.")
local UNEVEN    = Refuse("Some of your wheels have more gearboxes between them and the engine than others. This troubleshooter can only gear vehicles where every wheel has the same number.")
local WATERJET  = Refuse("This troubleshooter only works with waterjets that have a gearbox of their own. Yours share one with your wheels.")
local NEUTRAL   = Refuse("One of your gearboxes only has gears with a ratio of 0, so it can't drive anything.")

do -- MARK: Drivetrains
	local function LeadsToWheels(Gearbox)
		if next(Gearbox:GetDrivenWheels()) then return true end

		for Target in pairs(Gearbox:GetDrivenGearboxes()) do
			if LeadsToWheels(Target) then return true end
		end

		return false
	end

	local function AddLeading(Set, Gearboxes)
		for Gearbox in pairs(Gearboxes) do
			if LeadsToWheels(Gearbox) then Set[Gearbox] = true end
		end
	end

	-- Sorts gearboxes into levels, those the engines drive first. The last one has to drive every wheel, as each level gets one
	-- ratio
	local function GetLevels(Train)
		local Levels, Seen = {}, {}
		local Current      = {}

		for _, Engine in ipairs(Train.Engines) do
			if next(Engine:GetDrivenWheels()) then return nil, DIRECT end

			AddLeading(Current, Engine:GetDrivenGearboxes())
		end

		while next(Current) do
			local Level          = Mobility.Drivetrain.SortEntities(table.GetKeys(Current))
			local Drives, Passes = false, {}

			for _, Gearbox in ipairs(Level) do
				if next(Gearbox:GetDrivenEffectors()) then return nil, WATERJET end
				if Seen[Gearbox] then return nil, UNEVEN end

				Seen[Gearbox] = true
				Drives        = Drives or next(Gearbox:GetDrivenWheels()) ~= nil

				AddLeading(Passes, Gearbox:GetDrivenGearboxes())
			end

			if Drives == (next(Passes) ~= nil) then return nil, UNEVEN end

			Levels[#Levels + 1] = Level
			Current             = Passes
		end

		return Levels, nil, Seen
	end

	-- Nm it pulls away with. A launch clutch holds it at its bite speed, below its peak, until the vehicle moves
	local function GetLaunchTorque(Engine, BiteRPM)
		if not Engine:HasLaunchClutch() then return Engine.PeakTorque end

		return Engine.TypeData:GetDrive(Engine:GetTable(), 1, BiteRPM * ACF.RPMToRadS)
	end

	-- What all of a shaft's engines can do
	local function GetLimits(Engines)
		local Limits = { Launch = 0, Limit = math.huge, PeakMin = 0, PeakMax = math.huge }
		local Idle   = 0

		for _, Engine in ipairs(Engines) do Idle = math.max(Idle, Engine.IdleRPM) end

		local BiteRPM = Mobility.Drivetrain.Limits.LaunchClutch.GetBiteRPM(Idle)

		for _, Engine in ipairs(Engines) do
			Limits.Launch  = Limits.Launch + GetLaunchTorque(Engine, BiteRPM)
			Limits.Limit   = math.min(Limits.Limit, Engine.LimitRPM)
			Limits.PeakMin = math.max(Limits.PeakMin, Engine.PeakMinRPM)
			Limits.PeakMax = math.min(Limits.PeakMax, Engine.PeakMaxRPM)
		end

		return Limits
	end

	-- The first level that shifts for speed, nil if none does
	local function GetMain(Levels, Settings)
		for Index, Level in ipairs(Levels) do
			if Tuning.IsShifter(Settings[Level[1]]) then return Index end
		end
	end

	--- @param Found table # A Layout
	--- @param Settings table # Filled with those of its gearboxes
	--- @return table? # Engines, Levels of gearboxes, Main (index of the one that shifts), its Wheels, their Radius (m) and Limits of its engines
	--- @return table? # Why it can't be tuned
	function Tuning.GetTrain(Found, Settings)
		local Levels, Refusal, Leading = GetLevels(Found)

		if not Levels then return nil, Refusal end

		for _, Gearbox in ipairs(Found.Gearboxes) do
			Settings[Gearbox]         = Tuning.GetSettings(Gearbox)
			Settings[Gearbox].IsAside = not Leading[Gearbox] -- It leads to no wheels, such as one for a waterjet

			if Tuning.GetLowest(Settings[Gearbox]) <= 0 then return nil, NEUTRAL end
		end

		local _, Radius, Grip = Mobility.Estimates.SurveyWheels(Found.Wheels)

		return {
			Engines = Found.Engines,
			Levels  = Levels,
			Main    = GetMain(Levels, Settings),
			Wheels  = Found.Wheels,
			Radius  = Radius,
			Grip    = Grip,
			Limits  = GetLimits(Found.Engines),
		}
	end
end

do -- MARK: Vehicle
	local function AddTrain(Vehicle, Train)
		Vehicle.Trains[#Vehicle.Trains + 1] = Train
		Vehicle.Grip                        = math.max(Vehicle.Grip, math.min(Train.Grip, 1) * Vehicle.Mass * Mobility.Estimates.GetGravity()) -- Tire friction is capped at 1

		for _, Engine in ipairs(Train.Engines) do
			Vehicle.Power = Vehicle.Power + Engine.PeakPower * 1000 * Mobility.Estimates.GetPathEfficiency(Engine)
		end
	end

	--- Reads the vehicle that an engine or gearbox is on.
	--- @param Entity entity
	--- @return table? # Baseplate, Controllers, Mass (kg), Rolling (N), Grip (N its wheels can push with), Pivot (N its tracks push with to turn in place), Power (W at the wheels), Trains and Settings by gearbox
	--- @return table? # Why it can't be tuned: Title and Text
	function Tuning.GetVehicle(Entity)
		local Con       = Entity:CFW_GetContraption()
		local Baseplate = Con and Con.ACF_Baseplate

		if not IsValid(Baseplate) then return nil, BASEPLATE end
		if Baseplate:ACF_GetUserVar("BaseplateType").Flies then return nil, AIRCRAFT end

		local Parts   = Con.entsbyclass
		local Mass    = ACF.Contraption.UpdateMassRatio(Baseplate).ACF_TotalMass or 0
		local Seen    = {}
		local Vehicle = {
			Baseplate   = Baseplate,
			Controllers = Mobility.Drivetrain.SortEntities(table.GetKeys(Parts.acf_controller or {})),
			Mass        = Mass,
			Rolling     = Mobility.Estimates.GetRolling(Mass),
			Grip        = 0,
			Power       = 0,
			Trains      = {},
			Settings    = {},
		}

		for Engine in pairs(Parts.acf_engine or {}) do
			local Found = not Seen[Engine] and Layout.New(Engine)

			if Found and next(Found.Wheels) then -- One without wheels may still be for something else, such as a boat's jet
				local Train, Refusal = Tuning.GetTrain(Found, Vehicle.Settings)

				if not Train then return nil, Refusal end

				for _, Other in ipairs(Found.Engines) do Seen[Other] = true end

				AddTrain(Vehicle, Train)
			end
		end

		if not Vehicle.Trains[1] then return nil, UNLINKED end

		Vehicle.Pivot = Tuning.GetPivot(Vehicle)

		return Vehicle
	end
end
