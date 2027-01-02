local ACF    = ACF
local Flight = ACF.Flight

-- Lift on every spanwise strip of every wing, and the bending it puts on each structural joint
-- Below the stall it's a finite wing lift slope, past it the wing turns into a flat plate
-- A joint bent past what its panels can take for a few ticks in a row (or way past it once) tears off

local InchToMeter  = 0.0254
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
--- Also returns how far behind the quarter chord it all acts, as a share of the chord. None until it stalls, then it
--- slides back past the middle, which is what drops the nose in a stall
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

	-- Center of pressure of a flat plate: a third of the chord back at small angles, the middle side on, two thirds flying backwards
	local Shift = Stalled > 0 and Stalled * (0.25 - 0.175 * (1 - 2 * min(Angle, pi) / pi)) or 0

	return CL, CD, Shift
end

local Coefficients = Flight.WingCoefficients

--- Drag from shock waves on a wing, on its area. A thick straight wing runs into it well before Mach 1, a thin or swept one much later.
--- Goes by simple sweep theory: only the air straight across the wing counts, and it sees a thicker section.
--- Starts where Korn's equation puts the critical Mach number, and peaks with the 5/3 power of the thickness (transonic similarity)
function Flight.WingWave(Wing, Mach, CL)
	-- A grid fin has its own drag
	if Mach < 0.5 or Wing.IsGrid then return 0 end

	local Cos   = max(Wing.SweepCos or 1, 0.2)
	local Thick = min((Wing.ThickRatio or 0.05) / Cos, 0.25)
	local Cross = Mach * Cos
	local Start = max(0.77 - Thick - 0.1 * min(abs(CL) / (Cos * Cos), 1), 0.4)

	if Cross <= Start then return 0 end

	local Rise = min((Cross - Start) / (1.05 - Start), 1)

	return 3 * Thick ^ (5 / 3) * Cos ^ 3 * Rise * Rise * (3 - 2 * Rise) * (1 - 0.3 * min(max(Cross - 1.05, 0) / 0.45, 1))
end

local WingWave = Flight.WingWave

-- Plain flaps lose a good part of their bite past 10 degrees or so, the flow comes off them
local function FlapEfficiency(Angle)
	Angle = abs(Angle)
	if Angle <= FlapFull then return 1 end

	return max(0.45, 1 - 0.55 * (Angle - FlapFull) / FlapFade)
end

-- Reading entities is slow, each control surface and propeller gets read once per evaluation
local Deflections, Washes = {}, {}

local function DeflectionOf(Ent)
	local D = Deflections[Ent]

	if D == nil then
		-- Flight.DeflectionOverride lets the AIO measure a surface without moving it, radians
		local Override = Flight.DeflectionOverride

		D = Override and Override[Ent] or (IsValid(Ent) and rad(Ent:GetDeflection())) or false
		Deflections[Ent] = D
	end

	return D
end

local function WashOf(Ent)
	local U = Washes[Ent]

	if U == nil then
		U = IsValid(Ent) and Ent.WashSpeed or 0
		Washes[Ent] = U
	end

	return U
end

local function Blown(Wash, Px, Py, Pz)
	for _, B in ipairs(Wash) do
		local U = WashOf(B.Ent) * B.Frac * B.Grow

		Px, Py, Pz = Px + B.Ax * U, Py + B.Ay * U, Pz + B.Az * U
	end

	return Px, Py, Pz
end

local GroundMask = bit.bor(MASK_SOLID_BRUSHONLY, MASK_WATER)
local GroundRay  = { start = Vector(), endpos = Vector(), mask = GroundMask, output = {} }

--- Ground effect, close to the ground a wing loses less to its own downwash: (16h/b)^2 / (1 + (16h/b)^2) of the induced drag
--- is left (McCormick). It lifts like a longer wing, and what's behind it gets less of that downwash too
--- One ray for the whole aircraft every few ticks, every wing's height comes from the flat ground it finds
function Flight.UpdateGround(State, Wings)
	local Wait = (State.GroundWait or 0) - 1

	State.GroundWait = Wait
	if Wait > 0 then return end

	-- Further up than the widest wing is long, none of them feel it
	local Reach = 0
	for _, W in ipairs(Wings) do Reach = max(Reach, W.FullSpan) end

	local Base   = State.Base
	local Cx, Cy, Cz = Base:LocalToWorld(State.MassProperties.Real.COM):Unpack()
	local Length = (Reach + 5) / InchToMeter

	GroundRay.start:SetUnpacked(Cx, Cy, Cz)
	GroundRay.endpos:SetUnpacked(Cx, Cy, Cz - Length)

	local Trace = util.TraceLine(GroundRay)
	local Hit   = Trace.Hit and not Trace.StartSolid

	State.GroundWait = Hit and 6 or 30

	if not Hit then
		if State.NearGround then
			State.NearGround = nil
			for _, W in ipairs(Wings) do W.Ground, W.GroundSlope = nil, nil end
		end

		return
	end

	State.NearGround = true

	-- The ground's way up in the baseplate frame, and how high the baseplate is over it
	local Normal = Trace.HitNormal
	local Up     = Base:WorldToLocal(Base:GetPos() + Normal)
	local Ux, Uy, Uz = Up:Unpack()
	local Height = (Base:GetPos() - Trace.HitPos):Dot(Normal) * InchToMeter

	for _, W in ipairs(Wings) do
		local Phi = 1

		-- Fins and other upright surfaces don't feel it
		if abs(W.Nx * Ux + W.Ny * Uy + W.Nz * Uz) > 0.7 then
			local X = (16 * max(Height + W.MidX * Ux + W.MidY * Uy + W.MidZ * Uz, 0) / W.FullSpan) ^ 2

			Phi = max(X / (1 + X), 0.05)
		end

		local Near = Phi < 0.99

		W.Ground      = Near and Phi or nil
		W.GroundSlope = Near and Flight.LiftSlope(W.AspectRatio / Phi) or nil
	end
end

-- What a strip's control surfaces add: angle of attack, max lift, drag and pitching moment
local function Deflect(Wing, Flaps, Lifting)
	local Shift, Boost, CD, Cm = 0, 0, 0, 0

	for _, F in ipairs(Flaps) do
		local Ent = F.Ent
		local L   = Lifting[F.PI]

		local D = L > 0 and DeflectionOf(Ent)

		if D then
			D = D * F.Sign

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
	local Whole = {}

	-- A control rod goes along if all that's on it does
	for _, P in ipairs(Wing.Panels) do
		if P.Rod then Whole[P.Rod] = (Whole[P.Rod] or 0) + 1 end
	end

	for _, PI in ipairs(Joint.Outboard) do
		local P = Wing.Panels[PI]
		if P.Rod then Whole[P.Rod] = Whole[P.Rod] - 1 end
	end

	for _, PI in ipairs(Joint.Outboard) do
		local P = Wing.Panels[PI]
		P.Broken = true

		if P.Rod and Whole[P.Rod] == 0 and IsValid(P.Rod) then Flight.SnapRod(State, P.Rod) else Ents[P.Ent] = true end
	end

	Joint.Broken = true
	State.HealthStamp = (State.HealthStamp or 0) + 1

	timer.Simple(0, function()
		if not IsValid(Base) then return end

		for Ent in pairs(Ents) do Detach(Ent, Base) end
	end)

	hook.Run("ACF_OnWingTorn", Base, Joint.Bending, Joint.Limit)
end

-- Holes cost some lift, a shot up spar costs a lot more strength
-- Only redone when something on the aircraft got damaged, repaired or torn off
-- The per tick numbers of every strip go into one flat array, X Y Z Area Zero Chord S Load each, far fewer cache misses than a table per strip
local Stride = 8

local function RefreshHealth(W)
	local Health, Lifting = W.Health or {}, W.Lifting or {}
	local Flat, FlapsAt, WashAt = {}, {}, {}

	W.Health, W.Lifting = Health, Lifting

	for PI, P in ipairs(W.Panels) do
		local Convex = P.Convex
		local H = 1

		if P.Broken then
			H = 0
		elseif Convex.MaxHealth > 0 then
			H = Convex.Health > 0 and Convex.Health / Convex.MaxHealth or 0
		end

		-- A folded grid fin is out of the wind
		local Folded = IsValid(P.Ent) and P.Ent.ACF_Folded

		Health[PI], Lifting[PI] = H, Folded and 0 or sqrt(H)
	end

	for I, S in ipairs(W.Strips) do
		local Area = 0
		for _, Share in ipairs(S.Shares) do Area = Area + Share[2] * Lifting[Share[1]] end

		local K = (I - 1) * Stride

		S.Area = Area
		Flat[K + 1], Flat[K + 2], Flat[K + 3], Flat[K + 4] = S.X, S.Y, S.Z, Area
		Flat[K + 5], Flat[K + 6], Flat[K + 7], Flat[K + 8] = S.Zero or 0, S.Chord, S.S, 0
		FlapsAt[I], WashAt[I] = S.Flaps or false, S.Wash or false
	end

	for _, J in ipairs(W.Joints) do
		local Limit = 0
		for _, Strength in ipairs(J.Strength) do Limit = Limit + Strength[2] * Health[Strength[1]] end

		J.Limit = Limit
	end

	W.Flat, W.FlapsAt, W.WashAt, W.Count = Flat, FlapsAt, WashAt, #W.Strips
end

-- What each control surface on a strip adds to its lift, for whoever's watching: the lift with all of them, less what it'd be without that one
local function NoteSurfaces(Surfaces, Wing, Flaps, Lifting, Alpha, Mach, Boost, CL, Q)
	for _, F in ipairs(Flaps) do
		local L = Lifting[F.PI]
		local D = L > 0 and DeflectionOf(F.Ent)

		if D then
			D = D * F.Sign

			local Turn    = F.Tau * F.Frac * L * (F.Moving and 1 or FlapEfficiency(D)) * D
			local Without = Coefficients(Wing, Alpha - Turn, Mach, F.Moving and Boost or Boost - FlapMaxCL * Wing.Slope * Turn)
			local Push    = Q * (CL - Without)

			Surfaces[F.Ent] = (Surfaces[F.Ent] or Vector()) + Vector(Wing.Nx * Push, Wing.Ny * Push, Wing.Nz * Push)
		end
	end
end

-- Adds what a strip's surfaces bend and twist their control rods by, for the next time those look
local function LoadRods(Flaps, Lifting, Normal, Press, CL, Aft)
	for _, F in ipairs(Flaps) do
		local Rod = F.IsRod and F.Ent
		local L   = Lifting[F.PI]

		if Rod and L > 0 and IsValid(Rod) then
			local Push, Bend, Twist = Flight.RodStripLoad(F, Normal, Press * L, CL, (DeflectionOf(Rod) or 0) * F.Sign, Aft)

			Rod.Bend[F.Side] = Rod.Bend[F.Side] + Bend
			Rod.Push  = Rod.Push + Push * F.Sign
			Rod.Twist = Rod.Twist + Twist * F.Sign
		end
	end
end

--- Lift force and torque about C on an aircraft moving at V and spinning at W, all in the baseplate frame.
--- C in meters, V in m/s, W in rad/s. Returns newtons and newton meters. Also checks every joint's bending.
--- Measuring leaves the joints alone, for asking what the lift would be. Without it, asking could tear a wing off
function Flight.EvaluateLift(State, Wings, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho, Measuring)
	local Fx, Fy, Fz, Tx, Ty, Tz = 0, 0, 0, 0, 0, 0
	local HalfRho = 0.5 * Rho * (ACF.LiftScale or 1)
	local Stamp   = State.HealthStamp or 0
	local Watch   = not Measuring and State.Watch

	if Watch then Watch.Surfaces = {} end

	table.Empty(Deflections)
	table.Empty(Washes)

	for _, W in ipairs(Wings) do
		if W.HealthStamp ~= Stamp then
			RefreshHealth(W)
			W.HealthStamp = Stamp
		end

		local Lifting = W.Lifting
		local Flat, FlapsAt, WashAt = W.Flat, W.FlapsAt, W.WashAt

		-- Wings ahead push the air down onto this one
		local Eps = 0
		for _, U in ipairs(W.Upstream) do
			local Up = Wings[U[1]]
			Eps = Eps + U[2] * 2 * (Up.CL or 0) * (Up.Ground or 1) / (pi * Up.AspectRatio)
		end

		local Nx, Ny, Nz, Ux, Uy, Uz = W.Nx, W.Ny, W.Nz, W.Cx, W.Cy, W.Cz
		local CLSum, AlphaSum, BoostSum, AreaSum = 0, 0, 0, 0

		-- What the body between the roots lifts goes on with the wing, but only the wing's own share bends it
		local Carry = W.Carry or 1
		local Bends = W.WingShare or 1

		-- Notes for whoever's watching: the wing's force, where it acts and how close each strip is to stalling
		local Near, Gfx, Gfy, Gfz, Ax, Ay, Az, Pull = Watch and (W.Near or {}), 0, 0, 0, 0, 0, 0, 0

		for I = 1, W.Count do
			local K    = (I - 1) * Stride
			local Area = Flat[K + 4]

			Flat[K + 8] = 0

			if Near then Near[I] = Area > 0 and 0 or -1 end

			if Area > 0 then
				local Rx, Ry, Rz = Flat[K + 1] - Cx, Flat[K + 2] - Cy, Flat[K + 3] - Cz
				local Px = Vx + Wy * Rz - Wz * Ry
				local Py = Vy + Wz * Rx - Wx * Rz
				local Pz = Vz + Wx * Ry - Wy * Rx

				-- Propeller slipstream, the air going back past it faster
				local Wash = WashAt[I]
				if Wash then Px, Py, Pz = Blown(Wash, Px, Py, Pz) end

				local VN = Px * Nx + Py * Ny + Pz * Nz
				local VC = Px * Ux + Py * Uy + Pz * Uz
				local V2 = VN * VN + VC * VC

				if V2 > 0.01 then
					local Shift, Boost, FlapCD, FlapCm = 0, 0, 0, 0
					local Flaps = FlapsAt[I]
					if Flaps then Shift, Boost, FlapCD, FlapCm = Deflect(W, Flaps, Lifting) end

					local V     = sqrt(V2)
					local Alpha = atan2(-VN, VC) - Eps + Shift + Flat[K + 5]
					local Mach  = sqrt(Px * Px + Py * Py + Pz * Pz) / SpeedOfSound
					local CL, CD, Aft = Coefficients(W, Alpha, Mach, Boost)
					local Q = HalfRho * V2 * Area * Carry

					CD = CD + FlapCD + WingWave(W, Mach, CL)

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
					-- So does all of a stalled wing's
					if FlapCm ~= 0 or Aft ~= 0 then
						local M = Flat[K + 6] * (Q * FlapCm + FN * Aft)
						Tx, Ty, Tz = Tx + M * W.Sx, Ty + M * W.Sy, Tz + M * W.Sz
					end

					-- What its control rods have to hold
					if Flaps and W.HasRods and not Measuring then LoadRods(Flaps, Lifting, FN, HalfRho * V2, CL, Aft) end

					if Near then
						local Push = abs(FN)

						Gfx, Gfy, Gfz = Gfx + Gx, Gfy + Gy, Gfz + Gz
						Ax, Ay, Az, Pull = Ax + Flat[K + 1] * Push, Ay + Flat[K + 2] * Push, Az + Flat[K + 3] * Push, Pull + Push

						if Flaps then NoteSurfaces(Watch.Surfaces, W, Flaps, Lifting, Alpha, Mach, Boost, CL, Q) end

						-- A flap raises the stall on the side it helps. Parked, the angle is only noise
						Near[I] = V2 < 25 and 0 or abs(Alpha) / (W.StallAngle + max(Alpha > 0 and Boost or -Boost, 0) / W.Slope)
					end

					Flat[K + 8] = FN * Bends
					CLSum, AlphaSum, BoostSum, AreaSum = CLSum + CL * Area, AlphaSum + Alpha * Area, BoostSum + Boost * Area, AreaSum + Area
				end
			end
		end

		if Near then
			W.Near  = Near
			W.Force = Vector(Gfx, Gfy, Gfz)
			W.Acts  = Pull > 0 and Vector(Ax, Ay, Az) / Pull or nil
		end

		W.CL    = AreaSum > 0 and CLSum / AreaSum or 0
		W.Alpha = AreaSum > 0 and AlphaSum / AreaSum or 0

		-- The flaps' own angle is in Alpha, so the stall it's held against has to move with them too. Only on the side they help,
		-- and ailerons working against each other cancel out
		local Raised = AreaSum > 0 and BoostSum / AreaSum / W.Slope or 0

		W.StallUp   = W.StallAngle + max(Raised, 0)
		W.StallDown = W.StallAngle + max(-Raised, 0)

		-- Bending at each joint from everything outboard of it
		for _, J in ipairs(W.Joints) do
			if not Measuring and not J.Broken then
				local Moment, JS, Side = 0, J.S, J.Side

				for K = 0, (W.Count - 1) * Stride, Stride do
					local Arm = (Flat[K + 7] - JS) * Side
					if Arm > 0 then Moment = Moment + Flat[K + 8] * Arm end
				end

				local Limit = J.Limit

				Moment = abs(Moment)
				J.Bending = Moment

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

	-- Where each surface was for this, by the time the AIO looks they've moved on
	if not Measuring then
		local Used = State.Deflections or {}

		for Ent, D in pairs(Deflections) do Used[Ent] = D or nil end

		State.Deflections = Used
	end

	return Fx, Fy, Fz, Tx, Ty, Tz
end

--- EvaluateLift, part way from the last bake's wings to this one's while it fades in. The joints only go by the new ones
function Flight.GetFadedLift(State, Wings, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho)
	local Fx, Fy, Fz, Tx, Ty, Tz = Flight.EvaluateLift(State, Wings, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho)
	local Share, From = Flight.GetAeroFade(State)

	if not From then return Fx, Fy, Fz, Tx, Ty, Tz end

	local Ox, Oy, Oz, Px, Py, Pz = Flight.EvaluateLift(State, From.Wings, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho, true)

	return Ox + (Fx - Ox) * Share, Oy + (Fy - Oy) * Share, Oz + (Fz - Oz) * Share, Px + (Tx - Px) * Share, Py + (Ty - Py) * Share, Pz + (Tz - Pz) * Share
end
