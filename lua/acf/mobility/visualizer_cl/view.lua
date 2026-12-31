-- Which drivetrains are shown and which of their parts is looked at
local ACF        = ACF
local Overlay    = ACF.Overlay
local Visualizer = ACF.Mobility.Visualizer

local FADED = 0.4 -- Opacity of gears that aren't on the branch looked at

local Shown  = {} -- Views to draw this frame
local Looked      -- Entity the ACF tool is on, which stays while the context menu frees the cursor
local LookedAt = 0 -- Last frame it was, as nothing says when the tool is put away
local Picked      -- Part clicked meanwhile

local function IsMenuOpen() return IsValid(g_ContextMenu) and g_ContextMenu:IsVisible() end

--- Shows the drivetrain of an entity this frame.
--- @return table? # Its view, once the server has answered
function Visualizer.Show(Entity)
	local View = Visualizer.GetView(Entity)

	if View then Shown[View] = true end

	return View
end

--- @return boolean # Whether the ACF tool is on a drivetrain
function Visualizer.IsLooking() return IsValid(Looked) and FrameNumber() - LookedAt <= 1 end

--- Called every frame with what the ACF tool is on, which shows its drivetrain.
--- @param Entity entity?
function Visualizer.LookAt(Entity)
	if IsMenuOpen() and Visualizer.IsLooking() then Entity = Looked end

	Looked   = IsValid(Entity) and Visualizer.Show(Entity) and Entity or nil
	LookedAt = FrameNumber()
end

-- Only engines and gearboxes can be pinned
local function GetPinned(View)
	for _, Node in ipairs(View.List) do
		if IsValid(Node.Entity) and ACF.IsOverlayPinned(Node.Entity) then return Node.Entity end
	end
end

--- Looks at another part while the context menu is open.
function Visualizer.SetFocus(Entity)
	Picked = Entity

	ACF.RenderContext.SetLookAt(Entity)
end

--- @return table<entity, boolean>? # Engines and gearboxes of an entity's drivetrain
function Visualizer.GetParts(Entity)
	local View = Visualizer.GetKnownView(Entity)

	if not View then return end

	local Parts = {}

	for _, Node in ipairs(View.List) do
		if Node.Kind ~= "End" then Parts[Node.Entity] = true end
	end

	return Parts
end

hook.Add("OnContextMenuClose", "ACF_Visualizer", function() Picked = nil end)

do -- MARK: Clicking parts
	-- Corners of its model on screen
	local function GetScreenBounds(Entity)
		local Mins, Maxs     = Visualizer.GetBounds(Entity)
		local X1, Y1, X2, Y2 = math.huge, math.huge, -math.huge, -math.huge

		for I = 0, 7 do
			local Corner = Vector(
				bit.band(I, 1) == 0 and Mins.x or Maxs.x,
				bit.band(I, 2) == 0 and Mins.y or Maxs.y,
				bit.band(I, 4) == 0 and Mins.z or Maxs.z
			)
			local Screen = Entity:LocalToWorld(Corner):ToScreen()

			if not Screen.visible then return end

			X1, Y1 = math.min(X1, Screen.x), math.min(Y1, Screen.y)
			X2, Y2 = math.max(X2, Screen.x), math.max(Y2, Screen.y)
		end

		return X1, Y1, X2, Y2
	end

	Visualizer.GetScreenBounds = GetScreenBounds

	-- The smallest one there, as armor can be in front of them and they can be in front of each other
	local function GetPartUnderCursor()
		if not IsMenuOpen() then return end

		local X, Y = gui.MousePos()
		local Best, Least

		for View in pairs(Visualizer.Drawn or {}) do
			for _, Node in ipairs(View.List) do
				local X1, Y1, X2, Y2 = GetScreenBounds(Node.Entity)

				if X1 and not Node.IsGone and X >= X1 and X <= X2 and Y >= Y1 and Y <= Y2 then
					local Area = (X2 - X1) * (Y2 - Y1)

					if not Least or Area < Least then Best, Least = Node.Entity, Area end
				end
			end
		end

		return Best
	end

	hook.Add("GUIMousePressed", "ACF_Visualizer", function(Code)
		if Code ~= MOUSE_LEFT or Overlay.GetUnderCursor() or Overlay.GetButtonAt(gui.MousePos()) then return end

		local Part = GetPartUnderCursor()

		if Part then Visualizer.SetFocus(Part) end
	end)

	-- Or the tool would fire at it
	hook.Add("PreventScreenClicks", "ACF_Visualizer", function()
		if input.IsMouseDown(MOUSE_LEFT) and GetPartUnderCursor() then return true end
	end)
end

do -- MARK: Drawing
	-- Those to show the direction of, slaved ones turn with theirs
	local function GetEnds(View, Branch, Focus)
		if Focus and Focus.Kind == "End" then return { Focus.Lit and Focus or nil } end

		local Ends = {}

		for _, Node in ipairs(View.List) do
			if Node.Kind == "End" and Node.Lit and (not Branch or Branch[Node]) and not (Node.IsSlaved or Node.IsGone) then Ends[#Ends + 1] = Node end
		end

		return Ends
	end

	local function DrawProblems(View)
		for _, Node in ipairs(View.List) do
			local Problem = Node.Problem and Node.Problem ~= "" and ACF.Diagnostics.Get(Node.Problem)

			if Problem then
				local Screen = Node.Entity:WorldSpaceCenter():ToScreen()

				if Screen.visible then Visualizer.DrawLabel(Problem.Title, Screen.x, Screen.y, 34 * Overlay.GetScaleMult(), true) end
			end
		end
	end

	-- They mostly have the same one, which is only written once
	local function DrawSpeeds(View, Wheels)
		local Written = {}

		for _, Node in ipairs(Wheels) do
			local X1, _, X2, Y2 = Visualizer.GetScreenBounds(Node.Entity)

			if X1 and Node.InRPM ~= 0 and Visualizer.GetAxis(Node) then
				local Text = Visualizer.GetSpeedText(View, Node)

				if not Written[Text] then Visualizer.DrawLabel(Text, (X1 + X2) / 2, Y2, 4) end

				Written[Text] = true
			end
		end
	end

	local function DrawTuner(View, Focus)
		local Gearboxes = Focus.Kind == "End" and Visualizer.GetPath(Focus) or { Focus.Kind == "Gearbox" and Focus or nil }
		local X1, _, X2, Y2 = Visualizer.GetScreenBounds(Focus.Entity)

		if X1 and Gearboxes[1] then Visualizer.DrawTuner(View, Gearboxes, (X1 + X2) / 2, Y2 + 80 * Overlay.GetScaleMult()) end
	end

	local function DrawView(View, Focus)
		Visualizer.UpdateFlow(View)
		Visualizer.TurnWheels(View)

		local Branch = Focus and Visualizer.GetBranch(Focus)
		local Wheels = GetEnds(View, Branch, Focus)

		-- What the gears would do is misleading next to what they do while driving
		local ShowsPreview = not LocalPlayer():InVehicle() and (not Focus or Focus.Kind ~= "Engine")

		cam.Start3D()
		render.DepthRange(0, 0.01) -- In front of the world, but still behind each other

		Visualizer.DrawParts(View, Branch)
		Visualizer.DrawShafts(View, Branch)

		if ShowsPreview then Visualizer.DrawWheelArrows(Wheels) end

		render.DepthRange(0, 1)

		if Focus and Focus.Kind == "End" then Visualizer.DrawSuspension(View, Focus) end

		Visualizer.DrawRods(View, Branch)
		Visualizer.DrawLosses(View, Branch)

		cam.End3D()

		Visualizer.ClearLabels()

		for _, Node in ipairs(View.List) do
			if Node.Kind == "Gearbox" and Node ~= Focus then Visualizer.DrawGearChip(View, Node, Branch and not Branch[Node] and FADED or 1) end
		end

		if Focus and Focus.Kind ~= "End" then Visualizer.DrawPorts(Focus) end

		for _, Node in ipairs(View.List) do
			if Node.IsLoose and Node.In then Visualizer.DrawLooseInput(Node, Branch and not Branch[Node] and FADED or 1) end
		end

		if ShowsPreview then DrawSpeeds(View, Wheels) end

		DrawProblems(View)

		if Focus then DrawTuner(View, Focus) end
	end

	local function IsWhole(View)
		for _, Node in ipairs(View.List) do
			if not IsValid(Node.Entity) then return false end
		end

		return true
	end

	hook.Add("ACF_OnDrawOverlays", "ACF_Visualizer", function()
		Visualizer.Drawn = {}

		local IsHidden = ACF.HideInfoBubble() -- As in a vehicle, where only pinned ones stay

		for View in pairs(Shown) do
			-- A part that was removed is still in it until the server answers again
			if IsWhole(View) and (not IsHidden or GetPinned(View)) then
				Visualizer.Touch(View)
				Visualizer.Drawn[View] = true

				DrawView(View, View.Nodes[Picked] or Visualizer.IsLooking() and View.Nodes[Looked] or nil)
			end
		end

		table.Empty(Shown)
	end)
end

do -- MARK: Pinning
	local CLASSES = { acf_engine = true, acf_gearbox = true }

	properties.Add("acf_pin_drivetrain", {
		MenuLabel = "Pin Drivetrain Visualization",
		Order     = 99996,
		MenuIcon  = "icon16/map_go.png",
		Type      = "toggle",
		Filter    = function(_, Entity)
			return IsValid(Entity) and (CLASSES[Entity:GetClass()] or Visualizer.GetKnownView(Entity) ~= nil)
		end,
		Checked   = function(_, Entity)
			local View = Visualizer.GetKnownView(Entity)

			return View and GetPinned(View) ~= nil or ACF.IsOverlayPinned(Entity)
		end,
		Action    = function(_, Entity)
			local View   = Visualizer.GetKnownView(Entity)
			local Pinned = View and GetPinned(View)

			if Pinned then return ACF.SetOverlayPinned(Pinned, false) end

			-- A wheel pins what drives it
			ACF.SetOverlayPinned(CLASSES[Entity:GetClass()] and Entity or View.List[1].Entity, not ACF.IsOverlayPinned(Entity))
		end,
	})
end
