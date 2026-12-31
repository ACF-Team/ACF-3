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

local function CanLoadCaliber(RackData, WeaponData)
	local RackCaliber = RackData.Caliber
	local Caliber     = WeaponData.Caliber
	local RackName    = RackData.Name

	if RackCaliber then
		if RackCaliber == Caliber then return true end

		return false, "Only " .. RackCaliber .. "mm rounds can be loaded on " .. RackName
	end

	local MinCaliber = RackData.MinCaliber

	if MinCaliber and Caliber < MinCaliber then
		return false, "Rounds must be at least " .. MinCaliber .. "mm to be loaded into " .. RackName
	end

	local MaxCaliber = RackData.MaxCaliber

	if MaxCaliber and Caliber > MaxCaliber then
		return false, "Rounds cannot be more than " .. MaxCaliber .. "mm to be loaded into " .. RackName
	end

	return true
end

local RackLimits = {}

--- Length in cm and diameter in mm of the biggest missiles made for a rack, nil if there are none
function ACF.GetRackLimits(Rack)
	local Name   = Classes.GetTypeName(Rack:GetType())
	local Limits = RackLimits[Name]

	if Limits then return Limits end

	for _, Class in ipairs(Classes.GetSubtypesAsList("ACF.Missiles.BaseMissile")) do
		if Class.Racks and Class.Racks[Name] then
			Limits = Limits or { Length = 0, Diameter = 0 }

			Limits.Length   = math.max(Limits.Length, Class.Length)
			Limits.Diameter = math.max(Limits.Diameter, Class.Diameter or Class.Caliber)
		end
	end

	RackLimits[Name] = Limits

	return Limits
end

--- Whether a rack can be loaded with a missile, with a message if it can't
--- @param RackData table The rack class
--- @param Weapon table The missile instance of a crate
function ACF.CanLinkRack(RackData, Weapon)
	-- A non-missile crate (e.g. a gun ammo crate) has something else here
	if not (Weapon and Weapon.FitsRack) then
		return false, "This crate doesn't hold missiles compatible with " .. RackData.Name .. "!"
	end

	local Fits, Message = Weapon:FitsRack(RackData)

	if not Fits then return Fits, Message end

	return CanLoadCaliber(RackData, Weapon)
end
