local DefaultModel = "models/nateswheel/nateswheel.mdl"

-- Wheel models have their axle on local X and baseplates run lengthwise along local X, so yaw the wheel to put its axle across the width
local WheelAngle = Angle(0, 90, 0)

-- The largest baseplate size from shared.lua, plus 48 units so wheels can sit outside of it
local MaxLength = 480 + 48
local MaxWidth  = 240 + 48
local MaxCount  = 20
local MaxYaw    = 90

local function Clamp(Value, Min, Max) return math.Clamp(Value == Value and Value or 0, Min, Max) end

-- util.IsValidModel is false for models that aren't loaded yet, so the file is checked instead
local function GetModel(Model)
    if isstring(Model) and Model:lower():EndsWith(".mdl") and file.Exists(Model, "GAME") then return Model end

    return DefaultModel
end

-- Settings come from the client, so they are always clamped before use
local function Normalize(Settings)
    return {
        Length  = Clamp(Settings.Length, 0, MaxLength),
        Width   = Clamp(Settings.Width, 0, MaxWidth),
        XOffset = Clamp(Settings.XOffset, -MaxLength / 2, MaxLength / 2),
        ZOffset = Clamp(Settings.ZOffset, -MaxWidth / 2, MaxWidth / 2),
        Yaw     = Clamp(Settings.Yaw, -MaxYaw, MaxYaw),
        Count   = math.floor(Clamp(Settings.Count, 1, MaxCount)),
        Model   = GetModel(Settings.Model),
    }
end

-- Wheels are spaced evenly along the baseplate's length and sit Width / 2 either side, the offsets move the whole set forward and up, positive yaw toes out
local function GetTransforms(Baseplate, Settings)
    local Center = Baseplate:OBBCenter()
    local Result = {}

    for I = 1, Settings.Count do
        local X = Settings.Count > 1 and (-Settings.Length / 2 + Settings.Length * (I - 1) / (Settings.Count - 1)) or 0

        for _, Side in ipairs({-1, 1}) do
            local Ang = Baseplate:LocalToWorldAngles(WheelAngle + Angle(0, Side * Settings.Yaw, 0))

            Result[#Result + 1] = {Pos = Baseplate:LocalToWorld(Center + Vector(X + Settings.XOffset, Side * Settings.Width / 2, Settings.ZOffset)), Ang = Ang}
        end
    end

    return Result
end

-- Places an entity so the centre of its bounding box, not its model origin, is at Pos
local function PlaceCentered(Entity, Pos, Ang)
    Entity:SetAngles(Ang)
    Entity:SetPos(Pos)
    Entity:SetPos(Pos - (Entity:LocalToWorld(Entity:OBBCenter()) - Pos))
end

if SERVER then
    util.AddNetworkString("ACF_Baseplate_CreateWheels")

    local Cooldown   = 1
    local LastCreate = setmetatable({}, {__mode = "k"})

    -- Spawns the wheels frozen, so they stay put until they are constrained
    local function CreateWheels(Player, Baseplate, Settings)
        local Transforms = GetTransforms(Baseplate, Settings)
        local Count      = 0

        undo.Create("ACF Wheels")

        for _, Data in ipairs(Transforms) do
            if not Player:CheckLimit("props") then break end

            local Wheel = ents.Create("prop_physics")
            if not IsValid(Wheel) then break end

            Wheel:SetModel(Settings.Model)
            Wheel:Spawn()
            Wheel:Activate()
            PlaceCentered(Wheel, Data.Pos, Data.Ang)

            local Phys = Wheel:GetPhysicsObject()
            if IsValid(Phys) then Phys:EnableMotion(false) end

            Wheel:CPPISetOwner(Player)
            Player:AddCount("props", Wheel)
            Player:AddCleanup("props", Wheel)
            undo.AddEntity(Wheel)

            Count = Count + 1
        end

        undo.SetPlayer(Player)
        undo.Finish()

        ACF.Utilities.Notify.NoticeToPlayer(Player, "Created " .. Count .. " wheels.")
    end

    net.Receive("ACF_Baseplate_CreateWheels", function(_, Player)
        local Baseplate = net.ReadEntity()
        local Settings  = Normalize({Length = net.ReadFloat(), Width = net.ReadFloat(), XOffset = net.ReadFloat(), ZOffset = net.ReadFloat(), Yaw = net.ReadFloat(), Count = net.ReadUInt(8), Model = net.ReadString()})

        if not IsValid(Baseplate) or not Baseplate.IsACFBaseplate then return end
        if not Baseplate:CPPICanTool(Player, "") then return end

        local Time = CurTime()
        if (LastCreate[Player] or 0) + Cooldown > Time then return end
        LastCreate[Player] = Time

        CreateWheels(Player, Baseplate, Settings)
    end)
end

return function()
    if not CLIENT then return end

    local ConVars = {
        Length  = CreateClientConVar("acf_wheelcreator_length", 200, true, false, "", 0, MaxLength),
        Width   = CreateClientConVar("acf_wheelcreator_width", 72, true, false, "", 0, MaxWidth),
        XOffset = CreateClientConVar("acf_wheelcreator_xoffset", 0, true, false, "", -MaxLength / 2, MaxLength / 2),
        Yaw     = CreateClientConVar("acf_wheelcreator_yaw", 0, true, false, "", -MaxYaw, MaxYaw),
        ZOffset = CreateClientConVar("acf_wheelcreator_zoffset", 0, true, false, "", -MaxWidth / 2, MaxWidth / 2),
        Count   = CreateClientConVar("acf_wheelcreator_count", 4, true, false, "", 1, MaxCount),
        Model   = CreateClientConVar("acf_wheelcreator_model", DefaultModel, true, false),
    }

    local Cyan = Color(0, 255, 255, 120)

    local function ReadSettings()
        return Normalize({Length = ConVars.Length:GetFloat(), Width = ConVars.Width:GetFloat(), XOffset = ConVars.XOffset:GetFloat(), ZOffset = ConVars.ZOffset:GetFloat(), Yaw = ConVars.Yaw:GetFloat(), Count = ConVars.Count:GetInt(), Model = ConVars.Model:GetString()})
    end

    local function SendCreate(Baseplate, Settings)
        net.Start("ACF_Baseplate_CreateWheels")
            net.WriteEntity(Baseplate)
            net.WriteFloat(Settings.Length)
            net.WriteFloat(Settings.Width)
            net.WriteFloat(Settings.XOffset)
            net.WriteFloat(Settings.ZOffset)
            net.WriteFloat(Settings.Yaw)
            net.WriteUInt(Settings.Count, 8)
            net.WriteString(Settings.Model)
        net.SendToServer()
    end

    local function ClearGhosts(Ghosts)
        for I, Ghost in ipairs(Ghosts) do
            if IsValid(Ghost) then Ghost:Remove() end
            Ghosts[I] = nil
        end
    end

    -- Keeps the ghosts matching the settings, they only exist while the window is on screen
    local function UpdateGhosts(Ghosts, Baseplate, Window)
        if not IsValid(Baseplate) or not IsValid(Window) or not Window:IsVisible() then return ClearGhosts(Ghosts) end

        local Settings   = ReadSettings()
        local Transforms = GetTransforms(Baseplate, Settings)

        for I = #Ghosts, #Transforms + 1, -1 do
            if IsValid(Ghosts[I]) then Ghosts[I]:Remove() end
            Ghosts[I] = nil
        end

        for I, Data in ipairs(Transforms) do
            local Ghost = Ghosts[I]

            if not IsValid(Ghost) then
                Ghost = ClientsideModel(Settings.Model, RENDERGROUP_TRANSLUCENT)
                Ghost:SetRenderMode(RENDERMODE_TRANSCOLOR)
                Ghost:SetMaterial("models/debug/debugwhite") -- Flat material so the tint isn't lost in the wheel texture
                Ghost:SetColor(Cyan)
                Ghosts[I] = Ghost
            end

            if Ghost:GetModel() ~= Settings.Model then Ghost:SetModel(Settings.Model) end

            PlaceCentered(Ghost, Data.Pos, Data.Ang)
        end
    end

    local Window

    properties.Add("acf_wheelcreator", {
        MenuLabel = "#acf.menu.wheels.name",
        Order     = 99998,
        MenuIcon  = "icon16/cog_add.png",

        Filter = function(_, Ent) return IsValid(Ent) and Ent.IsACFBaseplate end,

        Action = function(_, Ent)
            if IsValid(Window) then Window:Remove() end

            local Frame = g_ContextMenu:Add("DFrame")
            Frame:SetSize(380, 480)
            Frame:SetTitle(language.GetPhrase("acf.menu.wheels.window"):format(Ent:EntIndex()))
            Frame:Center()
            Frame:SetSizable(true)
            Frame:SetDraggable(true)
            Frame:MoveToFront()

            Window = Frame

            -- Panel removal is deferred, so the hook is named per window to keep an old window from removing a newer one's
            local Ghosts   = {}
            local HookName = "ACF_WheelCreator_Ghosts" .. tostring(Frame)

            hook.Add("Think", HookName, function() UpdateGhosts(Ghosts, Ent, Frame) end)

            Frame.OnRemove = function()
                hook.Remove("Think", HookName)
                ClearGhosts(Ghosts)
            end

            local BackPanel = Frame:Add("DPanel")
            BackPanel:Dock(FILL)

            local Base = BackPanel:Add("ACF_Panel")
            Base:Dock(FILL)
            Base:DockMargin(4, 4, 4, 4)

            Base:AddLabel("#acf.menu.wheels.desc")

            local _, _, Model = Base:AddTextEntry("#acf.menu.wheels.model")
            Model:SetValue(ConVars.Model:GetString())
            Model:SetTooltip("#acf.menu.wheels.model_desc")
            function Model:OnValueChange(Value) RunConsoleCommand("acf_wheelcreator_model", Value) end
            function Model:OnLoseFocus()
                DTextEntry.OnLoseFocus(self)
                self:OnValueChange(self:GetText())
            end

            Base:AddSlider("#acf.menu.wheels.length", 0, MaxLength, 1):SetConVar("acf_wheelcreator_length")
            Base:AddSlider("#acf.menu.wheels.width", 0, MaxWidth, 1):SetConVar("acf_wheelcreator_width")
            Base:AddSlider("#acf.menu.wheels.x_offset", -MaxLength / 2, MaxLength / 2, 1):SetConVar("acf_wheelcreator_xoffset")
            Base:AddSlider("#acf.menu.wheels.z_offset", -MaxWidth / 2, MaxWidth / 2, 1):SetConVar("acf_wheelcreator_zoffset")
            Base:AddSlider("#acf.menu.wheels.yaw_offset", -MaxYaw, MaxYaw, 1):SetConVar("acf_wheelcreator_yaw")
            Base:AddSlider("#acf.menu.wheels.count", 1, MaxCount, 0):SetConVar("acf_wheelcreator_count")

            Base:AddButton("#acf.menu.wheels.create", function() SendCreate(Ent, ReadSettings()) end)

            Ent:CallOnRemove("ACF_WheelCreator_Cleanup", function()
                if IsValid(Frame) then Frame:Remove() end
            end)
        end
    })
end
