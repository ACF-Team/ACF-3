local Clock = ACF.Utilities.Clock
local RecacheBindOutput = ENT.RecacheBindOutput
local GetBindState = ENT.GetBindState

local function Init(Entity)
	Entity.GearboxEnds          = {}   -- Gearboxes connected to a wheel
	Entity.GearboxIntermediates = {}   -- Or otherwise
	Entity.Reversers            = {}   -- Gearboxes shifted to reverse the wheels, each to its reverse gear
	Entity.DriveGearboxes       = {}   -- Gearboxes the controller shifts between neutral, forward and reverse
	Entity.Wheels               = {}   -- Wheels
	Entity.Engines              = {}   -- Engines
	-- End gearboxes driving left wheels, each with the input name prefixes ("Left ", "Right " or none) of
	-- its outputs that do
	Entity.LeftGearboxes        = {}
	Entity.RightGearboxes       = {}   -- Same for the right wheels
	Entity.LeftWheels           = {}   -- Wheels connected to the left drive wheel
	Entity.RightWheels          = {}   -- Wheels connected to the right drive wheel
	Entity.DoubleDiffs          = {}   -- Double differentials splitting left from right, each with the sign of Steer Rate that slows its left side
	Entity.ControllerWelds      = {}   -- Keep track of the welds we created
	Entity.SteerPlatesSorted    = {}   -- Steer plates sorted by their position
	Entity.SteerPhysicsObjects  = {}   -- Steering physics objects
	Entity.SteerAngles          = {}   -- Current yaw of each steer plate, degrees
	Entity.SteerPercents        = {}   -- SteerPercent1 to 4, reread each steering update
	Entity.GearboxEndCount      = 1    -- Number of endpoint gearboxes
	Entity.Speed                = 0
end

-- Drivetrain related
do
	local CLUTCH_FLOW = 0
	local CLUTCH_BLOCK = 1
	local PARK_GRACE = 0.15 -- Seconds with no key held before parking, as changing keys can leave a tick or two with none

	--- Creates/Removes weld constraints from the Left/Right Wheels to baseplate or between them.
	local function SetLatches(SelfTbl, Engage)
		if SelfTbl:GetDisableWeldBrake() == 1 then return end
		for Wheel in pairs(SelfTbl.Wheels) do
			local AlreadyHasWeld = SelfTbl.ControllerWelds[Wheel]
			if Engage and not AlreadyHasWeld then
				SelfTbl.ControllerWelds[Wheel] = constraint.Weld(SelfTbl.ACF_LiveData.Baseplate, Wheel, 0, 0, 0, true, true)
			elseif not Engage and AlreadyHasWeld then
				SelfTbl.ControllerWelds[Wheel]:Remove()
				SelfTbl.ControllerWelds[Wheel] = nil
			end
		end
	end

	-- Sets an input for an entity, if it exists and the value has changed since last time.
	local function TriggerSafe(SelfTbl, Entity, Name, Value)
		if not IsValid(Entity) then return end
		-- Such as Brake on a dual clutch gearbox, which only has Left and Right Brake
		if Entity.Inputs and not Entity.Inputs[Name] then return end
		if not SelfTbl.LastInputs then SelfTbl.LastInputs = {} end
		if not SelfTbl.LastInputs[Entity] then SelfTbl.LastInputs[Entity] = {} end
		if SelfTbl.LastInputs[Entity][Name] ~= Value then
			SelfTbl.LastInputs[Entity][Name] = Value
			Entity:TriggerInput(Name, Value)
		end
	end

	local function SetAll(SelfTbl, TblName, Name, Value)
		for Entity in pairs(SelfTbl[TblName]) do TriggerSafe(SelfTbl, Entity, Name, Value) end
	end

	-- Puts the drive gearboxes in neutral (0), forward (1) or reverse (2). Those that aren't reversers stay in 1
	local function SetDriveGear(SelfTbl, Drive, SkipEnds)
		for Gearbox in pairs(SelfTbl.DriveGearboxes) do
			if not (SkipEnds and SelfTbl.GearboxEnds[Gearbox]) then
				TriggerSafe(SelfTbl, Gearbox, "Gear", Drive == 2 and (SelfTbl.Reversers[Gearbox] or 1) or Drive)
			end
		end
	end

	-- Turns one side's end gearboxes forward or backward
	local function SetSideGear(SelfTbl, Gearboxes, Reverse)
		for Gearbox in pairs(Gearboxes) do
			if IsValid(Gearbox) then
				TriggerSafe(SelfTbl, Gearbox, "Gear", Reverse and Gearbox.ClassData:GetReverseGear(Gearbox) or 1)
			end
		end
	end

	-- Sets an input on one side's end gearboxes: on each of their outputs driving that side, or once on the
	-- whole gearbox
	local function SetSide(SelfTbl, Gearboxes, Name, Value, NotSided)
		for Gearbox, Outputs in pairs(Gearboxes) do
			if NotSided then
				TriggerSafe(SelfTbl, Gearbox, Name, Value)
			else
				for Output in pairs(Outputs) do
					TriggerSafe(SelfTbl, Gearbox, Output .. Name, Value)
				end
			end
		end
	end

	local function SetLeft(SelfTbl, Name, Value, NotSided)
		SetSide(SelfTbl, SelfTbl.LeftGearboxes, Name, Value, NotSided)
	end

	local function SetRight(SelfTbl, Name, Value, NotSided)
		SetSide(SelfTbl, SelfTbl.RightGearboxes, Name, Value, NotSided)
	end

	-- Positive turns left
	local function SetDoubleDiffs(SelfTbl, Rate)
		for Gearbox, Sign in pairs(SelfTbl.DoubleDiffs) do TriggerSafe(SelfTbl, Gearbox, "Steer Rate", Rate * Sign) end
	end

	-- A setting that follows the vehicle's speed from its Low value to its Top one. Held at them outside the
	-- speed range, where extrapolating could even flip the steering.
	local function BySpeed(Entity, Speed, Low, Top)
		local MinSpeed, MaxSpeed = Entity:GetSpeedLow(), Entity:GetSpeedTop()

		if MinSpeed == MaxSpeed then return Low end

		return math.Clamp(math.Remap(Speed, MinSpeed, MaxSpeed, Low, Top), math.min(Low, Top), math.max(Low, Top))
	end

	-- For Brake Strength in percent: 100 is the torque that locks each wheel at a friction of 1, with the vehicle's
	-- whole weight shared over its linked wheels and the largest one's radius. Gearbox brakes take Nm.
	local function UpdateBrakeScale(SelfTbl)
		local Baseplate     = SelfTbl.ACF_LiveData.Baseplate
		local Radius, Count = 0, 0

		-- Radii are measured once per analysis, which builds a new Wheels table
		if SelfTbl.RadiusFor ~= SelfTbl.Wheels then SelfTbl.RadiusFor, SelfTbl.RadiusOf = SelfTbl.Wheels, {} end

		local RadiusOf = SelfTbl.RadiusOf

		for Wheel in pairs(SelfTbl.Wheels) do
			if IsValid(Wheel) then
				local Own = RadiusOf[Wheel] or ACF.Mobility.Estimates.GetWheelRadius(Wheel)

				RadiusOf[Wheel] = Own
				Radius          = math.max(Radius, Own)
				Count           = Count + 1
			end
		end

		if Count == 0 or not IsValid(Baseplate) then
			SelfTbl.BrakeScale = 0

			return
		end

		local Mass    = ACF.Contraption.UpdateMassRatio(Baseplate).ACF_TotalMass
			or Baseplate:GetPhysicsObject():GetMass()
		local Gravity = physenv.GetGravity():Length() * ACF.InchToMeter

		SelfTbl.BrakeScale = Mass * Gravity * Radius / (Count * 100)
	end

	-- Nm on each wheel, from a Brake Strength in the controller's Brake Unit
	local function GetBrakeTorque(Entity, SelfTbl, BrakeStrength)
		if Entity:GetBrakeUnit() == 1 then return BrakeStrength end
		if not SelfTbl.BrakeScale then UpdateBrakeScale(SelfTbl) end

		return BrakeStrength * SelfTbl.BrakeScale
	end

	-- Locks or releases the brake on both sides. When locking, also blocks the clutches and engages the weld latches
	local function SetParkingBrake(SelfTbl, State, Torque)
		Torque = State and Torque or 0

		SetLeft(SelfTbl, "Brake", Torque) SetRight(SelfTbl, "Brake", Torque)
		-- Differentials HAVE TO BE DIFFERENT
		SetLeft(SelfTbl, "Brake", Torque, true) SetRight(SelfTbl, "Brake", Torque, true)

		if State then
			SetLeft(SelfTbl, "Clutch", CLUTCH_BLOCK) SetRight(SelfTbl, "Clutch", CLUTCH_BLOCK)
			SetLatches(SelfTbl, true)
		end
	end

	--- Steer a plate left or right
	local function SetSteerPlate(SelfTbl, BasePlate, SteerPlate, TURN_ANGLE, TURN_RATE)
		local TURN = SelfTbl.SteerAngles[SteerPlate] or 0
		TURN = TURN + math.Clamp(TURN_ANGLE - TURN, -TURN_RATE, TURN_RATE)
		SelfTbl.SteerAngles[SteerPlate] = TURN
		SteerPlate:SetAngles(BasePlate:LocalToWorldAngles(Angle(0, TURN, 0)))
	end

	--- Applies or releases the wire parking brake, and toggles mobility control accordingly
	function ENT:SetWireParkingBrake(SelfTbl, State)
		self:SetDisableMobility(State)
		-- Either may be the low one
		local Strength = math.max(self:GetBrakeStrength(), self:GetBrakeStrengthTop())

		SetParkingBrake(SelfTbl, State, GetBrakeTorque(self, SelfTbl, Strength))
		if not State then SetLatches(SelfTbl, false) end
	end

	--- Turns the steer plates toward A/D
	local function UpdateSteering(self, SelfTbl, A, D, Speed)
		local SteerStrength = BySpeed(self, Speed, self:GetSteerLow(), self:GetSteerTop())

		local TURN_ANGLE = A and SteerStrength or D and -SteerStrength or 0
		local TURN_RATE = self:GetSteerRate() or 0
		local SteerPercents = SelfTbl.SteerPercents

		SteerPercents[1], SteerPercents[2] = self:GetSteerPercent1(), self:GetSteerPercent2()
		SteerPercents[3], SteerPercents[4] = self:GetSteerPercent3(), self:GetSteerPercent4()

		-- Each plate's rate scales with its share so all plates arrive together. The largest share gets the full
		-- rate.
		local MaxPercent = 0
		for Index in ipairs(SelfTbl.SteerPlatesSorted) do MaxPercent = math.max(MaxPercent, math.abs(SteerPercents[Index] or 0)) end

		for Index, SteerPlate in ipairs(SelfTbl.SteerPlatesSorted) do
			if IsValid(SteerPlate) then
				local Percent = SteerPercents[Index] or 0 -- Only four plates have a share
				-- One with no share still returns straight
				local Rate = Percent ~= 0 and TURN_RATE * math.abs(Percent) / MaxPercent or TURN_RATE

				SetSteerPlate(SelfTbl, SelfTbl.ACF_LiveData.Baseplate, SteerPlate, TURN_ANGLE * Percent, Rate)
				local PhysicsObject = SelfTbl.SteerPhysicsObjects[SteerPlate] or SteerPlate:GetPhysicsObject()
				SelfTbl.SteerPhysicsObjects[SteerPlate] = PhysicsObject
				PhysicsObject:EnableMotion(false)
			end
		end
	end

	--- Handles driving, gearing, clutches, latches and brakes
	function ENT:ProcessDrivetrain(SelfTbl)
		-- Log speed even if drivetrain is invalid
		if not IsValid(SelfTbl.ACF_LiveData.Baseplate) then return end

		local Unit = self:GetSpeedUnit()
		local Conv = Unit == 0 and 0.09144 or 0.05681 -- Converts u/s to km/h or mph (Assumes 1u = 1in)
		local Speed = SelfTbl.ACF_LiveData.Baseplate:GetVelocity():Length() * Conv
		SelfTbl.Speed = Speed
		RecacheBindOutput(self, SelfTbl, "Speed", Speed)

		if not IsValid(SelfTbl.ACF_LiveData.Gearbox) then return end
		if self:GetDisableMobility() then return end

		local W, A, S, D = GetBindState(SelfTbl, "MoveForward"), GetBindState(SelfTbl, "TurnLeft"), GetBindState(SelfTbl, "MoveBack"), GetBindState(SelfTbl, "TurnRight")
		local IsBraking = GetBindState(SelfTbl, "Brake")

		if self:GetFlipAD() then A, D = D, A end

		local IsLateral = W or S						-- Forward/backward movement
		local IsTurning = A or D						-- Left/right movement
		local IsMoving = IsLateral or (not self:GetThrottleIgnoresAD() and IsTurning) -- Moving in any direction

		-- Only two transfer setups can reasonably be expected to neutral steer
		local IsNeutral = not IsLateral and IsTurning
		local ShouldNeutral = self.CanNeutral and not self:GetForceCarSteering()
		local ShouldSteer = self.CanSteer or self:GetForceCarSteering()

		-- Automatic parking in the gap between two keys would brake and declutch both sides for a tick,
		-- throwing the engines' load off at once and stalling them, so it waits a moment
		local Now = Clock.CurTime

		if IsMoving then SelfTbl.LastMoving = Now end

		local Parking = not (IsMoving or IsBraking) and self:GetBrakeEngagement() == 1

		if Parking and SelfTbl.LastMoving and Now - SelfTbl.LastMoving < PARK_GRACE then return end

		-- Throttle the engines
		SetAll(SelfTbl, "Engines", "Throttle", IsMoving and 100 or self:GetThrottleIdle() or 0)

		local BrakeStrength = BySpeed(self, Speed, self:GetBrakeStrength(), self:GetBrakeStrengthTop())
		local BrakeTorque   = GetBrakeTorque(self, SelfTbl, BrakeStrength)

		if IsBraking or (self:GetBrakeEngagement() == 1 and not IsMoving) then -- Braking
			SetParkingBrake(SelfTbl, true, BrakeTorque)
			SetDoubleDiffs(SelfTbl, 0)

			-- Only the weld latches tie the wheels to the baseplate, so without them the plates can keep
			-- turning
			if ShouldSteer and self:GetDisableWeldBrake() == 1 then
				UpdateSteering(self, SelfTbl, A, D, Speed)
			end

			return
		end

		local DriveGear = (W and 1) or (S and 2) or (A and 1) or (D and 1) or 0

		-- Both rates at 0 fall back to brake steering, as controllers saved without them steer
		local DoubleDiffSteering = next(SelfTbl.DoubleDiffs) ~= nil
			and (self:GetDoubleDiffSteerLow() ~= 0 or self:GetDoubleDiffSteerTop() ~= 0)

		if not ShouldSteer then
			-- Tank steering
			SetLatches(SelfTbl, false)
			if IsNeutral and ShouldNeutral then
				-- Neutral steering, gears follow A/D
				SetLeft(SelfTbl, "Brake", 0) SetRight(SelfTbl, "Brake", 0)
				SetLeft(SelfTbl, "Clutch", CLUTCH_FLOW) SetRight(SelfTbl, "Clutch", CLUTCH_FLOW)
				SetDriveGear(SelfTbl, 1, true) -- A reverser above the ends would undo the backwards side
				SetSideGear(SelfTbl, SelfTbl.LeftGearboxes, A) SetSideGear(SelfTbl, SelfTbl.RightGearboxes, D)
				SetDoubleDiffs(SelfTbl, 0)
			elseif DoubleDiffSteering then
				-- The double differentials steer. Without W/S they get the full rate, which pivots on the spot
				SetDriveGear(SelfTbl, DriveGear)

				SetLeft(SelfTbl, "Brake", 0) SetRight(SelfTbl, "Brake", 0)
				SetLeft(SelfTbl, "Clutch", CLUTCH_FLOW) SetRight(SelfTbl, "Clutch", CLUTCH_FLOW)

				local Turn = (A and 1 or 0) - (D and 1 or 0)

				-- A Steer Rate of 0.5 stops the inner side
				local Rate = BySpeed(self, Speed, self:GetDoubleDiffSteerLow(), self:GetDoubleDiffSteerTop())

				SetDoubleDiffs(SelfTbl, Turn == 0 and 0 or Turn * (IsLateral and Rate or 1))
			else
				-- Normal driving, gears follow W/S
				SetDriveGear(SelfTbl, DriveGear)

				SetLeft(SelfTbl,  "Brake",  A and BrakeTorque or 0)
				SetRight(SelfTbl, "Brake",  D and BrakeTorque or 0)
				SetLeft(SelfTbl,  "Clutch", A and CLUTCH_BLOCK or CLUTCH_FLOW)
				SetRight(SelfTbl, "Clutch", D and CLUTCH_BLOCK or CLUTCH_FLOW)
				SetDoubleDiffs(SelfTbl, 0)
			end
		else
			-- Car steering
			SetParkingBrake(SelfTbl, false)
			SetLeft(SelfTbl, "Clutch", CLUTCH_FLOW) SetRight(SelfTbl, "Clutch", CLUTCH_FLOW)
			SetLatches(SelfTbl, false) -- Revert braking if not braking
			SetDoubleDiffs(SelfTbl, 0) -- Switching to car steering mid-turn would leave them turning

			SetDriveGear(SelfTbl, DriveGear)

			UpdateSteering(self, SelfTbl, A, D, Speed)
		end
	end

	--- Handles gear shifting
	function ENT:ProcessDrivetrainLowFreq(SelfTbl)
		local Gearbox = SelfTbl.ACF_LiveData.Gearbox
		if not IsValid(Gearbox) then return end

		-- Mass and wheels rarely change, and recounting the contraption's mass is slow
		UpdateBrakeScale(SelfTbl)

		local _, S = GetBindState(SelfTbl, "MoveForward"), GetBindState(SelfTbl, "MoveBack")

		local Gear = SelfTbl.LastGear

		local RPM, Count = 0, 0
		for Engine in pairs(SelfTbl.Engines) do
			if IsValid(Engine) then
				RPM = RPM + Engine.FlyRPM
				Count = Count + 1
			end
		end
		if Count > 0 then RPM = RPM / Count end

		-- CVTs and automatics shift themselves, so the controller only picks drive or reverse for them
		if not Gearbox.ClassData.ShiftsItself then
			local MinRPM, MaxRPM = self:GetShiftMinRPM(), self:GetShiftMaxRPM()
			if MinRPM == MaxRPM then return end -- Probably not set by the user
			if self:GetDisableAutoShifter() then return end
			if RPM > MaxRPM then Gear = Gear + 1
			elseif RPM < MinRPM then Gear = Gear - 1 end
		end

		local UseReverser = next(SelfTbl.Reversers) ~= nil and not SelfTbl.Reversers[Gearbox]
		local TrueGear = 0
		if S and not UseReverser then
			Gear = math.Clamp(Gear, 1, #self.ReverseGears)
			TrueGear = self.ReverseGears[Gear] or 0
		else
			Gear = math.Clamp(Gear, 1, #self.ForwardGears)
			TrueGear = self.ForwardGears[Gear] or 0
		end

		if TrueGear ~= SelfTbl.LastTrueGear then
			Gearbox:TriggerInput("Gear", TrueGear)
		end
		SelfTbl.LastGear = Gear
		SelfTbl.LastTrueGear = TrueGear
	end
end

ACF.RegisterControllerLink("acf_gearbox", {
	Field = "Gearbox",
	Single = true,
	OnLinked = function(Controller, Target)
		Controller:AnalyzeDrivetrain(Target)
	end,
})

ACF.RegisterControllerLink("acf_baseplate", {
	Field = "Baseplate",
	Single = true,
	OnLinked = function(Controller, Target)
		local Pod = Target:ACF_GetUserVar("Seat")
		if IsValid(Pod) and not Controller:ACF_GetUserVar("Seat") then Controller:Link(Pod) end
	end,
	OnUnlinked = function(Controller, Target)
		local Pod = Target:ACF_GetUserVar("Seat")
		if IsValid(Pod) and not Controller:ACF_GetUserVar("Seat") then Controller:Unlink(Pod) end
	end,
})

ACF.RegisterControllerLink("prop_physics", {
	Field = "SteerPlates",
	Single = false,
})

return Init