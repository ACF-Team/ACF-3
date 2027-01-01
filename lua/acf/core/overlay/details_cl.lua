-- The simple overlay leaves out the rows an entity marked as details, see State:SetDetails. It is one setting for every
-- overlay, which the button on any overlay with details switches.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local SIMPLE_CVAR = CreateClientConVar("acf_overlay_simple", 1, true, false, "ACF Overlay; leaves out the stats that aren't needed to get a vehicle going.", 0, 1)

function Overlay.IsSimple()
	return SIMPLE_CVAR:GetBool()
end

function Overlay.ToggleDetails()
	SIMPLE_CVAR:SetBool(not Overlay.IsSimple())
end

--- Marks the slots that the viewer doesn't want to see as hidden
--- @param HiddenSlots table # Of the overlay being drawn, true by slot
function Overlay.HideDetails(State, HiddenSlots)
	local IsSimple = Overlay.IsSimple()
	local IsDetail = false

	for Idx, ElementSlot in State:IterateElementSlots() do
		if Overlay.GetElementType(ElementSlot.Type).IsDetailsMarker then
			IsDetail         = ElementSlot.Data[1]
			HiddenSlots[Idx] = true -- It draws nothing but would add padding
		elseif IsDetail and IsSimple then
			HiddenSlots[Idx] = true
		end
	end
end
