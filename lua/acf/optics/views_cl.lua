-- Views through the acf_optic an acf_optic_controller uses, aimed with the mouse like the AIO camera and zoomed with the scroll wheel within the optic's settings
-- Its PointTrack input holds the view on the point it aims at once the mouse rests, keeping that point while the vehicle moves and the mouse moves the point
-- Everything a view needs is networked on the controller and its optics, so the client can switch to or from one without asking the server
local ACF    = ACF
local Camera = ACF.Camera
local Optics = ACF.Optics
local MaxTraceLength = ACF.MaxTraceLength

do -- MARK: Optic views
	local Forward   = Vector(1, 0, 0)
	local LockDelay = 0.15 -- Seconds the mouse must rest before point tracking starts
	local LockTrace = {}
	local Filters   = {} -- Controller index -> the entities its traces pass through, sent to whoever looks through it

	local function DirToAngle(Dir)
		local Ang = Dir:Angle()

		return Angle(math.NormalizeAngle(Ang.p), Ang.y, 0)
	end

	--- @return vector|nil # The world point the controller's HitPos input aims at, nil while unwired or zero
	local function GetHitPos(Controller)
		local HitPos = Controller:GetNW2Vector("ACF_OpticHitPos", vector_origin)

		if not HitPos:IsZero() then return HitPos end
	end

	local VIEW = {}

	VIEW.__index = VIEW

	--- @return table # A view through the optic the controller uses, starting from the world angle Ang and FOV, or where the optic points zoomed out without them
	function Optics.NewView(Controller, Ang, FOV)
		local View = setmetatable({
			Controller = Controller,
			Optic      = nil, -- Looked through, set by GetOptic
			AimAng     = Ang, -- World angle the mouse slews, held still while the vehicle moves
			LookDir    = nil, -- Local direction shown, within the gimbal
			Angle      = Ang, -- World angle shown, refreshed by Update
			FOV        = FOV, -- Zoom picked with the scroll wheel
			Filter     = nil, -- Entities its traces pass through instead of the controller's Filter input, set by SetFilter
			LastSlew   = RealTime(),
			Settled    = false, -- Whether point tracking has tried to start since the mouse stopped
			LockPos    = nil, -- World point being tracked, nil while free
			Target     = nil, -- World point a client chip holds the view on, until the mouse slews
		}, VIEW)

		View:GetOptic()

		return View
	end

	--- Follows the controller onto the optic it uses, keeping the world angle and zooming within that optic's limits
	--- @return entity|nil # The optic looked through, nil while the controller has no working optic
	function VIEW:GetOptic()
		local Optic = self.Controller:GetOptic()

		if not IsValid(Optic) then return end
		if Optic == self.Optic then return Optic end

		self.Optic   = Optic
		self.LookDir = Optic:GetNW2Vector("ACF_OpticDir", Forward)
		self.AimAng  = self.AimAng or DirToAngle(Optic:LocalToWorldDir(self.LookDir)) -- Without an angle to start from, where the optic points
		self.Angle   = self.Angle or self.AimAng
		self.ShownFOV = nil -- Starts from the new optic's own zoom range
		self:SetFOV(self.FOV or self:Setting("ZoomMax"))

		return Optic
	end

	function VIEW:Setting(Name)
		return self.Optic:GetNW2Float("ACF_Optic" .. Name)
	end

	--- Zooms to FOV, within the optic's settings
	function VIEW:SetFOV(FOV)
		self.FOV = math.Clamp(FOV, self:Setting("ZoomMin"), self:Setting("ZoomMax"))
	end

	--- Zooms by a scroll of Delta notches
	function VIEW:Zoom(Delta)
		if Optics.HasChipFlag(self.Controller, "IgnoreZoom") then return end -- A client chip ignores the scroll wheel

		self:SetFOV(self.FOV + Delta * self:Setting("ZoomSpeed"))
	end

	--- @return number # The FOV zoomed to, which the controller's FOV input overrides while non-zero
	function VIEW:GetTargetFOV()
		local Forced = self.Controller:GetNW2Float("ACF_OpticFOV", 0)

		return Forced ~= 0 and Forced or self.FOV
	end

	--- @return number # The FOV shown, easing towards the zoom while the optic smooths it
	function VIEW:GetFOV()
		return self.ShownFOV or self:GetTargetFOV()
	end

	--- Eases the FOV shown towards the zoom, by the optic's smoothing as a time constant in seconds, or at once while it is 0
	function VIEW:UpdateFOV()
		local Target = self:GetTargetFOV()
		local Smooth = self:Setting("ZoomSmoothing")
		local Shown  = self.ShownFOV

		self.ShownFOV = (Smooth <= 0 or not Shown) and Target or Lerp(1 - math.exp(-FrameTime() / Smooth), Shown, Target)
	end

	--- @return vector|nil # The world point the view holds
	function VIEW:GetHeld()
		return self.Target or self.LockPos
	end

	--- Aims along the world angle Aim as the mouse does, letting go of a held point
	function VIEW:SetAim(Aim)
		local Optic = self.Optic
		local Local = Optic:WorldToLocalDir(Aim:Forward())
		local Clamp = ACF.ClampToCone(Local, self:Setting("Gimbal"))

		self.Target   = nil
		self.LockPos  = nil
		self.LastSlew = RealTime()
		self.Settled  = false

		-- So turning past the gimbal's limit doesn't wind the aim further out
		self.AimAng = rawequal(Clamp, Local) and Aim or DirToAngle(Optic:LocalToWorldDir(Clamp))
	end

	--- Holds the view on the world point Pos until the mouse slews, or lets go of it with nil
	function VIEW:SetTarget(Pos)
		if not Pos and self.Target then self.AimAng = DirToAngle(self.Target - self.Optic:GetPivot()) end

		self.Target   = Pos
		self.LockPos  = nil
		self.LastSlew = RealTime()
		self.Settled  = false
	end

	function VIEW:Slew(X, Y)
		local Optic = self.Optic

		if GetHitPos(self.Controller) then return end
		if Optics.HasChipFlag(self.Controller, "IgnoreMouse") then return end -- A client chip ignores the mouse

		-- Slewing turns on from the point it held
		local Held   = self:GetHeld()
		local Locked = self.LockPos ~= nil

		if Held then self.AimAng = DirToAngle(Held - Optic:GetPivot()) end

		local Slew = Camera.GetSlew(self:GetFOV(), self:Setting("ZoomMin"), self:Setting("ZoomMax"), self:Setting("SlewMin"), self:Setting("SlewMax"))

		self:SetAim(Camera.SlewAngle(self.AimAng, X, Y, Slew))

		-- While locked the mouse moves the held point, so each slew turns from the line towards it however the vehicle moves
		if Locked then self:Lock() end
	end

	--- Holds the point the view aims at, unless it aims at the sky
	function VIEW:Lock()
		local Dir = self.AimAng:Forward()

		self.Settled = true
		LockTrace.filter = self.Filter or Filters[self.Controller:EntIndex()] or { self.Optic } -- The optic alone until the controller's arrive
		LockTrace.start  = self.Optic:GetLensPos(Dir)
		LockTrace.endpos = LockTrace.start + Dir * MaxTraceLength

		local Result = util.TraceLine(LockTrace)

		if Result.Hit and not Result.HitSky then self.LockPos = Result.HitPos end
	end

	--- Makes the view's traces pass through the entities in Filter instead of the controller's Filter input, or goes back to it with nil
	function VIEW:SetFilter(Filter)
		self.Filter = Filter
	end

	net.Receive("ACF_Optic_Filter", function()
		local Index = net.ReadUInt(MAX_EDICT_BITS)

		Filters[Index] = net.ReadTable()
	end)

	-- Aiming at the sky keeps the direction instead, and turning the PointTrack input off lets go
	function VIEW:UpdateLock()
		local Optic = self.Optic

		if self.Target then return end

		if not self.Controller:GetNW2Bool("ACF_OpticPointTrack") then
			if self.LockPos then self.AimAng, self.LockPos = DirToAngle(self.LockPos - Optic:GetPivot()), nil end

			return
		end

		if self.Settled or RealTime() - self.LastSlew < LockDelay then return end

		self:Lock()
	end

	--- Once per frame: refreshes the angle shown, turned at once to the HitPos input, the lock or the mouse like the AIO camera
	--- @return angle # The world angle shown
	function VIEW:Update()
		local Optic = self.Optic

		self:UpdateFOV()
		self:UpdateLock()

		-- The HitPos input's point comes before the lock, both worked out every frame from the optic as drawn so the hull moving doesn't shake the view
		local Point = GetHitPos(self.Controller) or self:GetHeld()
		local Dir   = Point and (Point - Optic:GetPivot()):GetNormalized() or self.AimAng:Forward()
		local Local = Optic:WorldToLocalDir(Dir)

		self.LookDir = ACF.ClampToCone(Local, self:Setting("Gimbal"))

		-- Within the gimbal the mouse's own angle is shown, as the AIO camera does
		if not Point and rawequal(self.LookDir, Local) then
			self.Angle = self.AimAng
		else
			self.Angle = DirToAngle(Optic:LocalToWorldDir(self.LookDir))
		end

		return self.Angle
	end

	--- @return table # The CalcView table showing this view, after Update
	function VIEW:GetCalcView()
		local ViewFOV = self:GetFOV()

		return {
			origin     = self.Optic:GetLensPos(self.Angle:Forward()),
			angles     = self.Angle,
			fov        = ViewFOV,
			drawviewer = true,
			znear      = Camera.GetZNear(ViewFOV),
		}
	end

	--- Writes whether the view holds a point and the world angle it shows, after Update, into the net message being built
	function VIEW:WriteAim()
		net.WriteBool(self:GetHeld() ~= nil)
		net.WriteFloat(self.Angle.p)
		net.WriteFloat(self.Angle.y)
	end
end

do -- MARK: Standalone camera
	-- An optic controller with its Active input on takes over its linked seat's driver, or its owner without a seat
	local View -- Of the controller whose Active input gave it the local player's camera

	--- @return entity|nil # The optic controller whose standalone camera the server gave the local player
	local function GetStandalone()
		local Player = LocalPlayer()

		for Controller in pairs(Optics.Controllers) do
			if Controller:GetNW2Bool("ACF_OpticCamera") and Controller:GetNW2Entity("ACF_OpticViewer") == Player then return Controller end
		end
	end

	--- Hands the local player's camera to the optic controller, or back to the other cameras with nil
	local function SetCamera(Entity)
		if not Entity then View = nil return end

		local Time = Entity:GetNW2Float("ACF_OpticActiveTime")

		if not View or View.Controller ~= Entity then
			View = Optics.NewView(Entity)
		elseif View.Time == Time then
			return
		end

		View.Time = Time
		Camera.Pick("Optic") -- The Active input turning on is the most recent input
	end

	timer.Create("ACF Optic Camera", 0.1, 0, function()
		if IsValid(LocalPlayer()) then SetCamera(GetStandalone()) end
	end)

	--- Camera sources that look through an optic give its view with GetOpticView()
	--- @return table|nil # The view through an optic the local player's camera shows, standalone or an AIO camera's
	function Optics.GetCameraView()
		local Source = Camera.GetActive()

		return Source and Source.GetOpticView and Source.GetOpticView() or nil
	end

	--- @return boolean # Whether the final view about to be drawn, as RenderScene gives it, is the one the optic asked for
	function Optics.IsOpticView(Origin, Angles, FOV)
		local View = Optics.GetCameraView()

		if not View then return false end

		local Shown = View:GetCalcView()
		local Wide  = math.deg(math.atan(math.tan(math.rad(Shown.fov) * 0.5) * ScrW() / ScrH() * 0.75)) * 2 -- The engine widens a 4:3 FOV to the screen

		return Origin:DistToSqr(Shown.origin) < 4
			and math.abs(FOV - Wide) < 1
			and math.abs(math.AngleDifference(Angles.p, Shown.angles.p)) < 1
			and math.abs(math.AngleDifference(Angles.y, Shown.angles.y)) < 1
	end

	Camera.Register("Optic", {
		IsActive     = function() return View ~= nil and IsValid(View.Controller) and View:GetOptic() ~= nil end,
		GetOpticView = function() return View end,
		OnMouse      = function(X, Y) View:Slew(X, Y) end,
		OnZoom       = function(Delta) View:Zoom(Delta) end,

		Transmit = function()
			net.Start("ACF_Optic_Aim", true)
			net.WriteUInt(View.Controller:EntIndex(), MAX_EDICT_BITS)
			View:WriteAim()
			net.WriteFloat(View.FOV)
			net.SendToServer()
		end,

		GetView = function()
			View:Update()

			return View:GetCalcView()
		end,
	})
end

do -- MARK: Client chip controls
	-- What client chips of an acf_optic_controller's owner control on it: its server inputs, and flags that ignore the player's own mouse or scroll wheel
	local Sent  = {} -- Controller -> input name -> { Value, Time } last sent, so a chip setting an input every frame doesn't flood the server
	local Flags = {} -- Controller -> flag name -> true, such as IgnoreMouse and IgnoreZoom

	--- Sets the optic controller's Active, PointTrack, FLIR or NVG input on the server, as the most recent input to it
	function Optics.SendInput(Optic, Name, Value)
		local Inputs = Sent[Optic] or {}
		local Last   = Inputs[Name]
		local Now    = RealTime()

		if Last and Last.Value == Value and Now - Last.Time < 0.25 then return end

		Inputs[Name] = { Value = Value, Time = Now }
		Sent[Optic]  = Inputs
		net.Start("ACF_Optic_Input")
		net.WriteUInt(Optic:EntIndex(), MAX_EDICT_BITS)
		net.WriteString(Name)
		net.WriteBool(Value)
		net.SendToServer()
	end

	function Optics.SetChipFlag(Optic, Name, Value)
		local Set = Flags[Optic] or {}

		Set[Name]    = Value or nil
		Flags[Optic] = Set
	end

	function Optics.ClearChipFlags(Optic)
		Flags[Optic] = nil
	end

	--- @return boolean # Whether a client chip set the flag Name on the optic controller
	function Optics.HasChipFlag(Optic, Name)
		local Set = Flags[Optic]

		return Set ~= nil and Set[Name] == true
	end

	hook.Add("EntityRemoved", "ACF Optic Chip Controls", function(Entity)
		Sent[Entity]  = nil
		Flags[Entity] = nil
	end)
end
