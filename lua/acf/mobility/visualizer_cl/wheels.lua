-- Arrows around wheels, for the way they roll in the gears shown, and the rods between those that are slaved
local ACF        = ACF
local Visualizer = ACF.Mobility.Visualizer

local BASE     = 0.35 -- Radians per second, plus some for how fast the wheel turns
local PER_RPM  = 0.075 -- For the square root of its rpm, as real speeds are too far apart to show
local KMH      = math.pi * 2 / 60 * 3.6
local Turns    = setmetatable({}, { __mode = "k" }) -- How far the arrows of a wheel have turned

local DrawArrows

do -- MARK: Arrows
	local ARROWS = 4
	local LENGTH = 0.75 -- Radians
	local HEAD   = 0.42
	local STEPS  = 8
	local WIDTH  = 0.38 -- Of the head
	local EDGE   = 0.18
	local Edge   = Color(11, 24, 32, 200)
	local Meshes = {}

	-- Around X at a radius and half width of 1, seen from both sides
	local function Build(Tint, Grow, Radius)
		local Triangles = {}

		local function At(Angle, Side) return Vector(Side, math.cos(Angle) * Radius, math.sin(Angle) * Radius) end

		local function Add(A, B, C)
			for _, Pos in ipairs({ A, B, C, C, B, A }) do Triangles[#Triangles + 1] = { pos = Pos, color = Tint } end
		end

		for I = 1, ARROWS do
			local Tail, Wide = I * math.pi * 2 / ARROWS, WIDTH + Grow
			local Neck       = Tail + LENGTH

			for Step = 0, STEPS - 1 do
				local A, B = Tail + LENGTH * Step / STEPS, Tail + LENGTH * (Step + 1) / STEPS

				Add(At(A, -Wide), At(B, -Wide), At(B, Wide))
				Add(At(A, -Wide), At(B, Wide), At(A, Wide))
			end

			Add(At(Neck - Grow * 0.3, -1 - Grow * 1.5), At(Neck + HEAD + Grow * 0.4, 0), At(Neck - Grow * 0.3, 1 + Grow * 1.5))
		end

		local Mesh = Mesh()
		Mesh:BuildFromTriangles(Triangles)

		return Mesh
	end

	--- @param Axis vector # World axis they turn about, right-handed when Turned grows
	function DrawArrows(Center, Axis, Radius, Half, Turned, Sign, IsBad)
		if not Meshes.Edge then
			Meshes.Edge  = Build(Edge, EDGE, 1)
			Meshes[false] = Build(Color(255, 255, 255), 0, 1.015)
			Meshes[true]  = Build(Color(255, 106, 80), 0, 1.015)
		end

		local Transform = Matrix()
		Transform:SetTranslation(Center)
		Transform:SetAngles(Axis:Angle())
		Transform:Rotate(Angle(0, 0, math.deg(Turned)))
		Transform:Scale(Vector(Half, Radius, Radius * Sign)) -- Mirrored for the other way

		cam.PushModelMatrix(Transform)
		Meshes.Edge:Draw()
		Meshes[IsBad]:Draw()
		cam.PopModelMatrix()
	end
end

-- Radius, and half its width along the axis
local function GetSize(Entity, Axis)
	local Mins, Maxs = Visualizer.GetBounds(Entity)
	local Size       = (Maxs - Mins) / 2
	local Along      = Entity:WorldToLocal(Entity:GetPos() + Axis)
	local X, Y, Z    = math.abs(Along.x), math.abs(Along.y), math.abs(Along.z)

	if X > Y and X > Z then return math.max(Size.y, Size.z), Size.x end
	if Y > Z then return math.max(Size.x, Size.z), Size.y end

	return math.max(Size.x, Size.y), Size.z
end

-- The wheel that one is slaved to in the end, or itself
local function GetMaster(Node)
	while Node.IsSlaved do Node = Node.Sources[1] end

	return Node
end

--- Turns the arrows and rods of a view. Slaved wheels turn with theirs.
function Visualizer.TurnWheels(View)
	for _, Node in ipairs(View.List) do
		if Node.Kind == "End" and not Node.IsSlaved and Node.InRPM ~= 0 then
			local Sign  = Node.InRPM < 0 and 1 or -1 -- A link's axis points the other way to how the wheel turns
			local Speed = BASE + PER_RPM * math.sqrt(math.abs(Node.InRPM))

			Turns[Node.Entity] = ((Turns[Node.Entity] or 0) + Sign * Speed * RealFrameTime()) % (math.pi * 2)
		end
	end
end

--- Needs a 3D context, after the wheels were drawn so they hide the arrows behind them.
--- @param Wheels table # List of nodes
function Visualizer.DrawWheelArrows(Wheels)
	render.SetColorMaterial()

	for _, Node in ipairs(Wheels) do
		local Axis = Node.InRPM ~= 0 and Visualizer.GetAxis(Node)

		if Axis then
			local Radius, Half = GetSize(Node.Entity, Axis)
			local Sign         = Node.InRPM < 0 and 1 or -1
			local Turned       = Turns[GetMaster(Node).Entity] or 0

			DrawArrows(Node.Entity:WorldSpaceCenter(), Axis, Radius * 1.12, math.Clamp(Half * 0.7, 2, 6), Turned, Sign, Visualizer.IsTurnedBackward(Node))
		end
	end
end

do -- MARK: Pins
	local AROUND = 10
	local UP     = 6
	local FADED  = 0.4
	local EDGE   = 1.3
	local LIGHT  = Color(236, 248, 252)
	local DARK   = Color(11, 24, 32, 205)
	local Meshes = {}

	local function Build(Tint)
		local Triangles = {}

		local function At(I, J)
			local Turn, Rise = I / AROUND * math.pi * 2, J / UP * math.pi

			return { pos = Vector(math.sin(Rise) * math.cos(Turn), math.sin(Rise) * math.sin(Turn), math.cos(Rise)), color = Tint }
		end

		for I = 1, AROUND do
			for J = 0, UP - 1 do
				for _, Vertex in ipairs({ At(I, J), At(I, J + 1), At(I + 1, J + 1), At(I, J), At(I + 1, J + 1), At(I + 1, J) }) do
					Triangles[#Triangles + 1] = Vertex
				end
			end
		end

		local Mesh = Mesh()
		Mesh:BuildFromTriangles(Triangles)

		return Mesh
	end

	--- Needs a 3D context and a color material.
	function Visualizer.DrawPin(Pos, Radius, IsFaded)
		if not Meshes.Pin then
			Meshes.Pin       = Build(LIGHT)
			Meshes.Edge      = Build(DARK)
			Meshes.FadedPin  = Build(ColorAlpha(LIGHT, 255 * FADED))
			Meshes.FadedEdge = Build(ColorAlpha(DARK, DARK.a * FADED))
		end

		for _, Name in ipairs({ "Edge", "Pin" }) do
			local Transform = Matrix()

			Transform:SetTranslation(Pos)
			Transform:SetScale(Vector(1, 1, 1) * Radius * (Name == "Edge" and EDGE or 1))

			cam.PushModelMatrix(Transform)
			Meshes[IsFaded and "Faded" .. Name or Name]:Draw()
			cam.PopModelMatrix()
		end
	end
end

do -- MARK: Rods
	local CRANK = 0.5 -- How far from the middle of a wheel they are pinned, for a radius of 1
	local WIDTH = 2.2
	local HUB   = 3.5 -- Radius, only the wheel that drives the others has one
	local PIN   = 1.6
	local FADED = 0.4
	local Edge  = Color(11, 24, 32)
	local Tint  = Color(255, 255, 255)

	-- Middle of its outer face, and the way from there to where a rod is pinned
	local function GetCrank(View, Node, Axis)
		local Radius, Half = GetSize(Node.Entity, Axis)
		local Center       = Node.Entity:WorldSpaceCenter()
		local Turned       = Axis:Angle()

		if IsValid(View.Baseplate) and Axis:Dot(Center - View.Baseplate:GetPos()) < 0 then Half = -Half end

		Turned:RotateAroundAxis(Axis, math.deg(Turns[GetMaster(Node).Entity] or 0))

		return Center + Axis * Half * 1.1, Turned:Up() * Radius * CRANK
	end

	local function DrawRod(From, To, Light, Opacity)
		Edge.a = 205 * Opacity
		Tint:SetUnpacked(Lerp(Light, 150, 255), Lerp(Light, 200, 255), Lerp(Light, 220, 255), 255 * Opacity)

		render.DrawBeam(From, To, WIDTH * 1.7, 0, 1, Edge)
		render.DrawBeam(From, To, WIDTH, 0, 1, Tint)
	end

	local function IsFaded(Branch, Node) return Branch ~= nil and not Branch[Node] end

	local function DrawGroup(View, Node, Axis, Branch)
		local Head        = Visualizer.GetHead(View)
		local Face, Crank = GetCrank(View, Node, Axis)
		local From        = Face + Crank
		local Pins        = {}

		for I, Output in ipairs(Node.Outputs) do
			local Slaved = Output.Node
			local Past   = Head - Slaved.Depth
			local Light  = Past > 0 and math.max(0, 1 - Past * 0.45) or math.max(0, 1 + Past * 3)

			Pins[I] = GetCrank(View, Slaved, Axis) + Crank

			DrawRod(From, Pins[I], Light, IsFaded(Branch, Slaved) and FADED or 1)
		end

		-- They are often in a row, where the longest rod would cover the pins of the others
		for I, Output in ipairs(Node.Outputs) do Visualizer.DrawPin(Pins[I], PIN, IsFaded(Branch, Output.Node)) end

		if Node.IsSlaved then return end

		DrawRod(Face, From, 1, 1)

		Visualizer.DrawPin(From, PIN)
		Visualizer.DrawPin(Face, HUB)
	end

	--- Draws what a train has between its wheels, from a driven wheel to each that is slaved to it. Needs a 3D context.
	--- @param Branch table? # Leaves out wheels that aren't in it
	function Visualizer.DrawRods(View, Branch)
		render.SetColorMaterialIgnoreZ()

		for _, Node in ipairs(View.List) do
			if Node.Kind == "End" and Node.Lit and Node.Outputs[1] and not Node.IsGone and not IsFaded(Branch, Node) then
				local Axis = Visualizer.GetAxis(Node)

				if Axis then DrawGroup(View, Node, Axis, Branch) end
			end
		end
	end
end

-- What the CVTs on the way to a wheel can make its speed, for a speed of 1
local function GetRange(View, Node)
	local Low, High = 1, 1

	for _, Gearbox in ipairs(Visualizer.GetPath(Node)) do
		if Visualizer.IsFreeCVT(View, Gearbox) then
			local Ratio = Visualizer.GetRatio(View, Gearbox)

			Low, High = Low * ACF.MinCVTRatioLegacy / Ratio, High * ACF.MaxCVTRatioLegacy / Ratio
		end
	end

	return Low, High
end

--- @return string # How fast a wheel would drive, ignoring what the vehicle weighs
function Visualizer.GetSpeedText(View, Node)
	local Size   = Node.Entity:OBBMaxs() - Node.Entity:OBBMins()
	local Radius = 0.5 * math.max(math.min(Size.x, Size.y), math.min(math.max(Size.x, Size.y), Size.z)) * ACF.InchToMeter

	local Speed     = math.abs(Node.InRPM) * Radius * KMH
	local Low, High = GetRange(View, Node)
	local Text      = Low == High and math.Round(Speed) or math.Round(Speed * Low) .. " - " .. math.Round(Speed * High)

	return (Node.IsSlaved and "Slaved, " or "") .. Text .. " km/h"
end
