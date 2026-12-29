local TraceLine = util.TraceLine
local RecacheBindOutput = ENT.RecacheBindOutput

local OpticBinds = ENT.OPTIC_BINDS

local function Init(Entity)
	Entity.CamMode   = 0              -- Camera mode (from client)
	Entity.CamAng    = Angle(0, 0, 0) -- Camera angle (from client)
	Entity.CamOffset = Vector()        -- Camera offset (from client)
	Entity.CamOrbit  = 0              -- Camera orbit (from client)
end

-- Camera related
do
	local function ClampCamMode(Entity, CamMode)
		if CamMode == Entity.OPTIC_CAM then return IsValid(Entity:ACF_GetUserVar("OpticController")) and CamMode or 1 end -- Without one the first camera stands in, as on the client
		return math.Clamp(CamMode, 1, math.Clamp(Entity:GetCamCount(), 1, 3))
	end

	-- Switching the camera onto or off a linked optic controller's optics is the most recent input to whether it is active
	local function SetCamOptics(Entity, Optics)
		if IsValid(Entity.CamOptics) and Entity.CamOptics ~= Optics then Entity.CamOptics:SetAIOActive(Entity, false) end
		if Optics then Optics:SetAIOActive(Entity, true) end
		Entity.CamOptics = Optics
		Entity.CamLocked = false
	end

	local function ApplyCamMode(Entity, CamMode)
		CamMode = ClampCamMode(Entity, CamMode)
		Entity.CamMode = CamMode
		SetCamOptics(Entity, CamMode == Entity.OPTIC_CAM and Entity:ACF_GetUserVar("OpticController") or nil)
		local Slot = CamMode == Entity.OPTIC_CAM and 1 or CamMode -- The first camera stands in while the optic controller has no working optic
		Entity.CamOffset = Entity["GetCam" .. Slot .. "Offset"]()
		Entity.CamOrbit = Entity["GetCam" .. Slot .. "Orbit"]()
		Entity:SetCamParent(Entity["GetCam" .. Slot .. "Parent"]())
	end

	net.Receive("ACF_Controller_CamInfo", function(_, ply)
		local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
		local CamMode = net.ReadUInt(3)
		local Entity = Entity(EntIndex)
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end
		if Entity:GetDisableAIOCam() then return end
		ApplyCamMode(Entity, CamMode)
	end)

	-- The camera cycle key steps through the optic controller's optics before leaving them
	net.Receive("ACF_Controller_CycleOptic", function(_, ply)
		local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end
		if Entity:GetDisableAIOCam() then return end
		if IsValid(Entity.CamOptics) then Entity.CamOptics:CycleOptic() end
	end)

	net.Receive("ACF_Controller_OpticBind", function(_, ply)
		local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
		local Method = OpticBinds[net.ReadString()]
		if not Method then return end
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end
		local OpticController = Entity:ACF_GetUserVar("OpticController")
		-- Only while the driver is the one looking through it, not changing somebody else's view
		if IsValid(OpticController) and OpticController:GetNW2Entity("ACF_OpticViewer") == ply then OpticController[Method](OpticController) end
	end)

	net.Receive("ACF_Controller_CamData", function(_, ply)
		local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
		local CamAngPitch = net.ReadFloat()
		local CamAngYaw = net.ReadFloat()
		local CamMode = net.ReadUInt(3)
		local CamLocked = net.ReadBool() -- Whether an optic is point tracking
		local Entity = Entity(EntIndex)
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end
		if Entity:GetDisableAIOCam() then return end
		if not ACF.IsNumberFinite(CamAngPitch) or not ACF.IsNumberFinite(CamAngYaw) then return end
		Entity.CamAng = Angle(CamAngPitch, CamAngYaw, 0)
		Entity.CamLocked = CamLocked
		if Entity.CamMode ~= ClampCamMode(Entity, CamMode) then ApplyCamMode(Entity, CamMode) end
	end)

	net.Receive("ACF_Controller_Zoom", function(_, ply)
		local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
		local FOV = net.ReadFloat()
		local Entity = Entity(EntIndex)
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end
		if Entity:GetDisableAIOCam() then return end
		if FOV ~= FOV then return end
		local Optic = IsValid(Entity.CamOptics) and Entity.CamOptics.Optic -- Zooms within the optic's own settings
		FOV = math.Clamp(FOV, Optic and Optic.ZoomMin or Entity:GetZoomMin(), Optic and Optic.ZoomMax or Entity:GetZoomMax())
		Entity.FOV = FOV
		ply:SetFOV(FOV, 0, nil)
	end)

	local CamTraceConfig = { endpos = Vector(), output = {} } -- Reused, only HitPos is kept and every trace makes a new one
	function ENT:ProcessCameras(SelfTbl)
		if self:GetDisableAIOCam() then return end
		local CamAng = SelfTbl.CamAng or angle_zero
		RecacheBindOutput(self, SelfTbl, "CamAng", CamAng)
		RecacheBindOutput(self, SelfTbl, "CamIndex", SelfTbl.CamMode)

		local CamDir = CamAng:Forward()
		local CamOffset = SelfTbl.CamOffset or vector_origin
		local CamParent = IsValid(SelfTbl.CamParent) and SelfTbl.CamParent or self
		local CamPos = CamParent:LocalToWorld(CamOffset)
		local Optics = IsValid(SelfTbl.CamOptics) and SelfTbl.CamOptics or nil

		-- A camera looking through an optic controller starts at its optic's lens and turns its gimbal along the angle its view shows
		if Optics then
			if IsValid(Optics.Optic) then CamPos = Optics.Optic:GetLensPos(CamDir) end

			Optics:SetAIOAim(SelfTbl.Driver, CamDir, SelfTbl.CamLocked, SelfTbl.FOV, SelfTbl.Filter)
		end

		-- debugoverlay.Line(CamPos, CamPos + CamDir * 100, 0.1, Color(255, 0, 0), true)

		CamTraceConfig.start = CamPos
		CamTraceConfig.endpos:Set(CamDir)
		CamTraceConfig.endpos:Mul(99999)
		CamTraceConfig.endpos:Add(CamPos)
		CamTraceConfig.filter = SelfTbl.Filter or {self}
		TraceLine(CamTraceConfig)

		local HitPos = CamTraceConfig.output.HitPos or vector_origin
		self.HitPos = HitPos
		RecacheBindOutput(self, SelfTbl, "HitPos", HitPos)

		return CamPos, CamAng, HitPos
	end

	-- Cam related
	function ENT:AnalyzeCams()
		if self.UsesWireFilter then return end -- So we don't override the wire based filter

		-- Just get it from the contraption lol...
		local Filter = {self} -- Atleast filter the controller itself
		local Contraption = self:CFW_GetContraption()
		if Contraption ~= nil then
			-- And the contraption too if it's valid
			local LUT = Contraption.ents
			Filter = {}
			for v, _ in pairs(LUT) do
				if IsValid(v) then Filter[#Filter + 1] = v end
			end
		end
		self.Filter = Filter
		if not IsValid(self.CamParent) then
			self:SetCamParent(self)
		end
	end

	function ENT:SetCamParent(Parent)
		self.CamParent = Parent
		if SERVER then
			WireLib.TriggerOutput(self, "CamParent", Parent)
		end
	end

	ACF.RegisterControllerLink("acf_optic_controller", {
		Field = "OpticController",
		Single = true,
		OnLinked = function(Controller, Target)
			Controller:SetNW2Entity("ACF_OpticController", Target) -- Its driver's client adds the optics' view after the cameras
		end,
		OnUnlinked = function(Controller)
			Controller:SetNW2Entity("ACF_OpticController", NULL)
			if Controller.CamMode == Controller.OPTIC_CAM then ApplyCamMode(Controller, 1) end
		end,
	})
end

return Init