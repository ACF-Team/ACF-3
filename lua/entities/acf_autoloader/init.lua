AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

ENT.ACF_KillableButIndestructible = true

local ACF         = ACF
local TraceLine   = util.TraceLine
local Classes     = ACF.Classes
local Sounds      = ACF.Utilities.Sounds

util.AddNetworkString("ACF_Autoloader_Links")
util.AddNetworkString("ACF_Autoloader_AmmoLinks")

-- Converts shell scale to model scale
local RefSize = Vector(43.233333587646, 7.2349619865417, 7.2349619865417)

function ENT:ACF_PreSpawn()
	self:SetScaledModel("models/acf/autoloader_tractorbeam.mdl")

	-- State variables
	self.AutoloaderGunBaseReloadTime = nil
	self.AutoloaderAmmoBaseReloadTime = {}
end

function ENT:ACF_PostUpdateEntityData()
	local RefX, RefY, RefZ = RefSize:Unpack()
	local Length = self:ACF_GetUserVar("AutoloaderLength")
	local Caliber = self:ACF_GetUserVar("AutoloaderCaliber")
	self.AutoloaderSize = Vector(Length / RefX * 10, Caliber / RefY, Caliber / RefZ) / ACF.InchToMm

	self:SetScale(self.AutoloaderSize)

	-- Mass is proportional to volume of the shell
	local R, H = self.AutoloaderSize.y, self.AutoloaderSize.x
	local Volume = math.pi * R * R * H
	ACF.Contraption.SetMass(self, Volume * 250)
end

local MaxDistance = ACF.LinkDistance * ACF.LinkDistance

local function BroadcastEntity(Name, Entity, Entity2, State)
	net.Start(Name)
	net.WriteUInt(Entity:EntIndex(), 16)
	net.WriteUInt(Entity2:EntIndex(), 16)
	net.WriteBool(State)
	net.Broadcast()
end

-- Arm to gun links
ACF.RegisterClassPreLinkCheck("acf_autoloader", "acf_gun", function(This, Gun)
	if IsValid(This:ACF_GetUserVar("Gun")) or Gun.Autoloader then return false, "Autoloader is already linked to that gun." end
	if Gun.IsBelted then return false, "Belt fed weapons don't link to autoloaders!" end
	return true
end)

ACF.RegisterClassLinkCheck("acf_autoloader", "acf_gun", function(This, Gun)
	if Gun:GetPos():DistToSqr(This:GetPos()) > MaxDistance then return false, "This gun is too far from the autoloader." end
	return true
end)

ACF.RegisterClassLink("acf_autoloader", "acf_gun", function(This, Gun)
	This:ACF_SetUserVar("Gun", Gun)
	Gun.Autoloader = This
	BroadcastEntity("ACF_Autoloader_Links", This, Gun, true)
	return true, "Autoloader linked successfully."
end)

ACF.RegisterClassUnlink("acf_autoloader", "acf_gun", function(This, Gun)
	if not IsValid(This:ACF_GetUserVar("Gun")) or not Gun.Autoloader then return false, "Autoloader was not linked to that gun." end
	This:ACF_SetUserVar("Gun", nil)
	Gun.Autoloader = nil
	BroadcastEntity("ACF_Autoloader_Links", This, Gun, false)
	return true, "Autoloader unlinked successfully."
end)

-- Arm to rack links (missile compatibility)
ACF.RegisterClassPreLinkCheck("acf_autoloader", "acf_rack", function(This, Rack)
	if IsValid(This:ACF_GetUserVar("Gun")) or Rack.Autoloader then return false, "Autoloader is already linked to that rack." end
	return true
end)

ACF.RegisterClassLinkCheck("acf_autoloader", "acf_rack", function(This, Rack)
	if Rack:GetPos():DistToSqr(This:GetPos()) > MaxDistance then return false, "This rack is too far from the autoloader." end
	return true
end)

ACF.RegisterClassLink("acf_autoloader", "acf_rack", function(This, Rack)
	This:ACF_SetUserVar("Gun", Rack)
	Rack.Autoloader = This
	return true, "Autoloader linked successfully."
end)

ACF.RegisterClassUnlink("acf_autoloader", "acf_rack", function(This, Rack)
	if not IsValid(This:ACF_GetUserVar("Gun")) or not Rack.Autoloader then return false, "Autoloader was not linked to that rack." end
	This:ACF_SetUserVar("Gun", nil)
	Rack.Autoloader = nil
	return true, "Autoloader unlinked successfully."
end)

-- Arm to ammo links
ACF.RegisterClassPreLinkCheck("acf_autoloader", "acf_ammo", function(This, Ammo)
	Ammo.Autoloaders = Ammo.Autoloaders or {}
	if This:ACF_GetUserVar("AmmoCrates")[Ammo] or Ammo.Autoloaders[This] then return false, "Autoloader is already linked to that ammo." end
	if not Ammo:ACF_GetUserVar("Shape").IsMechanized then return false, "Autoloaders can only feed from drums, carousels and cassettes." end

	return true
end)

ACF.RegisterClassLinkCheck("acf_autoloader", "acf_ammo", function(This, Ammo)
	if Ammo:GetPos():DistToSqr(This:GetPos()) > MaxDistance then return false, "This crate is too far from the autoloader." end
	if not ACF.AllowArbitraryParents and Ammo:GetParent() ~= This:GetParent() then return false, "Autoloader and ammo must share the same parent." end

	local BulletData = Ammo.SlotBulletData or Ammo.BulletData -- The biggest kind of round in the crate
	local Caliber = BulletData.CaseDiameter -- Necked cases are wider than their bore, so the case is what has to fit
	local Length = BulletData.RoundLength or (BulletData.ProjLength + BulletData.PropLength)
	if Ammo.IsMissileAmmo then
		local Weapon    = Classes.GetSubtypeByName("ACF.Missiles.BaseMissile", BulletData.WeaponType)
		local Round 	= Weapon and Weapon.Round
		if Round then Length = Round.ActualLength * ACF.InchToCm end
	end

	if BulletData and (Caliber - 0.01) > This:ACF_GetUserVar("AutoloaderCaliber") / 10 then return false, "Ammo is too wide for this autoloader." end

	-- An autoloader handles one piece of a two piece round
	if BulletData.TwoPiece then
		Length = Length / ACF.TwoPieceCount
	elseif Ammo:ACF_GetUserVar("Shape").IsCassette then
		-- Cassettes present a full length round to the autoloader from the conveyor, so half of it is enough
		Length = Length / 2
	end

	if BulletData and (Length - 0.01) > This:ACF_GetUserVar("AutoloaderLength") then return false, "Ammo is too long for this autoloader." end
	return true
end)

ACF.RegisterClassLink("acf_autoloader", "acf_ammo", function(This, Ammo)
	This:ACF_GetUserVar("AmmoCrates")[Ammo] = true
	Ammo.Autoloaders[This] = true
	BroadcastEntity("ACF_Autoloader_AmmoLinks", This, Ammo, true)
	return true, "Autoloader linked successfully."
end)

ACF.RegisterClassUnlink("acf_autoloader", "acf_ammo", function(This, Ammo)
	Ammo.Autoloaders = Ammo.Autoloaders or {}
	local AmmoCrates = This:ACF_GetUserVar("AmmoCrates")

	if not AmmoCrates[Ammo] or not Ammo.Autoloaders[This] then return false, "Autoloader was not linked to that ammo." end -- TODO: refactor when link API is refactored
	AmmoCrates[Ammo] = nil
	Ammo.Autoloaders[This] = nil
	BroadcastEntity("ACF_Autoloader_AmmoLinks", This, Ammo, false)
	return true, "Autoloader unlinked successfully."
end)

local TraceConfig = {start = Vector(), endpos = Vector(), filter = nil}

local FilterSelf, FilterGun, FilterAmmo, FilterParent, FilterFn
function FilterFn(x)
	return not (
		x == FilterSelf
		or x == FilterGun
		or x == FilterAmmo
		or x == FilterParent
		or x.noradius
		or not ACF.SharesContraptionOrOwner(FilterSelf, x)
		or x:IsPlayer()
		or x.IsACFMissile
		or ACF.GlobalFilter[x:GetClass()])
end

--- Calculates the reload efficiency of this autoloader for a gun and an ammo crate
--- @return number # The reload efficiency, always a usable value
--- @return boolean # Whether the autoloader currently can't load at all, which stalls the reload
function ENT:GetReloadEffAuto(Gun, Ammo)
	if not IsValid(Gun) then return ACF.AutoloaderFallbackCoef, true end -- The no weapon hint explains this
	-- A weapon that has never loaded has no crate to measure against, which is not a blockage
	if not IsValid(Ammo) then return ACF.AutoloaderFallbackCoef, false end

	local BreechPos = Gun:LocalToWorld(Gun.BreechPos)
	local BreechAng = Gun:LocalToWorldAngles(Gun.BreechAng)
	local GunForward = Gun:GetForward()
	-- Debug.Cross(BreechPos, 5, 5, Color(255, 0, 0), true)
	-- Debug.Cross(BreechPos + BreechAng:Forward() * 10, 5, 5, Color(255, 0, 0), true)

	local AutoloaderPos = self:GetPos()
	local AmmoPos = Ammo:GetPos()

	-- Autoloader must sit where the magazine would feed from...
	local DiffNorm = (BreechPos - AutoloaderPos):GetNormalized()
	local PositionAngle = math.deg(math.acos(math.Clamp(DiffNorm:Dot(BreechAng:Forward()), -1, 1)))
	-- ...but ram shells in the same direction the gun fires them
	local RamAngle = math.deg(math.acos(math.Clamp(self:GetForward():Dot(GunForward), -1, 1)))
	local GunArmAngle = PositionAngle + RamAngle
	local GunArmAngleAligned = not ACF.EnforceRequirements or GunArmAngle < ACF.AutoloaderMaxAngleDiff
	self:SetRequirement("autoloader_breech_alignment", GunArmAngleAligned,
		{ Angle = math.Round(GunArmAngle), Limit = ACF.AutoloaderMaxAngleDiff, Weapon = Gun })

	TraceConfig.filter = FilterFn
	FilterSelf = self
	FilterGun = Gun
	FilterAmmo = Ammo
	FilterParent = self:GetParent()

	-- Check LOS from arm to breech is unobstructed
	TraceConfig.start = AutoloaderPos
	TraceConfig.endpos = BreechPos
	local TraceResult = TraceLine(TraceConfig)
	self:SetRequirement("autoloader_path_breech", not (ACF.EnforceRequirements and TraceResult.Hit),
		TraceResult.Hit and { Blocker = TraceResult.Entity, HitPos = self:WorldToLocal(TraceResult.HitPos), Target = Gun })

	-- Check LOS from arm to ammo is unobstructed
	TraceConfig.start = AutoloaderPos
	TraceConfig.endpos = AmmoPos
	TraceResult = TraceLine(TraceConfig)
	self:SetRequirement("autoloader_path_ammo", not (ACF.EnforceRequirements and TraceResult.Hit),
		TraceResult.Hit and { Blocker = TraceResult.Entity, HitPos = self:WorldToLocal(TraceResult.HitPos), Target = Ammo })

	ACF.Hints.Set(self, "autoloader_mount_points", Gun.IsACFRack and table.Count(Gun.MountPoints) ~= 1)

	-- Gun to arm
	local GunMoveOffset = self:WorldToLocal(BreechPos)

	-- Gun to ammo
	local AmmoMoveOffset = self:WorldToLocal(Ammo:GetPos())
	local AmmoAngleDiff = Ammo:ACF_GetUserVar("Shape").GetShellAngleDiff(Ammo, self:GetForward())

	local HorizontalScore = ACF.Normalize(math.abs(GunMoveOffset.x) + math.abs(AmmoMoveOffset.x) + math.abs(GunMoveOffset.y) + math.abs(AmmoMoveOffset.y), ACF.AutoloaderWorstDistHorizontal, ACF.AutoloaderBestDistHorizontal)
	local VerticalScore = ACF.Normalize(math.abs(GunMoveOffset.z) + math.abs(AmmoMoveOffset.z), ACF.AutoloaderWorstDistVertical, ACF.AutoloaderBestDistVertical)
	local AngularScore = ACF.Normalize(AmmoAngleDiff, ACF.AutoloaderWorstDistAngular, ACF.AutoloaderBestDistAngular)

	ACF.Hints.Set(self, "autoloader_misaligned", AngularScore <= 0)

	local HealthScore = self.ACF.Health / self.ACF.MaxHealth
	return 1 * HorizontalScore * VerticalScore * AngularScore * HealthScore, not self:RequirementsMet()
end

--- Plays the autoloader's sound once per reload, when loading actually begins
--- Meant to be called from the linked weapon's reload loop, after its UpdateLoadMod
--- @param Weapon entity The gun or rack being reloaded
--- @param Config table The reload's progress timer config, nil on instant reloads
--- @param Blocked boolean Whether the reload is currently stalled
function ENT:PlayLoadSound(Weapon, Config, Blocked)
	if Blocked or not Config or Config.LoadSoundPlayed then return end

	Config.LoadSoundPlayed = true

	-- Crew-loaded reloads stay silent, UpdateLoadMod decides who is doing the loading
	if not Weapon.AutoloaderFeeding then return end

	local Path = self:ACF_GetUserVar("SoundPath")
	if not Path or Path == "" then return end

	Sounds.SendSound(self, Path, 70, 100 * self:ACF_GetUserVar("SoundPitch"), self:ACF_GetUserVar("SoundVolume"))
end

function ENT:GetCost()
	-- Based on caliber rather than volume, so long/short autoloaders of the same caliber cost the same
	local Caliber = self:ACF_GetUserVar("AutoloaderCaliber")

	return Caliber * 0.16
end

function ENT:Think()
	local Gun = self:ACF_GetUserVar("Gun")
	local AmmoCrate = next(self:ACF_GetUserVar("AmmoCrates"))
	local LinkedToGun = Gun and IsValid(Gun)
	local LinkedToCrate = AmmoCrate and IsValid(AmmoCrate)

	if LinkedToGun and LinkedToCrate then
		local Efficiency, Blocked = self:GetReloadEffAuto(Gun, AmmoCrate)

		-- Clamped like the gun does, so the estimate matches what the weapon will do
		self.EstimatedEfficiency = math.Clamp(Efficiency, ACF.AutoloaderFallbackCoef, ACF.AutoloaderMaxBonus)
		self.LoadBlocked = Blocked
		self.EstimatedReload = ACF.CalcReloadTime(Gun.Caliber, Gun.ClassData, Gun.WeaponData, AmmoCrate.BulletData, Gun) / self.EstimatedEfficiency
		-- Only guns with a magazine have a meaningful magazine reload
		self.EstimatedReloadMag = Gun.MagReload and ACF.CalcReloadTimeMag(Gun.Caliber, Gun.ClassData, Gun.WeaponData, AmmoCrate.BulletData, Gun) / self.EstimatedEfficiency or nil
	end

	ACF.Hints.Set(self, "autoloader_no_weapon", not LinkedToGun)
	ACF.Hints.Set(self, "autoloader_no_ammo", not LinkedToCrate)

	if not (LinkedToGun and LinkedToCrate) then ACF.Hints.Set(self, "autoloader_misaligned", false) end

	self:UpdateOverlay()

	self:NextThink(CurTime() + 5)

	return true
end

-- Requirements only mean something while linked, the link hints explain the rest
function ENT:ACF_ShowRequirements()
	return IsValid(self:ACF_GetUserVar("Gun")) and next(self:ACF_GetUserVar("AmmoCrates")) ~= nil
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Max Shell Caliber (mm)", self:ACF_GetUserVar("AutoloaderCaliber"))
	State:AddNumber("Max Shell Length (cm)", self:ACF_GetUserVar("AutoloaderLength"))
	State:AddNumber("Estimated Reload (s)", math.Round(self.EstimatedReload or 0, 4))
	if self.EstimatedReloadMag then
		State:AddNumber("Estimated Magazine Reload (s)", math.Round(self.EstimatedReloadMag, 4))
	end
end
