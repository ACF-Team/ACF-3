local ACF       = ACF
local Launchers = ACF.Launchers
local Empty     = {}

local NW_DEFAULTS = { SetNW2String = "", SetNW2Float = 0, SetNW2Int = 0 } -- What clients read when a key was never set

--- Networks what clients need to draw a round, under one of the entity's profiles.
--- Ammo types write their client data with SetNW2*, this redirects it to keys suffixed with the profile.
--- Keys an earlier round on the profile wrote and this one doesn't are reset, or clients would read them as this round's
function Launchers.NetworkRound(Entity, Ammo, BulletData, Profile)
	local Suffix  = ACF.GetCrateNWSuffix(Profile)
	local Earlier = Entity.ProfileKeys[Profile] or Empty
	local Written = {}
	local Proxy   = {}

	for Setter in pairs(NW_DEFAULTS) do
		Proxy[Setter] = function(_, Key, Value)
			Entity[Setter](Entity, Key .. Suffix, Value)

			Written[Key] = Setter
		end
	end

	Ammo:Network(Proxy, BulletData)

	for Key, Setter in pairs(Earlier) do
		if not Written[Key] then Entity[Setter](Entity, Key .. Suffix, NW_DEFAULTS[Setter]) end
	end

	Entity.ProfileKeys[Profile] = Written
end

--- Networks the colors of a round, read by ACF.GetKindColor. Packed as 0xRRGGBB, -1 follows the color under it
function Launchers.NetworkRoundColors(Entity, Profile, Tracer, Smoke)
	local Suffix = ACF.GetCrateNWSuffix(Profile)

	Entity:SetNW2Int("TracerColor" .. Suffix, Tracer)
	Entity:SetNW2Int("SmokeColor" .. Suffix, Smoke)
end

-- Copies a crate's round onto one of the weapon's profiles, the oldest one goes first so rounds in flight keep theirs
local function AddRound(Weapon, Source, Ammo)
	local Rounds  = Weapon.ProfileRounds
	local Profile = Weapon.NextProfile

	-- Every profile is still loaded, so clients keep drawing this one from its crate
	if Weapon.Magazine:Holds(Rounds[Profile]) then return { BulletData = Source, Source = Source, Ammo = Ammo } end

	local BulletData = table.Merge({}, Source)

	BulletData.Crate        = Weapon:EntIndex()
	BulletData.CrateProfile = Profile

	local Round = { BulletData = BulletData, Source = Source, Ammo = Ammo }

	Rounds[Profile]    = Round
	Weapon.NextProfile = (Profile + 1) % 2 ^ ACF.ProfileBits

	Launchers.NetworkRound(Weapon, Ammo, BulletData, Profile)

	return Round
end

--- Turns a round taken from a crate into one for the weapon's magazine, which clients can draw without the crate
function Launchers.OwnRound(Weapon, Crate, Source, Ammo)
	local Round

	for _, Other in pairs(Weapon.ProfileRounds) do
		if Other.Source == Source then Round = Other break end
	end

	Round = Round or AddRound(Weapon, Source, Ammo)

	local BulletData = Round.BulletData

	-- Colors can change on the crate at any time, the round keeps the ones it was loaded with
	if BulletData ~= Source then
		local Tracer = ACF.PackColor(ACF.GetTracerColor(Crate, Source.CrateProfile))
		local Smoke  = ACF.PackColor(ACF.GetSmokeColor(Crate, Source.CrateProfile))

		Launchers.NetworkRoundColors(Weapon, BulletData.CrateProfile, Tracer, Smoke)
	end

	return Round
end
