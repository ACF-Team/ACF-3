AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

include("modules/spawning.lua")
include("modules/linking.lua")
include("modules/checks.lua")
include("modules/overlay.lua")

-- Local variables ---------------------------------

local ACF         	 = ACF
local Utilities   	 = ACF.Utilities
local Clock       	 = Utilities.Clock
local WireIO      	 = Utilities.WireIO
local Clamp       	 = math.Clamp
local abs         	 = math.abs
local min         	 = math.min
local max         	 = math.max

local ENTITY         = FindMetaTable("Entity")
local VECTOR         = FindMetaTable("Vector")
local PHYSOBJ        = FindMetaTable("PhysObj")

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid

local ENT_ApplyBrakes

local function CalcWheel(Entity, Link, Wheel, SelfWorld)
	local EntityTable = ENTITY.GetTable(Entity)

	local WheelPhys   = ENTITY.GetPhysicsObject(Wheel)
	local WorldAxis   = PHYSOBJ.LocalToWorldVector(WheelPhys, Link.Axis)
	local BaseRPM     = VECTOR.Dot(PHYSOBJ.GetAngleVelocity(WheelPhys), Link.Axis) - VECTOR.Dot(SelfWorld, WorldAxis)
	local GearRatio   = EntityTable.GearRatio
	Link.Vel = BaseRPM

	-- Reused by the link when it applies torque to the wheel later in the tick
	Link.Phys      = WheelPhys
	Link.WorldAxis = WorldAxis

	if GearRatio == 0 then return 0 end

	-- Reported BaseRPM is in angle per second and in the wrong direction, so we convert and add the gear ratio
	return BaseRPM / GearRatio / -6
end

-- A vehicle's physics object and spin, read once per tick for all of its gearboxes as they come right after each other
local function GetBoxSpin(Cache, Box)
	if Cache.Box ~= Box or Cache.Time ~= Clock.CurTime then
		local Phys = ENTITY.GetPhysicsObject(Box)

		Cache.Box  = Box
		Cache.Time = Clock.CurTime
		Cache.Phys = Phys
		Cache.Spin = IsPhysObjValid(Phys) and PHYSOBJ.LocalToWorldVector(Phys, PHYSOBJ.GetAngleVelocity(Phys)) or nil
	end

	return Cache.Phys, Cache.Spin
end

do -- Inputs -------------------------------------------
	local function SetCanApplyBrakes(Gearbox)
		local CanApply = Gearbox.LBrake ~= 0 or Gearbox.RBrake ~= 0

		if CanApply ~= Gearbox.Braking then
			Gearbox.Braking = CanApply

			ENT_ApplyBrakes(Gearbox)
		end
	end

	ACF.AddInputAction("acf_gearbox", "Gear", function(Entity, Value)
		if Entity.Automatic then
			Entity:ChangeDrive(Value)
		else
			Entity:ChangeGear(Value)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Gear Up", function(Entity, Value)
		if not tobool(Value) then return end

		if Entity.Automatic then
			Entity:ChangeDrive(Entity.Drive + 1)
		else
			Entity:ChangeGear(Entity.Gear + 1)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Gear Down", function(Entity, Value)
		if not tobool(Value) then return end

		if Entity.Automatic then
			Entity:ChangeDrive(Entity.Drive - 1)
		else
			Entity:ChangeGear(Entity.Gear - 1)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Clutch", function(Entity, Value)
		Entity.LClutch = Clamp(1 - Value, 0, 1)
		Entity.RClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Left Clutch", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.LClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Right Clutch", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.RClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Brake", function(Entity, Value)
		Entity.LBrake = Clamp(Value, 0, 10000)
		Entity.RBrake = Clamp(Value, 0, 10000)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Left Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.LBrake = Clamp(Value, 0, 10000)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Right Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.RBrake = Clamp(Value, 0, 10000)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "CVT Ratio", function(Entity, Value)
		if not Entity.CVT then return end

		if Entity.GearboxRealisticRatio and Value ~= 0 then Value = 1 / Value end
		Entity.CVTRatio = Value ~= 0 and Clamp(Value, ACF.MinCVTRatioLegacy, ACF.MaxCVTRatioLegacy) or Value
	end)

	ACF.AddInputAction("acf_gearbox", "Steer Rate", function(Entity, Value)
		if not Entity.DoubleDiff then return end

		Entity.SteerRate = Clamp(Value, -1, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Hold Gear", function(Entity, Value)
		if not Entity.Automatic then return end

		Entity.Hold = tobool(Value)
	end)

	ACF.AddInputAction("acf_gearbox", "Shift Speed Scale", function(Entity, Value)
		if not Entity.Automatic then return end

		Entity.ShiftScale = Clamp(Value, 0.1, 1.5)
	end)
end ----------------------------------------------------

do -- Gear Shifting ------------------------------------
	local Sounds = Utilities.Sounds

	-- Handles gearing for automatic gearboxes. 0 = Neutral, 1 = Drive, 2 = Reverse
	function ENT:ChangeDrive(Value)
		Value = Clamp(math.floor(Value), 0, 2)

		if self.Drive == Value then return end

		self.Drive = Value

		self:ChangeGear(Value == 2 and self.GearCount or Value)
	end

	function ENT:SendRatio()
		self.LastRatio = self.GearRatio

		local Ratio = ACF.ConvertGearRatio(self.GearRatio, self.GearboxRealisticRatio, ACF.GearRatioDecimals)

		WireIO.TriggerOutput(self, "Ratio", Ratio)
	end

	function ENT:ChangeGear(Value)
		Value = Clamp(math.floor(Value), self.MinGear, self.GearCount)

		if self.Gear == Value then return end

		self.Gear           = Value
		self.InGear         = false
		self.GearRatio      = self.Gears[Value] * self.FinalDrive
		self.ChangeFinished = Clock.CurTime + self.SwitchTime

		local SoundPath  = self.SoundPath

		if SoundPath ~= "" then
			local Pitch = self.SoundPitch and Clamp(self.SoundPitch * 100, 0, 255) or 100
			local Volume = self.SoundVolume or 0.5

			Sounds.SendSound(self, SoundPath, 70, Pitch, Volume)
		end

		WireIO.TriggerOutput(self, "Current Gear", Value)

		self:SendRatio()
	end
end ----------------------------------------------------

do -- Movement -----------------------------------------
	local deg         = math.deg

	local DriveCache  = {}

	function ENT:Calc(InputRPM, InputInertia)
		local SelfTbl = self:GetTable()
		if not ACF.IsOperational(self, SelfTbl) then return 0 end
		if SelfTbl.LastActive == Clock.CurTime then return SelfTbl.TorqueOutput end

		if SelfTbl.ChangeFinished < Clock.CurTime then
			SelfTbl.InGear = true
		end

		local BoxPhys, SelfWorld = GetBoxSpin(DriveCache, self:GetAncestor())
		local Gear = SelfTbl.Gear

		if SelfTbl.CVT and Gear == 1 then
			local Gears = SelfTbl.Gears

			if SelfTbl.CVTRatio > 0 then
				Gears[1] = SelfTbl.CVTRatio
			else
				local MinRPM  = SelfTbl.MinRPM
				Gears[1] = Clamp((InputRPM - MinRPM) / (SelfTbl.MaxRPM - MinRPM), 0.05, 1)
			end

			local GearRatio = Gears[1] * SelfTbl.FinalDrive
			SelfTbl.GearRatio = GearRatio

			if SelfTbl.LastRatio ~= GearRatio then self:SendRatio() end
		end

		if SelfTbl.Automatic and SelfTbl.Drive == 1 and SelfTbl.InGear then
			local PhysVel = BoxPhys:GetVelocity():Length()

			if not SelfTbl.Hold and Gear ~= SelfTbl.MaxGear and PhysVel > (SelfTbl.ShiftPoints[Gear] * SelfTbl.ShiftScale) then
				self:ChangeGear(Gear + 1)
			elseif PhysVel < (SelfTbl.ShiftPoints[Gear - 1] * SelfTbl.ShiftScale) then
				self:ChangeGear(Gear - 1)
			end
		end

		local TorqueOutput = 0
		local TotalReqTq = 0
		local LClutch = SelfTbl.LClutch
		local RClutch = SelfTbl.RClutch
		local GearRatio = SelfTbl.GearRatio

		if GearRatio == 0 then return 0 end

		for Ent, Link in pairs(SelfTbl.ACF_LiveData.GearboxOut) do
			local Clutch = Link.Side == 0 and LClutch or RClutch

			Link.ReqTq = 0

			if not Ent.Disabled then
				local Inertia = 0

				if GearRatio ~= 0 then
					Inertia = InputInertia / GearRatio
				end

				Link.ReqTq = abs(Ent:Calc(InputRPM * GearRatio, Inertia) * GearRatio) * Clutch
				TotalReqTq = TotalReqTq + abs(Link.ReqTq)
			end
		end

		local DoubleDiff = SelfTbl.DoubleDiff
		local SteerRate  = SelfTbl.SteerRate

		for Wheel, Link in pairs(SelfTbl.ACF_LiveData.Wheels) do
			Link.ReqTq = 0

			if GearRatio ~= 0 then
				local RPM = CalcWheel(self, Link, Wheel, SelfWorld)
				local Clutch = Link.Side == 0 and LClutch or RClutch
				local OnRPM = ((InputRPM > 0 and RPM < InputRPM) or (InputRPM < 0 and RPM > InputRPM))

				if Clutch > 0 and OnRPM then
					local Multiplier = 1

					if DoubleDiff and SteerRate ~= 0 then
						local Rate = SteerRate * 2

						-- this actually controls the RPM of the wheels, so the steering rate is correct
						if Link.Side == 0 then
							Multiplier = min(0, Rate) + 1
						else
							Multiplier = -max(0, Rate) + 1
						end
					end

					if abs(InputRPM * Multiplier) > abs(RPM) then -- removing this check causes the wheels to constantly invert their rotation
						Link.ReqTq = (InputRPM * Multiplier - RPM) * InputInertia * Clutch
						TotalReqTq = TotalReqTq + abs(Link.ReqTq)
					end
				end
			end
		end

		for Effector, Link in pairs(SelfTbl.ACF_LiveData.Effectors) do
			local Clutch = Link.Side == 0 and LClutch or RClutch

			Link.ReqTq = 0

			if not Effector.Disabled then
				local Inertia = 0

				if GearRatio ~= 0 then
					Inertia = InputInertia / GearRatio
				end

				Link.ReqTq = abs(Effector:Calc(InputRPM * GearRatio, Inertia) * GearRatio) * Clutch
				TotalReqTq = TotalReqTq + abs(Link.ReqTq)
			end
		end

		SelfTbl.TotalReqTq = TotalReqTq
		TorqueOutput = min(TotalReqTq, SelfTbl.MaxTorque)

		-- Sampled by the clock to tell when the torque rating keeps holding the vehicle back
		SelfTbl.LoadTicks = (SelfTbl.LoadTicks or 0) + 1
		if TotalReqTq > SelfTbl.MaxTorque then SelfTbl.CappedTicks = (SelfTbl.CappedTicks or 0) + 1 end
		SelfTbl.TorqueOutput = TorqueOutput

		self:UpdateOverlay()

		return TorqueOutput
	end

	function ENT:Act(Torque, DeltaTime, MassRatio, FlyRPM)
		local SelfTbl = ENTITY.GetTable(self)
		if not ACF.IsOperational(self, SelfTbl) then return end

		if Torque == 0 then
			SelfTbl.LastActive = Clock.CurTime
			return
		end

		DriveCache.Box = nil -- Torque changes the vehicle's spin

		local Loss = Clamp(((1 - 0.4) / 0.5) * ((SelfTbl.ACF.Health / SelfTbl.ACF.MaxHealth) - 1) + 1, 0.4, 1) -- Internal torque loss from damage
		local Slop = SelfTbl.Automatic and 0.9 or 1 -- Internal torque loss from inefficiency
		local ReactTq = 0
		-- Calculate the ratio of total requested torque versus what's available, and then multiply it by the current gear ratio
		local AvailTq = 0
		local GearRatio = SelfTbl.GearRatio

		if Torque ~= 0 and GearRatio ~= 0 then
			AvailTq = min(abs(Torque) / SelfTbl.TotalReqTq, 1) / GearRatio * -(-Torque / abs(Torque)) * Loss * Slop
		end

		for Ent, Link in pairs(SelfTbl.ACF_LiveData.GearboxOut) do
			Link:TransferGearbox(Ent, Link.ReqTq * AvailTq, DeltaTime, MassRatio, FlyRPM)
			--Ent:Act(Link.ReqTq * AvailTq, DeltaTime, MassRatio)
		end

		local Braking = SelfTbl.Braking
		local DriverCrewMod = SelfTbl.DriverCrewMod or 1

		for Ent, Link in pairs(SelfTbl.ACF_LiveData.Wheels) do
			-- If the gearbox is braking, always
			if not Braking or not Link.IsBraking then
				-- Applied here, not to AvailTq, so gearbox-to-gearbox transfer stays unaffected
				local WheelTorque = Link.ReqTq * AvailTq * DriverCrewMod
				ReactTq = ReactTq + WheelTorque

				Link:TransferWheel(Ent, WheelTorque, DeltaTime)
				--ActWheel(Link, Ent, WheelTorque, DeltaTime)
			end
		end

		if ReactTq ~= 0 then
			local BoxPhys = ENTITY.GetPhysicsObject(ENTITY.GetAncestor(self))

			if IsPhysObjValid(BoxPhys) then
				local RightDir = ENTITY.GetRight(self)
				VECTOR.Mul(RightDir, Clamp(2 * deg(ReactTq * MassRatio) * DeltaTime, -500000, 500000))
				PHYSOBJ.ApplyTorqueCenter(BoxPhys, RightDir)
			end
		end

		for Effector, Link in pairs(SelfTbl.ACF_LiveData.Effectors) do
			Link:TransferEffector(Effector, Link.ReqTq * AvailTq * DriverCrewMod, DeltaTime, MassRatio, FlyRPM)
		end

		SelfTbl.LastActive = Clock.CurTime
	end
end ----------------------------------------------------

do -- Braking ------------------------------------------
	local BrakeCache    = {}
	local AngleVelocity = Vector()

	local function BrakeWheel(Link, Brake)
		local Phys      = Link.Phys -- Just set by CalcWheel
		local AntiSpazz = 1

		if not PHYSOBJ.IsMotionEnabled(Phys) then return end -- skipping entirely if its frozen

		if Brake > 100 then
			local Overshot = abs(Link.LastVel - Link.Vel) > abs(Link.LastVel) -- Overshot the brakes last tick?
			local Rate     = Overshot and 0.2 or 0.002 -- If we overshot, cut back agressively, if we didn't, add more brakes slowly

			Link.AntiSpazz = (1 - Rate) * Link.AntiSpazz + (Overshot and 0 or Rate) -- Low pass filter on the antispazz

			AntiSpazz = min(Link.AntiSpazz * 10000 / Brake, 1) -- Anti-spazz relative to brake power
		end

		Link.LastVel = Link.Vel

		VECTOR.Set(AngleVelocity, Link.Axis)
		VECTOR.Mul(AngleVelocity, -Link.Vel * AntiSpazz * Brake * 0.01)

		PHYSOBJ.AddAngleVelocity(Phys, AngleVelocity)
	end

	-- Gearboxes that keep braking next tick, which share one timer
	local Queue, Running, QueueCount = {}, {}, 0

	local function RunQueue()
		local Count = QueueCount

		Queue, Running, QueueCount = Running, Queue, 0

		for I = 1, Count do
			local Gearbox = Running[I]
			Running[I] = nil

			if IsEntityValid(Gearbox) then ProtectedCall(ENT_ApplyBrakes, Gearbox) end
		end
	end

	function ENT_ApplyBrakes(self) -- This is just for brakes
		local SelfTbl = ENTITY.GetTable(self)

		if SelfTbl.Disabled then return end -- Illegal brakes man
		if not SelfTbl.Braking then return end -- Kills the whole thing if its not supposed to be running
		if not next(SelfTbl.ACF_LiveData.Wheels) then return end -- No brakes for the non-wheel users
		if SelfTbl.LastBrake == Clock.CurTime then return end -- Don't run this twice in a tick

		local _, SelfWorld = GetBoxSpin(BrakeCache, ENTITY.GetAncestor(self))
		if not SelfWorld then return end -- Fixes an issue I had where deleting a contraption while driving it threw an error

		for Wheel, Link in pairs(SelfTbl.ACF_LiveData.Wheels) do
			local Brake = Link.Side == 0 and SelfTbl.LBrake or SelfTbl.RBrake

			if Brake > 0 then -- regular ol braking
				Link.IsBraking = true
				CalcWheel(self, Link, Wheel, SelfWorld) -- Updating the link velocity
				BrakeWheel(Link, Brake)
			else
				Link.IsBraking = false
			end
		end

		SelfTbl.LastBrake = Clock.CurTime

		if QueueCount == 0 then timer.Simple(Clock.DeltaTime, RunQueue) end

		QueueCount = QueueCount + 1
		Queue[QueueCount] = self
	end
	ENT.ApplyBrakes = ENT_ApplyBrakes
end ----------------------------------------------------

do -- Miscellaneous ------------------------------------
	function ENT:Enable()
		if self.Automatic then
			self:ChangeDrive(self.OldGear)
		else
			self:ChangeGear(self.OldGear)
		end

		self.OldGear = nil

		self:UpdateOverlay()
	end

	function ENT:Disable()
		self.OldGear = self.Automatic and self.Drive or self.Gear

		if self.Automatic then
			self:ChangeDrive(0)
		else
			self:ChangeGear(0)
		end

		self:UpdateOverlay()
	end

	function ENT:GetCost()
		local SelfTbl = self:GetTable()

		return ACF.GetGearboxCost(SelfTbl.ClassData, SelfTbl.MaxTorque, SelfTbl.MaxGear)
	end

	-- Prevent people from changing bodygroup
	function ENT:CanProperty(_, Property)
		return Property ~= "bodygroups"
	end

	-- Remove-only teardown. Captured by AutoRegisterV2 as OrigOnRemove; the generated OnRemove runs
	-- ACF_OnEntityLast (which fires the gearbox class' OnLast) + WireLib cleanup around this.
	function ENT:OnRemove(IsFullUpdate)
		if IsFullUpdate then return end

		for Engine in pairs(self.Engines) do
			self:Unlink(Engine)
		end

		for Wheel in pairs(self:ACF_GetUserVar("Wheels") or {}) do
			self:Unlink(Wheel)

			-- Only when no other gearbox drives it, since a defined axis is shared by all of a wheel's gearboxes
			if IsValid(Wheel) and Wheel.ACF_TorqueAxis and not next(Wheel.ACF_Gearboxes or {}) then
				ACF.SetWheelTorqueAxis(Wheel, nil)
			end
		end

		for Gearbox in pairs(self.GearboxIn) do
			Gearbox:Unlink(self)
		end

		timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
	end
end ----------------------------------------------------
