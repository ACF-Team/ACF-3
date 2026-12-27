AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF     = ACF
local Flight  = ACF.Flight
local Damage  = ACF.Damage
local Objects = Damage.Objects

local InchToMeter = 0.0254
local MassEvery   = 0.5 -- seconds between mass updates while it burns

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.rocket_engine)
end

function ENT:ACF_PostUpdateEntityData()
	local Specs = ACF.RocketSpecs(self:ACF_GetUserVar("Type"), self:ACF_GetUserVar("Thrust"), self:ACF_GetUserVar("BurnTime"))

	-- Thrust along Up, the exhaust comes out the bottom
	local Design = self:ACF_GetUserVar("Design")
	local Look   = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US

	-- Solid motors have the one nozzle at the end of the grain
	ACF.DressAircraftPart(self, ACF.AircraftModels.rocket_engine, Design, {
		motor = Specs.Type == "Liquid" and 1 or Specs.Type == "Hypergolic" and 2 or 0,
		bell  = Specs.Type ~= "Solid" and Look.Bell or 0,
	})

	self:SetSize(Vector(Specs.Diameter, Specs.Diameter, Specs.Length) / InchToMeter)

	self.Specs       = Specs
	self.Propellant  = Specs.Propellant -- a fresh one from the menu comes full
	self.Throttle    = 100
	self.Burning     = false
	self.NozzleKind  = self:ACF_GetUserVar("Nozzle")
	self.NozzleState = {}

	ACF.Contraption.SetMass(self, Specs.Dry + Specs.Propellant)

	self:SetNW2Float("ACF_RocketDiameter", Specs.Diameter / InchToMeter)
	self:SetNW2Float("ACF_RocketLength", Specs.Length / InchToMeter)
	self:SetNW2String("ACF_RocketType", Specs.Type)
end

ACF.AddInputAction("acf_rocket_engine", "Ignite", function(Entity, Value)
	local Specs = Entity.Specs
	if not Specs then return end

	if tobool(Value) then
		if Entity.Propellant > 0 then Entity.Burning = true end
	elseif Specs.Throttle then
		-- A solid grain can't be put out
		Entity.Burning = false
	end
end)

ACF.AddInputAction("acf_rocket_engine", "Throttle", function(Entity, Value)
	Entity.Throttle = math.Clamp(Value, 10, 100)
end)

ACF.AddInputAction("acf_rocket_engine", "NozzlePitch", function(Entity, Value)
	Entity.WantNozzlePitch = Value
end)

ACF.AddInputAction("acf_rocket_engine", "NozzleYaw", function(Entity, Value)
	Entity.WantNozzleYaw = Value
end)

local function HealthScale(SelfTbl)
	local EntACF = SelfTbl.ACF
	if not EntACF or not EntACF.MaxHealth or EntACF.MaxHealth <= 0 then return 1 end

	return math.max(EntACF.Health / EntACF.MaxHealth, 0)
end

--- Called by the flight core every tick before it pushes the aircraft. Forces in newtons, real values
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Specs   = SelfTbl.Specs
	if not Specs then return end

	local Now = CurTime()
	local Dt  = engine.TickInterval()
	local Thrust = 0

	if SelfTbl.Burning and SelfTbl.Propellant > 0 and not ACF.IsDestroyed(self, SelfTbl) then
		local Share = Specs.Throttle and SelfTbl.Throttle / 100 or 1

		Thrust = Specs.Force * Share * (0.5 + 0.5 * HealthScale(SelfTbl))

		-- Thrust is propellant flow times exhaust speed, Isp g0
		SelfTbl.Propellant = math.max(SelfTbl.Propellant - Thrust / (Specs.Isp * 9.81) * Dt, 0)

		if SelfTbl.Propellant <= 0 then SelfTbl.Burning = false end
	end

	SelfTbl.Thrust = Thrust

	if Thrust > 0 then
		local Up = self:GetUp()
		local Nx, Ny, Nz = ACF.StepNozzle(SelfTbl.NozzleKind, SelfTbl.NozzleState, SelfTbl.WantNozzlePitch, SelfTbl.WantNozzleYaw, Dt)
		local Dir = self:GetForward() * Nx - self:GetRight() * Ny + Up * Nz

		Flight.AddForceRaw(State.Base, Dir.x * Thrust, Dir.y * Thrust, Dir.z * Thrust, self:GetPos():Unpack())
	end

	-- It gets lighter as it burns
	if (SelfTbl.NextMass or 0) < Now and Thrust > 0 then
		SelfTbl.NextMass = Now + MassEvery
		ACF.Contraption.SetMass(self, Specs.Dry + SelfTbl.Propellant)
	end

	if (SelfTbl.NextOutput or 0) < Now then
		SelfTbl.NextOutput = Now + 0.15

		WireLib.TriggerOutput(self, "Thrust", math.Round(Thrust))
		WireLib.TriggerOutput(self, "Propellant", math.Round(SelfTbl.Propellant / Specs.Propellant * 100, 1))
		WireLib.TriggerOutput(self, "Burning", Thrust > 0 and 1 or 0)

		self:SetNW2Float("ACF_RocketThrust", Thrust / Specs.Force)
		self:SetNW2Float("ACF_RocketNozzlePitch", SelfTbl.NozzleState.NozzlePitch or 0)
		self:SetNW2Float("ACF_RocketNozzleYaw", SelfTbl.NozzleState.NozzleYaw or 0)

		if (SelfTbl.NextOverlay or 0) < Now then
			SelfTbl.NextOverlay = Now + 0.5
			self:UpdateOverlay()
		end
	end
end

-- Whatever propellant is left goes up with it, hypergolics hardest
function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo)

	if HitRes.Kill and not self.Exploding and (self.Propellant or 0) > 0 and self.Specs.Boom > 0 then
		self.Exploding = true

		local Pos    = self:GetPos()
		local Filler = math.min(self.Propellant * self.Specs.Boom, 2000)
		local Info   = Objects.DamageInfo(DmgInfo and DmgInfo.Attacker or self, DmgInfo and DmgInfo.Inflictor)

		self.Propellant = 0

		ACF.KillChildProps(self, Pos, Filler)
		Damage.createExplosion(Pos, Filler, Filler * 0.5, { self }, Info)
		Damage.explosionEffect(Pos, nil, Filler)
	end

	return HitRes
end

--- Newtons at full thrust and the world direction it pushes in, wherever the nozzle points now
function ENT:GetRatedThrust()
	local Nx, Ny, Nz = ACF.StepNozzle(self.NozzleKind, self.NozzleState, 0, 0, 0)

	return self.Specs.Force, self:GetForward() * Nx - self:GetRight() * Ny + self:GetUp() * Nz
end

--- What it weighs burnt out and full
function ENT:GetFuelMasses()
	return self.Specs.Dry, self.Specs.Dry + self.Specs.Propellant
end

function ENT:GetCost()
	return self.Specs and ACF.RocketCost(self.Specs) or 0
end

function ENT:ACF_UpdateOverlayState(State)
	local Specs = self.Specs
	if not Specs then return end

	State:AddKeyValue("Type", Specs.Type)
	State:AddNumber("Thrust", math.Round((self.Thrust or 0) / 1000, 1), " kN")
	State:AddNumber("Propellant", math.Round(self.Propellant or 0, 1), " kg")
	State:AddNumber("Mass", math.Round(Specs.Dry + (self.Propellant or 0)), " kg")
end
