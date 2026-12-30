local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local LEAST_CLIMB = 10 -- Degrees. A vehicle that climbs less in its lowest gear hardly pulls away
local LEAST_SPEED = 20 -- km/h. Anything faster may be what its builder wants

--- What is wrong with a vehicle that Fix sets right, by the same measures that it goes by.
--- @param Vehicle table # From GetVehicle
--- @return table # Ent and Msg for each problem
function Tuning.GetProblems(Vehicle)
	local Estimates = Mobility.Estimates
	local Estimate  = Estimates.ForVehicle(Vehicle.Baseplate)
	local Problems  = {}

	local function Add(Entity, Text, ...) Problems[#Problems + 1] = { Ent = Entity, Msg = Text:format(...) } end

	for Gearbox, Own in pairs(Vehicle.Settings) do
		if not Own.IsAside and Tuning.GetMostInput(Gearbox, Vehicle.Settings) > Own.Rating then Add(Gearbox, "Gearbox is too small for its torque") end
		if Estimates.GetWrongTarget(Gearbox) then Add(Gearbox, "CVT keeps the engine at the wrong RPM") end
	end

	for _, Controller in ipairs(Vehicle.Controllers) do
		for _, Gearbox in ipairs(Estimates.GetBackward(Controller)) do Add(Gearbox, "Gearbox turns its wheels backward") end
	end

	if not Estimate.TopSpeed then return Problems end -- Its gearboxes may not be parented to it yet

	if Estimate.Climb < LEAST_CLIMB then Add(Vehicle.Baseplate, "Geared too high, it can only climb %s degrees", Estimate.Climb) end
	if Estimate.TopSpeed < LEAST_SPEED then Add(Vehicle.Baseplate, "Geared too low, it only reaches %s km/h", Estimate.TopSpeed) end

	return Problems
end
