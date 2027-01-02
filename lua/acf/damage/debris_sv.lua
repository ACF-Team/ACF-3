util.AddNetworkString("ACF_Debris")

local Contraption = ACF.Contraption
local ValidDebris = ACF.ValidDebris
local ChildDebris = ACF.ChildDebris
local Queue       = {}

local function SendQueue()
	local Count = 0

	for Entity, Data in pairs(Queue) do
		Count = Count + 1

		net.Start("ACF_Debris")

		net.WriteUInt(Data.ID, 13)
		net.WriteInt(Data.Normal.x * 100, 8)
		net.WriteInt(Data.Normal.y * 100, 8)
		net.WriteInt(Data.Normal.z * 100, 8)
		net.WriteUInt(Data.Power, 16)
		net.WriteBool(Data.CanGib)
		net.WriteBool(Data.Ignite)
		net.WriteBool(Count > ACF.SmokingDebris)

		net.SendPVS(Data.Position)

		Queue[Entity] = nil
	end
end

local function DebrisNetter(Entity, Normal, Power, CanGib, Ignite)
	if not ACF.GetServerBool("CreateDebris") then return end
	if Queue[Entity] then return end

	if not next(Queue) then
		timer.Create("ACF_DebrisQueue", 0, 1, SendQueue)
	end

	Queue[Entity] = {
		ID       = Entity:EntIndex(),
		Position = Entity:GetPos(),
		Normal   = Normal,
		Power    = Power,
		CanGib   = CanGib or nil,
		Ignite   = Ignite or nil,
	}
end

-- Returns the largest of the given entities as a set, no more than the debris limit
local function GetLargest(Entities)
	local Sizes, Largest, Count = {}, {}, 0

	for Entity in pairs(Entities) do Sizes[Entity] = Entity:BoundingRadius() end

	for Entity in SortedPairsByValue(Sizes, true) do
		if Count >= ChildDebris then break end

		Count = Count + 1
		Largest[Entity] = true
	end

	return Largest
end

function ACF.KillChildProps(Entity, BlastPos, Energy, DoNotExplode, DmgInfo)
	local Explosives = {}
	local Children 	 = Contraption.GetAllChildren(Entity)
	local Count		 = 0

	-- do an initial processing pass on children, separating out explodey things to handle last
	for Ent in pairs(Children) do
		Ent.ACF_Killed = true -- mark that it's already processed

		if not ValidDebris[Ent:GetClass()] then
			Children[Ent] = nil -- ignoring stuff like holos, wiremod components, etc.
		else
			Ent:SetParent()

			if Ent.IsExplosive and not Ent.Exploding and not DoNotExplode then
				Explosives[Ent] = true
				Children[Ent] 	= nil
			else
				Count = Count + 1
			end
		end
	end

	-- HE kill the children of this ent, instead of disappearing them by removing parent
	if next(Children) then
		local Largest	= GetLargest(Children)
		local Power		= Energy / math.min(Count, 3)

		for Ent in pairs( Children ) do
			if Largest[Ent] then
				ACF.HEKill(Ent, (Ent:GetPos() - BlastPos):GetNormalized(), Power, nil, DmgInfo)
			else
				constraint.RemoveAll(Ent)

				Ent:Remove()
			end
		end
	end

	-- explode stuff last, so we don't re-process all that junk again in a new explosion
	if not DoNotExplode and next(Explosives) then
		for Ent in pairs(Explosives) do
			Ent.Inflictor = Entity.Inflictor
			Ent:Detonate()
		end
	end
end

local function Gib(Entity, DmgInfo)
	Entity:PrecacheGibs()

	local dmg = DamageInfo()
	dmg:SetDamage(Entity:Health())
	if DmgInfo and IsValid(DmgInfo.Attacker) then dmg:SetAttacker(DmgInfo.Attacker) else dmg:SetAttacker(Entity) end
	if DmgInfo and IsValid(DmgInfo.Inflictor) then dmg:SetInflictor(DmgInfo.Inflictor) else dmg:SetInflictor(Entity) end
	if DmgInfo and DmgInfo.HitPos then dmg:SetDamagePosition(DmgInfo.HitPos) end
	dmg:SetDamageType(DMG_ALWAYSGIB)

	timer.Simple(0, function()
		if not IsValid(Entity) then return end
		Entity:TakeDamageInfo(dmg)
	end)
end

function ACF.HEKill(Entity, Normal, Energy, BlastPos, DmgInfo, DoNotExplode) -- blast pos is an optional world-pos input for flinging away children props more realistically
	-- if it hasn't been processed yet, check for children
	if not Entity.ACF_Killed then
		ACF.KillChildProps(Entity, BlastPos or Entity:GetPos(), Energy, DoNotExplode, DmgInfo)
	end

	local Radius = Entity:BoundingRadius()
	local Debris = {}
	local Class = Entity:GetClass()
	local CanBreak = (Class == "prop_physics") and (Entity:Health() > 0)

	if not CanBreak then DebrisNetter(Entity, Normal, Energy, false, true) end -- if we can't break the prop into its own gibs, then use ACF's system

	if ACF.GetServerBool("CreateFireballs") then
		local Fireballs = math.Clamp(Radius * 0.01, 1, math.max(10 * ACF.GetServerNumber("FireballMult", 1), 1))
		local Min, Max = Entity:OBBMins(), Entity:OBBMaxs()
		local Pos = Entity:GetPos()
		local Ang = Entity:GetAngles()

		for _ = 1, Fireballs do -- should we base this on prop volume?
			local Fireball = ents.Create("acf_debris")

			if not IsValid(Fireball) then break end -- we probably hit edict limit, stop looping

			local Lifetime = math.Rand(5, 15)
			local Offset   = ACF.RandomVector(Min, Max)

			Offset:Rotate(Ang)

			Fireball:SetPos(Pos + Offset)
			Fireball:Spawn()
			Fireball:Ignite(Lifetime)

			timer.Simple(Lifetime, function()
				if not IsValid(Fireball) then return end

				Fireball:Remove()
			end)

			local Phys = Fireball:GetPhysicsObject()

			if IsValid(Phys) then
				Phys:ApplyForceOffset(Normal * Energy / Fireballs, Fireball:GetPos() + VectorRand())
			end

			Debris[Fireball] = true
		end
	end

	constraint.RemoveAll(Entity)

	if CanBreak then
		Gib(Entity, DmgInfo)
	else
		Entity:Remove()
	end

	return Debris
end

--- Kills every player seated in a contraption and HE-kills every entity in it, finished off with
--- one explosion effect at Position.
--- @param Contraption table
--- @param Position vector|nil Explosion effect origin; skips the effect if nil
--- @param Normal vector|nil Blast direction; thrown outwards from Position when nil
--- @param Energy number Passed to ACF.HEKill for gib/debris force
--- @param PlayEffect boolean|nil Whether to play the finishing explosion effect (default true)
function ACF.DestroyContraption(Contraption, Position, Normal, Energy, PlayEffect)
	local Attacker = Contraption.ACF_LastDamageAttacker
	local Inflictor = Contraption.ACF_LastDamageInflictor

	for Player in ACF.PlayersInContraptionIterator(Contraption) do
		ACF.KillPlayer(Player, Attacker, Inflictor)
	end

	local Entities = table.GetKeys(Contraption.ents) -- Breaking parts off removes them from the contraption
	local Largest  = GetLargest(Contraption.ents)

	for _, Entity in ipairs(Entities) do
		Entity.ACF_Killed = true -- Every part is handled below, so killing one mustn't kill its children too
	end

	for _, Entity in ipairs(Entities) do
		if Largest[Entity] then
			local Dir = Normal

			if not Dir and Position then Dir = (Entity:GetPos() - Position):GetNormalized() end
			if not Dir or Dir:IsZero() then Dir = vector_up end -- No blast origin to work from, or the entity sits on it

			if ValidDebris[Entity:GetClass()] then Entity:SetParent() end
			ACF.HEKill(Entity, Dir, Energy, Position, nil, true)
		else
			constraint.RemoveAll(Entity)
			Entity:Remove()
		end
	end

	if PlayEffect ~= false and Position then
		ACF.Damage.explosionEffect(Position, Normal, 120)
	end
end

function ACF.APKill(Entity, Normal, Power, DmgInfo, DoNotExplode)
	if not IsValid(Entity) then return end

	local Class = Entity:GetClass()
	local CanBreak = (Class == "prop_physics") and (Entity:Health() > 0)

	ACF.KillChildProps(Entity, Entity:GetPos(), Power, DoNotExplode, DmgInfo) -- kill the children of this ent, instead of disappearing them from removing parent

	if not CanBreak then DebrisNetter(Entity, Normal, Power, true, false) end -- if we can't break the prop into its own gibs, then use ACF's system

	constraint.RemoveAll(Entity)

	if CanBreak then
		Gib(Entity, DmgInfo)
	else
		Entity:Remove()
	end
end
