local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local ROUND = 0.9 -- Least that the second longest side of a wheel is of its longest
local SAME  = 1 -- Units within which two sizes or heights count as the same, as suspension sags unevenly

local EDGED = "Your vehicle has some non-spherical wheels. If these touch the ground, they won't work well; use either the ACF Suspension or Make Spherical tools on them to fix this."
local SLICK = "Your vehicle has some slippery wheels. If these touch the ground, they may not work well; enter 'physprop_material jalopytire' in your console, and then click them with the Physical Properties tool to fix this."
local LOOSE = "Your vehicle has some wheels that aren't driven. If these are road wheels, link them to a gearbox, or lock them to your sprocket with the Advanced Ballsocket tool (only rotation, all limits 0)."

local function GetRadius(Entity) return Mobility.Estimates.GetWheelRadius(Entity) / ACF.InchToMeter end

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

-- The driven wheels, and the set of those and the props locked to them, which turn with them
local function GetDriven(Vehicle)
	local Driven, Turned = {}, {}

	for _, Train in ipairs(Vehicle.Trains) do
		for Wheel in pairs(Train.Wheels) do
			if IsValid(Wheel) and not Turned[Wheel] then
				Driven[#Driven + 1] = Wheel
				Turned[Wheel]       = true

				for _, Prop in ipairs(Mobility.Drivetrain.WheelGroup.GetLocked(Wheel, Vehicle.Baseplate)) do Turned[Prop] = true end
			end
		end
	end

	return Driven, Turned
end

-- A free spherical wheel as large as a driven one and lower, as a road wheel under a raised sprocket would be. Not
-- level with it, as a car's free axle is
local function IsLoose(Entity, Driven, Up)
	if not Entity._IsSpherical then return false end

	local Radius = GetRadius(Entity)
	local Height = Entity:WorldSpaceCenter():Dot(Up)

	for _, Wheel in ipairs(Driven) do
		if Radius >= GetRadius(Wheel) - SAME and Height < Wheel:WorldSpaceCenter():Dot(Up) - SAME then return true end
	end

	return false
end

--- What the player could change about the wheels, driven or not. That is up to them, so it is never done for them.
--- @param Todo table # Gets a line for each thing
function Tuning.CheckWheels(Vehicle, Todo)
	local Edged, Slick, Loose = false, false, false
	local Driven, Turned      = GetDriven(Vehicle)
	local Up                  = Vehicle.Baseplate:GetUp()

	for _, Entity in pairs(constraint.GetAllConstrainedEntities(Vehicle.Baseplate)) do
		local Phys = Entity ~= Vehicle.Baseplate and IsWheel(Entity, Vehicle) and Entity:GetPhysicsObject()

		if IsValid(Phys) then
			Edged = Edged or not Entity._IsSpherical
			Slick = Slick or Mobility.Drivetrain.WheelProp.GetGrip(Phys) < 1 -- Physics uses no more than 1
			Loose = Loose or not Turned[Entity] and IsLoose(Entity, Driven, Up)
		end
	end

	if Edged then Todo[#Todo + 1] = EDGED end
	if Slick then Todo[#Todo + 1] = SLICK end
	if Loose then Todo[#Todo + 1] = LOOSE end
end
