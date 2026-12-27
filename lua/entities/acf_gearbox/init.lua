AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

include("modules/spawning.lua")
include("modules/linking.lua")
include("modules/checks.lua")
include("modules/overlay.lua")
include("modules/commands.lua")

local ACF         	 = ACF
local Mobility    	 = ACF.Mobility
local Drivetrain  	 = Mobility.Drivetrain
local Utilities   	 = ACF.Utilities
local Clock       	 = Utilities.Clock
local WireIO      	 = Utilities.WireIO
local Clamp       	 = math.Clamp
local abs         	 = math.abs
local min         	 = math.min
local max         	 = math.max
-- Nm on each wheel, more than locks a heavy tank's wheels, so it only caps bad wire input
local MAX_BRAKE      = 1e6

local ENTITY         = FindMetaTable("Entity")

local IsEntityValid  = ACF.Optimizations.IsEntityValid

local ENT_ApplyBrakes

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

	ACF.AddInputAction("acf_gearbox", "Lock", function(Entity, Value)
		if not Entity.ClassData.CanLock then return end

		Entity.DiffLocked = Value ~= 0

		Entity:UpdateLinkHints() -- A locked differential doesn't lose its drive to a side linked to nothing
	end)

	ACF.AddInputAction("acf_gearbox", "Brake", function(Entity, Value)
		Entity.LBrake = Clamp(Value, 0, MAX_BRAKE)
		Entity.RBrake = Clamp(Value, 0, MAX_BRAKE)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Left Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.LBrake = Clamp(Value, 0, MAX_BRAKE)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Right Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.RBrake = Clamp(Value, 0, MAX_BRAKE)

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

	-- Any input may change its gearing or clutches, which its drivetrain doesn't read again unless flagged.
	-- Wrapped in the class's own table, so gearboxes that already cached it get this too.
	for Name, Action in pairs(ACF.GetInputActions("acf_gearbox")) do
		ACF.AddInputAction("acf_gearbox", Name, function(Entity, Value)
			Action(Entity, Value)

			Entity.ACF_GearingDirty = true
		end)
	end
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
	-- ACF.Mobility.Drivetrain decides the torque passed. The gearbox keeps its gearing current and records
	-- the result.

	--- A gear change takes its switch time before it is in gear again.
	function ENT:UpdateShift(SelfTbl)
		if SelfTbl.ChangeFinished < Clock.CurTime then
			SelfTbl.InGear = true
		end
	end

	function ENT:GetEfficiency(SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		local Health = SelfTbl.ACF.Health

		if not Health then return SelfTbl.RatedEfficiency end -- Its overlay updates before it's first activated

		-- Internal torque loss from damage
		local Loss = Clamp(((1 - 0.4) / 0.5) * ((Health / SelfTbl.ACF.MaxHealth) - 1) + 1, 0.4, 1)

		return Loss * SelfTbl.RatedEfficiency
	end

	function ENT:GetRatedEfficiency()
		return self.RatedEfficiency -- Undamaged, as a gearbox is sized for when it is whole
	end

	--- Ratio of the gear that multiplies torque most, ignoring double differential steering.
	function ENT:GetLowestRatio()
		local SelfTbl = self:GetTable()
		local Class   = SelfTbl.ClassData
		local Lowest  = math.huge

		for I = 1, SelfTbl.GearCount do
			local Gear = Class:GetGearBounds(SelfTbl, I)

			if Gear > 0 then Lowest = min(Lowest, Gear) end
		end

		return Lowest * abs(SelfTbl.FinalDrive)
	end

	--- Ratio of the gear the output turns fastest in.
	function ENT:GetHighestRatio()
		local SelfTbl = self:GetTable()
		local Class   = SelfTbl.ClassData
		local Highest = 0

		for I = 1, SelfTbl.GearCount do
			local _, Gear = Class:GetGearBounds(SelfTbl, I)

			Highest = max(Highest, Gear)
		end

		return Highest * abs(SelfTbl.FinalDrive)
	end

	--- @param Torque number
	--- @param Capped boolean
	--- @param LeftSlip boolean
	--- @param RightSlip boolean
	function ENT:RecordTorque(Torque, Capped, LeftSlip, RightSlip, SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		SelfTbl.TorqueOutput  = Torque
		SelfTbl.TotalReqTq    = Torque -- Read by acfTorqueOut
		SelfTbl.InputCapped   = Capped
		SelfTbl.LeftSlipping  = LeftSlip
		SelfTbl.RightSlipping = RightSlip

		-- Already queued for when the cooldown ends
		if SelfTbl.OverlayCooldown and SelfTbl.QueueOverlay then return end

		self:UpdateOverlay()
	end
end ----------------------------------------------------

do -- Braking ------------------------------------------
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

	-- Braking only has to keep the drivetrain stepping, which applies each side's brake torque to its wheels.
	-- An engine steps its own, but a gearbox without one has nothing else to. The chain runs while Braking is
	-- set, so relinking, a paste or a repair can't leave Brake set with no brakes working.
	function ENT_ApplyBrakes(self)
		local SelfTbl = ENTITY.GetTable(self)

		if not SelfTbl.Braking then return end
		-- Queued once per tick, however often braking starts
		if SelfTbl.LastBrake == Clock.CurTime then return end

		SelfTbl.LastBrake = Clock.CurTime

		if next(SelfTbl.ACF_LiveData.Wheels) then Drivetrain.Run(self, SelfTbl) end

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

			ACF.ReleaseWheelTorqueAxis(Wheel)
		end

		for Gearbox in pairs(self.GearboxIn) do
			Gearbox:Unlink(self)
		end

		timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
	end
end ----------------------------------------------------
