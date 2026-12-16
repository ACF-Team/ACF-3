-- This stuff is meant to allow people to "opt out" of visuals and only see what is hittable on a contraption
-- Helps with various forms of facade you could accomplish otherwise.
-- Still experimental

local HookID      = "ACF_DrawTrueVisuals"
local HittableCol = Color(255, 255, 255, 255)
local DepthMax    = 0.9995 -- Lower draws ghosts further in front
local OpacityCvar = GetConVar("acf_drawtruevisuals_opacity")

local VisibleClasses = {
    ["prop_physics"] = true,
    ["prop_physics_multiplayer"] = true,
    ["primitive_shape"] = true,
    ["primitive_airfoil"] = true,
    ["primitive_rail_slider"] = true,
    ["primitive_ladder"] = true,
    ["primitive_staircase"] = true,
    ["primitive_convex_hull"] = true,
    ["starfall_prop"] = true,
}

local IgnoreClasses = {
    ["physgun_beam"] = true,
    ["viewmodel"] = true,
    ["gmod_hands"] = true,
    ["class C_Sun"] = true,
    ["class C_ShadowControl"] = true,
    ["class C_SFogController"] = true,
    ["class C_FogController"] = true,
    ["env_skypaint"] = true,
    ["class C_EnvTonemapController"] = true,
    ["class C_GMODGameRulesProxy"] = true,
    ["class C_PlayerResource"] = true,
    ["worldspawn"] = true,
    ["func_door"] = true,
    ["func_door_rotating"] = true,
    ["prop_door_rotating"] = true,
}

local FilterSolid = {
    [SOLID_NONE] = true,
}

local FilterCollisionGroups = {
    [COLLISION_GROUP_DEBRIS]		= true,
    [COLLISION_GROUP_IN_VEHICLE]	= true,
    [COLLISION_GROUP_VEHICLE_CLIP]	= true,
    [COLLISION_GROUP_DOOR_BLOCKER]	= true
}

-- Classes that need to resync their own visuals after being restored
local AfterRestore = {
    sent_prop2mesh = function(Entity) Entity.prop2mesh_refresh = true end,
}

-- Not stored on the entities since entity field access is slow, and kept on ACF to survive reloads
ACF.TrueVisualsState = ACF.TrueVisualsState or {
    Snapshots = setmetatable({}, { __mode = "k" }),
    Owned     = setmetatable({}, { __mode = "k" }), -- NoDraw set by us
    Ghosts    = setmetatable({}, { __mode = "k" }),
}

local Snapshots = ACF.TrueVisualsState.Snapshots
local Owned     = ACF.TrueVisualsState.Owned
local Ghosts    = ACF.TrueVisualsState.Ghosts

local function IsManaged(Entity, Class)
    if Entity:IsWeapon() or Entity:IsPlayer() or Entity:IsNPC() or Entity:IsNextBot() then return false end

    return not IgnoreClasses[Class]
end

local function IsHittable(Entity, Class)
    if FilterSolid[Entity:GetSolid()] or FilterCollisionGroups[Entity:GetCollisionGroup()] then return false end

    return Entity.IsACFEntity or VisibleClasses[Class]
end

local function IsHiddenByOthers(Entity)
    return not Owned[Entity] and Entity:GetNoDraw()
end

local function GetSubMaterials(Entity)
    local Subs

    for I = 0, #Entity:GetMaterials() - 1 do
        local Sub = Entity:GetSubMaterial(I)

        if Sub ~= "" then
            Subs = Subs or {}
            Subs[I] = Sub
        end
    end

    return Subs
end

local function TakeSnapshot(Entity)
    if Snapshots[Entity] then return end

    Snapshots[Entity] = {
        Color      = Entity:GetColor(),
        Material   = Entity:GetMaterial(),
        Subs       = GetSubMaterials(Entity),
        RenderMode = Entity:GetRenderMode(),
        NoDraw     = Entity:GetNoDraw(),
    }
end

local function RestoreSnapshot(Entity)
    local Saved = Snapshots[Entity]
    if not Saved then return end

    Snapshots[Entity] = nil

    Entity:SetColor(Saved.Color)

    -- GetMaterial doesn't report clientside materials (prop2mesh), so an empty one is not restored
    if Saved.Material ~= "" then Entity:SetMaterial(Saved.Material) end

    if Saved.Subs then
        Entity:SetSubMaterial()

        for I, Sub in pairs(Saved.Subs) do
            Entity:SetSubMaterial(I, Sub)
        end
    end

    Entity:SetRenderMode(Saved.RenderMode)
    Entity:SetNoDraw(Saved.NoDraw)

    local Callback = AfterRestore[Entity:GetClass()]
    if Callback then Callback(Entity) end
end

local function DrawEntity(Entity)
    if Entity.RenderOverride then
        Entity:RenderOverride(STUDIO_RENDER)
    elseif Entity.Draw then
        Entity:Draw(STUDIO_RENDER)
    else
        Entity:DrawModel(STUDIO_RENDER)
    end
end

-- Drawn after all translucents, otherwise the translucent armor paints over them
local function DrawGhosts(_, Skybox, Skybox3D)
    if Skybox or Skybox3D then return end

    render.DepthRange(0, ACF.TrueVisualsDepthMax or DepthMax)

    for Entity in pairs(Ghosts) do
        if not IsValid(Entity) then
            Ghosts[Entity] = nil
        else
            local R, G, B, A = Entity:GetColor4Part()

            if A > 0 then
                render.SetBlend(A / 255)
                render.SetColorModulation(R / 255, G / 255, B / 255)

                DrawEntity(Entity)
            end
        end
    end

    render.SetBlend(1)
    render.SetColorModulation(1, 1, 1)
    render.DepthRange(0, 1)
end

local function ShowAsHittable(Entity)
    TakeSnapshot(Entity)

    Owned[Entity] = nil
    Ghosts[Entity] = nil

    Entity:SetNoDraw(false)
    Entity:SetColor(HittableCol)
    Entity:SetMaterial("")
    Entity:SetSubMaterial()
end

local function Hide(Entity)
    TakeSnapshot(Entity)

    Owned[Entity] = true
    Ghosts[Entity] = nil

    Entity:SetNoDraw(true)
end

local function Ghost(Entity, Alpha)
    Hide(Entity)

    local R, G, B, A = Entity:GetColor4Part()
    if A ~= Alpha then Entity:SetColor(Color(R, G, B, Alpha)) end

    Ghosts[Entity] = true
end

local function Reset(Entity)
    Owned[Entity] = nil

    RestoreSnapshot(Entity)
end

local function UpdateEntity(Entity, GhostAlpha)
    local Class = Entity:GetClass()

    if not IsManaged(Entity, Class) or IsHiddenByOthers(Entity) then return end

    if IsHittable(Entity, Class) then
        ShowAsHittable(Entity)
    elseif GhostAlpha > 0 then
        Ghost(Entity, GhostAlpha)
    else
        Hide(Entity)
    end
end

local function GetGhostAlpha()
    return math.Round(math.Clamp(OpacityCvar:GetFloat(), 0, 1) * 255)
end

local function UpdateEntities()
    local GhostAlpha = GetGhostAlpha()

    for _, Entity in ents.Iterator() do
        UpdateEntity(Entity, GhostAlpha)
    end
end

local Hooks = {
    Think = UpdateEntities,
    Tick = UpdateEntities,
    PostDrawTranslucentRenderables = DrawGhosts,
}

local function Enable()
    for Event, Callback in pairs(Hooks) do
        hook.Add(Event, HookID, Callback)
    end
end

local function Disable()
    for Event in pairs(Hooks) do
        hook.Remove(Event, HookID)
    end

    table.Empty(Ghosts)

    for _, Entity in ents.Iterator() do
        Reset(Entity)
    end

    table.Empty(Snapshots)
    table.Empty(Owned)

    -- Trigger a full update
    RunConsoleCommand("record", "fix")
    RunConsoleCommand("stop")
end

-- Full opacity is the same as normal visuals
local function IsEnabled(Opacity)
    return (tonumber(Opacity) or 1) < 1
end

-- this reduces C calls that would otherwise be in the hooks
cvars.AddChangeCallback("acf_drawtruevisuals_opacity", function(_, OldValue, NewValue)
    local WasEnabled, Enabled = IsEnabled(OldValue), IsEnabled(NewValue)
    if WasEnabled == Enabled then return end

    if Enabled then
        Enable()
    else
        Disable()
    end
end, HookID)

-- Archived, so it can already be on at startup
if IsEnabled(OpacityCvar:GetFloat()) then Enable() end
