local Clock             = ACF.Utilities.Clock
local RecacheBindOutput = ENT.RecacheBindOutput
local abs, min, max     = math.abs, math.min, math.max

local MAX_WEAPONS = 9    -- as many as there are number keys
local RELEASE_GAP = 0.12 -- seconds between two rounds of a ripple
local RELEASE_TRY = 0.5  -- seconds a press keeps trying, for racks that are still busy with their last one
local BELOW       = Vector(100, 40, 6) -- units along, across and down. Racks this close under another one are in the way of what it drops
local SINGLE, PAIR, RIPPLE = 1, 2, 3
local IS_MODE     = { [SINGLE] = true, [PAIR] = true, [RIPPLE] = true }
local ROCKETS     = { UAR = true, FFAR = true, ARTY = true } -- These start out in ripple

local function Init(Entity)
	Entity.FlightWeapons     = {} -- What the pilot can pick, in order of their keys: guns first, then by name
	Entity.FlightWeapon      = nil -- Name of the picked one, nil is safe
	Entity.FlightWeaponModes = nil -- Name -> release mode, read from the saved ones once they're needed
	Entity.FlightRounds      = {} -- Name -> the round picked for a gun
	Entity.RackStores        = {} -- Rack -> what it carries, kept while it's empty
	Entity.FlightGunState    = { Index = 1 }
end

-- On aircraft one trigger fires whatever is picked. Nothing is picked until the pilot does, so sitting down can't drop a bomb
-- The Wire chips that do this themselves turn off firing on the controller
function ENT:HasWeaponSelection(SelfTbl)
	return SelfTbl.Flying and not self:GetDisableFiring()
end

-- Racks all look alike, what counts is what hangs on them
local function GetStore(Entity, SelfTbl, Rack)
	local Stores  = SelfTbl.RackStores
	local Missile = Rack.MountPoints and Rack.MountPoints[Rack.PointIndex] and Rack.MountPoints[Rack.PointIndex].Missile

	if not IsValid(Missile) then
		for _, Other in pairs(Rack.Missiles or {}) do
			if IsValid(Other) then Missile = Other break end
		end
	end

	if IsValid(Missile) and (not Stores[Rack] or Stores[Rack].Missile ~= Missile) then
		Stores[Rack] = { Missile = Missile, Name = Missile.Name, Ammo = Missile.BulletData.AmmoType, Rocket = ROCKETS[Missile.ShortName] or false, Ballistics = Entity:GetStoreBallistics(Missile) }
	end

	return Stores[Rack]
end

--- Every weapon linked to the controller, twins together
function ENT:ListFlightWeapons(SelfTbl)
	local List, ByName = {}, {}
	local Modes = SelfTbl.FlightWeaponModes

	if not Modes then
		Modes = util.JSONToTable(self:ACF_GetUserVar("WeaponModes") or "") or {}
		SelfTbl.FlightWeaponModes = Modes
	end

	for Weapon in pairs(SelfTbl.Weapons) do
		if IsValid(Weapon) and not SelfTbl.GunsSmoke[Weapon] then
			local IsGun = Weapon:GetClass() == "acf_gun"
			local Store = not IsGun and GetStore(self, SelfTbl, Weapon)
			local Name  = IsGun and Weapon.Name or Store and Store.Name

			if Name then
				local Group = ByName[Name]

				if not Group then
					Group = { Name = Name, IsGun = IsGun, Ammo = IsGun and Weapon.BulletData.AmmoType or Store and Store.Ammo or "", Loaded = 0, Total = 0, Ready = false, NextFire = 0, ReloadTime = 0, Mounts = {} }
					Group.Mode = IsGun and 0 or IS_MODE[Modes[Name]] and Modes[Name] or Store.Rocket and RIPPLE or SINGLE

					ByName[Name] = Group
					List[#List + 1] = Group
				end

				Group.Mounts[#Group.Mounts + 1] = Weapon
				-- A belt counts everything in the crates as loaded, and twins share those
				Group.Loaded = Weapon.IsBelted and max(Group.Loaded, Weapon.CurrentShot or 0) or Group.Loaded + (Weapon.CurrentShot or 0)
				Group.Total  = max(Group.Total, Weapon.TotalAmmo or 0) -- Twins mostly feed from the same crates

				if Weapon.State == "Loaded" then
					Group.Ready = true
				elseif Weapon.NextFire and (Group.NextFire == 0 or Weapon.NextFire < Group.NextFire) then
					Group.NextFire, Group.ReloadTime = Weapon.NextFire, Weapon.ReloadTime or 0
				end
			end
		end
	end

	table.sort(List, function(A, B)
		if A.IsGun ~= B.IsGun then return A.IsGun end

		return A.Name < B.Name
	end)

	for I = #List, MAX_WEAPONS + 1, -1 do List[I] = nil end

	return List
end

local function GetPicked(SelfTbl)
	for Index, Group in ipairs(SelfTbl.FlightWeapons) do
		if Group.Name == SelfTbl.FlightWeapon then return Group, Index end
	end
end

function ENT:GetPickedWeapon(SelfTbl)
	return (GetPicked(SelfTbl))
end

--- Picks a weapon by name, nil puts it on safe
function ENT:PickFlightWeapon(SelfTbl, Name)
	if SelfTbl.FlightWeapon == Name then return end

	SelfTbl.FlightWeapon   = Name
	SelfTbl.FlightWaitFire = true -- A trigger that's already down has to be let go first
	SelfTbl.FlightTrigger  = false
	SelfTbl.FlightOwed     = nil
	self:FireWeapons(SelfTbl.FlightGunState, false, {})
	self:SendFlightWeapons(SelfTbl)
end

-- The same number again goes back to safe
local function PickIndex(Entity, SelfTbl, Index)
	local Group = SelfTbl.FlightWeapons[Index]
	if not Group then return end

	Entity:PickFlightWeapon(SelfTbl, Group.Name ~= SelfTbl.FlightWeapon and Group.Name or nil)
end

-- Through all of them, then safe
local function PickNext(Entity, SelfTbl)
	local _, Index = GetPicked(SelfTbl)
	local Group = SelfTbl.FlightWeapons[(Index or 0) + 1]

	Entity:PickFlightWeapon(SelfTbl, Group and Group.Name or nil)
end

-- How stores are released, or the kind of round on a gun
local function NextMode(Entity, SelfTbl)
	local Group = GetPicked(SelfTbl)
	if not Group then return end

	if Group.IsGun then
		SelfTbl.FlightRounds[Group.Name] = Entity:CycleRounds(Group.Mounts, SelfTbl.FlightRounds[Group.Name])
	else
		Group.Mode = Group.Mode % RIPPLE + 1
		SelfTbl.FlightWeaponModes[Group.Name] = Group.Mode
		Entity:ACF_SetUserVar("WeaponModes", util.TableToJSON(SelfTbl.FlightWeaponModes))
	end

	Entity:SendFlightWeapons(SelfTbl)
end

-- Whether there's still one of the same hanging right under it, like in a bomb bay
local function IsAbove(Spots, Pos)
	for _, Other in pairs(Spots) do
		if Pos.z - Other.z > BELOW.z and abs(Pos.x - Other.x) < BELOW.x and abs(Pos.y - Other.y) < BELOW.y then return true end
	end

	return false
end

-- Lets one store go: off the fullest rack, and from the other side than the last one if it can, so it stays level
local function Release(Entity, SelfTbl, Group)
	local Base = Entity:ACF_GetUserVar("Baseplate")
	if not IsValid(Base) then return false end

	local Spots = {}

	for _, Rack in ipairs(Group.Mounts) do
		if IsValid(Rack) and Rack.State == "Loaded" then Spots[Rack] = Base:WorldToLocal(Rack:GetPos()) end
	end

	local Best, BestScore, BestSide = nil, -1, nil

	for _, Rack in ipairs(Group.Mounts) do
		local Pos = Spots[Rack]

		if Pos and not Rack.RetryShoot and not IsAbove(Spots, Pos) then
			local Side  = Pos.y >= 0 and 1 or -1
			local Score = Rack.CurrentShot * 2 + (Side ~= SelfTbl.FlightLastSide and 1 or 0)

			if Score > BestScore then Best, BestScore, BestSide = Rack, Score, Side end
		end
	end

	if not Best then return false end

	SelfTbl.FlightLastSide = BestSide

	local WasFiring, Delay = Best.Firing, Best.FireDelay

	Best.Firing = true

	-- Racks wait a second between shots unless their Fire Delay is wired
	local Wired = Best.Inputs["Fire Delay"]

	if not (Wired and IsValid(Wired.Src)) then Best.FireDelay = min(Delay, 0.1) end
	if Best:CanShoot() then Best:Shoot() end

	Best.Firing, Best.FireDelay = WasFiring, Delay

	return true
end

--- Fires what's picked while the trigger is down
function ENT:ProcessFlightWeapons(SelfTbl, Trigger)
	local Group = GetPicked(SelfTbl)

	if not Trigger then SelfTbl.FlightWaitFire = nil end

	local Down    = Trigger and Group and not SelfTbl.FlightWaitFire or false
	local Pressed = Down and not SelfTbl.FlightTrigger

	SelfTbl.FlightTrigger = Down

	if Group and Group.IsGun then
		local Guns = {}
		for _, Gun in ipairs(Group.Mounts) do Guns[Gun] = true end

		self:FireWeapons(SelfTbl.FlightGunState, Down, Guns)
	elseif Down then
		if Group.Mode == RIPPLE then
			if Clock.CurTime >= (SelfTbl.FlightNextRelease or 0) and Release(self, SelfTbl, Group) then
				SelfTbl.FlightNextRelease = Clock.CurTime + RELEASE_GAP
			end
		elseif Pressed then
			SelfTbl.FlightOwed      = Group.Mode == PAIR and 2 or 1
			SelfTbl.FlightOwedUntil = Clock.CurTime + RELEASE_TRY
		end
	end

	while SelfTbl.FlightOwed do
		if not Group or Group.IsGun or Clock.CurTime > SelfTbl.FlightOwedUntil then
			SelfTbl.FlightOwed = nil
		elseif Release(self, SelfTbl, Group) then
			SelfTbl.FlightOwed = SelfTbl.FlightOwed > 1 and SelfTbl.FlightOwed - 1 or nil
		else
			break
		end
	end
end

--- Back to safe, with the pilot getting in or out
function ENT:ResetFlightWeapons(SelfTbl)
	SelfTbl.FlightWeapon      = nil
	SelfTbl.FlightWaitFire    = true
	SelfTbl.FlightTrigger     = false
	SelfTbl.FlightOwed        = nil
	SelfTbl.FlightWeaponsSent = nil
	SelfTbl.CCIPFall          = nil
	SelfTbl.CCIPSent          = nil

	RecacheBindOutput(self, SelfTbl, "Weapon", "")
	RecacheBindOutput(self, SelfTbl, "WeaponIndex", -1)
end

--- Lists the weapons again and tells the pilot about it if anything changed
function ENT:SendFlightWeapons(SelfTbl)
	local Enabled = self:HasWeaponSelection(SelfTbl)
	local List    = Enabled and self:ListFlightWeapons(SelfTbl) or {}

	SelfTbl.FlightWeapons = List

	local Group, Index = GetPicked(SelfTbl)
	if not Group then SelfTbl.FlightWeapon = nil end

	RecacheBindOutput(self, SelfTbl, "Weapon", Group and Group.Name or "")
	RecacheBindOutput(self, SelfTbl, "WeaponIndex", Index or Enabled and 0 or -1)

	local Parts = { tostring(Enabled), Index or 0 }

	for _, Weapon in ipairs(List) do
		Parts[#Parts + 1] = table.concat({ Weapon.Name, Weapon.Ammo, Weapon.Mode, Weapon.Loaded, Weapon.Total, tostring(Weapon.Ready), Weapon.NextFire, SelfTbl.FlightRounds[Weapon.Name] or "" }, "|")
	end

	local Stamp = table.concat(Parts, "\n")
	if Stamp == SelfTbl.FlightWeaponsSent then return end

	local Driver = SelfTbl.Driver
	if not IsValid(Driver) then return end

	SelfTbl.FlightWeaponsSent = Stamp

	net.Start("ACF_Controller_Weapons")
	net.WriteEntity(self)
	net.WriteBool(Enabled)
	net.WriteUInt(Index or 0, 4)
	net.WriteUInt(#List, 4)

	for _, Weapon in ipairs(List) do
		net.WriteString(Weapon.Name)
		net.WriteString(Weapon.Ammo)
		net.WriteString(SelfTbl.FlightRounds[Weapon.Name] or "")
		net.WriteUInt(Weapon.Mode, 2)
		net.WriteUInt(min(Weapon.Loaded, 65535), 16)
		net.WriteUInt(min(Weapon.Total, 65535), 16)
		net.WriteBool(Weapon.Ready)
		net.WriteFloat(Weapon.NextFire)
		net.WriteFloat(Weapon.ReloadTime)
	end

	net.Send(Driver)
end

-- 1 to 9 for the weapons, then next weapon and next mode
net.Receive("ACF_Controller_Weapons", function(_, Ply)
	local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
	local Key    = net.ReadUInt(4)

	if not IsValid(Entity) or not Entity.IsACFController or Entity.Driver ~= Ply then return end

	local SelfTbl = Entity:GetTable()
	if not Entity:HasWeaponSelection(SelfTbl) then return end

	if Key == 10 then
		PickNext(Entity, SelfTbl)
	elseif Key == 11 then
		NextMode(Entity, SelfTbl)
	else
		PickIndex(Entity, SelfTbl, Key)
	end
end)

ACF.AddInputAction("acf_controller", "Weapon", function(Controller, Value)
	local SelfTbl = Controller:GetTable()
	if not isnumber(Value) or not SelfTbl.Active or not Controller:HasWeaponSelection(SelfTbl) then return end

	local Group = SelfTbl.FlightWeapons[Value]

	Controller:PickFlightWeapon(SelfTbl, Group and Group.Name or nil)
end)

return Init
