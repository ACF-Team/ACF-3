local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Quiet      = Drivetrain.Quiet or {}

Drivetrain.Quiet = Quiet
Quiet.__index    = Quiet

-- While the chassis sleeps, wheels and gearboxes no running engine reaches through an engaged clutch have
-- nothing to read or pass on, and skip their step. What the engines reach is found again only when an engine
-- or a clutch changes.

local function Clear(Table)
	for Key in pairs(Table) do Table[Key] = nil end
end

--- Once per drivetrain, when everything is built: finds the engines that may drive, and the wheels and
--- gearboxes that may skip steps.
--- @param System table
--- @param Adapters table
function Quiet.New(System, Adapters)
	local Sources, Wheels, Boxes = {}, {}, {}

	for _, Adapter in ipairs(Adapters) do Adapter:Enroll(Sources, Wheels, Boxes) end

	return setmetatable({
		Clutches = System.Clutches,
		Links    = System.Touching,
		Sources  = Sources,
		Wheels   = Wheels,
		Boxes    = Boxes,
		Reached  = {}, -- Bodies a running engine reaches
		Queue    = {},
		Set      = {}, -- Adapter to true, for those that skip
		Engaged  = {}, -- Per clutch and per source, as Reach last saw them
		Running  = {},
		Any      = false,
		Known    = false, -- Whether nothing was left waiting for its first step
	}, Quiet)
end

-- Whether a clutch engaged or released, or an engine started or stopped, since Reach last ran. Records the
-- current state.
local function HasChanged(self)
	local Clutches = self.Clutches
	local Sources  = self.Sources
	local Engaged  = self.Engaged
	local Running  = self.Running
	local Changed  = not self.Known

	for I = 1, #Clutches do
		local On = Clutches[I].MaxImpulse > 0

		if Engaged[I] ~= On then
			Engaged[I] = On
			Changed    = true
		end
	end

	for I = 1, #Sources do
		local On = not Sources[I]:IsResting()

		if Running[I] ~= On then
			Running[I] = On
			Changed    = true
		end
	end

	return Changed
end

-- Whether any of them may skip, and whether one must step once more before that is known. Those that may
-- are added to Set.
local function Sort(List, Reached, Set, Chassis)
	local Any, Pending = false, false

	for I = 1, #List do
		local Adapter = List[I]
		local Can     = Adapter:CanGoQuiet(Reached, Set, Chassis)

		if Can then
			Set[Adapter] = true
			Any          = true
		elseif Can == nil then
			Pending = true
		end
	end

	return Any, Pending
end

-- Finds every body a running engine reaches through an engaged clutch. Wheels and gearboxes outside are quiet
local function Reach(self, Chassis)
	local Links   = self.Links
	local Sources = self.Sources
	local Reached = self.Reached
	local Queue   = self.Queue
	local Set     = self.Set
	local Tail    = 0
	local Head    = 1

	Clear(Reached)
	Clear(Set)

	for I = 1, #Sources do
		local Shaft = Sources[I]:GetShaft()

		if self.Running[I] and not Reached[Shaft] then
			Tail           = Tail + 1
			Queue[Tail]    = Shaft
			Reached[Shaft] = true
		end
	end

	while Head <= Tail do
		local List = Links[Queue[Head]]

		Head = Head + 1

		for I = 1, List and #List or 0 do
			local Clutch = List[I]

			for Terminal = 1, Clutch.MaxImpulse > 0 and Clutch.Terminals or 0 do
				local Other = Clutch:GetBody(Terminal)

				if not Reached[Other] then
					Reached[Other] = true
					Tail           = Tail + 1
					Queue[Tail]    = Other
				end
			end
		end
	end

	-- Wheels first, as a gearbox can't skip while a wheel it brakes doesn't
	local AnyWheel, WheelPending = Sort(self.Wheels, Reached, Set, Chassis)
	local AnyBox, BoxPending     = Sort(self.Boxes, Reached, Set, Chassis)

	self.Any   = AnyWheel or AnyBox
	self.Known = not (WheelPending or BoxPending)
end

--- @return entity? # The chassis whose sleep lets anything skip, nil without a wheel to find it from
function Quiet:GetChassis()
	local First = self.Wheels[1]

	return First and First:GetChassis()
end

--- Only called while the chassis sleeps, so an awake drivetrain pays for that check alone.
--- @param Chassis entity
--- @return table? # Adapter to true, or nil when none can skip
function Quiet:Find(Chassis)
	if HasChanged(self) then Reach(self, Chassis) end

	return self.Any and self.Set or nil
end

--- Whether every engine is off, so the drivetrain can only hold its wheels. One its wheels turn still counts:
--- a vehicle settling on its suspension turns it, and would keep rocking if that ended this. False without
--- engines.
function Quiet:IsParked()
	local Sources = self.Sources

	for I = 1, #Sources do
		if not Sources[I]:IsOff() then return false end
	end

	return Sources[1] ~= nil
end
