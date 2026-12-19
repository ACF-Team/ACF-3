jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

include("modules/spawning.lua")
include("modules/linking.lua")
include("modules/mass.lua")
include("modules/overlay.lua")
include("modules/sound.lua")

local ACF           = ACF
local Mobility      = ACF.Mobility
local Drivetrain    = Mobility.Drivetrain
local ENTITY        = FindMetaTable("Entity")
local IsEntityValid = ACF.Optimizations.IsEntityValid
local Damage        = ACF.Damage
local Utilities     = ACF.Utilities
local Clock         = Utilities.Clock
local Contraption   = ACF.Contraption
local Clamp         = math.Clamp
local Round         = math.Round
local TimerCreate   = timer.Create
local TimerRemove   = timer.Remove
local TickInterval  = engine.TickInterval

local MAX_BRAKE = 1e6 -- Nm on each wheel, as on a gearbox

-- Only called when the cached tank is unusable, so scanning the few linked tanks is fine
local function FindFuelTank(EngineTbl)
	local MinPriority = ACF.FuelPriorityMin
	local Best, BestPriority

	for Tank in pairs(EngineTbl.ACF_LiveData.FuelTanks) do
		local TankTbl  = ENTITY.GetTable(Tank)
		local Priority = TankTbl.FuelPriority

		if (not Best or Priority < BestPriority) and TankTbl.CanConsume(Tank, TankTbl) then
			Best, BestPriority = Tank, Priority

			if Priority <= MinPriority then break end
		end
	end

	return Best
end

local function SetActive(Entity, Value, EntTbl)
	EntTbl = EntTbl or Entity:GetTable()

	local ActBool = tobool(Value)

	if EntTbl.Active == ActBool then return end -- Already in the desired state
	if ActBool and EntTbl.Disabled then return end -- Can't activate a disabled engine

	if ActBool then -- Was off, turn on
		EntTbl.Active       = true
		EntTbl.Cranking     = true -- Its drivetrain turns it over until it fires
		EntTbl.StarterClock = 0

		Entity:CalcMassRatio()
		Mobility.Driver.Update(Entity, next(EntTbl.ACF_LiveData.Wheels))

		Entity:NextThink(Clock.CurTime + TickInterval())

		TimerCreate("ACF Engine Clock " .. Entity:EntIndex(), 3, 0, function()
			if not IsEntityValid(Entity) then return end

			Entity:CheckLinks()
			Mobility.Driver.Update(Entity, next(Entity.ACF_LiveData.Wheels))

			Contraption.UpdateMassRatio(Entity)
		end)
	else -- Was on, turn off
		EntTbl.Active   = false
		EntTbl.Firing   = false
		EntTbl.Cranking = false
		EntTbl.Torque   = 0

		TimerRemove("ACF Engine Clock " .. Entity:EntIndex())
	end

	Entity:OnRunStateChanged()
	Entity:UpdateOutputs(EntTbl)
end

function ENT:Enable()
	local Active

	if self.Inputs.Active.Path then
		Active = tobool(self.Inputs.Active.Value)
	else
		Active = true
	end

	SetActive(self, Active, self:GetTable())
	Drivetrain.Invalidate(self) -- Only working engines are part of a drivetrain

	self:UpdateOverlay()
	ACF.CheckLegal(self) -- MARCH: Check parent chain on enabled
end

function ENT:Disable()
	SetActive(self, false, self:GetTable()) -- Turn off the engine
	Drivetrain.Invalidate(self)

	self:UpdateOverlay()
end

--- Called when the engine starts or stops firing or cranking, or is switched on or off.
function ENT:OnRunStateChanged()
	local SelfTbl = self:GetTable()
	-- Held through the starter's later attempts, so the hint doesn't blink while it cranks
	local Stalled = SelfTbl.Active and not SelfTbl.Firing and (not SelfTbl.Cranking or SelfTbl.Stalled)
		and ACF.IsOperational(self, SelfTbl) or false -- A wrecked engine isn't stalled, its overlay says why

	SelfTbl.Stalled = Stalled

	ACF.Hints.Set(self, "engine_stalled", Stalled)

	self:UpdateOverlay(true) -- Past the overlay's cooldown, which would keep showing the state it just left
end

function ENT:UpdateOutputs(SelfTbl)
	SelfTbl = SelfTbl or self:GetTable()
	local FuelUsage = Round(SelfTbl.FuelUsage)
	local Torque    = SelfTbl.Torque
	local FlyRPM    = SelfTbl.FlyRPM
	local Power     = Round(Torque * FlyRPM / 9548.8)

	Torque = Round(Torque)
	FlyRPM = Round(FlyRPM)

	if SelfTbl.LastFuelUsage ~= FuelUsage then
		SelfTbl.LastFuelUsage = FuelUsage
		WireLib.TriggerOutput(self, "Fuel Use", FuelUsage)
	end
	if SelfTbl.LastTorque ~= Torque then
		SelfTbl.LastTorque = Torque
		WireLib.TriggerOutput(self, "Torque", Torque)
	end
	if SelfTbl.LastPower ~= Power then
		SelfTbl.LastPower = Power
		WireLib.TriggerOutput(self, "Power", Power)
	end
	if SelfTbl.LastRPM ~= FlyRPM then
		SelfTbl.LastRPM = FlyRPM
		WireLib.TriggerOutput(self, "RPM", FlyRPM)
	end
	if SelfTbl.LastFiring ~= SelfTbl.Firing then
		SelfTbl.LastFiring = SelfTbl.Firing
		WireLib.TriggerOutput(self, "Running", SelfTbl.Firing and 1 or 0)
	end
end

ACF.AddInputAction("acf_engine", "Throttle", function(Entity, Value)
	Entity.Throttle = Clamp(Value, Entity.MinThrottle, 100) * 0.01
end)

ACF.AddInputAction("acf_engine", "Regen", function(Entity, Value) -- Only on electric motors
	Entity.Regen = Clamp(Value, 0, 100) * 0.01
end)

ACF.AddInputAction("acf_engine", "Brake", function(Entity, Value)
	Entity.Brake = Clamp(Value, 0, MAX_BRAKE)
end)

ACF.AddInputAction("acf_engine", "Active", function(Entity, Value)
	SetActive(Entity, tobool(Value), Entity:GetTable())
end)

--This function needs to return HitRes
function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo)

	-- Adjusting performance based on damage
	local TorqueMult = Clamp(((1 - self.TorqueScale) / 0.5) * ((self.ACF.Health / self.ACF.MaxHealth) - 1) + 1, self.TorqueScale, 1)

	if ACF.IsDestroyed(self) then TorqueMult = 0 end -- Destroyed engines produce no power

	self.PeakTorque = self.PeakTorqueHeld * TorqueMult
	return HitRes
end

function ENT:ACF_OnRepaired()
	self.PeakTorque = self.PeakTorqueHeld
end

-- A battery is drawn in kWh, any other tank in litres of a fuel with a density
local function PerTankUnit(Rate, TankTbl)
	return TankTbl.IsElectric and Rate or Rate / TankTbl.FuelDensity
end

--- Fuel per second at a throttle and RPM. Throttle is what the engine type burns on: the governed throttle of
--- a piston engine, the gas generator of a turbine. Callers that already checked the tank this tick pass TankTbl.
function ENT:GetConsumption(Throttle, RPM, FuelTank, SelfTbl, TankTbl)
	SelfTbl = SelfTbl or ENTITY.GetTable(self)

	if not TankTbl then
		FuelTank = FuelTank or SelfTbl.FuelTank
		if not IsEntityValid(FuelTank) then return 0 end

		TankTbl = ENTITY.GetTable(FuelTank)
	end

	return PerTankUnit(SelfTbl.TypeData:GetFuelRate(SelfTbl, Throttle, RPM * ACF.RPMToRadS), TankTbl)
end

--- Fuel per second flat out at peak power, as the menu quotes it.
function ENT:GetPeakConsumption(FuelTank, SelfTbl)
	SelfTbl = SelfTbl or ENTITY.GetTable(self)
	FuelTank = FuelTank or SelfTbl.FuelTank
	if not IsEntityValid(FuelTank) then return 0 end

	return PerTankUnit(SelfTbl.TypeData:GetPeakFuelRate(SelfTbl), ENTITY.GetTable(FuelTank))
end

function ENT:Think()
	local SelfTbl = ENTITY.GetTable(self)

	if not ACF.IsOperational(self, SelfTbl) then
		-- Left out of its drivetrain, nothing turns it or updates its state any more
		local RunState = SelfTbl.Firing or SelfTbl.Cranking or SelfTbl.Stalled

		if SelfTbl.FlyRPM ~= 0 or RunState then
			SelfTbl.FlyRPM    = 0
			SelfTbl.Torque    = 0
			SelfTbl.FuelUsage = 0

			if RunState then
				SelfTbl.Firing       = false
				SelfTbl.Cranking     = false
				SelfTbl.StarterClock = 0 -- Once repaired, a switched on engine starts as a stalled one does

				SelfTbl.OnRunStateChanged(self)
			end

			SelfTbl.UpdateOutputs(self, SelfTbl)
		end

		if SelfTbl.Sound then SelfTbl.DestroySound(self) end

		-- Wrecked, it still brakes the wheels on its crank, and nothing else may be stepping them
		if SelfTbl.Brake > 0 and not SelfTbl.Disabled and next(SelfTbl.ACF_LiveData.Wheels) then
			Drivetrain.Run(self, SelfTbl)

			self:NextThink(CurTime() + TickInterval())

			return true
		end

		return
	end

	-- Switched off and unlinked, it spins down by its losses, and once stopped only switching it on can turn
	-- it again
	if not SelfTbl.Active and not SelfTbl.HasDrive(self, SelfTbl) then
		local Train = SelfTbl.ACF_Powertrain

		if not Train or Train.Resting then
			if SelfTbl.Sound then SelfTbl.DestroySound(self) end

			return
		end
	end

	Drivetrain.Run(self, SelfTbl)

	-- Its drivetrain can disable the engine, such as for legality
	if SelfTbl.Disabled then
		if SelfTbl.Sound then SelfTbl.DestroySound(self) end

		return
	end

	-- Every tick, as stalling, spooling and switching off fade it rather than cut it
	SelfTbl.UpdateSound(self, SelfTbl)

	SelfTbl.UpdateOutputs(self, SelfTbl)

	self:NextThink(CurTime() + TickInterval())

	return true
end

--- @return boolean # Whether the engine still runs
function ENT:ConsumeFuel(DeltaTime, SelfTbl)
	SelfTbl = SelfTbl or ENTITY.GetTable(self)

	local FuelTank = SelfTbl.FuelTank
	local TankTbl  = FuelTank and IsEntityValid(FuelTank) and ENTITY.GetTable(FuelTank)

	-- Re-searching in the same tick means a tank drained by another engine never stalls this one
	if not (TankTbl and TankTbl.CanConsume(FuelTank, TankTbl)) then
		FuelTank = FindFuelTank(SelfTbl)
		TankTbl  = FuelTank and ENTITY.GetTable(FuelTank)
		SelfTbl.FuelTank = FuelTank

		if FuelTank then SelfTbl.FuelType = TankTbl.FuelType end
	end

	SelfTbl.Discharged = false

	if FuelTank then
		local Throttle    = SelfTbl.FuelThrottle or 0
		local Consumption = SelfTbl.GetConsumption(self, Throttle, SelfTbl.FlyRPM, FuelTank, SelfTbl, TankTbl) * DeltaTime

		SelfTbl.FuelUsage = 60 * Consumption / DeltaTime
		TankTbl.Consume(FuelTank, Consumption, TankTbl)

		return true
	end

	if not ACF.RequireFuel then return true end -- Stay active if fuel consumption is disabled

	SelfTbl.FuelUsage = 0

	if SelfTbl.TypeData:RunDry(SelfTbl) then return true end

	SetActive(self, false, SelfTbl)

	return false
end
