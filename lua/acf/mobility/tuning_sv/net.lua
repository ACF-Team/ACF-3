local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local MESSAGE  = "ACF_Tuning"
local COOLDOWN = 0.5 -- Seconds a player has to leave between requests, as each works out a whole vehicle
local Last     = setmetatable({}, { __mode = "k" })

util.AddNetworkString(MESSAGE)

-- Every part that may change has to be theirs. A gearbox can be linked to a vehicle without being attached to it
local function OwnsAll(Player, Vehicle, Upgrades)
	for _, Train in ipairs(Vehicle.Trains) do
		for _, Engine in ipairs(Train.Engines) do
			if Upgrades and Engine:CPPIGetOwner() ~= Player then return false end
		end
	end

	for Gearbox in pairs(Vehicle.Settings) do
		if Gearbox:CPPIGetOwner() ~= Player then return false end
	end

	for _, Controller in ipairs(Vehicle.Controllers) do
		if Controller:CPPIGetOwner() ~= Player then return false end
	end

	return true
end

local function GetAnswer(Player, Entity, Speed, Resizes, Upgrades)
	local Vehicle, Refusal = Tuning.GetVehicle(Entity)

	if not Vehicle then return { Refusal = Refusal } end
	if not OwnsAll(Player, Vehicle, Upgrades) then return end

	local Suggested, Most, Least = Tuning.GetSpeeds(Vehicle)

	if Speed > 0 then
		local Result, Problem, Changed = Tuning.Fix(Entity, math.Clamp(Speed, Least, Most), Resizes, Upgrades)

		if not Result then return { Refusal = Problem } end

		Tuning.AddUndo(Player, Changed)

		Result.Most = select(2, Tuning.GetSpeeds(Tuning.GetVehicle(Entity)))

		return Result
	end

	return { Speed = Suggested, Most = Most } -- Only opens the window
end

net.Receive(MESSAGE, function(_, Player)
	local Entity   = net.ReadEntity()
	local Speed    = net.ReadFloat()
	local Resizes  = net.ReadBool()
	local Upgrades = net.ReadBool()

	if not IsValid(Entity) or Entity:CPPIGetOwner() ~= Player then return end
	if Entity:GetClass() ~= "acf_engine" and Entity:GetClass() ~= "acf_gearbox" then return end
	if (Last[Player] or 0) + COOLDOWN > RealTime() then return end

	Last[Player] = RealTime()

	local Answer = GetAnswer(Player, Entity, Speed, Resizes, Upgrades)

	if not Answer then return end

	net.Start(MESSAGE)
	net.WriteEntity(Entity)
	net.WriteTable(Answer)
	net.Send(Player)
end)
