local Drivetrain = ACF.Mobility.Drivetrain
local Layout     = Drivetrain.Layout or {}

Drivetrain.Layout = Layout
Layout.__index    = Layout

local function ByIndex(A, B) return A:EntIndex() < B:EntIndex() end

--- In the same order every time, so every build of a drivetrain comes out the same.
--- @param List table
--- @return table # The list given
function Drivetrain.SortEntities(List)
	table.sort(List, ByIndex)

	return List
end

do -- MARK: Collecting
	local function Visit(Set, Seen, Stack)
		for Entity in pairs(Set) do
			if IsValid(Entity) and not Seen[Entity] then
				Seen[Entity]      = true
				Stack[#Stack + 1] = Entity
			end
		end
	end

	local function VisitAll(Seen, Stack, ...)
		for I = 1, select("#", ...) do Visit(select(I, ...), Seen, Stack) end
	end

	local function VisitWheels(Links, Wheels, Seen, Stack)
		for Wheel in pairs(Links) do
			if IsValid(Wheel) then
				Wheels[Wheel] = true

				if Wheel.ACF_Gearboxes then Visit(Wheel.ACF_Gearboxes, Seen, Stack) end
				if Wheel.ACF_Engines then Visit(Wheel.ACF_Engines, Seen, Stack) end
			end
		end
	end

	--- Every engine and gearbox reachable through mobility links, running or not, and the wheels they drive.
	--- Everything that turns the same wheel joins one drivetrain. Two drivetrains on one wheel would each take
	--- the other's push for the ground's.
	--- @param Root entity # Any engine or gearbox of it
	--- @return table # Engines and Gearboxes sorted by entity index, Wheels keyed by entity
	function Layout.New(Root)
		local Seen   = { [Root] = true }
		local Stack  = { Root }
		local Found  = { acf_engine = {}, acf_gearbox = {} }
		local Wheels = {}

		while Stack[1] do
			local Entity = table.remove(Stack)
			local List   = Found[Entity:GetClass()]

			List[#List + 1] = Entity

			VisitAll(Seen, Stack, Entity:GetDrivetrainLinks())
			VisitWheels(Entity:GetDrivenWheels(), Wheels, Seen, Stack)
		end

		return setmetatable({
			Engines   = Drivetrain.SortEntities(Found.acf_engine),
			Gearboxes = Drivetrain.SortEntities(Found.acf_gearbox),
			Wheels    = Wheels,
		}, Layout)
	end
end

do -- MARK: Comparing
	local function AddLinks(Parts, Links)
		for _, Link in pairs(Links) do Parts[Link] = true end
	end

	--- What a layout is made of, to tell later whether it changed. Links and gear tables are made anew by a
	--- relink or a reconfigure.
	--- @return table # Set of entities, links and gear tables
	function Layout:GetParts()
		local Parts = {}

		for _, Engine in ipairs(self.Engines) do
			Parts[Engine] = true

			AddLinks(Parts, Engine:GetDrivenGearboxes())
			AddLinks(Parts, Engine:GetDrivenWheels())
		end

		for _, Gearbox in ipairs(self.Gearboxes) do
			Parts[Gearbox]       = true
			Parts[Gearbox.Gears] = true

			AddLinks(Parts, Gearbox:GetDrivenGearboxes())
			AddLinks(Parts, Gearbox:GetDrivenWheels())
		end

		return Parts
	end
end

do -- MARK: Sides
	local function AddWheels(Entity, Side, Sides)
		for Wheel in pairs(Entity:GetDrivenWheels()) do
			if IsValid(Wheel) then Sides[Wheel] = Side end
		end

		for Gearbox in pairs(Entity:GetDrivenGearboxes()) do
			if IsValid(Gearbox) then AddWheels(Gearbox, Side, Sides) end
		end
	end

	--- @param Gearbox entity
	--- @return table # Every wheel it drives, itself or through other gearboxes, to the side of it that does
	function Layout.GetWheelSides(Gearbox)
		local Sides = {}

		for Wheel, Link in pairs(Gearbox:GetDrivenWheels()) do
			if IsValid(Wheel) then Sides[Wheel] = Link.Side end
		end

		for Target, Link in pairs(Gearbox:GetDrivenGearboxes()) do
			if IsValid(Target) then AddWheels(Target, Link.Side, Sides) end
		end

		return Sides
	end
end
