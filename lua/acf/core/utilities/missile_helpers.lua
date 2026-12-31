local ACF      = ACF
local Classes  = ACF.Classes

-- Missiles/racks are V2 classes addressed by short id (FQN suffix, or CLASS.ID for missile groups).
local function GetMissileClass(ID)
	local Direct = Classes.GetSubtypeByName("ACF.Missiles.BaseMissile", ID)
	if Direct then return Direct end

	for _, Class in ipairs(Classes.GetSubtypesAsList("ACF.Missiles.BaseMissile")) do
		if Class.ID == ID or Classes.GetTypeName(Class):match("[^.]+$") == ID then return Class end
	end
end

function ACF.GetGunValue(BulletData, Value)
	BulletData = istable(BulletData) and BulletData.WeaponType or BulletData

	-- The missile item class inherits its group's values, so a single lookup covers both.
	local Data = GetMissileClass(BulletData)

	if Data then
		local Result = Data.Round and Data.Round[Value] or Data[Value]

		if Result ~= nil then return Result end
	end
end

--- Whether a rack can be loaded with a missile, with a message if it can't
--- @param Rack table The rack instance
--- @param Weapon table The missile instance of a crate
function ACF.CanLinkRack(Rack, Weapon)
	-- A non-missile crate (e.g. a gun ammo crate) has something else here
	if not (Weapon and Weapon.GetBodySize) then return false, "This crate doesn't hold missiles!" end

	return Rack:CanHold(Weapon)
end
