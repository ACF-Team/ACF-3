local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

-- Saves how a vehicle was, to put it back

local NAME       = "Fix My Drivetrain"
local CONTROLLER = { "BrakeStrength", "BrakeStrengthTop", "BrakeUnit", "ShiftMinRPM", "ShiftMaxRPM", "SteerPercent1", "SteerRate", "SpeedTop" } -- What FixControllers sets

local function GetData(Entity)
	if Entity:GetClass() ~= "acf_controller" then return Tuning.GetMenuData(Entity) end

	local Data = {}

	for _, Name in ipairs(CONTROLLER) do Data[Name] = Entity["Get" .. Name](Entity) end

	return Data
end

--- @param Vehicle table # From GetVehicle
--- @return table # Data by entity, of all that Fix may change
function Tuning.Save(Vehicle)
	local Saved = {}

	for Gearbox in pairs(Vehicle.Settings) do Saved[Gearbox] = GetData(Gearbox) end
	for _, Controller in ipairs(Vehicle.Controllers) do Saved[Controller] = GetData(Controller) end

	for _, Train in ipairs(Vehicle.Trains) do
		for _, Engine in ipairs(Train.Engines) do Saved[Engine] = GetData(Engine) end
	end

	return Saved
end

--- @param Saved table # From Save
--- @return table # Only what is different now
function Tuning.GetChanged(Saved)
	local Changed = {}

	for Entity, Data in pairs(Saved) do
		if IsValid(Entity) and not ACF.SameData(Data, GetData(Entity)) then Changed[Entity] = Data end
	end

	return Changed
end

--- @param Saved table # From Save
--- @return boolean # Whether anything was different
function Tuning.Restore(Saved)
	local Changed = Tuning.GetChanged(Saved)
	local Updates = {}

	for Entity, Data in pairs(Changed) do
		if Entity:GetClass() == "acf_controller" then
			for Name, Value in pairs(Data) do Entity["Set" .. Name](Entity, Value) end
		else
			Updates[Entity] = table.Copy(Data)
		end
	end

	Tuning.Update(Updates)

	return next(Changed) ~= nil
end

--- Lets a player undo what Fix did.
--- @param Changed table # From GetChanged
--- @param Reverts table # From Solve
function Tuning.AddUndo(Player, Changed, Reverts)
	if not next(Changed) and not Reverts[1] then return end

	undo.Create(NAME)
	undo.SetPlayer(Player)
	undo.AddFunction(function()
		local Reverted = Tuning.Revert(Reverts)

		return Tuning.Restore(Changed) or Reverted -- False goes on to the player's next undo
	end)
	undo.Finish(NAME)
end
