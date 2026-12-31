-- Where the overlay is on screen, so that nothing behind it reacts to the cursor.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local Bounds = { Frame = 0 } -- Of the overlay that isn't fading out
local Areas  = {} -- Anything else on screen that takes clicks, filled again every frame
local Blocks = false -- Whether the click being held began on it

--- @param Target entity
function Overlay.SetBounds(Target, X, Y, W, H)
	if not IsValid(Target) then return end -- Previews draw overlays of no entity

	Bounds.Target, Bounds.Frame            = Target, FrameNumber()
	Bounds.X, Bounds.Y, Bounds.W, Bounds.H = X, Y, W, H
end

--- @return entity? # Whose overlay the cursor is on
function Overlay.GetUnderCursor()
	if FrameNumber() - Bounds.Frame > 1 or not vgui.CursorVisible() then return end -- No longer drawn

	local X, Y = gui.MousePos()

	if X < Bounds.X or X > Bounds.X + Bounds.W or Y < Bounds.Y or Y > Bounds.Y + Bounds.H then return end

	return IsValid(Bounds.Target) and Bounds.Target or nil -- It may have been removed since
end

--- Keeps clicks from going through part of the screen. Call it from ACF_OnDrawOverlays.
function Overlay.BlockArea(X, Y, W, H)
	Areas[#Areas + 1] = { X, Y, W, H }
end

local function IsOnArea()
	if not vgui.CursorVisible() then return false end

	local X, Y = gui.MousePos()

	for _, Area in ipairs(Areas) do
		if X >= Area[1] and X <= Area[1] + Area[3] and Y >= Area[2] and Y <= Area[2] + Area[4] then return true end
	end

	return false
end

local function IsClicking()
	return input.IsMouseDown(MOUSE_LEFT) or input.IsMouseDown(MOUSE_RIGHT)
end

--- Called once per frame before the overlays render. What a click began on decides for as long as it is held, so
--- dragging something past the overlay with the physgun doesn't let go of it.
function Overlay.UpdateBlockedClicks()
	if not IsClicking() then Blocks = Overlay.GetUnderCursor() ~= nil or IsOnArea() end

	table.Empty(Areas)
end

-- Keeps clicks from also reaching the held weapon through the context menu's world clicker. Right clicks still open the
-- entity's own menu, which doesn't go through this
hook.Add("PreventScreenClicks", "ACF_OverlayClicks", function()
	if IsClicking() and Blocks then return true end
end)
