local ACF    = ACF
local Damage = ACF.Damage

-- Purpose: Let damage dealt by the engine (HL2 weapons, NPCs, other addons) hurt ACF contraptions.
-- ACF only knows about its own rounds and blasts, anything else is ignored by the entities it takes care of.
-- The damage is turned into a kinetic hit, which has to get through each entity on its path to reach the next one.
-- Disabled by default, see the AllowSourceDamage server setting.

local AREA_PER_DAMAGE = 1 / 15 -- cm2, inverse of the damage a squishy takes for each cm2 of a round
local PEN_PER_DAMAGE  = 1 -- mm of RHA, rough estimate since the engine has no concept of penetration
local BUCKSHOT_COUNT  = 7 -- Pellets are merged into a single damage event, but each one penetrates on its own
local MAX_DAMAGE      = 1000
local MAX_ENTITIES    = 8 -- Entities a single hit can go through
local MAX_DEPTH       = 200 -- Units a hit can travel past the first entity

-- Damage that's applied to a specific point. Falling, crushing, burning, drowning and such are left out.
local HIT_TYPES = bit.bor(DMG_BULLET, DMG_BUCKSHOT, DMG_SLASH, DMG_CLUB, DMG_BLAST, DMG_AIRBOAT, DMG_SNIPER, DMG_ENERGYBEAM, DMG_DISSOLVE)

local TraceOutput = {}
local TraceData   = { mask = MASK_SOLID, ignoreworld = true, output = TraceOutput }
local IsActive    = false

local function GetACFContraption(Entity)
	local Contraption = Entity:CFW_GetContraption()

	if Contraption and Contraption:ACF_IsACFContraption() then return Contraption end
end

local function GetDirection(Entity, HitPos, SourceDamage)
	local Force = SourceDamage:GetDamageForce()

	if not Force:IsZero() then return Force:GetNormalized() end

	local Attacker  = SourceDamage:GetAttacker()
	local Origin    = IsValid(Attacker) and Attacker:WorldSpaceCenter() or HitPos
	local Direction = Entity:WorldSpaceCenter() - Origin

	if Direction:IsZero() then return end

	return Direction:GetNormalized()
end

--- Applies damage from the engine to an ACF contraption, starting from the entity that received it.
--- @param Entity entity The entity that received the damage
--- @param SourceDamage userdata The CTakeDamageInfo of the event
function Damage.applySourceDamage(Entity, SourceDamage)
	if not SourceDamage:IsDamageType(HIT_TYPES) then return end

	local Amount = math.min(SourceDamage:GetDamage(), MAX_DAMAGE)

	if Amount <= 0 then return end

	local Contraption = GetACFContraption(Entity)

	if not Contraption then return end

	local HitPos = SourceDamage:GetDamagePosition()

	if HitPos:IsZero() then HitPos = Entity:WorldSpaceCenter() end

	local Direction = GetDirection(Entity, HitPos, SourceDamage)

	if not Direction then return end

	local IsBlast     = SourceDamage:IsDamageType(DMG_BLAST)
	local Area        = Amount * AREA_PER_DAMAGE
	local Penetration = Amount * PEN_PER_DAMAGE
	local Passed      = {}

	if SourceDamage:IsDamageType(DMG_BUCKSHOT) then
		Penetration = Penetration / BUCKSHOT_COUNT
	end

	local Bullet = {
		AmmoType       = "AP",
		Flight         = Direction,
		Pos            = HitPos,
		Owner          = SourceDamage:GetAttacker(),
		Gun            = SourceDamage:GetInflictor(),
		ProjArea       = Area,
		Diameter       = 2 * math.sqrt(Area / math.pi),
		GetPenetration = function() return Penetration end,
	}

	TraceData.endpos = HitPos + Direction * MAX_DEPTH
	TraceData.filter = function(Target)
		return not Passed[Target] and Target:CFW_GetContraption() == Contraption
	end

	-- The engine already damages every entity in range of a blast, only direct hits can carry on
	for _ = 1, IsBlast and 1 or MAX_ENTITIES do
		local Trace = { Entity = Entity, HitPos = HitPos, HitNormal = -Direction, HitGroup = 0 }
		local DmgResult, DmgInfo = Damage.getBulletDamage(Bullet, Trace)

		if IsBlast then DmgInfo:SetType(DMG_BLAST) end

		Passed[Entity] = true
		Penetration    = Penetration - (DmgResult:GetThickness() or 0)

		local HitRes = Damage.dealDamage(Entity, DmgResult, DmgInfo)

		if HitRes.Kill and IsValid(Entity) then
			ACF.APKill(Entity, Direction, Amount, DmgInfo)
		end

		if Penetration <= 0 then return end

		TraceData.start = HitPos
		util.TraceLine(TraceData)

		Entity = TraceOutput.Entity
		HitPos = TraceOutput.HitPos

		if not (TraceOutput.Hit and IsValid(Entity)) then return end
	end
end

hook.Add("EntityTakeDamage", "ACF_SourceDamage", function(Entity, SourceDamage)
	if not ACF.AllowSourceDamage then return end
	if IsActive then return end -- Damage dealt in response to this one
	if Entity:IsPlayer() or Entity:IsNPC() or Entity:IsNextBot() then return end -- They already take it

	IsActive = true
	ProtectedCall(function() Damage.applySourceDamage(Entity, SourceDamage) end)
	IsActive = false
end)
