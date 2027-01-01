local Overlay = ACF.Overlay

-- Whether the slots after it are details. Written by State:SetDetails
Overlay.DefineElementType("Details", { IsDetailsMarker = true })

-- The button that shows or hides the details of every overlay. State:End adds it to those that have some.
do
    local ELEMENT = {}

    local PADDING_W = 24
    local PADDING_H = 6
    local HELP      = "Click to show every stat, on all overlays."

    function ELEMENT.Render(Target, _)
        local IsSimple     = Overlay.IsSimple()
        local Font         = Overlay.BOLD_TEXT_FONT
        local Text         = IsSimple and "Show More" or "Show Less"
        local TextW, TextH = Overlay.GetTextSize(Font, Text)
        local W, H         = TextW + PADDING_W, TextH + PADDING_H
        local X            = -W * 0.5

        Overlay.DrawRect(X, 0, W, H, Overlay.COLOR_SECONDARY_COLOR)
        Overlay.DrawOutlinedRect(X, 0, W, H, Overlay.COLOR_PRIMARY_COLOR, 1)
        Overlay.SimpleText(Text, Font, 0, PADDING_H * 0.5, Overlay.COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        Overlay.AddButton(Target, X, 0, W, H, Overlay.ToggleDetails)
        Overlay.AppendSlotSize(W, H)

        if IsSimple then Overlay.RenderInlineHelp(HELP, W, H) end
    end

    Overlay.DefineElementType("DetailsToggle", ELEMENT)
end
