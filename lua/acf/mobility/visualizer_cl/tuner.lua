-- The gears of the part looked at, which can be clicked to see what they do. Only for the viewer, it changes nothing
local ACF        = ACF
local Overlay    = ACF.Overlay
local Visualizer = ACF.Mobility.Visualizer

local TILE_W   = 90
local TILE_H   = 54
local GAP      = 4
local PADDING  = 8
local PER_ROW  = 6
local SLIDER_H = 22
local HANDLE   = 6
local DECIMALS = 2

local function GetScale() return Overlay.GetScaleMult() end

local function GetRatioText(Ratio)
	return ACF.NiceNumber(ACF.ConvertGearRatio(Ratio, ACF.UsesRealisticRatios(), DECIMALS))
end

local function DrawTriangle(X, Y, Size, IsUp)
	draw.NoTexture()

	if IsUp then
		surface.DrawPoly({ { x = X, y = Y - Size }, { x = X + Size, y = Y + Size }, { x = X - Size, y = Y + Size } })
	else
		surface.DrawPoly({ { x = X - Size, y = Y - Size }, { x = X + Size, y = Y - Size }, { x = X, y = Y + Size } })
	end
end

local function PickGear(Entity, View, Node, Gear)
	if IsValid(Entity) then Visualizer.PickGear(View, Node, Gear) end
end

do -- MARK: Gears
	local function DrawGear(View, Node, Gear, X, Y, W, H)
		local IsPicked  = Visualizer.GetGear(View, Node) == Gear
		local Ratio     = Visualizer.GetRatio(View, Node, Gear)
		local Direction = Visualizer.GetDirection(View, Node, Gear)
		local Text      = IsPicked and Overlay.COLOR_TEXT_DARK or Overlay.COLOR_TEXT
		local Middle    = X + W / 2
		local Top       = Gear == 0 and Y + H / 2 or Y + H * 0.31

		surface.SetDrawColor(IsPicked and Overlay.COLOR_PRIMARY_COLOR or Overlay.COLOR_SECONDARY_COLOR)
		surface.DrawRect(X, Y, W, H)
		surface.SetDrawColor(Overlay.COLOR_PRIMARY_COLOR)
		surface.DrawOutlinedRect(X, Y, W, H, 1)

		draw.SimpleText(Gear == 0 and "Neutral" or "Gear " .. Gear, Overlay.BOLD_TEXT_FONT, Direction == 0 and Middle or Middle - W * 0.1, Top, Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		if Direction ~= 0 then
			surface.SetDrawColor(Text)

			DrawTriangle(X + W * 0.84, Top, H * 0.1, Direction > 0)
		end

		if Gear ~= 0 then draw.SimpleText(GetRatioText(Ratio), Overlay.VALUE_TEXT_FONT, Middle, Y + H * 0.71, Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end

		-- The one it is really in
		if Node.Gear == Gear and not IsPicked then
			surface.SetDrawColor(Overlay.COLOR_TEXT)
			surface.DrawRect(X + W * 0.3, Y + H - 4, W * 0.4, 2)
		end

		Overlay.AddScreenButton(Node.Entity, X, Y, W, H, PickGear, View, Node, Gear)
	end

	local function DrawSlider(Node, X, Y, W, H)
		local Label  = Visualizer.GetCVTLabel()
		local Share  = Overlay.GetSliderShare(Node.Entity, Label)
		local Middle = Y + H / 2

		surface.SetDrawColor(Overlay.COLOR_SECONDARY_COLOR)
		surface.DrawRect(X, Middle - 3, W, 6)
		surface.SetDrawColor(Overlay.COLOR_PRIMARY_COLOR)
		surface.DrawRect(X, Middle - 3, W * Share, 6)
		surface.SetDrawColor(Overlay.COLOR_TEXT)
		surface.DrawRect(X + (W - HANDLE) * Share, Y + 2, HANDLE, H - 4)

		Overlay.AddScreenSlider(Node.Entity, Label, X, Y, W, H)
	end

	local function GetLines(Node) return math.ceil((#Node.Gears + 1) / PER_ROW) end

	local function HasSlider(View, Node) return Node.IsCVT and Visualizer.GetGear(View, Node) == 1 end

	--- Draws the gears of gearboxes in one panel that stays on the screen.
	--- @param Nodes table # List of gearboxes
	--- @param X number # Middle of the panel
	--- @param Y number # Top of the panel
	function Visualizer.DrawTuner(View, Nodes, X, Y)
		local Scale        = GetScale()
		local TileW, TileH = math.Round(TILE_W * Scale), math.Round(TILE_H * Scale)
		local SliderH      = math.Round(SLIDER_H * Scale)
		local NameW        = 0
		local Columns, H   = 1, PADDING * 2 - GAP

		for _, Node in ipairs(Nodes) do
			Columns = math.max(Columns, math.min(#Node.Gears + 1, PER_ROW))
			H       = H + GetLines(Node) * (TileH + GAP) + (HasSlider(View, Node) and SliderH + GAP or 0)

			if Nodes[2] then NameW = math.max(NameW, (Overlay.GetTextSize(Overlay.BOLD_TEXT_FONT, Node.Name)) + PADDING) end
		end

		local GearsW = Columns * (TileW + GAP) - GAP
		local W      = GearsW + NameW + PADDING * 2

		X = math.Round(math.Clamp(X - W / 2, PADDING, ScrW() - W - PADDING))
		Y = math.Round(math.Clamp(Y, PADDING, ScrH() - H - PADDING))

		Overlay.BlockArea(X, Y, W, H)
		Overlay.DrawFrameBackground(X, Y, W, H)
		Overlay.DrawFrameBorder(X, Y, W, H)

		local Left, Top = X + PADDING + NameW, Y + PADDING

		for _, Node in ipairs(Nodes) do
			if Nodes[2] then draw.SimpleText(Node.Name, Overlay.BOLD_TEXT_FONT, X + PADDING, Top + TileH / 2, Overlay.COLOR_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end

			for Gear = 0, #Node.Gears do
				DrawGear(View, Node, Gear, Left + Gear % PER_ROW * (TileW + GAP), Top + math.floor(Gear / PER_ROW) * (TileH + GAP), TileW, TileH)
			end

			Top = Top + GetLines(Node) * (TileH + GAP)

			if HasSlider(View, Node) then
				DrawSlider(Node, Left, Top, GearsW, SliderH)

				Top = Top + SliderH + GAP
			end
		end
	end
end

do -- MARK: Current gear
	local function Focus(Entity)
		if IsValid(Entity) then Visualizer.SetFocus(Entity) end
	end

	--- Draws the gear a gearbox is shown in on top of it. Clicking it looks at the gearbox.
	function Visualizer.DrawGearChip(View, Node, Opacity)
		local Screen = Node.Entity:WorldSpaceCenter():ToScreen()

		if not Screen.visible then return end

		local Gear = Visualizer.GetGear(View, Node)
		local Size = math.Round(30 * GetScale())
		local X, Y = math.Round(Screen.x - Size / 2), math.Round(Screen.y - Size / 2)

		surface.SetAlphaMultiplier(Opacity)
		surface.SetDrawColor(Overlay.COLOR_PRIMARY_BACKGROUND)
		surface.DrawRect(X, Y, Size, Size)
		surface.SetDrawColor(Overlay.COLOR_PRIMARY_COLOR)
		surface.DrawOutlinedRect(X, Y, Size, Size, 1)
		draw.SimpleText(Gear == 0 and "N" or Gear, Overlay.BOLD_TEXT_FONT, X + Size / 2, Y + Size / 2, Overlay.COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		surface.SetAlphaMultiplier(1)

		Overlay.BlockArea(X, Y, Size, Size)
		Overlay.AddScreenButton(Node.Entity, X, Y, Size, Size, Focus)
		Visualizer.TakeLabelSpace(X, Y, Size, Size)
	end
end
