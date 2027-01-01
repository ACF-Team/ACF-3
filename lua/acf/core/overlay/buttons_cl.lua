-- Buttons on overlays, which can be clicked while the context menu frees the cursor.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local Buttons     = {} -- Click areas of this frame's buttons, in screen space once their overlay is placed
local NumButtons  = 0
local FirstButton = 1 -- First button of the overlay being drawn
local Frame       = 0 -- Frame they were last cleared for a new layout

local function Add(Target, X, Y, W, H, OnClick, ...)
	NumButtons = NumButtons + 1

	local Button = Buttons[NumButtons] or {}
	Buttons[NumButtons] = Button

	Button.Target, Button.OnClick             = Target, OnClick
	Button.X, Button.Y, Button.W, Button.H    = X, Y, W, H
	Button.First, Button.Second, Button.Third = ...
end

--- Adds the click area of a button at X, Y on the slot being rendered.
--- @param OnClick function # Called with the target and the arguments after it
function Overlay.AddButton(Target, X, Y, W, H, OnClick, ...)
	if not IsValid(Target) then return end -- Previews draw overlays of no entity
	if Overlay.GetFadeOutTime() > 0 then return end -- Another overlay is already taking its place

	Add(Target, X, Y + Overlay.GetSlotY(), W, H, OnClick, ...)
end

--- The same for one drawn by itself, X and Y are where it is on screen. Call it from ACF_OnDrawOverlays.
function Overlay.AddScreenButton(Target, X, Y, W, H, OnClick, ...)
	Add(Target, X, Y, W, H, OnClick, ...)

	FirstButton = NumButtons + 1 -- Already placed
end

--- Moves the buttons of the overlay just laid out to where it is drawn on screen
function Overlay.PlaceButtons(XScale, YScale)
	local Offset = Overlay.GetOverlayOffset()

	for I = FirstButton, NumButtons do
		local Button = Buttons[I]

		Button.X, Button.Y = Offset.x + Button.X * XScale, Offset.y + Button.Y * YScale
		Button.W, Button.H = Button.W * XScale, Button.H * YScale
	end

	FirstButton = NumButtons + 1
end

--- Called once per frame before the overlays render
function Overlay.ResetButtons()
	NumButtons, FirstButton = 0, 1
	Frame = FrameNumber()
end

--- @return table? # The button at X, Y on screen
function Overlay.GetButtonAt(X, Y)
	if FrameNumber() - Frame > 1 then return end -- No longer drawn

	for I = 1, NumButtons do
		local Button = Buttons[I]
		local Inside = X >= Button.X and X <= Button.X + Button.W and Y >= Button.Y and Y <= Button.Y + Button.H

		if Inside and IsValid(Button.Target) then return Button end
	end
end

-- The context menu frees the cursor, and the overlay stays up while it moves off the entity
hook.Add("GUIMousePressed", "ACF_OverlayButtons", function(Code)
	if Code ~= MOUSE_LEFT then return end

	local Button = Overlay.GetButtonAt(gui.MousePos())

	if not Button then return end

	Button.OnClick(Button.Target, Button.First, Button.Second, Button.Third)

	surface.PlaySound("garrysmod/ui_click.wav")
end)
