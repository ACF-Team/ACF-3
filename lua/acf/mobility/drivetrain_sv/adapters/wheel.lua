jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Adapters   = Drivetrain.Adapters
local Rolling    = Drivetrain.Rolling
local WheelProp  = Drivetrain.WheelProp
local WheelGroup = Drivetrain.WheelGroup
local Wheel      = setmetatable(Adapters.Wheel or {}, { __index = Adapters.Base })

Adapters.Wheel = Wheel
Wheel.__index  = Wheel

local ENTITY          = FindMetaTable("Entity")
local PHYSOBJ         = FindMetaTable("PhysObj")
local VECTOR          = FindMetaTable("Vector")
local IsPhysObjValid  = ACF.Optimizations.IsPhysObjValid
local IsMotionEnabled = PHYSOBJ.IsMotionEnabled
local IsAsleep        = PHYSOBJ.IsAsleep
local Clock           = ACF.Utilities.Clock
local Clamp           = math.Clamp
local rad             = math.rad
local deg             = math.deg
local max             = math.max
local abs             = math.abs
local sqrt            = math.sqrt
local huge            = math.huge

local MAX_IMPULSE     = Drivetrain.MaxPhysImpulse
local IMMOVABLE       = Drivetrain.ImmovableInertia
-- Steps between inertia reads. A prop's mass rarely changes, and the learned load covers the gap
local INERTIA_TICKS   = 66
-- rad/s (4 Hz). Tire stick-slip is faster than this, so the engine doesn't follow it
local SHAFT_FREQUENCY = 2 * math.pi * 4
local SHAFT_DAMPING   = 1      -- Critical, so the shaft gives without ringing
-- rad/s. Any push wakes a prop, so a smaller change of speed is skipped and a parked vehicle can sleep
local MIN_PUSH        = 1e-3
local SPIN_SHARE      = 0.9    -- Share of physics' angular velocity limit a wheel is driven up to
local CAP_REFRESH     = 1      -- s between reads of the limit, which an addon may change at any time
-- rad/s of slip over the ground. Below it the ground may hold a tire either way, as static friction does
local SLIP_BAND       = 0.3
local INCH_TO_METER   = ACF.InchToMeter
local Push            = Vector()
local SpinCap         = huge
local CapRead         = -huge

-- deg/s. The most a wheel may spin about any axis. Read every CAP_REFRESH, as each read makes a new table
local function GetSpinCap()
	local Now = Clock.CurTime

	if Now - CapRead >= CAP_REFRESH or Now < CapRead then
		SpinCap = SPIN_SHARE * physenv.GetPerformanceSettings().MaxAngularVelocity
		CapRead = Now
	end

	return SpinCap
end

-- Making the prop spherical or editing a Primitive gives it a new physics object, which is picked up here
local function Rebind(self)
	local Entity = self.Entity
	local Phys   = IsValid(Entity) and ENTITY.GetPhysicsObject(Entity)

	if not Phys or not IsPhysObjValid(Phys) then return self.Phys, false, false end

	self.Phys       = Phys
	-- Its inertia, radius and what is locked to it are read again on its next step, which also turns off the
	-- drag a new physics object starts with
	self.InertiaAge = 0

	return Phys, true, PHYSOBJ.IsMotionEnabled(Phys)
end

--- @param Entity entity
--- @param Axis vector
--- @param Reference entity
--- @param Train table
--- Changes nothing on the prop, as a link is checked by building its drivetrain before the link is kept.
--- @return table? # nil without a physics object
function Wheel.New(Entity, Axis, Reference, Train)
	local Phys = Entity:GetPhysicsObject()

	if not IsPhysObjValid(Phys) then return end

	local Inertia = WheelProp.GetAxialInertia(Phys, Axis)
	local Body    = Drivetrain.Output.New(Inertia)

	return setmetatable({
		Entity      = Entity,
		Phys        = Phys,
		Axis        = Vector(Axis), -- Local to the prop, from the first link to reach it
		Reference   = Reference, -- Gearbox or engine whose ancestor the spin is measured against
		Radius      = WheelProp.GetRadius(Entity, Axis),
		Train       = Train,
		Body        = Body,
		SpinCap     = Drivetrain.Limits.SpinCap.New(Body), -- For the builder to add to the system
		Inertia     = Inertia,
		InertiaAge  = 0, -- Read again on the first step, which also finds what is locked to it
		Grip        = 0, -- Its surface's friction, read on its first step
		Welded      = false,
		Braked      = false,
		WheelLoad   = 0, -- N it bears, read once a step for its grip and its rolling resistance
		Spin        = 0, -- rad/s relative to the chassis, as last read
		AxisWorld   = false,
		Usable      = false,
		Held        = false,
		Pushed      = false,
		PushShare   = 1, -- Share of the asked push that physics was handed. Scales the chassis' reaction
		Brake       = false, -- Clutch from a block that never turns, from AttachBrake
		Group       = {}, -- Props locked to it, as { Entity, Phys, Inertia }
		GroupInertia = 0,
		Roles        = {}, -- Per link: whether its side was engaged, braked, both or neither last tick
	}, Wheel)
end

--- @param Clutch table # From a sink body to this wheel's body
function Wheel:AttachBrake(Clutch)
	self.Brake = Clutch
end

-- Every gearbox linked to the wheel may brake it, so each tick starts from none and the strongest wins
local function ReleaseBrake(self)
	local Brake = self.Brake

	if not Brake then return end

	Brake.Capacity    = 0
	Brake.Input.Omega = 0 -- The block never turns. Clears what rounding the solver left on it
end

--- @param Torque number # Nm at the wheel, already scaled by the mass ratio
function Wheel:ApplyBrake(Torque)
	local Brake = self.Brake

	if Brake and self.Usable and Torque > Brake.Capacity then Brake.Capacity = Torque end
end

--- The halfshaft and tire between a gearbox and its wheel give a little, which keeps tire stick-slip out of
--- the engine.
function Wheel:Couple(Clutch)
	local Clutches = self.SpinCap.Clutches

	Clutches[#Clutches + 1] = Clutch

	Clutch:SetCompliance(SHAFT_FREQUENCY, SHAFT_DAMPING)
end

--- Each link may sign the wheel's axis its own way. Its clutch counts the wheel's turning with this sign.
function Wheel:GetAxisSign(Axis)
	return VECTOR.Dot(Axis, self.Axis) < 0 and -1 or 1
end

-- Returns the spin about the drive axis relative to the chassis in rad/s, positive the way positive torque
-- turns it, then the most and least that spin may become. Also fills AxisWorld. Physics limits the prop's
-- total spin, so spin about other axes, as when the chassis turns, leaves less room about this one. The
-- entity's angles match its physics object's after every step and are far cheaper to read.
local function GetSpin(Entity, Phys, Axis, AxisWorld, ChassisSpin)
	VECTOR.Set(AxisWorld, Axis)
	VECTOR.Rotate(AxisWorld, ENTITY.GetAngles(Entity))

	local Angular = PHYSOBJ.GetAngleVelocity(Phys)
	local Own     = VECTOR.Dot(Angular, Axis)
	local Carried = ChassisSpin and VECTOR.Dot(ChassisSpin, AxisWorld) or 0
	local Cap     = GetSpinCap()
	local Room    = sqrt(max(Cap * Cap - (VECTOR.LengthSqr(Angular) - Own * Own), 0))

	return -rad(Own - Carried), rad(Room + Carried), -rad(Room - Carried)
end

-- Clamps the learned load to what the ground can do: no more than the tire's grip, and only against the way
-- it slips. A tire's contact springs back within a tick. Learned as a load, that would have the drivetrain
-- push the wheel along its slip, and two axles on one gearbox would lock against each other.
local function LimitLoad(self, Body, Spin, AxisWorld)
	local Most     = self.Grip * self.WheelLoad * self.Radius
	local Velocity = PHYSOBJ.GetVelocity(self.Phys)
	-- Ground speed along up cross axle, the way a positive spin rolls it, as rad/s at the tire
	local Ground   = (AxisWorld.x * Velocity.y - AxisWorld.y * Velocity.x) * INCH_TO_METER / self.Radius
	local Slip     = Spin - Ground
	local Lo, Hi   = -Most, Most

	if Slip > SLIP_BAND then Hi = 0 elseif Slip < -SLIP_BAND then Lo = 0 end

	Body.Load = Clamp(Body.Load, Lo, Hi)
end

function Wheel:PreStep(DeltaTime)
	local Entity = self.Entity
	local Phys   = self.Phys
	local Body   = self.Body

	-- A physics object rebuilt or removed errors here. Catching that is free, and checking it first would
	-- cost twice the read.
	local Live, Moving = pcall(IsMotionEnabled, Phys)

	if not Live then Phys, Live, Moving = Rebind(self) end

	local Brake = self.Brake

	self.Braked = Brake and Brake.Capacity > 0 or false -- Last tick's. Gearboxes set it after the wheel steps

	ReleaseBrake(self)

	local Free    = Live and Moving and IsValid(Entity) and not IsValid(ENTITY.GetParent(Entity))
	local Chassis = Free and ENTITY.GetAncestor(self.Reference)

	self.Usable = Free and Chassis ~= Entity -- A wheel that carries its own driver can't turn against it

	if not self.Usable then
		Body:Reset(Body.Omega) -- No prediction is made, so nothing is learned from the next reading

		return
	end

	-- PostStep reuses it, as the prop hasn't moved by then
	local AxisWorld = self.AxisWorld or Vector()
	local SpinCap   = self.SpinCap

	local Spin, Most, Least = GetSpin(Entity, Phys, self.Axis, AxisWorld, self.Train:GetChassisSpin(Chassis))

	self.Spin        = Spin
	self.AxisWorld   = AxisWorld
	self.Held        = ENTITY.IsPlayerHolding(Entity)
	SpinCap.MaxOmega = Most
	SpinCap.MinOmega = Least

	-- A player holding it sets its spin and overpowers the drivetrain, so it is solved as immovable and no
	-- load is learned
	if self.Held then
		Body.Inertia = IMMOVABLE
		Body:Reset(Spin)

		return
	end

	if self.InertiaAge <= 0 then
		self.Inertia    = WheelProp.GetAxialInertia(Phys, self.Axis)
		self.Radius     = WheelProp.GetRadius(Entity, self.Axis) -- Making it spherical after linking changes it too
		self.Grip       = WheelProp.GetGrip(Phys) -- The material tool changes it without notice
		self.Welded     = WheelProp.IsWelded(Entity)
		self.InertiaAge = INERTIA_TICKS

		-- Physics drag can zero a light prop's spin in one tick, and the load learned from that miss grows
		-- until it turns the engine backwards
		PHYSOBJ.EnableDrag(Phys, false)

		-- Constraints change rarely and without notice
		self.Group, self.GroupInertia = WheelGroup.Find(self, Entity, Phys, self.Axis, Chassis, self.Group)
	end

	self.InertiaAge = self.InertiaAge - 1
	self.WheelLoad  = Rolling.GetWheelLoad(Entity)
	Body.Inertia    = self.Inertia + self.GroupInertia

	Body:Observe(Spin, DeltaTime)

	-- Parked, the drivetrain only holds the wheel. Countering the ground's push ahead of time, as it does
	-- when driving, would rock the vehicle.
	if self.Train.Parked then
		Body.Load = 0

		return
	end

	-- The grip limit only fits a tire on the ground. A propeller or a welded prop has no such contact, and a
	-- track touches the ground through the road wheels locked to this wheel. A braked tire holding its
	-- vehicle on a slope is turned a little each tick by what it holds. That reads as slip but is the
	-- ground's real push.
	if self.WheelLoad > 0 and not self.Welded and not self.Group[1] and not self.Braked then
		LimitLoad(self, Body, Spin, AxisWorld)
	end
end

--- For a wheel asleep and out of every running engine's reach. Nothing is read: it is taken as still, and
--- nothing is learned from the next real reading. A clutch that engages this tick finds it at rest.
function Wheel:StepAsleep()
	local Body    = self.Body
	local SpinCap = self.SpinCap
	local Cap     = rad(GetSpinCap())

	ReleaseBrake(self)
	Body:Reset(0)

	Body.Inertia     = self.Inertia + self.GroupInertia
	SpinCap.MaxOmega = Cap
	SpinCap.MinOmega = -Cap
	self.Held        = false
end

-- 0 neither, 1 engaged, 2 braked, 3 both, from what the link's side is set to this tick
local function GetRole(Clutch, Brake)
	return (Clutch.Capacity > 0 and 1 or 0) + (Brake > 0 and 2 or 0)
end

--- The driver modifier and the vehicle's mass ratio scale its drive and its engine braking alike. A braked
--- wheel stays in gear. The brake is a torque, scaled by the mass ratio like the drive, so it stops the
--- vehicle as it would one of its full mass.
function Wheel:AdjustClutch(Clutch, Link, CrewMod, Brake)
	local MassRatio = self.Train.MassRatio

	if not self.Usable then Clutch.Capacity = 0 end

	-- When a side swaps between driving and braking, as brake steering does on every change of direction, the
	-- ground's push reverses. The learned load then points the wrong way, so it starts again from zero.
	local Roles = self.Roles

	local Role = GetRole(Clutch, Brake)
	local Last = Roles[Link]

	Roles[Link] = Role

	if Last and Last ~= Role then self.Body.Load = 0 end

	Clutch.Multiplier = Clutch.Multiplier * CrewMod * MassRatio

	self:AdjustBrake(Brake)
end

--- Applies its driver's brake. Also called for a driver that no longer drives, such as a wreck.
--- @param Brake number # Nm
function Wheel:AdjustBrake(Brake)
	if Brake > 0 then self:ApplyBrake(Brake * self.Train.MassRatio) end
end

--- Adds the reaction to a clutch's push on this wheel, about the wheel's world axis.
--- @param Clutch table
--- @param Sum vector # deg*kg*m^2/s
function Wheel:AddReaction(Clutch, Sum)
	if not self.Pushed then return end

	local Impulse = deg(Clutch.Gain * Clutch.Impulse) * self.PushShare

	if Impulse == 0 then return end

	local Axis = self.AxisWorld

	Sum.x = Sum.x + Axis.x * Impulse
	Sum.y = Sum.y + Axis.y * Impulse
	Sum.z = Sum.z + Axis.z * Impulse
end

--- At rest when asleep, where physics found it still, or when frozen or gone, where nothing can turn it.
function Wheel:IsResting()
	local Phys = self.Phys

	-- Asked of every wheel on every tick a vehicle stands switched off. As in PreStep, the error stands in for
	-- a validity check, which costs twice the read.
	local Live, Asleep = pcall(IsAsleep, Phys)

	if not Live then
		Phys, Live = Rebind(self)

		if not Live then return true end

		Asleep = IsAsleep(Phys)
	end

	return Asleep or not IsMotionEnabled(Phys)
end

function Wheel:Enroll(_, Wheels)
	Wheels[#Wheels + 1] = self
end

--- @return entity? # What its spin is measured against
function Wheel:GetChassis()
	local Reference = self.Reference

	return IsValid(Reference) and ENTITY.GetAncestor(Reference) or nil
end

-- Physics sleeps a body only together with everything constrained to it, so a wheel in the chassis'
-- contraption is still while the chassis sleeps. A wheel outside it may be spinning.
local function SleepsWith(self, Chassis)
	local Entity = self.Entity

	if not IsValid(Entity) or not IsValid(Chassis) then return false end

	local Contraption = ENTITY.CFW_GetContraption(Entity)

	return Contraption ~= nil and Contraption == ENTITY.CFW_GetContraption(Chassis)
end

function Wheel:CanGoQuiet(Reached, _, Chassis)
	if Reached[self.Body] then return false end
	if not self.AxisWorld then return end -- Must be read once first, so a clutch engaging later pushes it right

	return SleepsWith(self, Chassis)
end

--- A gearbox brakes its wheels as it steps, so it can't skip while one of them doesn't.
--- @param Quiet table # Adapters skipping this step
function Wheel:HoldsAwake(Quiet)
	return not Quiet[self]
end

function Wheel:HoldsSpeed()
	return true
end

function Wheel:PostStep(DeltaTime)
	local Body    = self.Body
	local Usable  = self.Usable and not self.Held
	local Rolled  = Usable and Rolling.GetImpulse(Body, self.Spin, self.WheelLoad, self.Radius, DeltaTime)
	local Impulse = Usable and Body.AppliedImpulse + Rolled or 0

	-- AddReaction reads this, so the chassis takes a reaction only when the wheel was pushed
	self.Pushed = Usable and abs(Impulse) >= MIN_PUSH * Body.Inertia

	if not self.Pushed then return end

	local AxisWorld = self.AxisWorld -- Gearboxes read the axis after this for their reaction
	local Turn      = -deg(Impulse)
	local Group     = self.Group

	if not Group[1] then
		local Applied = Clamp(Turn, -MAX_IMPULSE, MAX_IMPULSE)

		VECTOR.Set(Push, AxisWorld)
		VECTOR.Mul(Push, Applied)
		PHYSOBJ.ApplyTorqueCenter(self.Phys, Push)

		self.PushShare = Applied / Turn

		return
	end

	-- The wheel and the props locked to it share the push in proportion to their inertia
	local Share   = Turn / (self.Inertia + self.GroupInertia)
	local Applied = Clamp(Share * self.Inertia, -MAX_IMPULSE, MAX_IMPULSE)

	VECTOR.Set(Push, AxisWorld)
	VECTOR.Mul(Push, Applied)
	PHYSOBJ.ApplyTorqueCenter(self.Phys, Push)

	self.PushShare = WheelGroup.Push(self, Group, Share, AxisWorld, Applied) / Turn
end
