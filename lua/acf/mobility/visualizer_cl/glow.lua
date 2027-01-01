-- Lights the parts of a drivetrain up, one after the other from the engine to the wheels
local ACF        = ACF
local Visualizer = ACF.Mobility.Visualizer

local SPEED      = 3.3 -- Parts per second the light goes through
local PAUSE      = 1.8 -- Parts' worth of time before it starts again
local TINT       = 0.16 -- Opacity without the light
local FADED      = 0.3 -- Opacity of what isn't on the branch looked at
local COLOR      = Vector(0.59, 0.84, 0.92)
local BAD_COLOR  = Vector(1, 0.25, 0.18)
local COLD       = Vector(0.62, 0.68, 0.72) -- No power gets to it
local COLD_TINT  = 0.03
local OUTLINE    = 2 -- How much stronger the outline of those is, as they have no light
local NEVER      = -100 -- Where the light never gets to
local FAR        = Vector(0, 0, 1e5)
local HAS_SHADER = file.Exists("shaders/fxc/acf_power_flow_ps20b.vcs", "GAME")

local Plain = Material("models/debug/debugwhite") -- For anyone missing the shader, lights whole parts

--- Where the light is, in parts from the start of the engine.
function Visualizer.GetHead(View)
	return (RealTime() - View.Started) * SPEED % (View.Deepest + 1 + PAUSE)
end

do -- MARK: Sizes
	local KEEP  = 1 -- Seconds
	local Sizes = setmetatable({}, { __mode = "k" })

	--- Size of a part's model, which its collisions can be smaller than.
	function Visualizer.GetBounds(Entity)
		local Size = Sizes[Entity]

		if not Size or Size.Until < RealTime() then
			local Mins, Maxs = Entity:GetModelBounds()
			local Scale      = Entity.GetScale and Entity:GetScale() or Entity:GetModelScale()

			Size          = { Mins = Mins * Scale, Maxs = Maxs * Scale, Until = RealTime() + KEEP }
			Sizes[Entity] = Size
		end

		return Size.Mins, Size.Maxs
	end
end

do -- MARK: Materials
	local NAMES = {}
	local Flows = {} -- One for each part on screen, as setting a value costs more than checking it
	local Used  = 0
	local Frame = 0

	for I = 0, 3 do NAMES[I] = { "$c" .. I .. "_x", "$c" .. I .. "_y", "$c" .. I .. "_z", "$c" .. I .. "_w" } end

	local function Create(Index)
		local Flow = CreateMaterial("acf_power_flow_" .. Index, "screenspace_general", {
			["$pixshader"]       = "acf_power_flow_ps20b",
			["$vertexshader"]    = "acf_power_flow_vs20",
			["$vertextransform"] = 1,
			["$vertexnormal"]    = 1,
			["$softwareskin"]    = 1, -- Models have a vertex format it can't read otherwise
			["$model"]           = 1,
			["$cull"]            = 1,
			["$depthtest"]       = 1,
			["$alphablend"]      = 1,
			["$translucent"]     = 1,
		})

		return { Material = Flow, Values = {} }
	end

	--- @return table # One that nothing else uses this frame
	function Visualizer.TakeFlow()
		if Frame ~= FrameNumber() then Frame, Used = FrameNumber(), 0 end

		Used        = Used + 1
		Flows[Used] = Flows[Used] or Create(Used)

		return Flows[Used]
	end

	local function Set(Flow, Name, Value)
		if Flow.Values[Name] == Value then return end

		Flow.Values[Name] = Value
		Flow.Material:SetFloat(Name, Value)
	end

	function Visualizer.SetFlow(Flow, Index, Vector, W)
		local Names = NAMES[Index]

		Set(Flow, Names[1], Vector.x)
		Set(Flow, Names[2], Vector.y)
		Set(Flow, Names[3], Vector.z)
		Set(Flow, Names[4], W)
	end
end

do -- MARK: Parts
	-- World positions the light goes between, and the radius for a part it spreads evenly over
	local function FindPorts(Node)
		local Entity     = Node.Entity
		local Mins, Maxs = Visualizer.GetBounds(Entity)
		local Center     = (Mins + Maxs) / 2

		if Node.Kind == "End" then return Entity:LocalToWorld(Center), FAR, FAR, math.max(Maxs.x, Maxs.y, Maxs.z) end

		local Input = Node.In or Center * 2 - Node.Left -- Runs through an engine from its far side

		return Entity:LocalToWorld(Input), Entity:LocalToWorld(Node.Left), Entity:LocalToWorld(Node.Right), 0
	end

	-- Only looks for them again once it moved
	local function GetPorts(Node)
		local Pos, Ang = Node.Entity:GetPos(), Node.Entity:GetAngles()
		local Ports    = Node.Ports

		if not Ports or Ports.Pos ~= Pos or Ports.Ang ~= Ang then
			Ports      = { FindPorts(Node) }
			Ports.Pos  = Pos
			Ports.Ang  = Ang
			Node.Ports = Ports
		end

		return Ports[1], Ports[2], Ports[3], Ports[4]
	end

	local function SetPart(Node, Head, Opacity)
		local Flow = Visualizer.TakeFlow()
		local Input, Left, Right, Radius = GetPorts(Node)
		local IsBad = Node.Problem and Node.Problem ~= ""
		local Pulse = IsBad and 0.04 + 0.08 * (1 + math.sin(RealTime() * 4.5)) or TINT

		if Node.Lit then
			Visualizer.SetFlow(Flow, 0, Input, Head - Node.Depth)
			Visualizer.SetFlow(Flow, 1, Left, Opacity)
			Visualizer.SetFlow(Flow, 2, Right, Pulse)
			Visualizer.SetFlow(Flow, 3, IsBad and BAD_COLOR or COLOR, Radius)
		else
			Visualizer.SetFlow(Flow, 0, Input, NEVER)
			Visualizer.SetFlow(Flow, 1, Left, Opacity * OUTLINE)
			Visualizer.SetFlow(Flow, 2, Right, COLD_TINT)
			Visualizer.SetFlow(Flow, 3, Node.IsLoose and BAD_COLOR or COLD, Radius)
		end

		render.MaterialOverride(Flow.Material)
	end

	local function SetPlain(Node, Head, Opacity)
		local Tint  = not Node.Lit and (Node.IsLoose and BAD_COLOR or COLD) or Node.Problem and Node.Problem ~= "" and BAD_COLOR or COLOR
		local Past  = Head - Node.Depth
		local Light = Node.Lit and Past > 0 and math.max(0, 1 - Past * 0.45) or 0

		render.SetColorModulation(Tint.x, Tint.y, Tint.z)
		render.SetBlend((TINT + Light * Light * 0.5) * Opacity)
	end

	--- Needs a 3D context. The first pass only writes depth, so the parts hide each other but nothing hides them.
	--- @param Branch table? # Set of the nodes to show fully
	function Visualizer.DrawParts(View, Branch)
		local Head  = Visualizer.GetHead(View)
		local Setup = HAS_SHADER and SetPart or SetPlain
		local Parts = {}

		for _, Node in ipairs(View.List) do
			if not Node.IsGone then Parts[#Parts + 1] = Node end
		end

		render.MaterialOverride(HAS_SHADER and Visualizer.TakeFlow().Material or Plain)
		render.SuppressEngineLighting(true)
		render.OverrideDepthEnable(true, true)
		render.OverrideColorWriteEnable(true, false)

		for _, Node in ipairs(Parts) do Node.Entity:DrawModel() end

		render.OverrideColorWriteEnable(false)
		render.OverrideDepthEnable(true, false)

		for _, Node in ipairs(Parts) do
			Setup(Node, Head, Branch and not Branch[Node] and FADED or 1)

			Node.Entity:DrawModel()
		end

		render.OverrideDepthEnable(false)
		render.SuppressEngineLighting(false)
		render.SetColorModulation(1, 1, 1)
		render.SetBlend(1)
		render.MaterialOverride()
	end
end

do -- MARK: Shafts
	local WIDTH = 1.6
	local Tint  = Color(255, 255, 255)

	--- Needs a 3D context.
	function Visualizer.DrawShafts(View, Branch)
		local Head = Visualizer.GetHead(View)

		render.SetColorMaterial()

		for _, Node in ipairs(View.List) do
			for _, Output in ipairs(Node.Outputs) do
				local Target = Output.Node

				if not (Target.IsSlaved or Node.IsGone or Target.IsGone) then
					local From    = Node.Entity:LocalToWorld(Output.IsRight and Node.Right or Node.Left)
					local To      = Target.In and Target.Entity:LocalToWorld(Target.In) or Target.Entity:WorldSpaceCenter()
					local Past    = Head - Node.Depth - 1
					local Light   = not Node.Passes and 0 or Past > 0 and math.max(0, 1 - Past * 0.45) or math.max(0, 1 + Past * 6)
					local Opacity = Branch and not (Branch[Node] and Branch[Target]) and FADED or 1

					Tint:SetUnpacked(Lerp(Light, 150, 255), Lerp(Light, 214, 255), Lerp(Light, 235, 255), (70 + Light * 150) * Opacity)

					render.DrawBeam(From, To, WIDTH, 0, 1, Tint)
				end
			end
		end
	end
end

do -- MARK: Lost power
	local SPARKS = 32
	local REACH  = 26
	local LENGTH = 0.13 -- Of its way, how far a spark trails behind itself
	local Tint   = Color(255, 255, 255)

	local function Random(Seed)
		return math.sin(Seed * 127.1) * 43758.5453 % 1
	end

	local function GetPoint(From, Way, Share)
		return From + Way * (1 - (1 - Share) ^ 2) - vector_up * 9 * Share * Share
	end

	local function Spray(From, Out, Past, Opacity)
		local Side = Out:Cross(math.abs(Out.z) < 0.9 and vector_up or Vector(1, 0, 0)):GetNormalized()
		local Up   = Side:Cross(Out)

		for I = 1, SPARKS do
			local Share = (Past - Random(I) * 1.1) / (0.9 + Random(I + 0.3) * 1.2)

			if Share > 0 and Share < 1 then
				local Way = (Out + Side * (Random(I + 0.5) - 0.5) * 1.5 + Up * (Random(I + 0.7) - 0.4) * 1.6) * REACH * (0.5 + Random(I + 0.9) * 0.6)

				Tint:SetUnpacked(255, 235 - 150 * Share, 215 - 190 * Share, 255 * (1 - Share * Share) * Opacity)

				render.DrawBeam(GetPoint(From, Way, math.max(0, Share - LENGTH)), GetPoint(From, Way, Share), 0.5 * (1 - Share) + 0.15, 0, 1, Tint)
			end
		end
	end

	--- Sparks where power leaves a part that nothing is linked to. Needs a 3D context.
	function Visualizer.DrawLosses(View, Branch)
		local Head = Visualizer.GetHead(View)

		render.SetColorMaterialIgnoreZ()

		for _, Node in ipairs(View.List) do
			if Node.Kind ~= "End" and Node.Passes and not Node.Outputs[1] then
				local Opacity = Branch and not Branch[Node] and FADED or 1

				for _, Port in ipairs(Node.Left == Node.Right and { "Left" } or { "Left", "Right" }) do
					local Out = Visualizer.GetPortDirection(Node, Port)

					Spray(Node.Entity:LocalToWorld(Node[Port]), Out, Head - Node.Depth - 1, Opacity)
				end
			end
		end
	end
end

--- World direction a port faces.
--- @param Port string # In, Left or Right
function Visualizer.GetPortDirection(Node, Port)
	return Node.Entity:LocalToWorld(Node.Facing[Port]) - Node.Entity:GetPos()
end
