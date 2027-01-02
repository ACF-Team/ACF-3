local Camera = ACF.Camera
local Optics = ACF.Optics

return function(State)
    State.CamAng = angle_zero
    State.FOVs = { 90, 90, 90 } -- Zoom of each camera slot, an optic keeps its own
    State.Slot = 1
    State.Mode = 1
    State.CamOffset = vector_origin
    State.CamOrbit = 0

    -- Camera related
    local WorldCamMins = Vector(-4, -4, -4)
    local WorldCamMaxs = Vector(4, 4, 4)

    --- Unclips the camera from the world
    local worldUnclipTrace = {
        mask = MASK_SOLID_BRUSHONLY,
        mins = WorldCamMins,
        maxs = WorldCamMaxs
    }

    local function WorldUnclip(PreOrbit, PostOrbit)
        worldUnclipTrace.start = PreOrbit
        worldUnclipTrace.endpos = PostOrbit
        local Tr = util.TraceHull(worldUnclipTrace)
        if Tr.Hit then return Tr.HitPos end
        return PostOrbit
    end

    local OpticCam = ENT.OPTIC_CAM
    local OpticBinds = ENT.OPTIC_BINDS

    --- @return entity # The optic controller linked to the controller, NULL without one
    local function GetOpticController()
        return State.MyController:GetNW2Entity("ACF_OpticController")
    end

    --- @return table|nil # The view through the linked optic controller's optic, nil while it has no working optic
    local function GetOpticView()
        local OpticView = State.OpticView

        return OpticView and OpticView:GetOptic() and OpticView or nil
    end

    function ActivateCamera(ply)
        local OpticController = GetOpticController()

        if State.Mode == OpticCam and not IsValid(OpticController) then State.Mode = 1 end

        local Slot = State.Mode == OpticCam and 1 or State.Mode -- The first camera shows while the optic controller has no working optic

        State.Slot = Slot
        State.CamOffset = State.MyController["GetCam" .. Slot .. "Offset"]()
        State.CamOrbit = State.MyController["GetCam" .. Slot .. "Orbit"]()
        State.CamParent = State.MyController["GetCam" .. Slot .. "Parent"]()
        if not IsValid(State.CamParent) then State.CamParent = State.MyController end

        -- The optic controller's view comes after the cameras and replaces all of their settings with its optic's, without waiting on the server
        State.OpticView = State.Mode == OpticCam and Optics.NewView(OpticController, State.CamAng) or nil
        if State.OpticView then State.OpticView:SetFilter(State.MyFilter) end -- Its traces pass through what the controller's own do

        Camera.Pick("AIO") -- Entering or cycling the controller's camera is the most recent input

        net.Start("ACF_Controller_CamInfo", true)
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteUInt(State.Mode, 3)
        net.SendToServer(ply)
    end

    -- Receive camera filter from server (sent on vehicle entry alongside ACF_Controller_Active)
    net.Receive("ACF_Controller_CamInfo", function()
        local Temp = net.ReadTable()
        if #Temp > 0 then State.MyFilter = Temp end
        if State.OpticView then State.OpticView:SetFilter(State.MyFilter) end
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerCamMode", function(ActionID, Down)
        if ActionID ~= "CameraCycle" or not Down then return end
        if not IsValid(State.MyController) then return end

        local OpticController = GetOpticController()

        -- Steps through the optic controller's optics in priority order before going back to the first camera
        if State.Mode == OpticCam and IsValid(OpticController) and not OpticController:GetNW2Bool("ACF_OpticLast", true) then
            net.Start("ACF_Controller_CycleOptic")
            net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
            net.SendToServer()
            return
        end

        if State.Mode == OpticCam then
            State.Mode = 1
        else
            State.Mode = State.Mode + 1
            if State.Mode > State.MyController:GetCamCount() then State.Mode = IsValid(OpticController) and OpticCam or 1 end
        end
        ActivateCamera(LocalPlayer())
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerOpticBinds", function(ActionID, Down)
        if not OpticBinds[ActionID] or not Down then return end
        if not IsValid(State.MyController) or not IsValid(GetOpticController()) then return end

        net.Start("ACF_Controller_OpticBind")
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteString(ActionID)
        net.SendToServer()
    end)

    local LastFOV = 90

    -- Tells the server the FOV shown when it changed
    local function SendFOV(FOV)
        if FOV == LastFOV then return end

        LastFOV = FOV
        net.Start("ACF_Controller_Zoom", true)
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteFloat(FOV)
        net.SendToServer()
    end

    Camera.Register("AIO", {
        IsActive = function() return IsValid(State.MyController) end,

        OnMouse = function(x, y)
            local OpticView = GetOpticView()
            if OpticView then return OpticView:Slew(x, y) end

            local Controller = State.MyController
            local Slew = Camera.GetSlew(State.FOVs[State.Slot], Controller:GetZoomMin(), Controller:GetZoomMax(), Controller:GetSlewMin(), Controller:GetSlewMax())

            State.CamAng = Camera.SlewAngle(State.CamAng, x, y, Slew)
        end,

        OnZoom = function(delta)
            local OpticView = GetOpticView()
            if OpticView then return OpticView:Zoom(delta) end

            local MinFOV = State.MyController:GetZoomMin()
            local MaxFOV = State.MyController:GetZoomMax()
            local SpeedFOV = State.MyController:GetZoomSpeed()
            State.FOVs[State.Slot] = math.Clamp(State.FOVs[State.Slot] + delta * SpeedFOV, MinFOV, MaxFOV)
        end,

        Transmit = function()
            local OpticView = GetOpticView()
            SendFOV(OpticView and OpticView.FOV or State.FOVs[State.Slot])

            net.Start("ACF_Controller_CamData", true)
            net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
            net.WriteFloat(State.CamAng.pitch)
            net.WriteFloat(State.CamAng.yaw)
            net.WriteUInt(State.Mode, 3)

            net.WriteBool(OpticView ~= nil and OpticView:GetHeld() ~= nil) -- Whether an optic's view holds a point, for its Locked output

            net.SendToServer()
        end,

        GetOpticView = function()
            return not State.MyController:GetDisableAIOCam() and GetOpticView() or nil
        end,

        GetShown = function()
            if State.MyController:GetDisableAIOCam() or not IsValid(LocalPlayer():GetVehicle()) then return end

            local OpticView = GetOpticView()

            return OpticView and OpticView:GetOptic() or State.Slot
        end,

        GetView = function()
            if State.MyController:GetDisableAIOCam() then return end

            if not IsValid(LocalPlayer():GetVehicle()) then return end

            -- Goes back to the first camera once the optic controller is unlinked or gone
            if State.OpticView and State.OpticView.Controller ~= GetOpticController() then
                State.Mode = 1
                ActivateCamera(LocalPlayer())
            end

            local OpticView = GetOpticView() -- The vehicle's view shows while the optic controller has no working optic

            if OpticView then
                State.CamAng = OpticView:Update()

                return OpticView:GetCalcView()
            end

            local PreOrbit = State.CamParent:LocalToWorld(State.CamOffset)
            local PostOrbit = PreOrbit - State.CamAng:Forward() * State.CamOrbit

            local FOV = State.FOVs[State.Slot]

            return {
                origin = WorldUnclip(PreOrbit, PostOrbit),
                angles = State.CamAng,
                fov = FOV,
                drawviewer = true,
                znear = Camera.GetZNear(FOV)
            }
        end,
    })

    return ActivateCamera
end