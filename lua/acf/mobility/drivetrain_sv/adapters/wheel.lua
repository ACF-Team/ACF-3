jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Adapters   = Drivetrain.Adapters
local Rolling    = Drivetrain.Rolling
local Wheel      = Adapters.Wheel or {}

Adapters.Wheel = Wheel
Wheel.__index  = Wheel

local ENTITY          = FindMetaTable("Entity")
local PHYSOBJ         = FindMetaTable("PhysObj")
local VECTOR          = FindMetaTable("Vector")
local IsPhysObjValid  = ACF.Optimizations.IsPhysObjValid
local IsMotionEnabled = PHYSOBJ.IsMotionEnabled
local Clock           = ACF.Utilities.Clock
local Clamp           = math.Clamp
local rad             = math.rad
local deg             = math.deg
local max             = math.max
local min             = math.min
local abs             = math.abs
local sqrt            = math.sqrt
local huge            = math.huge

local MAX_IMPULSE     = Drivetrain.MaxPhysImpulse
local IMMOVABLE       = Drivetrain.ImmovableInertia
local MIN_INERTIA     = 1e-3   -- kg*m^2. Keeps a degenerate physics object solvable
-- Steps between inertia reads. A prop's mass rarely changes, and the learned load covers the gap
local INERTIA_TICKS   = 66
-- rad/s (4 Hz). Tire stick-slip is faster than this, so the engine doesn't follow it
local SHAFT_FREQUENCY = 2 * math.pi * 4
local SHAFT_DAMPING   = 1      -- Critical, so the shaft gives without ringing
-- rad/s. Any push wakes a prop, so a smaller change of speed is skipped and a parked vehicle can sleep
local MIN_PUSH        = 1e-3
local SPIN_SHARE      = 0.9    -- Share of physics' angular velocity limit a wheel is driven up to
local CAP_REFRESH     = 1      -- s between reads of the limit, which an addon may change at any time
-- rad/s. Slower than this a parked tire only jitters on its contact, and gets no rolling resistance
local ROLL_STILL      = 0.2
local ROLL_FULL       = 0.4    -- rad/s. Rolling resistance fades in from ROLL_STILL to here
local MAX_GRIP        = 1      -- Physics caps a contact's friction here, however grippy its two surfaces
-- rad/s of slip over the ground. Below it the ground may hold a tire either way, as static friction does
local SLIP_BAND       = 0.3
local INCH_TO_METER   = ACF.InchToMeter
-- deg. An AdvBallsocket with less range than this on every axis locks two props together
local LOCKED_RANGE    = 1
local MAX_GROUP       = 64     -- Most props locked to one wheel, in case a whole contraption is locked up
-- s a wheel's claim on a locked prop lasts unless renewed, which happens every INERTIA_TICKS
local CLAIM_LIFE      = 3
local EMPTY           = {}
-- Locked prop to the wheel adapter that pushes it, across all drivetrains
local OwnerOf         = setmetatable({}, { __mode = "kv" })
local ClaimedAt       = setmetatable({}, { __mode = "k" })
local Push            = Vector()
local SpinCap         = huge
local CapRead         = -huge
local Found           = {} -- Scratch for RefreshGroup
local Queue           = {}

local function GetAxialInertia(Phys, Axis)
	local Inertia = PHYSOBJ.GetInertia(Phys)

	return max(Inertia.x * Axis.x * Axis.x + Inertia.y * Axis.y * Axis.y + Inertia.z * Axis.z * Axis.z,
		MIN_INERTIA)
end

-- m. Half the widest span of the prop's bounding box across its axle
local function GetRadius(Entity, Axis)
	local Size = ENTITY.OBBMaxs(Entity) - ENTITY.OBBMins(Entity)
	local Span = max(Size.x * (1 - abs(Axis.x)), Size.y * (1 - abs(Axis.y)), Size.z * (1 - abs(Axis.z)))

	return 0.5 * Span * ACF.InchToMeter
end

-- deg/s. The most a wheel may spin about any axis. Read every CAP_REFRESH, as each read makes a new table
local function GetSpinCap()
	local Now = Clock.CurTime

	if Now - CapRead >= CAP_REFRESH or Now < CapRead then
		SpinCap = SPIN_SHARE * physenv.GetPerformanceSettings().MaxAngularVelocity
		CapRead = Now
	end

	return SpinCap
end

-- Friction of the wheel's own surface, as the ground's is not known
local function GetGrip(Phys)
	local Data = util.GetSurfaceData(util.GetSurfaceIndex(PHYSOBJ.GetMaterial(Phys)))

	return min(MAX_GRIP, Data and Data.friction or MAX_GRIP)
end

Wheel.GetGrip = GetGrip -- A vehicle's estimates read its tires the same way

-- A welded prop doesn't roll on the ground, so what holds it is not a tire's grip
local function IsWelded(Entity)
	for _, Constraint in pairs(Entity.Constraints or EMPTY) do
		if IsValid(Constraint) and Constraint.Type == "Weld" then return true end
	end

	return false
end

local function IsLocked(Constraint)
	return Constraint.Type == "AdvBallsocket"
		and abs((tonumber(Constraint.xmax) or 0) - (tonumber(Constraint.xmin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.ymax) or 0) - (tonumber(Constraint.ymin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.zmax) or 0) - (tonumber(Constraint.zmin) or 0)) < LOCKED_RANGE
end

-- Only one wheel pushes a locked prop, across all drivetrains. A claim lapses once its wheel's drivetrain is
-- rebuilt or it stops being renewed, so a removed or relinked wheel gives up its props.
local function ClaimedByOther(Prop, Wheel)
	local Owner = OwnerOf[Prop]

	return Owner ~= nil and Owner ~= Wheel and not Owner.Train.Stale
		and Clock.CurTime - ClaimedAt[Prop] < CLAIM_LIFE
end

-- Finds the unlinked props locked to the wheel through AdvBallsockets, directly or in a chain. They turn with
-- it as one body, as a track's road wheels do with its sprocket. Pushed alone, the wheel would leave them to
-- follow through the constraints a tick late, and a braked track would roll down a slope. Driven wheels have
-- their own adapter, and the chassis, parented props and ACF entities are left out.
local function RefreshGroup(self)
	local Reference = self.Reference
	local Chassis   = IsValid(Reference) and ENTITY.GetAncestor(Reference)
	local AxisWorld = PHYSOBJ.LocalToWorldVector(self.Phys, self.Axis)
	local Group     = {}
	local Sum       = 0
	local Head      = 1
	local Now       = Clock.CurTime

	for _, Member in ipairs(self.Group) do
		if OwnerOf[Member.Entity] == self then OwnerOf[Member.Entity] = nil end
	end

	for Key in pairs(Found) do Found[Key] = nil end
	for I = #Queue, 1, -1 do Queue[I] = nil end

	Found[self.Entity] = true
	Queue[1]           = self.Entity

	while Queue[Head] and #Group < MAX_GROUP do
		local Entity = Queue[Head]

		Head = Head + 1

		for _, Constraint in pairs(Entity.Constraints or EMPTY) do
			local Other = IsValid(Constraint) and IsLocked(Constraint)
				and (Constraint.Ent1 == Entity and Constraint.Ent2 or Constraint.Ent1)

			if Other and IsValid(Other) and not Found[Other] and not ClaimedByOther(Other, self)
				and Other ~= Chassis and not Other.IsACFEntity and not IsValid(ENTITY.GetParent(Other))
				and not next(Other.ACF_Gearboxes or EMPTY) and not next(Other.ACF_Engines or EMPTY) then
				local Phys = ENTITY.GetPhysicsObject(Other)

				Found[Other] = true

				if IsPhysObjValid(Phys) then
					local Inertia = GetAxialInertia(Phys, PHYSOBJ.WorldToLocalVector(Phys, AxisWorld))

					Queue[#Queue + 1] = Other
					Group[#Group + 1] = { Entity = Other, Phys = Phys, Inertia = Inertia }
					OwnerOf[Other]    = self
					ClaimedAt[Other]  = Now
					Sum               = Sum + Inertia
				end
			end
		end
	end

	self.Group        = Group
	self.GroupInertia = Sum
end

-- Making the prop spherical or editing a Primitive gives it a new physics object, which is picked up here
local function Rebind(self)
	local Entity = self.Entity
	local Phys   = IsValid(Entity) and ENTITY.GetPhysicsObject(Entity)

	if not Phys or not IsPhysObjValid(Phys) then return self.Phys, false, false end

	self.Phys       = Phys
	self.InertiaAge = 0 -- Its inertia, radius and what is locked to it are read again on its next step

	PHYSOBJ.EnableDrag(Phys, false) -- A new physics object starts with drag

	return Phys, true, PHYSOBJ.IsMotionEnabled(Phys)
end

--- @param Entity entity
--- @param Axis vector
--- @param Reference entity
--- @param Train table
--- @return table? # nil without a physics object
function Wheel.New(Entity, Axis, Reference, Train)
	local Phys = Entity:GetPhysicsObject()

	if not IsPhysObjValid(Phys) then return end

	-- Physics drag can zero a light prop's spin in one tick, and the load learned from that miss grows until
	-- it turns the engine backwards
	PHYSOBJ.EnableDrag(Phys, false)

	local Inertia = GetAxialInertia(Phys, Axis)
	local Body    = Drivetrain.Output.New(Inertia)

	return setmetatable({
		Entity      = Entity,
		Phys        = Phys,
		Axis        = Vector(Axis), -- Local to the prop, from the first link to reach it
		Reference   = Reference, -- Gearbox or engine whose ancestor the spin is measured against
		Radius      = GetRadius(Entity, Axis),
		Train       = Train,
		Body        = Body,
		SpinCap     = Drivetrain.Limits.SpinCap.New(Body), -- For the builder to add to the system
		Inertia     = Inertia,
		InertiaAge  = 0, -- Read again on the first step, which also finds what is locked to it
		Grip        = MAX_GRIP,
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
		self.Inertia    = GetAxialInertia(Phys, self.Axis)
		self.Radius     = GetRadius(Entity, self.Axis) -- Making it spherical after linking changes it too
		self.Grip       = GetGrip(Phys) -- The material tool changes it without notice
		self.Welded     = IsWelded(Entity)
		self.InertiaAge = INERTIA_TICKS

		RefreshGroup(self) -- Constraints change rarely and without notice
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
local function GetRole(Clutch, SourceTbl, Link)
	local Brake = Link.Side == 0 and SourceTbl.LBrake or SourceTbl.RBrake

	return (Clutch.Capacity > 0 and 1 or 0) + (Brake and Brake > 0 and not SourceTbl.Disabled and 2 or 0)
end

--- The driver modifier and the vehicle's mass ratio scale its drive and its engine braking alike. A braked
--- wheel stays in gear. The brake on the link's side is a torque, scaled by the mass ratio like the drive, so
--- it stops the vehicle as it would one of its full mass. A disabled gearbox brakes nothing.
function Wheel:AdjustClutch(Clutch, GearboxTbl, Link)
	local MassRatio = self.Train.MassRatio

	if not self.Usable then Clutch.Capacity = 0 end

	-- When a side swaps between driving and braking, as brake steering does on every change of direction, the
	-- ground's push reverses. The learned load then points the wrong way, so it starts again from zero.
	local Roles = self.Roles

	local Role = GetRole(Clutch, GearboxTbl, Link)
	local Last = Roles[Link]

	Roles[Link] = Role

	if Last and Last ~= Role then self.Body.Load = 0 end

	Clutch.Multiplier = Clutch.Multiplier * GearboxTbl.DriverCrewMod * MassRatio

	self:AdjustBrake(GearboxTbl, Link)
end

--- Applies the brake set on the link's side of its driver. Also called for one that no longer drives, such as
--- a wreck.
--- @param SourceTbl table # The gearbox's or engine's table
--- @param Link table
function Wheel:AdjustBrake(SourceTbl, Link)
	local Brake = Link.Side == 0 and SourceTbl.LBrake or SourceTbl.RBrake

	if Brake and Brake > 0 and not SourceTbl.Disabled then self:ApplyBrake(Brake * self.Train.MassRatio) end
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

	if not IsPhysObjValid(Phys) then Phys = Rebind(self) end

	return not IsValid(self.Entity) or not IsPhysObjValid(Phys) or PHYSOBJ.IsAsleep(Phys)
		or not PHYSOBJ.IsMotionEnabled(Phys)
end

function Wheel:Enroll(_, Wheels)
	Wheels[#Wheels + 1] = self
end

--- A gearbox brakes its wheels as it steps, so it can't skip while one of them doesn't.
--- @param Quiet table # Adapters skipping this step
function Wheel:HoldsAwake(Quiet)
	return not Quiet[self]
end

function Wheel:HoldsSpeed()
	return true
end

-- Rolling resistance is the ground's moment on a rolling tire or track, so it acts on the wheel alone and at
-- most stops it. A wheel slower than ROLL_STILL gets none, so a parked one can sleep.
-- It opposes the wheel's speed with the drivetrain's push in, but without what the learned load is predicted
-- to add: a braked wheel held on a slope is predicted to roll down, and resisting that would push it up the
-- slope. It never opposes more speed than was read, as a wheel fixed to its chassis never turns however hard
-- it is driven, and resisting that would spin the whole vehicle.
local function GetRollingImpulse(self, Body, DeltaTime)
	local Coefficient = ACF.RollingResistance

	if Coefficient <= 0 then return 0 end

	local Omega = Body.Omega - Body.Load * DeltaTime / Body.Inertia
	local Spin  = self.Spin

	if Omega * Spin <= 0 then return 0 end

	local Speed = min(abs(Omega), abs(Spin))

	if Speed <= ROLL_STILL then return 0 end

	local Fade    = min(1, (Speed - ROLL_STILL) / (ROLL_FULL - ROLL_STILL))
	local Most    = Coefficient * self.WheelLoad * self.Radius * DeltaTime * Fade
	local Impulse = min(Most, Body.Inertia * Speed)

	return Omega > 0 and -Impulse or Impulse
end

function Wheel:PostStep(DeltaTime)
	local Body    = self.Body
	local Usable  = self.Usable and not self.Held
	local Impulse = Usable and Body.AppliedImpulse + GetRollingImpulse(self, Body, DeltaTime) or 0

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

	-- Each locked prop takes a share of the push in proportion to its inertia, about the same axis, so they
	-- all change speed together
	local Share   = Turn / (self.Inertia + self.GroupInertia)
	local Applied = Clamp(Share * self.Inertia, -MAX_IMPULSE, MAX_IMPULSE)

	VECTOR.Set(Push, AxisWorld)
	VECTOR.Mul(Push, Applied)
	PHYSOBJ.ApplyTorqueCenter(self.Phys, Push)

	for I = 1, #Group do
		local Member = Group[I]

		-- A member another wheel claimed, or one removed since the last refresh, gets no push until the next
		if OwnerOf[Member.Entity] == self then
			local Part = Clamp(Share * Member.Inertia, -MAX_IMPULSE, MAX_IMPULSE)

			VECTOR.Set(Push, AxisWorld)
			VECTOR.Mul(Push, Part)

			if pcall(PHYSOBJ.ApplyTorqueCenter, Member.Phys, Push) then Applied = Applied + Part end
		end
	end

	self.PushShare = Applied / Turn
end
