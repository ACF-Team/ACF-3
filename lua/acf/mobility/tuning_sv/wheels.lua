local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local ROUND = 0.9 -- Least that the second longest side of a wheel is of its longest
local SAME  = 1 -- Units within which two sizes or heights count as the same, as suspension sags unevenly

local EDGED = "Your vehicle has some non-spherical wheels. If these touch the ground, they won't work well. Use either the ACF Suspension or Make Spherical tools on them to fix this."
local SLICK = "Your vehicle has some slippery wheels. If these touch the ground, they may not work well. Enter 'physprop_material jalopytire' in your console, and then click them with the Physical Properties tool to fix this."
local LOOSE = "Your vehicle has some wheels that aren't driven. If these are road wheels, link them to a gearbox, or lock them to your sprocket with the Advanced Ballsocket tool (only rotation, all limits 0)."

local function GetRadius(Entity) return Mobility.Estimates.GetWheelRadius(Entity) / ACF.InchToMeter end

-- Square plates lying flat
local function IsFlat(Entity, Size, Sides, Up)
	if Sides[1] > Sides[2] * ROUND then return false end

	local Thin = Size.x == Sides[1] and Entity:GetForward() or Size.y == Sides[1] and Entity:GetRight() or Entity:GetUp()

	return math.abs(Thin:Dot(Up)) > 0.7
end

local function IsWheel(Entity, Vehicle, Up)
	if Entity:GetClass() ~= "prop_physics" or IsValid(Entity:GetParent()) then return false end

	for _, Controller in ipairs(Vehicle.Controllers) do
		if Controller:ACF_GetUserVar("SteerPlates")[Entity] then return false end
	end

	local Size  = Entity:OBBMaxs() - Entity:OBBMins()
	local Sides = { Size.x, Size.y, Size.z }

	table.sort(Sides)

	return Sides[2] > Sides[3] * ROUND and not IsFlat(Entity, Size, Sides, Up)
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

--- Whether a free wheel is as large as a driven one and lower, as a road wheel under a raised sprocket would be. Not
--- level with it, as a car's free axle is
function Tuning.IsRoadWheel(Entity, Wheel, Up)
	return GetRadius(Entity) >= GetRadius(Wheel) - SAME and Entity:WorldSpaceCenter():Dot(Up) < Wheel:WorldSpaceCenter():Dot(Up) - SAME
end

local function IsLoose(Entity, Driven, Up)
	if not Entity._IsSpherical then return false end

	for _, Wheel in ipairs(Driven) do
		if Tuning.IsRoadWheel(Entity, Wheel, Up) then return true end
	end

	return false
end

local function FindBadWheels(Vehicle)
	local Driven, Turned = GetDriven(Vehicle)
	local Up             = Vehicle.Baseplate:GetUp()
	local Bad            = { Edged = {}, Slick = {}, Loose = {}, Driven = Driven, Turned = Turned, Up = Up, Lowest = math.huge }

	for _, Entity in pairs(constraint.GetAllConstrainedEntities(Vehicle.Baseplate)) do
		local Phys = Entity ~= Vehicle.Baseplate and IsWheel(Entity, Vehicle, Up) and Entity:GetPhysicsObject()

		if IsValid(Phys) then
			Bad.Lowest = math.min(Bad.Lowest, Mobility.Estimates.GetWheelBottom(Entity, Up))

			if not Entity._IsSpherical then table.insert(Bad.Edged, Entity) end
			if Mobility.Drivetrain.WheelProp.GetGrip(Phys) < 1 then table.insert(Bad.Slick, Entity) end -- Physics uses no more than 1
			if not Turned[Entity] and IsLoose(Entity, Driven, Up) then table.insert(Bad.Loose, Entity) end
		end
	end

	return Bad
end

--- @param Vehicle table # From GetVehicle
--- @return table # Lists of the Edged, Slick, Loose and Driven wheels, a set of the Turned ones, Up and the Lowest one's bottom
function Tuning.GetBadWheels(Vehicle)
	Vehicle.BadWheels = Vehicle.BadWheels or FindBadWheels(Vehicle)

	return Vehicle.BadWheels
end

--- What the player could change about the wheels, driven or not. Only done when they ask for it.
--- @param Todo table # Gets a line for each thing
function Tuning.CheckWheels(Vehicle, Todo)
	local Bad = Tuning.GetBadWheels(Vehicle)

	if Bad.Edged[1] then Tuning.AddTodo(Todo, EDGED, "MakeSpherical") end
	if Bad.Slick[1] then Tuning.AddTodo(Todo, SLICK, "AddGrip") end
	if Bad.Loose[1] then Tuning.AddTodo(Todo, LOOSE, "LockWheels", "LinkWheels") end
end
