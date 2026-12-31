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
	-- End gearboxes and double differentials, each with its outputs driving Left wheels, Right wheels, Both or
	-- None, as sets of its sides
	Entity.DriveOutputs         = {}
	Entity.LeftWheels           = {}   -- Wheels connected to the left drive wheel
	Entity.RightWheels          = {}   -- Wheels connected to the right drive wheel
	Entity.DoubleDiffs          = {}   -- Double differentials splitting left from right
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

	local function SetThrottle(SelfTbl, Throttle)
		if SelfTbl.LastThrottle == Throttle then return end

		SelfTbl.LastThrottle = Throttle

		for Engine in pairs(SelfTbl.Engines) do
			if IsValid(Engine) then Engine:TriggerInput("Throttle", Throttle) end
		end
	end

	-- Only the reversers turn backward. The others stay forward
	local function SetDirection(SelfTbl, Direction, SkipEnds)
		for Gearbox in pairs(SelfTbl.DriveGearboxes) do
			if IsValid(Gearbox) and not (SkipEnds and SelfTbl.GearboxEnds[Gearbox]) then
				Gearbox:SetDirection(SelfTbl.Reversers[Gearbox] and Direction or math.abs(Direction))
			end
		end
	end

	-- Turns the sides given backward and the others forward
	local function Pivot(SelfTbl, Left, Right)
		for Gearbox in pairs(SelfTbl.GearboxEnds) do
			if IsValid(Gearbox) then
				local Backward = SelfTbl.DriveOutputs[Gearbox].DrivesLeft and Left or SelfTbl.DriveOutputs[Gearbox].DrivesRight and Right

				Gearbox:SetDirection(Backward and -1 or 1)
			end
		end
	end

	-- Inner is Left, Right, Both or None. Given a rate the double differentials steer, else the end gearboxes
	local function Steer(SelfTbl, Inner, Torque, Rate)
		local Steering = Rate and SelfTbl.DoubleDiffs or SelfTbl.GearboxEnds

		for Gearbox, Outputs in pairs(SelfTbl.DriveOutputs) do
			if IsValid(Gearbox) then Gearbox:Steer(Steering[Gearbox] and Outputs[Inner] or Outputs.None, Torque, Rate) end
		end
	end

	local function Brake(SelfTbl, Torque)
		for Gearbox, Outputs in pairs(SelfTbl.DriveOutputs) do
			if IsValid(Gearbox) then Gearbox:Brake(Torque, Outputs.Both) end
		end

		SetLatches(SelfTbl, true)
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
		if not State then
			Steer(SelfTbl, "None", 0)

			return SetLatches(SelfTbl, false)
		end

		-- Either may be the low one
		local Strength = math.max(self:GetBrakeStrength(), self:GetBrakeStrengthTop())

		Brake(SelfTbl, GetBrakeTorque(self, SelfTbl, Strength))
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

	-- The rate the double differentials steer at. Nil without any, or with both settings at 0, as on controllers saved
	-- without them.
	local function GetSteerRate(self, SelfTbl, IsLateral, Speed)
		local Low, Top = self:GetDoubleDiffSteerLow(), self:GetDoubleDiffSteerTop()

		if Low == 0 and Top == 0 or not next(SelfTbl.DoubleDiffs) then return end

		-- A rate of 0.5 stops the inner side, 1 pivots on the spot
		return IsLateral and BySpeed(self, Speed, Low, Top) or 1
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
		SetThrottle(SelfTbl, IsMoving and 100 or self:GetThrottleIdle() or 0)

		local BrakeStrength = BySpeed(self, Speed, self:GetBrakeStrength(), self:GetBrakeStrengthTop())
		local BrakeTorque   = GetBrakeTorque(self, SelfTbl, BrakeStrength)

		if IsBraking or (self:GetBrakeEngagement() == 1 and not IsMoving) then -- Braking
			Brake(SelfTbl, BrakeTorque)

			-- Only the weld latches tie the wheels to the baseplate, so without them the plates can keep
			-- turning
			if ShouldSteer and self:GetDisableWeldBrake() == 1 then
				UpdateSteering(self, SelfTbl, A, D, Speed)
			end

			return
		end

		local Direction = W and 1 or S and -1 or IsTurning and 1 or 0

		SetLatches(SelfTbl, false)

		if ShouldSteer then
			Steer(SelfTbl, "None", 0) -- Switching to car steering mid-turn would leave them turning
			SetDirection(SelfTbl, Direction)
			UpdateSteering(self, SelfTbl, A, D, Speed)
		elseif IsNeutral and ShouldNeutral then
			Steer(SelfTbl, "None", 0)
			SetDirection(SelfTbl, 1, true) -- A reverser above the ends would undo the backwards side
			Pivot(SelfTbl, A, D)
		else
			local Inner = A and D and "Both" or A and "Left" or D and "Right" or "None"

			SetDirection(SelfTbl, Direction)
			Steer(SelfTbl, Inner, BrakeTorque, GetSteerRate(self, SelfTbl, IsLateral, Speed))
		end
	end

	-- RPM the engines settle at in a gear of the list, from the gearbox input rpm its wheels hold in the current one
	local function Predict(Held, Current, Ratios, List, Index)
		return Held * Current / math.abs(Ratios[List[Index]])
	end

	-- Shifts by what the wheels hold rather than what the engines turn at, which lags each change while a clutch slips,
	-- so every gear between would be passed before the engines caught up. Down only to a gear that keeps the engines
	-- below MaxRPM, so gears further apart than the window don't shift back and forth.
	local function PickGear(Gearbox, List, Gear, RPM, MinRPM, MaxRPM)
		local Ratios  = Gearbox.Gears
		local Current = math.abs(Ratios[List[Gear]] or 0)

		if Current == 0 then return Gear end

		local Held = Gearbox:GetLockedRPM() or RPM

		if Predict(Held, Current, Ratios, List, Gear) > MaxRPM then
			while Gear < #List and Predict(Held, Current, Ratios, List, Gear) > MaxRPM do Gear = Gear + 1 end
		else
			while Gear > 1 and Predict(Held, Current, Ratios, List, Gear) < MinRPM
				and Predict(Held, Current, Ratios, List, Gear - 1) <= MaxRPM do
				Gear = Gear - 1
			end
		end

		return Gear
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

		local UseReverser = next(SelfTbl.Reversers) ~= nil and not SelfTbl.Reversers[Gearbox]
		local List = S and not UseReverser and self.ReverseGears or self.ForwardGears
		Gear = math.Clamp(Gear, 1, #List)

		-- CVTs and automatics shift themselves, so the controller only picks drive or reverse for them
		if not Gearbox.ClassData.ShiftsItself then
			local MinRPM, MaxRPM = self:GetShiftMinRPM(), self:GetShiftMaxRPM()
			if MinRPM == MaxRPM then return end -- Probably not set by the user
			if self:GetDisableAutoShifter() then return end
			if Gearbox.InGear and List[Gear] then Gear = PickGear(Gearbox, List, Gear, RPM, MinRPM, MaxRPM) end -- Not halfway through a change
		end

		local TrueGear = List[Gear] or 0

		if TrueGear ~= SelfTbl.LastTrueGear then
			Gearbox:TriggerInput("Gear", TrueGear)
		end
		SelfTbl.LastGear = Gear
		SelfTbl.LastTrueGear = TrueGear
	end
end

net.Receive("ACF_Controller_Unflip", function(_, ply)
	local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
	if not IsValid(Entity) then return end
	if Entity.Driver ~= ply then return end
	local Baseplate = Entity:ACF_GetUserVar("Baseplate")
	if IsValid(Baseplate) then Baseplate:TriggerInput("Unflip", 1) end
end)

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