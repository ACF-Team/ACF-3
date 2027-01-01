-- Pages of overlay elements: a PageHeader splits the slots after it into pages,
-- PageBreak starts the next one and PageEnd closes them. The shown page is kept per target and
-- page header title on the client, so every viewer pages on their own with the header's arrows.
local Overlay = ACF.Overlay or {}
ACF.Overlay = Overlay

local HiddenSlots = {}

do -- MARK: Paging
	function Overlay.GetShownPage(Target, Title, Pages)
		local Shown = IsValid(Target) and Target.ACF_OverlayPages and Target.ACF_OverlayPages[Title] or 1

		return math.min(Shown, Pages)
	end

	--- Marks the slots of every page but the shown ones as hidden, returns the reused set of them
	function Overlay.BeginPages(State, Target)
		local Page, Shown

		for Idx, ElementSlot in State:IterateElementSlots() do
			local Marker = Overlay.GetElementType(ElementSlot.Type).PageMarker

			if Marker == "Header" then
				Page, Shown = 1, Overlay.GetShownPage(Target, ElementSlot.Data[1], ElementSlot.Data[2] or 1)
			elseif Marker == "Break" and Page then
				Page = Page + 1
			elseif Marker == "End" then
				Page = nil
			end

			-- The header shows on every page, the other markers draw nothing but would add padding
			HiddenSlots[Idx] = Marker ~= "Header" and (Marker ~= nil or (Page ~= nil and Page ~= Shown))
		end

		return HiddenSlots
	end
end

do -- MARK: Arrows
	local function TurnPage(Target, Title, Pages, Delta)
		local Shown = Overlay.GetShownPage(Target, Title, Pages)

		Target.ACF_OverlayPages = Target.ACF_OverlayPages or {}
		Target.ACF_OverlayPages[Title] = (Shown - 1 + Delta) % Pages + 1
	end

	--- Adds the click area of a page arrow button at X, Y on the slot being rendered, moving Delta pages
	function Overlay.AddPageArrow(Target, Title, Pages, Delta, X, Y, W, H)
		Overlay.AddButton(Target, X, Y, W, H, TurnPage, Title, Pages, Delta)
	end
end
