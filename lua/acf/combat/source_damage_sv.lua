local ACF        = ACF
local Ballistics = ACF.Ballistics
local Classes    = ACF.Classes
local Damage     = ACF.Damage

-- Purpose: Let damage dealt by the engine (HL2 weapons, NPCs, other addons) hurt ACF contraptions.
-- Each hit is handed to the existing ballistics code and resolved on the spot, no projectile is ever simulated or networked.
-- What a weapon fires can be defined through JSON files, anything else gets a kinetic hit based on the damage it dealt.
-- Disabled by default, see the AllowSourceDamage server setting.

-- Weapons only name the projectile they fire, so any amount of them can share one:
-- {
--     "Projectiles": {
--         "Some Bullet":  { "Ammo": "AP", "Caliber": 12.7, "Length": 50, "Velocity": 850 },
--         "Some Warhead": { "Ammo": "HEAT", "Caliber": 58, "Length": 241, "Penetration": 265 }
--     },
--     "Weapons": { "weapon_class": "Some Bullet", "projectile_entity_class": "Some Warhead" }
-- }
-- Caliber, Length and Penetration are in mm, Velocity is in m/s. Penetration is optional, it's calculated from the size otherwise.
-- Files are read in this order, the last definition of a projectile or weapon is the one used
local CONFIG_PATHS = {
	"data_static/acf_source_damage/", -- Shipped by ACF and other addons
	"data/acf/source_damage/", -- Made by the server
}

local AREA_PER_DAMAGE = 1 / 15 -- cm2, inverse of the damage a squishy takes for each cm2 of a round
local PEN_PER_DAMAGE  = 1 -- mm of RHA, rough estimate since the engine has no concept of penetration. See the SourceDamagePenMult server setting
local BUCKSHOT_COUNT  = 7 -- Pellets are merged into a single damage event, but each one penetrates on its own
local MAX_DAMAGE      = 1000
local TRACE_BACKUP    = 2 -- Units, so the trace starts outside of the entity that was hit
local CONTACT_RANGE   = 16 -- Units, how far ahead of itself an exploding projectile can be touching something

-- Damage that's applied to a specific point. Falling, crushing, burning, drowning and such are left out.
local HIT_TYPES = bit.bor(DMG_BULLET, DMG_BUCKSHOT, DMG_SLASH, DMG_CLUB, DMG_BLAST, DMG_AIRBOAT, DMG_SNIPER, DMG_ENERGYBEAM, DMG_DISSOLVE)

local Projectiles = {} -- Name -> { Ammo = Ammo type, Data = Bullet data }
local Weapons     = {} -- Class of a weapon or projectile entity -> Name of the projectile
local TraceOutput = {}
local TraceData   = { mask = MASK_SHOT, output = TraceOutput }
local IsActive    = false

do -- Projectile definitions
	local function IsPositive(Value)
		return isnumber(Value) and Value > 0 and Value < math.huge
	end

	-- Every ammo type needs its own way of resolving a hit, see Damage.applySourceDamage
	local Converters = {
		AP = function(Ammo, Data, Specs)
			if not IsPositive(Specs.Velocity) then return end

			Data.MuzzleVel = Specs.Velocity

			return Ammo:GetPenetration(Data, Data.MuzzleVel)
		end,
		HEAT = function(Ammo, Data, Specs)
			local Penetration = Specs.Penetration

			if not IsPositive(Penetration) then return Ammo:GetPenetration(Data, Data.Standoff) end

			-- Round penetration is balanced around guns, which doesn't suit every warhead. The jet still gets weaker once it breaks up
			function Ammo:GetPenetration(Bullet, Standoff)
				return Penetration * math.min(Bullet.BreakupDist / Standoff, 1)
			end

			return Penetration
		end,
	}

	-- Only the dimensions are defined, everything else is calculated like it would be for a round of that size
	local function CreateProjectile(Name, Specs)
		if not istable(Specs) then return end

		local Converter = Converters[Specs.Ammo]

		if not Converter then return end
		if not IsPositive(Specs.Caliber) or not IsPositive(Specs.Length) then return end

		local Length = Specs.Length * 0.1 -- mm to cm
		local Ammo   = Classes.GetTypeByName("ACF.Ammunition." .. Specs.Ammo)()

		Ammo.RoundLength = Length
		Ammo.Weapon      = {
			ID      = Name,
			Caliber = Specs.Caliber,
			Round   = { MaxLength = Length, PropLength = 0.01 }, -- There's no propellant, but rounds can't go without it
		}

		local Data        = Ammo:ServerConvert()
		local Penetration = Converter(Ammo, Data, Specs)

		if not IsPositive(Penetration) then return end

		return { Ammo = Ammo, Data = Data }
	end

	local function LoadFile(Path)
		local Config = util.JSONToTable(file.Read(Path, "GAME") or "")

		if not Config then
			return ACF.PrintLog("Warning", "Couldn't read '", Path, "', it isn't valid JSON.")
		end

		for Name, Specs in pairs(istable(Config.Projectiles) and Config.Projectiles or {}) do
			local Projectile = CreateProjectile(Name, Specs)

			if Projectile then
				Projectiles[Name] = Projectile
			else
				ACF.PrintLog("Warning", "Projectile '", tostring(Name), "' of '", Path, "' is missing something or can't penetrate.")
			end
		end

		for Class, Name in pairs(istable(Config.Weapons) and Config.Weapons or {}) do
			Weapons[Class] = Name
		end
	end

	hook.Add("ACF_OnLoadAddon", "ACF_SourceDamage", function()
		table.Empty(Projectiles)
		table.Empty(Weapons)

		for _, Path in ipairs(CONFIG_PATHS) do
			for _, Name in ipairs(file.Find(Path .. "*.json", "GAME")) do
				LoadFile(Path .. Name)
			end
		end

		for Class, Name in pairs(Weapons) do
			if not Projectiles[Name] then
				ACF.PrintLog("Warning", "'", tostring(Class), "' uses the projectile '", tostring(Name), "', which doesn't exist.")
			end
		end
	end)
end

-- Anything that can hold a weapon can also be the inflictor, but only projectiles are gone after a hit
local function IsShooter(Entity)
	return Entity:IsPlayer() or Entity:IsNPC() or Entity:IsNextBot()
end

local function IsACFContraption(Entity)
	local Contraption = Entity:CFW_GetContraption()

	return Contraption and Contraption:ACF_IsACFContraption() or false
end

-- Projectile entities are the inflictor of their own damage, while bullets can have their shooter as one
local function GetProjectile(SourceDamage)
	local Inflictor = SourceDamage:GetInflictor()

	if not IsValid(Inflictor) then return end

	if IsShooter(Inflictor) then
		Inflictor = Inflictor.GetActiveWeapon and Inflictor:GetActiveWeapon()

		if not IsValid(Inflictor) then return end
	end

	return Projectiles[Weapons[Inflictor:GetClass()]]
end

local function GetFilter(SourceDamage)
	local Attacker  = SourceDamage:GetAttacker()
	local Inflictor = SourceDamage:GetInflictor()
	local Filter    = {}

	if IsValid(Inflictor) then Filter[#Filter + 1] = Inflictor end
	if IsValid(Attacker) then Filter[#Filter + 1] = Attacker end

	return Filter
end

local function GetImpact(Entity, SourceDamage)
	local Attacker  = SourceDamage:GetAttacker()
	local Origin    = IsValid(Attacker) and Attacker:WorldSpaceCenter() or Entity:WorldSpaceCenter()
	local HitPos    = SourceDamage:GetDamagePosition()
	local Direction = SourceDamage:GetDamageForce()

	if HitPos:IsZero() then HitPos = Entity:NearestPoint(Origin) end
	if Direction:IsZero() then Direction = Entity:WorldSpaceCenter() - Origin end
	if Direction:IsZero() then return end

	return HitPos, Direction:GetNormalized()
end

-- The engine tells about a blast once for each entity in range, but the projectile can only touch one of them
local function GetDirectHit(SourceDamage)
	local Projectile = SourceDamage:GetInflictor()

	if IsShooter(Projectile) or Projectile:IsWeapon() then return end
	if Projectile.ACF_HasExploded then return end

	Projectile.ACF_HasExploded = true

	local Direction = Projectile:GetForward()

	TraceData.start  = Projectile:GetPos()
	TraceData.endpos = TraceData.start + Direction * CONTACT_RANGE
	TraceData.filter = GetFilter(SourceDamage)

	util.TraceLine(TraceData)

	if not IsValid(TraceOutput.Entity) then return end
	if not IsACFContraption(TraceOutput.Entity) then return end

	return TraceOutput.HitPos, Direction
end

-- A projectile that deals the given amount of damage
local function GetGenericProjectile(SourceDamage, Amount)
	local Penetration = Amount * PEN_PER_DAMAGE * ACF.SourceDamagePenMult

	if SourceDamage:IsDamageType(DMG_BUCKSHOT) then
		Penetration = Penetration / BUCKSHOT_COUNT
	end

	local Ammo = Classes.GetTypeByName("ACF.Ammunition.AP")
	local Area = Amount * AREA_PER_DAMAGE
	local Data = {
		AmmoType = "ACF.Ammunition.AP",
		ProjArea = Area,
		Diameter = 2 * math.sqrt(Area / math.pi),
		DragCoef = 0,
	}

	Data.ProjMass  = Area * Data.Diameter * ACF.SteelDensity
	Data.MuzzleVel = Ammo:CalcSpeed(Data, Penetration)

	return { Ammo = Ammo, Data = Data }, Penetration
end

local function ApplyBlast(Entity, HitPos, Direction, SourceDamage, Amount)
	local Projectile, Penetration = GetGenericProjectile(SourceDamage, Amount)
	local Bullet = Projectile.Data

	Bullet.Flight = Direction
	Bullet.Pos    = HitPos
	Bullet.Owner  = SourceDamage:GetAttacker()
	Bullet.Gun    = SourceDamage:GetInflictor()

	function Bullet:GetPenetration() return Penetration end

	local Trace = { Entity = Entity, HitPos = HitPos, HitNormal = -Direction, HitGroup = 0 }
	local DmgResult, DmgInfo = Damage.getBulletDamage(Bullet, Trace)

	DmgInfo:SetType(DMG_BLAST)

	Damage.dealDamage(Entity, DmgResult, DmgInfo)
end

local function ApplyProjectile(Projectile, HitPos, Direction, SourceDamage, IsBlast)
	local Ammo      = Projectile.Ammo
	local Bullet    = table.Copy(Projectile.Data)
	local Inflictor = SourceDamage:GetInflictor()

	Bullet.Pos    = HitPos - Direction * TRACE_BACKUP
	Bullet.Flight = Direction * (Bullet.MuzzleVel * ACF.MeterToInch * ACF.Scale)
	Bullet.Owner  = SourceDamage:GetAttacker()
	Bullet.Gun    = Inflictor
	Bullet.Filter = GetFilter(SourceDamage)

	if not Ammo.IsChemical then return Ballistics.CreateFragment(Bullet) end

	-- Set by the ammo type for each entity on the path of the jet
	function Bullet:GetPenetration() return self.PenetrationOverride end

	-- Whatever fired this is still around, the jet would go through it first
	if not IsShooter(Inflictor) then Inflictor.ACF_InvisibleToBallistics = true end

	if IsBlast then
		Bullet.BoomFillerMass = 0 -- The engine already took care of the blast
	else
		Damage.explosionEffect(HitPos, Direction, Bullet.BoomFillerMass)
	end

	Ammo:Detonate(Bullet, HitPos)
end

--- Applies damage from the engine to an ACF contraption, starting from the entity that received it.
--- @param Entity entity The entity that received the damage
--- @param SourceDamage userdata The CTakeDamageInfo of the event
function Damage.applySourceDamage(Entity, SourceDamage)
	if not SourceDamage:IsDamageType(HIT_TYPES) then return end

	local Amount = math.min(SourceDamage:GetDamage(), MAX_DAMAGE)

	if Amount <= 0 then return end
	if not IsACFContraption(Entity) then return end

	local HitPos, Direction = GetImpact(Entity, SourceDamage)

	if not HitPos then return end

	local Projectile = GetProjectile(SourceDamage)
	local IsBlast    = SourceDamage:IsDamageType(DMG_BLAST)

	if IsBlast then
		ApplyBlast(Entity, HitPos, Direction, SourceDamage, Amount)

		if not Projectile then return end

		HitPos, Direction = GetDirectHit(SourceDamage)

		if not HitPos then return end
	end

	ApplyProjectile(Projectile or GetGenericProjectile(SourceDamage, Amount), HitPos, Direction, SourceDamage, IsBlast)
end

hook.Add("EntityTakeDamage", "ACF_SourceDamage", function(Entity, SourceDamage)
	if not ACF.AllowSourceDamage then return end
	if IsActive then return end -- Damage dealt in response to this one
	if IsShooter(Entity) then return end -- They already take it

	IsActive = true
	ProtectedCall(function() Damage.applySourceDamage(Entity, SourceDamage) end)
	IsActive = false
end)
