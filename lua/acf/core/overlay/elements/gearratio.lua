local Overlay = ACF.Overlay
local ELEMENT = {}

local COG = Material("icon16/cog.png", "mips smooth")

-- A gear with turning cogs. Data is the label, the legacy ratio and any text to put after it. It shows the way the
-- viewer reads ratios
local function GetText(Slot)
    local Text = Slot.NumData >= 3 and Slot.Data[3] or ""

    return ACF.NiceNumber(ACF.ConvertGearRatio(Slot.Data[2], ACF.UsesRealisticRatios())) .. Text
end

function ELEMENT.Render(_, Slot)
    Overlay.KeyValueRenderMode = 1
    Overlay.BasicKeyValueRender(Slot, nil, GetText(Slot))
end

function ELEMENT.PostRender(_, Slot)
    local KEY_FONT   = Overlay.KeyValueRenderMode == 1 and Overlay.KEY_TEXT_FONT or Overlay.SUBKEY_TEXT_FONT
    Overlay.KeyValueRenderMode = 1
    Overlay.BasicKeyValuePostRender(Slot, nil, GetText(Slot))

    local XOffset = Overlay.GetTextSize(KEY_FONT, Slot.Data[1]) + 16

    local InTime  = ((RealTime() % 60) * 360) / 5
    local OutTime = InTime * Slot.Data[2]

    local Size = 16 * Overlay.GetScaleMult()
    Overlay.SetMaterial(COG)
    Overlay.DrawTexturedRectRotated(-XOffset - Size  - Size  + 2, 12 + 3, Size - 1, Size - 1, InTime, color_white)
    Overlay.DrawTexturedRectRotated(-XOffset - Size , 12 - 3, Size - 1, Size - 1, -OutTime, color_white)
end

Overlay.DefineElementType("GearRatio", ELEMENT)