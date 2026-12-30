local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain

-- kg*m^2. ACF gearboxes have no inertia. Kept tiny, as a big reduction multiplies it
local GEARBOX_INERTIA = 1e-4
-- kg*m^2, for bodies that never turn: an effector's load, an engine's block, a brake
local SINK_INERTIA    = 1e15
local RPM_TO_RADS     = ACF.RPMToRadS

local BuildShafts, BuildOutputs

-- Speeds stored on the entities seed the rebuilt bodies, so a NaN or infinite one would come back with every
-- rebuild
local IsFinite = ACF.IsNumberFinite

local function SortedKeys(Set)
	local List = {}

	for Entity in pairs(Set) do
		if IsValid(Entity) then List[#List + 1] = Entity end
	end

	return Drivetrain.SortEntities(List)
end

do -- MARK: Shafts
	local function Join(Other, Joined, Stack, Accept)
		if IsValid(Other) and not Joined[Other] and (not Accept or Accept(Other)) then
			Joined[Other]     = true
			Stack[#Stack + 1] = Other
		end
	end

	--- Engines driving a common gearbox's input, or joined crank to crank, turn as one rigid body, running or
	--- not.
	--- @param Engine entity
	--- @param Joined table # Keyed by the engines already on a shaft, which those found are added to
	--- @param Accept function? # Whether another engine joins. Without it every valid one does
	--- @return table # The shaft's engines, sorted by entity index
	--- @return table # The gearboxes they drive, sorted the same
	function Drivetrain.GetShaft(Engine, Joined, Accept)
		local Stack     = { Engine }
		local Engines   = {}
		local Gearboxes = {}
		local Seen      = {}

		Joined[Engine] = true

		while Stack[1] do
			local Member = table.remove(Stack)
			local Live   = Member.ACF_LiveData

			Engines[#Engines + 1] = Member

			for Gearbox in pairs(Live.Gearboxes) do
				if IsValid(Gearbox) and not Seen[Gearbox] then
					Seen[Gearbox]             = true
					Gearboxes[#Gearboxes + 1] = Gearbox

					for Other in pairs(Gearbox.Engines) do Join(Other, Joined, Stack, Accept) end
				end
			end

			for Other in pairs(Live.Cranks) do Join(Other, Joined, Stack, Accept) end
		end

		return Drivetrain.SortEntities(Engines), Drivetrain.SortEntities(Gearboxes)
	end

	local function NewShaft(Engine, ShaftOf, System, Works)
		local Body               = System:AddBody(Drivetrain.Body.New(0))
		local Engines, Gearboxes = Drivetrain.GetShaft(Engine, ShaftOf, Works)
		local RPM                = 0

		for _, Member in ipairs(Engines) do
			if not IsFinite(Member.FlyRPM) then Member.FlyRPM = 0 end

			ShaftOf[Member] = Body
			Body.Inertia    = Body.Inertia + Member.Inertia
			RPM             = RPM + Member.FlyRPM
		end

		Body.Omega = RPM / #Engines * RPM_TO_RADS

		return {
			Body      = Body,
			Engines   = Engines,
			Stalling  = {}, -- Adapters of its engines that can stall, for the launch clutch
			HasLaunch = false, -- Whether any of its engines has one. It does for all, as they turn as one
			Gearboxes = Gearboxes,
		}
	end

	function BuildShafts(Engines, Gearboxes, System, Works)
		local ShaftOf = {}
		local Shafts  = {}
		local BodyOf  = {}

		for _, Engine in ipairs(Engines) do
			if not ShaftOf[Engine] and (not Works or Works(Engine)) then
				Shafts[#Shafts + 1] = NewShaft(Engine, ShaftOf, System, Works)
			end
		end

		for _, Gearbox in ipairs(Gearboxes) do
			local Body = System:AddBody(Drivetrain.Body.New(GEARBOX_INERTIA))

			if not IsFinite(Gearbox.ACF_InputOmega or 0) then Gearbox.ACF_InputOmega = nil end

			Body.Omega      = Gearbox.ACF_InputOmega or 0
			BodyOf[Gearbox] = Body
		end

		return ShaftOf, Shafts, BodyOf
	end
end

do -- MARK: Outputs
	local function AddClutch(System, Input, Output)
		-- Ratio, gain and capacity are set every tick
		return System:AddClutch(Drivetrain.Clutch.New(Input, Output, 0, 1, 0))
	end

	local function AddDriveshafts(Shafts, BodyOf, Boxes, System)
		for _, Shaft in ipairs(Shafts) do
			for _, Gearbox in ipairs(Shaft.Gearboxes) do
				local Body   = BodyOf[Gearbox]
				local Box    = Boxes[Gearbox]
				local Clutch = AddClutch(System, Shaft.Body, Body)

				if not Gearbox.ACF_InputOmega then Body.Omega = Shaft.Body.Omega end

				Box:AddFeed(Clutch, Shaft.Engines)
			end
		end
	end

	local function AddGearboxes(Box, BodyOf, Boxes, System)
		local Links = Box.Entity:GetDrivenGearboxes()

		for _, Target in ipairs(SortedKeys(Links)) do
			local Link   = Links[Target]
			local Clutch = AddClutch(System, Box:GetSideBody(Link.Side), BodyOf[Target])

			Box:AddLink(Clutch, Link, Boxes[Target])
			Boxes[Target]:AddFeed(Clutch, nil, Box)
		end
	end

	-- The block is the input, as only an output gets its impulses handed on to physics
	local function AddBrake(System, Adapter)
		local Block = System:AddBody(Drivetrain.Body.New(SINK_INERTIA))

		Adapter:AttachBrake(System:AddClutch(Drivetrain.Brake.New(Block, Adapter.Body)))
	end

	-- One adapter per wheel, however many things turn it. Its spin is measured relative to the first one to
	-- reach it.
	local function GetWheel(Wheel, Axis, Reference, WheelOf, Train, System, Adapters)
		local Adapter = WheelOf[Wheel]

		if Adapter then return Adapter end

		Adapter = Drivetrain.Adapters.Wheel.New(Wheel, Axis, Reference, Train)

		if not Adapter then return end

		System:AddBody(Adapter.Body)
		System:AddLimit(Adapter.SpinCap)
		AddBrake(System, Adapter)

		WheelOf[Wheel]          = Adapter
		Adapters[#Adapters + 1] = Adapter

		return Adapter
	end

	-- A driver that can turn nothing has no body to couple them to, and only brakes them
	local function AddWheels(Driver, WheelOf, Train, System, Adapters)
		local Entity = Driver.Entity
		local Links  = Entity:GetDrivenWheels()

		for _, Wheel in ipairs(SortedKeys(Links)) do
			local Link    = Links[Wheel]
			local Adapter = GetWheel(Wheel, Link.Axis, Entity, WheelOf, Train, System, Adapters)
			local Body    = Adapter and Driver:GetSideBody(Link.Side)
			local Clutch  = Body and AddClutch(System, Body, Adapter.Body)

			if Clutch then
				Adapter:Couple(Clutch)
				Driver:AddLink(Clutch, Link, Adapter, Adapter:GetAxisSign(Link.Axis))
			elseif Adapter then
				Driver:AddBrake(Adapter)
			end
		end
	end

	-- Effectors read an engine's speed. Each gearbox gets the shaft that reaches it first, the same one on
	-- every build.
	local function FindFeeds(Shafts)
		local FeedOf = {}
		local Queue  = {}
		local Head   = 1

		for _, Shaft in ipairs(Shafts) do
			for _, Gearbox in ipairs(Shaft.Gearboxes) do
				if not FeedOf[Gearbox] then
					FeedOf[Gearbox]   = Shaft.Body
					Queue[#Queue + 1] = Gearbox
				end
			end
		end

		while Queue[Head] do
			local Gearbox = Queue[Head]

			Head = Head + 1

			for _, Target in ipairs(SortedKeys(Gearbox:GetDrivenGearboxes())) do
				if not FeedOf[Target] then
					FeedOf[Target]    = FeedOf[Gearbox]
					Queue[#Queue + 1] = Target
				end
			end
		end

		return FeedOf
	end

	local function AddEffectors(Box, Feed, Train, System, Adapters)
		local Links = Box.Entity:GetDrivenEffectors()

		for _, Effector in ipairs(SortedKeys(Links)) do
			local Link    = Links[Effector]
			local Sink    = System:AddBody(Drivetrain.Body.New(SINK_INERTIA))
			local Clutch  = AddClutch(System, Box:GetSideBody(Link.Side), Sink)
			local Adapter = Drivetrain.Adapters.Effector.New(Effector, Clutch, Train, Feed)

			Adapters[#Adapters + 1] = Adapter

			Box:AddLink(Clutch, Link, Adapter)
		end
	end

	-- A wrecked or disabled engine is on no shaft. Wrecked, it still brakes its wheels, as a gearbox does
	local function AddDirect(Engines, ShaftOf, WheelOf, Train, System, Adapters)
		for _, Engine in ipairs(Engines) do
			if next(Engine:GetDrivenWheels()) then
				local Direct = Drivetrain.Adapters.Direct.New(Engine, ShaftOf[Engine], Train)

				AddWheels(Direct, WheelOf, Train, System, Adapters)

				Adapters[#Adapters + 1] = Direct
			end
		end
	end

	function BuildOutputs(Engines, Gearboxes, ShaftOf, Shafts, BodyOf, Train, System, Adapters)
		local Boxes   = {}
		local WheelOf = {}
		local FeedOf  = FindFeeds(Shafts)

		for _, Gearbox in ipairs(Gearboxes) do
			Boxes[Gearbox] = Drivetrain.Adapters.Gearbox.New(Gearbox, BodyOf[Gearbox], Train, System)
		end

		AddDriveshafts(Shafts, BodyOf, Boxes, System)

		for _, Gearbox in ipairs(Gearboxes) do
			local Box = Boxes[Gearbox]

			AddGearboxes(Box, BodyOf, Boxes, System)
			AddWheels(Box, WheelOf, Train, System, Adapters)
			AddEffectors(Box, FeedOf[Gearbox], Train, System, Adapters)
		end

		AddDirect(Engines, ShaftOf, WheelOf, Train, System, Adapters)

		-- Last, so their wheels are stepped first
		for _, Gearbox in ipairs(Gearboxes) do Adapters[#Adapters + 1] = Boxes[Gearbox] end
	end
end

-- Tags an engine or gearbox with its drivetrain. The drivetrain takes over when the one it replaces last
-- stepped, so a rebuild can't step an entity twice in a tick.
local function Enroll(Entity, Train)
	local Before = Entity.ACF_Powertrain

	if Before and Before.LastStep and Before.LastStep > (Train.LastStep or -math.huge) then
		Train.LastStep, Train.LastTick = Before.LastStep, Before.LastTick
	end

	Entity.ACF_Powertrain = Train
end

-- It slips every clutch that takes drive from the shaft, which are those from First on
local function AddLaunchClutch(Shaft, System, First)
	local Feeds = {}

	for I = First, #System.Clutches do
		local Clutch = System.Clutches[I]

		if Clutch.Input == Shaft.Body then Feeds[#Feeds + 1] = Clutch end
	end

	if Feeds[1] then System:AddLimit(Drivetrain.Limits.LaunchClutch.ForEngines(Shaft.Body, Feeds, Shaft.Stalling)) end
end

-- A drivetrain short of its solver, which its entities are not told of. Works says which engines are on a
-- shaft. Without it every engine is.
local function Assemble(Root, Works)
	local Layout                  = Drivetrain.Layout.New(Root)
	local Engines, Gearboxes      = Layout.Engines, Layout.Gearboxes
	local System                  = Drivetrain.System.New()
	local ShaftOf, Shafts, BodyOf = BuildShafts(Engines, Gearboxes, System, Works)
	local Adapters                = {}
	local Members                 = {}
	local Bodies                  = {}

	for I, Shaft in ipairs(Shafts) do Bodies[I] = Shaft.Body end

	local Train = Drivetrain.Powertrain.New(Root, System, Adapters, Members, Bodies)

	for _, Shaft in ipairs(Shafts) do
		for _, Engine in ipairs(Shaft.Engines) do
			local Block    = System:AddBody(Drivetrain.Body.New(SINK_INERTIA))
			local Friction = System:AddClutch(Drivetrain.Clutch.New(Shaft.Body, Block, 1, 1, 0))

			local Adapter  = Drivetrain.Adapters.Engine.New(Engine, Shaft.Body, Friction)

			Members[#Members + 1]   = Engine:GetTable()
			Adapters[#Adapters + 1] = Adapter

			if Adapter.Type.CanStall then Shaft.Stalling[#Shaft.Stalling + 1] = Adapter end

			Shaft.HasLaunch = Shaft.HasLaunch or Engine:HasLaunchClutch()
		end
	end

	local FirstOutput = #System.Clutches + 1 -- Those so far are the engines' own friction

	BuildOutputs(Engines, Gearboxes, ShaftOf, Shafts, BodyOf, Train, System, Adapters)

	for _, Shaft in ipairs(Shafts) do
		if Shaft.HasLaunch then AddLaunchClutch(Shaft, System, FirstOutput) end
	end

	return Train, Engines, Gearboxes
end

--- Stores the result on every engine and gearbox it reaches, where Invalidate finds it.
--- @param Root entity
--- @return table
function Drivetrain.Build(Root)
	local Train, Engines, Gearboxes = Assemble(Root, ACF.IsOperational)

	-- Links are checked as they are made, so this is a fault. Nothing of it steps until a link changes
	if not Train.System:Finalize() then
		ErrorNoHaltWithStack("The drivetrain of " .. tostring(Root) .. " is no tree\n")

		table.Empty(Train.Adapters)
	end

	for _, Engine in ipairs(Engines) do Enroll(Engine, Train) end
	for _, Gearbox in ipairs(Gearboxes) do Enroll(Gearbox, Train) end

	return Train
end

do -- MARK: Linking
	local REFUSED = "Cannot link: it would close a loop, or join two differentials that can slip. " ..
		"One of them needs a Differential Slip of 0, or only one side linked."

	--- Ends a link function. A drivetrain is solved as a tree, so the link just made is taken off again when
	--- it would close a loop or join two differentials that can slip. Every engine counts as working here,
	--- so a repair can't make a loop of links that were kept.
	--- @param Source entity # The engine or gearbox it was made from
	--- @param Target entity
	--- @param Message string # What it reports when the link stays
	--- @return boolean # Whether the link stays
	--- @return string
	function Drivetrain.ConfirmLink(Source, Target, Message)
		local System = Assemble(Source).System

		if Drivetrain.TreeSolver.New(System.Bodies, System.Clutches) then return true, Message end

		Source:Unlink(Target)

		return false, REFUSED
	end
end
