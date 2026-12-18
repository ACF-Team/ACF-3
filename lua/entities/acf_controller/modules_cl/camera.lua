local Camera = ACF.Camera

return function(State)
    State.CamAng = angle_zero
    State.FOV = 90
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

    function ActivateCamera(ply)
        State.CamOffset = State.MyController["GetCam" .. State.Mode .. "Offset"]()
        State.CamOrbit = State.MyController["GetCam" .. State.Mode .. "Orbit"]()
        State.CamParent = State.MyController["GetCam" .. State.Mode .. "Parent"]()
        if not IsValid(State.CamParent) then State.CamParent = State.MyController end

        Camera.Pick("AIO") -- Entering or cycling the controller's camera is the most recent input

        net.Start("ACF_Controller_CamInfo", true)
        net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
        net.WriteUInt(State.Mode, 2)
        net.SendToServer(ply)
    end

    -- Receive camera filter from server (sent on vehicle entry alongside ACF_Controller_Active)
    net.Receive("ACF_Controller_CamInfo", function()
        local Temp = net.ReadTable()
        if #Temp > 0 then State.MyFilter = Temp end
    end)

    hook.Add("ACF_ControllerBindChanged", "ACFControllerCamMode", function(ActionID, Down)
        if ActionID ~= "CameraCycle" or not Down then return end
        if not IsValid(State.MyController) then return end

        State.Mode = State.Mode + 1
        if State.Mode > State.MyController:GetCamCount() then State.Mode = 1 end
        ActivateCamera(LocalPlayer())
    end)

    local LastFOV = State.FOV

    -- Zooms to FOV, telling the server when it changed
    local function SetFOV(FOV)
        State.FOV = FOV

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
            local Controller = State.MyController
            local Slew = Camera.GetSlew(State.FOV, Controller:GetZoomMin(), Controller:GetZoomMax(), Controller:GetSlewMin(), Controller:GetSlewMax())

            State.CamAng = Camera.SlewAngle(State.CamAng, x, y, Slew)
        end,

        OnZoom = function(delta)
            local MinFOV = State.MyController:GetZoomMin()
            local MaxFOV = State.MyController:GetZoomMax()
            local SpeedFOV = State.MyController:GetZoomSpeed()
            SetFOV(math.Clamp(State.FOV + delta * SpeedFOV, MinFOV, MaxFOV))
        end,

        Transmit = function()
            net.Start("ACF_Controller_CamData", true)
            net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
            net.WriteFloat(State.CamAng.pitch)
            net.WriteFloat(State.CamAng.yaw)
            net.WriteUInt(State.Mode, 2)
            net.SendToServer()
        end,

        GetView = function()
            if State.MyController:GetDisableAIOCam() then return end

            if not IsValid(LocalPlayer():GetVehicle()) then return end

            local PreOrbit = State.CamParent:LocalToWorld(State.CamOffset)
            local PostOrbit = PreOrbit - State.CamAng:Forward() * State.CamOrbit

            return {
                origin = WorldUnclip(PreOrbit, PostOrbit),
                angles = State.CamAng,
                fov = State.FOV,
                drawviewer = true,
                znear = Camera.GetZNear(State.FOV)
            }
        end,
    })

    return ActivateCamera
end