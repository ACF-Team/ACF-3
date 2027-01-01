local Overlay = ACF.Overlay

-- A bar from standstill to a top speed, colored along its length by how hard the vehicle accelerates there,
-- with a handle the viewer drags to read off how long reaching a speed takes.
-- Data slots are as follows:
--   [1]: Label
--   [2]: Top speed, km/h
--   Then the seconds to reach each of the equal steps up to the top speed, math.huge for one never reached
local ELEMENT = {}

local FIRST_TIME    = 3 -- Slot of the first step's time
local GOOD_ACCEL    = 2 -- m/s^2, at and above which the bar is fully green
local KMH_TO_MS     = 1 / 3.6
local SHADES        = 16
local LABEL_GAP     = 5
local BAR_HEIGHT    = 14
local MIN_BAR_WIDTH = 320
local BAR_MARGIN    = 20 -- From each side of the overlay
local HANDLE_WIDTH  = 4
local HANDLE_REACH  = 3 -- Past the bar's top and bottom
local HELP          = "Drag along the bar to pick a speed."

local COLOR_BAD  = Color(255, 40, 30)
local COLOR_GOOD = Color(30, 255, 50)
local Shades     = {}

-- Red to green, kept as render calls hold on to their color until the overlay is drawn
local function GetShade(Share)
    local Index = math.Round(math.Clamp(Share, 0, 1) * SHADES)
    local Shade = Shades[Index]

    if not Shade then
        Shade = COLOR_BAD:Lerp(COLOR_GOOD, Index / SHADES)
        Shade:SetBrightness(1)
        Shades[Index] = Shade
    end

    return Shade
end

local function GetSteps(Slot)
    return Slot.NumData - FIRST_TIME + 1
end

-- Seconds to reach a share of the top speed, between the steps around it
local function GetTime(Slot, Share)
    local Steps = GetSteps(Slot)
    local At    = Share * Steps
    local Below = math.min(math.floor(At), Steps - 1)
    local Part  = At - Below
    local From  = Below > 0 and Slot.Data[FIRST_TIME + Below - 1] or 0
    local To    = Slot.Data[FIRST_TIME + Below]

    if Part == 0 then return From end
    if To == math.huge then return To end

    return From + (To - From) * Part
end

-- m/s^2 over a step that gains Gained m/s between Last and Time seconds
local function GetAccel(Gained, Last, Time)
    if Time == math.huge then return 0 end
    if Time <= Last then return GOOD_ACCEL end -- Too quick to tell apart

    return Gained / (Time - Last)
end

local function GetText(Slot, Share)
    local Label = Slot.Data[1]
    local Speed = math.Round(Slot.Data[2] * Share)
    local Time  = GetTime(Slot, Share)

    if Time == math.huge then return ("%s: %d km/h is not reached"):format(Label, Speed) end

    return ("%s: 0 to %d km/h in %.1f s"):format(Label, Speed, Time)
end

-- The text above the bar, the bar's top and height, and the height of all of it
local function GetLayout(Target, Slot)
    local Text     = GetText(Slot, Overlay.GetSliderShare(Target, Slot.Data[1]))
    local _, TextH = Overlay.GetTextSize(Overlay.KEY_TEXT_FONT, Text)
    local BarY     = TextH + LABEL_GAP
    local BarH     = math.Round(BAR_HEIGHT * Overlay.GetScaleMult())

    return Text, BarY, BarH, BarY + BarH + HANDLE_REACH
end

function ELEMENT.Render(Target, Slot)
    local Text, _, _, Height = GetLayout(Target, Slot)
    local TextW              = Overlay.GetTextSize(Overlay.KEY_TEXT_FONT, Text)
    local BarW               = MIN_BAR_WIDTH * Overlay.GetScaleMult()

    Overlay.AppendSlotSize(math.max(TextW, BarW), Height)

    if Overlay.RenderInlineHelp then Overlay.RenderInlineHelp(HELP, BarW, Height) end
end

function ELEMENT.PostRender(Target, Slot)
    local TotalW           = Overlay.GetOverlaySize()
    local Label            = Slot.Data[1]
    local Text, BarY, BarH = GetLayout(Target, Slot)
    local W                = TotalW - BAR_MARGIN * 2
    local X                = -W * 0.5
    local Steps            = GetSteps(Slot)
    local StepW            = W / Steps
    local Gained           = Slot.Data[2] * KMH_TO_MS / Steps
    local HandleX          = X + W * Overlay.GetSliderShare(Target, Label) - HANDLE_WIDTH * 0.5
    local HandleY, HandleH = BarY - HANDLE_REACH, BarH + HANDLE_REACH * 2
    local Last             = 0

    Overlay.SimpleText(Text, Overlay.KEY_TEXT_FONT, 0, 0, Overlay.COLOR_TEXT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

    for Step = 1, Steps do
        local Time = Slot.Data[FIRST_TIME + Step - 1]

        Overlay.DrawRect(X + (Step - 1) * StepW, BarY, StepW, BarH, GetShade(GetAccel(Gained, Last, Time) / GOOD_ACCEL))

        Last = Time
    end

    Overlay.DrawOutlinedRect(X, BarY, W, BarH, Overlay.COLOR_SECONDARY_COLOR, 2)
    Overlay.DrawRect(HandleX - 1, HandleY - 1, HANDLE_WIDTH + 2, HandleH + 2, Overlay.COLOR_TEXT_DARK)
    Overlay.DrawRect(HandleX, HandleY, HANDLE_WIDTH, HandleH, Overlay.COLOR_TEXT)
    Overlay.AddSlider(Target, Label, X, 0, W, HandleY + HandleH) -- With the text above, as the bar alone is easy to miss
end

Overlay.DefineElementType("SpeedSlider", ELEMENT)
