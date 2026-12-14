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
			for Wheel in pairs(Source.ACF_LiveData.Wheels) do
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
