-- How fast and which way every part turns in the gears shown, and which parts the light gets to
local ACF        = ACF
local Visualizer = ACF.Mobility.Visualizer

local function IsBackward(Node) return Node.Problem == "controller_backward" end

do -- MARK: Speeds
	-- What its first source that turns gives it
	local function GetInput(Node)
		for _, Source in ipairs(Node.Sources) do
			if Source.Passes then return Source.OutRPM end
		end
	end

	--- Sets the speeds of a view. Lit is whether power gets to a part, Passes whether it leaves it, IsLoose whether
	--- nothing is linked to its input, and IsGone whether it is hidden, as nobody knows where it is then.
	function Visualizer.UpdateFlow(View)
		for _, Node in ipairs(View.List) do
			Node.IsLoose = Node.Kind ~= "Engine" and not Node.Sources[1]
			Node.IsGone  = Node.Entity:IsDormant()

			if Node.Kind == "Engine" then
				Node.InRPM, Node.OutRPM = Node.RPM, Node.RPM
				Node.Lit, Node.Passes   = true, Node.Problem ~= "engine_no_fuel"
			else
				local Input = GetInput(Node)
				local Ratio = Node.Kind == "Gearbox" and Visualizer.GetRatio(View, Node) * Node.FinalDrive or 1

				Node.InRPM  = Input or 0
				Node.OutRPM = Node.InRPM * Ratio
				Node.Lit    = Input ~= nil
				Node.Passes = Node.Lit and Ratio ~= 0
			end
		end
	end
end

do -- MARK: Directions
	local function GetSign(Number) return Number < 0 and -1 or 1 end

	--- World axis that positive torque turns a wheel about.
	function Visualizer.GetAxis(Node)
		if Node.IsSlaved then return Visualizer.GetAxis(Node.Sources[1]) end

		for _, Source in ipairs(Node.Sources) do
			for _, Output in ipairs(Source.Outputs) do
				if Output.Node == Node and Output.Axis then
					return Node.Entity:LocalToWorld(Output.Axis) - Node.Entity:GetPos()
				end
			end
		end
	end

	-- Of everything between the engine and this part, with one of its gearboxes in another gear
	local function GetPathSign(View, Node, Changed, Gear, Steps)
		local Sign = 1

		if Node.Kind == "Gearbox" then
			local Ratio = Visualizer.GetRatio(View, Node, Node == Changed and Gear or nil)

			Sign = GetSign(Ratio == 0 and Node.Gears[1] or Ratio) * GetSign(Node.FinalDrive)
		end

		if not Node.Sources[1] or Steps == 0 then return Sign end

		return Sign * GetPathSign(View, Node.Sources[1], Changed, Gear, Steps - 1)
	end

	local function GetFirstEnd(Node, Steps)
		if Node.Kind == "End" then return Node end
		if Steps == 0 then return end

		for _, Output in ipairs(Node.Outputs) do
			local Found = GetFirstEnd(Output.Node, Steps - 1)

			if Found and Visualizer.GetAxis(Found) then return Found end
		end
	end

	--- Which way the wheels of a gearbox would roll in one of its gears.
	--- @return number # 1 forward, -1 backward, 0 when there is no telling
	function Visualizer.GetDirection(View, Node, Gear)
		if Node.Gears[Gear] == 0 or not IsValid(View.Baseplate) then return 0 end

		local Wheel = GetFirstEnd(Node, View.Deepest)
		local Axis  = Wheel and Visualizer.GetAxis(Wheel)

		if not Axis then return 0 end

		local Facing = Axis:Dot(View.Baseplate:GetRight())

		if math.abs(Facing) < 0.5 then return 0 end

		return GetSign(Facing) * GetPathSign(View, Wheel, Node, Gear, View.Deepest)
	end

	--- @return boolean # Whether a gearbox before this wheel turns it the wrong way
	function Visualizer.IsTurnedBackward(Node)
		for _, Source in ipairs(Node.Sources) do
			if IsBackward(Source) or Node.IsSlaved and Visualizer.IsTurnedBackward(Source) then return true end
		end

		return false
	end
end

do -- MARK: Branches
	local function Add(Set, Node, Field)
		for _, Next in ipairs(Node[Field]) do
			Next = Next.Node or Next

			if not Set[Next] then
				Set[Next] = true

				Add(Set, Next, Field)
			end
		end
	end

	--- @return table # Set of a part and everything before and after it
	function Visualizer.GetBranch(Node)
		if Node.Branch then return Node.Branch end

		local Set = { [Node] = true }

		Add(Set, Node, "Outputs")

		local Before = { [Node] = true }

		Add(Before, Node, "Sources")

		for Part in pairs(Before) do Set[Part] = true end

		Node.Branch = Set -- It is made anew with the node

		return Set
	end

	--- @return table # Gearboxes from the engine to a part, in that order
	function Visualizer.GetPath(Node)
		local Path, Seen = {}, {}

		while Node and not Seen[Node] do
			Seen[Node] = true

			if Node.Kind == "Gearbox" then table.insert(Path, 1, Node) end

			Node = Node.Sources[1]
		end

		return Path
	end
end
