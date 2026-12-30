local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local ROUND = 0.9 -- Least that the second longest side of a wheel is of its longest

local EDGED = "Your vehicle has some non-spherical wheels. If these touch the ground, they won't work well; use either the ACF Suspension or Make Spherical tools on them to fix this."
local SLICK = "Your vehicle has some slippery wheels. If these touch the ground, they may not work well; enter 'physprop_material jalopytire' in your console, and then click them with the Physical Properties tool to fix this."

local function IsWheel(Entity, Vehicle)
	if Entity:GetClass() ~= "prop_physics" or IsValid(Entity:GetParent()) then return false end

	for _, Controller in ipairs(Vehicle.Controllers) do
		if Controller:ACF_GetUserVar("SteerPlates")[Entity] then return false end
	end

	local Size  = Entity:OBBMaxs() - Entity:OBBMins()
	local Sides = { Size.x, Size.y, Size.z }

	table.sort(Sides)

	return Sides[2] > Sides[3] * ROUND
end

--- What the player could change about the wheels, driven or not. That is up to them, so it is never done for them.
--- @param Todo table # Gets a line for each thing
function Tuning.CheckWheels(Vehicle, Todo)
	local Edged, Slick = false, false

	for _, Entity in pairs(constraint.GetAllConstrainedEntities(Vehicle.Baseplate)) do
		local Phys = Entity ~= Vehicle.Baseplate and IsWheel(Entity, Vehicle) and Entity:GetPhysicsObject()

		if IsValid(Phys) then
			Edged = Edged or not Entity._IsSpherical
			Slick = Slick or Mobility.Drivetrain.WheelProp.GetGrip(Phys) < 1 -- Physics uses no more than 1
		end
	end

	if Edged then Todo[#Todo + 1] = EDGED end
	if Slick then Todo[#Todo + 1] = SLICK end
end
