-- The inputs and outputs of the part looked at. An arrow into a circle is an input and one out of it an output, as in
-- IEC 60417 (5034 and 5035)
local ACF        = ACF
local Overlay    = ACF.Overlay
local Visualizer = ACF.Mobility.Visualizer

local RADIUS   = 15
local ARROW    = 2.5 -- How far an arrow reaches, for a radius of 1
local HEAD     = 0.55
local PIECES   = 3 -- Of the ring, so it can be seen turning
local PIECE    = 1.45 -- Radians
local STEPS    = 6
local PER_RPM  = 0.115 -- Radians per second for the square root of the rpm
local LINE     = Color(255, 255, 255)
local IDLE     = Color(143, 163, 172)
local BACK     = Color(11, 24, 32, 225)
local BAD      = Color(255, 96, 72)
local Turns    = {} -- How far each ring has turned
local Taken    = {} -- Rectangles on screen that labels keep clear of

local DrawShape

do -- MARK: Shapes
	local Shapes = {}

	-- Part of a ring around the middle, at a radius of 1
	local function AddArc(Triangles, Tint, Inner, Outer, Start, Length)
		local function At(Radius, Angle) return { pos = Vector(math.cos(Angle) * Radius, math.sin(Angle) * Radius, 0), color = Tint } end

		for I = 0, STEPS - 1 do
			local A, B = Start + Length * I / STEPS, Start + Length * (I + 1) / STEPS

			for _, Vertex in ipairs({ At(Inner, A), At(Outer, A), At(Outer, B), At(Inner, A), At(Outer, B), At(Inner, B) }) do
				Triangles[#Triangles + 1] = Vertex
			end
		end
	end

	local function AddLine(Triangles, Tint, X1, Y1, X2, Y2, Width)
		local Along = Vector(X2 - X1, Y2 - Y1, 0):GetNormalized()
		local Side  = Vector(-Along.y, Along.x, 0) * Width / 2
		local From  = Vector(X1, Y1, 0)
		local To    = Vector(X2, Y2, 0)

		for _, Pos in ipairs({ From - Side, To - Side, To + Side, From - Side, To + Side, From + Side }) do
			Triangles[#Triangles + 1] = { pos = Pos, color = Tint }
		end
	end

	local function Build(Triangles)
		local Mesh = Mesh()
		Mesh:BuildFromTriangles(Triangles)

		return Mesh
	end

	local function BuildArcs(Tint, Inner, Outer, Length)
		local Triangles = {}

		for I = 1, PIECES do AddArc(Triangles, Tint, Inner, Outer, I * math.pi * 2 / PIECES, Length) end

		return Build(Triangles)
	end

	-- Along X, over a darker one
	local function BuildArrow(Tint, From, To)
		local Triangles = {}

		for _, Pass in ipairs({ { BACK, 0.5 }, { Tint, 0.2 } }) do
			AddLine(Triangles, Pass[1], From, 0, To, 0, Pass[2])
			AddLine(Triangles, Pass[1], To - HEAD, HEAD * 0.75, To, 0, Pass[2])
			AddLine(Triangles, Pass[1], To - HEAD, -HEAD * 0.75, To, 0, Pass[2])
		end

		return Build(Triangles)
	end

	local function BuildAll()
		local Third = math.pi * 2 / PIECES

		Shapes.Disc       = BuildArcs(BACK, 0, 1.2, Third)
		Shapes.Ring       = BuildArcs(LINE, 0.9, 1.1, PIECE)
		Shapes.Circle     = BuildArcs(IDLE, 0.9, 1.1, Third)
		Shapes.Input      = BuildArrow(LINE, -ARROW, -0.1)
		Shapes.IdleInput  = BuildArrow(IDLE, -ARROW, -0.1)
		Shapes.Output     = BuildArrow(LINE, 1, ARROW)
		Shapes.IdleOutput = BuildArrow(IDLE, 1, ARROW)

		Shapes.LooseCircle = BuildArcs(BAD, 0.9, 1.1, Third)
		Shapes.LooseInput  = BuildArrow(BAD, -ARROW, -0.1)
	end

	function DrawShape(Name, X, Y, Radius, Turned)
		if not Shapes.Disc then BuildAll() end

		local Transform = Matrix()
		Transform:SetTranslation(Vector(X, Y, 0))
		Transform:Rotate(Angle(0, math.deg(Turned), 0))
		Transform:Scale(Vector(Radius, Radius, 1))

		render.SetColorMaterialIgnoreZ()

		cam.PushModelMatrix(Transform)
		Shapes[Name]:Draw()
		cam.PopModelMatrix()
	end
end

do -- MARK: Labels
	local function Take(X, Y, W, H) Taken[#Taken + 1] = { X, Y, W, H } end

	local function GetCovered(X, Y, W, H)
		local Covered = 0

		for _, Rect in ipairs(Taken) do
			Covered = Covered + math.max(0, math.min(X + W, Rect[1] + Rect[3]) - math.max(X, Rect[1]))
				* math.max(0, math.min(Y + H, Rect[2] + Rect[4]) - math.max(Y, Rect[2]))
		end

		return Covered
	end

	function Visualizer.ClearLabels() Taken = {} end

	Visualizer.TakeLabelSpace = Take

	--- Writes text by a point, on whichever side covers the least of what is already there.
	--- @param Gap number # From the point to the text
	--- @param IsProblem boolean?
	function Visualizer.DrawLabel(Text, X, Y, Gap, IsProblem)
		local Font   = Overlay.BOLD_TEXT_FONT
		local TextW, TextH = Overlay.GetTextSize(Font, Text)
		local Mark   = IsProblem and math.Round(TextH * 0.45) or 0
		local Space  = IsProblem and Mark + 6 or 0
		local W, H   = TextW + Space + 12, TextH + 2
		local BestX, BestY, Least

		for _, Side in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
			local LX      = X + Side[1] * (Gap + W / 2) - W / 2
			local LY      = Y + Side[2] * (Gap + H / 2) - H / 2
			local Covered = GetCovered(LX, LY, W, H)

			if not Least or Covered < Least then BestX, BestY, Least = LX, LY, Covered end
		end

		Take(BestX, BestY, W, H)

		surface.SetDrawColor(Overlay.COLOR_PRIMARY_BACKGROUND)
		surface.DrawRect(BestX, BestY, W, H)

		if IsProblem then
			surface.SetDrawColor(BAD)
			surface.DrawRect(BestX + 6, BestY + (H - Mark) / 2, Mark, Mark)
		end

		draw.SimpleText(Text, Font, BestX + 6 + Space, BestY + H / 2, Overlay.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

do -- MARK: Ports
	--- @param Way vector # World direction power moves through it
	local function DrawPort(Id, Pos, Way, Letter, RPM, IsOutput)
		local Screen, Ahead = Pos:ToScreen(), (Pos + Way * 4):ToScreen()

		if not Screen.visible then return end

		local Scale  = Overlay.GetScaleMult()
		local R      = RADIUS * Scale
		local X, Y   = Screen.x, Screen.y
		local DX, DY = Ahead.x - X, Ahead.y - Y
		local IsIdle = RPM == 0
		local Tint   = IsIdle and IDLE or LINE

		DrawShape("Disc", X, Y, R, 0)
		DrawShape((IsIdle and "Idle" or "") .. (IsOutput and "Output" or "Input"), X, Y, R, math.atan2(DY, DX))

		if IsIdle then
			DrawShape("Circle", X, Y, R, 0)
		else
			Turns[Id] = ((Turns[Id] or 0) + (RPM < 0 and -1 or 1) * math.sqrt(math.abs(RPM)) * PER_RPM * RealFrameTime()) % (math.pi * 2)

			DrawShape("Ring", X, Y, R, Turns[Id])
		end

		if Letter then draw.SimpleText(Letter, Overlay.BOLD_TEXT_FONT, X, Y, Tint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end

		Visualizer.TakeLabelSpace(X - R, Y - R, R * 2, R * 2)

		local Reach = R * (IsOutput and ARROW or -ARROW) / math.max(math.sqrt(DX * DX + DY * DY), 0.01)

		for I = 1, 3 do Visualizer.TakeLabelSpace(X + DX * Reach * I / 3 - R * 0.5, Y + DY * Reach * I / 3 - R * 0.5, R, R) end

		return X, Y, R
	end

	local function HasOutput(Node, IsRight)
		for _, Output in ipairs(Node.Outputs) do
			if Output.IsRight == IsRight then return true end
		end

		return false
	end

	local RINGS = 2
	local WIDE  = 3.6 -- Where the rings start, for a radius of 1
	local PACE  = 0.7 -- Rings per second
	local Tint  = Color(255, 96, 72)

	--- The input of a gearbox that nothing is linked to, with rings closing in on it.
	function Visualizer.DrawLooseInput(Node, Opacity)
		local Pos           = Node.Entity:LocalToWorld(Node.In)
		local Way           = -Visualizer.GetPortDirection(Node, "In")
		local Screen, Ahead = Pos:ToScreen(), (Pos + Way * 4):ToScreen()

		if not Screen.visible then return end

		local X, Y = Screen.x, Screen.y
		local R    = RADIUS * Overlay.GetScaleMult()

		for I = 1, RINGS do
			local Share = (RealTime() * PACE + I / RINGS) % 1

			Tint.a = 255 * Share * Opacity

			surface.DrawCircle(X, Y, Lerp(Share, R * WIDE, R), Tint)
		end

		if Opacity < 1 then return end

		DrawShape("Disc", X, Y, R, 0)
		DrawShape("LooseInput", X, Y, R, math.atan2(Ahead.y - Y, Ahead.x - X))
		DrawShape("LooseCircle", X, Y, R, 0)

		Visualizer.TakeLabelSpace(X - R, Y - R, R * 2, R * 2)
	end

	--- @param Node table # An engine or a gearbox
	function Visualizer.DrawPorts(Node)
		local Entity     = Node.Entity
		local IsStraight = Node.Left == Node.Right
		local Labels     = {}

		local function Add(Port, IsOutput, Letter, RPM)
			local Way     = Visualizer.GetPortDirection(Node, Port)
			local X, Y, R = DrawPort(Port, Entity:LocalToWorld(Node[Port]), IsOutput and Way or -Way, Letter, RPM, IsOutput)

			if X and RPM ~= 0 then Labels[#Labels + 1] = { string.Comma(math.Round(math.abs(RPM))) .. " RPM", X, Y, R * 1.35 } end
		end

		if Node.In then Add("In", false, nil, Node.InRPM) end

		if IsStraight then
			Add("Left", true, nil, Node.OutRPM)
		else
			local IsLoose = not Node.Outputs[1] -- Then it is lost through both

			Add("Left", true, "L", (IsLoose or HasOutput(Node, false)) and Node.OutRPM or 0)
			Add("Right", true, "R", (IsLoose or HasOutput(Node, true)) and Node.OutRPM or 0)
		end

		for _, Label in ipairs(Labels) do Visualizer.DrawLabel(unpack(Label)) end
	end
end
