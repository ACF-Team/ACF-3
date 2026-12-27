AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

local InchToMeter = 0.0254
local SoundSpeed  = 340
local BuriedEvery = 2    -- seconds between looks at what's in front of the engine
local Relight     = 3    -- seconds before a flamed out engine can light again
local FaceSpeed   = 150  -- m/s the air goes into the engine face, sizes how big an intake it needs
local StallAngle  = math.rad(30) -- intake air at more than this off its face starts to lose recovery
local FlameAngle  = math.rad(60) -- and the engine flames out past this
local AfterBurn   = 1.55 -- thrust with the afterburner lit
local AfterFuel   = 2.8  -- fuel per thrust with it lit

local min, max, Clamp = math.min, math.max, math.Clamp

-- Turbines burn kerosene best but take diesel, the rest run on what they were built for
local TurbineFuels = { ["ACF.FuelTypes.JetFuel"] = 1, ["ACF.FuelTypes.Diesel"] = 0.97 }
local SimpleFuels  = { ["ACF.FuelTypes.JetFuel"] = 1, ["ACF.FuelTypes.Petrol"] = 1 }

-- How much an engine smokes. The J79 was known for it, so was the MiG-29's
local Smokes = { Early = 0.7, ColdWar = 0.8, Modern = 0.12 }
local Sooty  = { RU = 1.25, CN = 1.1 }

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.jet_axial)
end

function ENT:ACF_PostUpdateEntityData()
	local Specs = ACF.JetSpecs(self:ACF_GetUserVar("Type"), self:ACF_GetUserVar("Bypass"), self:ACF_GetUserVar("Thrust"),
		self:ACF_GetUserVar("Era"), self:ACF_GetUserVar("Afterburner"), self:ACF_GetUserVar("Compressor"))

	local D, L = Specs.Diameter / InchToMeter, Specs.Length / InchToMeter

	local Design = self:ACF_GetUserVar("Design")

	ACF.DressAircraftPart(self, ACF.GetJetModel(Specs), Design, ACF.GetJetGroups(Specs, self:ACF_GetUserVar("Era"), self:ACF_GetUserVar("Nozzle"), Design))

	-- Thrust along Up, the exhaust comes out the bottom
	self:SetSize(Vector(D, D, L))
	ACF.Contraption.SetMass(self, Specs.Mass)

	self.Specs      = Specs
	self.Fuels      = Specs.Turbine and TurbineFuels or SimpleFuels
	self.FuelTypes  = self.Fuels
	self.NeedArea   = Specs.Flow / (Flight and Flight.AirDensity or 1.225) / FaceSpeed -- m^2 of intake for full thrust
	self.Intakes    = self.Intakes or {}
	self.Spool      = self.Spool or 0
	self.Throttle   = self.Throttle or 0
	self.NozzleKind = self:ACF_GetUserVar("Nozzle")
	self.NozzleState = self.NozzleState or {}
	self.FrontFace  = L * 0.5

	self:SetNW2Float("ACF_JetDiameter", D)
	self:SetNW2Float("ACF_JetLength", L)
	self:SetNW2Bool("ACF_JetBurner", Specs.Afterburner)
	self:SetNW2String("ACF_JetType", Specs.Type)
	self:SetNW2String("ACF_JetNozzle", self.NozzleKind)
	self:SetNW2Float("ACF_JetSmoke", Specs.Turbine and (Smokes[self:ACF_GetUserVar("Era")] or 0) * (Sooty[self:ACF_GetUserVar("Design")] or 1) / (1 + Specs.Bypass) or 0)

	if not self.FrontTrace then
		local Jet = self

		self.FrontTrace = {
			mask = MASK_SOLID,
			output = {},
			filter = function(Ent) return Ent ~= Jet and not (Jet.FrontOwn and Jet.FrontOwn[Ent] == nil) end,
		}
	end
end

ACF.AddInputAction("acf_jet", "Active", function(Entity, Value)
	Entity.Active = tobool(Value)
end)

ACF.AddInputAction("acf_jet", "Throttle", function(Entity, Value)
	Entity.Throttle = Clamp(Value, 0, 100)
end)

ACF.AddInputAction("acf_jet", "Afterburner", function(Entity, Value)
	Entity.Burner = tobool(Value)
end)

ACF.AddInputAction("acf_jet", "NozzlePitch", function(Entity, Value)
	Entity.WantNozzlePitch = Value
end)

ACF.AddInputAction("acf_jet", "NozzleYaw", function(Entity, Value)
	Entity.WantNozzleYaw = Value
end)

local function HealthScale(SelfTbl)
	local EntACF = SelfTbl.ACF
	if not EntACF or not EntACF.MaxHealth or EntACF.MaxHealth <= 0 then return 1 end

	return max(EntACF.Health / EntACF.MaxHealth, 0)
end

--- Whether it runs on what's in a tank of this fuel type. It takes fuel from tanks on its parent, no links
function ENT:CanBurn(FuelType)
	return self.Fuels and self.Fuels[FuelType] or false
end

-- Whether its own aircraft covers the engine's face, then it breathes through its intakes. Open pods breathe through the front
function ENT:CheckBuried(SelfTbl)
	local Con = self:CFW_GetContraption()

	SelfTbl.FrontOwn = Con and Con.ents

	local Ray = SelfTbl.FrontTrace
	local Up  = self:GetUp()
	local Front = self:GetPos() + Up * SelfTbl.FrontFace
	local Reach = max(self:GetNW2Float("ACF_JetDiameter", 20) * 2, 24)

	Ray.start  = Front + Up * 0.5
	Ray.endpos = Front + Up * Reach

	local Trace = util.TraceLine(Ray)

	SelfTbl.Buried = Trace.Hit and IsValid(Trace.Entity) and SelfTbl.FrontOwn and SelfTbl.FrontOwn[Trace.Entity] or false
end

-- How much air it gets, 0 to 1: its own face or its intakes, less when they're small, far away, damaged or turned from the wind
local function Breathing(SelfTbl, Self, Air, Speed)
	local Area, Recovery = 0, 0

	if SelfTbl.Buried then
		for Intake in pairs(SelfTbl.Intakes) do
			if IsValid(Intake) and not ACF.IsDestroyed(Intake) then
				local Face  = Intake.IntakeArea or 0
				local Duct  = (Intake:GetPos() - Self:GetPos()):Length() / 100
				local Worn  = Intake.HealthShare and Intake:HealthShare() or 1
				local Angle = 0

				if Speed > 20 then Angle = math.acos(Clamp(Air:Dot(Intake:GetUp()), -1, 1)) end

				SelfTbl.WorstAngle = max(SelfTbl.WorstAngle or 0, Angle)

				Area = Area + Face
				Recovery = Recovery + Face * max(1 - 0.01 * Duct, 0.5) * (0.5 + 0.5 * Worn) * Clamp(1 - (Angle - StallAngle) / (FlameAngle - StallAngle), 0, 1)
			end
		end

		if Area <= 0 then return 0 end

		return min(Recovery / SelfTbl.NeedArea, Recovery / Area)
	end

	-- Its own face, like a pod or the end of a fuselage
	if Speed > 20 then
		local Angle = math.acos(Clamp(Air:Dot(Self:GetUp()), -1, 1))

		SelfTbl.WorstAngle = Angle

		return Clamp(1 - (Angle - StallAngle) / (FlameAngle - StallAngle), 0, 1)
	end

	return 1
end

--- Called by the flight core every tick before it pushes the aircraft. Forces in newtons, real values
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Specs   = SelfTbl.Specs
	if not Specs then return end

	local Now = CurTime()
	local Dt  = engine.TickInterval()
	local Phys = State.Phys
	local Pos  = self:GetPos()
	local Up   = self:GetUp()

	if (SelfTbl.NextBuried or 0) < Now then
		SelfTbl.NextBuried = Now + BuriedEvery
		self:CheckBuried(SelfTbl)
	end

	local Vel   = Phys:GetVelocityAtPoint(Pos) * InchToMeter
	local Speed = Vel:Length()
	local Air   = Speed > 0.1 and Vel / Speed or Up

	SelfTbl.WorstAngle = 0

	local Lit = SelfTbl.Active and not ACF.IsDestroyed(self, SelfTbl) and (SelfTbl.FlameoutUntil or 0) < Now

	-- Water in the face puts it out
	if Lit and Specs.Type ~= "Ramjet" and bit.band(util.PointContents(Pos + Up * SelfTbl.FrontFace), CONTENTS_WATER) ~= 0 then
		Lit, SelfTbl.FlameoutUntil = false, Now + Relight
	end

	local Tank = Lit and ACF.Mobility.Fuel.FindOnParent(self:GetParent(), SelfTbl.Fuels) or nil
	if not Tank and ACF.RequireFuel then Lit = false end

	local Air2 = Lit and Breathing(SelfTbl, self, Air, Speed) or 0

	if Lit and Air2 <= 0 then
		Lit, SelfTbl.FlameoutUntil = false, Now + Relight
	end

	-- Spools up slow and down a little quicker, a ramjet or pulsejet just lights
	local Want = Lit and max(SelfTbl.Throttle / 100, 0.05) or 0
	local Spool = SelfTbl.Spool
	local Rate = (Want > Spool and 1 or 2) / Specs.Spool

	Spool = Spool + Clamp(Want - Spool, -Rate * Dt, Rate * Dt)
	SelfTbl.Spool = Spool

	local Thrust = 0
	local Burner = Lit and Specs.Afterburner and SelfTbl.Burner and Spool > 0.95

	if Lit and Spool > 0 then
		local Lapse = ACF.JetLapse(Specs, Speed / SoundSpeed)
		local Share = Specs.Turbine and Spool * Spool or Spool
		local Fuel  = Tank and SelfTbl.Fuels[Tank.FuelType] or 1

		Thrust = Specs.Static * Share * Lapse * Air2 * HealthScale(SelfTbl) * Fuel * (Burner and AfterBurn or 1) * (State.AirDensity or Flight.AirDensity) / Flight.AirDensity

		-- Kerosene by mass, kg per N per hour
		local Burn = Thrust * Specs.Fuel * (Burner and AfterFuel or 1) * (1 + 0.3 * Speed / SoundSpeed) / 3600

		if Tank then
			local Liters = Burn * Dt / (Tank.FuelDensity or 0.8)

			Tank:Consume(Liters)
			SelfTbl.FuelUse = Liters / Dt * 60
		end
	else
		SelfTbl.FuelUse = 0
	end

	-- Air bled off to the puffers last tick doesn't come out the back
	local Bled = min(SelfTbl.BleedNext or 0, Thrust)

	SelfTbl.BleedNext, SelfTbl.Bled = 0, Bled
	Thrust = Thrust - Bled

	SelfTbl.Thrust   = Thrust
	SelfTbl.Lit      = Lit
	SelfTbl.Burning  = Burner

	if Thrust > 0 then
		local Nx, Ny, Nz = ACF.StepNozzle(SelfTbl.NozzleKind, SelfTbl.NozzleState, SelfTbl.WantNozzlePitch, SelfTbl.WantNozzleYaw, Dt)
		local Fwd, Left = self:GetForward(), -self:GetRight()
		local Dir = Fwd * Nx + Left * Ny + Up * Nz

		Flight.AddForceRaw(State.Base, Dir.x * Thrust, Dir.y * Thrust, Dir.z * Thrust, Pos:Unpack())
	end

	if (SelfTbl.NextOutput or 0) < Now then
		SelfTbl.NextOutput = Now + 0.15

		WireLib.TriggerOutput(self, "Thrust", math.Round(Thrust))
		WireLib.TriggerOutput(self, "Spool", math.Round(Spool * 100))
		WireLib.TriggerOutput(self, "Fuel Use", math.Round(SelfTbl.FuelUse or 0, 1))

		self:SetNW2Float("ACF_JetSpool", Spool)
		self:SetNW2Bool("ACF_JetLit", Lit)
		self:SetNW2Bool("ACF_JetBurning", Burner or false)
		self:SetNW2Float("ACF_JetNozzlePitch", SelfTbl.NozzleState.NozzlePitch or 0)
		self:SetNW2Float("ACF_JetNozzleYaw", SelfTbl.NozzleState.NozzleYaw or 0)

		if (SelfTbl.NextOverlay or 0) < Now then
			SelfTbl.NextOverlay = Now + 0.5
			self:UpdateOverlay()
		end
	end
end

--- Foreign object damage: part of what an intake takes goes into the engines behind it
function ENT:IngestDamage(Share)
	local EntACF = self.ACF
	if not EntACF or not EntACF.Health then return end

	EntACF.Health = max(EntACF.Health - Share, 0)

	if EntACF.Health <= 0 then self.FlameoutUntil = CurTime() + 1e6 end

	self:UpdateOverlay()
end

--- Newtons at full dry thrust and the world direction it pushes in, wherever the nozzle points now
function ENT:GetRatedThrust()
	local Nx, Ny, Nz = ACF.StepNozzle(self.NozzleKind, self.NozzleState, 0, 0, 0)

	return self.Specs.Static, self:GetForward() * Nx - self:GetRight() * Ny + self:GetUp() * Nz
end

function ENT:GetCost()
	return self.Specs and ACF.JetCost(self.Specs) or 0
end

function ENT:ACF_UpdateOverlayState(State)
	local Specs = self.Specs
	if not Specs then return end

	State:AddKeyValue("Type", ("%s, bypass %.1f%s"):format(Specs.Type, Specs.Bypass, Specs.Afterburner and ", afterburner" or ""))
	State:AddNumber("Static Thrust", math.Round(Specs.Static / 1000, 1), " kN")
	State:AddNumber("Thrust", math.Round((self.Thrust or 0) / 1000, 2), " kN")
	State:AddNumber("Spool", math.Round((self.Spool or 0) * 100), "%")
	State:AddNumber("Fuel Use", math.Round(self.FuelUse or 0, 1), " L/min")
	State:AddNumber("Mass", math.Round(Specs.Mass), " kg")

	if self.Buried and not next(self.Intakes or {}) then State:AddError("Covered over, link an intake") end
	if (self.FlameoutUntil or 0) > CurTime() then State:AddWarning("Flamed out") end
end
