local Overlay = ACF.Overlay
local ELEMENT = {}

-- Angle, and the airspeed it starts at in knots. Everyone sees it in their own unit
local function GetText(Slot)
	local Angle, Speed = Slot.Data[2], Slot.Data[3]

	if Speed <= 0 then return ("%s deg"):format(Angle) end

	local Unit = ACF.GetAirspeedUnit()

	return ("%s deg from %s %s"):format(Angle, math.Round(Speed * Unit.Scale), Unit.Name)
end

function ELEMENT.Render(_, Slot)
	Overlay.KeyValueRenderMode = 1
	Overlay.BasicKeyValueRender(Slot, nil, GetText(Slot))
end

function ELEMENT.PostRender(_, Slot)
	Overlay.KeyValueRenderMode = 1
	Overlay.BasicKeyValuePostRender(Slot, nil, GetText(Slot))
end

Overlay.DefineElementType("SweepStep", ELEMENT)
