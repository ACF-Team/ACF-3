--[[
This is the main server side file for the gun entity.

Crew relevant functions:
- ENT:UpdateLoadMod(LastTime) -- Updates the load modifier for the gun
- ENT:FindNextCrate(Current, Check, ...) -- Finds the next crate that can be used for the gun
]]--

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

-- Local Vars -----------------------------------

local ACF         	= ACF
local Contraption 	= ACF.Contraption
local Classes     	= ACF.Classes
local Utilities   	= ACF.Utilities
local Clock       	= Utilities.Clock
local Sounds      	= Utilities.Sounds
local Launchers   	= ACF.Launchers
local TimerCreate 	= timer.Create
local TimerRemove 	= timer.Remove
local TraceLine 	= util.TraceLine
local EMPTY       	= { AmmoType = "Empty", PropMass = 0, ProjMass = 0, Tracer = 0 }
local Debug		 	= ACF.Debug

local ENTITY  = FindMetaTable("Entity")
-- local PHYSOBJ = FindMetaTable("PhysObj")
local VECTOR  = FindMetaTable("Vector")
local ANGLE   = FindMetaTable("Angle")

local COLOR_RED   = Color(255, 0, 0)
local COLOR_GREEN = Color(0, 255, 0)

-- Helper functions
local function UpdateTotalAmmo(Entity)
	local Total = 0

	for Crate in pairs(Entity:ACF_GetUserVar("Crates") or {}) do
		if Crate:CanConsume() then
			Total = Total + Crate:CountSelectedRounds()
		end
	end

	Total = Total + math.max(Entity.Magazine:Count() - 1, 0) -- The rounds waiting behind the chambered one

	Entity.TotalAmmo = Total

	WireLib.TriggerOutput(Entity, "Total Ammo", Total)

	-- Belt feds have no magazine; "shots left" tracks the linked crates, updated here so resupply shows
	if Entity.IsBelted then
		Entity.CurrentShot = Total
		WireLib.TriggerOutput(Entity, "Shots Left", Total)
	end
end

-- TODO: Maybe move this logic to crates?
local function CheckValid(v, Gun)
	return IsValid(v) and v.Weapons[Gun]
end

local function CheckConsumable(v, Gun)
	return CheckValid(v, Gun) and v:CanConsume()
end

local function CheckRestockable(v, Gun)
	return CheckValid(v, Gun) and v:CanRestock()
end

local function CheckUnloadable(v, Gun, BulletData)
	return CheckValid(v, Gun) and v:CanRestock() and v:CanReturnRound(BulletData)
end

local ENT_UpdateLoadMod
local ENT_FindPropagator

do -- Random timer crew stuff
	local FilterGun, FilterCrew, FilterParent, FilterFn
	function FilterFn(x)
		return not (
			x == FilterGun
			or x.noradius
			or x == FilterCrew
			or x == FilterParent
			or not ACF.SharesContraptionOrOwner(FilterGun, x)
			or x:IsPlayer()
			or ACF.GlobalFilter[ENTITY.GetClass(x)]
		)
	end

	local TraceResult  = {}
	local TraceResult2 = {}
	local TraceConfig = {start = Vector(), endpos = Vector(), filter = nil, output = TraceResult}
	-- Crew that lost sight of the breech during the last UpdateLoadMod
	local BlockedCrew = 0
	-- Calculates the reload efficiency between a Crew, one of it's guns and an ammo crate
	local function GetReloadEff(Crew, Gun, Ammo)
		local GunTable  = ENTITY.GetTable(Gun)
		local CrewTable = ENTITY.GetTable(Crew)
		local BreechPos = ENTITY.LocalToWorld(Gun, GunTable.BreechPos)
		local CrewPos   = ENTITY.LocalToWorld(Crew, CrewTable.CrewModel.ScanOffsetL)
		local AmmoPos   = ENTITY.GetPos(Ammo)
		local D1 = VECTOR.Distance(CrewPos, BreechPos)
		local D2 = VECTOR.Distance(CrewPos, AmmoPos)

		TraceConfig.start = CrewPos
		TraceConfig.endpos = BreechPos
		TraceConfig.filter = FilterFn
		FilterGun = Gun
		FilterCrew = Crew
		FilterParent = ENTITY.GetParent(Gun)
		TraceLine(TraceConfig)

		if Debug.SetDeveloperLevel(2) then
			Debug.SetTarget(Gun:CPPIGetOwner())
			Debug.Line(CrewPos, TraceResult.HitPos, 1, COLOR_GREEN, true)
			Debug.Line(TraceResult.HitPos, BreechPos, 1, COLOR_RED, true)
		end

		local LOSBlocked = ACF.LegalChecks and TraceResult.Hit

		ACF.Hints.Set(Crew, "crew_breech_los", LOSBlocked, LOSBlocked and { Gun = Gun, Blocker = TraceResult.Entity } or nil)
		Crew:UpdateOverlay()
		-- A crew member who can't reach the breech contributes nothing
		if TraceResult.Hit then
			BlockedCrew = BlockedCrew + 1
			return 0
		end

		return Crew.TotalEff * ACF.Normalize(D1 + D2, ACF.LoaderWorstDist, ACF.LoaderBestDist)
	end

	--- Recalculates the load modifier of the gun
	--- @return number # The load modifier, always a usable value
	--- @return boolean # Whether the gun currently can't load at all, which stalls the reload
	function ENT_UpdateLoadMod(self)
		local SelfTbl = ENTITY.GetTable(self)

		SelfTbl.CrewsByType = SelfTbl.CrewsByType or {}
		if IsValid(SelfTbl.Autoloader) and not ACF.IsDestroyed(SelfTbl.Autoloader) then
			local Sum1, AutoBlocked = SelfTbl.Autoloader:GetReloadEffAuto(self, SelfTbl.CurrentCrate)
			SelfTbl.LoadCrewMod = math.Clamp(Sum1, ACF.AutoloaderFallbackCoef, ACF.AutoloaderMaxBonus)
			SelfTbl.AutoloaderFeeding = true

			self:SetRequirement("weapon_autoloader_ready", not AutoBlocked, { Autoloader = SelfTbl.Autoloader })
			self:SetRequirement("weapon_loader_sight", true)
		else
			SelfTbl.AutoloaderFeeding = false
			BlockedCrew = 0
			local Sum1, Count1 = ACF.WeightedLinkSum(SelfTbl.CrewsByType.Loader or {}, GetReloadEff, self, SelfTbl.CurrentCrate or self)
			local Sum2, Count2 = ACF.WeightedLinkSum(SelfTbl.CrewsByType.Commander or {}, GetReloadEff, self, SelfTbl.CurrentCrate or self)
			local Sum3, Count3 = ACF.WeightedLinkSum(SelfTbl.CrewsByType.Gunner or {}, GetReloadEff, self, SelfTbl.CurrentCrate or self)
			SelfTbl.LoadCrewMod = math.Clamp(Sum1 + Sum2 + Sum3, ACF.CrewFallbackCoef, ACF.LoaderMaxBonus)
			-- A crewed gun only stalls once every last crew member has lost sight of the breech
			local CrewCount = Count1 + Count2 + Count3

			self:SetRequirement("weapon_autoloader_ready", true)
			self:SetRequirement("weapon_loader_sight", BlockedCrew < CrewCount or CrewCount == 0)
		end

		-- Check space behind breech
		local IsBlocked, Room = false, nil

		if ACF.LegalChecks and SelfTbl.BulletData and SelfTbl.ClassData.BreechConfigs then
			-- Check assuming 2 piece for now.
			local ShellLength = (SelfTbl.BulletData.RoundLength or ((SelfTbl.BulletData.PropLength or 0) + (SelfTbl.BulletData.ProjLength or 0))) / ACF.InchToCm / 2
			local p1 = SelfTbl.BreechPos
			local p2 = p1 - SelfTbl.BreechAng:Forward() * ShellLength
			local wp1, wp2 = ENTITY.LocalToWorld(self, p1), ENTITY.LocalToWorld(self, p2)

			TraceConfig.start = wp1
			TraceConfig.endpos = wp2
			TraceConfig.filter = function(x) return not (x == self or x == ENTITY.GetParent(self) or x.noradius or x.IsACFAutoloader or not ACF.SharesContraptionOrOwner(self, x) or x:IsPlayer() or ACF.GlobalFilter[ENTITY.GetClass(x)]) end
			TraceLine(TraceConfig)

			if Debug.SetDeveloperLevel(2) then
				Debug.SetTarget(self:CPPIGetOwner())
				Debug.Line(wp1, TraceResult.HitPos, 1, COLOR_GREEN, true)
				Debug.Line(TraceResult.HitPos, wp2, 1, COLOR_RED, true)
			end

			-- Additional Randomized check just in case
			local tr2
			local rp1, rp2
			if not TraceResult.Hit then
				local rb = Vector(0, SelfTbl.BreechWidth or 0, SelfTbl.BreechHeight or 0) / 2 * VectorRand()
				rp1 = p1 + rb
				rp2 = p2 + rb
				local wrp1, wrp2 = ENTITY.LocalToWorld(self, rp1), ENTITY.LocalToWorld(self, rp2)

				TraceConfig.start = wrp1
				TraceConfig.endpos = wrp2
				-- A temporary switch of output...
				TraceConfig.output = TraceResult2
				TraceLine(TraceConfig)
				TraceConfig.output = TraceResult
				tr2 = TraceResult2

				if Debug.SetDeveloperLevel(2) then
					Debug.SetTarget(self:CPPIGetOwner())
					Debug.Line(wrp1, tr2.HitPos, 1, COLOR_GREEN, true)
					Debug.Line(tr2.HitPos, wrp2, 1, COLOR_RED, true)
				end
			end

			IsBlocked = TraceResult.Hit or (tr2 and tr2.Hit)

			-- The blocking trace, local to the gun so the drawing follows it
			if IsBlocked then
				local First = TraceResult.Hit
				local Hit   = First and TraceResult or tr2

				Room = {
					Blocker = Hit.Entity,
					From    = First and p1 or rp1,
					To      = First and p2 or rp2,
					HitPos  = ENTITY.WorldToLocal(self, Hit.HitPos),
				}
			end
		end

		self:SetRequirement("weapon_breech_room", not IsBlocked, Room)

		local Blocked = not self:RequirementsMet()

		SelfTbl.LoadBlocked = Blocked

		return SelfTbl.LoadCrewMod, Blocked
	end
	ENT.UpdateLoadMod = ENT_UpdateLoadMod

	--- Finds the turret ring or baseplate from a gun
	--- If an entity is specified, returns the first match
	--- This should be improved later.
	function ENT_FindPropagator(self, Test)
		local Temp
		local TempTbl

		Temp = ENTITY.GetParent(self)
		if Temp == Test then return Temp end

		-- Possibly a vertical turret, or servos/actuators between it and the horizontal
		TempTbl = IsValid(Temp) and ENTITY.GetTable(Temp)
		Temp = (TempTbl and TempTbl.IsACFTurret and TempTbl.Turret == "Turret-V") and ENTITY.GetParent(Temp) or Temp
		if Temp == Test then return Temp end

		TempTbl = IsValid(Temp) and ENTITY.GetTable(Temp)
		while TempTbl and TempTbl.IsACFTurret and TempTbl.IsPassthrough do
			Temp    = ENTITY.GetParent(Temp)
			TempTbl = IsValid(Temp) and ENTITY.GetTable(Temp)
			if Temp == Test then return Temp end
		end

		-- Followed by a Horizontal or baseplate
		TempTbl = IsValid(Temp) and ENTITY.GetTable(Temp)
		Temp = (TempTbl and ((TempTbl.IsACFTurret and TempTbl.Turret == "Turret-H") or TempTbl.IsACFBaseplate) and Temp or nil)
		if Temp == Test then return Temp end

		return Temp
	end
	ENT.FindPropagator = ENT_FindPropagator

	function ENT:UpdateRotationFilter()
		local SelfTbl  = ENTITY.GetTable(self)
		local Vertical = ENTITY.GetParent(self)
		local Rotator  = Vertical.Rotator
		local Filter   = {}

		if IsValid(Rotator) then
			for K, V in pairs(ENTITY.GetChildren(Rotator)) do
				local Child = isnumber(K) and V or K
				if not IsValid(Child) then continue end
				Filter[Child] = true
			end

			SelfTbl.RotationFilter = Filter
		else
			SelfTbl.RotationFilter = { [self] = true }
		end

		SelfTbl.RotationFilter[Vertical] = true
	end

	-- Run by the breech_clipping legality restriction, returns false and the trace when the breech is obstructed
	function ENT:CheckBreechClipping()
		local SelfTbl  = ENTITY.GetTable(self)

		if SelfTbl.IsBelted then return true end -- Filter out belt feds (usually used as secondaries)
		if SelfTbl.Weapon == "ACF.Guns.SmokeLauncher" then return true end -- Skip for smoke launchers

		local BreechRef = SelfTbl.BreechReference
		if not IsValid(BreechRef) then return true end
		if not SelfTbl.RotationFilter then return true end -- Filter not built yet

		local ReferenceBreechPos = ENTITY.LocalToWorld(BreechRef, SelfTbl.BreechLocalToRef)
		local CurrentBreechPos = ENTITY.LocalToWorld(self, SelfTbl.BreechPos)

		TraceConfig.start = ReferenceBreechPos
		TraceConfig.endpos = CurrentBreechPos
		TraceConfig.filter = function(x) return not (x == self or x == ENTITY.GetParent(self) or x.noradius or not ACF.SharesContraptionOrOwner(self, x) or x:IsPlayer() or ACF.GlobalFilter[ENTITY.GetClass(x)] or SelfTbl.RotationFilter[x] or ACF.IsPrimitivePending(x)) end
		TraceConfig.ignoreworld = true -- The config is shared with crew traces that must hit the world
		TraceLine(TraceConfig)
		TraceConfig.ignoreworld = false

		if Debug.SetDeveloperLevel(2) then
			Debug.SetTarget(self:CPPIGetOwner())
			Debug.Line(ReferenceBreechPos, CurrentBreechPos, 1, TraceResult.Hit and COLOR_RED or COLOR_GREEN, true)
		end

		if not TraceResult.Hit then return true end

		-- Each end is local to the entity it moves with, so it is redrawn where the vehicle is now
		return false, {
			Reference = BreechRef,
			From      = SelfTbl.BreechLocalToRef,
			To        = SelfTbl.BreechPos,
			Fraction  = math.Round(TraceResult.Fraction, 2),
			Blocker   = TraceResult.Entity,
		}
	end
end

do -- Spawn and Update functions --------------------------------
	-- Static wire IO is declared on ENT (shared.lua: ACF_StaticWireInputs/Outputs). Caliber-dependent
	-- fuze and the rate-of-fire input are appended here when wire functions are (re)built.
	function ENT:ACF_SetupWireIO(Inputs, _)
		if (self:ACF_GetUserVar("Weapon").Caliber or 0) >= ACF.MinFuzeCaliber then
			Inputs[#Inputs + 1] = "Fuze (Sets the delay in seconds in which explosive rounds will detonate after leaving the weapon.)"
		end

		Inputs[#Inputs + 1] = "Rate of Fire (Sets the rate of fire of the weapon in rounds per minute)"
	end

	-- Field-level sanitisation happens in the serializer; legacy/dupe format conversion happens in the
	-- compat patches (see compatibility/acf3/guns.lua). The weapon instance self-validates (clamps
	-- caliber to its CaliberLimits) in ACF_PostUpdateEntityData.

	local function GetSound(Caliber, Class, Weapon)
		local Result = Weapon and Weapon.Sound or Class.Sound
		local ClassSounds = Class.Sounds

		if ClassSounds then
			local Lowest = math.huge

			for Current, Sound in pairs(ClassSounds) do
				if Caliber <= Current and Current <= Lowest then
					Lowest = Current
					Result = Sound
				end
			end
		end

		return Result
	end

	local function GetMass(Caliber, Class, Weapon)
		if Weapon then return Weapon.Mass end

		local Factor = Caliber / Class.CaliberLimits.Base

		return math.Round(Class.Mass * Factor ^ 3) -- 3d space so scaling has a cubing effect
	end

	local function UpdateWeapon(Entity, Data, Class, Weapon)
		local Model   = Weapon and Weapon.Model or Class.Model
		local Caliber = Weapon and Weapon.Caliber or Data.Caliber
		local Scale   = Weapon and 1 or (Caliber / Class.CaliberLimits.Base * (Class.ScaleFactor or 1)) -- Set scale to 1 if Weapon exists (non scaled lmao), or relative caliber otherwise
		local Cyclic  = ACF.GetWeaponValue("Cyclic", Caliber, Class, Weapon)
		local MagSize = ACF.GetWeaponValue("MagSize", Caliber, Class, Weapon) -- nil = no magazine

		Entity.ACF.Model = Model

		Entity.ACF_MassCenterOverride = Weapon and Weapon.MassCenter or Class.MassCenter
		Entity:SetScaledModel(Model)
		Entity:SetScale(Scale)

		-- Flat mirrors of the serialized data the rest of the entity / other modules read directly.
		Entity.Weapon       = Classes.GetTypeName(Class)

		Entity.Name         = Weapon and Weapon.Name or (Caliber .. "mm " .. Class.Name)
		Entity.ShortName    = Weapon and Weapon.ID or (Caliber .. "mm" .. Class.ID)
		Entity.EntType      = Class.Name
		Entity.ClassData    = Class
		Entity.Class        = Classes.GetTypeName(Class:GetType())
		Entity.WeaponData	= Weapon
		Entity.Caliber      = Caliber
		Entity.MagReload    = ACF.GetWeaponValue("MagReload", Caliber, Class, Weapon)
		Entity.IsBelted		= ACF.GetWeaponValue("IsBelted", Caliber, Class, Weapon)
		Entity.MagSize      = MagSize and math.floor(MagSize)
		Entity.BaseCyclic   = Cyclic and Cyclic
		Entity.Cyclic       = Entity.BaseCyclic
		Entity.ReloadTime   = Entity.Cyclic and 60 / Entity.Cyclic or 1
		Entity.Spread       = Class.Spread
		Entity.DefaultSound = GetSound(Caliber, Class)
		Entity.SoundPath    = Entity.SoundPath or Entity.DefaultSound
		Entity.SoundPitch   = Entity.SoundPitch or 1
		Entity.SoundVolume  = Entity.SoundVolume or 1
		Entity.HitBoxes     = ACF.GetHitboxes(Model, Scale)
		Entity.Long         = Class.LongBarrel
		Entity.NormalMuzzle = Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("muzzle")).Pos)
		Entity.Muzzle       = Entity.NormalMuzzle

		-- Breech information
		Entity.BreechIndex  = Data.BreechIndex or 1
		local BreechConfigs = Entity.ClassData.BreechConfigs
		local BreechConfig  = BreechConfigs and BreechConfigs.Locations[Entity.BreechIndex]
		if BreechConfig and BreechConfig.LPos then
			-- If a (valid) custom breech config is specified, use it
			local BreechScale = (Caliber / 10) / BreechConfigs.MeasuredCaliber
			Entity.BreechPos = BreechConfig.LPos * BreechScale
			Entity.BreechAng = BreechConfig.LAng
			Entity.BreechWidth = BreechConfig.Width * BreechScale
			Entity.BreechHeight = BreechConfig.Height * BreechScale
		else
			-- If no custom breech config is specified, use the rear of the model
			Entity.BreechPos = Vector(Entity:OBBMins().x, 0, 0)
			Entity.BreechAng = Angle(0, 0, 0)
			Entity.BreechWidth = 0
			Entity.BreechHeight = 0
		end

		-- Set NWvars
		Entity:ACF_SetEntityName("ACF " .. Entity.Name)
		Entity:SetNWString("Sound", Entity.SoundPath)
		Entity:SetNWFloat("SoundPitch", Entity.SoundPitch)
		Entity:SetNWFloat("SoundVolume", Entity.SoundVolume)
		Entity:SetNWString("ACF_Class", Entity.Class)

		-- Adjustable barrel length
		if Entity.Long then
			local Attachment = Entity:GetAttachment(Entity:LookupAttachment(Entity.Long.NewPos))

			Entity.LongMuzzle = Attachment and Entity:WorldToLocal(Attachment.Pos)
		end

		Entity:CanProperty(nil, "bodygroups")

		if Entity.Cyclic then -- Automatics don't change their rate of fire
			WireLib.TriggerOutput(Entity, "Reload Time", 60 / Entity.Cyclic)
			WireLib.TriggerOutput(Entity, "Rate of Fire", Entity.Cyclic)
			WireLib.TriggerOutput(Entity, "Mag Reload Time", Entity.MagReload or 0) -- 0 for belt feds (no magazine)
		end

		-- ACF.Activate(Entity, true) is invoked automatically by ACF_UpdateEntityData after this.
		local PhysObj = Entity:GetPhysicsObject()

		if IsValid(PhysObj) then
			local Mass = GetMass(Caliber, Class, Weapon)

			Contraption.SetMass(Entity, Mass)
		end
	end

	-------------------------------------------------------------------------------

	local function GetWeaponClass(ClientData)
		local Raw = ClientData and ClientData.Weapon
		local FQN = istable(Raw) and Raw.Type or Raw

		return isstring(FQN) and Classes.GetSubtypeByName("ACF.Guns.BaseGun", FQN)
			or Classes.GetTypeByName("ACF.Guns.Cannon")
	end

	-- Spawn-only initialisation (runs before Entity:Spawn(), so the model is ready for physics).
	function ENT:ACF_PreSpawn(_, _, _, ClientData)
		self.ACF                = {}
		self.BarrelFilter       = { self }
		self.State              = "Empty"
		self.CurrentShot        = 0
		self.TotalAmmo          = 0
		self.BulletData         = EMPTY
		self.Magazine           = Launchers.CreateMagazine()
		self.ProfileKeys        = {} -- Network keys each round profile's last round wrote
		self.ProfileRounds      = {} -- The magazine round last put on each profile
		self.NextProfile        = 0
		self.TurretLink         = false
		self.HasInitialLoaded   = false

		Contraption.SetModel(self, GetWeaponClass(ClientData).Model)

		duplicator.ClearEntityModifier(self, "mass")
	end

	function ENT.ACF_CheckSpawnLimit(Player, _, ClientData)
		return Player:CheckLimit(GetWeaponClass(ClientData).LimitConVar.Name)
	end

	-- nil if the data doesn't change the weapon
	function ENT.ACF_GetLimitName(ClientData)
		if ClientData.Weapon == nil then return end

		return GetWeaponClass(ClientData).LimitConVar.Name
	end

	function ENT:ACF_PreUpdateEntityData()
		-- Don't reconfigure mid-fire.
		self.Firing = false

		-- Empty the breech before reconfiguring (no-op on a fresh spawn). Uses the old config.
		if self.State and self.State ~= "Empty" then
			self:Unload()
		end
	end

	function ENT:ACF_PostUpdateEntityData()
		local Weapon  = self:GetWeapon()
		local Caliber = self:ACF_GetUserVar("Weapon").Caliber

		-- The Weapon field deserializes from its FQN with a default caliber; push the requested
		-- caliber onto the instance, then let it self-validate (clamps to the weapon's CaliberLimits).
		if Weapon.Caliber ~= nil and Caliber then
			Weapon.Caliber = Caliber
		end

		Weapon:VerifyData()

		-- Reflect the clamped caliber back onto the entity data so UpdateWeapon (and later updates) use it.
		self:ACF_SetUserVar("Caliber", Weapon.Caliber)

		local Class      = Weapon:GetType()
		local WeaponItem = not Class.IsScalable and Weapon or nil

		UpdateWeapon(self, self.ACF_LiveData, Class, WeaponItem)

		-- A reconfigure invalidates existing links (no-op on a fresh spawn).
		for Crate in pairs(self:ACF_GetUserVar("Crates")) do
			self:Unlink(Crate)
		end

		if self.Crews and next(self.Crews) then
			for Crew in pairs(self.Crews) do
				self:Unlink(Crew)
			end
		end
	end

	function ENT:ACF_PostSpawn(Player, _, _, _)
		-- Count toward the weapon spawn limit checked by ENT.ACF_CheckSpawnLimit.
		if IsValid(Player) then
			self.ACF_LimitName = self:GetWeapon():GetType().LimitConVar.Name

			Player:AddCount(self.ACF_LimitName, self)
		end

		ACF.Hints.Set(self, "weapon_no_ammo", true)

		WireLib.TriggerOutput(self, "Status", "Empty")
		WireLib.TriggerOutput(self, "Ammo Type", "Empty")
		WireLib.TriggerOutput(self, "Projectile Mass", 1000)
		WireLib.TriggerOutput(self, "Muzzle Velocity", 1000)

		ACF.AugmentedTimer(function(Config) ENT_UpdateLoadMod(self, Config) end, function() return IsValid(self) end, nil, {MinTime = 0.5, MaxTime = 1})
		ACF.AugmentedTimer(function(Config) self:UpdateRotationFilter(Config) end, function() return IsValid(self) end, nil, {MinTime = 1, MaxTime = 2})

		-- TODO: Wow this is weird, but at least now the timer will clean itself up...
		local TimerName = "ACF Ammo Left " .. ENTITY.EntIndex(self)
		TimerCreate(TimerName, 1, 0, function()
			if not IsValid(self) then
				TimerRemove(TimerName)
				return
			end

			UpdateTotalAmmo(self)
		end)
	end

	ACF.RegisterLinkSource("acf_gun", "Crates", nil, true)
end ---------------------------------------------

do -- Metamethods --------------------------------
	local MaxDistance = ACF.LinkDistance * ACF.LinkDistance
	local UnlinkSound = "physics/metal/metal_box_impact_bullet%s.wav"

	-- Used to determine if a crate should be unlinked or not
	local function CheckCrate(Gun, Crate, GunPos, First)
		local CrateUnlinked = false

		if VECTOR.DistToSqr(ENTITY.GetPos(Crate), GunPos) > MaxDistance then
			if not First then
				local Sound = UnlinkSound:format(math.random(1, 3))

				Sounds.SendSound(Crate, Sound, 70, 100, 1)
				Sounds.SendSound(Gun, Sound, 70, 100, 1)
			end

			Gun:Unlink(Crate)
			CrateUnlinked = true
		end

		return CrateUnlinked
	end

	do -- Inputs/Outputs/Linking ----------------
		WireLib.AddOutputAlias("AmmoCount", "Total Ammo")
		WireLib.AddOutputAlias("Muzzle Weight", "Projectile Mass")

		-- Requires belt fed weapons to have their ammo crate mounted on the same turret ring/baseplate
		-- Exceptions for aircraft (maybe this should be refined later?)
		local function BeltFedCheck(Entity, Crate)
			if not ACF.LegalChecks then return true end

			-- Check only runs if both entities have parents
			-- This is fine due to other restrictions in place
			if not IsValid(ENTITY.GetParent(Entity)) then return true end

			local CrateParent = ENTITY.GetParent(Crate)
			if not IsValid(CrateParent) then return true end

			local EntityTbl = ENTITY.GetTable(Entity)
			-- Roughly: Crate must be a possible propagator, with exceptions for machineguns and aircraft
			if EntityTbl.IsBelted
				and Classes.GetTypeName(EntityTbl:ACF_GetUserVar("Weapon"):GetType()) ~= "ACF.Guns.Machinegun"
				and not ENTITY.CFW_GetContraption(Entity):ACF_IsAircraft()
				and ENT_FindPropagator(Entity, CrateParent) ~= CrateParent then
					return false
				end
			return true
		end

		ACF.RegisterClassPreLinkCheck("acf_gun", "acf_ammo", function(This, Crate)
			if This:ACF_GetUserVar("Crates")[Crate] then return false, "This weapon is already linked to this crate." end
			if Crate.Weapons[This] then return false, "This weapon is already linked to this crate." end

			-- The crate must be built for a weapon compatible with this one (type + caliber).
			local GunWeapon, CrateWeapon = This:GetWeapon(), Crate:GetWeapon()
			if not (GunWeapon and CrateWeapon and GunWeapon:WeaponEquals(CrateWeapon)) then
				return false, "Wrong ammo type for this weapon."
			end

			-- Ammo-side blacklist (keyed by weapon FQN) OR weapon-side blacklist (keyed by ammo FQN,
			-- e.g. the Flare Launcher which only accepts flares).
			local Blacklist = Crate.RoundData.Blacklist
			if Blacklist[This.Weapon] or (GunWeapon.Blacklist and GunWeapon.Blacklist[Crate.BulletData.AmmoType]) then
				return false, "The ammo type in this crate cannot be used for this weapon."
			end

			if not BeltFedCheck(This, Crate) then return false, "Belt fed weapons must have their ammo crate mounted on the same turret ring/baseplate." end

			return true
		end)

		ACF.RegisterClassLinkCheck("acf_gun", "acf_ammo", function(This, Crate, First)
			if CheckCrate(This, Crate, This:GetPos(), First) then
				return false, "This crate is too far away from this weapon."
			end

			if not BeltFedCheck(This, Crate) then return false, "Belt fed weapons must have their ammo crate mounted on the same turret ring/baseplate." end
			return true
		end)

		ACF.RegisterClassLink("acf_gun", "acf_ammo", function(This, Crate)
			This:ACF_GetUserVar("Crates")[Crate] = true
			Crate.Weapons[This] = true

			ACF.Hints.Set(This, "weapon_no_ammo", false)
			ACF.Hints.Set(Crate, "ammo_no_weapon", false)

			This:UpdateOverlay(true)
			Crate:UpdateOverlay(true)

			local function AttemptReload(This, Target, Instant)
				if IsValid(This) and IsValid(Target) then
					This:Load(Instant)
				end
			end

			if This.State == "Empty" and Crate.AmmoStage == 1 then -- When linked to an empty weapon, attempt to load it
				if This.HasInitialLoaded then
					timer.Simple(1, function()
						AttemptReload(This, Crate)
					end)
				else
					This.HasInitialLoaded = true
					timer.Simple(ACF.InitReloadDelay, function()
						AttemptReload(This, Crate, true)
					end)
				end
				This:SetState("Loading")
			end

			return true, "Weapon linked successfully."
		end)

		ACF.RegisterClassUnlink("acf_gun", "acf_ammo", function(This, Crate)
			local Crates = This:ACF_GetUserVar("Crates")

			if Crates[Crate] or Crate.Weapons[This] then
				Crates[Crate]       = nil
				Crate.Weapons[This] = nil

				-- Since we removed the references, this should ignore the removed crate.
				if This.CurrentCrate == Crate then
					This.CurrentCrate = This:FindNextCrate(nil, CheckConsumable, This)
					if IsValid(This.CurrentCrate) then This:SetNW2Int("CurCrate", This.CurrentCrate:EntIndex()) end
				end

				ACF.Hints.Set(This, "weapon_no_ammo", not next(Crates))
				ACF.Hints.Set(Crate, "ammo_no_weapon", not next(Crate.Weapons))

				This:UpdateOverlay(true)
				Crate:UpdateOverlay(true)

				return true, "Weapon unlinked successfully."
			end

			return false, "This weapon is not linked to this crate."
		end)

		ACF.RegisterClassLink("acf_gun", "acf_turret", function(This, Turret)
			if Turret.IsActuator then return false, "Actuators don't aim, so weapons can't be linked to them." end

			This.TurretLink = true
			This:ACF_SetUserVar("Turret", Turret)

			return true, "Weapon linked successfully."
		end)

		ACF.RegisterClassUnlink("acf_gun", "acf_turret", function(This, _)
			This.TurretLink	= false
			This:ACF_SetUserVar("Turret", nil)

			return true, "Weapon unlinked successfully."
		end)

		ACF.AddInputAction("acf_gun", "Fire", function(Entity, Value)
			local Bool = tobool(Value)

			Entity.Firing = Bool

			if Bool and Entity:CanFire() then
				Entity:Shoot()
			end
		end)

		ACF.AddInputAction("acf_gun", "Unload", function(Entity, Value)
			if tobool(Value) and Entity.State == "Loaded" then
				Entity:Unload()
			end
		end)

		ACF.AddInputAction("acf_gun", "Reload", function(Entity, Value)
			if tobool(Value) then
				if Entity.State == "Loaded" then
					Entity:Unload(true) -- Unload, then reload
				elseif Entity.State == "Empty" then
					Entity:Load()
				end
			end
		end)

		ACF.AddInputAction("acf_gun", "Fuze", function(Entity, Value)
			Entity.SetFuze = tobool(Value) and math.abs(Value)
		end)

		ACF.AddInputAction("acf_gun", "Rate of Fire", function(Entity, Value)
			if Entity.BaseCyclic then
				Entity.Cyclic     = math.Clamp(Value, 30, Entity.BaseCyclic)
				Entity.ReloadTime = 60 / Entity.Cyclic
			else
				Entity.TargetReloadTime = math.Clamp(60 / Value, 0, 100)
			end
		end)

		-- Logging breech locations
		function ENT:CFW_OnParentedTo(_, NewParent)
			local Ref = NewParent
			if not IsValid(Ref) then return end
			if Ref:GetClass() == "acf_turret_rotator" then Ref = ENTITY.GetTable(NewParent).Turret end

			local SelfTbl = ENTITY.GetTable(self)
			local WorldBreechPos = ENTITY.LocalToWorld(self, SelfTbl.BreechPos)
			SelfTbl.BreechReference = Ref
			SelfTbl.BreechLocalToRef = ENTITY.WorldToLocal(Ref, WorldBreechPos)	-- Local Reference position of breech
			SelfTbl.BreechLocalToGun = ENTITY.WorldToLocal(self, WorldBreechPos)	-- Local Current position of breech
		end

		-- Logging contraption wide bullet filter
		local BulletFilterClasses = {
			acf_gun = true,
			acf_turret = true,
		}

		hook.Add("cfw.contraption.created", "ACF_CFW_BulletFilter", function(Contraption)
			Contraption.BulletFilter = {}
			Contraption.BarrelFilter = {}
		end)

		hook.Add("cfw.contraption.entityAdded", "ACF_CFW_BulletFilter", function(Contraption, Entity)
			if BulletFilterClasses[Entity:GetClass()] then table.insert(Contraption.BulletFilter, Entity) end
			table.insert(Contraption.BarrelFilter, Entity)
		end)
	end -----------------------------------------

	do -- Shooting ------------------------------
		local Effects   = Utilities.Effects
		local TraceRes  = {} -- Cached result of clipping trace
		local TraceData = { start = true, endpos = true, filter = true, mask = MASK_SOLID, output = TraceRes }
		-- local TraceRes2 = {} -- Cached result of blocking trace

		function ENT:BarrelCheck(filter)
			local SelfTbl = ENTITY.GetTable(self)

			-- Determine location to start bullet (first non contraption entity hit)
			TraceData.start	 = ENTITY.GetPos(self)
			TraceData.endpos = ENTITY.LocalToWorld(self, SelfTbl.Muzzle)
			TraceData.filter = filter
			TraceData.output = TraceRes
			TraceData.whitelist = false -- We want to ignore the contraption and only hit other players' props
			TraceData.ignoreworld = false
			ACF.trace(TraceData)

			-- Determine if the muzzle is blocked (first contraption entity hit)
			-- TODO: It is still an issue that people can shoot through their armor. Revisit this later.
			-- TraceData.start	 = self:LocalToWorld(self.Muzzle) + self:GetForward() * 12 -- For some guns, the attachment is still within the hitbox
			-- TraceData.endpos = TraceData.start + self:GetForward() * 1000 -- Check 1000 units ahead
			-- TraceData.filter = filter
			-- TraceData.output = TraceRes2
			-- TraceData.whitelist = true -- We want to only hit the contraption and ignore other players' props
			-- TraceData.ignoreworld = true
			-- ACF.trace(TraceData)

			return TraceRes.HitPos, false
		end

		function ENT:CanFire()
			if not ACF.GunsCanFire then return false end -- Disabled by the server

			local SelfTbl = ENTITY.GetTable(self)

			if not SelfTbl.Firing then return false end -- Nobody is holding the trigger
			if not ACF.IsOperational(self, SelfTbl) then return false end

			if SelfTbl.State ~= "Loaded" then -- Weapon is not loaded
				if SelfTbl.State == "Empty" and not SelfTbl.Retry then
					if not self:Load() then
						Sounds.SendSound(self, "weapons/pistol/pistol_empty.wav", 70, 100, 1) -- Click!
					end

					SelfTbl.Retry = true

					timer.Simple(1, function() -- Try again after a second
						if IsValid(self) then
							SelfTbl = ENTITY.GetTable(self)
							SelfTbl.Retry = nil

							if self:CanFire() then
								self:Shoot()
							end
						end
					end)
				end

				return false
			end

			if SelfTbl.TurretLink and IsValid(SelfTbl.Turret) then -- Special link to a turret, will block the gun from firing if the gun is not aligned with the turret's target angle
				local Turret = SelfTbl.Turret
				if not Turret.Active then return false end

				if VECTOR.Dot(ENTITY.GetForward(self), ANGLE.Forward(Turret.SlewFuncs.GetWorldTarget(Turret))) < 0.9961 then
					return false
				end
			end

			local CanFire = hook.Run("ACF_PreFireWeapon", self)

			return CanFire
		end

		function ENT:GetSpread()
			local SelfTbl = ENTITY.GetTable(self)
			local SpreadScale = ACF.SpreadScale
			local IaccMult    = math.Clamp(((1 - SpreadScale) / 0.5) * ((SelfTbl.ACF.Health / SelfTbl.ACF.MaxHealth) - 1) + 1, 1, SpreadScale)

			return SelfTbl.Spread * ACF.GunInaccuracyScale * IaccMult
		end

		function ENT:Shoot()
			local SelfTbl = ENTITY.GetTable(self)

			local Cone = math.tan(math.rad(self:GetSpread()))

			local Spread = ENTITY.GetUp(self)
			VECTOR.Mul(Spread, 2 * math.random() - 1)

			local RightSpread = ENTITY.GetRight(self)
			VECTOR.Mul(RightSpread, 2 * math.random() - 1)

			VECTOR.Add(Spread, RightSpread)
			VECTOR.Normalize(Spread)
			VECTOR.Mul(Spread, Cone * (math.random() ^ (1 / ACF.GunInaccuracyBias)))

			local Dir = ENTITY.GetForward(self)
			VECTOR.Add(Dir, Spread)
			VECTOR.Normalize(Dir)

			local Velocity = ENTITY.GetVelocity(ENTITY.GetAncestor(self))
			local BulletData = SelfTbl.BulletData
			local AmmoType = Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", BulletData.AmmoType)

			if BulletData.CanFuze and SelfTbl.SetFuze then
				local Variance = 0.00005 * math.Rand(-1, 1) * (math.max(0, 50 - SelfTbl.Caliber) + 30)

				SelfTbl.Fuze = math.max(SelfTbl.SetFuze + Variance, 0.01) -- If possible, we update the fuze time
			else
				SelfTbl.Fuze = nil
			end

			SelfTbl.CurrentUser = self:GetUser(SelfTbl.Inputs.Fire.Src) -- Must be updated on every shot

			local Contraption           = ENTITY.CFW_GetContraption(self)
			local IsBlocked             = false
			BulletData.Filter 			= Contraption and Contraption.BulletFilter or { self }
			BulletData.Owner  			= SelfTbl.CurrentUser
			BulletData.Gun	   			= self -- because other guns share this table
			BulletData.Pos, IsBlocked   = self:BarrelCheck(Contraption and Contraption.BarrelFilter or { self })
			BulletData.Flight 			= Dir * BulletData.MuzzleVel * ACF.MeterToInch + Velocity
			BulletData.Fuze   			= SelfTbl.Fuze -- Must be set when firing as the table is shared

			ACF.Heat.Fire(self, BulletData.PropMass or 0) -- The charge burns even when the barrel is blocked

			local Energy = ACF.Kinetic(BulletData.MuzzleVel * ACF.MeterToInch, BulletData.ProjMass).Kinetic
			if IsBlocked then
				-- Sounds.SendSound(self, "weapons/pistol/pistol_empty.wav", 70, 100, 1)
				ACF.HEKill(self, BulletData.Flight, Energy, BulletData.Pos, nil, true)
				ACF.Damage.explosionEffect(BulletData.Pos, BulletData.Flight, Energy / 1000)
				return
			end

			SelfTbl.Magazine:Take() -- Before the bullet exists, as it can get this gun unloaded

			-- Call muzzle effect BEFORE creating bullets to avoid effect throttling
			-- (FL ammo can create 64+ bullet effects which may saturate the effect queue)
			self:MuzzleEffect()
			self:Recoil()

			-- Set in air if GLATGM is used
			local GLATGM = AmmoType:Create(self, BulletData)
			if IsValid(GLATGM) and Classes.GetTypeName(AmmoType) == "ACF.Ammunition.GLATGM" then
				WireLib.TriggerOutput(self, "In Air", 1)
				GLATGM:CallOnRemove("GunResetInAir", function()
					if IsValid(self) then WireLib.TriggerOutput(self, "In Air", 0) end
				end)
			end

			-- Mark contraption as in combat when firing
			if Contraption then
				Contraption.InCombat = engine.TickCount()
			end

			if Energy > 50 then -- Why yes, this is completely arbitrary! 20mm AC AP puts out about 115, 40mm GL HE puts out about 20
				ACF.Overpressure(ENTITY.LocalToWorld(self, SelfTbl.Muzzle) - ENTITY.GetForward(self) * 5, Energy, BulletData.Owner, self, ENTITY.GetForward(self), 30)
			end

			-- Belt feds have no magazine, UpdateTotalAmmo tracks their CurrentShot
			if not SelfTbl.IsBelted then SelfTbl.CurrentShot = SelfTbl.Magazine:Count() end

			if SelfTbl.MagSize and SelfTbl.CurrentShot == 0 then -- Reload the magazine
				self:Load()
			else
				self:Chamber()
			end
		end

		function ENT:MuzzleEffect()
			if not ACF.GunsCanSmoke then return end
			local SelfTbl = ENTITY.GetTable(self)

			local EffectTable = {
				Entity    = self,
				Origin    = self:GetPos(), -- Effects are only sent to players who can hear their origin
				Scale     = SelfTbl.BulletData.PropMass,
				Radius    = SelfTbl.BulletData.Caliber,
				Magnitude = SelfTbl.ReloadTime,
			}

			Effects.CreateEffect("ACF_Muzzle_Flash", EffectTable, true, true)
		end

		function ENT:ReloadEffect(Time)
			local EffectTable = {
				Entity = self,
				Origin = self:GetPos(),
				Scale = 0,
				Magnitude = Time,
			}

			Effects.CreateEffect("ACF_Muzzle_Flash", EffectTable, true, true)
		end

		function ENT:Recoil()
			if not ACF.RecoilPush then return end

			local MassCenter = self:LocalToWorld(self:GetPhysicsObject():GetMassCenter())
			local BulletData = self.BulletData
			local Energy = BulletData.ProjMass * BulletData.MuzzleVel * ACF.MeterToInch + BulletData.PropMass * 3000 * ACF.MeterToInch

			ACF.KEShove(self, MassCenter, -self:GetForward(), Energy)
		end
	end -----------------------------------------

	do -- Loading -------------------------------
		-- Keeps NextFire tracking the real remaining time, a stalled reload has no deadline so the last one runs out
		local function UpdateNextFire(Entity, Config, Eff, Blocked)
			if Blocked or not Config or not Config.Goal then return end

			Entity.NextFire = Clock.CurTime + math.max(Config.Goal - Config.Progress, 0) / Eff
		end

		--- Whether linked crew are spending their focus on loading this gun right now
		function ENT:IsCrewLoading()
			local SelfTbl = ENTITY.GetTable(self)

			return SelfTbl.CrewLoading == true and not SelfTbl.AutoloaderFeeding
		end

		-- Crew are re-rated straight away, since the reload samples their efficiency the moment it starts
		function ENT:SetCrewLoading(Loading)
			local SelfTbl = ENTITY.GetTable(self)
			if SelfTbl.CrewLoading == Loading then return end

			SelfTbl.CrewLoading = Loading

			ACF.RefreshLinkedCrews(self)
		end

		--- Finds the next crate
		--- @param Current any Optionally specified current crate to check against (optimization measure)
		--- @param Check any Function used to check if a crate meets our criteria
		--- @param ... unknown Varargs passed to the check function after the crew entity
		--- @return any # The next crate that matches the check function or nil if none are found
		function ENT:FindNextCrate(Current, Check, ...)
			local Crates = self:ACF_GetUserVar("Crates")
			if not next(Crates) then return end

			-- If the current crate is still satisfactory, why bother searching?
			if Current and Check(Current, ...) then return Current end

			-- Search crates by their stage level
			local Crate = ACF.FindCrateByStage(ENTITY.CFW_GetContraption(self), ACF.AmmoStageMin, Check, ...)

			-- This is not performant... but people may be unhappy if I don't do this
			if not Crate then
				for k in pairs(Crates) do
					if Check(k, ...) then
						Crate = k
						break
					end
				end
			end
			return Crate
		end

		-- Fills the magazine from the linked crates, a gun without one holds a single round
		local function FillMagazine(Entity, SelfTbl)
			local Magazine = SelfTbl.Magazine
			local Pos      = ENTITY.GetPos(Entity)

			for _ = Magazine:Count() + 1, SelfTbl.MagSize or 1 do
				local Crate = Entity:FindNextCrate(SelfTbl.CurrentCrate, CheckConsumable, Entity)

				if not IsValid(Crate) or CheckCrate(Entity, Crate, Pos) then break end

				SelfTbl.CurrentCrate = Crate

				Magazine:Add(Launchers.OwnRound(Entity, Crate, Crate:TakeRound(SelfTbl.MagSize ~= nil)))
			end
		end

		-- Puts the rounds in the magazine back into the linked crates, the ones that don't fit are lost
		local function ReturnMagazine(Entity, SelfTbl)
			local Groups = SelfTbl.Magazine:Clear()

			for Index = #Groups, 1, -1 do -- The next round to fire goes last, as crates give out the last one returned first
				local Source = Groups[Index].Round.Source
				local Count  = Groups[Index].Count

				while Count > 0 do
					SelfTbl.FreeCrate = Entity:FindNextCrate(SelfTbl.FreeCrate, CheckUnloadable, Entity, Source)

					if not IsValid(SelfTbl.FreeCrate) then break end

					Count = Count - SelfTbl.FreeCrate:ReturnRounds(Source, Count)
				end
			end
		end

		-- The next round to load, nil if there is none left
		local function TakeNextRound(Entity, SelfTbl)
			if not SelfTbl.IsBelted then
				if not SelfTbl.Magazine:Peek() then FillMagazine(Entity, SelfTbl) end

				local Round = SelfTbl.Magazine:Peek()

				return Round and Round.BulletData
			end

			local Crate = Entity:FindNextCrate(SelfTbl.CurrentCrate, CheckConsumable, Entity)

			if not IsValid(Crate) or CheckCrate(Entity, Crate, ENTITY.GetPos(Entity)) then return end

			SelfTbl.CurrentCrate = Crate

			return (Crate:TakeRound(true))
		end

		local function SetEmpty(Entity, SelfTbl)
			SelfTbl.Magazine:Clear()
			SelfTbl.MagazineReloading = false

			SelfTbl.CurrentShot = 0
			SelfTbl.BulletData  = EMPTY

			Entity:SetState("Empty")

			WireLib.TriggerOutput(Entity, "Ammo Type", "Empty")
			WireLib.TriggerOutput(Entity, "Shots Left", 0)
		end

		function ENT:Unload(Reload)
			local SelfTbl = ENTITY.GetTable(self)

			if SelfTbl.State == "Unloading" then return end -- Don't unload while unloading
			if SelfTbl.BulletData == EMPTY then return end -- If it's empty, we're already unloading, or something went wrong

			ReturnMagazine(self, SelfTbl)

			local IdealTime, Manual = ACF.CalcReloadTimeMag(SelfTbl.Caliber, SelfTbl.ClassData, SelfTbl.WeaponData, SelfTbl.BulletData, self)
			if SelfTbl.TargetReloadTime then IdealTime = math.max(IdealTime, SelfTbl.TargetReloadTime) end
			local Time = Manual and IdealTime / SelfTbl.LoadCrewMod or IdealTime

			self:ReloadEffect(Reload and Time * 2 or Time)
			self:SetState("Unloading")
			self:SetCrewLoading(Manual)
			Sounds.SendSound(self, "weapons/357/357_reload4.wav", 70, 100, 1)
			SelfTbl.CurrentShot = 0
			SelfTbl.BulletData  = EMPTY

			WireLib.TriggerOutput(self, "Ammo Type", "Empty")
			WireLib.TriggerOutput(self, "Shots Left", 0)

			ACF.ProgressTimer(
				self,
				function()
					return self:UpdateLoadMod()
				end,
				function()
					if IsValid(self) then
						if Reload then
							self:Load()
						else
							self:SetState("Empty")
						end
					end
				end,
				{MinTime = 1.0,	MaxTime = 3.0, Progress = 0, Goal = IdealTime}
			)
		end

		function ENT:Chamber(Instant)
			local SelfTbl = ENTITY.GetTable(self)

			if SelfTbl.State == "Unloading" then return end -- Don't chamber while unloading

			-- A disabled gun goes empty rather than staying mid-load, firing retries the load once it is enabled
			local BulletData = not SelfTbl.Disabled and TakeNextRound(self, SelfTbl)

			if BulletData then -- Have a round, start loading
				self:SetState("Loading") -- Set our state to loading

				if IsValid(SelfTbl.CurrentCrate) then ENTITY.SetNW2Int(self, "CurCrate", ENTITY.EntIndex(SelfTbl.CurrentCrate)) end

				local IdealTime, Manual = ACF.CalcReloadTime(SelfTbl.Caliber, SelfTbl.ClassData, SelfTbl.WeaponData, BulletData, self)
				if SelfTbl.TargetReloadTime then IdealTime = math.max(IdealTime, SelfTbl.TargetReloadTime) end
				self:SetCrewLoading(Manual) -- Automatics cycle without the crew
				local Time = Manual and IdealTime / SelfTbl.LoadCrewMod or IdealTime

				SelfTbl.ReloadTime   = Time
				SelfTbl.BulletData   = BulletData
				SelfTbl.NextFire 	  = Clock.CurTime + Time

				WireLib.TriggerOutput(self, "Ammo Type", BulletData.AmmoType)
				WireLib.TriggerOutput(self, "Shots Left", SelfTbl.CurrentShot)

				ENTITY.SetNW2Int(self, "Length", SelfTbl.BulletData.RoundLength or (SelfTbl.BulletData.PropLength + SelfTbl.BulletData.ProjLength))
				ENTITY.SetNW2Float(self, "BreechCaliber", SelfTbl.BulletData.Caliber)
				ENTITY.SetNW2Int(self, "BreechIndex", SelfTbl.BreechIndex or 1)

				local ReloadLoop = function(Config)
					-- Automatics don't change their rate of fire
					if not Manual then
						UpdateNextFire(self, Config, 1)
						return 1
					end

					local Eff, Blocked = self:UpdateLoadMod()
					local Time = IdealTime / Eff

					UpdateNextFire(self, Config, Eff, Blocked)
					if IsValid(SelfTbl.Autoloader) then SelfTbl.Autoloader:PlayLoadSound(self, Config, Blocked) end

					SelfTbl.ReloadTime = Time

					WireLib.TriggerOutput(self, "Reload Time", Time)
					WireLib.TriggerOutput(self, "Rate of Fire", 60 / Time)

					return Eff, Blocked
				end

				local ReloadFinish = function()
					if IsValid(self) then
						local SelfTbl = ENTITY.GetTable(self)
						if SelfTbl.BulletData then
							if SelfTbl.State ~= "Loading" then return end -- Unloaded in the meantime
							-- Belt feds have no magazine; UpdateTotalAmmo owns their CurrentShot
							if not SelfTbl.IsBelted then SelfTbl.CurrentShot = SelfTbl.Magazine:Count() end

							SelfTbl.NextFire = nil

							WireLib.TriggerOutput(self, "Shots Left", SelfTbl.CurrentShot)
							WireLib.TriggerOutput(self, "Projectile Mass", math.Round((SelfTbl.BulletData.ProjMass or 0) * 1000, 2))
							WireLib.TriggerOutput(self, "Muzzle Velocity", math.Round((SelfTbl.BulletData.MuzzleVel or 0) * ACF.Scale, 2))

							self:SetState("Loaded")
							SelfTbl.MagazineReloading = false

							if self:CanFire() then self:Shoot() end
						end
					end
				end

				if Instant then
					ReloadLoop()
					ReloadFinish()
					return true
				end

				ACF.ProgressTimer(
					self, ReloadLoop, ReloadFinish, {MinTime = 1.0,	MaxTime = 3.0, Progress = 0, Goal = IdealTime}
				)
			else -- No available crate to pull ammo from, out of ammo!
				SetEmpty(self, SelfTbl)
			end
		end

		function ENT:Load(Instant)
			local SelfTbl = ENTITY.GetTable(self)

			local Crate = self:FindNextCrate(SelfTbl.CurrentCrate, CheckConsumable, self)

			-- Can't load while disabled or without having ammo being provided
			if SelfTbl.Disabled or not IsValid(Crate) or CheckCrate(self, Crate, ENTITY.GetPos(self)) then
				SetEmpty(self, SelfTbl)

				return false
			end

			SelfTbl.BulletData = Crate:PeekRound(SelfTbl.MagSize ~= nil or SelfTbl.IsBelted)

			SelfTbl.CurrentCrate = Crate
			ENTITY.SetNW2Int(self, "Length", SelfTbl.BulletData.RoundLength or (SelfTbl.BulletData.PropLength + SelfTbl.BulletData.ProjLength))
			ENTITY.SetNW2Float(self, "BreechCaliber", SelfTbl.BulletData.Caliber)
			ENTITY.SetNW2Int(self, "BreechIndex", SelfTbl.BreechIndex or 1)

			self:SetState("Loading")

			if SelfTbl.MagReload then -- Mag-fed
				SelfTbl.MagazineReloading = true

				Sounds.SendSound(self, "weapons/357/357_reload4.wav", 70, 100, 1)

				WireLib.TriggerOutput(self, "Shots Left", SelfTbl.CurrentShot)

				local IdealTime, Manual = ACF.CalcReloadTimeMag(SelfTbl.Caliber, SelfTbl.ClassData, SelfTbl.WeaponData, SelfTbl.BulletData, SelfTbl)
				self:SetCrewLoading(Manual)
				local Time = Manual and IdealTime / SelfTbl.LoadCrewMod or IdealTime

				SelfTbl.NextFire = Clock.CurTime + Time

				local ReloadLoop = function(Config)
					if not IsValid(self) then return end

					local SelfTbl = ENTITY.GetTable(self)
					local Eff, Blocked = self:UpdateLoadMod()
					local Time = IdealTime / Eff

					UpdateNextFire(self, Config, Eff, Blocked)
					if Manual and IsValid(SelfTbl.Autoloader) then SelfTbl.Autoloader:PlayLoadSound(self, Config, Blocked) end

					if Manual then WireLib.TriggerOutput(self, "Mag Reload Time", Time) end
					SelfTbl.MagReload = Time

					return Eff, Blocked
				end

				local ReloadFinish = function()
					if IsValid(self) then self:Chamber() end
				end

				if Instant then
					ReloadLoop()
					ReloadFinish()
					return true
				end

				ACF.ProgressTimer(
					self, ReloadLoop, ReloadFinish, {MinTime = 1.0,	MaxTime = 3.0, Progress = 0, Goal = IdealTime}
				)
			else -- Single-shot/Manually loaded
				self:Chamber(Instant)
			end

			return true
		end
	end -----------------------------------------

	do -- Overlay -------------------------------
		-- Loading requirements are only worth listing while something is actually waiting on them
		function ENT:ACF_ShowRequirements()
			return self.State ~= "Loaded"
		end

		function ENT:ACF_UpdateOverlayState(State)
			local SelfTbl = ENTITY.GetTable(self)
			local AmmoType  = ACF.GetLegacyStyleClassName(SelfTbl.BulletData.AmmoType) .. (SelfTbl.BulletData.Tracer ~= 0 and "-T" or "")
			local Firerate  = math.floor(60 / SelfTbl.ReloadTime)
			local CrateAmmo = self:TallyCrates()

			if SelfTbl.State == "Loaded" then
				State:AddSuccess("Loaded with " .. AmmoType)
			else
				State:AddWarning(SelfTbl.State)
			end

			local BreechIndex  = SelfTbl.BreechIndex or 1
			local BreechConfigs = SelfTbl.ClassData and SelfTbl.ClassData.BreechConfigs
			local Breech        = BreechConfigs and BreechConfigs.Locations[BreechIndex]
			local BreechName    = Breech and Breech.Name or "N/A"

			State:AddKeyValue("Firerate", Firerate .. " RPM")
			State:AddNumber("Shots Left", SelfTbl.CurrentShot)
			State:AddNumber("Ammo Available", CrateAmmo)
			State:AddKeyValue("Loading Location", BreechName)
		end

		--[[ To be added back when march fixes this function
		ACF.RegisterAdditionalOverlay("acf_gun", "Cost", function(Gun, State)
			State:AddNumber("Cost", 666)
			State:AddNumber("Another cost", 667)
		end)
		]]
	end -----------------------------------------

	do	-- Other networking
		util.AddNetworkString("ACF.RequestGunInfo")
		net.Receive("ACF.RequestGunInfo", function(_, Ply)
			local Gun = net.ReadEntity()
			if not IsValid(Gun) or Gun:GetClass() ~= "acf_gun" then return end

			local AmmoCrates = {}

			for Crate in pairs(Gun:ACF_GetUserVar("Crates")) do
				AmmoCrates[#AmmoCrates + 1] = Crate:EntIndex()
			end

			net.Start("ACF.RequestGunInfo")
				net.WriteEntity(Gun)
				net.WriteString(util.TableToJSON(AmmoCrates))
			net.Send(Ply)
		end)
	end

	do -- Misc ----------------------------------
		--- @return number, boolean # Ammo provided by active crates, whether any of them is at the first ammo stage
		function ENT:TallyCrates()
			local CrateAmmo    = 0
			local StageOneAmmo = false

			for Crate in pairs(self:ACF_GetUserVar("Crates")) do
				if Crate:CanConsume() then
					CrateAmmo = CrateAmmo + Crate:CountSelectedRounds()
					if Crate.AmmoStage == ACF.AmmoStageMin then StageOneAmmo = true end
				end
			end

			return CrateAmmo, StageOneAmmo
		end

		function ENT:SetState(State)
			self.State = State

			if State ~= "Loading" and State ~= "Unloading" then self:SetCrewLoading(false) end

			self:UpdateOverlay()

			WireLib.TriggerOutput(self, "Status", State)
			WireLib.TriggerOutput(self, "Ready", State == "Loaded" and 1 or 0)

			UpdateTotalAmmo(self)
		end

		function ENT:Think()
			local SelfTbl = ENTITY.GetTable(self)

			local Crates = SelfTbl.ACF_LiveData.Crates

			if next(Crates) then
				local Pos = ENTITY.GetPos(self)

				for Crate in pairs(Crates) do
					CheckCrate(self, Crate, Pos)
				end
			end

			-- for each crate in the first stage, if it's restockable, restock it
			SelfTbl.FirstStage = ACF.FindFirstStage(ENTITY.CFW_GetContraption(self))
			for v, _ in pairs(SelfTbl.FirstStage) do
				if CheckRestockable(v, self) then
					v:Restock()
				end
			end

			local CrateAmmo, StageOneAmmo = self:TallyCrates()

			local Empty = SelfTbl.State == "Empty" and CrateAmmo > 0

			ACF.Hints.Set(self, "weapon_not_loading", Empty and StageOneAmmo)
			-- Weapons only ever start a reload from a first stage crate, so staged ammo alone leaves them empty
			ACF.Hints.Set(self, "weapon_ammo_stage", Empty and not StageOneAmmo, { Stage = ACF.AmmoStageMin })

			ENTITY.NextThink(self, Clock.CurTime + 0.5 + math.random())

			return true
		end

		function ENT:Enable()
			self:UpdateOverlay()
		end

		function ENT:Disable()
			self.Firing   = false -- Stop firing

			self:Unload() -- Unload the gun for being a big baddie
			self:UpdateOverlay()
		end

		function ENT:CanProperty(_, Property)
			if self.Long and Property == "bodygroups" then
				timer.Simple(0, function()
					if not IsValid(self) then return end

					local Long = self.Long
					local IsLong = self:GetBodygroup(Long.Index) == Long.Submodel

					self.Muzzle = IsLong and self.LongMuzzle or self.NormalMuzzle
				end)
			end

			return true
		end

		function ENT:GetCost()
			local SelfTbl    = ENTITY.GetTable(self)
			local CostScalar = SelfTbl.ClassData.CostScalar or 1

			return CostScalar * SelfTbl.Caliber
		end

		-- Captured by AutoRegisterV2 as OrigOnRemove; the generated OnRemove runs ACF_OnEntityLast
		-- and WireLib cleanup around this.
		function ENT:OnRemove()
			local Class = self.ClassData

			if Class and Class.OnLast then
				Class.OnLast(self, Class)
			end

			if self.Crews and next(self.Crews) then
				for Crew in pairs(self.Crews) do
					if IsValid(Crew) then self:Unlink(Crew) end
				end
			end

			timer.Remove("ACF Ammo Left " .. self:EntIndex())
		end
	end -----------------------------------------
end
