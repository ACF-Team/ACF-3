-- What the client knows of drivetrains, asked from the server while one is shown
local ACF        = ACF
local Visualizer = ACF.Mobility.Visualizer

local MESSAGE   = "ACF_Drivetrain"
local REFRESH   = 1 -- Seconds between requests for one that is shown
local FORGET    = 0.5 -- Seconds without being shown before the gears tried on it are forgotten
local CVT_LABEL = "Drivetrain CVT Ratio"
local SPREAD    = 80 -- Units between slaved wheels that the light crosses in the time it takes to go through a part

local Views = setmetatable({}, { __mode = "k" }) -- By every entity of the drivetrain, false for one that has none
local Asked = setmetatable({}, { __mode = "k" }) -- When the server was last asked about an entity

--- A view is a drivetrain and what is being tried on it. Each of its nodes is an engine, a gearbox or an end, which is
--- a wheel or a waterjet.
--- @return table?
function Visualizer.GetView(Entity)
	local View = Views[Entity]

	if (Asked[Entity] or 0) + REFRESH < RealTime() then
		Asked[Entity] = RealTime()

		net.Start(MESSAGE)
		ACF.WriteEntity(Entity)
		net.SendToServer()
	end

	return View or nil
end

--- @return table? # Without asking the server
function Visualizer.GetKnownView(Entity)
	return Views[Entity] or nil
end

do -- MARK: Picked gears
	-- Neutral is what they all sit in while parked, which shows nothing
	local function GetDefaultGear(Node)
		return Node.Gear ~= 0 and Node.Gear or 1
	end

	function Visualizer.GetGear(View, Node)
		local Gear = View.Picked[Node.Entity] or GetDefaultGear(Node)

		return Node.Gears[Gear] and Gear or 0
	end

	function Visualizer.PickGear(View, Node, Gear)
		View.Picked[Node.Entity] = Gear
	end

	--- Legacy ratio of one of its gears, or of the one it is shown in.
	function Visualizer.GetRatio(View, Node, Gear)
		Gear = Gear or Visualizer.GetGear(View, Node)

		if not (Node.IsCVT and Gear == 1) then return Node.Gears[Gear] end

		return Lerp(ACF.Overlay.GetSliderShare(Node.Entity, CVT_LABEL), ACF.MinCVTRatioLegacy, ACF.MaxCVTRatioLegacy)
	end

	--- @return string # Label of the slider that sets the ratio of a CVT
	function Visualizer.GetCVTLabel() return CVT_LABEL end

	-- Starts where the gearbox is
	local function ResetCVT(View, Node)
		local Min, Max = ACF.MinCVTRatioLegacy, ACF.MaxCVTRatioLegacy
		local Share    = math.Clamp((Node.Gears[1] - Min) / (Max - Min), 0, 1)

		View.CVTShares[Node.Entity] = Share

		ACF.Overlay.SetSliderShare(Node.Entity, CVT_LABEL, Share)
	end

	--- @return boolean # Whether a gearbox chooses its own ratio in the gear shown, as nobody picked one for it
	function Visualizer.IsFreeCVT(View, Node)
		return Node.IsCVT and Visualizer.GetGear(View, Node) == 1
			and ACF.Overlay.GetSliderShare(Node.Entity, CVT_LABEL) == View.CVTShares[Node.Entity]
	end

	--- Marks a view as shown this frame.
	function Visualizer.Touch(View)
		if RealTime() - View.Shown > FORGET then
			View.Started   = RealTime()
			View.Picked    = {}
			View.CVTShares = {}

			for _, Node in ipairs(View.List) do
				if Node.IsCVT then ResetCVT(View, Node) end
			end
		end

		View.Shown = RealTime()
	end
end

do -- MARK: Receiving
	local function ReadOutputs(Node)
		for I = 1, net.ReadUInt(8) do
			local Index, IsRight = net.ReadUInt(MAX_EDICT_BITS), net.ReadBool()

			Node.Outputs[I] = { Index = Index, IsRight = IsRight, Axis = net.ReadBool() and net.ReadVector() or nil }
		end
	end

	-- Where it is and the way it faces, local to the part
	local function ReadPort(Node, Name)
		Node[Name]        = net.ReadVector()
		Node.Facing[Name] = net.ReadNormal()
	end

	local function ReadEngine()
		local Node = { Kind = "Engine", Outputs = {}, Sources = {}, Facing = {} }

		Node.Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))

		ReadPort(Node, "Left")

		Node.Right   = Node.Left
		Node.RPM     = net.ReadFloat()
		Node.Problem = net.ReadString()

		ReadOutputs(Node)

		return Node
	end

	local function ReadGearbox()
		local Node = { Kind = "Gearbox", Outputs = {}, Sources = {}, Gears = {}, Facing = {} }

		Node.Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
		Node.Name   = net.ReadString()

		ReadPort(Node, "In")
		ReadPort(Node, "Left")
		ReadPort(Node, "Right")

		Node.IsCVT      = net.ReadBool()
		Node.FinalDrive = net.ReadFloat()
		Node.Gear       = net.ReadUInt(5)

		for I = 0, net.ReadUInt(5) do Node.Gears[I] = net.ReadFloat() end

		Node.Problem = net.ReadString()

		ReadOutputs(Node)

		return Node
	end

	local function ReadSuspension()
		local List = {}

		for I = 1, net.ReadUInt(4) do
			List[I] = {
				IsSpring = net.ReadBool(),
				Anchor   = Entity(net.ReadUInt(MAX_EDICT_BITS)),
				Near     = net.ReadVector(), -- Local to the wheel
				Far      = net.ReadVector(), -- Local to the anchor
			}
		end

		return List
	end

	-- Links the nodes both ways, and adds the ends
	local function Connect(Nodes, List)
		for I = 1, #List do
			local Node    = List[I]
			local Outputs = {}

			for _, Output in ipairs(Node.Outputs) do
				local Target = Entity(Output.Index)

				if IsValid(Target) then
					if not Nodes[Target] then
						Nodes[Target]   = { Kind = "End", Entity = Target, Outputs = {}, Sources = {} }
						List[#List + 1] = Nodes[Target]
					end

					Output.Node           = Nodes[Target]
					Outputs[#Outputs + 1] = Output

					table.insert(Nodes[Target].Sources, Node)
				end
			end

			Node.Outputs = Outputs
		end
	end

	-- How many parts the light goes through before each. Links can loop, so it only goes over them so often
	local function Sort(List)
		local Deepest = 0

		for _, Node in ipairs(List) do Node.Depth = 0 end

		for _ = 1, #List do
			local Changed = false

			for _, Node in ipairs(List) do
				for _, Output in ipairs(Node.Outputs) do
					if Output.Node.Depth <= Node.Depth and Node.Depth < #List then
						Output.Node.Depth = Node.Depth + 1
						Changed           = true
					end
				end
			end

			if not Changed then break end
		end

		for _, Node in ipairs(List) do Deepest = math.max(Deepest, Node.Depth) end

		table.sort(List, function(A, B)
			if A.Depth ~= B.Depth then return A.Depth < B.Depth end

			return A.Entity:EntIndex() < B.Entity:EntIndex()
		end)

		return Deepest
	end

	-- The light spreads from a driven wheel to those slaved to it, the nearest first
	local function AddSlaved(View, Slaved)
		for _, Pair in ipairs(Slaved) do
			local Part, Master = Entity(Pair[1]), View.Nodes[Entity(Pair[2])]

			if IsValid(Part) and Master then
				local Away = Part:GetPos():Distance(Master.Entity:GetPos())
				local Node = { Kind = "End", IsSlaved = true, Entity = Part, Outputs = {}, Sources = { Master }, Depth = Master.Depth + 0.5 + Away / SPREAD }

				table.insert(Master.Outputs, { Node = Node })

				View.Nodes[Part]          = Node
				View.List[#View.List + 1] = Node
				View.Deepest              = math.max(View.Deepest, Node.Depth)
			end
		end
	end

	net.Receive(MESSAGE, function()
		local Asker = Entity(net.ReadUInt(MAX_EDICT_BITS))

		if not net.ReadBool() then
			if IsValid(Asker) then Views[Asker] = false end

			return
		end

		local Baseplate           = Entity(net.ReadUInt(MAX_EDICT_BITS))
		local Engines, Gearboxes  = net.ReadUInt(8), net.ReadUInt(8)
		local Nodes, List         = {}, {}

		for I = 1, Engines + Gearboxes do
			local Node = I <= Engines and ReadEngine() or ReadGearbox()

			if IsValid(Node.Entity) then
				Nodes[Node.Entity] = Node
				List[#List + 1]    = Node
			end
		end

		local Slaved = {}

		for I = 1, net.ReadUInt(8) do Slaved[I] = { net.ReadUInt(MAX_EDICT_BITS), net.ReadUInt(MAX_EDICT_BITS) } end

		local Suspension = {}

		for _ = 1, net.ReadUInt(8) do
			local Wheel = net.ReadUInt(MAX_EDICT_BITS)

			Suspension[Wheel] = ReadSuspension()
		end

		if not IsValid(Asker) then return end

		Connect(Nodes, List)

		local View = Views[Asker] or { Picked = {}, CVTShares = {}, Shown = 0, Started = 0 }

		View.Deepest   = Sort(List)
		View.List      = List
		View.Baseplate = Baseplate

		local Before = View.Nodes or {}

		View.Nodes = Nodes

		AddSlaved(View, Slaved)

		for Part, Node in pairs(Nodes) do Node.Suspension = Suspension[Part:EntIndex()] end

		-- What was unlinked since is no longer part of it
		for Part in pairs(Before) do
			if not Nodes[Part] then Views[Part], Asked[Part] = nil, nil end
		end

		for Part in pairs(Nodes) do
			Views[Part] = View
			Asked[Part] = RealTime()
		end
	end)
end
