local ACF  = ACF
local Fuel = ACF.Mobility.Fuel or {}

ACF.Mobility.Fuel = Fuel

-- Engines draw from the fuel tanks linked to them, lowest priority value first

--- Flags an engine that has no tank linked while the server requires fuel.
function Fuel.Refresh(Engine)
	local Missing = ACF.RequireFuel and not next(Engine.ACF_LiveData.FuelTanks)

	Engine:SetRequirement("engine_no_fuel", not Missing)
end

--- Drops cached tanks of engines that should now prefer this tank.
function Fuel.Notify(Tank)
	local Priority = Tank.FuelPriority

	for Engine in pairs(Tank.Engines) do
		local Current = Engine.FuelTank

		if Current and Current ~= Tank and Priority < Current.FuelPriority then
			Engine.FuelTank = nil
		end
	end
end

--- The fuel tanks parented to something. Jets and burners draw from the ones on their own parent, without links.
--- @param Parent entity
--- @return table # Set of fuel tanks
function Fuel.GetParentTanks(Parent)
	local Tanks = {}
	if not IsValid(Parent) then return Tanks end

	for Tank in pairs(ACF.FuelTanks) do
		if IsValid(Tank) and Tank:GetParent() == Parent then Tanks[Tank] = true end
	end

	return Tanks
end

--- A fuel tank on this parent with one of these fuel types that can give some
--- @param Parent entity
--- @param Types table # Set of fuel types
--- @return entity? # Nothing when there's none
function Fuel.FindOnParent(Parent, Types)
	if not IsValid(Parent) then return end

	for Tank in pairs(ACF.FuelTanks) do
		if IsValid(Tank) and Types[Tank.FuelType] and Tank:GetParent() == Parent and Tank:CanConsume() then return Tank end
	end
end

local REVISION = 2026121801 -- Engines saved before it drew from the tanks sharing their parent

--- Whether an engine was saved before engines had fuel links.
--- @param Version number|nil # The revision the engine was saved at, nil for the oldest saves
--- @return boolean
function Fuel.IsOldSave(Version)
	return (Version or 0) < REVISION
end

-- Scalable entities are parented once the paste is done and keep their saved parent in ParentEnt until then
local function PastedParent(Entity)
	return Entity.ParentEnt or Entity:GetParent()
end

--- Links an engine pasted without fuel links to the tanks pasted with it on the same parent. Saves from when
--- engines drew from the tanks sharing their parent have no fuel links.
--- @param Engine entity
--- @param CreatedEntities table # The paste's entities
--- @param Parent? entity # The engine's saved parent, as a queued paste only parents it after its constraints
function Fuel.LinkPasted(Engine, CreatedEntities, Parent)
	if next(Engine:ACF_GetUserVar("FuelTanks")) then return end

	local Tanks = {}

	for _, Entity in pairs(CreatedEntities) do
		if IsValid(Entity) and Entity:GetClass() == "acf_fueltank" then Tanks[#Tanks + 1] = Entity end
	end

	if not Tanks[1] then return end

	timer.Simple(0, function() -- Every pasted tank knows its parent by then
		if not IsValid(Engine) then return end

		Parent = IsValid(Parent) and Parent or PastedParent(Engine)

		if not IsValid(Parent) then return end

		for _, Tank in ipairs(Tanks) do
			if IsValid(Tank) and PastedParent(Tank) == Parent then Engine:Link(Tank) end -- Refuses incompatible fuel types
		end
	end)
end
