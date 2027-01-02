local RecacheBindOutput = ENT.RecacheBindOutput
local GetBindState = ENT.GetBindState

local function Init(Entity)
	Entity.GearboxEnds          = {}   -- Gearboxes connected to a wheel
	Entity.GearboxIntermediates = {}   -- Or otherwise
	Entity.Wheels               = {}   -- Wheels
	Entity.Engines              = {}   -- Engines
	Entity.LeftGearboxes        = {}   -- Gearboxes connected to the left drive wheel
	Entity.RightGearboxes       = {}   -- Gearboxes connected to the right drive wheel
	Entity.LeftWheels           = {}   -- Wheels connected to the left drive wheel
	Entity.RightWheels          = {}   -- Wheels connected to the right drive wheel
	Entity.GearboxLeft          = nil  -- A Gearbox connected to the left drive wheel
	Entity.GearboxRight         = nil  -- A Gearbox connected to the right drive wheel
	Entity.GearboxLeftDir       = nil  -- Direction of that left gearbox's output
	Entity.GearboxRightDir      = nil  -- Direction of that right gearbox's output
	Entity.ControllerWelds      = {}   -- Keep track of the welds we created
	Entity.SteerPlatesSorted    = {}   -- Steer plates sorted by their position
	Entity.SteerPhysicsObjects  = {}   -- Steering physics objects
	Entity.SteerAngles          = {}   -- Steering angles for the wheels
	Entity.GearboxEndCount      = 1    -- Number of endpoint gearboxes
	Entity.Speed                = 0
end

-- Drivetrain related
do
	local CLUTCH_FLOW = 0
	local CLUTCH_BLOCK = 1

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

	-- Sets a property on all end effectors
	local function SetBoth(SelfTbl, Name, Value)
		for Gearbox in pairs(SelfTbl.GearboxEnds) do TriggerSafe(SelfTbl, Gearbox, Name, Value) end
	end

	-- Sets a optionally signed property on left end effectors
	local function SetLeft(SelfTbl, Name, Value, NotSided)
		for Gearbox, Side in pairs(SelfTbl.LeftGearboxes) do TriggerSafe(SelfTbl, Gearbox, (NotSided and "" or Side .. " ") .. Name, Value) end
	end

	-- Sets a optionally signed property on right end effectors
	local function SetRight(SelfTbl, Name, Value, NotSided)
		for Gearbox, Side in pairs(SelfTbl.RightGearboxes) do TriggerSafe(SelfTbl, Gearbox, (NotSided and "" or Side .. " ") .. Name, Value) end
	end

	-- Locks or releases the brake on both sides. When locking, also blocks the clutches and engages the weld latches
	local function SetParkingBrake(SelfTbl, State, BrakeStrength)
		BrakeStrength = State and BrakeStrength or 0
		SetLeft(SelfTbl, "Brake", BrakeStrength) SetRight(SelfTbl, "Brake", BrakeStrength)
		SetLeft(SelfTbl, "Brake", BrakeStrength, true) SetRight(SelfTbl, "Brake", BrakeStrength, true) -- Differentials HAVE TO BE DIFFERENT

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
		SetParkingBrake(SelfTbl, State, self:GetBrakeStrengthTop())
		if not State then SetLatches(SelfTbl, false) end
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

		-- Throttle the engines
		SetAll(SelfTbl, "Engines", "Throttle", IsMoving and 100 or self:GetThrottleIdle() or 0)

		local MinSpeed, MaxSpeed = self:GetSpeedLow(), self:GetSpeedTop()
		local MinBrake, MaxBrake = self:GetBrakeStrength(), self:GetBrakeStrengthTop()
		local BrakeStrength = MinBrake
		if MinSpeed ~= MaxSpeed then -- User intends to use speed based braking
			local T = (Speed - MinSpeed) / (MaxSpeed - MinSpeed)
			T = T < 0 and 0 or T > 1 and 1 or T -- Holds the end strengths outside the speed range
			BrakeStrength = MinBrake + (MaxBrake - MinBrake) * T
		end

		if IsBraking or (self:GetBrakeEngagement() == 1 and not IsMoving) then -- Braking
			SetParkingBrake(SelfTbl, true, BrakeStrength)
			return
		end

		if not ShouldSteer then
			-- Tank steering
			SetLatches(SelfTbl, false)
			if IsNeutral and ShouldNeutral then
				-- Neutral steering, gears follow A/D
				SetLeft(SelfTbl, "Brake", 0) SetRight(SelfTbl, "Brake", 0)
				SetLeft(SelfTbl, "Clutch", CLUTCH_FLOW) SetRight(SelfTbl, "Clutch", CLUTCH_FLOW)
				SetLeft(SelfTbl, "Gear", A and 2 or 1, true) SetRight(SelfTbl, "Gear", D and 2 or 1, true)
			else
				-- Normal driving, gears follow W/S
				local TransferGear = (W and 1) or (S and 2) or (A and 1) or (D and 1) or 0
				if ShouldNeutral then SetBoth(SelfTbl, "Gear", TransferGear) end

				SetLeft(SelfTbl,  "Brake",  A and BrakeStrength or 0)
				SetRight(SelfTbl, "Brake",  D and BrakeStrength or 0)
				SetLeft(SelfTbl,  "Clutch", A and CLUTCH_BLOCK or CLUTCH_FLOW)
				SetRight(SelfTbl, "Clutch", D and CLUTCH_BLOCK or CLUTCH_FLOW)
			end
		else
			-- Car steering
			SetParkingBrake(SelfTbl, false)
			SetLeft(SelfTbl, "Clutch", CLUTCH_FLOW) SetRight(SelfTbl, "Clutch", CLUTCH_FLOW)
			SetLatches(SelfTbl, false) -- Revert braking if not braking

			local TransferGear = (W and 1) or (S and 2) or (A and 1) or (D and 1) or 0
			SetBoth(SelfTbl, "Gear", TransferGear)

			-- Setang steering stuff
			local SteerStrength = self:GetSteerLow()
			if MinSpeed ~= MaxSpeed then
				SteerStrength = math.Remap(Speed, MinSpeed, MaxSpeed, SteerStrength, self:GetSteerTop())
			end

			local TURN_ANGLE = A and SteerStrength or D and -SteerStrength or 0
			local TURN_RATE = self:GetSteerRate() or 0
			local SteerPercents = {self:GetSteerPercent1(), self:GetSteerPercent2(), self:GetSteerPercent3(), self:GetSteerPercent4()}
			for Index, SteerPlate in ipairs(SelfTbl.SteerPlatesSorted) do
				if IsValid(SteerPlate) then
					SetSteerPlate(SelfTbl, SelfTbl.ACF_LiveData.Baseplate, SteerPlate, TURN_ANGLE * SteerPercents[Index], TURN_RATE)
					local PhysicsObject = SelfTbl.SteerPhysicsObjects[SteerPlate] or SteerPlate:GetPhysicsObject()
					SelfTbl.SteerPhysicsObjects[SteerPlate] = PhysicsObject
					PhysicsObject:EnableMotion(false)
				end
			end
		end
	end

	--- Handles gear shifting
	function ENT:ProcessDrivetrainLowFreq(SelfTbl)
		local Gearbox = SelfTbl.ACF_LiveData.Gearbox
		if not IsValid(Gearbox) then return end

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

		local MinRPM, MaxRPM = self:GetShiftMinRPM(), self:GetShiftMaxRPM()
		if MinRPM == MaxRPM then return end -- Probably not set by the user
		if self:GetDisableAutoShifter() then return end
		if RPM > MaxRPM then Gear = Gear + 1
		elseif RPM < MinRPM then Gear = Gear - 1 end

		-- Clean this up later
		local UseReverser = self.HasTransfers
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