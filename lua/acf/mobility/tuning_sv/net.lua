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

-- Applies the solution first if there is one, as the gearing depends on the wheels
local function Fix(Player, Entity, Vehicle, Request, Solution, Reverts)
	local Line, Problem

	if Solution ~= "" then
		Line, Problem = Tuning.Solve(Solution, Vehicle, Player, Request, Reverts)

		if Problem then return nil, Problem end

		Vehicle, Problem = Tuning.GetVehicle(Entity)

		if not Vehicle then return nil, Problem end
		if not OwnsAll(Player, Vehicle, Request.Upgrades) then return end
	end

	local _, Most, Least = Tuning.GetSpeeds(Vehicle)

	Request.Speed = math.Clamp(Request.Speed, Least, Most)

	local Result, Refusal, Changed = Tuning.Fix(Entity, Request.Speed, Request.Resizes, Request.Upgrades)

	if not Result then return nil, Refusal end
	if Line then table.insert(Result.Done, 1, Line) end

	return Result, nil, Changed
end

local function GetAnswer(Player, Entity, Request, Solution)
	local Vehicle, Refusal = Tuning.GetVehicle(Entity)

	if not Vehicle then return { Refusal = Refusal } end
	if not OwnsAll(Player, Vehicle, Request.Upgrades) then return end

	if Request.Speed <= 0 then -- Only opens the window
		local Suggested, Most = Tuning.GetSpeeds(Vehicle)

		return { Speed = Suggested, Most = Most }
	end

	local Reverts                  = {}
	local Result, Problem, Changed = Fix(Player, Entity, Vehicle, Request, Solution, Reverts)

	if not Result then
		Tuning.Revert(Reverts)

		return Problem and { Refusal = Problem }
	end

	Tuning.AddUndo(Player, Changed, Reverts)

	Vehicle        = Tuning.GetVehicle(Entity)
	Result.Most    = select(2, Tuning.GetSpeeds(Vehicle))
	Result.Request = Request

	Tuning.AddButtons(Result.Todo, Vehicle, Player, Request)

	return Result
end

net.Receive(MESSAGE, function(_, Player)
	local Entity   = net.ReadEntity()
	local Request  = { Speed = net.ReadFloat(), Resizes = net.ReadBool(), Upgrades = net.ReadBool() }
	local Solution = net.ReadString()

	if not IsValid(Entity) or Entity:CPPIGetOwner() ~= Player then return end
	if Entity:GetClass() ~= "acf_engine" and Entity:GetClass() ~= "acf_gearbox" then return end
	if (Last[Player] or 0) + COOLDOWN > RealTime() then return end

	Last[Player] = RealTime()

	local Answer = GetAnswer(Player, Entity, Request, Solution)

	if not Answer then return end

	net.Start(MESSAGE)
	net.WriteEntity(Entity)
	net.WriteTable(Answer)
	net.Send(Player)
end)
