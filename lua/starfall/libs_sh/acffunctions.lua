-- [ To Do ] --

-- #general

-- #engine

-- #gearbox

-- #gun
--use an input to set reload manually, to remove timer? (what?)

-- #ammo

-- #prop armor
--get incident armor ?
--hit calcs ?
--conversions ?

-- #fuel

local ACF               = ACF
local math              = math
local match             = string.match
local Classes           = ACF.Classes
local Entities          = ACF.Entities
local Clock             = ACF.Utilities.Clock
local Notify            = ACF.Utilities.Notify
local CheckLuaType      = SF.CheckLuaType
local CheckPerms        = SF.Permissions.check
local RegisterPrivilege = SF.Permissions.registerPrivilege

local Ignored = {
	LimitConVar = true,
	BaseClass = true,
	Loaded = true,
	Lookup = true,
	Class = true,
	Count = true,
	Items = true,
}

if SERVER then
	RegisterPrivilege("acf.createAmmo", "Create ACF Ammo Crate", "Allows the user to create ACF Ammo Crates", { usergroups = { default = 3 } })
	RegisterPrivilege("acf.createEngine", "Create ACF Engine", "Allows the user to create ACF Engines", { usergroups = { default = 3 } })
	RegisterPrivilege("acf.createFuelTank", "Create ACF Fuel Tank", "Allows the user to create ACF Fuel Tanks", { usergroups = { default = 3 } })
	RegisterPrivilege("acf.createGearbox", "Create ACF Gearbox", "Allows the user to create ACF Gearboxes", { usergroups = { default = 3 } })
	RegisterPrivilege("acf.createWeapon", "Create ACF Weapon", "Allows the user to create ACF Weapons", { usergroups = { default = 3 } })
	RegisterPrivilege("entities.acf", "ACF", "Allows the user to control ACF components", { entities = {} })
	RegisterPrivilege("entities.acfLinkTo", "Perform ACF Links", "Allows the user to link two ACF components together", { usergroups = { default = 3 } })
end

local plyCount = SF.LimitObject("acf_components", "acf_components", -1, "The number of ACF components allowed to spawn via Starfall")
local plyBurst = SF.BurstObject("acf_components", "acf_components", 4, 4, "Rate ACF components can be spawned per second.", "Number of ACF components that can be spawned in a short time.")

-- [ Helper Functions ] --

local function IsACFEntity(Entity)
	if not ACF.Check(Entity) then return false end

	local Match = match(Entity:GetClass(), "^acf_")

	return Match and true or false
end

local function GetReloadTime(Entity)
	local Unloading = Entity.State == "Unloading"
	local NewLoad = Entity.State ~= "Loaded" and Entity.CurrentShot == 0

	return (Unloading or NewLoad) and Entity.MagReload or Entity.ReloadTime or 0
end

local function shallowCopy(tbl)
	local copy = {}
	if type(tbl) == "table" then
		for k, v in pairs(tbl) do
			if type(v) ~= "table" then copy[k] = v end
		end
	else
		copy = tbl
	end

	return copy
end

local function GetLinkedWheels(Target)
	local Queued  = { [Target] = true }
	local Checked = {}
	local Linked  = {}
	local Current, Class, Sources

	while next(Queued) do
		Current = next(Queued)
		Class   = Current:GetClass()
		Sources = ACF.GetAllLinkSources(Class)

		Queued[Current] = nil
		Checked[Current] = true

		for Name, Action in pairs(Sources) do
			for Entity in pairs(Action(Current)) do
				if not (Checked[Entity] or Queued[Entity]) then
					if Name == "Wheels" then
						Checked[Entity] = true
						Linked[Entity] = true
					else
						Queued[Entity] = true
					end
				end
			end
		end
	end

	return Linked
end

----------------------------------------
-- ACF Library
-- @name acf
-- @class library
-- @libtbl acf_library
SF.RegisterLibrary("acf")

-- Local to each starfall
return function(instance) -- Called for library declarations

local CheckType = instance.CheckType
local acf_library = instance.Libraries.acf
local owrap, ounwrap = instance.WrapObject, instance.UnwrapObject
local ents_methods, wrap, unwrap = instance.Types.Entity.Methods, instance.Types.Entity.Wrap, instance.Types.Entity.Unwrap
local ents_metatable = instance.Types.Entity
local ang_meta, aunwrap = instance.Types.Angle, instance.Types.Angle.Unwrap
local vec_meta, vunwrap = instance.Types.Vector, instance.Types.Vector.Unwrap

local function RestrictInfo(Entity)
	if not ACF.RestrictInfo then return false end

	return not isOwner(instance, Entity)
end

-- Round data of a gun's loaded round, or of a crate's round at Position (the one it feeds next if 0 or nil)
local function GetBulletData(Entity, Position)
	Position = math.floor(Position or 0)

	local Data = Entity.BulletData

	if Position > 0 and Entity.GetRoundAt then
		Data = Entity:GetRoundAt(Position)
	elseif Entity.PeekRound then
		Data = Entity:PeekRound()
	end

	return Data
end

-- Type check for the optional crate position the round data functions take
local function CheckPosition(Position)
	if Position ~= nil then CheckLuaType(Position, TYPE_NUMBER, 2) end
end

local function WrapTable(Table, Ignore, Checked)
	local Result = {}

	if not Checked then Checked = {} end
	if not Ignore then Ignore = {} end

	for K, V in pairs(Table) do
		if istable(V) then
			if not (Ignore[K] or Checked[V]) then
				Result[K]  = WrapTable(V, Ignore, Checked)
				Checked[V] = true
			end
		elseif not Ignore[K] then
			Result[K] = owrap(V)
		end
	end

	return Result
end

local function UnwrapTable(Table, Checked)
	local Result = {}

	if not Checked then Checked = {} end

	for K, V in pairs(Table) do
		if istable(V) then
			if not Checked[V] then
				Result[K]  = ounwrap(V) or UnwrapTable(V, Checked)
				Checked[V] = true
			end
		else
			Result[K] = ounwrap(V)
		end
	end

	return Result
end

local function OnRemove(Entity, Player)
	plyCount:free(Player, 1)

	instance.data.props.propList:unregister(Entity)
end

local function RegisterEntity(Entity)
	local Player = instance.player

	Entity:CallOnRemove("starfall_prop_delete", OnRemove, Player)

	plyCount:free(Player, -1)

	instance.data.props.propList:register(instance, Entity)
end

-- Prepare is for data that needs converting before it spawns, such as old engine IDs
local function CreateEntity(Pos, Ang, RawData, Class, ClassText, Prepare)
	local Player = instance.player

	if not hook.Run("CanTool", Player, { Hit = true, Entity = game.GetWorld() }, "acf_menu") then
		SF.Throw("No permission to spawn ACF components", 2)
	end

	CheckType(Pos, vec_meta)
	CheckType(Ang, ang_meta)
	CheckLuaType(RawData, TYPE_TABLE)

	local Position = SF.clampPos(vunwrap(Pos))
	local Angles   = aunwrap(Ang)
	local Data     = UnwrapTable(RawData)
	local Undo     = not instance.data.props.undo

	if Prepare then Prepare(Data) end

	local EntSuccess, Entity
	local ChipSuccess, ChipError = instance:runExternal(function()
		EntSuccess, Entity = Entities.Spawn(Class, Player, Position, Angles, Data, Undo)
	end)

	if not EntSuccess or not ChipSuccess then
		local ErrorText = tostring(ChipError or "No reason found.")
		if IsValid(Entity) then Entity:Remove() end
		SF.Throw("Unable to create ACF " .. ClassText .. " (" .. ErrorText .. ")", 2)

		return
	end

	plyBurst:use(Player, 1)
	plyCount:checkuse(Player, 1)

	RegisterEntity(Entity)

	return owrap(Entity)
end

--===============================================================================================--
-- General Functions (Shared)
--===============================================================================================--

--- Returns true if functions returning sensitive info are restricted to owned props
-- @shared
-- @return boolean True if restricted, False if not
function acf_library.infoRestricted()
	return ACF.RestrictInfo
end

--- Returns current ACF drag divisor
-- @shared
-- @return number The current drag divisor
function acf_library.dragDivisor()
	return ACF.DragDiv
end

--- Returns the effective armor given an armor value and hit angle
-- @shared
-- @param number Armor The nominal armor value
-- @param number Angle The hit angle
-- @return number The effective armor
function acf_library.effectiveArmor(armor, angle)
	CheckLuaType(armor, TYPE_NUMBER)
	CheckLuaType(angle, TYPE_NUMBER)

	return math.Round(armor / math.abs(math.cos(math.rad(math.min(angle, 89.999)))), 1)
end

--- Returns a list of every registered ACF ammo type
-- @server
-- @return table The list of ammo types
function acf_library.listAllAmmoTypes()
	local List   = Classes.GetSubtypeFQNs("ACF.Ammunition.BaseAmmo")
	local Result = {}

	for K, V in ipairs(List) do
		Result[K] = ACF.GetLegacyStyleClassName(V)
	end

	return Result
end

local function IsGroup(Class)
	return next(Classes.GetChildren(Class)) ~= nil
end

local function IsItem(Class)
	return not IsGroup(Class)
end

local function IsWeaponClass(Class)
	return Class.IsWeapon == true
end

local function IsWeaponItem(Class)
	return Class.IsWeaponOption == true
end

local function ListLegacyStyleNames(BaseFQN, Filter)
	local Result = {}

	for _, FQN in ipairs(Classes.GetSubtypeFQNs(BaseFQN)) do
		if not Filter or Filter(Classes.GetTypeByName(FQN)) then
			Result[#Result + 1] = ACF.GetLegacyStyleClassName(FQN)
		end
	end

	return Result
end

local function GetSpecs(BaseFQN, ID, Filter, Error)
	CheckLuaType(ID, TYPE_STRING)

	local Class = ACF.GetSubtypeByLegacyStyleName(BaseFQN, ID)

	if not Class or (Filter and not Filter(Class)) then SF.Throw(Error, 3) end

	return WrapTable(Class, Ignored)
end

--- Returns a list of every registered ACF engine class
-- @shared
-- @return table The list of engine classes
function acf_library.listAllEngineClasses()
	return ListLegacyStyleNames("ACF.Engines.BaseEngine", IsGroup)
end

--- Returns a list of every registered ACF engine
-- @shared
-- @return table The list of engines
function acf_library.listAllEngines()
	return ListLegacyStyleNames("ACF.Engines.BaseEngine", IsItem)
end

--- Returns a list of every registered ACF fuel type
-- @shared
-- @return table The list of fuel types
function acf_library.listAllFuelTypes()
	return ListLegacyStyleNames("ACF.FuelTypes.FuelType")
end

--- Returns a list of every registered ACF gearbox class
-- @shared
-- @return table The list of gearbox classes
function acf_library.listAllGearboxClasses()
	return ListLegacyStyleNames("ACF.Gearboxes.BaseGearbox", IsGroup)
end

--- Returns a list of every registered ACF gearbox
-- @shared
-- @return table The list of gearboxes
function acf_library.listAllGearboxes()
	return ListLegacyStyleNames("ACF.Gearboxes.BaseGearbox", IsItem)
end

--- Returns a list of every registered ACF weapon class
-- @shared
-- @return table The list of weapon classes
function acf_library.listAllWeaponClasses()
	return ListLegacyStyleNames("ACF.Guns.BaseGun", IsWeaponClass)
end

--- Returns a list of every registered ACF weapon
-- @shared
-- @return table The list of weapons
function acf_library.listAllWeapons()
	return ListLegacyStyleNames("ACF.Guns.BaseGun", IsWeaponItem)
end

--- Returns the specifications of an ACF ammo type
-- @param string id The ID of the ammo type you want to get the information from
-- @shared
-- @return table The specifications of the ammo
function acf_library.getAmmoTypeSpecs(id)
	return GetSpecs("ACF.Ammunition.BaseAmmo", id, nil, "Invalid ammo type ID, not found.")
end

--- Returns the specifications of an ACF engine class
-- @param string id The ID of the engine class you want to get the information from
-- @shared
-- @return table The specifications of the engine class
function acf_library.getEngineClassSpecs(id)
	return GetSpecs("ACF.Engines.BaseEngine", id, IsGroup, "Invalid engine class ID, not found.")
end

--- Returns the specifications of an ACF engine layout. Engines are sized when spawned and hold no size
--- or size-dependent stats. For backwards compatibility, old engine ID's (e.g. "5.7-V8") will work too.
-- @param string id The ID of the engine layout you want to get the information from
-- @shared
-- @return table The specifications of the engine layout
function acf_library.getEngineSpecs(id)
	local Legacy = ACF.ConvertLegacyEngine(id)

	return GetSpecs("ACF.Engines.BaseEngine", Legacy and Legacy.Type or id, IsItem, "Invalid engine ID, not found.")
end

--- Returns the specifications of an ACF fuel type
-- @param string id The ID of the fuel type you want to get the information from
-- @shared
-- @return table The specifications of the fuel type
function acf_library.getFuelTypeSpecs(id)
	return GetSpecs("ACF.FuelTypes.FuelType", id, nil, "Invalid fuel type ID, not found.")
end

--- Returns the specifications of an ACF gearbox class
-- @param string id The ID of the gearbox class you want to get the information from
-- @shared
-- @return table The specifications of the gearbox class
function acf_library.getGearboxClassSpecs(id)
	return GetSpecs("ACF.Gearboxes.BaseGearbox", id, IsGroup, "Invalid gearbox class ID, not found.")
end

--- Returns the specifications of an ACF gearbox
-- @param string id The ID of the gearbox you want to get the information from
-- @shared
-- @return table The specifications of the gearbox
function acf_library.getGearboxSpecs(id)
	return GetSpecs("ACF.Gearboxes.BaseGearbox", id, IsItem, "Invalid gearbox ID, not found.")
end

--- Returns the specifications of an ACF weapon class
-- @param string id The ID of the weapon class you want to get the information from
-- @shared
-- @return table The specifications of the weapon class
function acf_library.getWeaponClassSpecs(id)
	return GetSpecs("ACF.Guns.BaseGun", id, IsWeaponClass, "Invalid weapon class ID, not found.")
end

--- Returns the specifications of an ACF weapon
-- @param string id The ID of the weapon you want to get the information from
-- @shared
-- @return table The specifications of the weapon
function acf_library.getWeaponSpecs(id)
	return GetSpecs("ACF.Guns.BaseGun", id, nil, "Invalid weapon ID, not found.")
end

--===============================================================================================--
-- General Functions (Server only)
--===============================================================================================--

if SERVER then
	-- Chips written for the hand-written engines name one by its old ID or class. It spawns as the layout and
	-- size it became.
	local function ConvertLegacyEngine(Data)
		Data.Engine = ACF.ConvertLegacyEngine(Data.Engine) or Data.Engine
	end

	--- Creates an ACF ammo crate using the information from the data table argument
	-- @server
	-- @param Vector pos The position to create the crate at
	-- @param Angle ang The angle to create the crate at
	-- @param table data The data table to use
	-- @return Entity The created ammo crate
	function acf_library.createAmmo(pos, ang, data)
		CheckPerms(instance, nil, "acf.createAmmo")

		return CreateEntity(pos, ang, data, "acf_ammo", "Ammo Crate")
	end

	--- Creates an ACF engine using the information from the data table argument
	-- @server
	-- @param Vector pos The position to create the engine at
	-- @param Angle ang The angle to create the engine at
	-- @param table data The data table to use
	-- @return Entity The created engine
	function acf_library.createEngine(pos, ang, data)
		CheckPerms(instance, nil, "acf.createEngine")

		return CreateEntity(pos, ang, data, "acf_engine", "Engine", ConvertLegacyEngine)
	end

	--- Creates an ACF fuel tank using the information from the data table argument
	-- @server
	-- @param Vector pos The position to create the fuel tank at
	-- @param Angle ang The angle to create the fuel tank at
	-- @param table data The data table to use
	-- @return Entity The created fuel tank
	function acf_library.createFuelTank(pos, ang, data)
		CheckPerms(instance, nil, "acf.createFuelTank")

		return CreateEntity(pos, ang, data, "acf_fueltank", "Fuel Tank")
	end

	--- Creates an ACF gearbox using the information from the data table argument.
	-- Gear ratios are in the legacy format (Driven/Driver)
	-- @server
	-- @param Vector pos The position to create the gearbox at
	-- @param Angle ang The angle to create the gearbox at
	-- @param table data The data table to use
	-- @return Entity The created gearbox
	function acf_library.createGearbox(pos, ang, data)
		CheckPerms(instance, nil, "acf.createGearbox")

		return CreateEntity(pos, ang, data, "acf_gearbox", "Gearbox")
	end

	--- Creates an ACF weapon using the information from the data table argument
	-- @server
	-- @param Vector pos The position to create the weapon at
	-- @param Angle ang The angle to create the weapon at
	-- @param table data The data table to use
	-- @return Entity The created weapon
	function acf_library.createWeapon(pos, ang, data)
		CheckPerms(instance, nil, "acf.createWeapon")

		return CreateEntity(pos, ang, data, "acf_gun", "Weapon")
	end

	--- Deprecated. ACF does not multiply engine torque, so this always returns 1.
	-- @server
	-- @return number 1
	function acf_library.getTorqueMult()
		return 1
	end

	--- Returns true if This entity contains sensitive info and is not accessable to us
	-- @server
	-- @return boolean True if the entity contans sensitive info
	function ents_methods:acfIsInfoRestricted()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end

		return RestrictInfo(This)
	end

	--- Returns the full name of an ACF entity
	-- @server
	-- @return string The full name of the entity
	function ents_methods:acfName()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.Name or ""
	end

	--- Returns the short name of an ACF entity
	-- @server
	-- @return string The short name of the entity
	function ents_methods:acfNameShort()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.ShortName or ""
	end

	--- Returns the type of ACF entity
	-- @server
	-- @return string The type of the entity
	function ents_methods:acfType()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.EntType or ""
	end

	--- Returns the class of ACF entity
	-- @server
	-- @return string The class of the entity
	function ents_methods:acfClass()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.Class or ""
	end

	--- Returns true if the entity is an ACF engine
	-- @server
	-- @return boolean True if the entity is an ACF engine
	function ents_methods:acfIsEngine()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFEngine or false
	end

	--- Returns true if the entity is an ACF gearbox
	-- @server
	-- @return boolean True if the entity is an ACF gearbox
	function ents_methods:acfIsGearbox()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFGearbox or false
	end

	--- Returns true if the entity is an ACF gun
	-- @server
	-- @return boolean True if the entity is an ACF gun
	function ents_methods:acfIsGun()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFGun or false
	end

	--- Returns true if the entity is an ACF turret
	-- @server
	-- @return boolean True if the entity is an ACF turret
	function ents_methods:acfIsTurret()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFTurret or false
	end

	--- Returns true if the entity is an ACF ammo crate
	-- @server
	-- @return boolean True if the entity is an ACF ammo crate
	function ents_methods:acfIsAmmo()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFAmmo or false
	end

	--- Returns true if the entity is an ACF fuel tank
	-- @server
	-- @return boolean True if the entity is an ACF fuel tank
	function ents_methods:acfIsFuel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsACFFueltank or false
	end

	--- Returns the capacity of an acf ammo crate or fuel tank
	-- @server
	-- @return number The capacity of the entity
	function ents_methods:acfCapacity()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Capacity or 0
	end

	--- Returns the path of an ACF entity's sound
	-- @server
	-- @return string The sound path
	function ents_methods:acfSoundPath()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.SoundPath or ""
	end

	--- Returns true if the acf engine, fuel tank, or ammo crate is active
	-- @server
	-- @return boolean True if the entity is active
	function ents_methods:acfGetActive()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end
		if This.CanConsume then return This:CanConsume() end

		return (This.Active or This.Load) or false
	end

	--- Turns an ACF engine, ammo crate, or fuel tank on or off
	-- @param boolean on The new active state of the entity
	-- @server
	function ents_methods:acfSetActive(on)
		CheckType(self, ents_metatable)
		CheckLuaType(on, TYPE_BOOL)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Active", on)
	end

	--- Returns the current health of an entity
	-- @server
	-- @return number The entity's health
	function ents_methods:acfPropHealth()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Health = This.ACF.Health

		return Health and math.Round(Health, 2) or 0
	end

	--- Returns the max health of an entity
	-- @server
	-- @return number The entity's max health
	function ents_methods:acfPropHealthMax()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local MaxHealth = This.ACF.MaxHealth

		return MaxHealth and math.Round(MaxHealth, 2) or 0
	end

	--- Returns the current health percentage of an entity
	-- @server
	-- @return number The entity's percentage of health
	function ents_methods:acfPropHealthPercent()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local PercHealth = This.ACF.Health / This.ACF.MaxHealth

		return PercHealth and math.Round(PercHealth, 2) or 0
	end

	--- Returns the current health of a specific convex of an entity
	-- @server
	-- @param number convexid The convex ID
	-- @return number The convex's current health
	function ents_methods:acfConvexHealth(convexid)
		CheckType(self, ents_metatable)
		CheckLuaType(convexid, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return 0 end

		local Convex = MeshData.Convexes[math.floor(convexid)]
		if not Convex then return 0 end

		return math.Round(Convex.Health, 2)
	end

	--- Returns the max health of a specific convex of an entity
	-- @server
	-- @param number convexid The convex ID
	-- @return number The convex's max health
	function ents_methods:acfConvexHealthMax(convexid)
		CheckType(self, ents_metatable)
		CheckLuaType(convexid, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return 0 end

		local Convex = MeshData.Convexes[math.floor(convexid)]
		if not Convex then return 0 end

		return math.Round(Convex.MaxHealth, 2)
	end

	--- Returns the health percentage of a specific convex of an entity
	-- @server
	-- @param number convexid The convex ID
	-- @return number The convex's health as a fraction of its max health
	function ents_methods:acfConvexHealthPercent(convexid)
		CheckType(self, ents_metatable)
		CheckLuaType(convexid, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return 0 end

		local Convex = MeshData.Convexes[math.floor(convexid)]
		if not Convex or Convex.MaxHealth == 0 then return 0 end

		return math.Round(Convex.Health / Convex.MaxHealth, 2)
	end

	--- Returns the number of convexes of an entity
	-- @server
	-- @return number The number of convexes
	function ents_methods:acfConvexCount()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return 0 end

		return #MeshData.Convexes
	end

	--- Returns the material of a specific convex of an entity
	-- @server
	-- @param number convexid The convex ID
	-- @return string The convex's material
	function ents_methods:acfConvexMaterial(convexid)
		CheckType(self, ents_metatable)
		CheckLuaType(convexid, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return "" end

		local Convex = MeshData.Convexes[math.floor(convexid)]
		if not Convex then return "" end

		return Convex.Material or ""
	end

	--- Returns the materials of all convexes of an entity
	-- @server
	-- @return table The materials of each convex, indexed by convex ID
	function ents_methods:acfConvexMaterials()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsValid(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		local MeshData = This.ACF_Volumetric_Mesh
		if not MeshData then return {} end

		local Result = {}

		for ConvexID, Convex in ipairs(MeshData.Convexes) do
			Result[ConvexID] = Convex.Material or ""
		end

		return Result
	end

	--- Returns true if hitpos is on a clipped part of prop
	-- @param Vector hitpos The world hit position we want to check
	-- @server
	-- @return boolean Returns true if hitpos is inside a visclipped part of the entity
	function ents_methods:acfHitClip(hitpos)
		CheckType(self, ents_metatable)
		CheckType(hitpos, vec_meta)

		local This = unwrap(self)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		local Position = vunwrap(hitpos)

		return ACF.CheckClips(This, Position)
	end

	--- Returns the ACF links associated with the entity
	-- @server
	-- @return table The ACF links
	function ents_methods:acfLinks()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		local Result = {}
		local Count  = 0

		for Entity in pairs(ACF.GetLinkedEntities(This)) do
			Count = Count + 1

			Result[Count] = wrap(Entity)
		end

		return Result
	end

	--- Perform ACF links
	-- @param Entity target The entity to get linked to
	-- @param boolean notify If set, a notification will be sent to the player
	-- @server
	-- @return boolean The result of the operation
	-- @return string The result message
	function ents_methods:acfLinkTo(target, notify)
		if not ACF.AllowDynamicLinking then
			if notify then
				Notify.EntityWarningToPlayer(unwrap(target), instance.player, "Dynamic linking has been disabled on this server.")
			end

			return false, "Dynamic linking has been disabled on this server."
		end

		CheckType(self, ents_metatable)
		CheckType(target, ents_metatable)
		CheckPerms(instance, nil, "entities.acfLinkTo")

		local This = unwrap(self)
		local Target = unwrap(target)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if not ACF.Check(Target) then SF.Throw("Invalid Link Entity", 2) end
		if RestrictInfo(This) then SF.Throw("You don't have permission to link this entity to something", 2) end
		if RestrictInfo(Target) then SF.Throw("You don't have permission to link something to this entity", 2) end
		if not isfunction(This.Link) then SF.Throw("Entity does not support linking", 2) end

		CheckPerms(instance, This, "entities.acf")
		CheckPerms(instance, Target, "entities.acf")

		local Success, Message = This:Link(Target, true)

		if notify then
			if Success then
				Notify.EntityNoticeToPlayer(Target, instance.player, Message)
			else
				Notify.EntityWarningToPlayer(Target, instance.player, Message)
			end
		end

		return Success, Message
	end

	--- Perform ACF unlinks
	-- @server
	-- @return boolean The result of the operation
	-- @return string The result message
	function ents_methods:acfUnlinkFrom(target, notify)
		CheckType(self, ents_metatable)
		CheckType(target, ents_metatable)

		local This = unwrap(self)
		local Target = unwrap(target)

		if not ACF.Check(This) then SF.Throw("Entity is not valid", 2) end
		if not ACF.Check(Target) then SF.Throw("Invalid Link Entity", 2) end
		if RestrictInfo(This) then SF.Throw("You don't have permission to unlink this entity from something", 2) end
		if RestrictInfo(Target) then SF.Throw("You don't have permission to unlink something from this entity", 2) end
		if not isfunction(This.Unlink) then SF.Throw("Entity does not support unlinking", 2) end

		CheckPerms(instance, This, "entities.acf")
		CheckPerms(instance, Target, "entities.acf")

		local Success, Message = This:Unlink(Target)

		if notify then
			if Success then
				Notify.EntityNoticeToPlayer(Target, instance.player, Message)
			else
				Notify.EntityWarningToPlayer(Target, instance.player, Message)
			end
		end

		return Success, Message
	end

	--===============================================================================================--
	-- Mobility Functions
	--===============================================================================================--

	--- Returns true if an ACF engine is electric
	-- @server
	-- @return boolean True if the engine is electric
	function ents_methods:acfIsElectric()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.IsElectric or false
	end

	--- Returns the torque in N⋅m of an ACF engine
	-- @server
	-- @return number The torque in N⋅m
	function ents_methods:acfMaxTorque()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakTorque or 0
	end

	--- Returns the power in kW of an ACF engine
	-- @server
	-- @return number The power in kW
	function ents_methods:acfMaxPower()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakPower and math.Round(This.PeakPower) or 0
	end

	--- Deprecated. Returns the torque in N⋅m of an ACF engine. Use Entity:acfMaxTorque() instead.
	-- @server
	-- @return number The torque in N⋅m
	function ents_methods:acfMaxTorqueWithFuel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakTorque or 0
	end

	--- Deprecated. Returns the power in kW of an ACF engine. Use Entity:acfMaxPower() instead.
	-- @server
	-- @return number The power in kW
	function ents_methods:acfMaxPowerWithFuel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakPower and math.Round(This.PeakPower) or 0
	end

	--- Returns the idle rpm of an ACF engine
	-- @server
	-- @return number The idle rpm
	function ents_methods:acfIdleRPM()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.IdleRPM or 0
	end

	--- Returns the powerband min and max of an ACF Engine
	-- @server
	-- @return number The powerband min
	-- @return number The powerband max
	function ents_methods:acfPowerband()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0, 0 end

		return This.PeakMinRPM or 0, This.PeakMaxRPM or 0
	end

	--- Returns the powerband min of an ACF engine
	-- @server
	-- @return number The powerband min
	function ents_methods:acfPowerbandMin()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakMinRPM or 0
	end

	--- Returns the powerband max of an ACF engine
	-- @server
	-- @return number The powerband max
	function ents_methods:acfPowerbandMax()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.PeakMaxRPM or 0
	end

	--- Returns the redline rpm of an ACF engine
	-- @server
	-- @return number The redline rpm
	function ents_methods:acfRedline()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.LimitRPM or 0
	end

	--- Returns the current rpm of an ACF engine
	-- @server
	-- @return number The current rpm
	function ents_methods:acfRPM()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local RPM = This.FlyRPM

		return RPM and math.floor(RPM) or 0
	end

	--- Returns the current torque of an ACF engine
	-- @server
	-- @return number The current torque, in N⋅m
	function ents_methods:acfTorque()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Torque = This.Torque

		return Torque and math.floor(Torque) or 0
	end

	--- Returns the inertia of an ACF engine's flywheel
	-- @server
	-- @return number The flywheel inertia
	-- TODO: units?
	function ents_methods:acfFlyInertia()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Inertia or 0
	end

	--- Returns the mass of an ACF engine's flywheel
	-- @server
	-- @return number The flywheel mass
	-- TODO: units?
	function ents_methods:acfFlyMass()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.FlywheelMass or 0
	end

	--- Returns the power at a specified RPM, of an ACF engine
	-- @server
	-- @return number The power at the specified RPM, in kW
	function ents_methods:acfPowerRPM(n)
		CheckType(self, ents_metatable)
		CheckLuaType(n, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.IsACFEngine then return 0 end

		local Idle = This.IdleRPM
		local Redline = This.LimitRPM

		if n < 0 or n > Redline then return 0 end

		local PeakTorque = This.PeakTorqueHeld
		local Percent = math.Remap(n, Idle, Redline, 0, 1)
		local Power = (ACF.GetTorque(This.TorqueCurve, Percent) * PeakTorque * n) / 9548.8

		return Power
	end

	--- Returns the torque at a specified RPM, of an ACF engine
	-- @server
	-- @return number The torque at the specified RPM, in N/m
	function ents_methods:acfTorqueRPM(n)
		CheckType(self, ents_metatable)
		CheckLuaType(n, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.IsACFEngine then return 0 end

		local Idle = This.IdleRPM
		local Redline = This.LimitRPM

		if n < 0 or n > Redline then return 0 end

		local PeakTorque = This.PeakTorqueHeld
		local Percent = math.Remap(n, Idle, Redline, 0, 1)
		local Torque = ACF.GetTorque(This.TorqueCurve, Percent) * PeakTorque

		return Torque
	end

	--- Returns the current power of an ACF engine
	-- @server
	-- @return number The current power, in kW
	function ents_methods:acfPower()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.Torque then return 0 end
		if not This.FlyRPM then return 0 end

		return math.floor(This.Torque * This.FlyRPM / 9548.8)
	end

	-- Returns the RPM at the peak power of an ACF engine
	-- @server
	-- @return number The RPM at peak power, in kW
	function ents_methods:acfPeakPowerRPM()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.PeakPowerRPM then return 0 end

		return math.Round(This.PeakPowerRPM)
	end

	-- Returns the RPM at the peak torque of an ACF engine
	-- @server
	-- @return number The RPM at peak torque, in N/m
	function ents_methods:acfPeakTorqueRPM()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.PeakTqRPM then return 0 end

		return math.Round(This.PeakTqRPM)
	end

	--- Returns true if the RPM of an ACF engine is inside the powerband
	-- @server
	-- @return boolean True if the RPM is inside the powerband
	function ents_methods:acfInPowerband()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end
		if not This.FlyRPM then return false end

		local PowerbandMin = This.PeakMinRPM
		local PowerbandMax = This.PeakMaxRPM

		if not PowerbandMin then return false end
		if not PowerbandMax then return false end
		if This.FlyRPM < PowerbandMin then return false end
		if This.FlyRPM > PowerbandMax then return false end

		return true
	end

	--- Returns the throttle value
	-- @server
	-- @return number The throttle value
	function ents_methods:acfGetThrottle()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Throttle = This.Throttle

		return Throttle and Throttle * 100 or 0
	end

	--- Sets the throttle value for an ACF engine
	-- @server
	-- @param number The throttle value
	function ents_methods:acfSetThrottle(throttle)
		CheckType(self, ents_metatable)
		CheckLuaType(throttle, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Throttle", throttle)
	end

	--- Returns the current gear for an ACF gearbox
	-- @server
	-- @return number The current gear
	function ents_methods:acfGear()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Gear or 0
	end

	--- Returns the number of gears for an ACF gearbox
	-- @server
	-- @return number The number of gears
	function ents_methods:acfNumGears()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.GearCount or 0
	end

	--- Returns the final ratio for an ACF gearbox, in the legacy format (Driven/Driver)
	-- @server
	-- @return number The final ratio
	function ents_methods:acfFinalRatio()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.FinalDrive or 0
	end

	--- Returns the total ratio (current gear * final) for an ACF gearbox, in the legacy format (Driven/Driver)
	-- @server
	-- @return number The total ratio
	function ents_methods:acfTotalRatio()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.GearRatio or 0
	end

	--- Returns the max torque for an ACF gearbox
	-- @server
	-- @return number The max torque, in N⋅m
	function ents_methods:acfTorqueRating()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.MaxTorque or 0
	end

	--- Returns whether an ACF gearbox is dual clutch
	-- @server
	-- @return boolean True if the gearbox is dual clutch
	function ents_methods:acfIsDual()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.DualClutch or false
	end

	--- Returns the time in ms an ACF gearbox takes to change gears
	-- @server
	-- @return number The shift time
	function ents_methods:acfShiftTime()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Time = This.SwitchTime

		return Time and Time * 1000 or 0
	end

	--- Returns true if an ACF gearbox is in gear
	-- @server
	-- @return boolean True if the gearbox is in gear
	function ents_methods:acfInGear()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.InGear or false
	end

	--- Returns the ratio for a specified gear of an ACF gearbox, in the legacy format (Driven/Driver)
	-- @server
	-- @param number gear The gear
	-- @return number The ratio
	function ents_methods:acfGearRatio(gear)
		CheckType(self, ents_metatable)
		CheckLuaType(gear, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.Gears then return 0 end

		return This.Gears[math.floor(gear)] or 0
	end

	--- Returns whether the Ratio output and CVT Ratio input of a gearbox use realistic ratios (Driver/Driven).
	-- Functions always use legacy ratios (Driven/Driver)
	-- @server
	-- @return boolean True if its wires use realistic ratios
	function ents_methods:acfIsRealisticRatio()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.GearboxRealisticRatio
	end

	--- Returns the current torque output for an ACF gearbox
	-- @server
	-- @return number The current torque output, in N⋅m
	function ents_methods:acfTorqueOut()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return math.min(This.TotalReqTq or 0, This.MaxTorque or 0) / (This.GearRatio or 1)
	end

	--- Sets the gear ratio of a CVT, set to 0 to use built-in algorithm
	-- @server
	-- @param number ratio The gear ratio, in the legacy format (Driven/Driver)
	function ents_methods:acfCVTRatio(ratio)
		CheckType(self, ents_metatable)
		CheckLuaType(ratio, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end
		if not This.CVT then return end

		CheckPerms(instance, This, "entities.acf")

		This:SetCVTRatio(math.Clamp(ratio, 0, 1))
	end

	--- Sets the current gear for an ACF gearbox
	-- @server
	-- @param number gear The gear to set
	function ents_methods:acfShift(gear)
		CheckType(self, ents_metatable)
		CheckLuaType(gear, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Gear", gear)
	end

	--- Cause an ACF gearbox to shift up
	-- @server
	function ents_methods:acfShiftUp()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Gear Up", true) --doesn't need to be toggled off
	end

	--- Cause an ACF gearbox to shift down
	-- @server
	function ents_methods:acfShiftDown()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Gear Down", true) --doesn't need to be toggled off
	end

	--- Sets the brakes for an ACF gearbox
	-- @server
	-- @param number brake The brake torque on each wheel, in Nm
	function ents_methods:acfBrake(brake)
		CheckType(self, ents_metatable)
		CheckLuaType(brake, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Brake", brake)
	end

	--- Sets the left brakes for an ACF gearbox
	-- @server
	-- @param number brake The brake torque on each wheel, in Nm
	function ents_methods:acfBrakeLeft(brake)
		CheckType(self, ents_metatable)
		CheckLuaType(brake, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Left Brake", brake)
	end

	--- Sets the right brakes for an ACF gearbox
	-- @server
	-- @param number brake The brake torque on each wheel, in Nm
	function ents_methods:acfBrakeRight(brake)
		CheckType(self, ents_metatable)
		CheckLuaType(brake, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Right Brake", brake)
	end

	--- Sets the clutch for an ACF gearbox
	-- @server
	-- @param number clutch The clutch value to set
	function ents_methods:acfClutch(clutch)
		CheckType(self, ents_metatable)
		CheckLuaType(clutch, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Clutch", clutch)
	end

	--- Sets the left clutch for an ACF gearbox
	-- @server
	-- @param number clutch The clutch value to set
	function ents_methods:acfClutchLeft(clutch)
		CheckType(self, ents_metatable)
		CheckLuaType(clutch, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Left Clutch", clutch)
	end

	--- Sets the right clutch for an ACF gearbox
	-- @server
	-- @param number clutch The clutch value to set
	function ents_methods:acfClutchRight(clutch)
		CheckType(self, ents_metatable)
		CheckLuaType(clutch, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Right Clutch", clutch)
	end

	--- Sets the steer ratio for an ACF gearbox
	-- @server
	-- @param number rate The steer ratio to set
	function ents_methods:acfSteerRate(rate)
		CheckType(self, ents_metatable)
		CheckLuaType(rate, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Steer Rate", rate)
	end

	--- Applies gear hold for an automatic ACF gearbox
	-- @server
	-- @param boolean hold The gear to hold
	function ents_methods:acfHoldGear(hold)
		CheckType(self, ents_metatable)
		CheckLuaType(hold, TYPE_BOOL)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Hold Gear", hold)
	end

	--- Sets the shift point scaling for an automatic ACF gearbox
	-- @server
	-- @param number scale The shift point scaling to set
	function ents_methods:acfShiftPointScale(scale)
		CheckType(self, ents_metatable)
		CheckLuaType(scale, TYPE_NUMBER)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Shift Speed Scale", scale)
	end

	--- Sets the ACF fuel tank refuel duty status, which supplies fuel to other fuel tanks
	-- @server
	-- @param boolean status The refuel duty status to set
	function ents_methods:acfRefuelDuty(on)
		CheckType(self, ents_metatable)
		CheckLuaType(on, TYPE_BOOL)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Refuel Duty", on)
	end

	--- Returns the remaining liters or kilowatt hours of fuel in an ACF fuel tank or engine
	-- @server
	-- @return number The remaining fuel
	function ents_methods:acfFuel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if This.Amount then return math.Round(This.Amount, 2) end

		local Source = ACF.GetLinkSource(This:GetClass(), "FuelTanks")

		if not Source then return 0 end

		local Fuel = 0

		for Tank in pairs(Source(This)) do
			Fuel = Fuel + Tank.Amount
		end

		return math.Round(Fuel, 2)
	end

	--- Returns the amount of fuel in an ACF fuel tank or linked to an engine as a fraction of capacity, 0 to 1
	-- @server
	-- @return number The fuel percentage
	function ents_methods:acfFuelLevel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if This.Capacity then
			return math.Round((This.Amount or 0) / This.Capacity, 2)
		end

		local Source = ACF.GetLinkSource(This:GetClass(), "FuelTanks")

		if not Source then return 0 end

		local Capacity = 0
		local Fuel     = 0

		for Tank in pairs(Source(This)) do
			Capacity = Capacity + Tank.Capacity
			Fuel = Fuel + Tank.Amount
		end

		if Capacity == 0 then return 0 end -- No tanks linked

		return math.Round(Fuel / Capacity, 2)
	end

	--- Returns the current fuel consumption in liters per minute or kilowatts of an engine
	-- @server
	-- @return number The fuel consumption
	function ents_methods:acfFuelUse()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.GetConsumption then return 0 end

		return This.FuelUsage or 0 -- Last tick's burn rate, already per minute
	end

	--- Returns the fuel consumption of an engine at peak power, for the fuel type it is currently using: liters
	--- per minute, or kWh per minute from a battery
	-- @server
	-- @return number The peak fuel consumption
	function ents_methods:acfPeakFuelUse()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.GetPeakConsumption then return 0 end

		return This:GetPeakConsumption() * 60
	end

	--- returns any wheels linked to This engine/gearbox or child gearboxes
	-- @server
	-- @return table The wheels
	function ents_methods:acfGetLinkedWheels()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		local Wheels = {}
		local Count = 0

		for Wheel in pairs(GetLinkedWheels(This)) do
			Count = Count + 1
			Wheels[Count] = wrap(Wheel)
		end

		return Wheels
	end

	--- Returns true if the ACF gun is ready to fire
	-- @server
	-- @return boolean True if the gun is ready to fire
	function ents_methods:acfReady()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.State == "Loaded"
	end

	--- Returns a string with the current state of the entity
	-- @server
	-- @return string The current state
	function ents_methods:acfState()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This.State or ""
	end

	--- Returns time to next shot of an ACF weapon
	-- @server
	-- @return number The time to next shot
	function ents_methods:acfReloadTime()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if This.State == "Loaded" then return 0 end

		return GetReloadTime(This)
	end

	--- Returns number between 0 and 1 which represents reloading progress of an ACF weapon. Useful for progress bars
	-- @server
	-- @return number The reloading progress
	function ents_methods:acfReloadProgress()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end
		if not This.NextFire then return This.State == "Loaded" and 1 or 0 end

		return math.Clamp(1 - (This.NextFire - Clock.CurTime) / GetReloadTime(This), 0, 1)
	end

	--- Returns time it takes for an ACF weapon to reload magazine
	-- @server
	-- @return number The reload time
	function ents_methods:acfMagReloadTime()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.MagReload or 0
	end

	--- Returns the magazine size for an ACF gun, or the rounds it can currently fire if it has no magazine (belt feds, single-shot)
	-- @server
	-- @return number The magazine size
	function ents_methods:acfMagSize()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.MagSize or This.CurrentShot or 0
	end

	--- Returns the spread for an ACF gun or flechette ammo
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The spread
	function ents_methods:acfSpread(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Spread = (This.GetSpread and This:GetSpread()) or This.Spread or 0
		local BulletData = GetBulletData(This, position)

		if BulletData and BulletData.AmmoType == "ACF.Ammunition.FL" then -- TODO: Replace this hardcoded bit
			return Spread + (BulletData.FlechetteSpread or 0)
		end

		return Spread
	end

	--- Returns true if an ACF gun is reloading
	-- @server
	-- @return boolean True if the gun is reloading
	function ents_methods:acfIsReloading()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return false end

		return This.State == "Loading"
	end

	--- Returns the rate of fire of an acf gun
	-- @server
	-- @return number The rate of fire
	function ents_methods:acfFireRate()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Time = This.ReloadTime

		return Time and math.Round(60 / Time, 2) or 0
	end

	--- Returns the number of rounds left in a magazine for an ACF gun
	-- @server
	-- @return number The number of rounds left
	function ents_methods:acfMagRounds()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.CurrentShot or 0
	end

	--- Sets the firing state of an ACF weapon
	-- @server
	-- @param boolean state The firing state
	function ents_methods:acfFire(fire)
		CheckType(self, ents_metatable)
		CheckLuaType(fire, TYPE_BOOL)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Fire", fire)
	end

	--- Causes an ACF weapon to unload
	-- @server
	function ents_methods:acfUnload()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Unload", true)
	end

	--- Causes an ACF weapon to reload
	-- @server
	function ents_methods:acfReload()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:TriggerInput("Reload", true)
	end

	--- Returns the rounds left in an acf ammo crate
	-- @server
	-- @return number The number of rounds left
	function ents_methods:acfRounds()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Ammo or 0
	end

	--- Returns the type of weapon the ammo in an ACF ammo crate loads into
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return string The type of weapon
	function ents_methods:acfRoundType(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		local BulletData = GetBulletData(This, position)

		return ACF.GetLegacyStyleClassName(BulletData and BulletData.WeaponType or "")
	end

	--- Returns the BulletData table of the ammo in an ACF ammo crate
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return table The BulletData table
	function ents_methods:acfBulletData(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		local BulletData = GetBulletData(This, position)

		return BulletData and shallowCopy(BulletData) or {}
	end

	--- Returns a table containing the missile's data
	-- @server
	-- @return table The table containing the missile's data
	function ents_methods:acfMissileData()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		if not This.IsACFMissile then return {} end

		return {
			ShortName = This.ShortName,
			EntType = This.EntType,
			Caliber = This.Caliber,
			SeekCone = This.SeekCone,
			ViewCone = This.ViewCone,
			DragCoef = This.DragCoef,
			MaxThrust = This.MaxThrust,
			FuelConsumption = This.FuelConsumption,
			StarterPercent = This.StarterPercent,
			FinMultiplier = This.FinMultiplier,
			GLimit = This.GLimit,
			MaxLength = This.MaxLength,
			Agility = This.Agility,
			ProjMass = This.ProjMass,
			PropMass = This.PropMass,
			Mass = This.Mass,
			AreaOfInertia = This.AreaOfInertia,
			Inertia = This.Inertia,
			Length = This.Length,
			TorqueMul = This.TorqueMul,
			ControlSurfMul = This.ControlSurfMul
		}
	end

	--- Returns the type of ammo in a crate or gun
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return string The type of ammo
	function ents_methods:acfAmmoType(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		local BulletData = GetBulletData(This, position)

		return ACF.GetLegacyStyleClassName(BulletData and BulletData.AmmoType or "")
	end

	--- Returns the rounds left in an ammo crate by position in its list
	-- @server
	-- @return table The rounds left of each kind, top of the list first
	function ents_methods:acfRoundCounts()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and This.IsACFAmmo) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return {} end

		return This:GetPositionCounts()
	end

	--- Returns the type of ammo that will leave an ammo crate next
	-- @server
	-- @return string The type of ammo
	function ents_methods:acfNextRoundType()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and This.IsACFAmmo) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return "" end

		return This:GetNextAmmoType()
	end

	--- Limits an ammo crate to feeding the round at one position in its list
	-- @param number position The position to feed, top of the list is 1, 0 lets it feed all of them
	-- @server
	function ents_methods:acfSetRoundFilter(position)
		CheckType(self, ents_metatable)
		CheckLuaType(position, TYPE_NUMBER)

		local This = unwrap(self)

		if not (IsACFEntity(This) and This.IsACFAmmo) then SF.Throw("Entity is not valid", 2) end

		CheckPerms(instance, This, "entities.acf")

		This:SetPositionFilter(position)
	end

	--- Returns the caliber of an ammo or gun
	-- @server
	-- @return number The caliber
	function ents_methods:acfCaliber()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Caliber or 0
	end

	--- Returns the muzzle velocity of the ammo in a crate or gun
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The muzzle velocity
	function ents_methods:acfMuzzleVel(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)
		local MuzzleVel  = BulletData and BulletData.MuzzleVel

		return MuzzleVel and MuzzleVel * ACF.Scale or 0
	end

	--- Returns the mass of the projectile in a crate or gun
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The projectile mass
	function ents_methods:acfProjectileMass(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)

		return BulletData and BulletData.ProjMass or 0
	end

	--- Returns the drag coef of the ammo in a crate or gun
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The drag coef
	function ents_methods:acfDragCoef(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)
		local DragCoef   = BulletData and BulletData.DragCoef

		return DragCoef and DragCoef / ACF.DragDiv or 0
	end

	--- Returns the fin multiplier of the ammo in a crate or launcher
	-- @server
	-- @return number The fin multiplier
	function ents_methods:acfFinMul()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.FinMultiplier or 0
	end

	--- Returns the weight of the missile in a crate or rack
	-- @server
	-- @return number The weight of the missile
	function ents_methods:acfMissileWeight()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.ForcedMass or 0
	end

	-- Returns the length of the missile in a crate or rack
	-- @server
	-- @return number The length of the missile
	function ents_methods:acfMissileLength()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.Length or 0
	end

	--- Returns the number of projectiles in a flechette round
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The number of projectiles
	function ents_methods:acfFLSpikes(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)

		return BulletData and BulletData.Flechettes or 0
	end

	--- Returns the mass of a single spike in a FL round in a crate or gun
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The mass of a single spike
	function ents_methods:acfFLSpikeMass(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)

		return BulletData and BulletData.FlechetteMass or 0
	end

	--- Returns the radius of the spikes in a flechette round in mm
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The radius of the spikes
	function ents_methods:acfFLSpikeRadius(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)
		local Radius     = BulletData and BulletData.FlechetteRadius

		return Radius and math.Round(Radius * 10, 2) or 0
	end

	--- Returns the penetration of an AP, APHE, or HEAT round
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The penetration
	function ents_methods:acfPenetration(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)
		local AmmoType   = BulletData and Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", BulletData.AmmoType)

		if not AmmoType then return 0 end

		local DisplayData = AmmoType:GetDisplayData(BulletData)
		local MaxPen      = DisplayData and DisplayData.MaxPen

		return MaxPen and math.Round(MaxPen, 2) or 0
	end

	--- Returns the blast radius of an HE, APHE, or HEAT round
	-- @param number? position Position in an ammo crate's list to read, top is 1. Omitted or 0 reads the round it feeds next
	-- @server
	-- @return number The blast radius
	function ents_methods:acfBlastRadius(position)
		CheckType(self, ents_metatable)
		CheckPosition(position)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local BulletData = GetBulletData(This, position)
		local AmmoType   = BulletData and Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", BulletData.AmmoType)

		if not AmmoType then return 0 end

		local DisplayData = AmmoType:GetDisplayData(BulletData)
		local Radius      = DisplayData and DisplayData.BlastRadius

		return Radius and math.Round(Radius, 2) or 0
	end

	--- Returns the number of rounds in active ammo crates linked to an ACF weapon
	-- @server
	-- @return number The number of rounds
	function ents_methods:acfAmmoCount()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Source = ACF.GetLinkSource(This:GetClass(), "Crates")

		if not Source then return 0 end

		local Count = 0

		for Crate in pairs(Source(This)) do
			if Crate:CanConsume() then
				Count = Count + Crate.Ammo
			end
		end

		return Count
	end

	--- Returns the number of rounds in all ammo crates linked to an ACF weapon
	-- @server
	-- @return number The number of rounds
	function ents_methods:acfTotalAmmoCount()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		local Source = ACF.GetLinkSource(This:GetClass(), "Crates")

		if not Source then return 0 end

		local Count = 0

		for Crate in pairs(Source(This)) do
			Count = Count + Crate.Ammo
		end

		return Count
	end

	--- Disables the rev limiter on an ACF engine
	-- @server
	function ents_methods:acfDisableRevLimiter(bool)
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not IsACFEntity(This) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		This.revLimiterEnabled = not tobool(bool)
	end

	--===============================================================================================--
	-- Turret Functions
	--===============================================================================================--

	-- Getters

	--- Returns the turret's current angle, relative to home
	-- @server
	-- @return number The turret's current angle, relative to home, in degrees
	function ents_methods:acfGetTurretAngle()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return math.Round(-This.CurrentAngle, 4)
	end

	--- Returns the turret's rotator
	-- @server
	-- @return Entity The turret's rotator
	function ents_methods:acfGetTurretRotator()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return IsValid(This.Rotator) and wrap(This.Rotator) or nil
	end

	--- Returns the gyroscope linked to the turret
	-- @server
	-- @return Entity? The gyroscope linked to the turret, if available, nil if not
	function ents_methods:acfGetTurretGyro()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		local Gyro = This:ACF_GetUserVar("Gyro")

		return IsValid(Gyro) and wrap(Gyro) or nil
	end

	--- Returns the motor linked to the turret
	-- @server
	-- @return Entity? The motor linked to the turret, if available, nil if not
	function ents_methods:acfGetTurretMotor()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		local Motor = This:ACF_GetUserVar("Motor")

		return IsValid(Motor) and wrap(Motor) or nil
	end

	--- Returns the turret's current loaded mass, in kg
	-- @server
	-- @return number The turret's current loaded mass, in kg
	function ents_methods:acfGetTurretMass()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return math.Round(This.TurretData.TotalMass, 2)
	end

	--- Returns the turret's mass center
	-- @server
	-- @return Vector The turret's mass center, local to the turret
	function ents_methods:acfGetTurretMassCenter()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end
		if not IsValid(This.Rotator) then return end

		CheckPerms(instance, This, "entities.acf")

		return This:WorldToLocal(This.Rotator:LocalToWorld(This.TurretData.LocalCoM))
	end

	--- Returns the turret's current slew rate, in degrees/second
	-- @server
	-- @return number The turret's current slew rate, in degrees/second
	function ents_methods:acfGetTurretSlewRate()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return math.Round(This.SlewRate / Clock.DeltaTime, 2)
	end

	--- Returns the turret's maximum slew rate, in degrees/second
	-- @server
	-- @return number The turret's maximum slew rate, in degrees/second
	function ents_methods:acfGetTurretMaxSlewRate()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return math.Round(This.MaxSlewRate, 2)
	end

	--- Returns the turret's slew acceleration, in degrees/second ^ 2
	-- @server
	-- @return number The turret's slew acceleration, in degrees/second ^ 2
	function ents_methods:acfGetTurretSlewAccel()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		return math.Round(This.SlewAccel, 4)
	end

	--- Returns whether or not the turret is stabilized, and by how much
	-- @server
	-- @return boolean If the turret is stabilized or not
	-- @return number Percentage of stabilization (0-1)
	function ents_methods:acfGetTurretStabilization()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		local Stabilized = This.Stabilized

		return Stabilized, Stabilized and This.StabilizeAmount or 0
	end

	--- Returns the turret's data
	-- @server
	-- @return table The turret's data
	function ents_methods:acfGetTurretData()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		local td = This.TurretData
		local Data = {
			MaxSlewRate		= math.Round(This.MaxSlewRate, 2),
			SlewAccel		= math.Round(This.SlewAccel, 4),
			Angle			= -This.CurrentAngle,
			RingSize		= td.RingSize,
			Teeth			= td.Teeth,

			Stabilized		= This.Stabilized,
			StabilizeAmount	= This.StabilizeAmount,

			HasArc			= This.HasArc,
			Minimum			= This.MinDeg,
			Maximum			= This.MaxDeg,

			TotalMass		= td.TotalMass,
			LocalMassCenter	= IsValid(This.Rotator) and This:WorldToLocal(This.Rotator:LocalToWorld(This.TurretData.LocalCoM)) or Vector(),

			Motor			= IsValid(This:ACF_GetUserVar("Motor")) and wrap(This:ACF_GetUserVar("Motor")) or nil,
			Gyro			= IsValid(This:ACF_GetUserVar("Gyro")) and wrap(This:ACF_GetUserVar("Gyro")) or nil,
		}

		return Data
	end

	--- Returns the turret motor's data
	-- @server
	-- @return table The turret motor's data
	function ents_methods:acfGetTurretMotorData()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This:GetClass() == "acf_turret_motor")) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		local Data = {
			Torque		= This.Torque,
			Speed		= This.Speed,
			CompSize	= This.CompSize,
			Teeth		= This.Teeth
		}

		return Data
	end

	--- Returns if the gyroscope is dual or not
	-- @server
	-- @return boolean Whether or not the gyroscope is dual
	function ents_methods:acfIsGyroDual()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and This:GetClass() == "acf_turret_gyro") then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return 0 end

		return This.IsDual
	end

	-- Setters

	--- Returns the turret to home (0 degrees), disabling any active stabilization
	-- @server
	function ents_methods:acfCenterTurret()
		CheckType(self, ents_metatable)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:InputDirection(0)
	end

	--- Makes the turret attempt to aim at the input degree, disabling any active stabilization
	-- @server
	-- @param number degree The degree relative to home angle for the turret to attempt to aim at
	function ents_methods:acfSetTurretDegree(degree)
		CheckType(self, ents_metatable)
		CheckLuaType(degree, TYPE_NUMBER)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:InputDirection(degree)
	end

	--- Makes the turret attempt to aim at the input angle, enabling any active stabilization
	-- @server
	-- @param Angle degree The angle for the turret to attempt to aim at
	function ents_methods:acfSetTurretAngle(angle)
		CheckType(self, ents_metatable)
		CheckType(angle, ang_meta)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:InputDirection(Angle(angle[1], angle[2], angle[3]))
	end

	--- Makes the turret attempt to aim at the input position, enabling any active stabilization
	-- @server
	-- @param Vector position The position for the turret to attempt to aim at
	function ents_methods:acfSetTurretTargetPosition(position)
		CheckType(self, ents_metatable)
		CheckType(position, vec_meta)

		local This = unwrap(self)

		if not (IsACFEntity(This) and (This.IsACFTurret or false)) then SF.Throw("Entity is not valid", 2) end
		if RestrictInfo(This) then return end

		CheckPerms(instance, This, "entities.acf")

		This:InputDirection(Vector(position[1], position[2], position[3]))
	end

	end

if CLIENT then
	local Optics  = ACF.Optics
	local Flagged = {} -- Optic controllers this chip set a flag on, which lose their flags when it is removed

	instance:AddHook("deinitialize", function()
		for Optic in pairs(Flagged) do Optics.ClearChipFlags(Optic) end
	end)

	--- @return boolean # Whether this is a chip of the optic controller's owner running on their own client, the only one allowed to control it
	local function IsOwnOptic(Optic)
		if not (IsValid(Optic) and Optic:GetClass() == "acf_optic_controller") then SF.Throw("Entity is not a valid ACF optic controller", 3) end

		return instance.player == LocalPlayer() and SF.Permissions.getOwner(Optic) == instance.player
	end

	-- The view the owner's camera shows through the controller's optic, nil while it looks elsewhere
	local function GetOpticView(Optic)
		if not IsOwnOptic(Optic) then return end

		local View = Optics.GetCameraView()

		return View and View.Controller == Optic and View:GetOptic() and View or nil
	end

	local function SetInput(Optic, Name, Value)
		if not IsOwnOptic(Optic) then return false end

		Optics.SendInput(Optic, Name, Value)

		return true
	end

	local function SetFlag(Optic, Name, Value)
		if not IsOwnOptic(Optic) then return false end

		Optics.SetChipFlag(Optic, Name, Value)
		Flagged[Optic] = true

		return true
	end

	--- Sets an ACF optic controller's Active input from its owner's client, as the most recent input to it. Turning it on moves the owner's view to its optic.
	-- @client
	-- @param boolean active Whether the optic controller is active
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticActive(active)
		CheckType(self, ents_metatable)
		CheckLuaType(active, TYPE_BOOL)

		return SetInput(unwrap(self), "Active", active)
	end

	--- Sets an ACF optic controller's PointTrack input from its owner's client, which holds the view on the point it aims at once the mouse rests.
	-- @client
	-- @param boolean track Whether the view holds the point
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticPointTrack(track)
		CheckType(self, ents_metatable)
		CheckLuaType(track, TYPE_BOOL)

		return SetInput(unwrap(self), "PointTrack", track)
	end

	--- Sets an ACF optic controller's FLIR input from its owner's client, showing the thermal view while the optic controller is active.
	-- @client
	-- @param boolean flir Whether the thermal view is on
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticFLIR(flir)
		CheckType(self, ents_metatable)
		CheckLuaType(flir, TYPE_BOOL)

		return SetInput(unwrap(self), "FLIR", flir)
	end

	--- Sets an ACF optic controller's NVG input from its owner's client, showing night vision while the optic controller is active. FLIR takes precedence.
	-- @client
	-- @param boolean nvg Whether night vision is on
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticNVG(nvg)
		CheckType(self, ents_metatable)
		CheckLuaType(nvg, TYPE_BOOL)

		return SetInput(unwrap(self), "NVG", nvg)
	end

	--- Aims the owner's view through an ACF optic controller along a world angle, as their mouse would, for custom camera systems. Roll is ignored.
	-- Only works while the chip owner's camera looks through their own optic controller; the server turns its optic to follow, as it follows the mouse.
	-- @client
	-- @param Angle angle The world angle to aim along
	-- @return boolean True if the view was aimed
	function ents_methods:acfSetOpticAngle(angle)
		CheckType(self, ents_metatable)
		CheckType(angle, ang_meta)

		local Pitch, Yaw = angle[1], angle[2]

		if not (ACF.IsNumberFinite(Pitch) and ACF.IsNumberFinite(Yaw)) then SF.Throw("Angle must be finite", 2) end

		local View = GetOpticView(unwrap(self))

		if not View then return false end

		View:SetAim(Angle(math.NormalizeAngle(Pitch), Yaw, 0))

		return true
	end

	--- Holds the owner's view through an ACF optic controller on a world position until their mouse moves, for custom camera systems. A zero vector lets go.
	-- Only works while the chip owner's camera looks through their own optic controller; the server turns its optic to follow, as it follows point tracking.
	-- @client
	-- @param Vector position The world position to hold the view on, or a zero vector to let go
	-- @return boolean True if the view was set
	function ents_methods:acfSetOpticHitPos(position)
		CheckType(self, ents_metatable)
		CheckType(position, vec_meta)

		local View = GetOpticView(unwrap(self))

		if not View then return false end

		local Pos = Vector(position[1], position[2], position[3])

		View:SetTarget(not Pos:IsZero() and SF.clampPos(Pos) or nil)

		return true
	end

	--- Zooms the owner's view through an ACF optic controller to a field of view, as their scroll wheel would, within the optic's zoom limits.
	-- Only works while the chip owner's camera looks through their own optic controller. The controller's FOV input still overrides it while non-zero.
	-- @client
	-- @param number fov The field of view in degrees
	-- @return boolean True if the view was zoomed
	function ents_methods:acfSetOpticFOV(fov)
		CheckType(self, ents_metatable)
		CheckLuaType(fov, TYPE_NUMBER)

		if not ACF.IsNumberFinite(fov) then SF.Throw("FOV must be finite", 2) end

		local View = GetOpticView(unwrap(self))

		if not View then return false end

		View:SetFOV(fov)

		return true
	end

	--- Stops the owner's mouse from aiming their view through an ACF optic controller, so a client chip can aim it alone. Cleared when the chip is removed.
	-- @client
	-- @param boolean ignore Whether the mouse is ignored
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticIgnoreMouse(ignore)
		CheckType(self, ents_metatable)
		CheckLuaType(ignore, TYPE_BOOL)

		return SetFlag(unwrap(self), "IgnoreMouse", ignore)
	end

	--- Stops the owner's scroll wheel from zooming their view through an ACF optic controller, so a client chip can zoom it alone. Cleared when the chip is removed.
	-- @client
	-- @param boolean ignore Whether the scroll wheel is ignored
	-- @return boolean True if the chip's owner owns the optic controller and this runs on their client
	function ents_methods:acfSetOpticIgnoreZoom(ignore)
		CheckType(self, ents_metatable)
		CheckLuaType(ignore, TYPE_BOOL)

		return SetFlag(unwrap(self), "IgnoreZoom", ignore)
	end
end
end