AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

-- Local Vars -----------------------------------

local EMPTY       = { AmmoType = "Empty", PropMass = 0, ProjMass = 0, Tracer = 0 }
local ACF         = ACF
local Contraption = ACF.Contraption
local Classes     = ACF.Classes
local Launchers   = ACF.Launchers
local Missiles    = ACF.Missiles
local Utilities   = ACF.Utilities
local Clock       = Utilities.Clock
local Sounds      = Utilities.Sounds
local MaxDistance = ACF.LinkDistance * ACF.LinkDistance
local UnlinkSound = "physics/metal/metal_box_impact_bullet%s.wav"

-- Racks (ACF.Racks.*) and missiles (ACF.Missiles.*) are V2 classes addressed by short id (FQN suffix,
-- or CLASS.ID for missile groups). Resolve them from the registry.
local function GetRackClass(ID)
	local Direct = Classes.GetSubtypeByName("ACF.Racks.BaseRack", ID)
	if Direct then return Direct end

	for _, Class in ipairs(Classes.GetSubtypesAsList("ACF.Racks.BaseRack")) do
		if Classes.GetTypeName(Class):match("[^.]+$") == ID then return Class end
	end
end

local function GetMissileClass(ID)
	local Direct = Classes.GetSubtypeByName("ACF.Missiles.BaseMissile", ID)
	if Direct then return Direct end

	for _, Class in ipairs(Classes.GetSubtypesAsList("ACF.Missiles.BaseMissile")) do
		if Class.ID == ID or Classes.GetTypeName(Class):match("[^.]+$") == ID then return Class end
	end
end

local function ShortName(Class, Prefix)
	local Name = Classes.GetTypeName(Class):gsub("^" .. Prefix, "")
	return Name
end

-- Force unregisters an entity from the Count/Limit system in Sandbox
-- Kind of hacky but Garry's Mod doesn't provide this and we need to remove missiles
-- from the convar limit after firing
local function RemoveCount(player, str, ent)
	local key = player:UniqueID()
	g_SBoxObjects[key] = g_SBoxObjects[key] or {}
	g_SBoxObjects[key][str] = g_SBoxObjects[key][str] or {}

	local tab = g_SBoxObjects[key][str]
	if table.RemoveByValue(tab, ent) then
		player:GetCount(str)
		ent:RemoveCallOnRemove("GetCountUpdate")
	end
end

local function UpdateTotalAmmo(Entity)
	local Total = 0

	for Crate in pairs(Entity:ACF_GetUserVar("Crates") or {}) do
		if Crate:CanConsume() then
			Total = Total + Crate:CountSelectedRounds()
		end
	end

	Entity.TotalAmmo = Total

	WireLib.TriggerOutput(Entity, "Total Ammo", Total)
end

local function CheckDistantLink(Entity, Crate, EntPos)
	local CrateUnlinked = false

	if EntPos:DistToSqr(Crate:GetPos()) > MaxDistance then
		local Sound = UnlinkSound:format(math.random(1, 3))

		Sounds.SendSound(Entity, Sound, 70, math.random(99, 109), 1)
		Sounds.SendSound(Crate, Sound, 70, math.random(99, 109), 1)

		CrateUnlinked = Entity:Unlink(Crate)
	end

	return CrateUnlinked
end

do -- Crew loading ----------------------------
	--- Recalculates the load modifier of the rack
	--- @return number # The load modifier, always a usable value
	--- @return boolean # Whether the rack currently can't load at all, which stalls the reload
	function ENT:UpdateLoadMod()
		local LoadMod, IsAutoloaded = Launchers.RateLoaders(self, table.Count(self.MountPoints) == 1)
		local Length                = self.ClassData.BreechConfigs and self.BulletData.BodyLength
		local Width                 = self.BulletData.BodyWidth

		self.LoadCrewMod       = self.LoadCrewModOverride or LoadMod
		self.AutoloaderFeeding = IsAutoloaded

		-- Assuming it's loaded in 2 pieces for now
		Launchers.CheckBreechRoom(self, Length and Length * 0.5, Width, Width)

		-- A ground crew loading the rack works around whatever is in the way
		self.LoadBlocked = not self.LoadCrewModOverride and not self:RequirementsMet()

		return self.LoadCrewMod, self.LoadBlocked
	end

	function ENT:SetLoadModOverride(Efficiency)
		self.LoadCrewModOverride = Efficiency
	end

	--- Whether linked crew are spending their focus on loading this rack right now
	function ENT:IsCrewLoading()
		if self.AutoloaderFeeding then return false end

		for _, Point in pairs(self.MountPoints) do
			if Point.State == "Loading" then return true end
		end

		return false
	end
end

do -- Spawning and Updating --------------------
	local Inputs = {
		"Fire (Attempts to fire the next missile in line, or the selected one.)",
		"Reload (Attempts to load another missile into the rack.)",
		--"Unload (Does nothing.)",
		"Missile Index (Selects a specific slot on the rack to be fired next.)",
		"Fire Delay (Sets the delay at which missiles will be fired.)"
	}
	local Outputs = {
		"Ready (Returns 1 if the rack can fire a missile.)",
		"Status (Returns the current state of the rack.) [STRING]",
		"Ammo Type (Returns the name of the currently loaded ammo type.) [STRING]",
		"Shots Left (Returns the amount of missiles left in the rack.)",
		"Total Ammo (Returns the amount of missiles available for this rack.)",
		"Current Index (Returns the index of the currently selected hardpoint.)",
		"Rate of Fire (Returns the amount of missiles per minute the rack can fire.)",
		"Reload Time (Returns the amount of time in seconds it'll take to reload the currently selected hardpoint.)",
		"Missile (Returns the next missile to be fired.) [ENTITY]",
		"In Air (Returns 1 if a missile this rack fired is currently in the air.)",
		"Entity (The rack itself.) [ENTITY]"
	}

	ENT.ACF_StaticWireInputs  = Inputs
	ENT.ACF_StaticWireOutputs = Outputs

	-- Resolve the rack class and run its class-level verify (runs on raw client/dupe data).
	function ENT.ACF_OnVerifyClientData(ClientData)
		local ID = ClientData.Rack
		if istable(ID) then ID = ID.Type end

		local Rack = GetRackClass(ID) or Classes.GetTypeByName("ACF.Racks.1xRK")
		if Rack and Rack.VerifyData then Rack.VerifyData(ClientData, Rack) end
	end

	function ENT.ACF_CheckSpawnLimit(Player)
		return Player:CheckLimit("_acf_rack")
	end

	local function UpdateRack(Entity, Rack)
		Entity.ACF = Entity.ACF or {}

		Contraption.SetModel(Entity, Rack.Model)

		Entity:PhysicsInit(SOLID_VPHYSICS)
		Entity:SetMoveType(MOVETYPE_VPHYSICS)

		local RackID = ShortName(Rack, "ACF%.Racks%.")

		Entity.Name           = Rack.Name
		Entity.ShortName      = RackID
		Entity.EntType        = Rack.EntType
		Entity.Class          = RackID
		Entity.ClassData      = Rack
		Entity.Caliber        = Rack.Caliber or 0
		Entity.RackCaliber	  = Rack.Caliber or 0
		Entity.MagSize        = Rack.MagSize or 1
		Entity.ForcedIndex    = Entity.ForcedIndex and math.max(Entity.ForcedIndex, Entity.MagSize)
		Entity.PointIndex     = 1
		Entity.SoundPath      = Rack.Sound
		Entity.DefaultSound   = Rack.Sound
		Entity.CanDropMissile = Rack.CanDropMissile
		Entity.HideMissile    = Rack.HideMissile
		Entity.ProtectMissile = Rack.ProtectMissile
		Entity.MissileModel   = Rack.RackModel
		Entity.ReloadTime     = 1
		Entity.CurrentShot    = 0
		Entity.Spread         = Rack.Spread or 1
		Entity.InAirMissiles  = {}

		Entity:ACF_SetEntityName("ACF " .. Entity.Name)
		Entity:SetNWString("ACF_Class", Entity.Class)

		-- ACF.Activate(Entity, true) is invoked automatically by ACF_UpdateEntityData after this.
		Contraption.SetMass(Entity, Rack.Mass)

		do -- Removing old missiles
			for _, V in pairs(Entity.Missiles) do
				if IsValid(V) then V:Remove() end
			end
		end

		do -- Updating attachpoints
			local Points = Entity.MountPoints

			for K in pairs(Points) do
				Points[K].Removed = true
				Points[K] = nil
			end

			for K, V in pairs(Rack.MountPoints) do
				Points[K] = {
					Index = K,
					Position = V.Position,
					Angle = V.Angle or Angle(),
					Direction = V.Direction,
					BulletData = EMPTY,
					State = "Empty",
				}
			end

			Entity:UpdatePoint()
		end

		-- Breech information
		Entity.BreechIndex  = Entity:ACF_GetUserVar("BreechIndex") or 1
		local BreechConfigs = Rack.BreechConfigs
		local BreechConfig  = BreechConfigs and BreechConfigs.Locations[Entity.BreechIndex]
		if BreechConfig and BreechConfig.LPos then
			local MountPos = Entity.MountPoints[1].Position
			Entity.BreechPos = Vector(Entity:OBBCenter().x, MountPos.y, MountPos.z) + BreechConfig.LPos * (Entity:OBBMaxs() - Entity:OBBMins()) / 2
			Entity.BreechAng = BreechConfig.LAng
			Entity.BreechDir = BreechConfig.Direction or 1
		else
			Entity.BreechPos = Vector(Entity:OBBMins().x, 0, 0)
			Entity.BreechAng = Angle(0, 0, 0)
			Entity.BreechDir = 1
		end

		UpdateTotalAmmo(Entity)
	end

	-- Spawn-only init (runs before Entity:Spawn()).
	function ENT:ACF_PreSpawn()
		self.ACF          = {}
		self.Firing       = false
		self.Reloading    = false
		self.Spread       = 1
		self.ReloadTime   = 1
		self.FireDelay    = 1
		self.MountPoints  = {}
		self.Missiles     = {}
		self.ReloadTimers = {}

		duplicator.ClearEntityModifier(self, "mass")
	end

	-- Runs before each reconfigure (and on remove) while the OLD rack config is live, so the previous
	-- rack class can tear down.
	function ENT:ACF_OnEntityLast()
		local Rack = self:GetRack()
		if Rack and Rack.OnLast then Rack.OnLast(self, Rack) end
	end

	function ENT:ACF_PostUpdateEntityData()
		local Rack = self:GetRack()

		UpdateRack(self, Rack)

		if Rack.OnUpdate then Rack.OnUpdate(self, nil, Rack) end

		-- A reconfigure invalidates linked crates (no-op on a fresh spawn).
		for Crate in pairs(self:ACF_GetUserVar("Crates")) do self:Unlink(Crate) end
	end

	function ENT:ACF_PostSpawn()
		ACF.Hints.Set(self, "weapon_no_ammo", true)

		local Rack = self:GetRack()
		if Rack.OnSpawn then Rack.OnSpawn(self, nil, Rack) end

		ACF.AugmentedTimer(function(Config) self:UpdateLoadMod(Config) end, function() return IsValid(self) end, nil, {MinTime = 0.5, MaxTime = 1})

		WireLib.TriggerOutput(self, "Rate of Fire", 60)
		WireLib.TriggerOutput(self, "Reload Time", 1)

		timer.Create("ACF Rack Clock " .. self:EntIndex(), 3, 0, function()
			if not IsValid(self) then return end

			local Position = self:GetPos()
			for Link in pairs(self:ACF_GetUserVar("Crates")) do CheckDistantLink(self, Link, Position) end
		end)

		timer.Create("ACF Rack Ammo " .. self:EntIndex(), 1, 0, function()
			if not IsValid(self) then return end
			UpdateTotalAmmo(self)
		end)
	end

	-- Dynamic wire input: missiles that support a motor delay add it here (was the ACF_OnSetupInputs hook).
	function ENT:ACF_SetupWireIO(Inputs)
		local Rack = self:GetRack()
		if Rack and Rack.CanDropMissile then
			Inputs[#Inputs + 1] = "Motor Delay (A forced delay before igniting the missile's thruster)"
		end
	end

	ACF.RegisterLinkSource("acf_rack", "Crates", nil, true)
	ACF.RegisterLinkSource("acf_rack", "Computer", true, true)
	ACF.RegisterLinkSource("acf_rack", "Radar", true, true)

	hook.Add("cfw.contraption.entityAdded", "ACF_CFWRackIndex", function(contraption, ent)
		if ent:GetClass() == "acf_rack" then
			contraption.Racks = contraption.Racks or {}
			contraption.Racks[ent] = true
		end
	end)

	hook.Add("cfw.contraption.entityRemoved", "ACF_CFWRackUnIndex", function(contraption, ent)
		if ent:GetClass() == "acf_rack" then
			contraption.Racks = contraption.Racks or {}
			contraption.Racks[ent] = nil
		end
	end)

	-- Tracks the turret a rack is mounted to, for turret auto-leveling
	function ENT:CFW_OnParentedTo(_, NewParent)
		if not IsValid(NewParent) then return end
		if NewParent:GetClass() == "acf_turret_rotator" then NewParent = NewParent:GetTable().Turret end

		self.BreechReference = NewParent
	end
end ---------------------------------------------

do -- Custom ACF damage ------------------------
	local Damage     = ACF.Damage
	local Effects    = ACF.Utilities.Effects
	local SparkSound = "ambient/energy/spark%s.wav"

	local function ShowDamage(Rack, Point)
		local Position = Rack:LocalToWorld(Point.Position)

		local EffectTable = {
			Magnitude = math.Rand(0.5, 1),
			Radius = 1,
			Scale = 1,
			Start = Position,
			Origin = Position,
			Normal = VectorRand(),
		}

		Effects.CreateEffect("Sparks", EffectTable, true, true)

		Sounds.SendSound(Rack, SparkSound:format(math.random(6)), math.random(55, 65), math.random(99, 101), 1)

		timer.Simple(math.Rand(0.5, 2), function()
			if not IsValid(Rack) then return end
			if not Point.Disabled then return end
			if Point.Removed then return end

			ShowDamage(Rack, Point)
		end)
	end

	function ENT:ACF_OnDamage(DmgResult, DmgInfo)
		local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo) -- Calling the standard prop damage function

		if not HitRes.Kill then
			local Ratio = self.ACF.Health / self.ACF.MaxHealth
			local Index = math.random(1, self.MagSize) -- Since we don't receive an impact position, we have to rely on RNG
			local Point = self.MountPoints[Index]
			local Affected

			-- Missile dropping
			if not self.ProtectMissile then
				local Missile = Point.Round

				if IsValid(Missile) and math.random() > 0.9 * Ratio then
					Missiles.Launch(Missile, { Velocity = self.ACF_Velocity, Misfire = true })

					self:UpdateLoad(Point)

					Affected = true
				end
			end

			-- Mountpoint jamming
			if not Point.Disabled and math.random() > 0.9 * Ratio then
				Point.Disabled = true

				Affected = true
			end

			if Affected then
				if Index == self.PointIndex then
					self.PointIndex = self:GetNextMountPoint("Loaded", Index) or 1
				end

				self:UpdatePoint()

				ShowDamage(self, Point)
			end
		end

		return HitRes -- This function needs to return HitRes
	end

	function ENT:ACF_OnRepaired(_, _, _, NewHealth)
		local Ratio = NewHealth / self.ACF.MaxHealth

		if Ratio >= 1 then
			for _, Point in pairs(self.MountPoints) do
				if Point.Disabled then
					Point.Disabled = nil
				end
			end

			self:UpdatePoint()
		end
	end
end ---------------------------------------------

do -- Entity Link/Unlink -----------------------
	ACF.RegisterClassLink("acf_rack", "acf_ammo", function(Weapon, Target)
		local Crates = Weapon:ACF_GetUserVar("Crates")

		if Crates[Target] then return false, "This rack is already linked to this crate." end
		if Target.Weapons[Weapon] then return false, "This rack is already linked to this crate." end
		if Target.IsRefill then return false, "Refill crates cannot be linked!" end
		if Target:GetPos():DistToSqr(Weapon:GetPos()) > MaxDistance then return false, "This crate is too far away from this rack." end

		-- Ammo-side blacklist is keyed by weapon FQN (use the crate's missile WeaponType, not its
		-- short .Class); weapon-side blacklist is the missile's own list of disallowed ammo FQNs.
		local Blacklist  = Target.RoundData.Blacklist
		local MissileWep = Target:GetWeapon()

		if Blacklist[Target.BulletData.WeaponType] or (MissileWep.Blacklist and MissileWep.Blacklist[Target.BulletData.AmmoType]) then
			return false, "That round type cannot be used with this missile!"
		end

		local Result, Message = ACF.CanLinkRack(Weapon:ACF_GetUserVar("Rack"), Target:ACF_GetUserVar("Weapon"))

		if not Result then return Result, Message end

		Target.Weapons[Weapon] = true
		Crates[Target] = true

		ACF.Hints.Set(Weapon, "weapon_no_ammo", false)
		ACF.Hints.Set(Target, "ammo_no_weapon", false)

		Weapon:UpdateOverlay()
		Target:UpdateOverlay()

		local function AttemptReload(Weapon, Target, Instant)
			if IsValid(Weapon) and IsValid(Target) and Target:CanConsume() then
				Weapon:Reload(Instant)
			end
		end

		if Weapon.State == "Empty" then -- When linked to an empty weapon, attempt to load it
			if Weapon.HasInitialLoaded and Weapon.HasCompletedInitialLoad then
				timer.Simple(1, function()
					AttemptReload(Weapon, Target)
				end)
			else
				Weapon.HasInitialLoaded = true

				timer.Simple(ACF.InitReloadDelay, function()
					if IsValid(Weapon) then
						for _ = 1, #Weapon.MountPoints do
							AttemptReload(Weapon, Target, true)
						end
					end
				end)
			end
		end

		return true, "Rack linked successfully."
	end)

	ACF.RegisterClassUnlink("acf_rack", "acf_ammo", function(Weapon, Target)
		local Crates = Weapon:ACF_GetUserVar("Crates")

		if Crates[Target] or Target.Weapons[Weapon] then
			if Weapon.CurrentCrate == Target then
				Weapon.CurrentCrate = next(Crates, Target)
			end

			Target.Weapons[Weapon] = nil
			Crates[Target] = nil

			ACF.Hints.Set(Weapon, "weapon_no_ammo", not next(Crates))
			ACF.Hints.Set(Target, "ammo_no_weapon", not next(Target.Weapons))

			Weapon:UpdateOverlay()
			Target:UpdateOverlay()

			return true, "Weapon unlinked successfully."
		end

		return false, "This rack is not linked to this crate."
	end)
end ---------------------------------------------

do -- Entity Inputs ----------------------------
	WireLib.AddInputAlias("Launch Delay", "Motor Delay")

	ACF.AddInputAction("acf_rack", "Fire", function(Entity, Value)
		if Entity.Firing == tobool(Value) then return end

		Entity.Firing = tobool(Value)

		if Entity:CanShoot() then
			Entity:Shoot()
		end
	end)

	ACF.AddInputAction("acf_rack", "Reload", function(Entity, Value)
		if Entity.Reloading == tobool(Value) then return end

		Entity.Reloading = tobool(Value)

		Entity:Reload()
	end)

	ACF.AddInputAction("acf_rack", "Unload", function(Entity, Value)
		if tobool(Value) then
			Entity:Unload()
		end
	end)

	ACF.AddInputAction("acf_rack", "Missile Index", function(Entity, Value)
		Entity.ForcedIndex = Value > 0 and math.min(Value, Entity.MagSize) or nil

		Entity:UpdatePoint()

		if Entity.ForcedIndex then
			Sounds.SendSound(Entity, "buttons/blip2.wav", 70, math.random(99, 101), 1)
		end
	end)

	ACF.AddInputAction("acf_rack", "Fire Delay", function(Entity, Value)
		local New = math.Clamp(Value, 0.1, 1)

		Entity.FireDelay = New

		WireLib.TriggerOutput(Entity, "Rate of Fire", 60 / New)
	end)

	ACF.AddInputAction("acf_rack", "Motor Delay", function(Entity, Value)
		Entity.LaunchDelay = Value > 0 and math.min(Value, 1) or nil
	end)
end ---------------------------------------------

do -- Entity Overlay ----------------------------
	-- Loading requirements are only worth listing while a mount point waits on them, ground crews bypass them
	function ENT:ACF_ShowRequirements()
		if self.LoadCrewModOverride then return false end

		for _, Mount in ipairs(self.MountPoints) do
			if Mount.State ~= "Loaded" then return true end
		end

		return false
	end

	function ENT:ACF_UpdateOverlayState(State)
		local Delay  = math.Round(self.FireDelay, 2)
		local Reload = math.Round(self.ReloadTime, 2)
		local Bullet = self.BulletData
		local Ammo   = (Bullet.WeaponType and (ACF.GetLegacyStyleClassName(Bullet.WeaponType) .. " ") or "") .. (Bullet.AmmoType and ACF.GetLegacyStyleClassName(Bullet.AmmoType) or "Empty")
		if self.Jammed then
			local _, Detail = ACF.Diagnostics.Describe("rack_jammed")

			State:AddError(Detail, "rack_jammed")
		else
			State:AddLabel(self.State)
		end

		local ReadyToFire = 0
		for _, Mount in ipairs(self.MountPoints) do
			if Mount.State == "Loaded" then
				ReadyToFire = ReadyToFire + 1
			end
		end

		State:AddKeyValue("Loaded ammo", Ammo)
		State:AddNumber("Mounted", self.CurrentShot)
		State:AddNumber("Ready to fire", ReadyToFire)
		State:AddNumber("Reload time", Reload, (Reload >= 1 and Reload < 2) and " second" or " seconds")
		State:AddNumber("Fire delay", Delay, (Delay >= 1 and Delay < 2) and " second" or " seconds")
	end
end ---------------------------------------------

local SpawnMissile

do -- Missile spawning -------------------------
	local NO_OFFSET = Vector()

	local function GetMissileAngPos(Data, Point)
		local Offset   = Data.Offset or NO_OFFSET
		local Position = Point.Position

		if Point.Direction then -- If no Direction is given then the point is centered
			local Radius = (Data.Diameter or Data.Caliber) * ACF.MmToInch * 0.5 -- Getting the radius in inches

			Position = Position + Point.Direction * Radius
		end

		Position = Position + Offset

		return Position, Point.Angle
	end

	function SpawnMissile(Rack, Point, Spec, Color)
		local Pos, Ang  = GetMissileAngPos(Spec.Weapon, Point)
		local RackOwner = Rack:CPPIGetOwner()

		return Missiles.Create(Spec, {
			Owner     = IsValid(RackOwner) and RackOwner or game.GetWorld(),
			Pos       = Rack:LocalToWorld(Pos),
			Ang       = Rack:LocalToWorldAngles(Ang),
			Launcher  = Missiles.RackLauncher(Rack, Point),
			Parent    = Rack,
			Protected = Rack.ProtectMissile,
			Color     = Color,
			Model     = Rack.MissileModel,
		})
	end
end ---------------------------------------------

do -- Firing -----------------------------------
	local function ShootMissile(Rack, Point)
		local Ang = Rack:LocalToWorldAngles(Point.Angle)
		local Cone = math.tan(math.rad(Rack:GetSpread()))
		local RandDir = (Rack:GetUp() * math.Rand(-1, 1) + Rack:GetRight() * math.Rand(-1, 1)):GetNormalized()
		local Spread = Cone * RandDir * (math.random() ^ (1 / ACF.GunInaccuracyBias))
		local ShootDir = (Ang:Forward() + Spread):GetNormalized()

		local Round   = Point.Round
		local Missile = isentity(Round) and Round or SpawnMissile(Rack, Point, Round.Spec, Round.Color)
		if not Missile then return end

		Missiles.Launch(Missile, {
			Velocity   = Rack.ACF_Velocity,
			Direction  = ShootDir,
			MotorDelay = Rack.LaunchDelay,
		})
		local LimitOwner = Missile.LimitOwner
		if Missile.LimitConVar and IsValid(LimitOwner) then
			RemoveCount(LimitOwner, Missile.LimitConVar.Name, Missile)
		end

		Rack.LastFired = Missile

		-- Track in air missiles
		Rack.InAirMissiles[Missile] = true
		Missile:CallOnRemove("ACF_Rack_Remove" .. Missile:EntIndex(), function()
			if not IsValid(Rack) then return end
			Rack.InAirMissiles[Missile] = nil
			WireLib.TriggerOutput(Rack, "In Air", next(Rack.InAirMissiles) and 1 or 0)
		end)
		WireLib.TriggerOutput(Rack, "In Air", next(Rack.InAirMissiles) and 1 or 0)

		Rack:UpdateLoad(Point)

		-- Mark contraption as in combat when firing
		local Contraption = Rack:CFW_GetContraption()
		if Contraption then
			Contraption.InCombat = engine.TickCount()
		end
	end

	-------------------------------------------------------------------------------

	function ENT:CanShoot()
		if self.RetryShoot then return false end
		if not self.Firing then return false end
		if not ACF.RacksCanFire then return false end
		if ACF.IsDestroyed(self) then return false end

		return true
	end

	function ENT:GetSpread()
		return self.Spread * ACF.GunInaccuracyScale
	end

	function ENT:Shoot()
		local Index, Point = self:GetNextMountPoint("Loaded", self.PointIndex)
		local Delay = self.FireDelay
		local CanFire = hook.Run("ACF_PreFireWeapon", self)

		if Index and CanFire then
			ShootMissile(self, Point)

			self.PointIndex = self:GetNextMountPoint("Loaded", Index) or 1

			self:UpdatePoint()
		else
			Sounds.SendSound(self, "weapons/pistol/pistol_empty.wav", 70, math.random(99, 101), 1)

			Delay = 1
		end

		if not self.RetryShoot then
			self.RetryShoot = true

			timer.Simple(Delay, function()
				if not IsValid(self) then return end

				self.RetryShoot = nil

				if self:CanShoot() then
					self:Shoot()
				end
			end)
		end

		timer.Simple(1, function()
			if not IsValid(self) then return end

			self:Reload()
		end)
	end
end ---------------------------------------------

do -- Loading ----------------------------------
	local function GetNextCrate(Rack)
		local Crates = Rack:ACF_GetUserVar("Crates")

		if not next(Crates) then return end -- No crates linked to this gun

		local Select = next(Crates, Rack.CurrentCrate) or next(Crates)
		local Start = Select

		repeat
			if Select:CanConsume() then return Select end

			Select = next(Crates, Select) or next(Crates)
		until Select == Start -- If we've looped back around to the start then there's nothing to use
	end

	-- What goes on a mount point. Racks that hide their missiles get a stand-in, which becomes one when it's fired
	local function CreateRound(Rack, Point, Crate, LimitConVar, Owner)
		local Spec = Missiles.SpecFromCrate(Crate)
		if not Spec then return end

		local Color = ACF.GetTracerColor(Crate, 0) -- Missile crates hold one kind of round
		local Round

		if Rack.HideMissile then
			Round = { Spec = Spec, BulletData = Spec.BulletData, ReloadTime = Missiles.GetReloadTime(Spec), Color = Color }
		else
			Round = SpawnMissile(Rack, Point, Spec, Color)
			if not Round then return end

			if LimitConVar and IsValid(Owner) then
				Round.LimitConVar = LimitConVar
				Round.LimitOwner  = Owner
				Owner:AddCount(LimitConVar.Name, Round)
			end
		end

		Sounds.SendSound(Rack, "acf_missiles/fx/bomb_reload.mp3", 70, math.random(99, 101), 1)

		return Round
	end

	-------------------------------------------------------------------------------

	function ENT:CanReload()
		local SelfTable = self:GetTable()

		if SelfTable.RetryReload then return false end
		if not ACF.RacksCanFire then return false end
		if SelfTable.Disabled then return false end
		if SelfTable.MagSize == SelfTable.CurrentShot then return false end

		return true
	end

	-- TODO: Once Unloading gets implemented, racks have to unload missiles if no empty mountpoint is found.
	function ENT:Reload(Instant)
		if not self:CanReload() then return end

		local Index, Point = self:GetNextMountPoint("Empty")
		local Crate = GetNextCrate(self)

		local LimitConVar, Owner
		if IsValid(Crate) and Crate.BulletData then
			local Length  = Crate.BulletData.BodyLength
			local Width   = Crate.BulletData.BodyWidth
			local IdClass = GetMissileClass(Crate.BulletData.WeaponType)

			if Length then self:SetNW2Vector("MissileSize", Vector(Length, Width, Width)) end

			LimitConVar = IdClass and IdClass.LimitConVar

			if LimitConVar then
				Owner = self:CPPIGetOwner()
				if IsValid(Owner) and not Owner:CheckLimit(LimitConVar.Name) then return end
			end
		end

		if not self.Firing and Index and Crate and not CheckDistantLink(self, Crate, self:GetPos()) then
			local Round = CreateRound(self, Point, Crate, LimitConVar, Owner)
			if not Round then return end

			local IdealTime  = Round.ReloadTime
			local ReloadTime = IdealTime / self.LoadCrewMod

			Point.NextFire = Clock.CurTime + ReloadTime
			Point.State    = "Loading"

			self:UpdateLoad(Point, Round)
			ACF.RefreshLinkedCrews(self) -- Before the reload samples their efficiency

			self.CurrentCrate = Crate
			self.ReloadTime   = ReloadTime

			WireLib.TriggerOutput(self, "Reload Time", ReloadTime)

			Crate:Consume()

			self:SetNW2Int("BreechIndex", self.BreechIndex or 1)

			local ReloadLoop = function(Config)
				local Eff, Blocked = self:UpdateLoadMod()
				local Time = IdealTime / (Eff or 1)

				-- Keeps NextFire tracking the real remaining time, a stalled reload lets the last one run out
				if not Blocked and Config and Config.Goal then
					Point.NextFire = Clock.CurTime + math.max(Config.Goal - Config.Progress, 0) / (Eff or 1)
				end

				if IsValid(self.Autoloader) then self.Autoloader:PlayLoadSound(self, Config, Blocked) end

				self.ReloadTime = Time

				WireLib.TriggerOutput(self, "Reload Time", Time)
				WireLib.TriggerOutput(self, "Rate of Fire", 60 / Time)

				return Eff, Blocked
			end

			local ReloadFinish = function()
				if not IsValid(self) or Point.Removed then
					if IsValid(Crate) then Crate:Consume(-1) end

					return
				end

				self.HasCompletedInitialLoad = true

				if Point.Round == Round then -- The missile can be destroyed while it's being loaded
					Sounds.SendSound(self, "acf_missiles/fx/weapon_select.mp3", 70, math.random(99, 101), 1)
					Point.State = "Loaded"
					Point.NextFire = nil

					self:UpdatePoint()
				end

				ACF.RefreshLinkedCrews(self)
			end

			if Instant then
				ReloadLoop()
				ReloadFinish()
				return true
			end

			self.ReloadTimers[Point] = ACF.ProgressTimer(
				self, ReloadLoop, ReloadFinish, {MinTime = 1.0,	MaxTime = 3.0, Progress = 0, Goal = IdealTime}
			)
		end

		self.RetryReload = true

		timer.Simple(1, function()
			if not IsValid(self) then return end

			self.RetryReload = nil

			self:Reload()
		end)
	end
end ---------------------------------------------

do -- Unloading --------------------------------
	function ENT:Unload()
		-- TODO: Implement missile unloading
	end
end ---------------------------------------------

do	-- Overlay/networking
	util.AddNetworkString("ACF.RequestRackInfo")

	net.Receive("ACF.RequestRackInfo", function(_, Ply)
		local Rack = net.ReadEntity()
		if not IsValid(Rack) or Rack:GetClass() ~= "acf_rack" then return end

		local RackInfo	= {}
		local Crates	= {}

		local Computer, Radar = Rack:ACF_GetUserVar("Computer"), Rack:ACF_GetUserVar("Radar")

		if IsValid(Computer) then
			RackInfo.HasComputer	= true
			RackInfo.Computer	= Computer:EntIndex()
		end

		if IsValid(Radar) then
			RackInfo.HasRadar	= true
			RackInfo.Radar	= Radar:EntIndex()
		end

		RackInfo.MountPoints	= {}

		for _, Point in pairs(Rack.MountPoints) do
			RackInfo.MountPoints[#RackInfo.MountPoints + 1] = {Pos = Point.Position, Ang = Point.Angle, Index = Point.Index}
		end

		for Crate in pairs(Rack:ACF_GetUserVar("Crates")) do
			Crates[#Crates + 1] = Crate:EntIndex()
		end

		net.Start("ACF.RequestRackInfo")
			net.WriteEntity(Rack)
			net.WriteString(util.TableToJSON(RackInfo))
			net.WriteString(util.TableToJSON(Crates))
		net.Send(Ply)
	end)
end

do -- Misc -------------------------------------
	local function GetPosition(Entity)
		local PhysObj = Entity:GetPhysicsObject()

		if not IsValid(PhysObj) then return Entity:GetPos() end

		return Entity:LocalToWorld(PhysObj:GetMassCenter())
	end

	function ENT:GetCost()
		local selftbl = self:GetTable()
		local Class   = selftbl.ClassData

		if Class.Cost then return Class.Cost end -- Flat override for outliers

		return selftbl.MagSize * (Class.CostPerSlot or 1.8)
	end

	function ENT:Enable()
		self.Firing = tobool(self.Inputs.Fire.Value)
		self.Reloading = tobool(self.Inputs.Reload.Value)

		if self:CanShoot() then
			self:Shoot()
		end

		self:Reload()
	end

	function ENT:Disable()
		self.Firing = false
		self.Reloading = false
	end

	function ENT:SetState(State)
		self.State = State
		self.MagazineReloading = State ~= "Loaded" -- Racks reload per shot, mirroring a gun's magazine reload for fire_control.lua's leveling check

		self:UpdateOverlay()

		WireLib.TriggerOutput(self, "Status", State)
		WireLib.TriggerOutput(self, "Ready", State == "Loaded" and 1 or 0)

		UpdateTotalAmmo(self)
	end

	function ENT:GetNextMountPoint(State, CustomStart)
		local MountPoints = self.MountPoints

		if self.ForcedIndex then
			local Index = self.ForcedIndex
			local Data = MountPoints[Index]

			if not Data.Disabled and Data.State == State then
				return Index, Data
			end
		else
			local Index = CustomStart or next(MountPoints)
			local Data = MountPoints[Index]
			local Start = Index

			repeat
				if not Data.Disabled and Data.State == State then
					return Index, Data
				end

				Index = next(MountPoints, Index) or next(MountPoints)
				Data = MountPoints[Index]
			until Index == Start
		end
	end

	function ENT:UpdatePoint()
		local Index      = self.ForcedIndex or self.PointIndex
		local Point      = self.MountPoints[Index]
		local BulletData = Point.BulletData
		local Round      = Point.Round

		self.BulletData = BulletData
		self.Caliber    = BulletData.Caliber and BulletData.Caliber * 10 or self.Caliber -- mm like guns, kept while reloading
		self.NextFire   = Point.NextFire
		self.Jammed     = Point.Disabled

		self:SetState(self.Jammed and "Jammed" or Point.State)

		WireLib.TriggerOutput(self, "Ammo Type", BulletData.AmmoType)
		WireLib.TriggerOutput(self, "Current Index", Index)
		WireLib.TriggerOutput(self, "Reload Time", Round and Round.ReloadTime or 1)
		WireLib.TriggerOutput(self, "Missile", IsValid(Round) and Round or nil)
	end

	function ENT:UpdateLoad(Point, Round)
		if Point.Removed then return end

		local Index = Point.Index

		if Point.Round ~= Round then
			local Added = (Round and 1 or 0) - (Point.Round and 1 or 0)

			Point.Round          = Round
			self.Missiles[Index] = IsValid(Round) and Round or nil
			self.CurrentShot     = self.CurrentShot + Added

			WireLib.TriggerOutput(self, "Shots Left", self.CurrentShot)

			if self.HideMissile then self:UpdateMass() end
		end

		Point.BulletData = Round and Round.BulletData or EMPTY
		Point.NextFire   = Round and Point.NextFire or nil
		Point.State      = Round and Point.State or "Empty"

		self:UpdatePoint()
	end

	-- Hidden rounds aren't entities, so the rack weighs as much as both
	function ENT:UpdateMass()
		local Mass = self.ClassData.Mass

		for _, Point in pairs(self.MountPoints) do
			if Point.Round then Mass = Mass + (Point.Round.Spec.Weapon.Mass or 10) end
		end

		Contraption.SetMass(self, Mass)
	end

	function ENT:Think()
		local Time     = Clock.CurTime
		local Previous = self.ACF_Position
		local Current  = GetPosition(self)

		self.LastThink = self.LastThink or Time -- Why isn't this handled propperly?

		self.ACF_Position = Current

		if Previous then
			local DeltaTime = Time - self.LastThink

			self.ACF_Velocity = (Current - Previous) / DeltaTime
		else
			self.ACF_Velocity = Vector()
		end

		self:NextThink(Time)

		self.LastThink = Time

		return true
	end

	-- Remove-only teardown. Captured by AutoRegisterV2 as OrigOnRemove; the generated OnRemove runs
	-- ACF_OnEntityLast (which fires the rack class' OnLast) + WireLib cleanup around this.
	function ENT:OnRemove(IsFullUpdate)
		if IsFullUpdate then return end

		for _, Point in pairs(self.MountPoints) do
			if IsValid(Point.Round) then
				Point.Round:Remove()
			end

			Point.Removed = true
		end

		timer.Remove("ACF Rack Clock " .. self:EntIndex())
		timer.Remove("ACF Rack Ammo " .. self:EntIndex())
	end
end ---------------------------------------------
