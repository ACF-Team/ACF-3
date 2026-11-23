-- Helicopter and autogyro rotors as one disc, closed form every tick (Johnson, Leishman, Padfield)
-- Thrust and power from blade element theory with uniform inflow, inflow from momentum theory with a lag,
-- the vortex ring state from Leishman's fit to measured inflow, flapping from the classic first harmonic solution

local ACF    = ACF
local Flight = ACF.Flight

local abs, min, max, sqrt, Clamp = math.abs, math.min, math.max, math.sqrt, math.Clamp
local rad = math.rad

local LiftSlope    = 5.73    -- per radian, blade sections
local ProfileDrag  = 0.0095  -- blade section Cd0
local InducedK     = 1.15    -- induced power over ideal
local StallAngle   = rad(13) -- blade section, retreating side
local StallSpread  = rad(6)
local SpeedOfSound = 340
local InflowLag    = 0.08    -- seconds, how long the air through the disc takes to catch up

-- Leishman's fit of measured induced velocity in the vortex ring state, against climb speed over hover inflow
local VRS = { 1.15, -1.125, -1.372, -1.718, -0.655 }

--- Equivalent hinge offset, share of the radius. Teetering rotors pass no moment to the mast
Flight.RotorHinges = {
	Teetering   = 0,
	Articulated = 0.04,
	Hingeless   = 0.12,
}

-- Momentum theory: inflow from thrust at advance ratio Mu and axial inflow Lc, a few Newton steps from Guess
local function MomentumInflow(CT, Mu, Lc, Guess)
	local L = max(Guess, 1e-4)

	for _ = 1, 4 do
		local Total = Lc + L
		local Root  = sqrt(Mu * Mu + Total * Total)
		local F     = L - CT / (2 * Root)
		local D     = 1 + CT * Total / (2 * Root * Root * Root)

		L = L - F / D

		if L < 0 then L = 1e-4 end
	end

	return L
end

-- Induced inflow, momentum theory where it holds, the measured curve where it doesn't (slow descent through its own wake)
-- Returns the inflow and how deep into the vortex ring state the disc is, 0 to 1
local function Inflow(CT, Mu, Lc, Guess)
	local Hover = sqrt(abs(CT) * 0.5)
	if Hover < 1e-5 then return 0, 0 end

	local Momentum = MomentumInflow(abs(CT), Mu, Lc, Guess)
	local X        = Lc / Hover

	if X >= 0 or X <= -2 then return Momentum, 0 end

	-- Forward speed blows the ring away
	local Edge  = Clamp(1 - Mu / Hover, 0, 1)
	if Edge <= 0 then return Momentum, 0 end

	local Fit = Hover * (VRS[1] + X * (VRS[2] + X * (VRS[3] + X * (VRS[4] + X * VRS[5]))))
	local Depth = Edge * Clamp(1 - abs(X + 0.9) / 0.6, 0, 1)

	return Momentum + (Fit - Momentum) * Edge, Depth
end

--- One tick of a rotor. Everything in the shaft frame: z along the thrust, x forward, y left, SI units
--- R: Table with Radius, Solidity, Twist (rad), Lock, Hinge, BladeMass, Blades, Spin (+1 counter clockwise from above)
--- S: persistent per rotor state, keeps the inflow and disc tilt between ticks
--- Vx, Vy, Vz: hub velocity through the air. Wx, Wy: how fast the shaft tilts, rad/s. Omega rad/s. Collective at 3/4 radius and cyclic tilt in rad
--- Ground: Cheeseman's ground effect factor, 1 out of ground effect
--- Returns thrust direction (tx, ty, tz), thrust N, H force N along the in plane motion, aero torque N m, hub moment (mx, my) N m
function Flight.RotorForces(R, S, Vx, Vy, Vz, Wx, Wy, Omega, Collective, CycX, CycY, Ground, Rho, Dt)
	local Radius = R.Radius

	if Omega < 1 then
		S.Inflow, S.TiltX, S.TiltY, S.Stall, S.Ring = 0, 0, 0, 0, 0

		return 0, 0, 1, 0, 0, 0, 0, 0
	end

	local Tip   = Omega * Radius
	local Area  = math.pi * Radius * Radius
	local Ref   = Rho * Area * Tip * Tip
	local Sigma = R.Solidity

	local Vh = sqrt(Vx * Vx + Vy * Vy)
	local Mu = Vh / Tip
	local Lc = Vz / Tip

	-- Thrust coefficient at the current inflow, linear twist (Johnson 4.9)
	local Theta = Collective
	local Li    = S.Inflow or 0
	local Lam   = Lc + Li
	local CT    = Sigma * LiftSlope * 0.5 * (Theta * (1 / 3 + 0.5 * Mu * Mu) - 0.5 * Lam + R.Twist * Mu * Mu * 0.125)

	-- The air through the disc catches up over a moment, near the ground there's less of it
	-- Pushing the other way the air goes the other way, mirrored
	local Sign = CT < 0 and -1 or 1
	local Wanted, Ring = Inflow(CT * Sign, Mu, Lc * Sign, Li * Sign)

	Wanted = Wanted * Sign * Ground
	Li = Li + (Wanted - Li) * min(Dt / InflowLag, 1)
	Lam = Lc + Li
	CT  = Sigma * LiftSlope * 0.5 * (Theta * (1 / 3 + 0.5 * Mu * Mu) - 0.5 * Lam + R.Twist * Mu * Mu * 0.125)

	-- Retreating blade stall: the slow side has to pull as hard as the fast side, past a point it can't
	local Forward = 0
	if Vh > 0.1 then Forward = (CycX * Vx + CycY * Vy) / Vh end

	local Retreat = max(0.85 - Mu, 0.05)
	local Alpha   = Theta + R.Twist * 0.1 + max(Forward, 0) - Lam / Retreat
	local Stall   = Mu > 0.1 and Clamp((Alpha - StallAngle) / StallSpread, 0, 1) or 0

	CT = CT * (1 - 0.25 * Stall)

	-- Power: induced, climb and profile, the advancing tip loses it near the speed of sound
	local Mach    = (Tip + Vh) / SpeedOfSound
	local Profile = Sigma * ProfileDrag * 0.125 * (1 + 4.65 * Mu * Mu) * (1 + 2 * Stall)

	if Mach > 0.85 then Profile = Profile * (1 + 40 * (Mach - 0.85) ^ 2) end

	local CP = InducedK * Li * CT + Lc * CT + Profile

	-- Flapping: blown back away from the wind, coned, and steered by the cyclic. Settles in a few revolutions
	local Lock   = R.Lock
	local Coning = Lock * 0.125 * (Theta * (1 + Mu * Mu) - 4 / 3 * Lam)
	local Back   = 2 * Mu * (4 / 3 * Theta - Lam) / max(1 - 0.5 * Mu * Mu, 0.5)
	local Side   = 4 / 3 * Mu * Coning / (1 + 0.5 * Mu * Mu)

	local WantX, WantY = CycX, CycY

	if Vh > 0.1 then
		local Ux, Uy = Vx / Vh, Vy / Vh

		-- Back is against the wind, sideways is towards the advancing blade
		WantX = WantX - Back * Ux - Side * R.Spin * -Uy
		WantY = WantY - Back * Uy - Side * R.Spin * Ux
	end

	-- The disc doesn't turn with the airframe straight away, it trails a little behind. That's most of a helicopter's damping
	local Lag = 16 / max(Lock * Omega, 1)

	WantX, WantY = WantX - Wy * Lag, WantY + Wx * Lag

	local Settle = min(Dt / Lag, 1)
	local TiltX  = (S.TiltX or 0) + (WantX - (S.TiltX or 0)) * Settle
	local TiltY  = (S.TiltY or 0) + (WantY - (S.TiltY or 0)) * Settle

	S.Inflow, S.TiltX, S.TiltY, S.Coning, S.Stall, S.Ring, S.Mach = Li, TiltX, TiltY, Coning, Stall, Ring, Mach

	local Thrust = CT * Ref
	local Torque = CP * Ref * Radius
	local H      = Sigma * ProfileDrag * 0.25 * Mu * Ref

	-- Thrust along the tip path plane
	local Len = sqrt(1 + TiltX * TiltX + TiltY * TiltY)
	local Tx, Ty, Tz = TiltX / Len, TiltY / Len, 1 / Len

	-- Hinge offset lets the blades pull the mast over with them: (blades / 2) e S Omega^2 per radian
	local Stiff = R.Blades * 0.5 * R.Hinge * Radius * R.BladeMass * Radius * 0.5 * Omega * Omega
	local Mx, My = -TiltY * Stiff, TiltX * Stiff

	-- A stalled retreating side drops and the nose comes up a quarter turn later
	if Stall > 0 and Vh > 0.1 then
		local Ux, Uy = Vx / Vh, Vy / Vh
		local Roll   = 0.08 * Stall * abs(Thrust) * Radius

		Mx = Mx - Roll * R.Spin * Ux + 0.6 * Roll * Uy
		My = My - Roll * R.Spin * Uy - 0.6 * Roll * Ux
	end

	return Tx, Ty, Tz, Thrust, H, Torque, Mx, My
end

--- Cheeseman and Bennett ground effect on the inflow, Height of the hub over the ground in meters
function Flight.RotorGroundEffect(Radius, Height)
	if not Height or Height > 2.5 * Radius then return 1 end

	local Ratio = Radius / (4 * max(Height, 0.25 * Radius))

	return Clamp(1 - Ratio * Ratio, 0.5, 1)
end

--- Lock number, blade air forces over its flapping inertia: rho a c R^4 / I
function Flight.RotorLock(Chord, Radius, BladeMass)
	return 3 * Flight.AirDensity * LiftSlope * Chord * Radius * Radius / max(BladeMass, 0.1)
end

-- Bench numbers the menu shows: hover thrust and power at an RPM and collective
function Flight.RotorHover(R, Omega, Collective)
	local S = {}
	local Tz, Thrust, Torque

	for _ = 1, 60 do
		_, _, Tz, Thrust, _, Torque = Flight.RotorForces(R, S, 0, 0, 0, 0, 0, Omega, Collective, 0, 0, 1, Flight.AirDensity, 0.05)
	end

	return Thrust * Tz, Torque * Omega
end
