jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF         = ACF
local Drivetrain  = ACF.Mobility.Drivetrain
local Rolling     = Drivetrain.Rolling or {}
local Contraption = ACF.Contraption
local Clock       = ACF.Utilities.Clock

Drivetrain.Rolling = Rolling

-- m/s^2. Not sv_gravity, so a rolling resistance coefficient means what published tables mean
local STANDARD_GRAVITY = 9.81
local REFRESH          = 2    -- s between counts of a contraption's driven wheels, which rarely change
-- rad/s. Slower than this a parked tire only jitters on its contact, and gets no rolling resistance
local ROLL_STILL       = 0.2
local ROLL_FULL        = 0.4  -- rad/s. Rolling resistance fades in from ROLL_STILL to here
local min              = math.min
local abs              = math.abs
local Counts           = setmetatable({}, { __mode = "k" }) -- Contraption to { Next, Count }

-- Mass of the unparented parts, which is what physics moves. Drive torque is scaled by the mass ratio to
-- match. Every mass ratio recount stores it. A contraption nothing has counted yet is counted here, once.
local function GetPhysicalMass(Con, Wheel)
	if not Con.ACF_PhysicalMass then Contraption.CalcMassRatio(Wheel) end

	return Con.ACF_PhysicalMass
end

local EMPTY   = {}
local DRIVERS = { "acf_gearbox", "acf_engine" } -- An engine can drive a wheel directly

local function CountDrivenWheels(Con)
	local Seen  = {}
	local Count = 0

	for _, Class in ipairs(DRIVERS) do
		for Source in pairs(Con.entsbyclass[Class] or EMPTY) do
			for Wheel in pairs(Source:GetDrivenWheels()) do
				if not Seen[Wheel] then
					Seen[Wheel] = true
					Count       = Count + 1
				end
			end
		end
	end

	return Count
end

--- N on each driven wheel: the vehicle's whole weight split over them, so the drivetrain feels all of its
--- rolling resistance even where undriven wheels or tracks carry part of the weight. Zero on aircraft, whose
--- driven "wheels" are propellers.
--- @param Wheel entity
--- @return number
function Rolling.GetWheelLoad(Wheel)
	local Con = Wheel:CFW_GetContraption()

	if not Con then return 0 end

	local Now   = Clock.CurTime
	local Entry = Counts[Con]

	if not Entry then
		Entry       = { Next = -math.huge }
		Counts[Con] = Entry
	end

	if Now >= Entry.Next then
		Entry.Count = Con:ACF_IsAircraft() and 0 or CountDrivenWheels(Con)
		Entry.Next  = Now + REFRESH
	end

	local Count = Entry.Count

	return Count > 0 and GetPhysicalMass(Con, Wheel) * STANDARD_GRAVITY / Count or 0
end

--- Rolling resistance is the ground's moment on a rolling tire or track, so it acts on the wheel alone and at
--- most stops it. A wheel slower than ROLL_STILL gets none, so a parked one can sleep.
--- It opposes the wheel's speed with the drivetrain's push in, but without what the learned load is predicted
--- to add: a braked wheel held on a slope is predicted to roll down, and resisting that would push it up the
--- slope. It never opposes more speed than was read, as a wheel fixed to its chassis never turns however hard
--- it is driven, and resisting that would spin the whole vehicle.
--- @param Body table # The wheel's, once solved
--- @param Spin number # rad/s it was read at
--- @param Load number # N it bears
--- @param Radius number # m
--- @param DeltaTime number
--- @return number # Nm*s
function Rolling.GetImpulse(Body, Spin, Load, Radius, DeltaTime)
	local Coefficient = ACF.RollingResistance

	if Coefficient <= 0 then return 0 end

	local Omega = Body.Omega - Body.Load * DeltaTime / Body.Inertia

	if Omega * Spin <= 0 then return 0 end

	local Speed = min(abs(Omega), abs(Spin))

	if Speed <= ROLL_STILL then return 0 end

	local Fade    = min(1, (Speed - ROLL_STILL) / (ROLL_FULL - ROLL_STILL))
	local Most    = Coefficient * Load * Radius * DeltaTime * Fade
	local Impulse = min(Most, Body.Inertia * Speed)

	return Omega > 0 and -Impulse or Impulse
end
