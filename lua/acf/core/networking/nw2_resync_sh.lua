-- The game sometimes drops the NW2 values an entity already had when a player first sees it, and never sends them again
-- Duped landing gear came out short and rotors with two blades that way. So clients ask for the values of every ACF entity that shows up
local MsgName  = "ACF_NW2Resync"
local MaxBatch = 200

local function IsOurs(Entity)
	return IsValid(Entity) and string.StartsWith(Entity:GetClass(), "acf_")
end

if SERVER then
	util.AddNetworkString(MsgName)

	local PerTick = 20 -- entities, for each player
	local Queues  = {}

	local function SendValues(Player, Entity)
		local Values = {}

		for Name, Var in pairs(Entity:GetNW2VarTable()) do
			if Var.value ~= nil then Values[#Values + 1] = { Name, Var.type, Var.value } end
		end

		if #Values == 0 then return end

		net.Start(MsgName)
		net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
		net.WriteUInt(#Values, 8)

		for _, Var in ipairs(Values) do
			net.WriteString(Var[1])
			net.WriteString(Var[2])
			net.WriteType(Var[3])
		end

		net.Send(Player)
	end

	local function SendQueues()
		for Player, Queue in pairs(Queues) do
			if IsValid(Player) then
				for _ = 1, PerTick do
					local Entity = next(Queue)
					if not Entity then break end

					Queue[Entity] = nil

					if IsOurs(Entity) then SendValues(Player, Entity) end
				end
			end

			if not IsValid(Player) or not next(Queue) then Queues[Player] = nil end
		end

		if not next(Queues) then hook.Remove("Tick", MsgName) end
	end

	net.Receive(MsgName, function(_, Player)
		local Queue = Queues[Player] or {}

		for _ = 1, math.min(net.ReadUInt(8), MaxBatch) do
			local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))

			if IsOurs(Entity) then Queue[Entity] = true end
		end

		if not next(Queue) then return end

		Queues[Player] = Queue
		hook.Add("Tick", MsgName, SendQueues)
	end)

	return
end

local Waiting = {}

local function Request()
	local List = {}

	for Entity in pairs(Waiting) do
		if IsValid(Entity) then List[#List + 1] = Entity:EntIndex() end
	end

	Waiting = {}

	for Start = 1, #List, MaxBatch do
		local Count = math.min(#List - Start + 1, MaxBatch)

		net.Start(MsgName)
		net.WriteUInt(Count, 8)

		for I = Start, Start + Count - 1 do net.WriteUInt(List[I], MAX_EDICT_BITS) end

		net.SendToServer()
	end
end

hook.Add("NetworkEntityCreated", MsgName, function(Entity)
	if not IsOurs(Entity) or Entity:EntIndex() < 1 then return end

	if not next(Waiting) then timer.Simple(0, Request) end

	Waiting[Entity] = true
end)

net.Receive(MsgName, function()
	local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
	local Known  = IsOurs(Entity)

	for _ = 1, net.ReadUInt(8) do
		local Name   = net.ReadString()
		local Setter = "SetNW2" .. net.ReadString()
		local Value  = net.ReadType()

		-- An entity this client can't see reads as NULL, what it already has is no worse
		if Known and Value ~= nil and Value ~= NULL and Entity[Setter] then
			Entity[Setter](Entity, Name, Value)
		end
	end
end)
