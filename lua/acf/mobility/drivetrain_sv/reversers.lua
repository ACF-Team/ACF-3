local Layout = ACF.Mobility.Drivetrain.Layout or {}

ACF.Mobility.Drivetrain.Layout = Layout

--- How many of a set every path from an entity down to a wheel crosses.
--- @return number|false|nil # False when paths differ, nil when none reaches a wheel
local function CountCrossed(Entity, Set)
	local Count

	for Wheel in pairs(Entity:GetDrivenWheels()) do
		if IsValid(Wheel) then Count = 0 end
	end

	for Gearbox in pairs(Entity:GetDrivenGearboxes()) do
		if IsValid(Gearbox) then
			local Below = CountCrossed(Gearbox, Set)

			if Below == false or Below and Count and Below ~= Count then return false end

			Count = Count or Below
		end
	end

	return Count and Count + (Set[Entity] and 1 or 0)
end

-- The first gearboxes with a reverse gear on the paths down from an entity, each to that gear
local function AddFirst(Entity, Main, ShiftedOnly, Set)
	for Gearbox in pairs(Entity:GetDrivenGearboxes()) do
		if IsValid(Gearbox) then
			local Class = Gearbox.ClassData
			local Skip  = Gearbox == Main or ShiftedOnly and Class.ShiftsItself
			local Gear  = not Skip and Class:GetReverseGear(Gearbox)

			if Gear then Set[Gearbox] = Gear else AddFirst(Gearbox, Main, ShiftedOnly, Set) end
		end
	end
end

-- Nil unless every path crosses exactly one. A wheel past none would keep going forward, and two in series
-- cancel out.
local function FindFirst(Roots, Main, ShiftedOnly)
	local Set = {}

	for _, Root in ipairs(Roots) do AddFirst(Root, Main, ShiftedOnly, Set) end

	for _, Root in ipairs(Roots) do
		local Count = CountCrossed(Root, Set)

		if Count ~= nil and Count ~= 1 then return end
	end

	return next(Set) and Set
end

--- The gearboxes to shift for reverse. Those below the main one come first, then those above it. An automatic
--- or CVT left in drive has its whole range backwards that way, so one reverses only when nothing else does.
--- @param Main entity # The gearbox shifted for speed, which reverses itself when no other can
--- @return table # Each to its reverse gear. Empty when nothing reverses
function Layout:GetReversers(Main)
	local Below = { Main }
	local Found = FindFirst(Below, Main, true) or FindFirst(self.Engines, Main, true)

	if Found then return Found end

	local Gear = Main.ClassData:GetReverseGear(Main)

	if not Gear or Main.ClassData.ShiftsItself then Found = FindFirst(Below, Main, false) end

	return Found or { [Main] = Gear }
end
