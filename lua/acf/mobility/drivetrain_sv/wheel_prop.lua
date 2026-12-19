jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local WheelProp  = Drivetrain.WheelProp or {}

Drivetrain.WheelProp = WheelProp

local ENTITY  = FindMetaTable("Entity")
local PHYSOBJ = FindMetaTable("PhysObj")
local max     = math.max
local min     = math.min
local abs     = math.abs

local MIN_INERTIA = 1e-3 -- kg*m^2. Keeps a degenerate physics object solvable
local MAX_GRIP    = 1    -- Physics caps a contact's friction here, however grippy its two surfaces
local EMPTY       = {}

-- The inertia, radius, grip and welds of a prop linked as a wheel, read from the prop itself.

--- @param Phys physobj
--- @param Axis vector # Local to it
--- @return number # kg*m^2
function WheelProp.GetAxialInertia(Phys, Axis)
	local Inertia = PHYSOBJ.GetInertia(Phys)

	return max(Inertia.x * Axis.x * Axis.x + Inertia.y * Axis.y * Axis.y + Inertia.z * Axis.z * Axis.z,
		MIN_INERTIA)
end

--- @return number # m. Half the widest span of the prop's bounding box across its axle
function WheelProp.GetRadius(Entity, Axis)
	local Size = ENTITY.OBBMaxs(Entity) - ENTITY.OBBMins(Entity)
	local Span = max(Size.x * (1 - abs(Axis.x)), Size.y * (1 - abs(Axis.y)), Size.z * (1 - abs(Axis.z)))

	return 0.5 * Span * ACF.InchToMeter
end

--- Friction of the wheel's own surface, as the ground's is not known.
function WheelProp.GetGrip(Phys)
	local Data = util.GetSurfaceData(util.GetSurfaceIndex(PHYSOBJ.GetMaterial(Phys)))

	return min(MAX_GRIP, Data and Data.friction or MAX_GRIP)
end

--- A welded prop doesn't roll on the ground, so what holds it is not a tire's grip.
function WheelProp.IsWelded(Entity)
	for _, Constraint in pairs(Entity.Constraints or EMPTY) do
		if IsValid(Constraint) and Constraint.Type == "Weld" then return true end
	end

	return false
end
