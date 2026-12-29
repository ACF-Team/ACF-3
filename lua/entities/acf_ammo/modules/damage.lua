local ACF         = ACF
local Damage      = ACF.Damage
local Objects     = ACF.Damage.Objects
local Utilities   = ACF.Utilities
local Clock       = Utilities.Clock
local Sounds      = Utilities.Sounds
local TimerCreate = timer.Create

local CookoffCrate

local function StartCookoff(Entity, BurnTime)
	local CanBurn = hook.Run("ACF_PreBurnAmmo", Entity)

	if not CanBurn then
		Entity:Detonate()

		return
	end

	Entity.Burning = Clock.CurTime + BurnTime

	Entity:SetNWFloat("Cookoff", math.max(Entity:SumRounds("PropMass"), 0.01)) -- How much propellant is burning, the clients scale the fire by it

	local Interval = 0.01 + Entity.BulletData.RoundVolume ^ 0.5 / 100

	TimerCreate("ACF Crate Cookoff " .. Entity:EntIndex(), Interval, 0, function()
		if not IsValid(Entity) then return end

		CookoffCrate(Entity)
	end)
end

function CookoffCrate(Entity)
	if Entity.Ammo < 1 or Entity.Burning < Clock.CurTime then -- Detonate when time is up or crate is out of ammo
		timer.Remove("ACF Crate Cookoff " .. Entity:EntIndex())

		Entity.Burning = nil

		Entity:SetNWFloat("Cookoff", 0)
		Entity:Detonate()
	elseif Entity.RoundData then -- Spew bullets out everywhere
		local BulletData, RoundData = Entity:PeekRound()
		local VolumeRoll = math.Rand(0, 150) > math.min(BulletData.RoundVolume ^ 0.5, 150 * 0.25) -- The larger the round volume, the less the chance of detonation (25% chance at minimum)
		local AmmoRoll   = math.Rand(0, 1) <= Entity.Ammo / math.max(Entity.Capacity, 1) -- The fuller the crate, the greater the chance of detonation

		if VolumeRoll and AmmoRoll then
			local Speed = ACF.MuzzleVelocity(BulletData.PropMass * 0.5, BulletData.ProjMass, BulletData.Efficiency) -- Half propellant projectile
			local Pitch = math.max(255 - BulletData.PropMass * 100, 60) -- Pitch based on propellant mass

			Sounds.SendSound(Entity, "ambient/explosions/explode_4.wav", 140, Pitch, 1)

			BulletData.Pos       = Entity:LocalToWorld(Entity:OBBCenter() + VectorRand() * Entity:GetSize() * 0.5) -- Random position in the ammo crate
			BulletData.Flight    = VectorRand():GetNormalized() * Speed * ACF.MeterToInch + Entity:GetAncestor():GetVelocity() -- Random direction including baseplate speed
			BulletData.IsCookOff = true

			BulletData.Owner  = Entity.Attacker or Entity.Owner
			BulletData.Gun    = Entity
			BulletData.Crate  = Entity:EntIndex()

			RoundData:Create(Entity, BulletData)

			Entity:Consume()
		end
	end
end


function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo) -- Calling the standard damage prop function

	if self.Exploding then return HitRes end

	local Inflictor, Attacker = DmgInfo.Inflictor, DmgInfo.Attacker

	-- If destroyed outright: guarantee a cookoff instead of instant detonation
	if ACF.IsDestroyed(self) then
		self.Attacker  = Attacker
		self.Inflictor = Inflictor

		if self.Amount > 0 and not self.Burning then
			StartCookoff(self, 2) -- Short burn time, since the crate itself is already gone
		end

		return HitRes
	end

	-- If not killed: Roll dice to cook off
	if self.Burning then return HitRes end -- Already cooking off

	local Ratio = (HitRes.Damage / self.BulletData.RoundVolume) ^ 0.1
	if (Ratio * self.Capacity / self.Amount) > math.random() then
		self.Attacker = Attacker
		self.Inflictor = Inflictor

		StartCookoff(self, 5 - Ratio * 3) -- Time to cook off is 5 - (How filled it is * 3)
	end

	return HitRes
end

function ENT:Detonate(VisualOnly)
	-- print("Detonating crate", self, self.Exploding, VisualOnly, self.Ammo, self.BulletData.RoundVolume, self.Ammo / math.max(self.Capacity, 1))
	if self.Exploding then return end

	local CanExplode = hook.Run("ACF_PreExplodeAmmo", self)

	if not CanExplode then return end

	self.Exploding = true

	local Position   = self:LocalToWorld(self:OBBCenter() + VectorRand() * self:GetSize() * 0.5) -- Random position within the crate
	local Rounds     = math.max(self.Ammo, 1)
	local Filler     = self:SumRounds("FillerMass") / Rounds -- Averaged over the kinds of rounds left
	local Propellant = self:SumRounds("PropMass") / Rounds
	local AmmoPower  = self.Ammo ^ 0.7 -- Arbitrary exponent to reduce ammo-based explosive power
	local Explosive  = (Filler + Propellant * (ACF.PropImpetus / ACF.HEPower)) * AmmoPower
	local MeanProj   = self.Ammo > 0 and self:SumRounds("ProjMass") / Rounds or self.BulletData.ProjMass
	local FragMass   = MeanProj or Explosive * 0.5
	local DmgInfo    = Objects.DamageInfo(self.Attacker or self, self.Inflictor)

	ACF.KillChildProps(self, Position, Explosive)

	if not VisualOnly then
		Damage.createExplosion(Position, Explosive, FragMass, { self }, DmgInfo)
	end

	Damage.explosionEffect(Position, nil, Explosive)

	self.ACF.Health = 0

	self:SetAmount(0)
	self:Disable()
	self:UpdateOverlay(true)
end

-- Brings a destroyed crate back, holding whatever it had left, which is nothing if it blew up
function ENT:Revive()
	self.Exploding  = nil
	self.ACF.Health = self.ACF.MaxHealth

	self:UpdateLoading()
	ACF.RefreshCondition(self)
end