AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-------------------------------[[ Local Functions ]]-------------------------------

local ACF          = ACF
local Missiles     = ACF.Missiles
local Ballistics   = ACF.Ballistics
local Classes      = ACF.Classes
local Clock        = ACF.Utilities.Clock
local Damage       = ACF.Damage
local Debug        = ACF.Debug
local InputActions = ACF.GetInputActions("acf_missile")
local hook         = hook

local function ApplyBodySubgroup(Missile, Group, Source, Phase)
	local Target = Source.DataSource(Missile)

	if not Group.submodels then return end
	if not Target then return end
	if not Source[Target] then return end
	if not Source[Target][Phase] then return end

	Target = Source[Target][Phase]

	for K, V in pairs(Group.submodels) do
		if Target == V then
			Missile:SetBodygroup(Group.id, K)

			return
		end
	end
end

local function HasLiner(BulletData)
	return Classes.IsAssignableTo(Classes.GetTypeByName(BulletData.AmmoType), Classes.GetTypeByName("ACF.Ammunition.HEAT"))
end

-- A shaped charge only forms its jet when it's set off by an impact, otherwise it's just an explosive
local function BreakLiner(Missile)
	if not HasLiner(Missile.BulletData) then return end

	Missile.BulletData.AmmoType = "ACF.Ammunition.HE"
	Missile:SetNW2String("AmmoType", "ACF.Ammunition.HE")
end

-- TODO: Hitting players with the Dud should hurt/kill them
local function Dud(Missile)
	local PhysObj   = Missile:GetPhysicsObject()
	local HitNormal = Missile.HitNormal
	local Velocity  = Missile.ACF_Velocity
	local CurDir    = Missile.CurDir

	if HitNormal then
		local Dot = CurDir:Dot(HitNormal)
		local NewDir = CurDir - 2 * Dot * HitNormal
		local VelMul = (0.8 + Dot * 0.7) * Velocity:Length()

		Velocity = NewDir * VelMul
	end

	if IsValid(PhysObj) then
		PhysObj:EnableGravity(true)
		PhysObj:EnableMotion(true)
		PhysObj:SetVelocity(Velocity)
	end

	timer.Simple(30, function()
		if IsValid(Missile) then
			Missile:Remove()
		end
	end)
end

local MIN_BOUNDS = MIN_COORD_FLOAT or -math.pow(2, 14)
local MAX_BOUNDS = MAX_COORD_FLOAT or math.pow(2, 14)

hook.Add("CanDrive", "acf_missile_CanDrive", function(_, Entity)
	if Missiles.IsActive(Entity) then return false end
end)

ACF.AddInputAction("acf_missile", "Detonate", function(Entity, Value)
	if not Entity.Launched then return end

	if Value ~= 0 then
		BreakLiner(Entity)

		Entity:Detonate(true)
	end
end)

-------------------------------[[ Global Functions ]]-------------------------------

function ENT:GetSpec()
	return self.Spec
end

--- Where command guidance steers from: the launcher's origin, or where the missile was launched.
function ENT:GetLaunchOrigin()
	return Missiles.GetLaunchOrigin(self)
end

--- The entity the missile was fired from (e.g. its rack), whose linked computer/radar guidance uses. Nil without one.
function ENT:GetLauncherEntity()
	return Missiles.GetLauncherEntity(self)
end

--- Sets what the missile looks like and collides as, either a model or a shape from ACF.Projectiles
--- @param Look table Table with either Model or Shape
function ENT:UpdateLook(Look)
	local Shape = Look.Shape

	self:SetModel(Shape and self.ShapeModel or Look.Model)
	self:SetNW2String("Shape", Shape or "")

	if Shape then
		self:PhysicsInitConvex(ACF.Projectiles.GetHull(Shape))
		self:EnableCustomCollisions(true)
		self:SetSolid(SOLID_VPHYSICS)
	else
		self:PhysicsInit(SOLID_VPHYSICS)
	end

	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_WORLD)
end

function ENT:UpdateBodygroups(Phase)
	local Sources = self.Bodygroups

	if not Sources then return end

	for _, V in pairs(self:GetBodyGroups()) do
		local Source = Sources[string.lower(V.name)]

		if Source then
			ApplyBodySubgroup(self, V, Source, Phase)
		end
	end
end

function ENT:UpdateSkin()
	local BulletData = self.BulletData
	local Skins = self.SkinIndex

	if not BulletData then return end
	if not Skins then return end

	self:SetSkin(Skins[BulletData.AmmoType] or 0)
end

function ENT:DoFlight(ToPos, ToDir)
	local NewPos = ToPos or self.ACF_Position
	local NewDir = ToDir or self.CurDir

	-- Destroy the missile if it is out of bounds. Allow OOB upward, though.
	do
		local X, Y, Z = NewPos:Unpack()
		if X < MIN_BOUNDS or X > MAX_BOUNDS or Y < MIN_BOUNDS or Y > MAX_BOUNDS or Z < MIN_BOUNDS then
			self:Remove()
			return
		end
	end

	self:SetPos(NewPos)
	self:SetAngles(NewDir:Angle())

	self.BulletData.Pos = NewPos
end

function ENT:TriggerInput(Name, Value)
	local Action = InputActions[Name]

	if Action then
		Action(self, Value)
	end
end

-- Stops the missile and gets rid of the entity. Returns true if there is nothing left to explode
local function EndFlight(Missile, Destroyed)
	local PhysObj    = Missile:GetPhysicsObject()
	local BulletData = Missile.BulletData
	local Bullet     = Missile.Bullet
	local Fuze       = Missile.FuzeData

	Missile:SetNotSolid(true)
	Missile:SetNoDraw(true)

	Missile.Detonated = true

	Missiles.SetMotorState(Missile, false)

	ACF.ActiveMissiles[Missile] = nil

	if not Destroyed then
		Missile.Disabled = Missile.Disabled or Fuze and not Fuze:IsArmed()
	end

	local IsDud = not Destroyed and Missile.Disabled

	-- Neither of these need the bullet anymore
	if Bullet and (IsDud or Fuze.HandleDetonation) then
		Bullet.Body = nil

		Ballistics.RemoveBullet(Bullet)
	end

	if IsDud then
		Dud(Missile)

		return true
	end

	BulletData.Pos    = BulletData.Pos or Missile:GetPos()
	BulletData.Flight = Missile.ACF_Velocity or Vector(0, 0, 0)

	if IsValid(PhysObj) then
		PhysObj:EnableMotion(false)
	end

	timer.Simple(1, function()
		if not IsValid(Missile) then return end

		Missile:Remove()
	end)

	if Fuze.HandleDetonation then
		Fuze:HandleDetonation(Missile, BulletData)

		return true
	end

	if Debug.SetDeveloperLevel(1) then
		Debug.SetTarget(Missile:CPPIGetOwner())
		Debug.Line(BulletData.Pos, BulletData.Pos + BulletData.Flight, 10, Color(255, 128, 0))
	end

	return false
end

-- Lets the missile's bullet carry on without it, a missile that was never launched only gets one now
local function ReleaseBullet(Missile)
	local BulletData = Missile.BulletData
	local Bullet     = Missile.Bullet

	if not Bullet then return Ballistics.CreateBullet(BulletData) end

	Ballistics.SetAmmoType(Bullet, BulletData.AmmoType) -- Damage can change it in flight
	Ballistics.ReleaseBody(Bullet)

	return Bullet
end

--- Sets off the missile where it is, without having hit anything
function ENT:Detonate(Destroyed)
	if self.Detonated then return end
	if EndFlight(self, Destroyed) then return end

	local Bullet = ReleaseBullet(self)

	-- The bullet of a missile that was never launched can hit something on its first step already
	if Bullet and not Bullet.Removed and not HasLiner(Bullet) then
		ACF.DoReplicatedPropHit(self, Bullet)
	end
end

-------------------------------[[ Projectile Body ]]-------------------------------
-- See Ballistics.ReleaseBody for what these are for

function ENT:OnProjectileMoved(Bullet)
	self.ACF_Position = Bullet.Pos

	if self.FuzeData:GetDetonate(self, self.GuidanceData) then
		return self:Detonate()
	end

	self:DoFlight()
end

function ENT:OnProjectileHit(Bullet, Trace)
	Bullet.Pos = Trace.HitPos

	self.HitNormal    = Trace.HitNormal
	self.Disabled     = Clock.CurTime < self.GhostPeriod
	self.ACF_Position = Trace.HitPos

	self:DoFlight()

	if EndFlight(self) then return true end

	ReleaseBullet(self)

	return false
end

function ENT:OnProjectileRemoved()
	self:Remove()
end

function ENT:Think()
	self:NextThink(Clock.CurTime + self.ThinkDelay)

	local Bullet = self.Bullet

	if Bullet and Bullet.Body == self then
		Ballistics.CalcBulletFlight(Bullet)
	end

	return true
end

local Properties = { bodygroups = true, skin = true }

function ENT:CanProperty(_, Property)
	if Properties[Property] then return false end

	return true
end

function ENT:OnRemove()
	if self.GuidanceData then
		self.GuidanceData:OnRemoved(self)
	end

	local Bullet = self.Bullet

	if Bullet and Bullet.Body == self then
		Bullet.Body = nil

		Ballistics.RemoveBullet(Bullet)
	end

	Missiles.OnRemoved(self)

	WireLib.Remove(self)
end

function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	if self.Detonated or self.NoDamage then
		return {
			Damage = 0,
			Loss = 0,
			Kill = false
		}
	end

	local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo) -- Calling the standard prop damage function
	local Owner  = DmgInfo:GetAttacker()

	-- If the missile was destroyed, then we detonate it.
	if HitRes.Kill then
		BreakLiner(self)
		Missiles.Detonate(self, Owner)

		return HitRes
	elseif HitRes then
		--If the missile is still on a rack it will be ignored
		if not self.Launched then
			return HitRes
		end

		local Ratio      = self.ACF.Health / self.ACF.MaxHealth
		local BulletData = self.BulletData

		-- The missile will be considered destroyed when it gets penetrated.
		if DmgResult.Penetration > self.ForcedArmor then
			-- New death mechanic for ASM,AAM,ARM,SAM,ARTY,FFAR
			if self.HitDeviate then
				BulletData.AmmoType = "ACF.Ammunition.HP"
				self:SetNW2String("AmmoType", "ACF.Ammunition.HP")
				self.UseGuidance = nil
				self.Broken = true -- Missile has broken up; radars shouldn't be able to detect it anymore
				local MissileAngles = self.CurDir:Angle()
				local LocalSpin  = VectorRand(-15, 15) / Ratio
				self.RotAxis = MissileAngles:Up() * LocalSpin.z + MissileAngles:Right() * LocalSpin.y + MissileAngles:Forward() * LocalSpin.x
				self.TorqueMul = 98

				timer.Simple(Ratio,
					function()
						if not IsValid(self) then
							return
						end

						self:SetNoDraw(true)
						self:SetNotSolid(true)

						local Effect = EffectData()
						Effect:SetOrigin(self:GetPos())
						Effect:SetRadius(BulletData.Caliber)
						Effect:SetScale(BulletData.FillerMass or 1)
						util.Effect("ACF_Explosion", Effect)

						local GibModel	= "models/gibs/metal_gib%s.mdl"
						self:SetNW2String("FlightModel", GibModel:format(math.random(1, 5)))
						Missiles.Detonate(self, Owner)
					end
				)
			else -- Old instant death mechanic for BOMB,GBOMB,GBU,UAR
				BreakLiner(self)
				Missiles.Detonate(self, Owner)
			end
			return HitRes
		end

		-- Chance for any damage to disable the missile's motor.
		if self.MotorLength > 0 and math.random() > 0.35 * Ratio then
			self.MotorLength = 0

			Missiles.SetMotorState(self, false)
		end

		-- Chance for any damage to disable the missile's guidance.
		if self.UseGuidance and math.random() > 0.2 * Ratio then
			self.UseGuidance = nil
		end
	end

	return HitRes -- This function needs to return HitRes
end

function ENT:CFW_PreParented()
	return false
end
