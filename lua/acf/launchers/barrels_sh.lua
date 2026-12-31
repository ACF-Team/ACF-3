local ACF       = ACF
local Classes   = ACF.Classes
local Launchers = ACF.Launchers
local ModelData = ACF.ModelData

-- Barrels that can be longer or shorter than the model's. A weapon class that allows it has:
--   Barrel.Length     -> Length of the model's own barrel, breech included, in calibers
--   Barrel.MassShare  -> How much of the weapon's mass is in it, from 0 to 1
--   Barrel.Start, End -> What gets stretched along the model's X axis, anything past the end moves along
--   Barrel.Bones      -> Bones at the muzzle, everything stretched is weighted between one of them and the breech
--   Barrel.Direction  -> Which way those bones go for a longer barrel
-- and a BarrelLength field, in calibers. Weapon can be an instance or its class, no length means the model's own.

-- Breeches that are only as long as the longest round they take. A weapon class with a stretchable barrel can also have:
--   Breech.MassShare   -> How much of the weapon's mass goes away with a breech of no length, from 0 to 1
--   Breech.Front, Rear -> What gets shortened along the model's X axis, anything past the rear moves along
--   Breech.Bones       -> Bones at the rear, they go the same way as the barrel's
-- and a BreechLength field, a share of the class's longest round. The model's own breech takes that one whole.

local VELOCITY_EXPONENT = 0.3 -- The 120mm L/55 gets about 6% more speed than the L/44 out of the same round
local SPREAD_EXPONENT   = -0.5

--- Length relative to the model's own barrel
function Launchers.GetBarrelRatio(Weapon, Length)
	local Barrel = Weapon.Barrel

	return Barrel and Length and Length / Barrel.Length or 1
end

--- How much more muzzle energy the length gets out of the same propellant
function Launchers.GetBarrelEfficiency(Weapon, Length)
	return Launchers.GetBarrelRatio(Weapon, Length) ^ (VELOCITY_EXPONENT * 2)
end

function Launchers.GetBarrelSpread(Weapon, Length)
	return Weapon.Spread * Launchers.GetBarrelRatio(Weapon, Length) ^ SPREAD_EXPONENT
end

--- Mass of a scalable weapon in kg
function Launchers.GetMass(Class, Caliber, Length, BreechLength)
	local Barrel = Class.Barrel
	local Extra  = Barrel and Barrel.MassShare * (Launchers.GetBarrelRatio(Class, Length) - 1) or 0

	if Class.Breech and BreechLength then Extra = Extra + Class.Breech.MassShare * (BreechLength - 1) end

	return math.Round(Class.Mass * (Caliber / Class.CaliberLimits.Base) ^ 3 * (1 + Extra)) -- 3d space so scaling has a cubing effect
end

function Launchers.GetCost(Class, Caliber, Length)
	return (Class.CostScalar or 1) * Caliber * Launchers.GetBarrelRatio(Class, Length)
end

--- How much longer than the model's own the barrel is, in units of the unscaled model
function Launchers.GetBarrelExtra(Weapon, Length)
	local Barrel = Weapon.Barrel
	if not (Barrel and Length) then return 0 end

	return (Length - Barrel.Length) * Weapon.CaliberLimits.Base * ACF.MmToInch / (Weapon.ScaleFactor or 1)
end

--- Longest round in cm that goes in a breech of that length
function Launchers.GetMaxRoundLength(Weapon, Caliber, BreechLength)
	return Weapon.Round.MaxLength * Caliber / Weapon.CaliberLimits.Base * (BreechLength or 1)
end

--- The shortest breech that takes a round of that length in cm
function Launchers.GetBreechLength(Class, Caliber, RoundLength)
	local Limits = Classes.GetTypeFieldByName(Class, "BreechLength").Options
	local Step   = 10 ^ Limits.Decimals
	local Length = math.ceil(RoundLength / Launchers.GetMaxRoundLength(Class, Caliber) * Step) / Step

	return math.Clamp(Length, Limits.Min, Limits.Max)
end

--- Whether a weapon's breech takes a round of that length in cm, and the longest it takes
function Launchers.FitsBreech(Weapon, RoundLength)
	local BreechLength = Weapon.BreechLength
	if not BreechLength or BreechLength >= 1 then return true end

	local Limit = Launchers.GetMaxRoundLength(Weapon, Weapon.Caliber, BreechLength)

	return RoundLength <= Limit + 0.01, Limit
end

--- How much shorter than the model's own the breech is, in units of the unscaled model
function Launchers.GetBreechCut(Weapon, BreechLength)
	if not (Weapon.Breech and BreechLength) then return 0 end

	return (1 - BreechLength) * Weapon.Round.MaxLength / ACF.InchToCm / (Weapon.ScaleFactor or 1)
end

-- Returns a function that moves a spot on the model's X axis to where the lengths put it
local function GetStretch(Weapon, Length, BreechLength)
	local Barrel, Breech = Weapon.Barrel, Weapon.Breech
	local Extra = Launchers.GetBarrelExtra(Weapon, Length)
	local Cut   = Launchers.GetBreechCut(Weapon, BreechLength)

	return function(X)
		local New = X + Extra * math.Clamp((X - Barrel.Start) / (Barrel.End - Barrel.Start), 0, 1)

		return Breech and New + Cut * math.Clamp((Breech.Front - X) / (Breech.Front - Breech.Rear), 0, 1) or New
	end
end

--- Where rounds go in, local to the scaled weapon
function Launchers.GetBreechPos(Class, Config, Caliber, Length, BreechLength)
	local Position = Config.LPos * Caliber * 0.1 / Class.BreechConfigs.MeasuredCaliber
	if not Class.Breech then return Position end

	local Scale = Caliber / Class.CaliberLimits.Base * (Class.ScaleFactor or 1)

	Position.x = GetStretch(Class, Length, BreechLength)(Position.x / Scale) * Scale

	return Position
end

--- The model's collision mesh with the barrel and breech at those lengths
function Launchers.GetBarrelMesh(Weapon, Length, BreechLength, Scale)
	local Mesh = ModelData.GetModelMesh(Weapon.Model)
	if not Mesh then return end

	local Stretch = GetStretch(Weapon, Length, BreechLength)

	for _, Hull in ipairs(Mesh) do
		for _, Vertex in ipairs(Hull) do
			Vertex.x = Stretch(Vertex.x)
			Vertex:Mul(Scale)
		end
	end

	return Mesh
end

function Launchers.GetBarrelHitboxes(Weapon, Length, BreechLength, Scale)
	local Hitboxes = ACF.GetHitboxes(Weapon.Model)
	if not Hitboxes then return end

	local Stretch = GetStretch(Weapon, Length, BreechLength)

	for _, Box in pairs(Hitboxes) do
		local Half  = Box.Scale.x * 0.5
		local Back  = Stretch(Box.Pos.x - Half)
		local Front = Stretch(Box.Pos.x + Half)

		Box.Pos.x   = (Back + Front) * 0.5
		Box.Scale.x = Front - Back

		Box.Pos:Mul(Scale)
		Box.Scale:Mul(Scale)
	end

	return Hitboxes
end

--- Makes a model look the part, without a barrel to stretch it only undoes the last time
function Launchers.StretchModel(Entity, Weapon, Length, BreechLength)
	local Barrel = Weapon and Weapon.Barrel
	local Moved  = {}

	local function Move(Names, Distance)
		for _, Name in ipairs(Names) do
			local Bone = Entity:LookupBone(Name)
			if not Bone then continue end

			Entity:ManipulateBonePosition(Bone, Barrel.Direction * Distance)
			Moved[Bone] = true
		end
	end

	for Bone in pairs(Entity.StretchedBones or {}) do Entity:ManipulateBonePosition(Bone, Vector()) end

	if Barrel then Move(Barrel.Bones, Launchers.GetBarrelExtra(Weapon, Length)) end
	if Barrel and Weapon.Breech then Move(Weapon.Breech.Bones, Launchers.GetBreechCut(Weapon, BreechLength)) end

	Entity.StretchedBones = Moved
end
