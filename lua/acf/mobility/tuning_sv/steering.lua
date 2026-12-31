local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local abs, min = math.abs, math.min

local CAR_SLIP     = 0.5
local CONTACT      = 0.25 -- Share of its radius that a prop's bottom may sit above the lowest one's and still touch the ground
local MIN_TRACK    = 1 -- Units of average distance from the middle across, below which nothing steers by pushing sideways
local PIVOT_MARGIN = 1.25 -- Wheels rarely carry the same weight, and just enough barely gets a vehicle turning

local function SteersWithPlates(Vehicle)
	for _, Controller in ipairs(Vehicle.Controllers) do
		if next(Controller:ACF_GetUserVar("SteerPlates")) then return true end
	end

	return false
end

do -- MARK: Turning in place
	local function GetBottom(Prop, Up)
		return Prop:WorldSpaceCenter():Dot(Up) - Mobility.Estimates.GetWheelRadius(Prop) / ACF.InchToMeter
	end

	-- In the world, nil for a wheel an engine drives directly
	local function GetAxle(Wheel)
		local _, Link = next(Wheel.ACF_Gearboxes or {})
		local Phys    = Wheel:GetPhysicsObject()

		return Link and IsValid(Phys) and Phys:LocalToWorldVector(Link.Axis) or nil
	end

	-- The driven wheels and the props locked to them, by their bottom's height along Up
	local function GetTurning(Vehicle, Up)
		local Bottoms = {}

		for _, Train in ipairs(Vehicle.Trains) do
			for Wheel in pairs(Train.Wheels) do
				if IsValid(Wheel) and not Bottoms[Wheel] then
					Bottoms[Wheel] = GetBottom(Wheel, Up)

					for _, Prop in ipairs(Mobility.Drivetrain.WheelGroup.GetLocked(Wheel, Vehicle.Baseplate)) do
						Bottoms[Prop] = GetBottom(Prop, Up)
					end
				end
			end
		end

		return Bottoms
	end

	--- N that the tracks of a vehicle without steer plates push with, together, to turn it in place. The ground drags
	--- each wheel sideways in proportion to its distance from the middle along the vehicle, and the tracks push against
	--- that at their own distance from it across. Each wheel on the ground is taken to carry the same weight.
	--- @param Vehicle table # From GetVehicle, with Trains and Grip
	--- @return number # 0 if it steers with plates or has no tracks side by side
	function Tuning.GetPivot(Vehicle)
		if SteersWithPlates(Vehicle) then return 0 end

		local Up      = Vehicle.Baseplate:GetUp()
		local Bottoms = GetTurning(Vehicle, Up)
		local Axle    = nil
		local Lowest  = math.huge

		for Prop, Bottom in pairs(Bottoms) do
			Lowest = min(Lowest, Bottom)

			if Prop.ACF_Gearboxes then Axle = Axle or GetAxle(Prop) end
		end

		if not Axle then return 0 end

		local Forward  = Axle:Cross(Up)
		local Center   = Vector()
		local Contacts = {}

		Forward:Normalize()

		for Prop, Bottom in pairs(Bottoms) do
			if Bottom <= Lowest + CONTACT * Mobility.Estimates.GetWheelRadius(Prop) / ACF.InchToMeter then
				local Position = Prop:WorldSpaceCenter()

				Contacts[#Contacts + 1] = Position
				Center:Add(Position)
			end
		end

		Center:Div(#Contacts)

		local Along, Across = 0, 0

		for _, Position in ipairs(Contacts) do
			local Offset = Position - Center

			Along  = Along + abs(Offset:Dot(Forward))
			Across = Across + abs(Offset:Dot(Axle))
		end

		if Across < MIN_TRACK * #Contacts then return 0 end

		return PIVOT_MARGIN * Vehicle.Grip * Along / Across
	end
end

local function CountDrivers(Target)
	return table.Count(Target.GearboxIn or Target.ACF_Gearboxes or {}) + table.Count(Target.Engines or Target.ACF_Engines or {})
end

-- Whether something else drives anything after it too. Two that can slip can't be joined
local function IsJoined(Gearbox)
	for Wheel in pairs(Gearbox:GetDrivenWheels()) do
		if CountDrivers(Wheel) > 1 then return true end
	end

	for Target in pairs(Gearbox:GetDrivenGearboxes()) do
		if CountDrivers(Target) > 1 or IsJoined(Target) then return true end
	end

	return false
end

local function CanSlip(Gearbox)
	return Gearbox.ClassData.CanLock and Gearbox:CountOutputs(0) > 0 and Gearbox:CountOutputs(1) > 0 and not IsJoined(Gearbox)
end

--- Lets locked differentials slip on a vehicle that steers by turning its wheels.
--- @param Settings table # By gearbox, changed in place
function Tuning.SetSlip(Vehicle, Settings)
	if not SteersWithPlates(Vehicle) then return end

	for Gearbox, Own in pairs(Settings) do
		if Own.DiffSlip == 0 and CanSlip(Gearbox) then Own.DiffSlip = CAR_SLIP end
	end
end

--- Has every gearbox on the wheels turn them forward.
--- @param Settings table # By gearbox, changed in place
--- @return boolean # Whether any turned them backward
function Tuning.SetForward(Vehicle, Settings)
	local Backward = {}

	for _, Controller in ipairs(Vehicle.Controllers) do
		for _, Gearbox in ipairs(Mobility.Estimates.GetBackward(Controller)) do Backward[Gearbox] = Settings[Gearbox] end
	end

	for _, Own in pairs(Backward) do Own.FinalDrive = -Own.FinalDrive end

	return next(Backward) ~= nil
end
