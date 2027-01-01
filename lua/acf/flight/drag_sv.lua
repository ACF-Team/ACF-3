local ACF    = ACF
local Flight = ACF.Flight

-- Parasite drag from the baked surface bins
-- Subsonic pressure drag mostly comes from where the flow separates, not from what faces forward
-- Sharp edges make the flow separate: faces next to one push back when facing the air and pull back when facing away
-- Rounded noses and gently tapered tails keep it attached, only their nearly flat on parts count
-- Friction acts on everything the air touches

local CdFront   = 0.75
local CdBase    = 0.3

-- Smooth surfaces
local FrontCos  = math.cos(math.rad(20))
local BaseCos0  = math.cos(math.rad(70))
local BaseCos1  = math.cos(math.rad(20))

-- Sharp surfaces
local SharpBaseCos0 = math.cos(math.rad(85))
local SharpBaseCos1 = math.cos(math.rad(60))

local Viscosity = 1.46e-5 -- m^2/s at sea level

Flight.AirDensity = Flight.AirDensity or 1.225 -- kg/m^3, sea level

--- How thick the air is at a world position, kg/m^3. Sea level everywhere unless another addon overrides this
--- @param _ vector The world position
function Flight.GetAirDensity(_)
	return Flight.AirDensity
end

local sqrt, abs, min, max, log10 = math.sqrt, math.abs, math.min, math.max, math.log10

--- Turbulent flat plate skin friction for a speed (m/s) and length (m).
function Flight.SkinFriction(Speed, Length)
	local Re = max(Speed * Length / Viscosity, 1e5)

	return 0.455 / log10(Re) ^ 2.58
end

--- Drag force and torque about C for a body moving at V and spinning at W, all in the baseplate frame.
--- C in meters, V in m/s, W in rad/s. Returns newtons and newton meters.
--- Transonic drag rise: shock waves past about Mach 0.75, worst just over Mach 1, easing off a little beyond
function Flight.WaveDrag(Mach)
	if Mach <= 0.75 then return 1 end

	local Rise = math.min((Mach - 0.75) / 0.3, 1)

	return 1 + 1.6 * Rise * Rise * (3 - 2 * Rise) - 0.5 * math.Clamp((Mach - 1.05) / 0.45, 0, 1)
end

function Flight.EvaluateDrag(Aero, Cx, Cy, Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho)
	local Speed2 = Vx * Vx + Vy * Vy + Vz * Vz
	local Spin2  = Wx * Wx + Wy * Wy + Wz * Wz

	if Speed2 < 1e-4 and Spin2 < 1e-6 then return 0, 0, 0, 0, 0, 0 end

	local Speed   = sqrt(Speed2)
	local Length  = Speed > 0.01 and (abs(Vx) * Aero.Lx + abs(Vy) * Aero.Ly + abs(Vz) * Aero.Lz) / Speed or Aero.Lx
	local Cf      = Flight.SkinFriction(Speed, Length)
	local HalfRho = 0.5 * Rho
	local Wave    = Flight.WaveDrag(Speed / 340)

	local Fx, Fy, Fz, Tx, Ty, Tz = 0, 0, 0, 0, 0, 0
	local Bins = Aero.Bins

	for I = 1, Aero.NBins, 8 do
		local Area = Bins[I]

		if Area > 0 then
			local Rx, Ry, Rz = Bins[I + 1] - Cx, Bins[I + 2] - Cy, Bins[I + 3] - Cz

			-- Air past this patch, including the spin
			local Px = Vx + Wy * Rz - Wz * Ry
			local Py = Vy + Wz * Rx - Wx * Rz
			local Pz = Vz + Wx * Ry - Wy * Rx
			local V2 = Px * Px + Py * Py + Pz * Pz

			if V2 > 1e-6 then
				local V  = sqrt(V2)
				local Ux, Uy, Uz = Px / V, Py / V, Pz / V
				local Nx, Ny, Nz = Bins[I + 4], Bins[I + 5], Bins[I + 6]
				local C  = Nx * Ux + Ny * Uy + Nz * Uz
				local Kind = Bins[I + 7]

				-- How much shock waves cost a wing depends on its sweep, so the lift code adds that
				local Q = HalfRho * V2 * Area * (Kind == 2 and 1 or Wave)

				-- Friction along the surface, against the motion
				local Friction = -Cf * Q
				local Gx = Friction * (Ux - C * Nx)
				local Gy = Friction * (Uy - C * Ny)
				local Gz = Friction * (Uz - C * Nz)

				local Cp = 0

				-- Kind 2 is the top or bottom of a wing, the lift code owns its pressure
				if Kind == 1 then
					if C > 0 then
						Cp = CdFront * C * C
					elseif -C > SharpBaseCos0 then
						Cp = -CdBase * min((-C - SharpBaseCos0) / (SharpBaseCos1 - SharpBaseCos0), 1)
					end
				elseif Kind == 0 then
					if C > FrontCos then
						Cp = CdFront * (C - FrontCos) / (1 - FrontCos)
					elseif -C > BaseCos0 then
						Cp = -CdBase * min((-C - BaseCos0) / (BaseCos1 - BaseCos0), 1)
					end
				end

				if Cp ~= 0 then
					local P = -Cp * Q
					Gx, Gy, Gz = Gx + P * Nx, Gy + P * Ny, Gz + P * Nz
				end

				Fx, Fy, Fz = Fx + Gx, Fy + Gy, Fz + Gz
				Tx = Tx + Ry * Gz - Rz * Gy
				Ty = Ty + Rz * Gx - Rx * Gz
				Tz = Tz + Rx * Gy - Ry * Gx
			end
		end
	end

	return Fx, Fy, Fz, Tx, Ty, Tz
end

local ReuseCos  = math.cos(math.rad(2))
local ReuseSpin = 0.05 ^ 2 -- rad/s

--- Drag on an aircraft, reusing the last result scaled by speed while the flow hasn't changed much.
--- Real is the real mass properties, the rest is the same as EvaluateDrag.
function Flight.GetDrag(State, Aero, Real, Vx, Vy, Vz, Wx, Wy, Wz, Rho)
	local Cache  = State.DragCache
	local Speed2 = Vx * Vx + Vy * Vy + Vz * Vz

	if Cache and Cache.Ticks > 0 and Cache.Aero == Aero and Cache.Version == Aero.Version and Cache.Real == Real and Cache.Rho == Rho and Speed2 > 1e-4 then
		local Ratio = Speed2 / Cache.Speed2

		if Ratio > 0.9025 and Ratio < 1.1025 then
			local Dot = (Vx * Cache.Vx + Vy * Cache.Vy + Vz * Cache.Vz) / sqrt(Speed2 * Cache.Speed2)
			local DWx, DWy, DWz = Wx - Cache.Wx, Wy - Cache.Wy, Wz - Cache.Wz

			if Dot > ReuseCos and DWx * DWx + DWy * DWy + DWz * DWz < ReuseSpin then
				Cache.Ticks = Cache.Ticks - 1

				return Cache.Fx * Ratio, Cache.Fy * Ratio, Cache.Fz * Ratio, Cache.Tx * Ratio, Cache.Ty * Ratio, Cache.Tz * Ratio
			end
		end
	end

	local Fx, Fy, Fz, Tx, Ty, Tz = Flight.EvaluateDrag(Aero, Real.Cx, Real.Cy, Real.Cz, Vx, Vy, Vz, Wx, Wy, Wz, Rho)

	if not Cache then
		Cache = {}
		State.DragCache = Cache
	end

	Cache.Aero, Cache.Version, Cache.Real, Cache.Rho = Aero, Aero.Version, Real, Rho
	Cache.Vx, Cache.Vy, Cache.Vz, Cache.Speed2 = Vx, Vy, Vz, max(Speed2, 1e-4)
	Cache.Wx, Cache.Wy, Cache.Wz = Wx, Wy, Wz
	Cache.Fx, Cache.Fy, Cache.Fz, Cache.Tx, Cache.Ty, Cache.Tz = Fx, Fy, Fz, Tx, Ty, Tz
	Cache.Ticks = math.random(3, 6)

	State.DragEvaluations = (State.DragEvaluations or 0) + 1

	return Fx, Fy, Fz, Tx, Ty, Tz
end

local FadeCache = setmetatable({}, { __mode = "k" })

--- GetDrag, part way from the last bake's to this one's while it fades in
function Flight.GetFadedDrag(State, Aero, ...)
	local Fx, Fy, Fz, Tx, Ty, Tz = Flight.GetDrag(State, Aero, ...)
	local Share, From = Flight.GetAeroFade(State)

	if not From then
		FadeCache[State] = nil
		return Fx, Fy, Fz, Tx, Ty, Tz
	end

	FadeCache[State] = FadeCache[State] or {}

	local Ox, Oy, Oz, Px, Py, Pz = Flight.GetDrag(FadeCache[State], From, ...)

	return Ox + (Fx - Ox) * Share, Oy + (Fy - Oy) * Share, Oz + (Fz - Oz) * Share, Px + (Tx - Px) * Share, Py + (Ty - Py) * Share, Pz + (Tz - Pz) * Share
end
