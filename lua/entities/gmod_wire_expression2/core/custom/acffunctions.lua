E2Lib.RegisterExtension("acf", true)
-- [ To Do ] --
-- #prop armor
--get incident armor ?
--hit calcs ?
--conversions ?

--DON'T FORGET TO UPDATE cl_acfdescriptions.lua WHEN ADDING FUNCTIONS

--===============================================================================================--
-- Local Variables and Helper Functions
--===============================================================================================--

local ACF       = ACF
local Classes   = ACF.Classes
local Clock     = ACF.Utilities.Clock
local Notify    = ACF.Utilities.Notify
local match     = string.match
local floor     = math.floor
local Round     = math.Round
local Remap     = math.Remap
local newE2Table	= E2Lib.newE2Table

local function IsACFEntity(Entity)
	if not validPhysics(Entity) then return false end

	local Match = match(Entity:GetClass(), "^acf_")

	return Match and true or false
end

local function RestrictInfo(Player, Entity)
	if not ACF.RestrictInfo then return false end

	return not isOwner(Player, Entity)
end

-- Round data of a gun's loaded round, or of a crate's round at Position (the one it feeds next if 0)
local function GetBulletData(Entity, Position)
	Position = floor(Position or 0)

	if Position > 0 and Entity.GetRoundAt then return (Entity:GetRoundAt(Position)) end
	if Entity.PeekRound then return (Entity:PeekRound()) end

	return Entity.BulletData
end

-- Get(BulletData, Entity) for a gun, or for a crate's round at Position, behind the usual entity checks
local function RoundValue(Context, Entity, Position, Default, Get)
	if not IsACFEntity(Entity) then return Default end
	if RestrictInfo(Context, Entity) then return Default end

	return Get(GetBulletData(Entity, Position), Entity)
end

local function GetReloadTime(Entity)
	local Unloading = Entity.State == "Unloading"
	local NewLoad = Entity.State ~= "Loaded" and Entity.CurrentShot == 0

	return (Unloading or NewLoad) and Entity.MagReload or Entity.ReloadTime or 0
end

--- Returns a table of all the linked wheels of a given entity (usually a gearbox?)
--- @param Target table Entity to get linked entities from
--- @return table<table, true> Linked The linked entities
local function GetLinkedWheels(Target)
	local Queued  = { [Target] = true }
	local Checked = {}
	local Linked  = {}
	local Current, Class, Sources

	while next(Queued) do
		Current = next(Queued)
		Class   = Current:GetClass()
		Sources = ACF.GetAllLinkSources(Class)

		Queued[Current] = nil
		Checked[Current] = true

		for Name, Action in pairs(Sources) do -- For all source types
			for Entity in pairs(Action(Current)) do -- For all entities of this source type
				if not (Checked[Entity] or Queued[Entity]) then
					if Name == "Wheels" then
						Checked[Entity] = true
						Linked[Entity] = true
					else
						Queued[Entity] = true
					end
				end
			end
		end
	end

	return Linked
end

--===============================================================================================--
-- General Functions
--===============================================================================================--

__e2setcost(2)

-- Returns current ACF drag divisor
e2function number acfDragDiv()
	return ACF.DragDiv
end

-- Returns 1 if functions returning sensitive info are restricted to owned props
e2function number acfInfoRestricted()
	return ACF.RestrictInfo and 1 or 0
end

-- Returns the internal torque multiplier
e2function number acfTorqueMult()
	return ACF.TorqueMult or 1
end

__e2setcost(5)

-- Returns the full name of an ACF entity
e2function string entity:acfName()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.Name or ""
end

-- Returns the short name of an ACF entity
e2function string entity:acfNameShort()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.ShortName or ""
end

-- Returns the type of ACF entity
e2function string entity:acfType()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.EntType or ""
end

-- Returns the class of ACF entity
e2function string entity:acfClass()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.Class or ""
end

-- Returns 1 if the entity is an ACF engine
e2function number entity:acfIsEngine()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFEngine and 1 or 0
end

-- Returns 1 if the entity is an ACF gearbox
e2function number entity:acfIsGearbox()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFGearbox and 1 or 0
end

-- Returns 1 if the entity is an ACF gun
e2function number entity:acfIsGun()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFGun and 1 or 0
end

-- Returns 1 if the entity is an ACF turret
e2function number entity:acfIsTurret()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFTurret and 1 or 0
end

-- Returns 1 if the entity is an ACF ammo crate
e2function number entity:acfIsAmmo()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFAmmo and 1 or 0
end

-- Returns 1 if the entity is an ACF fuel tank
e2function number entity:acfIsFuel()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsACFFueltank and 1 or 0
end

-- Returns the capacity of an acf ammo crate or fuel tank
e2function number entity:acfCapacity()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Capacity or 0
end

-- Returns the path of an ACF entity's sound
e2function string entity:acfSoundPath()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.SoundPath or ""
end

-- Returns 1 if an ACF engine, ammo crate, or fuel tank is on
e2function number entity:acfActive()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if this.CanConsume then return this:CanConsume() and 1 or 0 end

	return (this.Active or this.Load) and 1 or 0
end

-- Turns an ACF engine, ammo crate, or fuel tank on or off
e2function void entity:acfActive(number On)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Active", On)
end

-- Returns the current health of an entity
e2function number entity:acfPropHealth()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not ACF.Check(this) then return 0 end

	local Health = this.ACF.Health

	return Health and Round(Health, 2) or 0
end

-- Returns the max health of an entity
e2function number entity:acfPropHealthMax()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not ACF.Check(this) then return 0 end

	local MaxHealth = this.ACF.MaxHealth

	return MaxHealth and Round(MaxHealth, 2) or 0
end

-- Returns the current health percentage of an entity
e2function number entity:acfPropHealthPercent()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not ACF.Check(this) then return 0 end

	local PercHealth = this.ACF.Health / this.ACF.MaxHealth

	return PercHealth and Round(PercHealth, 2) or 0
end

-- Returns the current health of a specific convex of an entity
e2function number entity:acfConvexHealth(number ConvexID)
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return 0 end

	local Convex = MeshData.Convexes[floor(ConvexID)]
	if not Convex then return 0 end

	return Round(Convex.Health, 2)
end

-- Returns the max health of a specific convex of an entity
e2function number entity:acfConvexHealthMax(number ConvexID)
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return 0 end

	local Convex = MeshData.Convexes[floor(ConvexID)]
	if not Convex then return 0 end

	return Round(Convex.MaxHealth, 2)
end

-- Returns the health percentage of a specific convex of an entity
e2function number entity:acfConvexHealthPercent(number ConvexID)
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return 0 end

	local Convex = MeshData.Convexes[floor(ConvexID)]
	if not Convex or Convex.MaxHealth == 0 then return 0 end

	return Round(Convex.Health / Convex.MaxHealth, 2)
end

-- Returns the number of convexes of an entity
e2function number entity:acfConvexCount()
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return 0 end

	return #MeshData.Convexes
end

-- Returns the material of a specific convex of an entity
e2function string entity:acfConvexMaterial(number ConvexID)
	if not validPhysics(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return "" end

	local Convex = MeshData.Convexes[floor(ConvexID)]
	if not Convex then return "" end

	return Convex.Material or ""
end

-- Returns the materials of all convexes of an entity, indexed by convex ID
e2function array entity:acfConvexMaterials()
	if not validPhysics(this) then return {} end
	if RestrictInfo(self, this) then return {} end

	local MeshData = this.ACF_Volumetric_Mesh
	if not MeshData then return {} end

	local Result = {}

	for ConvexID, Convex in ipairs(MeshData.Convexes) do
		Result[ConvexID] = Convex.Material or ""
	end

	return Result
end

__e2setcost(10)

-- Returns the effective armor given an armor value and hit angle
e2function number acfEffectiveArmor(number Armor, number Angle)
	return Round(Armor / math.abs(math.cos(math.rad(math.min(Angle, 89.999)))), 2)
end

-- Returns the effective armor from a trace hitting a prop
e2function number ranger:acfEffectiveArmor()
	if not (this and validPhysics(this.Entity)) then return 0 end
	if RestrictInfo(self, this.Entity) then return 0 end
	if not ACF.Check(this.Entity) then return 0 end

	local Direction = (this.HitPos - this.StartPos):GetNormalized()
	local ConvexHit = ACF.GetConvexHit(this.Entity, this.HitPos, Direction)

	return ConvexHit and Round(ConvexHit.GeoThick, 2) or 0
end

__e2setcost(20)

--returns 1 if hitpos is on a clipped part of prop
e2function number entity:acfHitClip(vector HitPos)
	if not validPhysics(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return ACF.CheckClips(this, HitPos) and 1 or 0
end

-- Returns all the linked entities
e2function array entity:acfLinks()
	if not IsACFEntity(this) then return {} end
	if RestrictInfo(self, this) then return {} end

	local Result = {}
	local Count = 0

	for Entity in pairs(ACF.GetLinkedEntities(this)) do
		Count = Count + 1

		Result[Count] = Entity
	end

	return Result
end

--allows e2 to perform ACF links
e2function number entity:acfLinkTo(entity Target, number ShouldNotify)
	if not ACF.AllowDynamicLinking then
		if ShouldNotify ~= 0 then
			Notify.EntityWarningToPlayer(Target, self.player, "Dynamic linking has been disabled on this server.")
		end

		return 0
	end

	if not validPhysics(this) then return 0 end
	if not validPhysics(Target) then return 0 end
	if not (isOwner(self, this) and isOwner(self, Target)) then
		if ShouldNotify ~= 0 then
			Notify.EntityWarningToPlayer(Target, self.player, "Must be called on entities you own.")
		end

		return 0
	end

	if not this.Link then
		if ShouldNotify ~= 0 then
			Notify.EntityWarningToPlayer(Target, self.player, "This entity is not linkable.")
		end

		return 0
	end

	local Success, Message = this:Link(Target, true)

	if ShouldNotify ~= 0 then
		if Success then
			Notify.EntityNoticeToPlayer(Target, self.player, Message)
		else
			Notify.EntityWarningToPlayer(Target, self.player, Message)
		end
	end

	return Success and 1 or 0
end

--allows e2 to perform ACF unlinks
e2function number entity:acfUnlinkFrom(entity Target, number ShouldNotify)
	if not validPhysics(this) then return 0 end
	if not validPhysics(Target) then return 0 end
	if not (isOwner(self, this) and isOwner(self, Target)) then
		if ShouldNotify ~= 0 then
			Notify.EntityWarningToPlayer(Target, self.player, "Must be called on entities you own.")
		end

		return 0
	end

	if not this.Unlink then
		if ShouldNotify ~= 0 then
			Notify.EntityWarningToPlayer(Target, self.player, "This entity is not linkable.")
		end

		return 0
	end

	local Success, Message = this:Unlink(Target)

	if ShouldNotify > 0 then
		if Success then
			Notify.EntityNoticeToPlayer(Target, self.player, Message)
		else
			Notify.EntityWarningToPlayer(Target, self.player, Message)
		end
	end

	return Success and 1 or 0
end

--===============================================================================================--
-- Mobility Functions
--===============================================================================================--

__e2setcost(5)

-- Returns 1 if an ACF engine is electric
e2function number entity:acfIsElectric()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsElectric and 1 or 0
end

-- Returns the torque in N/m of an ACF engine
e2function number entity:acfMaxTorque()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.PeakTorque or 0
end

-- Returns the power in kW of an ACF engine
e2function number entity:acfMaxPower()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.PeakPower and math.Round(this.PeakPower) or 0
end

[deprecated = "Use acfMaxTorque instead"]
e2function number entity:acfMaxTorqueWithFuel()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.PeakTorque then return 0 end

	return this.PeakTorque
end

[deprecated = "Use acfMaxPower instead"]
e2function number entity:acfMaxPowerWithFuel()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.PeakPower and math.Round(this.PeakPower) or 0
end

-- Returns the idle rpm of an ACF engine
e2function number entity:acfIdleRPM()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IdleRPM or 0
end

-- Returns the powerband min of an ACF engine
e2function number entity:acfPowerbandMin()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.PeakMinRPM then return 0 end

	if this.IsElectric and this.IdleRPM then
		return math.max(this.IdleRPM, this.PeakMinRPM)
	end

	return this.PeakMinRPM
end

-- Returns the powerband max of an ACF engine
e2function number entity:acfPowerbandMax()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	if this.IsElectric and this.LimitRPM then
		return floor(this.LimitRPM * 0.5)
	end

	return this.PeakMaxRPM or 0
end

-- Returns the redline rpm of an ACF engine
e2function number entity:acfRedline()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.LimitRPM or 0
end

-- Returns the current rpm of an ACF engine
e2function number entity:acfRPM()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local FlyRPM = this.FlyRPM

	return FlyRPM and floor(FlyRPM) or 0
end

-- Returns the current torque of an ACF engine
e2function number entity:acfTorque()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Torque = this.Torque

	return Torque and floor(Torque) or 0
end

-- Returns the inertia of an ACF engine's flywheel
e2function number entity:acfFlyInertia()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Inertia or 0
end

-- Returns the mass of an ACF engine's flywheel
e2function number entity:acfFlyMass()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.FlywheelMass or 0
end

-- Returns the power in kW at the specified RPM
e2function number entity:acfPowerRPM(number N)
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.IsACFEngine then return 0 end

	local Idle = this.IdleRPM 
	local Redline = this.LimitRPM

	if N < 0 or N > Redline then return 0 end

	local PeakTorque = this.PeakTorqueHeld
	local Percent = Remap(N, Idle, Redline, 0, 1)
	local Power = (ACF.GetTorque(this.TorqueCurve, Percent) * PeakTorque * N) / 9548.8

	return Power
end

-- Returns the torque in N/m at the specified RPM
e2function number entity:acfTorqueRPM(number N)
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.IsACFEngine then return 0 end

	local Idle = this.IdleRPM 
	local Redline = this.LimitRPM

	if N < 0 or N > Redline then return 0 end

	local PeakTorque = this.PeakTorqueHeld
	local Percent = Remap(N, Idle, Redline, 0, 1)
	local Torque = ACF.GetTorque(this.TorqueCurve, Percent) * PeakTorque

	return Torque
end

-- Returns the current power of an ACF engine
e2function number entity:acfPower()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.Torque then return 0 end
	if not this.FlyRPM then return 0 end

	return floor(this.Torque * this.FlyRPM / 9548.8)
end

-- Returns the RPM at the peak power of an ACF engine
e2function number entity:acfPeakPowerRPM()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.PeakPowerRPM then return 0 end

	return Round(this.PeakPowerRPM)
end

-- Returns the RPM at the peak torque of an ACF engine
e2function number entity:acfPeakTorqueRPM()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.PeakTqRPM then return 0 end

	return Round(this.PeakTqRPM)
end

-- Returns 1 if the RPM of an ACF engine is inside the powerband
e2function number entity:acfInPowerband()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.FlyRPM then return 0 end

	local PowerbandMin
	local PowerbandMax

	if this.IsElectric then
		PowerbandMin = this.IdleRPM
		PowerbandMax = floor((this.LimitRPM or 0) * 0.5)
	else
		PowerbandMin = this.PeakMinRPM
		PowerbandMax = this.PeakMaxRPM
	end

	if not PowerbandMin then return 0 end
	if not PowerbandMax then return 0 end
	if this.FlyRPM < PowerbandMin then return 0 end
	if this.FlyRPM > PowerbandMax then return 0 end

	return 1
end

-- Returns the throttle of an ACF engine
e2function number entity:acfThrottle()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Throttle = this.Throttle

	return Throttle and Throttle * 100 or 0
end

-- Sets the throttle value for an ACF engine
e2function void entity:acfThrottle(number Throttle)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Throttle", Throttle)
end

-- Returns the current gear for an ACF gearbox
e2function number entity:acfGear()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Gear or 0
end

-- Returns the number of gears for an ACF gearbox
e2function number entity:acfNumGears()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.GearCount or 0
end

-- Returns the final ratio for an ACF gearbox
e2function number entity:acfFinalRatio()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.FinalDrive or 0
end

-- Returns the total ratio (current gear * final) for an ACF gearbox
e2function number entity:acfTotalRatio()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.GearRatio or 0
end

-- Returns the max torque for an ACF gearbox
e2function number entity:acfTorqueRating()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.MaxTorque or 0
end

-- Returns whether an ACF gearbox is dual clutch
e2function number entity:acfIsDual()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.DualClutch and 1 or 0
end

-- Returns the time in ms an ACF gearbox takes to change gears
e2function number entity:acfShiftTime()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Time = this.SwitchTime

	return Time and Time * 1000 or 0
end

-- Returns 1 if an ACF gearbox is in gear
e2function number entity:acfInGear()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.InGear and 1 or 0
end

-- Returns the ratio for a specified gear of an ACF gearbox
e2function number entity:acfGearRatio(number Gear)
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.Gears then return 0 end

	return this.Gears[floor(Gear)] or 0
end

-- Returns whether a gearbox is using realistic or legacy ratios
e2function number entity:acfIsRealisticRatio()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.GearboxRealisticRatio and 1 or 0
end

-- Returns the current torque output for an ACF gearbox
e2function number entity:acfTorqueOut()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.min(this.TotalReqTq or 0, this.MaxTorque or 0) / (this.GearRatio or 1)
end

-- Sets the gear ratio of a CVT, set to 0 to use built-in algorithm
e2function void entity:acfCVTRatio(number Ratio)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("CVT Ratio", math.Clamp(Ratio, 0, 1))
end

-- Sets the current gear for an ACF gearbox
e2function void entity:acfShift(number Gear)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Gear", Gear)
end

-- Cause an ACF gearbox to shift up
e2function void entity:acfShiftUp()
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Gear Up", 1) --doesn't need to be toggled off
end

-- Cause an ACF gearbox to shift down
e2function void entity:acfShiftDown()
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Gear Down", 1) --doesn't need to be toggled off
end

-- Sets the brakes for an ACF gearbox
e2function void entity:acfBrake(number Brake)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Brake", Brake)
end

-- Sets the left brakes for an ACF gearbox
e2function void entity:acfBrakeLeft(number Brake)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Left Brake", Brake)
end

-- Sets the right brakes for an ACF gearbox
e2function void entity:acfBrakeRight(number Brake)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Right Brake", Brake)
end

-- Sets the clutch for an ACF gearbox
e2function void entity:acfClutch(number Clutch)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Clutch", Clutch)
end

-- Sets the left clutch for an ACF gearbox
e2function void entity:acfClutchLeft(number Clutch)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Left Clutch", Clutch)
end

-- Sets the right clutch for an ACF gearbox
e2function void entity:acfClutchRight(number Clutch)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Right Clutch", Clutch)
end

-- Sets the steer ratio for an ACF double differential gearbox
e2function void entity:acfSteerRate(number Rate)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Steer Rate", Rate)
end

-- Applies gear hold for an automatic ACF gearbox
e2function void entity:acfHoldGear(number Hold)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Hold Gear", Hold)
end

-- Sets the shift point scaling for an automatic ACF gearbox
e2function void entity:acfShiftPointScale(number Scale)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Shift Speed Scale", Scale)
end

-- Sets the ACF fuel tank refuel duty status, which supplies fuel to other fuel tanks
e2function void entity:acfRefuelDuty(number On)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Refuel Duty", On)
end

e2function void entity:acfDisableRevLimiter(number Disabled)
	if not this.IsACFEngine then return end
	if RestrictInfo(self, this) then return end

	this.revLimiterEnabled = not tobool(Disabled)
end

__e2setcost(10)

-- Returns the remaining liters or kilowatt hours of fuel in an ACF fuel tank or engine
e2function number entity:acfFuel()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if this.Amount then return Round(this.Amount, 2) end

	local Fuel = 0
	local Source = ACF.GetLinkSource(this:GetClass(), "FuelTanks")

	if not Source then return 0 end

	for Tank in pairs(Source(this)) do
		Fuel = Fuel + Tank.Amount
	end

	return Round(Fuel, 2)
end

-- Returns the amount of fuel in an ACF fuel tank or available to an engine as a percentage of capacity
e2function number entity:acfFuelLevel()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if this.Capacity then return Round((this.Amount or 0) / this.Capacity, 2) end

	local Fuel = 0
	local Capacity = 0
	local Source = ACF.GetLinkSource(this:GetClass(), "FuelTanks")

	if not Source then return 0 end

	for Tank in pairs(Source(this)) do
		Fuel = Fuel + Tank.Amount
		Capacity = Capacity + Tank.Capacity
	end

	return Round(Fuel / Capacity, 2)
end

-- Returns the current fuel consumption in liters per minute or kilowatts of an engine
e2function number entity:acfFuelUse()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.GetConsumption then return 0 end
	if not this.Throttle then return 0 end
	if not this.FlyRPM then return 0 end

	return this:GetConsumption(this.Throttle, this.FlyRPM) * 60
end

-- Returns the peak fuel consumption in liters per minute or kilowatts of an engine at powerband max, for the current fuel type the engine is using
e2function number entity:acfPeakFuelUse()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.GetConsumption then return 0 end
	if not this.LimitRPM then return 0 end

	return this:GetConsumption(1, this.LimitRPM) * 60
end

__e2setcost(20)

-- returns any wheels linked to this engine/gearbox or child gearboxes
e2function array entity:acfGetLinkedWheels()
	if not IsACFEntity(this) then return {} end
	if RestrictInfo(self, this) then return {} end

	local Wheels = {}
	local Count = 0

	for Wheel in pairs(GetLinkedWheels(this)) do
		Count = Count + 1
		Wheels[Count] = Wheel
	end

	return Wheels
end

--===============================================================================================--
-- Weaponry Functions
--===============================================================================================--

__e2setcost(5)

-- Returns 1 if the ACF gun is ready to fire
e2function number entity:acfReady()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.State == "Loaded" and 1 or 0
end

-- Returns the state of the ACF entity
e2function string entity:acfState()
	if not IsACFEntity(this) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this.State or ""
end

-- Returns time to next shot of an ACF weapon
e2function number entity:acfReloadTime()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if this.State == "Loaded" then return 0 end

	return GetReloadTime(this)
end

-- Returns number between 0 and 1 which represents reloading progress of an ACF weapon. Useful for progress bars
e2function number entity:acfReloadProgress()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end
	if not this.NextFire then return this.State == "Loaded" and 1 or 0 end

	return math.Clamp(1 - (this.NextFire - Clock.CurTime) / GetReloadTime(this), 0, 1)
end

-- Round functions

-- Returns the rounds left in an acf entity
--[[
	If its a weapon:
		If it is just a breech loaded weapon, 1 if its loaded otherwise 0
		If it has a magazine, number of rounds in the magazine currently
	Otherwise its a crate, returning the number of rounds in the crate
]]--
e2function number entity:acfRounds()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.CurrentShot or this.Ammo or 0
end

--Returns the number of rounds in active ammo crates linked to an ACF weapon
e2function number entity:acfAmmoCount()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Count = 0
	local Source = ACF.GetLinkSource(this:GetClass(), "Crates")

	if not Source then return 0 end

	for Crate in pairs(Source(this)) do
		if Crate:CanConsume() then
			Count = Count + Crate.Ammo
		end
	end

	return Count
end

--Returns the number of rounds in all ammo crates linked to an ACF weapon
e2function number entity:acfTotalAmmoCount()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Count = 0
	local Source = ACF.GetLinkSource(this:GetClass(), "Crates")

	if not Source then return 0 end

	for Crate in pairs(Source(this)) do
		Count = Count + Crate.Ammo
	end

	return Count
end

-- Returns the magazine size for an ACF gun, or the rounds it can currently fire if it has no magazine (belt feds, single-shot)
e2function number entity:acfMagSize()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.MagSize or this.CurrentShot or 0
end

-- Returns the number of rounds left in a magazine for an ACF gun
e2function number entity:acfMagRounds()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.CurrentShot or 0
end

-- returns time it takes for an ACF weapon to reload magazine
e2function number entity:acfMagReloadTime()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.MagReload or 0
end

local function Spread(BulletData, Entity)
	local Value = (Entity.GetSpread and Entity:GetSpread()) or Entity.Spread or 0

	if BulletData and BulletData.AmmoType == "ACF.Ammunition.FL" then
		return Value + (BulletData.FlechetteSpread or 0)
	end

	return Value
end

-- Returns the spread for an ACF gun or flechette ammo
e2function number entity:acfSpread()
	return RoundValue(self, this, 0, 0, Spread)
end

-- Returns the spread for an ACF gun or for the flechette ammo at this position in a crate's list
e2function number entity:acfSpread(number Position)
	return RoundValue(self, this, Position, 0, Spread)
end

-- Returns 1 if an ACF gun is reloading
e2function number entity:acfIsReloading()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.State == "Loading" and 1 or 0
end

-- Returns the rate of fire of an acf gun
e2function number entity:acfFireRate()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Time = this.ReloadTime

	return Time and Round(60 / Time, 2) or 0
end

-- Sets the firing state of an ACF weapon
e2function void entity:acfFire(number Fire)
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Fire", Fire)
end

-- Causes an ACF weapon to unload
e2function void entity:acfUnload()
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Unload", 1)
end

-- Causes an ACF weapon to reload
e2function void entity:acfReload()
	if not IsACFEntity(this) then return end
	if not isOwner(self, this) then return end

	this:TriggerInput("Reload", 1)
end

local function RoundType(BulletData)
	return ACF.GetLegacyStyleClassName(BulletData and BulletData.WeaponType or "")
end

local function AmmoType(BulletData)
	return ACF.GetLegacyStyleClassName(BulletData and BulletData.AmmoType or "")
end

-- Returns the type of weapon the ammo in an ACF ammo crate loads into
e2function string entity:acfRoundType()
	return RoundValue(self, this, 0, "", RoundType)
end

-- Returns the type of weapon the round at this position in an ACF ammo crate's list loads into
e2function string entity:acfRoundType(number Position)
	return RoundValue(self, this, Position, "", RoundType)
end

-- Returns the type of ammo in a crate or gun
e2function string entity:acfAmmoType()
	return RoundValue(self, this, 0, "", AmmoType)
end

-- Returns the type of ammo at this position in a crate's list
e2function string entity:acfAmmoType(number Position)
	return RoundValue(self, this, Position, "", AmmoType)
end

--Returns the number of rounds in a subdevided ammobox by position
e2function number entity:acfAmmoTypeCount(number Position)
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	local Count = this:GetPositionCounts()

	return Count[Position]
	
end

-- Returns the rounds left in an ACF ammo crate by position in its list
e2function table entity:acfRoundCounts()
	local ret = newE2Table()
	if not (IsACFEntity(this) and this.IsACFAmmo) then return ret end
	if RestrictInfo(self, this) then return ret end

	for Position, Count in ipairs(this:GetPositionCounts()) do
		ret.n[Position]      = Count
		ret.ntypes[Position] = "n"
		ret.size             = ret.size + 1
	end

	return ret
end

-- Returns the type of ammo that will leave an ACF ammo crate next
e2function string entity:acfNextRoundType()
	if not (IsACFEntity(this) and this.IsACFAmmo) then return "" end
	if RestrictInfo(self, this) then return "" end

	return this:GetNextAmmoType()
end

-- Limits an ACF ammo crate to feeding the round at this position in its list, 0 lets it feed all of them
e2function void entity:acfSetRoundFilter(number Position)
	if not (IsACFEntity(this) and this.IsACFAmmo) then return end
	if not isOwner(self, this) then return end

	this:SetPositionFilter(Position)
end

-- Returns the caliber of an ammo
e2function number entity:acfCaliber()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Caliber or 0
end

local function MuzzleVel(BulletData)
	local Value = BulletData and BulletData.MuzzleVel

	return Value and Value * ACF.Scale or 0
end

local function ProjectileMass(BulletData)
	return BulletData and BulletData.ProjMass or 0
end

local function DragCoef(BulletData)
	local Value = BulletData and BulletData.DragCoef

	return Value and Value / ACF.DragDiv or 0
end

-- Returns the muzzle velocity of the ammo in a crate or gun
e2function number entity:acfMuzzleVel()
	return RoundValue(self, this, 0, 0, MuzzleVel)
end

-- Returns the muzzle velocity of the round at this position in a crate's list
e2function number entity:acfMuzzleVel(number Position)
	return RoundValue(self, this, Position, 0, MuzzleVel)
end

-- Returns the mass of the projectile in a crate or gun
e2function number entity:acfProjectileMass()
	return RoundValue(self, this, 0, 0, ProjectileMass)
end

-- Returns the mass of the projectile at this position in a crate's list
e2function number entity:acfProjectileMass(number Position)
	return RoundValue(self, this, Position, 0, ProjectileMass)
end

e2function number entity:acfDragCoef()
	return RoundValue(self, this, 0, 0, DragCoef)
end

e2function number entity:acfDragCoef(number Position)
	return RoundValue(self, this, Position, 0, DragCoef)
end

-- Returns the fin multiplier of the missile/bomb
e2function number entity:acfFinMul()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.FinMultiplier or 0
end

-- Returns the weight of the missile
e2function number entity:acfMissileWeight()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.ForcedMass or 0
end

-- Returns the length of the missile
e2function number entity:acfMissileLength()
	if not IsACFEntity(this) then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Length or 0
end

local function FLSpikes(BulletData)
	return BulletData and BulletData.Flechettes or 0
end

local function FLSpikeMass(BulletData)
	return BulletData and BulletData.FlechetteMass or 0
end

local function FLSpikeRadius(BulletData)
	local Radius = BulletData and BulletData.FlechetteRadius

	return Radius and Round(Radius * 10, 2) or 0
end

-- Returns the number of projectiles in a flechette round
e2function number entity:acfFLSpikes()
	return RoundValue(self, this, 0, 0, FLSpikes)
end

-- Returns the number of projectiles in the flechette round at this position in a crate's list
e2function number entity:acfFLSpikes(number Position)
	return RoundValue(self, this, Position, 0, FLSpikes)
end

-- Returns the mass of a single spike in a FL round in a crate or gun
e2function number entity:acfFLSpikeMass()
	return RoundValue(self, this, 0, 0, FLSpikeMass)
end

-- Returns the mass of a single spike in the FL round at this position in a crate's list
e2function number entity:acfFLSpikeMass(number Position)
	return RoundValue(self, this, Position, 0, FLSpikeMass)
end

-- Returns the radius of the spikes in a flechette round in mm
e2function number entity:acfFLSpikeRadius()
	return RoundValue(self, this, 0, 0, FLSpikeRadius)
end

-- Returns the radius of the spikes in the flechette round at this position in a crate's list in mm
e2function number entity:acfFLSpikeRadius(number Position)
	return RoundValue(self, this, Position, 0, FLSpikeRadius)
end

-- A value from the ammo type's display data for this round, rounded to 2 decimals
local function DisplayValue(BulletData, Key)
	local Type = BulletData and Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", BulletData.AmmoType)

	if not Type then return 0 end

	local DisplayData = Type:GetDisplayData(BulletData)
	local Value       = DisplayData and DisplayData[Key]

	return Value and Round(Value, 2) or 0
end

local function Penetration(BulletData) return DisplayValue(BulletData, "MaxPen") end
local function BlastRadius(BulletData) return DisplayValue(BulletData, "BlastRadius") end

__e2setcost(10)

-- Returns the penetration of an ACF round
e2function number entity:acfPenetration()
	return RoundValue(self, this, 0, 0, Penetration)
end

-- Returns the penetration of the round at this position in a crate's list
e2function number entity:acfPenetration(number Position)
	return RoundValue(self, this, Position, 0, Penetration)
end

-- Returns the blast radius of an ACF round
e2function number entity:acfBlastRadius()
	return RoundValue(self, this, 0, 0, BlastRadius)
end

-- Returns the blast radius of the round at this position in a crate's list
e2function number entity:acfBlastRadius(number Position)
	return RoundValue(self, this, Position, 0, BlastRadius)
end

--===============================================================================================--
-- Turret Functions
--===============================================================================================--

__e2setcost(5)


-- Getters --

-- Returns the turret's current angle
e2function number entity:acfGetTurretAngle()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.Round(-this.CurrentAngle,4)
end

-- Returns the turret's forward (using the rotator)
e2function vector entity:acfGetTurretForward()
	if not this.IsACFTurret then return Vector() end
	if RestrictInfo(self, this) then return Vector() end

	if not IsValid(this.Rotator) then return this:GetForward() end

	return this.Rotator:GetForward()
end

e2function entity entity:acfGetTurretRotator()
	if not this.IsACFTurret then return end
	if RestrictInfo(self, this) then return end

	if not IsValid(this.Rotator) then return end

	return this.Rotator
end

-- Returns the turret's linked gyroscope
e2function entity entity:acfGetTurretGyro()
	if not this.IsACFTurret then return end
	if RestrictInfo(self, this) then return end

	local Gyro = this:ACF_GetUserVar("Gyro")

	return IsValid(Gyro) and Gyro or nil
end

-- Returns the turret's linked gyroscope
e2function entity entity:acfGetTurretMotor()
	if not this.IsACFTurret then return end
	if RestrictInfo(self, this) then return end

	local Motor = this:ACF_GetUserVar("Motor")

	return IsValid(Motor) and Motor or nil
end

-- Returns the turret's loaded mass, in kg
e2function number entity:acfGetTurretMass()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.Round(this.TurretData.TotalMass,2)
end

-- Returns the turret's center of mass, local to the turret
e2function vector entity:acfGetTurretMassCenter()
	if not this.IsACFTurret then return Vector() end
	if RestrictInfo(self, this) then return Vector() end

	return this:WorldToLocal(this.Rotator:LocalToWorld(this.TurretData.LocalCoM))
end

-- Returns the turret's current slew rate, in degrees/second
e2function number entity:acfGetTurretSlewRate()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.Round(-this.SlewRate / Clock.DeltaTime,2)
end

-- Returns the turret's top slew rate, in degrees/second
e2function number entity:acfGetTurretMaxSlewRate()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.Round(this.MaxSlewRate,2)
end

-- Returns the turret's acceleration, in degrees/second ^ 2
e2function number entity:acfGetTurretSlewAccel()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return math.Round(this.SlewAccel,4)
end

-- Returns whether or not the turret is stabilized, and the percentage (0-1)
e2function number entity:acfGetTurretStabilized()
	if not this.IsACFTurret then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.Stabilized and this.StabilizeAmount or 0
end

local turretdatatypeid = {
	MaxSlewRate		= "n",
	SlewAccel		= "n",
	Angle			= "n",
	RingSize		= "n",
	Teeth			= "n",

	Stabilized		= "n",
	StabilizeAmount	= "n",

	HasArc			= "n",
	Minimum			= "n",
	Maximum			= "n",

	TotalMass		= "n",
	LocalMassCenter	= "v",

	Motor			= "e",
	Gyro			= "e",
}
-- Returns the turret's data
e2function table entity:acfGetTurretData()
	local ret = newE2Table()
	if not (IsACFEntity(this) and this.IsACFTurret) then return ret end
	if RestrictInfo(self, this) then return ret end
	local td = this.TurretData

	local Data = {
		MaxSlewRate		= math.Round(this.MaxSlewRate,2),
		SlewAccel		= math.Round(this.SlewAccel,4),
		Angle			= -this.CurrentAngle,
		RingSize		= td.RingSize,
		Teeth			= td.Teeth,

		Stabilized		= this.Stabilized,
		StabilizeAmount	= this.StabilizeAmount,

		HasArc			= this.HasArc,
		Minimum			= this.MinDeg,
		Maximum			= this.MaxDeg,

		TotalMass		= td.TotalMass,
		LocalMassCenter	= IsValid(this.Rotator) and this:WorldToLocal(this.Rotator:LocalToWorld(td.LocalCoM)) or Vector(),
	}

	ret.size = 12

	local Motor = this:ACF_GetUserVar("Motor")

	if IsValid(Motor) then
		Data.Motor = Motor
		ret.size = ret.size + 1
	end

	local Gyro = this:ACF_GetUserVar("Gyro")

	if IsValid(Gyro) then
		Data.Gyro = Gyro
		ret.size = ret.size + 1
	end

	for k,v in pairs(Data) do
		local tid = turretdatatypeid[k]

		ret.s[k] = v
		ret.stypes[k] = tid
	end

	return ret
end

local motordatatypeid = {
	Torque	= "n",
	Speed	= "n",
	CompSize	= "n",
	Teeth	= "n"
}
-- Returns the turret motor's data
e2function table entity:acfGetTurretMotorData()
	local ret = newE2Table()
	if not (IsACFEntity(this) and this:GetClass() == "acf_turret_motor") then return ret end
	if RestrictInfo(self, this) then return ret end

	local Data = {
		Torque		= this.Torque,
		Speed		= this.Speed,
		CompSize	= this.CompSize,
		Teeth		= this.Teeth
	}

	for k,v in pairs(Data) do
		local tid = motordatatypeid[k]

		ret.s[k] = v
		ret.stypes[k] = tid
	end

	ret.size = 4

	return ret
end

e2function number entity:acfIsGyroDual()
	if not (IsACFEntity(this) and this:GetClass() == "acf_turret_gyro") then return 0 end
	if RestrictInfo(self, this) then return 0 end

	return this.IsDual and 1 or 0
end

-- Setters --

-- Makes the turret go back to home angle
e2function void entity:acfCenterTurret()
	if not this.IsACFTurret then return end
	if not isOwner(self, this) then return end

	this:InputDirection(0)
end

-- Makes the turret attempt to point to the requested degree
e2function void entity:acfAimTurret(number Degree)
	if not this.IsACFTurret then return end
	if not isOwner(self, this) then return end

	this:InputDirection(Degree)
end

-- Makes the turret attempt to point to the angle
e2function void entity:acfAimTurret(angle Angle)
	if not this.IsACFTurret then return end
	if not isOwner(self, this) then return end

	this:InputDirection(Angle)
end

-- Makes the turret attempt to point to the position
e2function void entity:acfAimTurret(vector Position)
	if not this.IsACFTurret then return end
	if not isOwner(self, this) then return end

	this:InputDirection(Position)
end