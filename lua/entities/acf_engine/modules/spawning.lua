local BaseClass   = baseclass.Get("acf_base_scalable")
local ACF         = ACF
local Mobility    = ACF.Mobility
local Contraption = ACF.Contraption
local Fuel        = Mobility.Fuel
local TimerRemove = timer.Remove

do -- Spawn and Update functions
	local Classes = ACF.Classes

	-- kg*m^2 per unit of FlywheelMass, set so engines rev as fast as the legacy per-tick flywheel at 66.67 tick
	local FLYWHEEL_INERTIA = 0.45 * math.pi

	--- @param Engine table The stats of a sized engine instance
	local function UpdateEngine(Entity, Engine)
		local Layout = Classes.GetTypeByName(Engine.Layout)
		local Family = Classes.GetBaseClass(Layout)
		local Type   = Engine.EngineType
		local Mass   = Engine.Mass

		Entity.ACF = Entity.ACF or {}
		Entity.ACF.Model = Engine.Model

		Entity:SetScaledModel(Engine.Model)
		Entity:SetScale(Engine.Scale)

		Entity.Name             = Engine.Name
		Entity.ShortName        = Engine.Name
		Entity.EntType          = Family.Name
		Entity.ClassData        = Family
		Entity.DefaultSound     = Engine.Sound
		Entity.SoundPitch       = Engine.Pitch or 1
		Entity.SoundVolume      = Engine.SoundVolume or 1
		Entity.TorqueCurve      = Engine.TorqueCurve
		Entity.PeakTorque       = Engine.Torque
		Entity.PeakPower		= Engine.PeakPower
		Entity.PeakPowerRPM		= Engine.PeakPowerRPM
		Entity.EngineVolume     = Engine.Volume
		Entity.PeakTorqueHeld   = Engine.Torque
		Entity.IdleRPM          = Engine.RPM.Idle
		Entity.PeakMinRPM       = Engine.RPM.PeakMin
		Entity.PeakMaxRPM       = Engine.RPM.PeakMax
		Entity.LimitRPM         = Engine.RPM.Limit
		Entity.PeakTqRPM        = Engine.PeakTqRPM
		Entity.FlywheelMass     = Engine.FlywheelMass
		Entity.Inertia          = Engine.FlywheelMass * FLYWHEEL_INERTIA
		Entity.IsElectric       = Engine.IsElectric
		Entity.IsTrans          = Engine.IsTrans -- driveshaft outputs to the side
		Entity.FuelTypes        = Engine.Fuel
		Entity.FuelType         = next(Engine.Fuel)
		Entity.EngineType       = Classes.FullyQualifiedNameToUnqualifiedName(Engine.Type)
		Entity.Efficiency       = Type.Efficiency
		Entity.TorqueScale      = Type.TorqueScale
		Entity.HealthMult       = Type.HealthMult
		Entity.TypeData         = Type
		Entity.StartingLabel    = Type.StartingLabel
		Entity.MinThrottle      = Type.MinThrottle
		-- A motor swapped for an engine can't keep running backwards
		Entity.Throttle         = math.max(Entity.Throttle, Type.MinThrottle * 0.01)
		Entity.LossConstant, Entity.LossLinear, Entity.LossQuadratic = Type:GetLosses(Engine)
		Entity.HitBoxes         = ACF.GetHitboxes(Engine.Model, Engine.Scale)

		-- A model's own attachments don't scale with it
		local Attachment = Entity:GetAttachment(Entity:LookupAttachment("driveshaft"))
		local Driveshaft  = Entity:WorldToLocal(Attachment.Pos) * Engine.Scale

		Entity.Out              = ACF.LocalPlane(Driveshaft,
			Engine.IsTrans and Vector(0, 1, 0) or Vector(1, 0, 0))

		if Engine.IsTrans then
			Entity.Out = ACF.LocalPlane(vector_origin, Vector(0, 1, 0))
		end
		Entity.SoundPath        = Entity.SoundPath or Engine.Sound

		Entity:ACF_SetEntityName("ACF " .. Entity.Name)

		Entity.FuelUse = Type.CalculateFuelUsage(Entity) * Type:GetFuelScale(Entity)

		Type:InitState(Entity)

		ACF.Activate(Entity, true)

		Contraption.SetMass(Entity, Mass)
	end

	-- Spawn-only init (runs before Entity:Spawn(), so the model is ready for physics).
	function ENT:ACF_PreSpawn(_, _, _, ClientData)
		self.ACF               = {}
		self.Active            = false
		self.Firing            = false
		self.Cranking          = false
		self.StarterClock      = 0
		self.Brake             = 0 -- Nm on each wheel its crank turns
		self.DriverCrewMod     = ACF.CrewFallbackCoef
		self.MassRatio         = 1
		self.FuelUsage         = 0
		self.Throttle          = 0
		self.FlyRPM            = 0
		self.Torque            = 0 -- Read by its outputs while it is off and its drivetrain rests
		self.LastPitch         = 0
		self.LastVolume        = 0
		self.SoundLevel        = 0
		self.LastTorque        = 0
		self.LastFuelUsage     = 0
		self.LastPower         = 0
		self.LastRPM           = 0
		self.LastTotalMass     = 0
		self.LastPhysMass      = 0
		self.revLimiterEnabled = true

		-- ClientData isn't verified yet. The layout's unscaled model does for the pre-spawn physics, and
		-- PostUpdate sizes it.
		local Raw    = ClientData.Engine
		local Layout = Classes.GetSubtypeByName("ACF.Engines.BaseEngine", istable(Raw) and Raw.Type or Raw)
		local Entry  = Layout and Layout.Model or Classes.GetTypeByName("ACF.Engines.V8").Model

		Contraption.SetModel(self, Entry.Model)

		duplicator.ClearEntityModifier(self, "mass")
	end

	function ENT.ACF_CheckSpawnLimit(Player)
		return Player:CheckLimit("_acf_engine")
	end

	function ENT:ACF_PreUpdateEntityData()
		-- Don't reconfigure a running engine; shut it down first (no-op on a fresh spawn).
		if self.Active then self:Disable() end
	end

	function ENT:ACF_PostUpdateEntityData()
		local Engine = self:GetEngine()

		Engine:VerifyData()
		UpdateEngine(self, Engine:GetStats())

		-- A reconfigure can invalidate existing links (no-op on a fresh spawn).
		local Live = self.ACF_LiveData

		for _, Gearbox in ipairs(table.GetKeys(Live.Gearboxes)) do self:Unlink(Gearbox) self:Link(Gearbox) end
		for _, Other in ipairs(table.GetKeys(Live.Cranks)) do self:Unlink(Other) self:Link(Other) end
		for _, Wheel in ipairs(table.GetKeys(Live.Wheels)) do self:Unlink(Wheel) self:Link(Wheel) end
		-- Its fuel types may have changed
		for _, Tank in ipairs(table.GetKeys(Live.FuelTanks)) do self:Unlink(Tank) self:Link(Tank) end

		Fuel.Refresh(self)
		self:UpdateLinkHints()
	end

	function ENT:ACF_SetupWireIO(Inputs)
		-- Nil on the first call of a fresh spawn, which comes before its engine is set up
		local Type = self.TypeData

		if Type and Type.SetupInputs then Type.SetupInputs(self, Inputs) end
	end

	ACF.RegisterLinkSource("acf_engine", "FuelTanks", nil, true)
	ACF.RegisterLinkSource("acf_engine", "Gearboxes", nil, true)
	ACF.RegisterLinkSource("acf_engine", "Cranks", nil, true)
	ACF.RegisterLinkSource("acf_engine", "Wheels", nil, true)

end

function ENT:OnDuplicated(EntTable)
	local DupeInfo = EntTable.BuildDupeInfo

	self.ACF_SavedVersion = EntTable.ACF_Version -- Spawning stamps the entity with the current revision
	self.ACF_SavedParent  = DupeInfo and DupeInfo.DupeParentID -- A queued paste parents it only after its constraints

	BaseClass.OnDuplicated(self, EntTable)
end

function ENT:PostEntityPaste(Player, _, CreatedEntities)
	local Saved  = self.ACF_SavedVersion
	local Parent = self.ACF_SavedParent and CreatedEntities[self.ACF_SavedParent]

	self.ACF_SavedVersion = nil
	self.ACF_SavedParent  = nil

	Mobility.PasteNotice.Check(Player, Saved)

	if not Fuel.IsOldSave(Saved) then return end

	Fuel.LinkPasted(self, CreatedEntities, Parent)
end

function ENT:GetCost()
	local selftbl = self:GetTable()

	return ACF.GetEngineCost(selftbl.PeakPower, selftbl.EngineVolume)
end

-- Remove-only teardown. Captured by AutoRegisterV2 as OrigOnRemove; the generated OnRemove still runs
-- ACF_OnEntityLast + WireLib cleanup around this.
function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	local Class = self.ClassData

	if Class and Class.OnLast then
		Class.OnLast(self, Class)
	end

	self:DestroySound()

	-- Here rather than in the generic unlink after this, so its wheels no longer count it as driving them
	for _, Wheel in ipairs(table.GetKeys(self.ACF_LiveData.Wheels or {})) do
		self:Unlink(Wheel)

		ACF.ReleaseWheelTorqueAxis(Wheel)
	end

	TimerRemove("ACF Engine Clock " .. self:EntIndex())
end
