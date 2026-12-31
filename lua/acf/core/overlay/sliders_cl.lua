-- Sliders on overlay elements: the share of its length a slider is set to is kept per target and label on
-- the client, so every viewer reads off their own.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local Sliders     = {} -- Drag areas of this frame's sliders, in screen space once their overlay is placed
local NumSliders  = 0
local FirstSlider = 1 -- First slider of the overlay being drawn
local Frame       = 0 -- Frame they were last cleared for a new layout
local DragTarget, DragLabel

do -- MARK: Shares
	--- Share of its length a slider is set to, 0 to 1. Starts at 1, its end.
	function Overlay.GetSliderShare(Target, Label)
		return IsValid(Target) and Target.ACF_OverlaySliders and Target.ACF_OverlaySliders[Label] or 1
	end

	--- @param Share number? # Nothing puts it back at its start
	function Overlay.SetSliderShare(Target, Label, Share)
		Target.ACF_OverlaySliders        = Target.ACF_OverlaySliders or {}
		Target.ACF_OverlaySliders[Label] = Share
	end
end

do -- MARK: Dragging
	local function Add(Target, Label, X, Y, W, H)
		NumSliders = NumSliders + 1

		local Slider = Sliders[NumSliders] or {}
		Sliders[NumSliders] = Slider

		Slider.Target, Slider.Label            = Target, Label
		Slider.X, Slider.Y, Slider.W, Slider.H = X, Y, W, H
	end

	--- Adds the drag area of a slider at X, Y on the slot being rendered
	function Overlay.AddSlider(Target, Label, X, Y, W, H)
		if not IsValid(Target) then return end -- Previews draw overlays of no entity

		Add(Target, Label, X, Y + Overlay.GetSlotY(), W, H)
	end

	--- The same for one drawn by itself, X and Y are where it is on screen. Call it from ACF_OnDrawOverlays.
	function Overlay.AddScreenSlider(Target, Label, X, Y, W, H)
		Add(Target, Label, X, Y, W, H)

		FirstSlider = NumSliders + 1 -- Already placed
	end

	--- Moves the sliders of the overlay just laid out to where it is drawn on screen
	function Overlay.PlaceSliders(XScale, YScale)
		local Offset = Overlay.GetOverlayOffset()

		for I = FirstSlider, NumSliders do
			local Slider = Sliders[I]

			Slider.X, Slider.Y = Offset.x + Slider.X * XScale, Offset.y + Slider.Y * YScale
			Slider.W, Slider.H = Slider.W * XScale, Slider.H * YScale
		end

		FirstSlider = NumSliders + 1
	end

	-- Nothing clears them once the HUD stops drawing, and clicks must not land on what is no longer shown
	local function IsShown()
		return FrameNumber() - Frame <= 1
	end

	local function SliderAt(X, Y)
		if not IsShown() then return end

		for I = 1, NumSliders do
			local Slider = Sliders[I]
			local Inside = X >= Slider.X and X <= Slider.X + Slider.W and Y >= Slider.Y and Y <= Slider.Y + Slider.H

			if Inside and IsValid(Slider.Target) then return Slider end
		end
	end

	local function SliderOf(Target, Label)
		for I = 1, NumSliders do
			local Slider = Sliders[I]

			if Slider.Target == Target and Slider.Label == Label then return Slider end
		end
	end

	local function Follow(Slider)
		local Target = Slider.Target

		Target.ACF_OverlaySliders = Target.ACF_OverlaySliders or {}
		Target.ACF_OverlaySliders[Slider.Label] = math.Clamp((gui.MouseX() - Slider.X) / Slider.W, 0, 1)
	end

	--- Called once per frame before the overlays render, while last frame's sliders are still where they were
	--- drawn: the one being dragged follows the cursor, also off its bar
	function Overlay.UpdateSliders()
		if DragTarget then
			local Held   = input.IsMouseDown(MOUSE_LEFT) and vgui.CursorVisible()
			local Slider = Held and IsValid(DragTarget) and SliderOf(DragTarget, DragLabel)

			if Slider then Follow(Slider) else DragTarget = nil end
		end

		NumSliders, FirstSlider = 0, 1
		Frame = FrameNumber()
	end

	-- The context menu frees the cursor, and the overlay stays up while it moves off the entity
	hook.Add("GUIMousePressed", "ACF_OverlaySliders", function(Code)
		if Code ~= MOUSE_LEFT then return end

		local Slider = SliderAt(gui.MousePos())

		if not Slider then return end

		DragTarget, DragLabel = Slider.Target, Slider.Label

		Follow(Slider)
	end)
end
