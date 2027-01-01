local ACF       = ACF
local Mobility  = ACF.Mobility
local Estimates = Mobility.Estimates

local min, max = math.min, math.max

--- Radius in m. Of the wheel's three bounding box sizes, the middle one is taken as its diameter.
--- @param Wheel entity
--- @return number
function Estimates.GetWheelRadius(Wheel)
	local Size    = Wheel:OBBMaxs() - Wheel:OBBMins()
	local X, Y, Z = Size.x, Size.y, Size.z

	return 0.5 * max(min(X, Y), min(max(X, Y), Z)) * ACF.InchToMeter
end

local EMPTY = {}

local CONTACT = 0.25 -- Share of its radius that a prop's bottom may sit above the lowest one's and still touch the ground

--- Height of a prop's lowest point along Up, in units
function Estimates.GetWheelBottom(Prop, Up)
	return Prop:WorldSpaceCenter():Dot(Up) - Estimates.GetWheelRadius(Prop) / ACF.InchToMeter
end

--- @param Lowest number # Bottom of the lowest wheel on the vehicle
function Estimates.IsOnGround(Prop, Up, Lowest)
	return Estimates.GetWheelBottom(Prop, Up) <= Lowest + CONTACT * Estimates.GetWheelRadius(Prop) / ACF.InchToMeter
end

-- Of a wheel and the props locked to it, the one lowest on its chassis: a track's road wheels rather than its raised
-- sprocket, as they all turn together
local function GetGrounded(Wheel)
	local Source  = next(Wheel.ACF_Gearboxes or EMPTY) or next(Wheel.ACF_Engines or EMPTY)
	local Chassis = IsValid(Source) and Source:GetAncestor() or nil
	local Up      = IsValid(Chassis) and Chassis:GetUp() or vector_up
	local Best    = Wheel
	local Lowest  = Estimates.GetWheelBottom(Wheel, Up)

	for _, Prop in ipairs(Mobility.Drivetrain.WheelGroup.GetLocked(Wheel, Chassis)) do
		local Bottom = Estimates.GetWheelBottom(Prop, Up)

		if Bottom < Lowest then Best, Lowest = Prop, Bottom end
	end

	return Best
end

--- @param Wheels table # Keyed by wheel
--- @return number # How many there are
--- @return number # The largest radius among them, m, of the props locked to them where those are lower
--- @return number # The best grip among them, read the same way
function Estimates.SurveyWheels(Wheels)
	local GetGrip = Mobility.Drivetrain.WheelProp.GetGrip
	local Count, Radius, Grip = 0, 0, 0

	for Wheel in pairs(Wheels) do
		if IsValid(Wheel) then
			local Grounded = GetGrounded(Wheel)
			local Phys     = Grounded:GetPhysicsObject()

			Count  = Count + 1
			Radius = max(Radius, Estimates.GetWheelRadius(Grounded))
			Grip   = max(Grip, IsValid(Phys) and GetGrip(Phys) or 0)
		end
	end

	return Count, Radius, Grip
end
