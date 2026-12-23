local ACF = ACF

local SpawnMenuOpen = false
local CtxMenuOpen   = false
hook.Add("OnContextMenuOpen", "ACF_TrackThisWhyIsntThisAThingICanJustCall", function()
    CtxMenuOpen = true
end)

hook.Add("OnContextMenuClose", "ACF_TrackThisWhyIsntThisAThingICanJustCall", function()
    CtxMenuOpen = false
end)

hook.Add("OnSpawnMenuOpen", "ACF_TrackThisWhyIsntThisAThingICanJustCall", function()
    SpawnMenuOpen = true
end)

hook.Add("OnSpawnMenuClose", "ACF_TrackThisWhyIsntThisAThingICanJustCall", function()
    SpawnMenuOpen = false
end)

ACF.AddClientSettings(501, "#acf.menu.overlay", function(Base)
    local Expanded      = false


    local State = ACF.Overlay.State()
    State:Begin()
        State:AddHeader(language.GetPhrase("acf.menu.overlay.example"))
        State:AddDivider()
        State:AddHeader(language.GetPhrase("acf.menu.overlay.text_elements"), 2)
        State:AddLabel(language.GetPhrase("acf.menu.overlay.label"))
        State:AddSuccess(language.GetPhrase("acf.menu.overlay.success"))
        State:AddWarning(language.GetPhrase("acf.menu.overlay.warning"))
        State:AddError(language.GetPhrase("acf.menu.overlay.error"))
        State:AddKeyValue(language.GetPhrase("acf.menu.overlay.keyvalue"),       language.GetPhrase("acf.menu.overlay.fox"))
        State:AddSubKeyValue(language.GetPhrase("acf.menu.overlay.subkeyvalue"), language.GetPhrase("acf.menu.overlay.dog"))
        State:AddHeader(language.GetPhrase("acf.menu.overlay.numeric"), 2)
        State:AddNumber(language.GetPhrase("acf.menu.overlay.number"), 100)
        State:AddNumber(language.GetPhrase("acf.menu.overlay.number_label"), 32, "kg")
        State:AddHealth(language.GetPhrase("acf.menu.overlay.health"), 80, 100)
        State:AddProgressBar(language.GetPhrase("acf.menu.overlay.progress"), 50, 100)
        State:AddSize(language.GetPhrase("acf.menu.overlay.size"), 1, 1, 2)
        State:AddCoordinates(language.GetPhrase("acf.menu.overlay.coordinates"), 6039.13, -501.582, -11079.23)
        State:AddHeader(language.GetPhrase("acf.menu.overlay.specialized"), 2)
        State:AddGearRatio(language.GetPhrase("acf.menu.overlay.gear_ratio"), 0.2, "", false)
        State:AddEnginePower(language.GetPhrase("acf.menu.overlay.power"), 256)
        State:AddEngineTorque(language.GetPhrase("acf.menu.overlay.torque"), 512)

    State:End()
    local function LinkToConVar(Element, SetValue, OnValueChanged, Cvar, CvarGet, CvarSet, Delay)
        if Delay then
            Element[OnValueChanged] = function(_, Value)
                timer.Create("ACF_WaitForConVarToStabilize_" .. Cvar, Delay, 1, function()
                    CvarSet(GetConVar(Cvar), Value)
                end)
            end
        else
            Element[OnValueChanged] = function(_, Value)
                CvarSet(GetConVar(Cvar), Value)
            end
        end
        Element[SetValue](Element, CvarGet(GetConVar(Cvar)))
        return Element
    end
    local CONVAR = FindMetaTable("ConVar")
    LinkToConVar(Base:AddSlider("#acf.menu.overlay.scale", 0, 3, 2), "SetValue", "OnValueChanged", "acf_overlay_scale", CONVAR.GetFloat, CONVAR.SetFloat, 0.1)

    local Sticky = Base:AddCheckBox("#acf.menu.overlay.sticky")
    Sticky:SetConVar("acf_overlay_contextmenu_sticky")
    Base:AddHelp("#acf.menu.overlay.sticky_desc")

    hook.Add("PostRenderVGUI", Base, function()
        local Parent = Base:GetParent()
        local OK = Parent:GetExpanded() and (CtxMenuOpen or SpawnMenuOpen)
        if OK then
            if not Expanded then
                Expanded = true
                Base.ACF_OverlayStopTime  = nil
                Base.ACF_OverlayStartTime = RealTime()
            end
        else
            if Expanded then
                Expanded = false
                Base.ACF_OverlayStopTime = RealTime()
            end
        end
        local X, Y = Parent:LocalToScreen(0, 0)
        ACF.Overlay.DrawOverlay(State, NULL, X, Y, Base.ACF_OverlayStartTime, Base.ACF_OverlayStopTime, false)
    end)
end)