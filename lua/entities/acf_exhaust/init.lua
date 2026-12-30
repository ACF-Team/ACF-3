AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Contraption = ACF.Contraption
local Damage      = ACF.Damage
local MaxDistance = ACF.MobilityLinkDistance * ACF.MobilityLinkDistance
local Class       = ACF.Classes.GetTypeByName("ACF.Components.Exhaust")
local White       = Color(235, 235, 235) -- Condensed fuel fog
local PuffMass    = 0.5 -- Kilograms of smoke filler each puff counts as, sizing its cloud like a shell's
local JetSpeed    = 400 -- Inches per second the exhaust leaves the outlet at, its puffs carry a share of it out
local MinInterval = 0.2 -- Seconds between puffs at the least, however fast the vehicle goes
local Refresh     = 3 -- Seconds between puffs of an exhaust that stays put, keeping its cloud topped up
local ThinkDelay  = 0.1
local IdleDelay   = 1
local Diesel      = "ACF.FuelTypes.Diesel" -- The only fuel that fogs in a hot exhaust, petrol would ignite
local Spacing     = ACF.GetSmokeCloudStats(PuffMass, "Exhaust") * 0.5 -- A puff per half a bloomed cloud radius travelled, so the puffs overlap into a solid trail

--===============================================================================================--
-- Local Funcs and Vars
--===============================================================================================--

local function SetSmoking(Entity, Smoking)
	if Entity.Smoking == Smoking then return end

	Entity.Smoking = Smoking
	WireLib.TriggerOutput(Entity, "Smoking", Smoking and 1 or 0)
	Entity:UpdateOverlay()
end

-- A running linked engine and the tank whose fuel the spray takes, the tank is optional while fuel isn't required
local function GetFuelSource(Entity)
	for Engine in pairs(Entity:ACF_GetUserVar("Engines")) do
		if not IsValid(Engine) or not Engine.Active then continue end

		local Tank = Engine.FuelTank

		if IsValid(Tank) then
			if Tank.FuelType ~= Diesel then continue end
			if Tank:CanConsume() then return Engine, Tank end
		end

		if not ACF.RequireFuel then return Engine end
	end
end

ACF.RegisterClassLink("acf_exhaust", "acf_engine", function(Exhaust, Engine)
	local Engines = Exhaust:ACF_GetUserVar("Engines")

	if Engines[Engine] then return false, "This exhaust is already linked to this engine." end
	if not Engine.FuelTypes[Diesel] then return false, "Only an engine that can burn diesel can feed an exhaust." end
	if Exhaust:GetPos():DistToSqr(Engine:GetPos()) > MaxDistance then return false, "This engine is too far away from this exhaust." end

	Engines[Engine] = true
	Exhaust:UpdateOverlay()

	return true, "Engine linked successfully!"
end)

ACF.RegisterClassUnlink("acf_exhaust", "acf_engine", function(Exhaust, Engine)
	local Engines = Exhaust:ACF_GetUserVar("Engines")

	if not Engines[Engine] then return false, "This exhaust is not linked to this engine." end

	Engines[Engine] = nil
	Exhaust:UpdateOverlay()

	return true, "Engine unlinked successfully!"
end)

-- Watched by the link system, which unlinks and warns the owner once out of range
ACF.RegisterClassLinkCheck("acf_exhaust", "acf_engine", function(Exhaust, Engine)
	if Exhaust:GetPos():DistToSqr(Engine:GetPos()) <= MaxDistance then return true end

	return false, "The engine is too far from this exhaust."
end)

ACF.AddInputAction("acf_exhaust", "ESS", function(Entity, Value)
	Entity.ESS = tobool(Value)

	if Entity.ESS then Entity:NextThink(CurTime()) end
end)

--===============================================================================================--
-- Spawning and Updating
--===============================================================================================--

do -- Spawning
	function ENT:ACF_PreSpawn()
		self.ACF = {}
		Contraption.SetModel(self, Class.Model)
	end

	function ENT:ACF_OnSpawn()
		self.ESS        = false
		self.Smoking    = false
		self.LastThink  = CurTime()
		self.LastPuff   = 0
		self.PuffPos    = Vector()
		self.LastOutlet = self:GetPos()
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		Contraption.SetModel(self, Class.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name      = "Exhaust"
		self.ShortName = "Exhaust"
		self.EntType   = "Exhaust"
		self.Outlet    = Vector(self:OBBMaxs().x, 0, 0) -- Smoke leaves the end of the model's long axis it faces along

		self:ACF_SetEntityName("ACF Exhaust")
		Contraption.SetMass(self, Class.Mass)
	end
end

--===============================================================================================--
-- Meta Funcs
--===============================================================================================--

function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	return Damage.doPropDamage(self, DmgResult, DmgInfo)
end

function ENT:GetCost()
	return Class.Cost
end

-- Puffs are fuel fog smoke clouds, one net message each, spaced Spacing apart along the vehicle's path
function ENT:Think()
	local Now    = CurTime()
	local Delta  = math.min(Now - self.LastThink, ThinkDelay * 2)
	local Outlet = self:LocalToWorld(self.Outlet)
	local Engine, Tank

	if self.ESS and ACF.IsOperational(self) then Engine, Tank = GetFuelSource(self) end

	SetSmoking(self, Engine ~= nil)

	if Engine then
		if Tank then Tank:Consume(Class.FuelRate * ACF.FuelRate * Delta / 60) end -- Read each time, the FuelFactor setting changes ACF.FuelRate

		local Since = Now - self.LastPuff

		if Since >= Refresh or Since >= MinInterval and Outlet:DistToSqr(self.PuffPos) >= Spacing * Spacing then
			local Velocity = (Outlet - self.LastOutlet) / math.max(Now - self.LastThink, 0.01) + self:GetForward() * JetSpeed

			ACF.CreateSmokeScreen(Outlet, PuffMass, 0, White, Velocity, nil, "Exhaust")
			self.LastPuff = Now
			self.PuffPos  = Outlet
		end
	end

	self.LastThink  = Now
	self.LastOutlet = Outlet
	self:NextThink(Now + (self.ESS and ThinkDelay or IdleDelay))

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	if self.Smoking then
		State:AddSuccess("Laying smoke")
	elseif self.ESS then
		State:AddWarning("Needs a running linked engine with diesel")
	end

	State:AddNumber("Engines", table.Count(self:ACF_GetUserVar("Engines")))
end
