local ACF            = ACF
local Missiles       = ACF.Missiles
local Classes        = ACF.Classes
local ActiveMissiles = ACF.ActiveMissiles
local DUMB           = "ACF.Missiles.Guidance.Dumb"
local CONTACT        = "ACF.Missiles.Fuze.Contact"

-- See launcher_sv.lua for the interface
local GunLauncher = {}
GunLauncher.__index = GunLauncher

function GunLauncher:GetEntity()
	return self.Gun
end

--- Fires a gun's round with a body, an acf_missile that is in flight from the start. Returns it, or nil if it couldn't be made
--- @param Params table { Motion, Model, Bodygroup?, Scale, Guidance, Fuze, Navigation?, Fields } Fields go on the entity, for the motion to use
function Missiles.FireRound(Gun, BulletData, Params)
	local Owner = Gun:CPPIGetOwner()

	if hook.Run("ACF_PreSpawnEntity", "acf_missile", Owner, BulletData, Gun) == false then return end

	local Missile = ents.Create("acf_missile")
	if not IsValid(Missile) then return end

	local Direction = BulletData.Flight:GetNormalized()

	Missile:SetPos(BulletData.Pos)
	Missile:SetAngles(Direction:Angle())
	Missile:CPPISetOwner(Owner)
	Missile:SetPlayer(Owner)
	Missile:Spawn()
	Missile:SetModelScale(Params.Scale, 0)
	Missile:UpdateModel(Params.Model)
	Missile:SetBodygroup(0, Params.Bodygroup or 0)

	local Data = table.Merge({}, BulletData) -- The gun's other rounds share this table

	Data.Filter         = table.Add({ Missile }, BulletData.Filter)
	Data.DetonatorAngle = 91 -- Missiles don't ricochet
	Data.Fuze           = nil -- It has its own instead of the one the gun sets

	Missile.BulletData   = Data
	Missile.ACF_Launcher = setmetatable({ Gun = Gun }, GunLauncher)
	Missile.Owner        = Owner
	Missile.Caliber      = Data.Caliber * 10
	Missile.ForcedArmor  = 1 -- Flat 1mm, matching the thinnest missile airframes
	Missile.ForcedMass   = Data.ProjMass
	Missile.ProjMass     = Data.ProjMass
	Missile.PropMass     = 0 -- Already burnt in the barrel
	Missile.Mass         = Data.ProjMass
	Missile.ExhaustPos   = Vector()
	Missile.UseGuidance  = true
	Missile.MotorEnabled = false
	Missile.MotorLength  = 0
	Missile.Thrust       = 0
	Missile.Launched     = true
	Missile.GhostPeriod  = 0 -- The gun's filter keeps it from hitting what fired it
	Missile.ThinkDelay   = engine.TickInterval()
	Missile.LaunchPos    = Data.Pos
	Missile.LaunchAng    = Direction:Angle()
	Missile.ACF_Position = Data.Pos
	Missile.ACF_Velocity = Data.Flight
	Missile.CurDir       = Direction

	table.Merge(Missile:GetTable(), Params.Fields)

	local PhysObj = Missile:GetPhysicsObject()

	if IsValid(PhysObj) then
		PhysObj:EnableGravity(false)
		PhysObj:EnableMotion(false)
		PhysObj:SetMass(Missile.ForcedMass)
	end

	ACF.Activate(Missile)

	Missiles.SetupSeeker(Missile, Params.Guidance, Params.Fuze, Params.Navigation)

	if not Missiles.CreateBullet(Missile, Params.Motion) then
		Missile:Remove()

		return
	end

	ActiveMissiles[Missile] = true

	Missile.GuidanceData:OnLaunched(Missile)

	hook.Run("ACF_OnSpawnEntity", "acf_missile", Missile, BulletData, Gun)
	hook.Run("ACF_OnLaunchMissile", Missile)

	return Missile
end

--- Whether a gun's round steers or has a fuze of its own, which takes a body. Both are set on the weapon of its crate
function Missiles.IsGuidedRound(Ammo)
	local Weapon = Ammo.Weapon

	if Ammo.NoGuidance or not (Weapon and Weapon.GuidedRound) then return false end

	return Classes.GetTypeName(Weapon.Guidance:GetType()) ~= DUMB or Classes.GetTypeName(Weapon.Fuze:GetType()) ~= CONTACT
end

--- Fires a round that IsGuidedRound. It flies like a normal one until it has something to steer to
function Missiles.FireGuidedRound(Gun, BulletData, Ammo)
	local Weapon  = Ammo.Weapon
	local Round   = Weapon.GuidedRound
	local Looks   = Ammo:ResolveModel("Flight", Weapon:GetType())
	local Caliber = BulletData.Caliber * 10
	local Name    = math.Round(Caliber, 2) .. "mm Guided Shell"

	return Missiles.FireRound(Gun, BulletData, {
		Motion     = "GuidedShell",
		Model      = Looks.Model,
		Bodygroup  = Looks.Bodygroup,
		Scale      = Caliber / 100,
		Guidance   = Weapon.Guidance,
		Fuze       = Weapon.Fuze,
		Navigation = Classes.GetTypeByName(Round.Navigation)(),
		Fields     = {
			Name           = Name,
			ShortName      = Name,
			EntType        = "Guided Shell",
			ViewCone       = Round.ViewCone,
			GLimit         = Round.GLimit * 9.81 * ACF.MeterToInch,
			ControlSurfMul = (Round.MaxAgilitySpeed * ACF.MeterToInch) ^ -2,
		},
	})
end
