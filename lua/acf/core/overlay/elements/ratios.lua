local Overlay = ACF.Overlay

-- Elements that show ratios the way the viewer reads them. They are given legacy ones.

local function DefineText(Name, GetText)
    local ELEMENT = {}

    function ELEMENT.Render(_, Slot)
        Overlay.KeyValueRenderMode = 1
        Overlay.BasicKeyValueRender(Slot, nil, GetText(Slot))
    end

    function ELEMENT.PostRender(_, Slot)
        Overlay.KeyValueRenderMode = 1
        Overlay.BasicKeyValuePostRender(Slot, nil, GetText(Slot))
    end

    Overlay.DefineElementType(Name, ELEMENT)
end

-- Data is the label and the ratio
DefineText("Ratio", function(Slot)
    return ACF.NiceNumber(ACF.ConvertGearRatio(Slot.Data[2], ACF.UsesRealisticRatios()))
end)

-- From the lowest gear to the top one. Data is the label and both ratios
DefineText("RatioRange", function(Slot)
    local IsRealistic = ACF.UsesRealisticRatios()
    local Format      = IsRealistic and "%s:1" or "%s"
    local Low         = Format:format(ACF.ConvertGearRatio(Slot.Data[2], IsRealistic, IsRealistic and 1 or 4))
    local Top         = Format:format(ACF.ConvertGearRatio(Slot.Data[3], IsRealistic, IsRealistic and 2 or 4))

    if Slot.Data[2] == Slot.Data[3] then return Low end

    return ("%s in the lowest gear, %s in top gear"):format(Low, Top)
end)

do -- Which way that is, on a button that switches it. Data is the label
    local ELEMENT = {}

    local PADDING = 6
    local HELP    = "Click the ratio to switch between legacy and realistic, on all overlays and in the menu."

    local function GetText()
        return ACF.UsesRealisticRatios() and "Driver/Driven (Realistic)" or "Driven/Driver (Legacy)"
    end

    local function Switch()
        ACF.SetRealisticRatios(not ACF.UsesRealisticRatios())
    end

    function ELEMENT.Render(_, Slot)
        Overlay.KeyValueRenderMode = 1
        Overlay.BasicKeyValueRender(Slot, nil, GetText())

        local W, H = Overlay.GetSlotSize()

        Overlay.RenderInlineHelp(HELP, W, H)
    end

    function ELEMENT.PostRender(Target, Slot)
        local Text = GetText()
        local W, H = Overlay.GetTextSize(Overlay.VALUE_TEXT_FONT, Text)
        local X    = Overlay.GetKVValueX() - PADDING

        W = W + PADDING * 2

        Overlay.DrawRect(X, 0, W, H + 2, Overlay.COLOR_SECONDARY_COLOR)
        Overlay.DrawOutlinedRect(X, 0, W, H + 2, Overlay.COLOR_PRIMARY_COLOR, 1)
        Overlay.AddButton(Target, X, 0, W, H + 2, Switch)

        Overlay.KeyValueRenderMode = 1
        Overlay.BasicKeyValuePostRender(Slot, nil, Text)
    end

    Overlay.DefineElementType("RatioFormat", ELEMENT)
end
