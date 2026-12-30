-- Where the overlay is on screen, so that nothing behind it reacts to the cursor.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local Bounds = { Frame = 0 } -- Of the overlay that isn't fading out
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

local function IsClicking()
	return input.IsMouseDown(MOUSE_LEFT) or input.IsMouseDown(MOUSE_RIGHT)
end

--- Called once per frame before the overlays render. What a click began on decides for as long as it is held, so
--- dragging something past the overlay with the physgun doesn't let go of it.
function Overlay.UpdateBlockedClicks()
	if not IsClicking() then Blocks = Overlay.GetUnderCursor() ~= nil end
end

-- Keeps clicks from also reaching the held weapon through the context menu's world clicker. Right clicks still open the
-- entity's own menu, which doesn't go through this
hook.Add("PreventScreenClicks", "ACF_OverlayClicks", function()
	if IsClicking() and Blocks then return true end
end)
