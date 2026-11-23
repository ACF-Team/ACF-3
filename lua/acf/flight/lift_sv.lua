local ACF    = ACF
local Flight = ACF.Flight

-- Lift on every spanwise strip of every wing, and the bending it puts on each structural joint
-- Below the stall it's a finite wing lift slope, past it the wing turns into a flat plate
-- A joint bent past what its panels can take for a few ticks in a row (or way past it once) tears off

local SpeedOfSound = 343  -- m/s
local Oswald       = 0.8
local StallDrop    = math.rad(4)
local BreakTicks   = 3
local BreakAtOnce  = 1.5
local DebrisLife   = 20   -- seconds
local FlapMaxCL    = 0.55 -- share of a flap's lift that also raises the max lift
local FlapFull     = math.rad(10)
local FlapFade     = math.rad(40)

local sqrt, abs, min, max, sin, pi, rad = math.sqrt, math.abs, math.min, math.max, math.sin, math.pi, math.rad
local atan2 = math.atan2

--- Lift and drag coefficients of a wing at an angle of attack (radians, any range) and Mach number.
--- Straight up to 80% of the max lift, rounds over into it, then drops into a flat plate within a few degrees.
--- Boost raises the max lift on its side, flaps do that.
function Flight.WingCoefficients(Wing, Alpha, Mach, Boost)
	local Slope = (Wing.GroundSlope or Wing.Slope) / sqrt(1 - min(Mach, 0.7) ^ 2)
	local MaxCL = Wing.MaxCL
	local Angle = abs(Alpha)

	if Boost and Boost * Alpha > 0 then MaxCL = MaxCL + abs(Boost) end

	local Bend  = 0.8 * MaxCL / Slope
	local Peak  = 1.2 * MaxCL / Slope

	local Attached
	if Angle <= Bend then
		Attached = Slope * Angle
	elseif Angle < Peak then
		local T = (Peak - Angle) / (Peak - Bend)
		Attached = MaxCL - 0.2 * MaxCL * T * T
	else
		Attached = MaxCL
	end

	local Stalled = 0
	if Angle >= Peak + StallDrop then
		Stalled = 1
	elseif Angle > Peak then
		local T = (Angle - Peak) / StallDrop
		Stalled = T * T * (3 - 2 * T)
	end

	if Alpha < 0 then Attached = -Attached end

	local CL = (1 - Stalled) * Attached + Stalled * 0.6 * sin(2 * Alpha)
	local CD = (1 - Stalled) * Attached * Attached * (Wing.Ground or 1) / (pi * Oswald * Wing.AspectRatio) + Stalled * 1.2 * sin(Alpha) ^ 2

	return CL, CD
end

local Coefficients = Flight.WingCoefficients

-- Plain flaps lose a good part of their bite past 10 degrees or so, the flow comes off them
local function FlapEfficiency(Angle)
	Angle = abs(Angle)
	if Angle <= FlapFull then return 1 end

	return max(0.45, 1 - 0.55 * (Angle - FlapFull) / FlapFade)
end

local function Blown(Wash, Px, Py, Pz)
	for _, B in ipairs(Wash) do
		local Ent = B.Ent

		if IsValid(Ent) then
			local U = (Ent.WashSpeed or 0) * B.Frac * B.Grow

			Px, Py, Pz = Px + B.Ax * U, Py + B.Ay * U, Pz + B.Az * U
		end
	end

	return Px, Py, Pz
end

local GroundMask = bit.bor(MASK_SOLID_BRUSHONLY, MASK_WATER)
local GroundRay  = { mask = GroundMask, output = {} }
local Down       = Vector(0, 0, -1)

--- Ground effect for one wing a tick, round robin. Close to the ground the wing loses less to its own downwash
--- (16h/b)^2 / (1 + (16h/b)^2) on the induced drag (McCormick), and lifts like a longer wing
function Flight.UpdateGround(State, Wings)
	local Count = #Wings
	if Count == 0 then return end

	local I = (State.GroundCursor or 0) % Count + 1
	State.GroundCursor = I

	local W    = Wings[I]
	local Base = State.Base
	local Up   = Base:LocalToWorld(Vector(W.Nx, W.Ny, W.Nz)) - Base:GetPos()
	local Phi  = 1

	-- Fins and other upright surfaces don't feel it
	if math.abs(Up.z) > 0.7 then
		local Start = Base:LocalToWorld(Vector(W.MidX, W.MidY, W.MidZ) / 0.0254)
		local Reach = W.Span / 0.0254

		GroundRay.start  = Start
		GroundRay.endpos = Start + Down * Reach

		local Trace = util.TraceLine(GroundRay)

		if Trace.Hit and not Trace.StartSolid then
			local X = (16 * Trace.Fraction) ^ 2

			Phi = X / (1 + X)
		end
	end

	W.Ground      = Phi < 0.999 and Phi or nil
	W.GroundSlope = Phi < 0.999 and Flight.LiftSlope(W.AspectRatio / math.max(Phi, 0.05)) or nil
end

-- What a strip's control surfaces add: angle of attack, max lift, drag and pitching moment
local function Deflect(Wing, Flaps, Lifting)
	local Shift, Boost, CD, Cm = 0, 0, 0, 0

	for _, F in ipairs(Flaps) do
		local Ent = F.Ent
		local L   = Lifting[F.PI]

		if L > 0 and IsValid(Ent) then
			local D = rad(Ent:GetDeflection()) * F.Sign

			if D ~= 0 then
				local Eff  = F.Frac * L * (F.Moving and 1 or FlapEfficiency(D))
				local Turn = F.Tau * Eff * D

				Shift = Shift + Turn
				Cm    = Cm + F.CmK * Eff * D
				CD    = CD + F.CDK * F.Frac * L * sin(D) ^ 2

				if not F.Moving then Boost = Boost + FlapMaxCL * Wing.Slope * Turn end
			end
		end
	end

	return Shift, Boost, CD, Cm
end

local function Detach(Ent, Base)
	if not IsValid(Ent) or Ent == Base or not IsValid(Ent:GetParent()) then return end

	local BasePhys = Base:GetPhysicsObject()
	local Pos, Ang = Ent:GetPos(), Ent:GetAngles()
	local Vel      = IsValid(BasePhys) and BasePhys:GetVelocityAtPoint(Pos) or vector_origin

	Ent:SetParent(nil)
	Ent:SetPos(Pos)
	Ent:SetAngles(Ang)

	local Phys = Ent:GetPhysicsObject()

	if IsValid(Phys) then
		Phys:EnableMotion(true)
		Phys:Wake()
		Phys:SetVelocity(Vel)
	end

	timer.Simple(DebrisLife, function()
		if IsValid(Ent) then Ent:Remove() end
	end)
end

--- Tears everything outboard of a joint off the aircraft. Its lift stops now, the props come off next tick.
function Flight.BreakJoint(State, Wing, Joint)
	local Base = State.Base
	local Ents = {}

	for _, PI in ipairs(Joint.Outboard) do
		local P = Wing.Panels[PI]
		P.Broken = true
		Ents[P.Ent] = true
	end

	Joint.Broken = true

	timer.Simple(0, function()
		if not IsValid(Base) then return end

		for Ent in pairs(Ents) do Detach(Ent, Base) end
	end)

	hook.Run("ACF_OnWingTorn", Base, Joint.Bending, Joint.Limit)
end

--- Lift force and torque about C on an aircraft moving at V and spinning at W, all in the baseplate frame.
--- C in meters, V in m/s, W in rad/s. Returns newtons and newton meters. Also checks every joint's bending.
function Flight.EvaluateLift(State, Wings, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho)
	local Fx, Fy, Fz, Tx, Ty, Tz = 0, 0, 0, 0, 0, 0
	local HalfRho = 0.5 * Rho

	for _, W in ipairs(Wings) do
		local Panels = W.Panels
		local Health = W.Health
		local Lifting = W.Lifting

		if not Health then
			Health, Lifting = {}, {}
			W.Health, W.Lifting = Health, Lifting
		end

		-- Holes cost some lift, a shot up spar costs a lot more strength
		for PI, P in ipairs(Panels) do
			local Convex = P.Convex
			local H = 1

			if P.Broken then
				H = 0
			elseif Convex.MaxHealth > 0 then
				H = Convex.Health > 0 and Convex.Health / Convex.MaxHealth or 0
			end

			Health[PI], Lifting[PI] = H, sqrt(H)
		end

		-- Wings ahead push the air down onto this one
		local Eps = 0
		for _, U in ipairs(W.Upstream) do
			local Up = Wings[U[1]]
			Eps = Eps + U[2] * 2 * (Up.CL or 0) / (pi * Up.AspectRatio)
		end

		local Nx, Ny, Nz, Ux, Uy, Uz = W.Nx, W.Ny, W.Nz, W.Cx, W.Cy, W.Cz
		local CLSum, AreaSum = 0, 0

		for _, S in ipairs(W.Strips) do
			local Area = 0
			for _, Share in ipairs(S.Shares) do Area = Area + Share[2] * Lifting[Share[1]] end

			S.Load = 0

			if Area > 0 then
				local Rx, Ry, Rz = S.X - Cx, S.Y - Cy, S.Z - Cz
				local Px = Vx + Wy * Rz - Wz * Ry
				local Py = Vy + Wz * Rx - Wx * Rz
				local Pz = Vz + Wx * Ry - Wy * Rx

				-- Propeller slipstream, the air going back past it faster
				if S.Wash then Px, Py, Pz = Blown(S.Wash, Px, Py, Pz) end
				local VN = Px * Nx + Py * Ny + Pz * Nz
				local VC = Px * Ux + Py * Uy + Pz * Uz
				local V2 = VN * VN + VC * VC

				if V2 > 0.01 then
					local Shift, Boost, FlapCD, FlapCm = 0, 0, 0, 0
					if S.Flaps then Shift, Boost, FlapCD, FlapCm = Deflect(W, S.Flaps, Lifting) end

					local V     = sqrt(V2)
					local Alpha = atan2(-VN, VC) - Eps + Shift + (S.Zero or 0)
					local Mach  = sqrt(Px * Px + Py * Py + Pz * Pz) / SpeedOfSound
					local CL, CD = Coefficients(W, Alpha, Mach, Boost)
					local Q = HalfRho * V2 * Area

					CD = CD + FlapCD

					-- Lift across the airflow, drag along it, both in the chord/normal plane
					local FC = Q * (CL * -VN - CD * VC) / V
					local FN = Q * (CL * VC - CD * VN) / V

					local Gx = FC * Ux + FN * Nx
					local Gy = FC * Uy + FN * Ny
					local Gz = FC * Uz + FN * Nz

					Fx, Fy, Fz = Fx + Gx, Fy + Gy, Fz + Gz
					Tx = Tx + Ry * Gz - Rz * Gy
					Ty = Ty + Rz * Gx - Rx * Gz
					Tz = Tz + Rx * Gy - Ry * Gx

					-- A flap's extra lift sits behind the quarter chord, trailing edge down pitches the nose down
					if FlapCm ~= 0 then
						local M = Q * S.Chord * FlapCm
						Tx, Ty, Tz = Tx + M * W.Sx, Ty + M * W.Sy, Tz + M * W.Sz
					end

					S.Load = FN
					CLSum, AreaSum = CLSum + CL * Area, AreaSum + Area
				end
			end
		end

		W.CL = AreaSum > 0 and CLSum / AreaSum or 0

		-- Bending at each joint from everything outboard of it
		for _, J in ipairs(W.Joints) do
			if not J.Broken then
				local Moment = 0

				for _, S in ipairs(W.Strips) do
					local Arm = (S.S - J.S) * J.Side
					if Arm > 0 then Moment = Moment + S.Load * Arm end
				end

				local Limit = 0
				for _, Strength in ipairs(J.Strength) do Limit = Limit + Strength[2] * Health[Strength[1]] end

				Moment = abs(Moment)
				J.Bending, J.Limit = Moment, Limit

				if Moment > Limit and J.Breakable then
					J.Over = (J.Over or 0) + 1

					if J.Over >= BreakTicks or Moment > Limit * BreakAtOnce then
						Flight.BreakJoint(State, W, J)
					end
				else
					J.Over = 0
				end
			end
		end
	end

	return Fx, Fy, Fz, Tx, Ty, Tz
end
