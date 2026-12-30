local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local CAR_SLIP = 0.5

local function SteersWithPlates(Vehicle)
	for _, Controller in ipairs(Vehicle.Controllers) do
		if next(Controller:ACF_GetUserVar("SteerPlates")) then return true end
	end

	return false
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
