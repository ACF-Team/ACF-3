local BaseClass   = baseclass.Get("acf_base_simple")
local ACF         = ACF
local Mobility    = ACF.Mobility
local Contraption = ACF.Contraption
local Fuel        = Mobility.Fuel
local TimerRemove = timer.Remove

do -- Spawn and Update functions
	local Classes = ACF.Classes

	-- Engine/engine-type classes are identified by FQN; derive the legacy short id for display by
	-- stripping the namespace prefix (FQNs like "ACF.Engines.5.7-V8" contain dots, so a plain split
	-- on "." won't work).
	local function ShortName(Class, Prefix)
		local Name = Classes.GetTypeName(Class):gsub("^" .. Prefix, "")
		return Name
	end

	local function UpdateEngine(Entity, Engine)
		local EngineClass = Engine:GetType()
		local Group       = Classes.GetBaseClass(EngineClass)
		local Type        = Classes.GetSubtypeByName("ACF.EngineTypes.BaseEngineType", Engine.Type)
			or Classes.GetTypeByName("ACF.EngineTypes.GenericPetrol")
		local Mass        = Engine.Mass

		Entity.ACF = Entity.ACF or {}

		Contraption.SetModel(Entity, Engine.Model)

		Entity:PhysicsInit(SOLID_VPHYSICS)
		Entity:SetMoveType(MOVETYPE_VPHYSICS)

		Entity.Name             = Engine.Name
		Entity.ShortName        = ShortName(EngineClass, "ACF%.Engines%.")
		Entity.EntType          = Group and Group.Name or Engine.Name
		Entity.ClassData        = Group
		Entity.DefaultSound     = Engine.Sound
		Entity.SoundPitch       = Engine.Pitch or 1
		Entity.SoundVolume      = Engine.SoundVolume or 1
		Entity.TorqueCurve      = Engine.TorqueCurve
		Entity.PeakTorque       = Engine.Torque
		Entity.PeakPower		= Engine.PeakPower
		Entity.PeakPowerRPM		= Engine.PeakPowerRPM
		Entity.PeakTorqueHeld   = Engine.Torque
		Entity.IdleRPM          = Engine.RPM.Idle
		Entity.PeakMinRPM       = Engine.RPM.PeakMin
		Entity.PeakMaxRPM       = Engine.RPM.PeakMax
		Entity.LimitRPM         = Engine.RPM.Limit
		Entity.PeakTqRPM        = Engine.PeakTqRPM
		Entity.RevLimited       = false
		Entity.FlywheelOverride = Engine.RPM.Override
		Entity.FlywheelMass     = Engine.FlywheelMass
		Entity.Inertia          = Engine.FlywheelMass * math.pi ^ 2
		Entity.IsElectric       = Engine.IsElectric
		Entity.IsTrans          = Engine.IsTrans -- driveshaft outputs to the side
		Entity.FuelTypes        = Engine.Fuel or { ["ACF.FuelTypes.Petrol"] = true }
		Entity.FuelType         = next(Engine.Fuel)
		Entity.EngineType       = ShortName(Type, "ACF%.EngineTypes%.")
		Entity.Efficiency       = Type.Efficiency
		Entity.TorqueScale      = Type.TorqueScale
		Entity.HealthMult       = Type.HealthMult
		Entity.HitBoxes         = ACF.GetHitboxes(Engine.Model)
		Entity.Out              = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("driveshaft")).Pos), Engine.IsTrans and Vector(0, 1, 0) or Vector(1, 0, 0))

		if Engine.IsTrans then
			Entity.Out = ACF.LocalPlane(vector_origin, Vector(0, 1, 0))
		end
		Entity.IsSpecial        = Engine.IsSpecial
		Entity.CostMult         = Engine.CostMult or 1
		Entity.SoundPath        = Entity.SoundPath or Engine.Sound

		Entity:ACF_SetEntityName("ACF " .. Entity.Name)

		--calculate base fuel usage
		if Type.CalculateFuelUsage then
			Entity.FuelUse = Type.CalculateFuelUsage(Entity)
		else
			Entity.FuelUse = ACF.FuelRate * Entity.Efficiency * 3e-8
		end

		-- ACF.Activate(Entity, true) is invoked automatically by ACF_UpdateEntityData after this.
		Contraption.SetMass(Entity, Mass)
	end

	-- Spawn-only init (runs before Entity:Spawn(), so the model is ready for physics).
	function ENT:ACF_PreSpawn(_, _, _, ClientData)
		self.ACF               = {}
		self.Active            = false
		self.LastThink         = 0
		self.MassRatio         = 1
		self.FuelUsage         = 0
		self.Throttle          = 0
		self.FlyRPM            = 0
		self.LastPitch         = 0
		self.LastTorque        = 0
		self.LastFuelUsage     = 0
		self.LastPower         = 0
		self.LastRPM           = 0
		self.LastTotalMass     = 0
		self.LastPhysMass      = 0
		self.revLimiterEnabled = true

		-- ClientData isn't verified yet here; resolve defensively for the pre-spawn model. On dupes the
		-- Engine field arrives nested ({Type,Data}) and falls through to the default - PostUpdate fixes it.
		local Engine = Classes.GetSubtypeByName("ACF.Engines.BaseEngine", ClientData.Engine)
			or Classes.GetTypeByName("ACF.Engines.5.7-V8")

		Contraption.SetModel(self, Engine.Model)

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
		UpdateEngine(self, self:GetEngine())

		-- A reconfigure can invalidate existing links (no-op on a fresh spawn).
		if next(self:ACF_GetUserVar("Gearboxes")) then
			for Gearbox in pairs(self:ACF_GetUserVar("Gearboxes")) do
				self:Unlink(Gearbox)
				self:Link(Gearbox)
			end
		end

		local Live = self.ACF_LiveData

		-- Its fuel types may have changed
		for _, Tank in ipairs(table.GetKeys(Live.FuelTanks)) do self:Unlink(Tank) self:Link(Tank) end

		Fuel.Refresh(self)
		self:UpdateLinkHints()
	end

	ACF.RegisterLinkSource("acf_engine", "FuelTanks", nil, true)
	ACF.RegisterLinkSource("acf_engine", "Gearboxes", nil, true)

end

function ENT:OnDuplicated(EntTable)
	local DupeInfo = EntTable.BuildDupeInfo

	self.ACF_SavedVersion = EntTable.ACF_Version -- Spawning stamps the entity with the current revision
	self.ACF_SavedParent  = DupeInfo and DupeInfo.DupeParentID -- A queued paste parents it only after its constraints

	BaseClass.OnDuplicated(self, EntTable)
end

function ENT:PostEntityPaste(_, _, CreatedEntities)
	local Saved  = self.ACF_SavedVersion
	local Parent = self.ACF_SavedParent and CreatedEntities[self.ACF_SavedParent]

	self.ACF_SavedVersion = nil
	self.ACF_SavedParent  = nil

	if not Fuel.IsOldSave(Saved) then return end

	Fuel.LinkPasted(self, CreatedEntities, Parent)
end

function ENT:GetCost()
	local selftbl = self:GetTable()

	return 5 + selftbl.PeakPower / ACF.EngineKwPerPoint * (selftbl.CostMult or 1)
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

	TimerRemove("ACF Engine Clock " .. self:EntIndex())
end
