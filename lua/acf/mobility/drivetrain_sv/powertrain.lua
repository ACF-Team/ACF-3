jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Powertrain = Drivetrain.Powertrain or {}

Drivetrain.Powertrain = Powertrain
Powertrain.__index    = Powertrain

local ENTITY         = FindMetaTable("Entity")
local PHYSOBJ        = FindMetaTable("PhysObj")
local VECTOR         = FindMetaTable("Vector")
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid
local Clock          = ACF.Utilities.Clock
local TickInterval   = engine.TickInterval
local TickCount      = engine.TickCount
local min            = math.min
local max            = math.max

local MAX_STEP       = 0.2 -- s. A longer hitch is stepped as this long
-- Floor on the share of its torque a wheel's clutch passes on. One that passes on none can't be solved
local MIN_MASS_RATIO = 1e-6
local huge           = math.huge

--- Adapters are stepped in order: engines, each gearbox's wheels and effectors, wheels an engine drives
--- directly, then the gearboxes, which need their wheels read before they set clutches.
--- @param Root entity # The engine or gearbox it was built from
--- @param System table
--- @param Adapters table # Filled once its adapters are made, as they need it first
--- @param Engines table # Entity tables of its working engines
--- @param Shafts table # Engine shaft bodies, whose speeds carry over between ticks
function Powertrain.New(Root, System, Adapters, Engines, Shafts)
	return setmetatable({
		Root        = Root,
		System      = System,
		Adapters    = Adapters,
		Engines     = Engines,
		Shafts      = Shafts,
		Quiet       = false, -- Which adapters may skip steps, from the first step on
		Stale       = false,
		Resting     = false,
		Parked      = false, -- Has engines, and every one is off and still. Updated every step
		Dropped     = false, -- Per driver with links its build left out: their targets, in build order
		MassRatio   = 1,
		Steps       = 0,
		SpinChassis = false,
		SpinStep    = -1,
		ChassisSpin = false,
		PhysChassis = false,
		ChassisPhys = false,
		PhysStep    = -1,
		LastStep     = false,
		LastTick     = false,
		-- Sum of the gearboxes' reactions on ReactionPhys this step
		Reaction     = Vector(),
		ReactionPhys = false,
	}, Powertrain)
end

-- A drivetrain with no engine only brakes, and uses its contraption's mass ratio. Without a contraption its
-- wheels move only themselves, so the ratio is 1.
local function GetLooseMassRatio(Root)
	if not IsValid(Root) or not ENTITY.CFW_GetContraption(Root) then return 1 end

	return ACF.Contraption.UpdateMassRatio(Root).ACF_MassRatio or 1
end

--- Adapters that skip this step: on a sleeping chassis, those no running engine reaches.
--- @return table? # Adapter to true, or nil when none can skip
function Powertrain:FindQuiet()
	local Quiet   = self.Quiet
	local Chassis = Quiet:GetChassis()
	local Phys    = Chassis and self:GetChassisPhys(Chassis)

	if not Phys or not PHYSOBJ.IsAsleep(Phys) then return end

	return Quiet:Find(Chassis)
end

--- A chassis' physics object, cached between steps as every fetch makes a new one. Validated once a step, as
--- that check costs more than most physics calls.
--- @return physobj? # nil without a valid one
function Powertrain:GetChassisPhys(Chassis)
	if self.PhysChassis == Chassis and self.PhysStep == self.Steps then return self.ChassisPhys or nil end

	local Phys = self.PhysChassis == Chassis and self.ChassisPhys or nil

	if not IsPhysObjValid(Phys) then
		Phys = ENTITY.GetPhysicsObject(Chassis)
		Phys = IsPhysObjValid(Phys) and Phys or false
	end

	self.PhysChassis = Chassis
	self.ChassisPhys = Phys
	self.PhysStep    = self.Steps

	return Phys or nil
end

--- World angular velocity of a chassis, read once per step however many outputs measure against it.
--- @return vector? # nil without a physics object
function Powertrain:GetChassisSpin(Chassis)
	if self.SpinChassis == Chassis and self.SpinStep == self.Steps then return self.ChassisSpin or nil end

	local Phys = self:GetChassisPhys(Chassis)

	local Spin = Phys and PHYSOBJ.GetAngleVelocity(Phys) or false

	-- The entity's angles match its physics object's, and are far cheaper to read
	if Spin then VECTOR.Rotate(Spin, ENTITY.GetAngles(Chassis)) end

	self.SpinChassis = Chassis
	self.SpinStep    = self.Steps
	self.ChassisSpin = Spin

	return Spin or nil
end

--- The chassis takes exactly the opposite of what a gearbox or engine puts into its wheels, so a vehicle can't
--- turn itself.
--- @param Entity entity # The gearbox or engine
--- @param Torque vector # deg*kg*m^2/s, world
function Powertrain:ReactOnChassis(Entity, Torque)
	if VECTOR.Length(Torque) == 0 then return end

	local Phys = self:GetChassisPhys(ENTITY.GetAncestor(Entity))

	if not Phys then return end

	-- Not capped here. Each wheel's push already is, and this mirrors what they were handed
	self:AddReaction(Phys, Torque)
end

--- Sums every gearbox's reaction on one chassis, to apply it in one physics call.
--- @param Phys physobj
--- @param Torque vector # deg*kg*m^2/s, world
function Powertrain:AddReaction(Phys, Torque)
	if self.ReactionPhys ~= Phys then self:ApplyReaction() end

	self.ReactionPhys = Phys

	VECTOR.Add(self.Reaction, Torque)
end

function Powertrain:ApplyReaction()
	local Phys = self.ReactionPhys

	if not Phys then return end

	local Reaction = self.Reaction

	self.ReactionPhys = false

	PHYSOBJ.ApplyTorqueCenter(Phys, Reaction)
	VECTOR.Zero(Reaction)
end

--- With every engine off and still and every wheel asleep, there is nothing to step until a wheel wakes.
function Powertrain:IsResting()
	local Adapters = self.Adapters

	for I = 1, #Adapters do
		if not Adapters[I]:IsResting() then return false end
	end

	return true
end

function Powertrain:Step(Now)
	local Tick      = TickCount()
	-- Ticks went by without a step. A drivetrain with no engine only steps while it brakes
	local Resumed   = self.LastTick and Tick - self.LastTick > 1
	local DeltaTime = self.LastStep and not Resumed and min(Now - self.LastStep, MAX_STEP) or TickInterval()
	local Engines   = self.Engines
	local Adapters  = self.Adapters
	local MassRatio = 0

	self.LastStep = Now
	self.LastTick = Tick

	if self:IsResting() then
		if not self.Resting then
			for I = 1, #Adapters do
				local Adapter = Adapters[I]

				Adapter:Rest()
			end

			self.Resting = true
		end

		return
	end

	-- Nothing was integrated over the gap, so this step is one tick long and no reading is compared with a
	-- prediction from before it
	if self.Resting or Resumed then
		local Bodies = self.System.Bodies

		for I = 1, #Bodies do Bodies[I]:Wake() end

		self.Resting = false
	end

	self.Steps = self.Steps + 1

	if Engines[1] then
		for I = 1, #Engines do MassRatio = MassRatio + Engines[I].MassRatio end

		self.MassRatio = max(MassRatio / #Engines, MIN_MASS_RATIO)
	else
		self.MassRatio = max(GetLooseMassRatio(self.Root), MIN_MASS_RATIO)
	end

	if not self.Quiet then self.Quiet = Drivetrain.Quiet.New(self.System, Adapters) end

	local Quiet = self:FindQuiet()

	self.Parked = self.Quiet:IsParked()

	for I = 1, #Adapters do
		local Adapter = Adapters[I]

		if Quiet and Quiet[Adapter] then Adapter:StepAsleep(DeltaTime) else Adapter:PreStep(DeltaTime) end
	end

	local Finite = self.System:Step(DeltaTime, self.Parked)
	local Shafts = self.Shafts

	for I = 1, #Shafts do
		local Omega = Shafts[I].Omega

		if Omega ~= Omega or Omega == huge or Omega == -huge then Finite = false end
	end

	-- A tick that went NaN or infinite reaches neither physics nor the entities. The rebuild starts from
	-- their last speeds.
	if not Finite then
		self.Stale = true

		return
	end

	for I = 1, #Adapters do
		local Adapter = Adapters[I]

		if not (Quiet and Quiet[Adapter] and Adapter.QuietPost) then Adapter:PostStep(DeltaTime) end
	end

	self:ApplyReaction()
end

--- Marks an entity's drivetrain for a rebuild. A build tags every engine and gearbox it reaches, so a change
--- on either end of a link rebuilds what spans it.
--- @param Entity entity
--- @param Other entity?
function Drivetrain.Invalidate(Entity, Other)
	local Train = Entity.ACF_Powertrain
	local Con   = Entity:CFW_GetContraption()

	if Train then Train.Stale = true end
	-- A link changes which wheels count as physical, so the mass ratio is recounted
	if Con then Con.ACF_MassTime = nil end
	if Other then Drivetrain.Invalidate(Other) end
end

--- Steps the drivetrain once a tick, however many engines call. A braking gearbox with no engine calls too.
--- @param Engine entity # Or a gearbox
--- @param EngineTbl table
function Drivetrain.Run(Engine, EngineTbl)
	local Current = EngineTbl.ACF_Powertrain

	if not Current or Current.Stale then Current = Drivetrain.Build(Engine) end

	local Now = Clock.CurTime

	if Current.LastStep == Now then return end

	Current:Step(Now)
end

-- Only working engines are built in, and damage changes that without changing a link
hook.Add("ACF_OnEntityDestroyed", "ACF Drivetrain", Drivetrain.Invalidate)
hook.Add("ACF_OnEntityRestored", "ACF Drivetrain", Drivetrain.Invalidate)
