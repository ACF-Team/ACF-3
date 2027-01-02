local ACF               = ACF
local Flight            = ACF.Flight
local GetBindState      = ENT.GetBindState
local RecacheBindOutput = ENT.RecacheBindOutput
local RecacheBindNW     = ENT.RecacheBindNW

local abs, min, max, sqrt, atan2, acos, asin, rad, deg, Clamp = math.abs, math.min, math.max, math.sqrt, math.atan2, math.acos, math.asin, math.rad, math.deg, math.Clamp

local InchToMeter  = 0.0254
local MeterToFoot  = 3.28084
local SoundSpeed   = 340         -- m/s, for the mach readout
local RefSpeed     = 50          -- m/s, control surfaces are measured at this speed
local TestAngle    = rad(5)
local TestRate     = 0.3         -- rad/s
local ThrottleRate = 50          -- percent per second while the key is held
local TurnPull     = 4           -- g, how hard the target pulls the lift round against gravity at most
local TurnRoll     = 12           -- and per radian it's off the nose
local DragFrom     = rad(3)      -- a second. Dragging the target along faster than this, it turns along with it instead of catching up
local DragFull     = rad(6)      -- and from here it's all that, with the rudder only keeping it straight
local DragSweep    = rad(12)     -- but only once it's been dragged this far one way. Less is just a correction
local DragSwept    = rad(25)     -- and it's sure about it from here
local DragEase     = 0.3         -- seconds, smooths out the mouse
local DragMost     = rad(40)     -- a second, faster than it could ever follow
local DragCatch    = 0.6        -- how hard it goes after what it's behind meanwhile, against the usual
local AimLead      = 0.3         -- seconds, the instructor aims from where the nose is swinging to
local PushLoad     = 3           -- g the instructor pushes off for a target below, so about two negative from level flight
local RollOverFrom = rad(10)     -- and further below than this it rolls over and pulls instead
local RollOverTo   = rad(4)      -- until it's this close
local DiveNarrow   = 0.35        -- a target below counts as straight below from this far to the side, as a share of how far off it is
local DiveWide     = 0.7         -- and until it's this far

-- How hard each axis is pulled onto the target (rad/s) and how damped, roll pitch yaw
local Natural  = { 5, 3.5, 2.5 }
local Damping  = 0.8
local YawShare = 0.3 -- the instructor banks to turn, the rudder only helps
local MaxYawAim  = rad(4) -- and never holds the nose further into a sideslip than this to get there
local NoseShare  = 1.5     -- for small corrections it puts the nose on with the rudder, before the bank has turned it
local MaxNoseAim = rad(8)
local NosePull   = 1.4     -- same for pulling it up onto the target
local KeepBank   = 0.5     -- with the target this much above the wings (as a sine) it pulls with the bank it has, and levels out after
local NoseError  = rad(6)  -- and how far off it plans for, instead of the 20 degrees further down
local NoseNear   = rad(5)  -- this close to the target it's all rudder
local NoseFar    = rad(12) -- and from here it's only helping again
local NoseFin    = 1       -- and it holds against all of the fin's push back into the wind meanwhile
local Coordinate = 1 -- rudder against sideslip, as much as the fin doesn't do on its own
local Authority  = 0.7 -- of what the surfaces can do, the instructor plans with. The rest is for gusts and trim
local FullError  = rad(20) -- an axis can be this far off before its surfaces run out of travel
local SlewShare  = 0.5 -- how much of the surfaces' own speed it counts on to get them there
local PitchShare = 0.8 -- of a surface's travel pitch may take, if it's also needed for the roll or yaw
local MinorShare = 0.35 -- a surface's effects smaller than this against its main one are left out of the mix
local WheelEase  = 0.2 -- a tick, how quick it answers to what the wheels do to the pitch
local GroundTurn  = 7       -- m/s^2 sideways, turning harder than this on the wheels skids or tips it over
local AimSteerFrom = 15     -- m/s, mouse aim steers on the wheels from here up, half as hard as the keys. Slower, it's only looking around
local AimSteerMost = rad(45) -- and not to a target further off the nose than this
local RotateRate  = rad(5) -- lifting the nose faster than this for takeoff it stops working against the wheels, they let go all at once
local PullFrom     = 0.7        -- it rolls into a turn before it pulls: nothing with the lift this far off the way it's going, as a cosine
local PullFull     = 0.95         -- and all of it from here
local LevelSlow    = rad(6)      -- on target it levels the wings like it's only this far off, so slowly
local LevelNear    = rad(3)      -- on target is this close
local LevelFar     = rad(8)      -- and further off than this it rolls as quick as it can
local LevelBank    = rad(45)     -- banked steeper than this the wing isn't holding it up, so down to here it's quicker
local LevelSteep   = 0.5        -- but not so quick that the roll drags the nose off again
local StallMargin = 0.9 -- of the main wing's stall angle
local StallPull   = 0.97 -- the mouse pulls right up to it. Any further and one wing lets go first, which throws it into a roll
local StallDeep   = 1.3  -- and past this it's dropped out of hand, so it gets it flying again first
local StallHeld   = 0.25 -- if it's there for this long, seconds. A hard pull goes past it for a moment
local RecoverTime = 1       -- seconds after a stall it keeps levelling the wings while the nose goes down
local RecoverBank = rad(30) -- longer if it's banked more than this
local RecoverMost = 4       -- but not longer than that, seconds
local RecoverPush = rad(20) -- how far to a target below it pushes meanwhile, instead of rolling over to pull

-- Flying on the keys, for cruising. They move a bank and a nose angle that it holds on to once they're let go
local KeyBankRate  = rad(45) -- a second
local KeyBankLead  = rad(25) -- the bank it holds never runs further ahead of the aircraft than this
local KeyPitchRate = rad(12) -- a second
local KeyPitchLoad = 1.5     -- or as quick as this many g more or less gets it round, if that's slower
local KeyPitchRamp = 0.3     -- seconds it takes to get to that
local KeyDetent    = rad(2)  -- coming from further than this, a key stops at level until it's pressed again
local KeyCatch     = rad(5)  -- letting go of pitch this close to level, on the way to it, takes the nose the rest of the way
local KeyLevel     = rad(0.5) -- starting out no further than this from level it's leaving it, so nothing stops it
local KeySteep     = rad(70) -- with the nose further up or down than this there's no bank to speak of
local KeyEase      = 0.25    -- seconds, letting go of pitch holds where the nose is about to stop
local ClimbGain    = 0.12    -- m/s of climb for each meter off the altitude it holds
local ClimbMost    = rad(8)  -- but no steeper than this
local LoadMargin  = 0.8 -- of the weakest wing joint's limit
local FlapStages  = { [0] = 0, 0.5, 1 } -- up, takeoff and landing, as a share of a flap's travel
local FlapShare   = 0.5 -- of that on a surface that steers too, or it couldn't go any further down
local FlapRate    = rad(10) -- a second
local MeasureTicks = 12 -- ticks it takes over measuring the surfaces again

-- Fastest rate the keys and Wire ask for, rad/s
local MaxRate = { rad(120), rad(45), rad(25) }

local function Init(Entity)
	Entity.FlightThrottle = 0
	Entity.FlightMouseAim = true
	Entity.FlightFlaps    = 0
	Entity.FlightWire     = {}
	Entity.FlightEngines  = {}
	Entity.FlightGearboxes = {}
end

-- The least effort mix of the free surfaces for any wanted moment: deflections = D^T (D D^T)^-1 M, a gain per axis on each
local function MixFor(Surfaces, Locked)
	-- D D^T, with a little added so an axis nothing controls doesn't blow up
	local A = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }

	for _, S in ipairs(Surfaces) do
		if not (Locked and Locked[S]) then
			local D = S.Used

			for I = 1, 3 do
				for J = 1, 3 do A[(I - 1) * 3 + J] = A[(I - 1) * 3 + J] + D[I] * D[J] end
			end
		end
	end

	local Ridge = (A[1] + A[5] + A[9]) * 1e-4 + 1e-9
	A[1], A[5], A[9] = A[1] + Ridge, A[5] + Ridge, A[9] + Ridge

	local C11, C12, C13 = A[5] * A[9] - A[6] * A[8], A[3] * A[8] - A[2] * A[9], A[2] * A[6] - A[3] * A[5]
	local C21, C22, C23 = A[6] * A[7] - A[4] * A[9], A[1] * A[9] - A[3] * A[7], A[3] * A[4] - A[1] * A[6]
	local C31, C32, C33 = A[4] * A[8] - A[5] * A[7], A[2] * A[7] - A[1] * A[8], A[1] * A[5] - A[2] * A[4]
	local Det = A[1] * C11 + A[2] * C21 + A[3] * C31
	local Inv = { C11 / Det, C12 / Det, C13 / Det, C21 / Det, C22 / Det, C23 / Det, C31 / Det, C32 / Det, C33 / Det }

	for _, S in ipairs(Surfaces) do
		local D = S.Used
		local G = { 0, 0, 0 }

		if not (Locked and Locked[S]) then
			for I = 1, 3 do G[I] = D[1] * Inv[I] + D[2] * Inv[3 + I] + D[3] * Inv[6 + I] end
		end

		if Locked then S.Spare = G else S.G = G end
	end
end

-- Adds a moment about one axis to what the surfaces already do, S.X, as far as their travel goes.
-- One that runs out, or a flap that only goes one way, stops there and the others make up for it.
-- All of them scale back together, so what can't be done is left out instead of turning into another axis
local function AddMoment(Surfaces, Axis, Moment, Share)
	if Moment == 0 then return 0 end

	local Locked, Left = nil, 1

	for _ = 1, min(#Surfaces, 8) do
		local Step, Hit = 1, nil
		local Get = { 0, 0, 0 }

		for _, S in ipairs(Surfaces) do
			local Add = (Locked and S.Spare or S.G)[Axis] * Moment * Left

			if Add ~= 0 then
				local Use  = Share and S.Shared and Share or 1
				local Room = max((Add > 0 and S.Hi * Use - S.X or S.X - S.Lo * Use) / abs(Add), 0)

				if Room < Step then Step, Hit = Room, S end

				for I = 1, 3 do Get[I] = Get[I] + S.Used[I] * Add end
			end

			S.Add = Add
		end

		-- With some of them stuck the rest may not be able to do it without turning it some other way as well
		local Want = Moment * Left

		if Get[Axis] / Want < 0.5 then break end

		if Locked then
			local Other = abs(Get[1]) + abs(Get[2]) + abs(Get[3]) - abs(Get[Axis])

			if Other > abs(Get[Axis]) * 0.1 then break end
		end

		for _, S in ipairs(Surfaces) do S.X = S.X + S.Add * Step end

		Left = Left * (1 - Step)
		if not Hit or Left < 0.01 then break end

		Locked = Locked or {}
		Locked[Hit] = true
		MixFor(Surfaces, Locked)
	end

	return Moment * (1 - Left)
end

-- The most the surfaces can turn it about an axis at RefSpeed, the weaker way round, and how quick they get there in rad/s
local function AxisLimits(Surfaces, Axis)
	local Most, Pace, Weight = math.huge, 0, 0

	for Way = -1, 1, 2 do
		local Huge = 0

		for _, S in ipairs(Surfaces) do
			S.X, S.Lo, S.Hi = 0, S.Min - S.Goal, S.Max - S.Goal
			Huge = Huge + abs(S.Used[Axis]) * max(S.Hi, -S.Lo)
		end

		Most = min(Most, abs(AddMoment(Surfaces, Axis, Huge * Way)))
	end

	for _, S in ipairs(Surfaces) do
		local Bite = abs(S.Used[Axis] * S.G[Axis])

		Pace, Weight = Pace + Bite * S.Pace, Weight + Bite
	end

	return { Most = Most, Pace = Weight > 0 and Pace / Weight or 1 }
end

-- Every control surface on the aircraft and what it does to roll, pitch and yaw per radian, measured straight ahead at RefSpeed
-- Elevons, ruddervators, canards, flaps and stabilators all come out of the mix on their own
-- Called from a coroutine it waits after every look at the lift, so it doesn't all land in one tick
local function MeasureSurfaces(State, Extra, Wait)
	local Aero, MP = State.Aero, State.MassProperties
	local Wings, Real = Aero.Wings, MP.Real
	local Surfaces, Seen = {}, {}

	for _, W in ipairs(Wings) do
		for _, S in ipairs(W.Strips) do
			for _, F in ipairs(S.Flaps or {}) do
				local Ent = F.Ent

				if IsValid(Ent) and not Seen[Ent] then
					Seen[Ent] = true
					Surfaces[#Surfaces + 1] = { Ent = Ent, Sign = F.Sign }
				end
			end
		end
	end

	local Override = {}
	for _, S in ipairs(Surfaces) do Override[S.Ent] = 0 end

	local Kept = {}

	local function Torque(Slip, Wx, Wy, Wz)
		local Vx, Vy = RefSpeed, 0
		if Slip then Vx, Vy = RefSpeed * math.cos(Slip), RefSpeed * math.sin(Slip) end

		if Wait then Wait() end

		for I, W in ipairs(Wings) do
			local K = Kept[I] or {}

			K[1], K[2], K[3], K[4] = W.CL, W.Alpha, W.StallUp, W.StallDown
			Kept[I] = K

			-- Each look starts from the same air
			W.CL = 0
		end

		Flight.DeflectionOverride = Override

		local _, _, _, Tx, Ty, Tz = Flight.EvaluateLift(State, Wings, Real.Cx, Real.Cy, Real.Cz, Vx, Vy, 0, Wx or 0, Wy or 0, Wz or 0, Flight.AirDensity, true)

		Flight.DeflectionOverride = nil

		-- Back to what they really did, the tail goes by the lift of the wing ahead of it
		for I, W in ipairs(Wings) do
			local K = Kept[I]

			W.CL, W.Alpha, W.StallUp, W.StallDown = K[1], K[2], K[3], K[4]
		end

		return Tx, Ty, Tz
	end

	local X0, Y0, Z0 = Torque()

	-- What the aircraft does on its own against sideslip and turning, the fin, dihedral and damping.
	-- The instructor leaves these to it
	local SX, SY, SZ = Torque(TestAngle)
	local Own = { Slip = { (SX - X0) / TestAngle, (SY - Y0) / TestAngle, (SZ - Z0) / TestAngle } }

	for I, Axis in ipairs({ "RateX", "RateY", "RateZ" }) do
		local X, Y, Z = Torque(nil, I == 1 and TestRate or 0, I == 2 and TestRate or 0, I == 3 and TestRate or 0)

		Own[Axis] = { (X - X0) / TestRate, (Y - Y0) / TestRate, (Z - Z0) / TestRate }
	end

	for _, S in ipairs(Surfaces) do
		Override[S.Ent] = TestAngle

		local X, Y, Z = Torque()

		Override[S.Ent] = 0
		S.D = { (X - X0) / TestAngle, (Y - Y0) / TestAngle, (Z - Z0) / TestAngle }
	end

	-- Autogyro rotor heads tilt like any other control
	for _, C in ipairs(Extra or {}) do Surfaces[#Surfaces + 1] = C end

	-- How far each can go either way and how quick
	for _, S in ipairs(Surfaces) do
		if S.Kind == "Puffer" then
			S.Min, S.Max, S.Pace = S.Ent.TwoWay and -1 or 0, 1, 10
		elseif S.Kind then
			local Most = rad(S.Ent.CyclicLimit)

			S.Min, S.Max, S.Pace = -Most, Most, 10
		elseif not IsValid(S.Ent) then
			S.Min, S.Max, S.Pace = 0, 0, 1
		else
			S.Min, S.Max = -rad(S.Ent:ACF_GetUserVar("MaxUp")), rad(S.Ent:ACF_GetUserVar("MaxDown"))
			S.Pace = rad(S.Ent:ACF_GetUserVar("Rate")) / max(S.Max - S.Min, rad(1)) * 2
		end
	end

	return Surfaces, Own
end

-- Which of roll, pitch and yaw the mix uses a surface for: the axes it was given in the menu, or else its main ones.
-- Ailerons nudge the pitch too, but mixing them in for it leaves nothing for the roll once the elevator runs out.
-- Elevons and ruddervators keep both
local function PickAxes(S)
	local D, Axes = S.D, S.Axes
	local Main = max(abs(D[1]), abs(D[2]), abs(D[3]))

	S.Used = { D[1], D[2], D[3] }

	for I = 1, 3 do
		local Drop = abs(D[I]) < MinorShare * Main
		if Axes then Drop = not Axes[I] end

		if Drop then S.Used[I] = 0 end
	end

	S.Shared = S.Used[2] ~= 0 and (S.Used[1] ~= 0 or S.Used[3] ~= 0)
end

-- How far down a flap belongs, in its own direction: one mounted upside down goes the other way to push the same way
local function FlapGoal(S, Stage)
	local Axes = S.Axes
	if not Axes or not Axes.Flaps then return 0 end

	local Travel = S.Sign > 0 and S.Max or -S.Min

	return S.Sign * Travel * FlapStages[Stage] * (Axes.Steers and FlapShare or 1)
end

-- The surfaces the instructor can steer with. Plain flaps and ones held by their Deflection input don't answer to it:
-- what they do to the aircraft is left in the moment it trims against, and the rest have to do all the steering
local function UpdateMixer(SelfTbl)
	local Changed = not SelfTbl.Mixer or SelfTbl.MixerFlaps ~= SelfTbl.FlightFlaps

	for _, S in ipairs(SelfTbl.MixerAll) do
		local Surface = not S.Kind and IsValid(S.Ent)
		local Held = Surface and S.Ent:IsDeflectionHeld()
		local Axes = Surface and S.Ent.ACF_Axes or nil

		-- Whatever it was sent last has been written over
		if Held ~= S.Held then S.Held, S.Sent, Changed = Held, nil, true end
		if Axes ~= S.Axes then S.Axes, Changed = Axes, true end
	end

	if not Changed then return end

	local Free, Flaps, Own = {}, {}, SelfTbl.MixerNatural
	local HasFlaps = false

	for _, S in ipairs(SelfTbl.MixerAll) do
		local Axes = S.Axes

		PickAxes(S)

		S.Goal = FlapGoal(S, SelfTbl.FlightFlaps)
		S.Rest = S.Rest or not S.Kind and IsValid(S.Ent) and Axes and Axes.Flaps and Clamp(rad(S.Ent:GetDeflection()), min(S.Goal, 0), max(S.Goal, 0)) or 0

		if Axes and Axes.Flaps then HasFlaps = true end

		if not S.Held then
			if not Axes or Axes.Steers then Free[#Free + 1] = S else Flaps[#Flaps + 1] = S end
		end
	end

	SelfTbl.Mixer, SelfTbl.MixerFlapsOnly = Free, Flaps
	SelfTbl.MixerFlaps, SelfTbl.FlightHasFlaps = SelfTbl.FlightFlaps, HasFlaps

	if not Free[1] then return end

	MixFor(Free)

	for I = 1, 3 do Own[I] = AxisLimits(Free, I) end
end

-- Engines and gearboxes of the whole aircraft, its propellers can be on any of them
local function FindPowerplant(Controller, Base)
	local Con = Base:CFW_GetContraption()
	local Engines, Gearboxes, Rockets, Burners, Gears = {}, {}, {}, {}, {}

	for Ent in pairs(Con and Con.ents or {}) do
		if IsValid(Ent) then
			local Class = Ent:GetClass()

			if Class == "acf_engine" or Class == "acf_jet" then Engines[Ent] = true
			elseif Class == "acf_gearbox" then Gearboxes[Ent] = true
			elseif Class == "acf_rocket_engine" then Rockets[Ent] = true
			elseif Class == "acf_burner" then Burners[Ent] = true
			elseif Class == "acf_landing_gear" then Gears[Ent] = true end
		end
	end

	Controller.FlightEngines, Controller.FlightGearboxes, Controller.FlightRockets = Engines, Gearboxes, Rockets
	Controller.FlightBurners, Controller.FlightGears = Burners, Gears
	Controller:FindRotors(Base)
end

--- Starts or stops the aircraft's engines with the driver getting in or out
function ENT:SetFlightActive(Active)
	local Base = self:ACF_GetUserVar("Baseplate")
	if not (IsValid(Base) and Flight.GetState(Base)) then return end

	FindPowerplant(self, Base)

	for Engine in pairs(self.FlightEngines) do Engine:TriggerInput("Active", Active) end
	for Gearbox in pairs(self.FlightGearboxes) do Gearbox:TriggerInput("Gear", Active and 1 or 0) end
end

-- Key and Wire commands per axis, -1 to 1, nil when nothing asks for that axis
-- Wire Pitch is nose up and Yaw nose right, the other way round from the base frame
local function ManualAxis(SelfTbl, Neg, Pos, WireName, WireSign)
	local Value = SelfTbl.FlightWire[WireName]
	if Value and Value ~= 0 then return Clamp(Value * WireSign, -1, 1) end

	local Key = (GetBindState(SelfTbl, Pos) and 1 or 0) - (GetBindState(SelfTbl, Neg) and 1 or 0)
	if Key ~= 0 then return Key end
end

local function UpdateThrottle(SelfTbl)
	local Wired = SelfTbl.FlightWire.Throttle
	local Throttle = SelfTbl.FlightThrottle

	-- Past 100 lights the afterburners, if there are any
	if Wired then
		Throttle = Clamp(Wired, 0, 110)
	else
		local Dt = engine.TickInterval()

		if GetBindState(SelfTbl, "ThrottleUp") then Throttle = Throttle + ThrottleRate * Dt end
		if GetBindState(SelfTbl, "ThrottleDown") then Throttle = Throttle - ThrottleRate * Dt end

		Throttle = Clamp(Throttle, 0, 110)
	end

	SelfTbl.FlightThrottle = Throttle

	local Rounded = math.Round(Throttle)
	if Rounded == SelfTbl.FlightSentThrottle then return end

	SelfTbl.FlightSentThrottle = Rounded

	local Power, Burner = min(Rounded, 100), Rounded > 100 and 1 or 0

	for Engine in pairs(SelfTbl.FlightEngines) do
		if IsValid(Engine) then
			Engine:TriggerInput("Throttle", Power)

			if Engine.Specs then Engine:TriggerInput("Afterburner", Burner) end
		end
	end

	-- Rockets follow the throttle once something lights them
	for Rocket in pairs(SelfTbl.FlightRockets or {}) do
		if IsValid(Rocket) then Rocket:TriggerInput("Throttle", Power) end
	end
end

-- Flaps travel slowly to where they belong. On a surface that steers too, the steering goes on top of this
local function MoveFlaps(SelfTbl)
	local Step = FlapRate * engine.TickInterval()

	for _, S in ipairs(SelfTbl.MixerAll) do
		if S.Rest ~= S.Goal then S.Rest = S.Rest + Clamp(S.Goal - S.Rest, -Step, Step) end
	end

	for _, S in ipairs(SelfTbl.MixerFlapsOnly) do
		if IsValid(S.Ent) then
			local Target = math.Round(deg(S.Rest), 1)

			if Target ~= S.Sent then
				S.Sent = Target
				S.Ent:SetTargetDeflection(Target)
			end
		else
			SelfTbl.MixerAero = nil
		end
	end
end

-- Landing gear on the keys: brake, and the throttle keys push it around with a taxi drive. Only while it's on the ground
-- Gear up or down, 2 down and locked, 1 moving, 0 up
local function UpdateGear(SelfTbl)
	local Gears = SelfTbl.FlightGears
	if not Gears or not next(Gears) then SelfTbl.FlightGearState = nil return end

	local Brake = GetBindState(SelfTbl, "Brake") and 1 or 0
	local Drive = (GetBindState(SelfTbl, "ThrottleUp") and 1 or 0) - (GetBindState(SelfTbl, "ThrottleDown") and 1 or 0)
	local Down, Up, Ground = 0, 0, false

	for Gear in pairs(Gears) do
		if IsValid(Gear) then
			if (Gear.Load or 0) > (Gear.StaticLoad or 0) * 0.05 then Ground = true end

			local Extend = Gear:GetExtend()
			if Extend >= 1 then Down = Down + 1 elseif Extend <= 0 then Up = Up + 1 end
		end
	end

	for Gear in pairs(Gears) do
		if IsValid(Gear) then
			Gear.Brake = Brake
			Gear.Drive = Ground and Drive or 0
		end
	end

	SelfTbl.FlightOnGround = Ground
	SelfTbl.FlightGearState = Up == table.Count(Gears) and 0 or Down == table.Count(Gears) and 2 or 1
end

-- What's asked of the steering on the wheels, -1 left to 1 right: the rudder, Wire or the driving keys
local function SteerInput(SelfTbl, Yaw)
	if Yaw then return -Yaw end

	return (GetBindState(SelfTbl, "TurnRight") and 1 or 0) - (GetBindState(SelfTbl, "TurnLeft") and 1 or 0)
end

-- Turns the wheels for a turn rate in rad/s, right is positive. Full lock at speed would only skid, so they turn no further than it takes
local function SteerGears(SelfTbl, Base, Rate, Speed)
	local Fixed, Count = 0, 0

	for Gear in pairs(SelfTbl.FlightGears) do
		if IsValid(Gear) and not Gear.Steerable then Fixed, Count = Fixed + Base:WorldToLocal(Gear:GetPos()).x, Count + 1 end
	end

	Fixed = Count > 0 and Fixed / Count or 0

	for Gear in pairs(SelfTbl.FlightGears) do
		if IsValid(Gear) then
			-- A tail wheel has to turn the other way
			local Arm   = (Base:WorldToLocal(Gear:GetPos()).x - Fixed) * InchToMeter
			local Angle = deg(atan2(Rate * Arm, max(Speed, 0.1)))

			Gear.Steer = Gear.Steerable and Clamp(Angle / max(Gear.MaxSteer or 45, 1), -1, 1) or 0
		end
	end
end

-- Hot air balloons: the burners hold the height, the climb and descend keys or Wire Collective climb and sink. So do the throttle keys when there are no engines on them
local function UpdateBurners(SelfTbl, Base, State, Phys)
	if not next(SelfTbl.FlightBurners or {}) then return end

	local Dt     = engine.TickInterval()
	local Climb  = Phys:GetVelocity().z * InchToMeter
	local Height = Base:GetPos().z * InchToMeter
	local Mass   = State.MassProperties.Real.Mass
	local Asked  = SelfTbl.FlightWire.Collective

	if not Asked or Asked == 0 then
		Asked = (GetBindState(SelfTbl, "Climb") and 1 or 0) - (GetBindState(SelfTbl, "Descend") and 1 or 0)

		if Asked == 0 and not next(SelfTbl.FlightEngines) then
			Asked = (GetBindState(SelfTbl, "ThrottleUp") and 1 or 0) - (GetBindState(SelfTbl, "ThrottleDown") and 1 or 0)
		end
	end

	local Want

	if Asked and Asked ~= 0 then
		Want = Clamp(Asked, -1, 1) * 3
		SelfTbl.BurnerHold = nil
	else
		SelfTbl.BurnerHold = SelfTbl.BurnerHold or Height + Climb * 3
		Want = Clamp((SelfTbl.BurnerHold - Height) * 0.06, -2, 2)
	end

	-- Hot air takes minutes to cool on its own, so aim for the temperature that gives the lift instead of chasing the height
	local Error = Want - Climb
	local Moved = Mass + (State.AddedMass or 0) -- the envelope drags a lot of air along with it

	-- Stops adding up while the burner or the vent is already all the way, sat on the ground for one
	local Stuck = SelfTbl.BurnerStuck or 0

	if not (Error > 0 and Stuck > 0 or Error < 0 and Stuck < 0) then
		SelfTbl.BurnerI = Clamp((SelfTbl.BurnerI or 0) + Moved * 0.02 * Error * Dt, -Mass * 2, Mass * 2)
	end

	local Lift   = Mass * 9.81 + Moved * Clamp(Error * 0.2, -0.4, 0.4) + SelfTbl.BurnerI - ((State.Buoyancy or 0) - (State.HotLift or 0))
	local Target = Flight.HotAirFor(State, Lift)
	local Heat   = Flight.HotAirHeatFor(State, Target, 3)

	SelfTbl.BurnerTarget = Target

	local Power = 0

	for Burner in pairs(SelfTbl.FlightBurners) do
		if IsValid(Burner) then Power = Power + (Burner.Power or 0) end
	end

	local Burn = Power > 0 and Clamp(Heat / Power, 0, 1) or 0
	local Vent = Heat < 0 and Flight.HotAirVentFor(State, -Heat) or 0

	SelfTbl.BurnerStuck = (Burn >= 1 or Target >= Flight.HotAirFor(State, math.huge)) and 1 or Vent >= 1 and -1 or 0

	for Burner in pairs(SelfTbl.FlightBurners) do
		if IsValid(Burner) then
			Burner:SetBurn(Burn)
			Burner:SetVent(Vent)
		end
	end
end

-- How close the most loaded main wing joint is to tearing, 0 to 1 and over. The tail's load follows the elevator, not the angle
local function StructureLoad(Wings)
	local Worst = 0

	for _, W in ipairs(Wings) do
		for _, J in ipairs(W.Joints) do
			if not J.Broken and J.Limit and J.Limit > 0 and J.Bending then Worst = max(Worst, J.Bending / J.Limit) end
		end
	end

	return Worst
end

-- Whether most of a wing is control surface: stabilators and all moving canards. Their angle follows the stick, not the aircraft's
local function IsAllMoving(Wing)
	local Moving, Total = 0, 0

	for _, P in ipairs(Wing.Panels) do
		Total = Total + P.Area
		if P.IsControl then Moving = Moving + P.Area end
	end

	return Moving > Total * 0.5
end

-- The other half of a wing that's split down the middle, mirrored about the baseplate
local function MirroredHalf(Wing, Wings)
	local Reach = Wing.Span * 0.25
	if abs(Wing.MidY) < Reach then return end

	for _, W in ipairs(Wings) do
		if W ~= Wing and abs(W.MidY + Wing.MidY) < Reach and abs(W.MidX - Wing.MidX) < Reach and abs(W.MidZ - Wing.MidZ) < Reach
			and min(W.Area, Wing.Area) > max(W.Area, Wing.Area) * 0.7 then
			return W
		end
	end
end

-- The flat lying wing that lifts the most, the one the instructor keeps from stalling, and every wing about as good as it
-- A wide flat fuselage can have more area than the wing and still lift far less
-- Both halves of a split wing count together, or a one piece tail can beat either of them
local function MainWings(State)
	local Flat = {}

	for _, W in ipairs(State.Aero.Wings) do
		if abs(W.Nz) > 0.7 then Flat[#Flat + 1] = W end
	end

	local function LiftOf(W) return W.Area * (W.Slope or 1) end

	local Best, Half, Most = nil, nil, 0

	for _, W in ipairs(Flat) do
		local Other = MirroredHalf(W, Flat)
		local Lift  = LiftOf(W) + (Other and LiftOf(Other) or 0)

		if Lift > Most then Best, Half, Most = W, Other, Lift end
	end

	local All = {}

	-- A stabilator's angle is mostly its own deflection, it says nothing about a stall unless it is the main wing
	for _, W in ipairs(Flat) do
		if W == Best or W == Half or LiftOf(W) > LiftOf(Best) * 0.5 and not IsAllMoving(W) then All[#All + 1] = W end
	end

	return Best, All
end

local function UseSurfaces(SelfTbl, Aero, Heads, Surfaces, Own)
	-- A rotor head answers through its flapping, a good deal slower than a control surface
	local Rotary = false

	for _, C in ipairs(Heads) do
		if C.Kind ~= "Puffer" then Rotary = true end
	end

	SelfTbl.MixerAll, SelfTbl.MixerNatural = Surfaces, Own
	SelfTbl.Mixer      = nil
	SelfTbl.MixerAero  = Aero
	SelfTbl.FlightPace = Rotary and 0.35 or 1
end

-- Measures the surfaces again after a bake, a bit every tick. Until it's done it steers by the last time
local function RemeasureSurfaces(self, SelfTbl, Base, State)
	local Job = SelfTbl.MixerJob

	if not Job then
		if SelfTbl.MixerAero == State.Aero then return end

		local Aero, Heads = State.Aero, self:AutogyroChannels(Base, State)

		Job = coroutine.create(function() UseSurfaces(SelfTbl, Aero, Heads, MeasureSurfaces(State, Heads, coroutine.yield)) end)

		SelfTbl.MixerJob = Job
	end

	for _ = 1, math.ceil((#SelfTbl.MixerAll + 5) / MeasureTicks) do
		local Ok, Err = coroutine.resume(Job)

		if not Ok then
			Flight.DeflectionOverride = nil
			ErrorNoHalt("ACF control surface measuring failed: " .. tostring(Err) .. "\n")
		end

		if coroutine.status(Job) == "dead" then
			SelfTbl.MixerJob = nil
			return
		end
	end
end

--- Flies the aircraft: mouse aim instructor, keyboard and Wire, throttle. Runs every tick while someone's in the seat
local function Wrap(Angle) return atan2(math.sin(Angle), math.cos(Angle)) end

-- How fast and which way the target's being dragged, rad/s as a world rotation, and how much of a steady drag that is
local function TrackDrag(SelfTbl, Aim)
	local Dt   = engine.TickInterval()
	local Dir  = Aim:GetNormalized()
	local Last = SelfTbl.FlightDragDir or Dir
	local Turn = Last:Cross(Dir) / Dt
	local Rate = Turn:Length()

	if Rate > DragMost then Turn = Turn * (DragMost / Rate) end

	local Drag = SelfTbl.FlightDrag or Vector()

	Drag = Drag + (Turn - Drag) * min(Dt / DragEase, 1)
	Rate = Drag:Length()

	-- How far it went without stopping or turning back
	local Swept = SelfTbl.FlightSwept or 0

	Swept = Rate > DragFrom and Turn:Dot(Drag) >= 0 and min(Swept + Rate * Dt, DragSwept) or Swept * (1 - min(Dt / DragEase, 1))

	SelfTbl.FlightDrag, SelfTbl.FlightDragDir, SelfTbl.FlightSwept = Drag, Dir, Swept

	return Drag, Clamp((Rate - DragFrom) / (DragFull - DragFrom), 0, 1) * Clamp((Swept - DragSweep) / (DragSwept - DragSweep), 0, 1)
end

-- Roll, pitch and yaw towards a target T in the base frame, flown like a dogfight.
-- Drag is the turn that follows a target that's being dragged along, in the base frame, and Steady how much it flies that.
-- Real is where the target is right now, T where it's going to be. Level is which way is up and Limit how much angle the wing has to turn with
local function AimErrors(SelfTbl, State, T, Real, Off, Side, Level, Alpha, Limit, Speed, Drag, Steady)
	-- Roll the lift towards the target plus one g of up: wings level for small corrections, banked hard for big turns,
	-- and over the top for a target below. No steeper than the wing can hold up
	local Flat = sqrt(Level.y * Level.y + Level.z * Level.z)
	local UpY, UpZ = 0, 1

	if Flat > 0.05 then UpY, UpZ = Level.y / Flat, Level.z / Flat end

	local Above  = (T.y * UpY + T.z * UpZ) / Side
	local Beside = (T.y * UpZ - T.z * UpY) / Side
	local Pull = min(Off * TurnRoll * (1 - Steady * (1 - DragCatch)), TurnPull)
	local G    = (State.LiftZ or 0) / (State.MassProperties.Real.Mass * 9.81)

	if Alpha > 0.01 and G > 0.2 then
		local Most = G * max(Limit / Alpha, 1)

		Pull = min(Pull, sqrt(max(Most * Most - 1, 0.04)))
	end

	-- Somewhere below, the pull down cancels the one g of up and the least bit to the side would throw it from wing to wing.
	-- So for a target about straight below it makes up its mind: wings level and push if it's close, or over the top
	local Dive  = SelfTbl.FlightDive
	local Width = max(sqrt(Real.y * Real.y + Real.z * Real.z), 1e-6)
	local Under = -(Real.y * UpY + Real.z * UpZ) / Width
	local Aside = abs(Real.y * UpZ - Real.z * UpY) / Width
	local Far   = atan2(Width, Real.x)

	if Under < 0 or Aside > DiveWide or Dive == "Over" and Far < RollOverTo then
		Dive = nil
	elseif not Dive and Aside < DiveNarrow or Dive == "Push" then
		Dive = Under * Far > RollOverFrom and "Over" or "Push"
	end

	SelfTbl.FlightDive = Dive

	local Lift, Turn = Above * Pull + Flat, Beside * Pull

	-- Going round with it takes this many g, that's the bank to hold
	if Steady > 0 then
		local Need = Speed / (9.81 * Flight.GetGravityScale()) * Steady
		local AcrossY, AcrossZ = Drag.z * Need, -Drag.y * Need

		Lift, Turn = Lift + AcrossY * UpY + AcrossZ * UpZ, Turn + AcrossY * UpZ - AcrossZ * UpY
	end

	if Dive == "Push" then
		-- There's less lift to turn with while it pushes, and past zero g a bank turns it the other way
		Lift, Turn = max(Flat, 0.05), Turn * Clamp(G, 0, 1)
	elseif Dive == "Over" then
		-- All the way over if it's straight below, the g of up only helps from there
		Lift = Above * Pull + Flat * Clamp((abs(Beside) - DiveNarrow) / (DiveWide - DiveNarrow), 0, 1)
	end

	local Tilt, Want = atan2(UpY, UpZ), atan2(-Turn, Lift)
	local Roll  = Wrap(Want - Tilt)
	local Pitch = min(-T.z / Side * Off, PushLoad * 9.81 / max(Speed, 30) * 2 * Damping / Natural[2])

	-- Small corrections go straight at where the target is now, with the rudder and the elevator both
	local Near = (1 - Clamp((Off - NoseNear) / (NoseFar - NoseNear), 0, 1)) * (1 - Steady)
	local Yaw  = Clamp(T.y / Side * Off * YawShare, -MaxYawAim, MaxYawAim) * (1 - Steady)
	local Nose = Clamp(atan2(Real.y, max(Real.x, 0.1)) * NoseShare, -MaxNoseAim, MaxNoseAim)

	local Up   = atan2(-Real.z, max(Real.x, 0.1)) * (NosePull + (1 - NosePull) * Steady)

	-- Pulling doesn't brake for it from far off, the wing has more to give than that
	if Up < 0 then Pitch = min(Pitch, Up) end

	-- It doesn't push while it's still rolling over to pull
	if Dive == "Over" then Pitch = min(Pitch, 0) end

	-- Nor does it pull into a big turn before it's rolled most of the way in, that only takes the nose up and then it has to
	-- come back down. Already banked with the target above the wings it's fine, and so are small corrections
	if Pitch < 0 and Off > NoseNear then
		local Ready = Clamp((max(math.cos(Roll), T.z / Side) - PullFrom) / (PullFull - PullFrom), 0, 1)
		local Big   = Clamp((Off - NoseNear) / (NoseFar * 2 - NoseNear), 0, 1)

		Pitch = Pitch * (1 - Big * (1 - Ready))
	end

	-- Once it's on target there's no hurry to get the wings level
	if abs(Want) < abs(Tilt) then
		local Most = LevelSlow + math.pi * Clamp((Off - LevelNear) / (LevelFar - LevelNear), 0, 1) + max(abs(Tilt) - LevelBank, 0) * LevelSteep

		-- Or while the bank it has is still good for pulling the nose on
		if Off < NoseFar * 2 and Off > LevelNear * 0.5 and Dive ~= "Over" then Most = Most + (LevelSlow - Most) * Clamp((T.z / Side - KeepBank) / 0.3, 0, 1) end

		Roll = Clamp(Roll, -Most, Most)
	end

	return Roll, Pitch, Yaw + (Nose - Yaw) * Near, Near
end

-- Starts out holding what it's doing right now, or wings level if it's close
local function NewHold(Base)
	local Level = Base:WorldToLocal(Base:GetPos() + vector_up)
	local Bank  = atan2(Level.y, Level.z)

	return { Bank = abs(Bank) > KeyDetent and Bank or 0, Nose = asin(Clamp(Base:GetForward().z, -1, 1)), Stick = 0 }
end

-- Flying on the keys. They move the bank and nose angle it holds, and stop at level on the way past.
-- Gives the errors, the pitch rate while that key's held, and the rates that only come from going round in a turn
local function HoldAttitude(SelfTbl, Base, Phys, Level, W, Roll, Pitch)
	local Hold = SelfTbl.FlightHold
	local Bank = atan2(Level.y, Level.z)
	local Nose = asin(Clamp(Base:GetForward().z, -1, 1))
	local Cos  = math.cos(Bank)
	local Dt   = engine.TickInterval()

	if not Hold then
		Hold = NewHold(Base)
		SelfTbl.FlightHold = Hold
	end

	-- Wire and the ground move it around by themselves, so it picks up from wherever that leaves it
	if SelfTbl.FlightOnGround then
		Hold.Bank, Hold.Nose, Hold.Altitude = 0, Nose, nil

		return 0, 0, Pitch, 0, 0
	end

	-- Bank
	if Roll and (SelfTbl.FlightWire.Roll or 0) ~= 0 or abs(Nose) > KeySteep then
		Hold.Bank = Bank
	elseif not Roll then
		Hold.BankStop, Hold.BankFrom = nil, nil
	elseif not Hold.BankStop then
		Hold.BankFrom = Hold.BankFrom or Hold.Bank

		local Old = Hold.Bank
		local New = Old + Roll * KeyBankRate * Dt

		if Old * New < 0 and abs(Old) < 1 and abs(Hold.BankFrom) > KeyDetent then
			New, Hold.BankStop = 0, true
		else
			New = Bank + Clamp(Wrap(New - Bank), -KeyBankLead, KeyBankLead)
		end

		Hold.Bank = Wrap(New)
	end

	-- Nose
	local Wired = (SelfTbl.FlightWire.Pitch or 0) ~= 0

	if Pitch then
		Hold.Altitude = nil
		Hold.NoseFrom = Hold.NoseFrom or Nose

		-- Gently, and the faster it goes the more so
		local Most = min(KeyPitchLoad * 9.81 * Flight.GetGravityScale() / max(Phys:GetVelocity():Length() * InchToMeter, 1) / KeyPitchRate, 1)
		local Step = Dt / KeyPitchRamp

		Hold.Stick = Clamp(Wired and Pitch or Hold.Stick + Clamp(Pitch * Most - Hold.Stick, -Step, Step), -1, 1)
		Hold.Nose  = Nose - W.y * Cos * KeyEase

		Pitch = Hold.Stick

		-- Down is positive for the key and up for the nose, so it's on the way to level with both the same
		Hold.ToLevel = not Wired and Cos > 0.5 and Pitch * Nose > 0

		if not Wired and abs(Hold.NoseFrom) > KeyLevel and Hold.NoseFrom * Hold.Nose <= 0 and Cos > 0.5 then Hold.NoseStop = true end
		if Hold.NoseStop then Hold.Nose, Pitch = 0, nil end
	else
		if Hold.ToLevel and abs(Hold.Nose) < KeyCatch then Hold.Nose = 0 end

		Hold.Stick, Hold.NoseFrom, Hold.NoseStop, Hold.ToLevel = 0, nil, nil, nil
	end

	-- The altitude it was told to keep decides where the nose goes
	local Vel   = Phys:GetVelocity() * InchToMeter
	local Speed = max(Vel:Length(), 1)
	local Path  = asin(Clamp(Vel.z / Speed, -1, 1))

	Hold.Lift = (Hold.Lift or Nose - Path) + (Nose - Path - (Hold.Lift or Nose - Path)) * Dt

	if Hold.Altitude then
		local Climb = (Hold.Altitude - Base:GetPos().z) * InchToMeter * ClimbGain

		Hold.Nose = Clamp(asin(Clamp(Climb / Speed, -1, 1)), -ClimbMost, ClimbMost) + Hold.Lift
	end

	-- Going round in a turn rolls and pitches it a little by itself, that's not something to damp
	local Round = W:Dot(Level)
	local RollError = abs(Nose) > KeySteep and 0 or Wrap(Hold.Bank - Bank)

	return RollError, -(Hold.Nose - Nose) * Cos / max(Cos * Cos, 0.15), Pitch, Round * Level.x, Round * Level.y
end

function ENT:ProcessFlight(SelfTbl)
	local Base  = self:ACF_GetUserVar("Baseplate")
	local State = IsValid(Base) and Flight.GetState(Base)

	SelfTbl.Flying = State and true or false
	RecacheBindNW(self, SelfTbl, "AHS_Flight", SelfTbl.Flying, self.SetNWBool)

	if not State or not State.Aero or not State.MassProperties then return end

	local Phys = State.Phys
	if not IsValid(Phys) then return end

	if not SelfTbl.FlightPowerplantTime or SelfTbl.FlightPowerplantTime < CurTime() then
		SelfTbl.FlightPowerplantTime = CurTime() + 2
		FindPowerplant(self, Base)
	end

	-- Helicopters fly on their rotors with a governor on the throttle
	if SelfTbl.FlightHeli then
		SelfTbl.FlightWarn = 0

		return self:ProcessHeli(SelfTbl, Base, State, Phys)
	end

	UpdateThrottle(SelfTbl)
	UpdateBurners(SelfTbl, Base, State, Phys)
	UpdateGear(SelfTbl)

	if not SelfTbl.MixerAll then
		local Heads = self:AutogyroChannels(Base, State)

		UseSurfaces(SelfTbl, State.Aero, Heads, MeasureSurfaces(State, Heads))
	end

	-- New wings don't know their angle until they've been flown for a tick
	local Wings = State.Aero.Wings

	if SelfTbl.MainAero ~= State.Aero and (not SelfTbl.MainAero or not Wings[1] or Wings[1].Alpha) then
		SelfTbl.MainAero = State.Aero
		SelfTbl.MainWing, SelfTbl.MainWings = MainWings(State)
		SelfTbl.FlightLastAlpha = nil -- and start out at their own, that isn't the aircraft turning
	end

	UpdateMixer(SelfTbl)
	MoveFlaps(SelfTbl)

	local Real  = State.MassProperties.Real
	local V     = Phys:WorldToLocalVector(Phys:GetVelocity()) * InchToMeter
	local Speed = V:Length()
	local W     = Phys:GetAngleVelocity() * (math.pi / 180)
	local Rates = { W.x, W.y, W.z }
	local Beta  = atan2(V.y, V.x)

	-- Where to point the nose: Wire AimPos, else the camera. Free look holds the last one
	local Aim = SelfTbl.FlightWire.AimPos
	if Aim then
		Aim = Aim - Base:GetPos()
	elseif GetBindState(SelfTbl, "FreeLook") and SelfTbl.FlightLastAim then
		Aim = SelfTbl.FlightLastAim
	else
		Aim = (SelfTbl.CamAng or Base:GetAngles()):Forward()
	end

	SelfTbl.FlightLastAim = Aim

	-- Where the target will be against the nose a moment from now, so it eases off before it gets there
	local T  = Base:WorldToLocal(Base:GetPos() + Aim:GetNormalized())
	local Target = T
	-- Not with the roll, that only turns it round the nose

	local Drag, Steady = TrackDrag(SelfTbl, Aim)

	-- How that turns the base, which isn't the nose swinging past the target
	Drag = Base:WorldToLocal(Base:GetPos() + Drag)

	T = (T - Vector(0, W.y - Drag.y * Steady, W.z - Drag.z * Steady):Cross(T) * AimLead):GetNormalized()

	local Ax = Clamp(T.x, -1, 1)
	local Off = acos(Ax)
	local Side = sqrt(T.y * T.y + T.z * T.z)

	local Manual = {
		ManualAxis(SelfTbl, "RollLeft", "RollRight", "Roll", 1),
		ManualAxis(SelfTbl, "PitchUp", "PitchDown", "Pitch", -1),
		ManualAxis(SelfTbl, "YawRight", "YawLeft", "Yaw", -1),
	}

	-- Pitching by hand takes the nose off the target, and it would roll over to pull back to it. So the target waits until that's let go.
	-- Rolling or yawing by hand leaves it be, the other axes still fly to it
	local Aiming = SelfTbl.FlightMouseAim and not Manual[2]

	-- Errors as a rotation, base frame: +x rolls right, +y pitches down, +z yaws left
	local Errors, Near = { 0, 0, 0 }, 0
	local Feed = { 0, 0, 0 } -- turning rates that are meant to be there

	-- How much the wing may still pull, as an angle of attack. The keys stay out of a stall, the mouse goes a bit into one,
	-- and neither gets close to tearing off the weakest joint
	local Wing  = SelfTbl.MainWing
	local Alpha = Wing and Wing.Alpha or 0
	-- Flaps move it, and only on one side
	local Safe  = Wing and (Wing.StallUp or Wing.StallAngle) * StallMargin or 0
	local Limit = SelfTbl.FlightMouseAim and Safe / StallMargin * StallPull or Safe
	local Push  = Wing and (Wing.StallDown or Wing.StallAngle) * StallMargin or 0
	local Load  = Wing and StructureLoad(SelfTbl.MainWings or State.Aero.Wings) or 0

	if Load > 0.25 then
		local Most = abs(Alpha) * LoadMargin / Load

		Limit, Push = min(Limit, Most), min(Push, Most)
	end

	-- How fast the wing's angle changes, smoothed: tick to tick it's mostly noise
	local RawRate   = (Alpha - (SelfTbl.FlightLastAlpha or Alpha)) / engine.TickInterval()
	local AlphaRate = (SelfTbl.FlightAlphaRate or 0) + (RawRate - (SelfTbl.FlightAlphaRate or 0)) * 0.15

	SelfTbl.FlightLastAlpha, SelfTbl.FlightAlphaRate = Alpha, AlphaRate

	-- A stall on either side spins it. The mouse goes into one on purpose, so there it has to be a deep one
	local Stalled, Lost = false, false
	local Deep = SelfTbl.FlightMouseAim and StallDeep or 1

	for _, Main in ipairs(SelfTbl.MainWings or {}) do
		local Angle = Main.Alpha

		if Angle then
			local Up, Down = Main.StallUp or Main.StallAngle, Main.StallDown or Main.StallAngle

			if Angle > Up or -Angle > Down then Stalled = true end
			if Angle > Up * Deep or -Angle > Down then Lost = true end
		end
	end

	-- 1 stall, 2 overload, for the HUD
	SelfTbl.FlightWarn = Stalled and 1 or Load > LoadMargin and 2 or 0

	-- Getting the nose down after a stall: wings level and push, mouse or keys. Rolling over to pull towards a target below,
	-- the quick way when there's speed to spare, only puts it in a spin
	local Level     = Base:WorldToLocal(Base:GetPos() + vector_up)
	local LevelRoll = -atan2(Level.y, Level.z)
	local Now       = CurTime()

	-- The mouse only once it stays there
	SelfTbl.FlightLostAt = Lost and (SelfTbl.FlightLostAt or Now) or nil
	Lost = Lost and (not SelfTbl.FlightMouseAim or Now - SelfTbl.FlightLostAt > StallHeld)

	if Lost then SelfTbl.FlightStalledAt = Now end

	local Since      = Now - (SelfTbl.FlightStalledAt or -RecoverMost)
	local Diving     = Manual[2] and Manual[2] > 0 or not Manual[2] and Aim:GetNormalized().z < Base:GetForward().z
	local Recovering = SelfTbl.FlightMouseAim and Diving and not SelfTbl.FlightOnGround and Since < RecoverMost and (Since < RecoverTime or abs(LevelRoll) > RecoverBank)

	if Recovering then
		Errors[1] = LevelRoll

		if Aiming and Side > 1e-6 then Errors[2] = min(-T.z / Side * Off, RecoverPush) end

		-- On its side the target is off to the side too, pushing at that doesn't get the wing flying again
		if Aiming and (Stalled or abs(LevelRoll) > RecoverBank) then Errors[2] = max(Errors[2], min(Alpha, RecoverPush)) end
	elseif Aiming and Side > 1e-6 then
		Errors[1], Errors[2], Errors[3], Near = AimErrors(SelfTbl, State, T, Target, Off, Side, Level, Alpha, min(Limit, Safe), Speed, Drag, Steady)

		-- Keeps pulling at the pace it's dragged
		Feed[2] = Drag.y * Steady
	end

	-- Or hands on the keys, holding the bank and nose angle they leave it at
	local Held = not SelfTbl.FlightMouseAim

	if Held then
		Errors[1], Errors[2], Manual[2], Feed[1], Feed[2] = HoldAttitude(SelfTbl, Base, Phys, Level, W, Manual[1], Manual[2])

		-- Rolling on the wheels is up to the keys themselves
		if not SelfTbl.FlightOnGround and (SelfTbl.FlightWire.Roll or 0) == 0 then Manual[1] = nil end
	else
		SelfTbl.FlightHold = nil
	end

	-- On the wheels the rudder and the gear turn it together, and the wings stay level
	local GroundRate

	if SelfTbl.FlightOnGround then
		local Steer = SteerInput(SelfTbl, Manual[3])
		local Most  = GroundTurn / max(abs(V.x), 1)

		if Steer ~= 0 then
			GroundRate = Steer * Most

			-- The same keys roll it in the air
			if Manual[1] and (SelfTbl.FlightWire.Roll or 0) == 0 and Manual[1] * Steer > 0 then Manual[1] = nil end
		else
			local Heading = atan2(-T.y, T.x)

			GroundRate = Aiming and V.x > AimSteerFrom and abs(Heading) < AimSteerMost and Clamp(Heading, -Most * 0.5, Most * 0.5) or 0
		end

		Errors[1] = LevelRoll
		Errors[3] = 0

		SteerGears(SelfTbl, Base, GroundRate, abs(V.x))
	elseif SelfTbl.FlightGears and next(SelfTbl.FlightGears) then
		SteerGears(SelfTbl, Base, 0, 1)
	end

	-- Surfaces bite harder the faster it goes. Slow, or with small ones, the instructor can't ask for as much:
	-- running them from stop to stop only sets it swinging
	-- Wings and surfaces alike lift more per degree as it gets near the speed of sound
	local Squeeze = sqrt((1 - (RefSpeed / SoundSpeed) ^ 2) / (1 - min(Speed / SoundSpeed, 0.7) ^ 2))
	local Thin  = (State.AirDensity or Flight.AirDensity) / Flight.AirDensity -- and less in thin air
	local Q     = (Speed * Speed) / (RefSpeed * RefSpeed) * Squeeze * Thin
	local K     = Flight.GetGravityScale()
	local Mixer = SelfTbl.Mixer or {}
	local Own   = SelfTbl.MixerNatural

	local Agility = SelfTbl.FlightPace or 1
	local Wanted, Pace = { 0, 0, 0 }, {}
	local Inertia = { Real.XX, Real.YY, Real.ZZ }

	for I = 1, 3 do
		local N     = Natural[I] * Agility
		local Error = Errors[I]

		if Mixer[1] then
			-- A rotor head or puffer doesn't need the airspeed, those keep their own pace
			local Most = Authority * Own[I].Most * (Agility < 1 and max(Q, 1) or Q) * K / Inertia[I]

			-- As quick as the travel allows, and as the surfaces can move that travel
			-- Putting the nose on with the rudder is only ever a few degrees, so it can be a lot keener about those
			local Full = I == 3 and FullError + (NoseError - FullError) * Near or FullError

			N = max(min(N, sqrt(Most / Full), (Most / Full * SlewShare * Own[I].Pace) ^ (1 / 3)), 0.3)

			if I == 3 then
				-- A strong fin does this by itself and more rudder on top only swings it, one that pulls it round needs more
				-- Getting the nose on with the rudder takes a bit of sideslip, and then it holds against the fin instead
				local Fin = Own.Slip[3] * Q * K / (Inertia[3] * N * N)

				Error = Error + Beta * (Clamp(Coordinate - Fin, 0, 3) * (1 - Near) - max(Fin, 0) * NoseFin * Near)
			end

			-- Far off it turns no faster than it can stop again
			local Reach = 2 * Damping / N * sqrt(Most * abs(Error))

			Error = Clamp(Error, -Reach, Reach)
		end

		Pace[I] = N

		if I == 3 and GroundRate then
			Wanted[I] = (-GroundRate - Rates[I]) * 2 * N
		elseif Manual[I] then
			-- Keys and Wire ask for a turn rate, nothing holds them back
			local Rate = Manual[I] * MaxRate[I]

			-- But the nose comes up gently for takeoff, or it's past the stall before the tail can catch it
			if I == 2 and SelfTbl.FlightOnGround then Rate = max(Rate, -RotateRate * 2)
			elseif I == 2 and Held then Rate = Manual[I] * KeyPitchRate end

			Wanted[I] = (Rate - Rates[I]) * 2 * N
		else
			Wanted[I] = N * N * Error - 2 * Damping * N * (Rates[I] - Feed[I])
		end
	end

	-- Nothing pulls the wings off, other than Wire and the keys taking over from the mouse.
	-- Lift goes with the wing's angle, so it flies the angle up to the limit and no further. Nose up is negative
	-- Except pushing out of a stall, that shouldn't end in one on the other side
	if (not Manual[2] or Recovering or Held and not SelfTbl.FlightOnGround and (SelfTbl.FlightWire.Pitch or 0) == 0) and Wing then
		local N = Pace[2]
		local Lead = 2 * Damping * N * AlphaRate

		Wanted[2] = Clamp(Wanted[2], N * N * (Alpha - Limit) + Lead, N * N * (Alpha + Push) + Lead)
	end

	-- Moment that turns it that fast, with every flight force scaled to game gravity
	local Mx = (Real.XX * Wanted[1] + Real.XY * Wanted[2] + Real.XZ * Wanted[3]) / K
	local My = (Real.XY * Wanted[1] + Real.YY * Wanted[2] + Real.YZ * Wanted[3]) / K
	local Mz = (Real.XZ * Wanted[1] + Real.YZ * Wanted[2] + Real.ZZ * Wanted[3]) / K

	-- Cancel whatever else turns it, the aircraft's own trim, propeller torque, a shot off wing:
	-- last tick's moment minus what the surfaces were adding to it.
	-- What the aircraft does against sideslip and turning in roll and yaw is left alone, it keeps it flying straight
	-- and damps the wallowing. Pitch is all the instructor's, its own damping would only fight a turn
	local Trim = { 0, 0, 0 }

	if State.MomentX and Own then
		local Slip, RX, RY, RZ = Own.Slip, Own.RateX, Own.RateY, Own.RateZ
		local SlipQ, Air = Beta * Q, Speed / RefSpeed * Squeeze * Thin
		local P, R, Y = Rates[1] * Air, Rates[2] * Air, Rates[3] * Air
		local Bx = State.MomentX - Slip[1] * SlipQ - RX[1] * P - RY[1] * R - RZ[1] * Y
		local By = State.MomentY
		local Bz = State.MomentZ - Slip[3] * SlipQ - RX[3] * P - RY[3] * R - RZ[3] * Y

		for _, S in ipairs(Mixer) do
			local Ent = S.Ent

			if IsValid(Ent) then
				local Delta

				if S.Kind == "Puffer" then
					Delta = (Ent.Thrust or 0) / max(S.Ref, 1)
				elseif S.Kind then
					Delta = rad(S.Kind == "CyclicX" and Ent.CyclicX or Ent.CyclicY) * (Ent.Thrust or 0) / (Real.Mass * 9.81)
				else
					-- Where it was for that moment, not where it's got to since. Moving fast, the difference would feed itself
					Delta = ((State.Deflections and State.Deflections[Ent] or rad(Ent:GetDeflection())) - S.Rest) * Q
				end

				-- What it does on the side isn't in the mix, so that stays in here to be cancelled
				Bx, By, Bz = Bx - S.Used[1] * Delta, By - S.Used[2] * Delta, Bz - S.Used[3] * Delta
			end
		end

		-- The main wheels sit behind the center of mass and hold the nose down, so lifting it has to beat them too.
		-- Whatever helps lift it is welcome, like jets below the center of mass
		if SelfTbl.FlightOnGround then
			local Pull = SelfTbl.FlightWheelPull or 0

			Pull = Pull + ((State.GroundMomentY or 0) - Pull) * WheelEase
			SelfTbl.FlightWheelPull = Pull

			if Wanted[2] < 0 then By = max(By + Pull * Clamp(1.3 * (1 + Rates[2] / RotateRate), 0, 1), 0) end

			-- The tyres hold on to where it's going, so the rudder has to beat them too
			local Twist = SelfTbl.FlightWheelTwist or 0

			Twist = Twist + ((State.GroundMomentZ or 0) - Twist) * WheelEase
			SelfTbl.FlightWheelTwist = Twist

			Bz = Bz + Twist
		else
			SelfTbl.FlightWheelPull  = 0
			SelfTbl.FlightWheelTwist = 0
		end

		Mx, My, Mz = Mx - Bx, My - By, Mz - Bz
		Trim[1], Trim[2], Trim[3] = -Bx, -By, -Bz

		-- Keys and Wire get the rate they ask for, so its own damping at that rate is made up for
		local CmdP = Manual[1] and Manual[1] * MaxRate[1] * Air or 0
		local CmdY = GroundRate and -GroundRate * Air or Manual[3] and Manual[3] * MaxRate[3] * Air or 0

		Mx, Mz = Mx - RX[1] * CmdP - RZ[1] * CmdY, Mz - RX[3] * CmdP - RZ[3] * CmdY
	end

	-- Ailerons only dig a stalled wing in deeper, leave them be until it flies again
	if Lost and not Manual[1] then Mx = 0 end

	-- A surface's bite grows with the speed, a rotor head tilts its thrust, which was measured as the aircraft's weight,
	-- and a puffer has as much as its engines can spare right now
	local Weight = Real.Mass * 9.81

	for I = #Mixer, 1, -1 do
		local S = Mixer[I]
		local Ent = S.Ent

		if not IsValid(Ent) then
			table.remove(Mixer, I)
			SelfTbl.MixerAero = nil
		else
			if S.Kind == "Puffer" then
				S.Bite = max(Ent:MaxThrust() / max(S.Ref, 1), 0.05)
			elseif S.Kind then
				S.Bite = max((Ent.Thrust or Weight) / Weight, 0.2)
			else
				S.Bite = max(Q, 0.02)
			end

			S.X, S.Lo, S.Hi = 0, (S.Min - S.Rest) * S.Bite, (S.Max - S.Rest) * S.Bite
		end
	end

	-- Holding the nose up and out of a stall comes first, then keeping it straight, and what's left rolls it
	-- On the wheels it's all for the pitch, they keep it level
	local GotY = AddMoment(Mixer, 2, My, SelfTbl.FlightOnGround and 1 or PitchShare)
	local GotZ = AddMoment(Mixer, 3, Mz)
	local GotX = AddMoment(Mixer, 1, Mx)

	-- For the diagnostics
	if SelfTbl.Diagnosing then SelfTbl.FlightMoments = { Want = { Mx, My, Mz }, Got = { GotX, GotY, GotZ }, Trim = Trim } end

	local Heads = {}

	for _, S in ipairs(Mixer) do
		local Ent = S.Ent

		if S.Kind == "Puffer" then
			Ent:SetPuff(S.X / S.Bite)
		else
			local Target = math.Round(deg(S.Rest + S.X / S.Bite), 1)

			if S.Kind then
				Heads[Ent] = Heads[Ent] or { 0, 0 }
				Heads[Ent][S.Kind == "CyclicX" and 1 or 2] = Target
			elseif Target ~= S.Sent then
				S.Sent = Target
				Ent:SetTargetDeflection(Target)
			end
		end
	end

	for Rotor, Tilt in pairs(Heads) do Rotor:SetTargetCyclic(Tilt[1], Tilt[2]) end

	SelfTbl.FlightSpeed = Speed
	SelfTbl.FlightAlpha = atan2(-V.z, V.x)

	RemeasureSurfaces(self, SelfTbl, Base, State)
end

--- Readouts for the HUD and Wire, a few times a second
function ENT:ProcessFlightReadouts(SelfTbl)
	if not SelfTbl.Flying then return end

	local Base  = self:ACF_GetUserVar("Baseplate")
	local State = IsValid(Base) and Flight.GetState(Base)
	if not State or not State.MassProperties then return end

	local Phys  = State.Phys
	local Speed = SelfTbl.FlightSpeed or 0
	local Climb = IsValid(Phys) and Phys:GetVelocity().z * InchToMeter or 0
	local G     = (SelfTbl.FlightHeli and State.ForceZ or State.LiftZ or 0) / (State.MassProperties.Real.Mass * 9.81)

	-- Sea level is the height the baseplate spawned at
	local Altitude = (Base:GetPos().z - (Base.SpawnHeight or 0)) * InchToMeter
	if self:GetAltitudeUnit() == 1 then Altitude = Altitude * MeterToFoot end

	local Unit  = self:GetSpeedUnitInfo().Scale
	local Alpha = deg(SelfTbl.FlightAlpha or 0)

	RecacheBindOutput(self, SelfTbl, "Airspeed", Speed * Unit)
	RecacheBindOutput(self, SelfTbl, "Altitude", Altitude)
	RecacheBindOutput(self, SelfTbl, "VerticalSpeed", Climb)
	RecacheBindOutput(self, SelfTbl, "GForce", G)
	RecacheBindOutput(self, SelfTbl, "AoA", Alpha)
	RecacheBindOutput(self, SelfTbl, "Throttle", SelfTbl.FlightThrottle)

	RecacheBindNW(self, SelfTbl, "AHS_IAS", math.Round(Speed * Unit), self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_Alt", math.Round(Altitude), self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_Mach", math.Round(Speed / SoundSpeed, 2), self.SetNWFloat)
	RecacheBindNW(self, SelfTbl, "AHS_VS", math.Round(Climb, 1), self.SetNWFloat)
	RecacheBindNW(self, SelfTbl, "AHS_G", math.Round(G, 1), self.SetNWFloat)
	RecacheBindNW(self, SelfTbl, "AHS_AoA", math.Round(Alpha), self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_Throttle", math.Round(SelfTbl.FlightThrottle), self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_MouseAim", SelfTbl.FlightMouseAim, self.SetNWBool)

	local Hold = not SelfTbl.FlightHeli and not SelfTbl.FlightOnGround and SelfTbl.FlightHold or nil
	local Keep = Hold and Hold.Altitude and (Hold.Altitude - (Base.SpawnHeight or 0)) * InchToMeter

	if Keep and self:GetAltitudeUnit() == 1 then Keep = Keep * MeterToFoot end

	RecacheBindNW(self, SelfTbl, "AHS_Holding", Hold and true or false, self.SetNWBool)
	RecacheBindNW(self, SelfTbl, "AHS_HoldBank", Hold and math.Round(deg(Hold.Bank)) or 0, self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_HoldNose", Hold and math.Round(deg(Hold.Nose)) or 0, self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_HoldAltitude", Keep and math.Round(Keep) or -99999, self.SetNWInt)

	RecacheBindNW(self, SelfTbl, "AHS_Warn", SelfTbl.FlightWarn or 0, self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_LandingGear", SelfTbl.FlightGearState or -1, self.SetNWInt)
	RecacheBindNW(self, SelfTbl, "AHS_Flaps", SelfTbl.FlightHasFlaps and not SelfTbl.FlightHeli and SelfTbl.FlightFlaps or -1, self.SetNWInt)

	-- Blackout follows the hardest pushed living pilot, drones have none
	local Con, PilotG = Base:CFW_GetContraption(), 0

	for Crew in pairs(Con and Con.CrewsByType and Con.CrewsByType.Pilot or {}) do
		if Crew.IsAlive then PilotG = math.max(PilotG, Crew.GForce or 0) end
	end

	-- Crew G has no direction, so the sign comes from the lift
	RecacheBindNW(self, SelfTbl, "AHS_PilotG", math.Round(G < 0 and -PilotG or PilotG, 1), self.SetNWFloat)
end

ENT.AddBindHandler("FlightMode", function(_, SelfTbl)
	if not SelfTbl.Flying then return end

	SelfTbl.FlightMouseAim = not SelfTbl.FlightMouseAim
end)

-- Keeps the altitude it's at until the nose gets moved by hand. That's flying on the keys, so the mouse lets go
ENT.AddBindHandler("AltitudeHold", function(Entity, SelfTbl)
	if not SelfTbl.Flying or SelfTbl.FlightHeli or SelfTbl.FlightOnGround then return end

	local Hold = SelfTbl.FlightHold

	if Hold and Hold.Altitude then
		Hold.Altitude = nil
		return
	end

	local Base = Entity:ACF_GetUserVar("Baseplate")
	if not IsValid(Base) then return end

	SelfTbl.FlightMouseAim = false
	SelfTbl.FlightHold = Hold or NewHold(Base)
	SelfTbl.FlightHold.Altitude = Base:GetPos().z
end)

ENT.AddBindHandler("Flaps", function(_, SelfTbl)
	if not SelfTbl.Flying or SelfTbl.FlightHeli or not SelfTbl.FlightHasFlaps then return end

	SelfTbl.FlightFlaps = (SelfTbl.FlightFlaps + 1) % 3
end)

-- Raises it if it's down, lowers it otherwise. Won't raise with weight on the wheels
ENT.AddBindHandler("LandingGear", function(_, SelfTbl)
	if not SelfTbl.Flying or not SelfTbl.FlightGears then return end

	local Lower = (SelfTbl.FlightGearState or 2) ~= 2
	if not Lower and SelfTbl.FlightOnGround then return end

	for Gear in pairs(SelfTbl.FlightGears) do
		if IsValid(Gear) then Gear:SetDeploy(Lower) end
	end
end)

do -- Wire
	local function SetWire(Name)
		ACF.AddInputAction("acf_controller", Name, function(Controller, Value)
			Controller.FlightWire[Name] = isnumber(Value) and Value or nil
		end)
	end

	SetWire("Pitch")
	SetWire("Roll")
	SetWire("Yaw")

	-- Takes over from the keys once something drives it
	ACF.AddInputAction("acf_controller", "Throttle", function(Controller, Value)
		Controller.FlightWire.Throttle = isnumber(Value) and Value or nil
	end)

	ACF.AddInputAction("acf_controller", "AimPos", function(Controller, Value)
		Controller.FlightWire.AimPos = isvector(Value) and not Value:IsZero() and Value or nil
	end)
end

return Init
