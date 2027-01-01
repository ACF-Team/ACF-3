local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local MS_TO_KMH = 3.6

local SHORT = "Your gearboxes can't reduce enough for this speed; add another gearbox between your engine and wheels."

local function CountGearboxes(Count) return Count == 1 and "1 gearbox" or Count .. " gearboxes" end

-- What changed, in words for someone new to all this. The numbers are on the gearboxes' own overlays
local function GetDone(Old, New, Speed, WasBackward)
	local Geared, Targeted, Shifts, Slips, Resized = false, false, false, false, 0

	for Gearbox, Own in pairs(New) do
		local Before = Old[Gearbox]

		Geared   = Geared or not ACF.SameData(Own.Gears, Before.Gears) or math.abs(Own.FinalDrive) ~= math.abs(Before.FinalDrive)
		Targeted = Targeted or Own.MinRPM ~= Before.MinRPM or Own.MaxRPM ~= Before.MaxRPM
		Shifts   = Shifts or not ACF.SameData(Own.ShiftPoints, Before.ShiftPoints)
		Slips    = Slips or Own.DiffSlip ~= Before.DiffSlip
		Resized  = Resized + (Own.Scale ~= Before.Scale and 1 or 0)
	end

	local Done = {}

	if WasBackward then Done[#Done + 1] = "Your vehicle now drives forward." end
	if Geared then Done[#Done + 1] = ("Optimized your gearing for %s km/h."):format(math.Round(Speed)) end
	if Targeted then Done[#Done + 1] = "Optimized your CVT's target RPM values." end
	if Shifts then Done[#Done + 1] = "Optimized your automatic's shift speeds." end
	if Resized > 0 then Done[#Done + 1] = ("Resized %s to handle torque."):format(CountGearboxes(Resized)) end
	if Slips then Done[#Done + 1] = "Changed your differential slip for improved handling." end

	return Done
end

local function LacksFuel(Vehicle)
	for _, Train in ipairs(Vehicle.Trains) do
		for _, Engine in ipairs(Train.Engines) do
			local Unmet = Engine.ACF_UnmetRequirements

			if Unmet and Unmet.engine_no_fuel then return true end
		end
	end

	return false
end

-- Nil if its wheels get full torque
local function GetDriverProblem(Vehicle)
	local Penalty = Vehicle.Baseplate.DriverPenalty

	if not Penalty or ACF.CrewFallbackCoef >= 1 then return end -- Crew may not be required
	if not Penalty.Drivers[1] and not Penalty.Misaligned[1] then
		return "Your vehicle has no driver. Add a driver crew member to your vehicle."
	end

	return ("Your wheels don't get full torque: %s."):format(Penalty.Reason)
end

-- What is left for the player to do
local function GetTodo(Vehicle, Settings, Resizes)
	local Todo  = {}
	local Small = Tuning.GetTooSmall(Settings)

	if Small > 0 and not Resizes then
		local MoreThanOne = Small > 1
		Tuning.AddTodo(Todo, ("%s %s too small. %s your engine's torque; check the box at the top and try again."):format(
			CountGearboxes(Small), MoreThanOne and "are" or "is", MoreThanOne and "These waste" or "This wastes"), "Resize")
	end

	Tuning.CheckWheels(Vehicle, Todo)

	if LacksFuel(Vehicle) then Tuning.AddTodo(Todo, "Your engines are missing fuel tanks.", "LinkFuel") end

	local DriverProblem = GetDriverProblem(Vehicle)

	if DriverProblem then Tuning.AddTodo(Todo, DriverProblem, "TurnDriver") end

	return Todo
end

--- Sets up the gearboxes and AIO controllers of the vehicle that an engine or gearbox is on.
--- @param Entity entity
--- @param Speed number # Top speed to gear for, km/h
--- @param Resizes boolean # Whether gearboxes may change their scale
--- @param Upgrades boolean # Whether engines may grow into the room around them
--- @return table? # Lists of what was Done and what is left Todo, see AddTodo
--- @return table? # Why nothing was, see GetVehicle
--- @return table? # What changed as it was before, for Restore
function Tuning.Fix(Entity, Speed, Resizes, Upgrades)
	local Vehicle, Refusal = Tuning.GetVehicle(Entity)

	if not Vehicle then return nil, Refusal end

	local Saved             = Tuning.Save(Vehicle)
	local Upgraded, Blocked = {}, {}

	if Upgrades and Tuning.GrowEngines(Vehicle, Upgraded, Blocked) then Vehicle = Tuning.GetVehicle(Entity) end

	local Old = Vehicle.Settings

	local New, Suffices = Tuning.GetGearing(Vehicle, Speed / MS_TO_KMH, Resizes)

	Tuning.SetSlip(Vehicle, New)

	local WasBackward = Tuning.SetForward(Vehicle, New)

	Tuning.KeepAside(Old, New)

	local Problem = Tuning.Apply(Old, New)

	if Problem then
		Tuning.Restore(Saved)

		return nil, Problem
	end

	local Done = table.Add(Upgraded, GetDone(Old, New, Speed, WasBackward))

	Tuning.FixControllers(Vehicle, Done, Speed)

	local Todo = {}

	if not Suffices then Tuning.AddTodo(Todo, SHORT, "RaiseSpeed") end

	table.Add(Todo, Blocked)
	table.Add(Todo, GetTodo(Vehicle, New, Resizes))

	return { Done = Done, Todo = Todo }, nil, Tuning.GetChanged(Saved)
end
