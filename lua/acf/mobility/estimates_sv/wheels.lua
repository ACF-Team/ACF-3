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

--- @param Wheels table # Keyed by wheel
--- @return number # How many there are
--- @return number # The largest radius among them, m
--- @return number # The best grip among them
function Estimates.SurveyWheels(Wheels)
	local GetGrip = Mobility.Drivetrain.WheelProp.GetGrip
	local Count, Radius, Grip = 0, 0, 0

	for Wheel in pairs(Wheels) do
		if IsValid(Wheel) then
			local Phys = Wheel:GetPhysicsObject()

			Count  = Count + 1
			Radius = max(Radius, Estimates.GetWheelRadius(Wheel))
			Grip   = max(Grip, IsValid(Phys) and GetGrip(Phys) or 0)
		end
	end

	return Count, Radius, Grip
end
