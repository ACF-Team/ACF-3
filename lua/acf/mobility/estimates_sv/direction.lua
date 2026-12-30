local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local MIN_ALIGNMENT = 0.5 -- Of an axle with the baseplate's right, below which there is no telling which way it rolls
local Path          = {} -- What the walk in progress is on, so a loop of links ends

-- Which way a vehicle drives when its AIO controller is told to go forward. It depends on the signs of the ratios and on
-- which way each gearbox faces. Without a controller there is no telling which gears a chip uses for forward.

local function GetSign(Number) return Number < 0 and -1 or 1 end

-- The controller only takes positive gears of a main gearbox that it shifts, and gear 1 of any other
local function GetForwardSign(Gearbox, Main)
	local Gear = Gearbox == Main and not Gearbox.ClassData.ShiftsItself and 1 or Gearbox:ACF_GetUserVar("Gears")[1]

	return GetSign(Gear) * GetSign(Gearbox.FinalDrive)
end

-- Of every gearbox from the engine to this one
local function GetPathSign(Gearbox, Main)
	if Path[Gearbox] then return 1 end

	Path[Gearbox] = true

	local Sign   = GetForwardSign(Gearbox, Main)
	local Source = next(Gearbox.GearboxIn) -- Any other path has to agree with it

	if IsValid(Source) then Sign = Sign * GetPathSign(Source, Main) end

	Path[Gearbox] = nil

	return Sign
end

--- @return number # Which way positive torque of a gearbox rolls its wheels, 1 for forward. 0 if they disagree
local function GetWheelSign(Gearbox, Right)
	local Found

	for Wheel, Link in pairs(Gearbox:GetDrivenWheels()) do
		local Phys = IsValid(Wheel) and Wheel:GetPhysicsObject()

		if IsValid(Phys) then
			local Alignment = Phys:LocalToWorldVector(Link.Axis):Dot(Right)
			local Sign      = GetSign(Alignment)

			if math.abs(Alignment) < MIN_ALIGNMENT or Found and Found ~= Sign then return 0 end

			Found = Sign
		end
	end

	return Found or 0
end

--- @param Controller entity # An AIO controller
--- @return table # Gearboxes that turn their wheels backward when it drives forward
function Estimates.GetBackward(Controller)
	local Main      = Controller:ACF_GetUserVar("Gearbox")
	local Baseplate = Controller:ACF_GetUserVar("Baseplate")
	local Backward  = {}

	if not (IsValid(Main) and IsValid(Baseplate)) or Controller:GetDisableMobility() then return Backward end

	local Right = Baseplate:GetRight()

	-- Those without wheels of their own have no sign
	for _, Gearbox in ipairs(ACF.Mobility.Drivetrain.Layout.New(Main).Gearboxes) do
		if GetWheelSign(Gearbox, Right) * GetPathSign(Gearbox, Main) < 0 then
			Backward[#Backward + 1] = Gearbox
		end
	end

	return Backward
end
