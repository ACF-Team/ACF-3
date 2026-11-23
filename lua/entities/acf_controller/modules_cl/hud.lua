local ScrW = ScrW
local ScrH = ScrH
local SetDrawColor = surface.SetDrawColor
local DrawRect = surface.DrawRect
local DrawText = draw.DrawText
local SimpleText = draw.SimpleText
local DrawLine = surface.DrawLine
local DrawOutlinedRect = surface.DrawOutlinedRect
local DrawCircle = surface.DrawCircle

local Classes      = ACF.Classes

local TraceLine = util.TraceLine
local CurTime = CurTime

local MAX_RADAR_TARGET_SCREEN_DIST = 200 -- Screen pixels, targets past this can't be selected, so moving off them disengages the lock

local NUM_WEAPONS = ENT.NUM_WEAPONS

-- Shared by the HUD readouts (reload rings, ammo text) and the ammo type selector below
local WeaponNWPrefixes = {"AHS_Primary", "AHS_Secondary", "AHS_Tertiary"}

return function(State)
    -- Hardest hitting ammo first, name breaks ties so the order stays stable
    local function SortByPenetration(A, B)
        if A.MaxPen == B.MaxPen then return A.Name < B.Name end
        return A.MaxPen > B.MaxPen
    end

    -- Receive ammo count info from server
    net.Receive("ACF_Controller_Ammo", function()
        local Ent = net.ReadEntity()
        local WeaponSlot = net.ReadUInt(2)
        local AmmoName = net.ReadString()
        local RoundID = net.ReadString()
        local MaxPen = net.ReadUInt(16)
        local AmmoCount = net.ReadUInt(16)

        if not IsValid(Ent) then return end

        Ent.AmmoByWeaponAndName = Ent.AmmoByWeaponAndName or {}
        Ent.AmmoSortedByWeapon = Ent.AmmoSortedByWeapon or {}
        local ByName = Ent.AmmoByWeaponAndName[WeaponSlot] or {}
        Ent.AmmoByWeaponAndName[WeaponSlot] = ByName

        local Ammo = ByName[AmmoName]
        if not Ammo then
            local IconName = Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", RoundID).SpawnIcon -- Something bad has happened if this doesn't work
            Ammo = {Name = AmmoName, RoundID = RoundID, MaxPen = MaxPen, Material = Material(IconName), Count = 0}
            ByName[AmmoName] = Ammo

            local Sorted = Ent.AmmoSortedByWeapon[WeaponSlot] or {}
            table.insert(Sorted, Ammo)
            table.sort(Sorted, SortByPenetration)
            Ent.AmmoSortedByWeapon[WeaponSlot] = Sorted
        end
        Ammo.Count = AmmoCount
    end)

    net.Receive("ACF_Controller_Receivers", function()
        local Ent = net.ReadEntity()
        local Receiver = net.ReadEntity()
        local Direction = net.ReadVector()
        if not IsValid(Ent) then return end

        Ent.ReceiverData = Ent.ReceiverData or {}
        Ent.ReceiverData[Receiver] = {Direction, CurTime()}
    end)

    State.SelectedTargetID = nil
    State.CurrentTargetID = nil
    net.Receive("ACF_Controller_Radar", function()
        local Ent = net.ReadEntity()
        local Count = net.ReadUInt(4)

        local RadarData = {}
        for _ = 1, Count do
            local ID = net.ReadUInt(16)
            local Name = net.ReadString()
            local Pos = net.ReadVector()
            RadarData[ID] = {Pos, Name}
        end
        local TargetVelocity = net.ReadVector()

        if not IsValid(Ent) then return end
        Ent.RadarData = RadarData
        Ent.TargetVelocity = TargetVelocity
    end)

    local function SelectAmmo(WeaponSlot, Index)
        if State.MyController:GetDisableAmmoSelect() then return end
        local Sorted = State.MyController.AmmoSortedByWeapon
        local NewAmmo = Sorted and Sorted[WeaponSlot] and Sorted[WeaponSlot][Index] or nil
        if not NewAmmo then return end

        State.MyController.SelectedAmmoNameByWeapon = State.MyController.SelectedAmmoNameByWeapon or {}
        local ForceSwitch = State.MyController.SelectedAmmoNameByWeapon[WeaponSlot] == NewAmmo.Name
        net.Start("ACF_Controller_Ammo")
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteUInt(WeaponSlot, 2)
        net.WriteString(NewAmmo.Name)
        net.WriteBool(ForceSwitch)
        net.SendToServer()
        State.MyController.SelectedAmmoNameByWeapon[WeaponSlot] = NewAmmo.Name
    end

    local function SelectRadarTarget()
        State.SelectedTargetID = State.CurrentTargetID
        net.Start("ACF_Controller_Radar")
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteUInt(State.SelectedTargetID or 0, 16)
        net.SendToServer()
    end

    local function OnButtonDown(Button)
        if not IsValid(State.MyController) then return end

        -- Keys 1-9 are handed out across each weapon's ammo types in slot order. KEY_1 = 2
        local AllSorted = State.MyController.AmmoSortedByWeapon
        local KeyIndex = 0
        for WeaponSlot = 1, NUM_WEAPONS do
            local Sorted = AllSorted and AllSorted[WeaponSlot]
            for i = 1, #(Sorted or {}) do
                KeyIndex = KeyIndex + 1
                if Button == KeyIndex + 1 then SelectAmmo(WeaponSlot, i) end
            end
        end
    end

    -- Relayed by modules_sh/binds_sh.lua, which owns the driver's button input in both realms
    hook.Add("ACF_ControllerButton", "ACFControllerAmmoKeys", function(Button, Down)
        if Down then OnButtonDown(Button) end
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerUnflip", function(ActionID, Down)
        if ActionID ~= "Unflip" or not Down then return end
        if not IsValid(State.MyController) then return end
        net.Start("ACF_Controller_Unflip")
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.SendToServer()
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerRadarToggle", function(ActionID, Down)
        if ActionID ~= "ToggleRadar" or not Down then return end
        if not IsValid(State.MyController) then return end
        net.Start("ACF_Controller_ToggleRadar")
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.SendToServer()
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerRadarLock", function(ActionID, Down)
        if ActionID ~= "RadarLock" or not Down then return end
        if not IsValid(State.MyController) then return end
        SelectRadarTarget()
    end)

    local rangerTrace = {}
    local ranger = function(start, dir, length, filter, mask)
        rangerTrace.start = start
        rangerTrace.endpos = start + dir * length
        rangerTrace.mask = mask or MASK_SOLID
        rangerTrace.filter = filter
        local Tr = TraceLine(rangerTrace)
        return Tr.HitPos or vector_origin
    end

    -- Don't want fonts to change too often, so cache them and only change every 0.5 seconds
    local StoredFonts = {}
    local LastFontTimestamp = CurTime()
    local LastCreatedFont
    local function GetFont(Scale)
        local RoundScale = math.Round(Scale, 2)
        if StoredFonts[RoundScale] then
            return StoredFonts[RoundScale]
        elseif CurTime() - LastFontTimestamp > 0.5 then
            local FontName = "ACFHUDFONT" .. tostring(RoundScale)
            surface.CreateFont(FontName, {
                font = "Arial", extended = false, size = 13 * RoundScale, weight = 500, blursize = 0, scanlines = 0, antialias = true, underline = false,
                italic = false, strikeout = false, symbol = false, rotary = false, shadow = false, additive = false, outline = false,
            })
            StoredFonts[RoundScale] = FontName
            LastFontTimestamp = CurTime()
            LastCreatedFont = FontName
            return FontName
        else
            return LastCreatedFont
        end
    end

    local CrewMaterial = Material("materials/icon16/status_online.png")
    local ComputerMaterial = Material("materials/icon16/computer.png")
    local ComputerCalculateMaterial = Material("materials/icon16/computer_key.png")
    local ComputerSuccessMaterial = Material("materials/icon16/computer_go.png")
    local ComputerErrorMaterial = Material("materials/icon16/computer_error.png")
    local SmokeMaterial = Material("acf/icons/shell_smoke.png")

    local ColorReady = Color(0, 200, 0, 255)
    local ColorReadyBright = Color(0, 255, 0, 255)
    local ColorNotReady = Color(200, 0, 0, 255)
    local ColorReadyDull = Color(0, 255, 0, 100)
    local ColorNotReadyDull = Color(255, 0, 0, 100)

    local function DrawProgressRing(fidelity, x, y, r, percent, ready)
        local step = (360 / fidelity)
        local cutoff = math.ceil(percent * fidelity)
        for i = 1, fidelity do
            local curang = -((i-1) * step + step / 2) - 180
            local a1 = math.rad(curang - step / 2)
            local a2 = math.rad(curang + step / 2)
            surface.SetDrawColor(ready and ColorReadyBright or i > cutoff and ColorNotReady or ColorReady)
            surface.DrawLine(x + r * math.sin(a1), y + r * math.cos(a1), x + r * math.sin(a2), y + r * math.cos(a2))
        end
    end

    local function DrawReload(Entity, Ready, Radius, Percent)
        if IsValid(Entity) then
            local HitPos = ranger( Entity:GetPos(), Entity:GetForward(), 99999, State.MyFilter )
            local sp = HitPos:ToScreen()
            SetDrawColor( Ready and ColorReady or ColorNotReady )
            DrawProgressRing(30, sp.x, sp.y, Radius, Percent, Ready)
        end
    end

    local function DrawPictograph(mat, text, font, x, y, scale, col_fg, col_bg, col_sh, subtext)
        surface.SetDrawColor(col_sh)
        surface.DrawRect(x, y, 40 * scale, 40 * scale)
        surface.SetDrawColor(col_bg)
        surface.DrawOutlinedRect(x, y, 40 * scale, 40 * scale)
        surface.SetDrawColor(col_fg)
        surface.SetMaterial(mat)
        surface.DrawTexturedRect(x + 4 * scale, y + 4 * scale, 32 * scale, 32 * scale)
        DrawText(text, font, x + 4 * scale, y + 4 * scale, col_bg, TEXT_ALIGN_LEFT)
        if subtext then SimpleText(subtext, font, x + 36 * scale, y + 38 * scale, col_bg, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM) end
    end

    local FlightWarnings = { "STALL", "OVERLOAD" }
    local GearStates = { [0] = "UP", [1] = "MOVING", [2] = "DOWN" }

    -- The aircraft we're flying, nil when not
    local function Flying(Controller)
        if not Controller:GetNWBool("AHS_Flight", false) then return end

        local Pod  = LocalPlayer():GetVehicle()
        local Base = IsValid(Pod) and Pod:GetParent()

        return IsValid(Base) and Base or nil
    end

    -- Where it's really going, from how far it moved since last frame. The client has no physics for it to ask
    -- Smoothed over about a tenth of a second, or it shakes with the frame times
    local function FlightPath(Aircraft)
        local Pos, Now = Aircraft:GetPos(), RealTime()
        local Last = State.FlightPathLast

        State.FlightPathLast = { Aircraft, Pos, Now }

        if not Last or Last[1] ~= Aircraft then State.FlightPathVel = nil return end

        local Dt = Now - Last[3]
        if Dt <= 0 then return State.FlightPathVel end

        local Vel = (Pos - Last[2]) / Dt
        local Old = State.FlightPathVel

        State.FlightPathVel = Old and LerpVector(math.min(Dt * 10, 1), Old, Vel) or Vel

        return State.FlightPathVel
    end

    -- HUD RELATED
    local white = Color(255, 255, 255, 255)
    local dimmed = Color(150, 150, 150, 255)
    local shade = Color(0, 0, 0, 200)

    local CachedHUDMaterialPath
    local CachedHUDMaterial
    local function GetHUDMaterial(Path)
        if Path ~= CachedHUDMaterialPath then
            CachedHUDMaterialPath = Path
            CachedHUDMaterial = Material(Path)
        end
        return CachedHUDMaterial
    end

    -- Mostly for personal use to make my life easier
    local function DrawCenterRect(x, y, width, height, scale)
        DrawRect(x - width / 2 * scale, y - height / 2 * scale, width * scale, height * scale)
    end

    hook.Add( "HUDPaintBackground", "ACFAddonControllerHUD", function()
        if not IsValid(State.MyController) then return end

        -- Determine screen params
        local resx, resy = ScrW(), ScrH()
        local x, y = resx / 2, resy / 2
        local thick = 1

        -- Rescale if needed
        local Scale = State.MyController:GetHUDScale()
        resx, resy, thick = resx * Scale, resy * Scale, thick

        local ColData = State.MyController:GetHUDColor() or Vector(255, 255, 255) -- See shared.lua
        local Col = Color(ColData.x * 255, ColData.y * 255, ColData.z * 255, 255)
        SetDrawColor( Col )

        if State.MyController:GetDisableAIOHUD() then return end -- Disable hud if not enabled

        -- If a HUD material is set, draw it as an overlay and skip building the rest of the HUD
        local HUDMaterialPath = State.MyController:GetHUDMaterial()
        if HUDMaterialPath ~= "" then
            local Mat = GetHUDMaterial(HUDMaterialPath)
            local w, h = Mat:Width() * Scale, Mat:Height() * Scale
            surface.SetMaterial(Mat)
            surface.SetDrawColor(Col)
            surface.DrawTexturedRect(x - w / 2, y - h / 2, w, h)
            return
        end

        local Font = GetFont(Scale)

        -- Flying, the crosshair sits where the nose and its guns point. The middle of the screen is where the instructor flies to
        local Aircraft = Flying(State.MyController)
        local cx, cy = x, y
        local PathVel, AoA

        if Aircraft then
            local Nose = (Aircraft:GetPos() + Aircraft:GetForward() * 50000):ToScreen()
            cx, cy = Nose.visible and Nose.x or nil, Nose.y

            -- Below walking pace there's no path worth showing
            PathVel = FlightPath(Aircraft)
            if PathVel and PathVel:LengthSqr() < 200 * 200 then PathVel = nil end

            if PathVel then
                local Local = Aircraft:WorldToLocal(Aircraft:GetPos() + PathVel)
                AoA = math.deg(math.atan2(-Local.z, Local.x))
            end
        end

        -- HUD 1
        local HudType = State.MyController:GetHUDType()
        if HudType == 0 then
            if cx then
                DrawRect( cx - 20 * Scale, cy - thick / 2, 40 * Scale, thick )
                DrawRect( cx - thick / 2, cy - 20 * Scale, thick, 40 * Scale )
            end

            local AmmoType, AmmoCount = State.MyController:GetNWString("AHS_Primary_AT", ""), State.MyController:GetNWInt("AHS_Primary_SL", 0)
            DrawText(AmmoType .. " | " .. AmmoCount, Font, x - 10 * Scale, y + 50 * Scale, Col, TEXT_ALIGN_RIGHT)
            local TimeLeft = math.Round(State.MyController:GetNWFloat("AHS_Primary_NF", 0) - CurTime(), 2)
            DrawText(TimeLeft > 0 and TimeLeft or "0.00", Font, x + 10 * Scale, y + 50 * Scale, Col, TEXT_ALIGN_LEFT)

            local SecondaryAmmoType = State.MyController:GetNWString("AHS_Secondary_AT", "")
            local SecondaryAmmoCount = State.MyController:GetNWInt("AHS_Secondary_SL", 0)
            DrawText(SecondaryAmmoType .. " | " .. SecondaryAmmoCount, Font, x - 10 * Scale, y + 70 * Scale, Col, TEXT_ALIGN_RIGHT)
            local SecondaryTimeLeft = math.Round(State.MyController:GetNWFloat("AHS_Secondary_NF", 0) - CurTime(), 2)
            DrawText(SecondaryTimeLeft > 0 and SecondaryTimeLeft or "0.00", Font, x + 10 * Scale, y + 70 * Scale, Col, TEXT_ALIGN_LEFT)

            local TertiaryAmmoType = State.MyController:GetNWString("AHS_Tertiary_AT", "")
            local TertiaryAmmoCount = State.MyController:GetNWInt("AHS_Tertiary_SL", 0)
            DrawText(TertiaryAmmoType .. " | " .. TertiaryAmmoCount, Font, x - 10 * Scale, y + 90 * Scale, Col, TEXT_ALIGN_RIGHT)
            local TertiaryTimeLeft = math.Round(State.MyController:GetNWFloat("AHS_Tertiary_NF", 0) - CurTime(), 2)
            DrawText(TertiaryTimeLeft > 0 and TertiaryTimeLeft or "0.00", Font, x + 10 * Scale, y + 90 * Scale, Col, TEXT_ALIGN_LEFT)

            for Index, Prefix in pairs(WeaponNWPrefixes) do
                local Ready = State.MyController:GetNWBool(Prefix .. "_RD", false)
                local TimeLeft = Ready and 0 or math.max(math.Round(State.MyController:GetNWFloat(Prefix .. "_NF", 0) - CurTime(), 2), 0)
                local Progress = 1 - (TimeLeft / State.MyController:GetNWFloat(Prefix .. "_RT", 0))

                DrawReload(State.MyController:GetNWEntity( Prefix, nil ), Ready, 10 * Scale / Index, Progress)
            end
        elseif HudType == 1 or HudType == 2 then
            -- Crosshair, none while the nose is off screen
            if cx and HudType == 1 then
                DrawRect( cx - 120 * Scale, cy - thick / 2, 240 * Scale, thick )
                DrawRect( cx - thick / 2, cy - 60 * Scale, thick, 120 * Scale )

                DrawRect( cx - 170 * Scale, cy - thick / 2, 40 * Scale, thick )
                DrawRect( cx + 130 * Scale, cy - thick / 2, 40 * Scale, thick )

                DrawRect( cx - thick / 2, cy - 110 * Scale, thick, 40 * Scale )
                DrawRect( cx - thick / 2, cy + 70 * Scale, thick, 40 * Scale )
            elseif cx and HudType == 2 then
                -- length 10, plus, offset 2 from center
                DrawCenterRect(cx + 7, cy, 10, thick, Scale)
                DrawCenterRect(cx - 7, cy, 10, thick, Scale)
                DrawCenterRect(cx, cy + 7, thick, 10, Scale)
                DrawCenterRect(cx, cy - 7, thick, 10, Scale)

                -- length 40, plus, offset 52 from center
                DrawCenterRect(cx + 52, cy, 40, thick, Scale)
                DrawCenterRect(cx - 52, cy, 40, thick, Scale)
                DrawCenterRect(cx, cy + 52, thick, 40, Scale)
                DrawCenterRect(cx, cy - 52, thick, 40, Scale)

                -- length 80, horizontal bars, vertical 32 horizontal 72
                DrawCenterRect(cx + 72, cy + 32, 80, thick, Scale)
                DrawCenterRect(cx + 72, cy - 32, 80, thick, Scale)
                DrawCenterRect(cx - 72, cy + 32, 80, thick, Scale)
                DrawCenterRect(cx - 72, cy - 32, 80, thick, Scale)

                -- length 40, vertical bars, horizontal 112
                DrawCenterRect(cx, cy + 112, thick, 40, Scale)
                DrawCenterRect(cx, cy - 112, thick, 40, Scale)

                -- length 80, horizontal bars, horizontal 192
                DrawCenterRect(cx + 192, cy, 80, thick, Scale)
                DrawCenterRect(cx - 192, cy, 80, thick, Scale)

                -- length thick, square, horizontal 112
                DrawCenterRect(cx + 112, cy, 2, 2, Scale)
                DrawCenterRect(cx - 112, cy, 2, 2, Scale)
            end

            -- View border
            DrawRect( x - 400 * Scale, y - 200 * Scale, thick * 2, 60 * Scale)
            DrawRect( x - 400 * Scale, y + 140 * Scale, thick * 2, 60 * Scale)
            DrawRect( x + 400 * Scale, y - 200 * Scale, thick * 2, 60 * Scale)
            DrawRect( x + 400 * Scale, y + 140 * Scale, thick * 2, 60 * Scale)

            DrawRect( x - 400 * Scale, y - 200 * Scale, 60 * Scale, thick * 2)
            DrawRect( x - 400 * Scale, y + 200 * Scale, 60 * Scale, thick * 2)
            DrawRect( x + 340 * Scale, y - 200 * Scale, 60 * Scale, thick * 2)
            DrawRect( x + 340 * Scale, y + 200 * Scale, 60 * Scale, thick * 2)

            -- Aircraft have more readouts, the gear one only with gear
            local HasGear = Aircraft and GearStates[State.MyController:GetNWInt("AHS_LandingGear", -1)] ~= nil
            local Rows = Aircraft and (HasGear and 8 or 7) or 4

            surface.SetDrawColor(0, 0, 0, 200)
            surface.DrawRect(x - 400 * Scale, y + 205 * Scale, 90 * Scale, 90 * Scale)
            surface.DrawRect(x + 300 * Scale, y + 205 * Scale, 100 * Scale, (10 + Rows * 20) * Scale)
            surface.SetDrawColor(Col)
            surface.DrawOutlinedRect(x - 399 * Scale, y + 206 * Scale, 88 * Scale, 88 * Scale)
            surface.DrawOutlinedRect(x + 301 * Scale, y + 206 * Scale, 98 * Scale, (8 + Rows * 20) * Scale)

            -- Ammo type | Ammo count | Time left
            SetDrawColor( Col )

            -- Reload rings at the crosshair. The ammo readout itself lives in the tiles along the top
            for Index, Prefix in pairs(WeaponNWPrefixes) do
                local Ready = State.MyController:GetNWBool(Prefix .. "_RD", false)
                local TimeLeft = Ready and 0 or math.max(math.Round(State.MyController:GetNWFloat(Prefix .. "_NF", 0) - CurTime(), 2), 0)
                local Progress = 1 - (TimeLeft / State.MyController:GetNWFloat(Prefix .. "_RT", 0))
                DrawReload(State.MyController:GetNWEntity( Prefix, nil ), Ready, 10 * Scale / Index, Progress)
            end

            -- Top down compass in the bottom left panel, north is up. The hull follows the baseplate, the turret and barrel follow the view
            local PanelX, PanelY, PanelW, PanelH = x - 399 * Scale, y + 206 * Scale, 88 * Scale, 88 * Scale
            local CenterX, CenterY = PanelX + PanelW / 2, PanelY + PanelH / 2
            local Baseplate = State.MyController:GetNWEntity("AHS_Baseplate", nil)
            -- Heading from each forward vector flattened onto the ground, so pitch and roll can't skew it (world yaw 90 is north)
            local function HeadingOf(Forward) return math.atan2(Forward.y, Forward.x) end
            local Gun = State.MyController:GetNWEntity("AHS_Primary", nil)
            local HullYaw = HeadingOf((IsValid(Baseplate) and Baseplate or State.MyController):GetForward())
            local TurretYaw = HeadingOf(IsValid(Gun) and Gun:GetForward() or LocalPlayer():EyeAngles():Forward())

            SetDrawColor(Col)
            DrawText("N", Font, CenterX, PanelY + 1 * Scale, Col, TEXT_ALIGN_CENTER)
            DrawText("S", Font, CenterX, PanelY + PanelH - 15 * Scale, Col, TEXT_ALIGN_CENTER)
            DrawText("W", Font, PanelX + 5 * Scale, CenterY - 7 * Scale, Col, TEXT_ALIGN_LEFT)
            DrawText("E", Font, PanelX + PanelW - 5 * Scale, CenterY - 7 * Scale, Col, TEXT_ALIGN_RIGHT)

            -- Points are (forward, right) offsets from the center, rotated so world yaw 0 (east) points right on screen
            local function Poly(Yaw, Points)
                local Cos, Sin = math.cos(Yaw), math.sin(Yaw)
                local Last
                for i = 1, #Points + 1 do
                    local P = Points[i > #Points and 1 or i]
                    local PX = CenterX + (Cos * P[1] + Sin * P[2]) * Scale
                    local PY = CenterY + (-Sin * P[1] + Cos * P[2]) * Scale
                    if Last then DrawLine(Last[1], Last[2], PX, PY) end
                    Last = {PX, PY}
                end
            end

            Poly(HullYaw, {{-16, -11}, {-16, 11}, {16, 11}, {16, -11}}) -- Hull
            Poly(HullYaw, {{-16, -11}, {-16, -7}, {16, -7}, {16, -11}}) -- Tracks
            Poly(HullYaw, {{-16, 11}, {-16, 7}, {16, 7}, {16, 11}})
            Poly(HullYaw, {{13, -7}, {13, 7}}) -- Double up the front edge
            for Side = -6, 6, 0.75 do Poly(HullYaw, {{9, Side}, {15, 0}}) end -- Filled arrow pointing at the front
            Poly(TurretYaw, {{-6, -5}, {-6, 5}, {6, 5}, {6, -5}}) -- Turret
            Poly(TurretYaw, {{6, 0}, {26, 0}}) -- Barrel

            -- Speed, Gear, Fuel, Crew
            local unit = State.MyController:GetSpeedUnit() == 0 and " KPH" or " MPH"
            local FuelRow = 270

            if Aircraft then
                DrawText("SPD: " .. State.MyController:GetNWInt("AHS_IAS") .. unit, Font, x + 310 * Scale, y + 210 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText("ALT: " .. State.MyController:GetNWInt("AHS_Alt") .. " m", Font, x + 310 * Scale, y + 230 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText(("VS: %+.1f m/s"):format(State.MyController:GetNWFloat("AHS_VS")), Font, x + 310 * Scale, y + 250 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText("THR: " .. State.MyController:GetNWInt("AHS_Throttle") .. "%", Font, x + 310 * Scale, y + 270 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText(("G: %.1f"):format(State.MyController:GetNWFloat("AHS_G")), Font, x + 310 * Scale, y + 290 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText(AoA and ("AOA: %.1f°"):format(AoA) or "AOA: -", Font, x + 310 * Scale, y + 310 * Scale, Col, TEXT_ALIGN_LEFT)
                FuelRow = 330

                local Gear = GearStates[State.MyController:GetNWInt("AHS_LandingGear", -1)]
                if Gear then
                    DrawText("GEAR: " .. Gear, Font, x + 310 * Scale, y + 330 * Scale, Col, TEXT_ALIGN_LEFT)
                    FuelRow = 350
                end
            else
                DrawText("SPD: " .. State.MyController:GetNWFloat("AHS_Speed") .. unit, Font, x + 310 * Scale, y + 210 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText("Gear: " .. State.MyController:GetNWFloat("AHS_Gear"), Font, x + 310 * Scale, y + 230 * Scale, Col, TEXT_ALIGN_LEFT)
                DrawText("RPM: " .. State.MyController:GetNWFloat("AHS_RPM"), Font, x + 310 * Scale, y + 250 * Scale, Col, TEXT_ALIGN_LEFT)
            end

            local unit = State.MyController:GetFuelUnit() == 0 and " L" or " G"
            local Fuel = State.MyController:GetNWFloat("AHS_Fuel")
            local FuelCap = State.MyController:GetNWFloat("AHS_FuelCap")
            DrawText("Fuel: " .. Fuel .. " / " .. FuelCap .. unit, Font, x + 310 * Scale, y + FuelRow * Scale, Col, TEXT_ALIGN_LEFT)

            -- Ballistic Computer, Smoke Launchers, Crew
            local ax, ay = x + 268 * Scale, y - 246 * Scale
            local BallCompStatus = State.MyController:GetNWInt("AHS_TurretComp_Status", 0)
            local BallCompMaterial = BallCompStatus == 1 and ComputerCalculateMaterial or BallCompStatus == 2 and ComputerSuccessMaterial or BallCompStatus == 3 and ComputerErrorMaterial or ComputerMaterial
            DrawPictograph(BallCompMaterial, "", Font, ax, ay, Scale, white, Col, shade)

            local ax, ay = x + 314 * Scale, y - 246 * Scale
            DrawPictograph(SmokeMaterial, State.MyController:GetNWInt("AHS_Smoke_SL"), Font, ax, ay, Scale, white, Col, State.MyController:GetNWBool("AHS_Smoke_RD", false) and ColorReadyDull or ColorNotReadyDull)

            local ax, ay = x + 360 * Scale, y - 246 * Scale
            DrawPictograph(CrewMaterial, State.MyController:GetNWInt("AHS_Crew"), Font, ax, ay, Scale, white, Col, shade)

            local AllSorted = State.MyController.AmmoSortedByWeapon
            local SelectedAmmoNameByWeapon = State.MyController.SelectedAmmoNameByWeapon or {}

            -- Icons within a weapon sit at the usual spacing, groups between weapons get an extra gap
            local IconSpacing = 46 * Scale
            local GroupGap = 20 * Scale
            local OffsetX = 0
            for WeaponSlot = 1, NUM_WEAPONS do
                local Sorted = AllSorted and AllSorted[WeaponSlot]
                if Sorted and #Sorted > 0 then
                    if OffsetX > 0 then OffsetX = OffsetX + GroupGap end

                    local LoadedAmmoType = State.MyController:GetNWString(WeaponNWPrefixes[WeaponSlot] .. "_AT", "")
                    for _, Ammo in ipairs(Sorted) do
                        local ax = x - 400 * Scale + OffsetX
                        local ay = y - 246 * Scale

                        -- Outline currently selected ammo
                        if Ammo.Name == SelectedAmmoNameByWeapon[WeaponSlot] then
                            surface.SetDrawColor(Col)
                            surface.DrawOutlinedRect(ax - 2 * Scale, ay - 2 * Scale, 44 * Scale, 44 * Scale)
                        end

                        -- Penetration tells apart entries sharing an ammo type
                        local MaxPen = Ammo.MaxPen > 0 and Ammo.MaxPen or nil
                        local Lighting = Ammo.RoundID == LoadedAmmoType and white or dimmed
                        DrawPictograph(Ammo.Material, Ammo.Count, Font, ax, ay, Scale, Lighting, Col, shade, MaxPen)

                        OffsetX = OffsetX + IconSpacing
                    end
                end
            end
        end

        if Aircraft then
            if HudType == 0 then
                local unit = State.MyController:GetSpeedUnit() == 0 and " KPH" or " MPH"
                DrawText(State.MyController:GetNWInt("AHS_IAS") .. unit .. " | " .. State.MyController:GetNWInt("AHS_Alt") .. " m", Font, x - 10 * Scale, y + 110 * Scale, Col, TEXT_ALIGN_RIGHT)
                DrawText(State.MyController:GetNWInt("AHS_Throttle") .. "% | " .. ("%.1f G"):format(State.MyController:GetNWFloat("AHS_G")) .. (AoA and (" | %.0f° AOA"):format(AoA) or ""), Font, x + 10 * Scale, y + 110 * Scale, Col, TEXT_ALIGN_LEFT)
            end

            -- Velocity vector: a ring with wings and a tail where it's really heading
            if PathVel then
                local Path = (Aircraft:GetPos() + PathVel:GetNormalized() * 50000):ToScreen()

                if Path.visible then
                    local r = 7 * Scale
                    DrawCircle(Path.x, Path.y, r, Col)
                    DrawRect(Path.x - r - 10 * Scale, Path.y - thick / 2, 10 * Scale, thick)
                    DrawRect(Path.x + r, Path.y - thick / 2, 10 * Scale, thick)
                    DrawRect(Path.x - thick / 2, Path.y - r - 7 * Scale, thick, 7 * Scale)
                end
            end

            -- Where the instructor flies to
            if State.MyController:GetNWBool("AHS_MouseAim", true) then
                DrawCircle(x, y, 8 * Scale, Col)
            else
                DrawText("MANUAL", Font, x, y + 130 * Scale, Col, TEXT_ALIGN_CENTER)
            end

            local Warn = FlightWarnings[State.MyController:GetNWInt("AHS_Warn", 0)]
            if Warn and CurTime() % 0.6 < 0.4 then DrawText(Warn, Font, x, y + 150 * Scale, ColorNotReady, TEXT_ALIGN_CENTER) end
        end

        local ColData2 = State.MyController:GetHUDColor2()
        if ColData2 == Vector() then ColData2 = Vector(0, 1, 1) end
        local Col2 = Color(ColData2.x * 255, ColData2.y * 255, ColData2.z * 255, 255)

        -- Warning Receivers
        for Receiver, Data in pairs(State.MyController.ReceiverData or {}) do
            if not IsValid(Receiver) then continue end
            local Direction, Time = Data[1], Data[2]
            local Frac = (CurTime() - Time) / 5 -- Wait 5 seconds before fading
            if Frac < 1 then
                local RP = Receiver:GetPos()
                local HitPos = ranger( RP, Direction:GetNormalized(), 99999, State.MyFilter )
                local SP1 = RP:ToScreen()
                local SP2 = HitPos:ToScreen()
                SetDrawColor(ColData2.x * 255, ColData2.y * 255, ColData2.z * 255, (1 - Frac) * 255)
                DrawLine(SP1.x, SP1.y, SP2.x, SP2.y)
            end
        end

        -- Radars
        local radius = 10 * Scale
        SetDrawColor(Col2)
        local MinTargetID = nil
        local MinTargetDist = MAX_RADAR_TARGET_SCREEN_DIST ^ 2
        for ID, Data in pairs(State.MyController.RadarData or {}) do
            local SP = Data[1]:ToScreen()

            -- Find closest target to center of screen, within range so moving off-target disengages the lock
            local Dist = (SP.x - x) ^ 2 + (SP.y - y) ^ 2
            if Dist < MinTargetDist then MinTargetDist = Dist MinTargetID = ID end

            DrawOutlinedRect(SP.x - radius, SP.y - radius, radius * 2, radius * 2, 1)
            DrawText("ID: " .. ID, Font, SP.x, SP.y + radius + 2 * Scale, Col2, TEXT_ALIGN_CENTER)
            DrawText(Data[2], Font, SP.x, SP.y - radius - 15 * Scale, Col2, TEXT_ALIGN_CENTER)

            -- Lead indicator for currently selected target
            if ID == State.SelectedTargetID then
                local TargetPos = Data[1]
                local TargetVel = State.MyController.TargetVelocity or vector_origin
                local MyPos = State.MyController:GetPos()
                local MuzzleVel = State.MyController:GetNWFloat("AHS_Primary_MV", 0)
                if MuzzleVel > 0 then
                    local TimeToTarget = (TargetPos - MyPos):Length() / (MuzzleVel * 39.37) * 1.27
                    local Drop = Vector(0, 0, 300 * TimeToTarget * TimeToTarget)
                    local LeadPos = TargetPos + TargetVel * TimeToTarget + Drop
                    local LeadSP = LeadPos:ToScreen()
                    DrawLine(SP.x, SP.y, LeadSP.x, LeadSP.y)
                    DrawCircle(LeadSP.x, LeadSP.y, radius)
                end
            end
        end
        State.CurrentTargetID = MinTargetID

        local RadarStatus = State.MyController:GetNWString("AHS_Radar")
        if RadarStatus ~= "" then
            DrawText(RadarStatus, Font, x, y + 210 * Scale, Col2, TEXT_ALIGN_CENTER)
            if not next(State.MyController.RadarData or {}) then State.SelectedTargetID = nil end
        end
    end)
end
