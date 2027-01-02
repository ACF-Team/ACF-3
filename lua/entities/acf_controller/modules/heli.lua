local ACF           = ACF
local Flight        = ACF.Flight
local GetBindState  = ENT.GetBindState

local abs, min, max, rad, deg, Clamp = math.abs, math.min, math.max, math.rad, math.deg, math.Clamp

local InchToMeter = 0.0254
local Gravity     = 9.81
local TestStep    = 2   -- degrees of collective or cyclic when measuring
local ClimbRate   = 6   -- m/s the keys and Wire ask for
local MaxStrafe   = 20  -- degrees of bank for sideways
local MaxNose     = 30  -- degrees the nose follows the camera up or down
local Spun        = 0.9 -- share of rated RPM before it tries to fly
local LiftRate    = 0.6 -- how fast the lift it asks for may change, in weights per second
local DriftLean   = 3   -- degrees of bank per m/s it slides sideways, hands off
local TurnBank    = 30  -- degrees of bank it turns with at speed
local NoseEase    = 3   -- degrees per second the nose backs off when it runs out of collective or cyclic
local HoverHold   = 2   -- degrees of pitch per m/s it drifts forward or back, camera level
local KeyNose     = 15  -- degrees of nose down W asks for
local MouseNose   = 0.25 -- share of the camera's pitch the nose follows in keyboard mode
local FlareHeight = 15  -- meters, an engine off landing starts slowing down here
local CushionTime = 1.1 -- seconds of sink left when it pulls the collective for an engine off landing
local GlideSpeed  = 25  -- m/s, flown engine off, where a rotor comes down slowest
local GroundMask  = bit.bor(MASK_SOLID_BRUSHONLY, MASK_WATER)

-- How hard each axis is pulled onto its target (rad/s) and how damped, roll pitch yaw
local Natural = { 3.5, 3, 2.5 }
local Damping = 0.9

-- How readily the mix gives up roll, pitch, yaw and lift
local RowGive = { 1, 1, 100, 1 }

-- Fastest rate the keys and Wire ask for in manual, rad/s
local MaxRate = { rad(60), rad(40), rad(60) }

local function Init(Entity)
	Entity.FlightRotors = {}
end

-- One rotor's push and turn on the aircraft, real N and N m in the baseplate frame about the COM, at a collective and cyclic in degrees
local function RotorEffect(Base, COM, Rotor, Omega, Collective, CycX, CycY)
	local R = Rotor.Rotor
	local S = {}
	local Tx, Ty, Tz, Thrust, Torque, Mx, My

	for _ = 1, 40 do
		Tx, Ty, Tz, Thrust, _, Torque, Mx, My = Flight.RotorForces(R, S, 0, 0, 0, 0, 0, Omega, rad(Collective), rad(CycX), rad(-CycY), 1, Flight.AirDensity, 0.05)
	end

	local Origin = Base:GetPos()
	local F = Base:WorldToLocal(Origin + Rotor:GetForward())
	local L = Base:WorldToLocal(Origin - Rotor:GetRight())
	local U = Base:WorldToLocal(Origin + Rotor:GetUp())
	local P = (Base:WorldToLocal(Rotor:GetPos()) - COM) * InchToMeter

	local Dir   = F * Tx + L * Ty + U * Tz
	local Force = Dir * Thrust
	local Turn  = P:Cross(Force) + F * Mx + L * My - U * (Torque * R.Spin)

	return { Turn.x, Turn.y, Turn.z, Force.z }, S.Inflow
end

-- Every rotor control and what a degree of it does to roll, pitch, yaw and lift, at rated RPM in a hover
local function MeasureRotors(Base, State, Rotors)
	local Real     = State.MassProperties.Real
	local COM      = Vector(Real.Cx, Real.Cy, Real.Cz) / InchToMeter
	local Channels = {}

	for Rotor in pairs(Rotors) do
		if IsValid(Rotor) and Rotor.Rotor then
			local Omega = Rotor:ACF_GetUserVar("RatedRPM") * math.pi / 30
			local Mid   = Clamp(6, Rotor.CollectiveLow, Rotor.CollectiveHigh)
			local Zero, Inflow = RotorEffect(Base, COM, Rotor, Omega, Mid, 0, 0)

			Rotor.Rotor.HoverInflow = Inflow

			local function Channel(Kind, Collective, CycX, CycY)
				local Moved = RotorEffect(Base, COM, Rotor, Omega, Collective, CycX, CycY)
				local D = {}

				for I = 1, 4 do D[I] = (Moved[I] - Zero[I]) / TestStep end

				Channels[#Channels + 1] = { Rotor = Rotor, Kind = Kind, D = D, Omega = Omega }
			end

			if Rotor.CollectiveHigh > Rotor.CollectiveLow then Channel("Collective", Mid + TestStep, 0, 0) end

			if Rotor.CyclicLimit > 0 then
				Channel("CyclicX", Mid, TestStep, 0)
				Channel("CyclicY", Mid, 0, TestStep)
			end
		end
	end

	return Channels
end

-- Least effort mix of every channel for a wanted roll, pitch, yaw and lift: d = S D^T (D S^2 D^T)^-1 W
-- Rotors bite with the square of their speed, so the mix is worked out every tick
local function Solve(Channels, Want)
	local A = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

	for _, C in ipairs(Channels) do
		local D, S = C.D, C.Scale

		for I = 1, 4 do
			for J = 1, 4 do A[(I - 1) * 4 + J] = A[(I - 1) * 4 + J] + D[I] * D[J] * S * S end
		end
	end

	local Ridge = (A[1] + A[6] + A[11] + A[16]) * 1e-5 + 1e-6

	-- When it can't have everything, yaw goes first. Without a tail rotor only the collective turns it, and the lift went with it
	for I = 1, 4 do A[(I - 1) * 4 + I] = A[(I - 1) * 4 + I] + Ridge * RowGive[I] end

	-- Gauss-Jordan on A x = Want
	local X = { Want[1], Want[2], Want[3], Want[4] }

	for Col = 1, 4 do
		local Pivot = Col

		for Row = Col + 1, 4 do
			if abs(A[(Row - 1) * 4 + Col]) > abs(A[(Pivot - 1) * 4 + Col]) then Pivot = Row end
		end

		if Pivot ~= Col then
			for K = 1, 4 do
				A[(Col - 1) * 4 + K], A[(Pivot - 1) * 4 + K] = A[(Pivot - 1) * 4 + K], A[(Col - 1) * 4 + K]
			end

			X[Col], X[Pivot] = X[Pivot], X[Col]
		end

		local P = A[(Col - 1) * 4 + Col]
		if abs(P) < 1e-12 then return end

		for Row = 1, 4 do
			if Row ~= Col then
				local F = A[(Row - 1) * 4 + Col] / P

				if F ~= 0 then
					for K = Col, 4 do A[(Row - 1) * 4 + K] = A[(Row - 1) * 4 + K] - F * A[(Col - 1) * 4 + K] end

					X[Row] = X[Row] - F * X[Col]
				end
			end
		end
	end

	for I = 1, 4 do X[I] = X[I] / A[(I - 1) * 4 + I] end

	for _, C in ipairs(Channels) do
		local D = C.D
		C.Out = C.Scale * (D[1] * X[1] + D[2] * X[2] + D[3] * X[3] + D[4] * X[4])
	end
end

-- How much harder a degree of collective lifts now than in the hover it was measured in: dCT/dtheta grows with speed,
-- while in a hover the extra inflow eats most of it (Johnson, thrust slope with uniform inflow)
local function CollectiveSlope(Rotor, Phys)
	local R = Rotor.Rotor
	local Omega = Rotor.Omega or 0
	if Omega < 1 then return 1 end

	local Tip  = Omega * R.Radius
	local Vel  = Phys:GetVelocityAtPoint(Rotor:GetPos()) * InchToMeter
	local Axis = Rotor:GetUp()
	local Vz   = Vel:Dot(Axis)
	local Mu   = (Vel - Axis * Vz):Length() / Tip
	local Lam  = abs(Vz / Tip + (Rotor.RotorState and Rotor.RotorState.Inflow or 0))
	local Hover = R.HoverInflow
	if not Hover then return 1 end

	local K = R.Solidity * 5.73 * 0.25

	local function Slope(M, L) return (1 / 3 + 0.5 * M * M) / (1 + K / max(math.sqrt(M * M + L * L), 0.01)) end

	return Slope(Mu, Lam) / Slope(0, Hover)
end

local function Current(C)
	local Rotor = C.Rotor

	if C.Kind == "Collective" then return Rotor.Collective or 0 end
	if C.Kind == "CyclicX" then return Rotor.CyclicX or 0 end

	return Rotor.CyclicY or 0
end

-- Throttle holds the main rotor at its rated speed, like a helicopter's governor
local function Governor(SelfTbl, Main, Dt)
	local Wired = SelfTbl.FlightWire.Throttle
	local Throttle

	if Wired then
		Throttle = Clamp(Wired, 0, 100)
	else
		-- Holds the shaft, not the rotor. A rotor overrunning after a flare would cut the engines and the tail rotor with them
		local Rated = Main:ACF_GetUserVar("RatedRPM")
		local Shaft = Main.CalcTime and CurTime() - Main.CalcTime < 0.2 and abs(Main.ShaftRPM or 0) or Main.SpinRPM or 0
		local Error = (Rated - Shaft) / Rated

		SelfTbl.HeliGovernor = Clamp((SelfTbl.HeliGovernor or 50) + 150 * Error * Dt, 0, 100)
		Throttle = Clamp(SelfTbl.HeliGovernor + 300 * Error, 0, 100)
	end

	SelfTbl.FlightThrottle = Throttle

	local Rounded = math.Round(Throttle)
	if Rounded == SelfTbl.FlightSentThrottle then return end

	SelfTbl.FlightSentThrottle = Rounded

	for Engine in pairs(SelfTbl.FlightEngines) do
		if IsValid(Engine) then Engine:TriggerInput("Throttle", Rounded) end
	end
end

local function KeyAxis(SelfTbl, Neg, Pos)
	return (GetBindState(SelfTbl, Pos) and 1 or 0) - (GetBindState(SelfTbl, Neg) and 1 or 0)
end

--- Flies a helicopter: the climb and descend keys climb and sink, the roll keys slide sideways. Mouse aim points the nose where you look, keyboard flies it
--- forward and back with the pitch keys and turns it with the mouse. Wire and manual mode as for aircraft
function ENT:ProcessHeli(SelfTbl, Base, State, Phys)
	local Rotors = SelfTbl.FlightRotors
	local Main   = SelfTbl.HeliMain
	if not IsValid(Main) then return end

	local Dt = engine.TickInterval()

	Governor(SelfTbl, Main, Dt)

	if SelfTbl.HeliAero ~= State.MassProperties then
		SelfTbl.HeliChannels = MeasureRotors(Base, State, Rotors)
		SelfTbl.HeliAero = State.MassProperties
	end

	local Channels = SelfTbl.HeliChannels
	local Real     = State.MassProperties.Real
	local Angles   = Base:GetAngles()
	local W        = Phys:GetAngleVelocity() * (math.pi / 180)
	local Rates    = { W.x, W.y, W.z }
	local Velocity = Phys:GetVelocity() * InchToMeter
	local Climb    = Velocity.z
	local Rated    = Main:ACF_GetUserVar("RatedRPM")
	local Spin     = (Main.SpinRPM or 0) / Rated
	local Powered  = Main.DrivenTime and CurTime() - Main.DrivenTime < 0.2

	-- A rotor outrunning its shaft after a flare isn't an engine failure, the engines still have to be dead
	if not Powered then
		for Engine in pairs(SelfTbl.FlightEngines) do
			if IsValid(Engine) and Engine.Active and not ACF.IsDestroyed(Engine) and (Engine.FlyRPM or 0) > (Engine.IdleRPM or 0) * 0.5 then
				Powered = true
				break
			end
		end
	end

	-- Flying once the rotor first gets up to speed, until it winds right down on the ground again
	if Spin > Spun then SelfTbl.HeliFlying = true elseif Spin < 0.3 then SelfTbl.HeliFlying = nil end

	local Ready = SelfTbl.HeliFlying

	-- Height over the ground, now and then
	if (SelfTbl.HeliGroundTime or 0) < CurTime() then
		SelfTbl.HeliGroundTime = CurTime() + 0.2

		local Pos = Base:GetPos()
		local Ray = util.TraceLine({ start = Pos, endpos = Pos - Vector(0, 0, 4000), mask = GroundMask })

		SelfTbl.HeliHeight = Ray.Hit and Ray.Fraction * 4000 * InchToMeter or 100
	end

	local Above = SelfTbl.HeliHeight or 100

	SelfTbl.HeliLastSpin = SelfTbl.HeliSpin or Spin
	SelfTbl.HeliSpin = Spin

	SelfTbl.FlightSpeed = Velocity:Length()
	SelfTbl.FlightAlpha = 0

	-- Up and down: keys and Wire ask for a climb rate, hands off holds the height
	local Asked = SelfTbl.FlightWire.Collective

	if not Asked or Asked == 0 then
		local Key = KeyAxis(SelfTbl, "Descend", "Climb")
		Asked = Key ~= 0 and Key or nil
	end

	local Height = Base:GetPos().z * InchToMeter
	local WantClimb

	if Asked then
		WantClimb = Clamp(Asked, -1, 1) * ClimbRate
		SelfTbl.HeliHold = nil
	else
		SelfTbl.HeliHold = SelfTbl.HeliHold or Height
		WantClimb = Clamp((SelfTbl.HeliHold - Height) * 0.8, -3, 3)
	end

	if Ready then
		SelfTbl.HeliClimbI = Clamp((SelfTbl.HeliClimbI or 0) + 0.3 * (WantClimb - Climb) * Dt, -2, 2)
	else
		SelfTbl.HeliClimbI, SelfTbl.HeliHold = 0, nil
	end

	local Accel = Clamp(2 * (WantClimb - Climb) + SelfTbl.HeliClimbI, -5, 5)
	local Upward = max(Base:GetUp().z, 0.5)
	local WantLift = Real.Mass * (Gravity + Accel) / Upward

	-- Asking more of the rotor than the engine has: give up height before the rotor slows down and the blades stall
	if Ready and Powered and Spin < 0.95 then
		WantLift = min(WantLift, (State.ForceZ or 0) * (1 + 3 * (Spin - 0.95)))
	end

	-- Engine out: the collective keeps the rotor turning, all the way down to a flare and a cushion off the ground
	if Ready and not Powered then
		local Lift = State.ForceZ or 0

		local Change = (Spin - (SelfTbl.HeliLastSpin or Spin)) / Dt

		WantLift = max(Lift * (1 + 3 * (Spin - 1) + 10 * Change), 0)

		if Climb < -0.5 and Above < 1.5 - Climb * CushionTime then WantLift = Real.Mass * Gravity * 1.4 end

		SelfTbl.HeliClimbI, SelfTbl.HeliHold = 0, nil
	end

	-- Lift comes on as a pilot would raise the lever, so the tail rotor keeps up with the torque
	-- With the engines out the lever goes down at once, or the rotor slows down too far
	local Step = LiftRate * Real.Mass * Gravity * Dt
	local Drop = Ready and not Powered and Step * 5 or Step

	SelfTbl.HeliLift = Clamp(WantLift, (SelfTbl.HeliLift or 0) - Drop, (SelfTbl.HeliLift or 0) + Step)
	WantLift = SelfTbl.HeliLift

	-- Attitude: where to point the nose and how to lean
	local Errors = { 0, 0, 0 }
	local Manual = { nil, nil, nil }
	local YawCap

	if SelfTbl.FlightMouseAim then
		local Aim = SelfTbl.FlightWire.AimPos and (SelfTbl.FlightWire.AimPos - Base:GetPos()):Angle() or SelfTbl.CamAng or Angles
		local Strafe = KeyAxis(SelfTbl, "RollLeft", "RollRight")
		local Ahead  = KeyAxis(SelfTbl, "PitchUp", "PitchDown")
		local Keys   = self:GetHeliControl() == 1

		-- Leaning into the turn it wants once it moves. Leaning by the turn it's making feeds itself and rocks side to side
		-- At speed it turns no faster than its bank holds, or the tail rotor skids it round
		local Forward = Velocity:Dot(Base:GetForward())
		local Cap     = Forward > 10 and min(Gravity * math.tan(rad(TurnBank)) / Forward, MaxRate[3]) or MaxRate[3]
		local Turn    = Clamp(rad(math.AngleDifference(Aim.y, Angles.y)) * Natural[3] / (2 * Damping), -Cap, Cap)
		local Lean    = Forward > 10 and deg(math.atan(Forward * Turn / Gravity)) or 0

		YawCap = Cap

		-- Hands off it leans against sliding sideways, the tail rotor pushes it that way in a hover
		local Slide = Strafe == 0 and Clamp(-DriftLean * Velocity:Dot(Base:GetRight()), -15, 15) or 0
		local Roll  = Clamp(Strafe * MaxStrafe - Lean + Slide, -45, 45)
		local Pitch = Clamp(math.NormalizeAngle(Aim.p) + Ahead * KeyNose, -MaxNose, MaxNose)

		-- Keyboard: the pitch keys fly it forward and back, the camera only nudges the nose. Hands off it slows to a hover
		if Keys then
			Pitch = Ahead * KeyNose + Clamp(math.NormalizeAngle(Aim.p), -MaxNose, MaxNose) * MouseNose

			if Ahead == 0 then Pitch = Pitch + Clamp(-HoverHold * Forward, -10, 10) end
		end

		if Ready and not Powered then
			-- Engine out: keep the speed up where the rotor sinks slowest, then nose up close to the ground to slow down
			Pitch = Clamp(1.5 * (GlideSpeed - Forward), -10, 12)

			if Above < FlareHeight and Forward > 5 then Pitch = -15 end
		elseif not Keys and abs(Pitch) < 4 and abs(Forward) < 10 then
			-- Camera about level and slow: it hovers on the spot
			Pitch = Clamp(-HoverHold * Forward, -10, 10)
		end

		-- The retreating blades starting to stall: ease the nose up before it rolls over
		local Stall = Main.RotorState and Main.RotorState.Stall or 0

		if Stall > 0.1 then Pitch = min(Pitch, Angles.p - 20 * Stall) end

		-- Out of collective or forward cyclic: the nose comes up slowly until it isn't, then goes back down as slowly
		-- Snapping to the attitude it has rocks it at top speed
		local Limit   = SelfTbl.HeliNoseLimit or MaxNose
		local Squeezed = Forward > 15 and ((Main.Collective or 0) > Main.CollectiveHigh - 1 or (Main.CyclicX or 0) > Main.CyclicLimit - 0.5)

		if Squeezed then
			Limit = max(min(Limit, Angles.p) - NoseEase * Dt, -MaxNose)
		else
			Limit = min(Limit + NoseEase * Dt, MaxNose)
		end

		SelfTbl.HeliNoseLimit = Limit
		Pitch = min(Pitch, Limit)

		Errors[1] = rad(math.AngleDifference(Roll, Angles.r))
		Errors[2] = rad(math.AngleDifference(Pitch, Angles.p))
		Errors[3] = rad(math.AngleDifference(Aim.y, Angles.y))
	else
		local function Axis(Neg, Pos, WireName, WireSign)
			local Value = SelfTbl.FlightWire[WireName]
			if Value and Value ~= 0 then return Clamp(Value * WireSign, -1, 1) end

			local Key = KeyAxis(SelfTbl, Neg, Pos)
			if Key ~= 0 then return Key end
		end

		Manual[1] = Axis("RollLeft", "RollRight", "Roll", 1)
		Manual[2] = Axis("PitchUp", "PitchDown", "Pitch", -1)
		Manual[3] = Axis("YawRight", "YawLeft", "Yaw", -1)
	end

	local Wanted = {}

	for I = 1, 3 do
		local N = Natural[I]

		if Manual[I] then
			Wanted[I] = (Manual[I] * MaxRate[I] - Rates[I]) * 2 * N
		elseif I == 3 and YawCap then
			Wanted[I] = 2 * Damping * N * (Clamp(N * Errors[I] / (2 * Damping), -YawCap, YawCap) - Rates[I])
		elseif SelfTbl.FlightMouseAim then
			Wanted[I] = N * N * Errors[I] - 2 * Damping * N * Rates[I]
		else
			Wanted[I] = -2 * Damping * N * Rates[I]
		end
	end

	local K  = Flight.GetGravityScale()
	local Mx = (Real.XX * Wanted[1] + Real.XY * Wanted[2] + Real.XZ * Wanted[3]) / K
	local My = (Real.XY * Wanted[1] + Real.YY * Wanted[2] + Real.YZ * Wanted[3]) / K
	local Mz = (Real.XZ * Wanted[1] + Real.YZ * Wanted[2] + Real.ZZ * Wanted[3]) / K

	-- Whatever else pushes and turns it, last tick's total minus what the rotor controls were adding
	local Bx, By, Bz, Bf = State.MomentX or 0, State.MomentY or 0, State.MomentZ or 0, State.ForceZ or 0

	for _, C in ipairs(Channels) do
		local Rotor = C.Rotor

		if IsValid(Rotor) then
			local Speed = (Rotor.Omega or 0) / C.Omega

			C.Scale = max(Speed * Speed, 0.05)

			if C.Kind == "Collective" then C.Scale = C.Scale * Clamp(CollectiveSlope(Rotor, Phys), 0.5, 4) end

			local Now, D, S = Current(C), C.D, C.Scale

			Bx, By, Bz, Bf = Bx - D[1] * S * Now, By - D[2] * S * Now, Bz - D[3] * S * Now, Bf - D[4] * S * Now
		else
			C.Scale = 0.05
		end
	end

	if not State.MomentX then return end

	-- Until the rotor is up to speed it sits with the blades low, the tail rotor already holding the torque
	if not Ready then
		SelfTbl.HeliLift = State.ForceZ or 0
		WantLift = State.ForceZ or 0
	end

	Solve(Channels, { Mx - Bx, My - By, Mz - Bz, WantLift - Bf })

	if not Ready then
		for _, C in ipairs(Channels) do
			if C.Rotor == Main then C.Out = C.Kind == "Collective" and Main.CollectiveLow or 0 end
		end
	end

	-- Gather each rotor's three channels before sending them
	local Collective, CycX, CycY = {}, {}, {}

	for _, C in ipairs(Channels) do
		local Rotor = C.Rotor

		if IsValid(Rotor) and C.Out then
			if C.Kind == "Collective" then Collective[Rotor] = C.Out
			elseif C.Kind == "CyclicX" then CycX[Rotor] = C.Out
			else CycY[Rotor] = C.Out end
		end
	end

	for Rotor in pairs(Rotors) do
		if IsValid(Rotor) then
			if Collective[Rotor] then Rotor:SetTargetCollective(Collective[Rotor]) end
			if CycX[Rotor] or CycY[Rotor] then Rotor:SetTargetCyclic(CycX[Rotor] or 0, CycY[Rotor] or 0) end
		end
	end
end

--- Finds the aircraft's rotors and whether it flies on them: a driven rotor turning the lift upwards makes a helicopter
function ENT:FindRotors(Base)
	local Con    = Base:CFW_GetContraption()
	local Rotors, Puffers = {}, {}
	local Main, Size = nil, 0
	local Up     = Base:GetUp()

	for Ent in pairs(Con and Con.ents or {}) do
		if IsValid(Ent) and Ent:GetClass() == "acf_puffer" then Puffers[Ent] = true end

		if IsValid(Ent) and Ent:GetClass() == "acf_rotor" and Ent.Rotor then
			Rotors[Ent] = true

			if next(Ent.Gearboxes or {}) and Ent:GetUp():Dot(Up) > 0.6 and Ent.Rotor.Radius > Size then
				Main, Size = Ent, Ent.Rotor.Radius
			end
		end
	end

	if Main ~= self.HeliMain then self.HeliAero = nil end

	self.FlightRotors  = Rotors
	self.FlightPuffers = Puffers
	self.HeliMain     = Main
	self.FlightHeli   = Main ~= nil
end

--- Tilting rotor heads of an aircraft that isn't a helicopter, autogyros: what a radian of tilt does to roll, pitch and yaw
--- The rotor carries about the aircraft's weight whatever the speed, so it's that thrust leaned over at the hub
function ENT:AutogyroChannels(Base, State)
	local Channels = {}
	local Real     = State.MassProperties.Real
	local COM      = Vector(Real.Cx, Real.Cy, Real.Cz) / InchToMeter
	local Weight   = Real.Mass * Gravity
	local Origin   = Base:GetPos()

	for Rotor in pairs(self.FlightRotors or {}) do
		if IsValid(Rotor) and Rotor.Rotor and Rotor ~= self.HeliMain and Rotor.CyclicLimit > 0 and not next(Rotor.Gearboxes or {}) then
			local P = (Base:WorldToLocal(Rotor:GetPos()) - COM) * InchToMeter
			local F = Base:WorldToLocal(Origin + Rotor:GetForward())
			local R = Base:WorldToLocal(Origin + Rotor:GetRight())
			local X = P:Cross(F * Weight)
			local Y = P:Cross(R * Weight)

			Channels[#Channels + 1] = { Ent = Rotor, Kind = "CyclicX", D = { X.x, X.y, X.z } }
			Channels[#Channels + 1] = { Ent = Rotor, Kind = "CyclicY", D = { Y.x, Y.y, Y.z } }
		end
	end

	-- Puffers blow bled engine air, measured at full engine thrust
	for Puffer in pairs(self.FlightPuffers or {}) do
		if IsValid(Puffer) and Puffer.Engines and next(Puffer.Engines) then
			local Ref = 0

			for Jet in pairs(Puffer.Engines) do
				if IsValid(Jet) and Jet.Specs then Ref = Ref + Jet.Specs.Static end
			end

			Ref = Ref * Puffer.Share

			local P = (Base:WorldToLocal(Puffer:GetPos()) - COM) * InchToMeter
			local U = Base:WorldToLocal(Origin + Puffer:GetUp())
			local M = P:Cross(U * Ref)

			Channels[#Channels + 1] = { Ent = Puffer, Kind = "Puffer", D = { M.x, M.y, M.z }, Ref = Ref }
		end
	end

	return Channels
end

do -- Wire
	ACF.AddInputAction("acf_controller", "Collective", function(Controller, Value)
		Controller.FlightWire.Collective = isnumber(Value) and Value or nil
	end)
end

return Init
