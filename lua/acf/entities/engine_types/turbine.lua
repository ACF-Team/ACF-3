jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF         = ACF
local Classes     = ACF.Classes
Classes.DefineClass("ACF.EngineTypes.Turbine", "ACF.EngineTypes.BaseEngineType", function(CLASS, BASE)
	CLASS.Name        = "Generic Turbine"
	CLASS.ShortName   = "Gas Turbine"
	CLASS.Efficiency  = 0.375 -- previously 0.231
	CLASS.TorqueScale = 0.2
	CLASS.TorqueCurve = { 1, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1 }
	CLASS.HealthMult  = 0.125
	CLASS.Scaling     = "Power"
	CLASS.Fuel        = { ["ACF.FuelTypes.Petrol"] = true, ["ACF.FuelTypes.Diesel"] = true }

	CLASS.StartingLabel = "Spooling up"

	-- Sized by rated power in kW. Mass follows free-turbine turboshafts from the Allison 250 to the T64, with
	-- half again for the intake, exhaust and mounts of a vehicle install; a geared output adds the reduction
	-- gearbox and recuperator that bring the AGT1500 to a kilogram per kilowatt
	CLASS.MassLaw     = { 5.06, 0.567 }
	CLASS.FlywheelLaw = { 0.00148, 0.83 } -- The free power turbine's own rotor, light and fast
	CLASS.Limit       = 13000 -- rpm, the power turbine's governed maximum, which its rev limiter holds
	CLASS.Idle        = 1800
	CLASS.GearedMass  = 0.8 -- kg per kW
	CLASS.GearRatio   = 3.25 -- Of a geared output, 13000 rpm down to 4000

	local BEARINGS = 0.003 -- Of peak torque, so a switched off rotor comes to a stop
	-- Of peak torque at the limiter; rotor drag grows with the square of speed, so little of it is felt in
	-- gear
	local WINDAGE  = 0.02

	local function Ratio(Layout)
		return Layout.Geared and CLASS.GearRatio or 1
	end

	--- Torque is whatever the curve needs to peak at the rated power between idle and the limiter.
	function CLASS:GetTorque(Size, Layout)
		local Redline = self:GetRedline(Size, Layout)

		return self:GetTorqueForPower(Size, self:GetIdle(Redline, Layout), Redline)
	end

	function CLASS:GetMass(Size, Layout)
		return self.MassLaw[1] * Size ^ self.MassLaw[2] + (Layout.Geared and self.GearedMass * Size or 0)
	end

	function CLASS:GetRedline(_, Layout)
		return self.Limit / Ratio(Layout)
	end

	function CLASS:GetIdle(_, Layout)
		return self.Idle / Ratio(Layout)
	end

	function CLASS:GetFlywheel(Size, Layout)
		-- Seen through the reduction
		return self.FlywheelLaw[1] * Size ^ self.FlywheelLaw[2] * Ratio(Layout) ^ 2
	end

	function CLASS:GetLosses(Engine)
		return BEARINGS * Engine.Torque, 0, WINDAGE * Engine.Torque
	end

	if SERVER then -- MARK: Running
		-- A gas turbine with a free power turbine. Its gas generator runs at any output speed, so a load can
		-- hold the output still but never stall it.

		local Clamp = math.Clamp
		local max   = math.max
		local min   = math.min

		-- s from cold to idling. A real turbine takes tens of seconds, which would rule out restarting in a
		-- fight
		local SPOOL_UP   = 12
		local SPOOL_DOWN = 10 -- s its gas generator takes to run down once switched off
		local ACCEL_TIME = 2 -- s. Time constant of its gas generator following the throttle up
		-- s. The same going down. Fuel is cut at once but the gas generator still has to slow
		local DECEL_TIME = 1
		-- Throttle its idle fuel flow amounts to at the power turbine, so it creeps in gear without stalling
		local IDLE_FLOW  = 0.1
		-- Share of its rated fuel flow burned at idle, as an AGT1500's ~11 of ~110 gal/h
		local IDLE_FUEL  = 0.1
		local SETTLED    = 1e-3 -- Below which a gas generator with no fuel counts as stopped
		local RPM_PER_KW = 9548.8 -- Nm * rpm per kW

		CLASS.CanStall = false

		function CLASS:InitState(EntTbl)
			EntTbl.Spool        = EntTbl.Spool or 0
			EntTbl.GasGenerator = EntTbl.GasGenerator or 0
		end

		--- The gas generator follows the throttle with a lag. Switched back on before it has run down, it
		--- picks up from where it was.
		function CLASS:UpdateState(EntTbl, Omega, DeltaTime)
			local Active  = EntTbl.Active
			local Rate    = Active and DeltaTime / SPOOL_UP or -DeltaTime / SPOOL_DOWN
			local Spool   = Clamp(EntTbl.Spool + Rate, 0, 1)
			local Idle    = min(self:GetGovernor(EntTbl, Omega), IDLE_FLOW)
			local Command = Active and Spool * max(EntTbl.Throttle, Idle) or 0
			local GasGen  = EntTbl.GasGenerator
			local Time    = Command > GasGen and ACCEL_TIME or DECEL_TIME

			GasGen = GasGen + (Command - GasGen) * min(DeltaTime / Time, 1)

			if Command == 0 and GasGen < SETTLED then GasGen = 0 end

			EntTbl.Spool        = Spool
			EntTbl.GasGenerator = GasGen

			return Active and Spool == 1, Active and Spool < 1
		end

		function CLASS:GetThrottle(EntTbl)

			return EntTbl.GasGenerator
		end

		function CLASS:GetStarter()
			return 0
		end

		function CLASS:IsBurning(EntTbl)
			return EntTbl.Active
		end

		--- Fuel feeds the gas generator whatever the output turns at, so held still at full throttle it burns
		--- as much as flat out. At idle it burns IDLE_FUEL of that.
		--- @param EntTbl table
		--- @param GasGenerator number
		--- @return number # Fuel mass per second, before the fuel's density
		function CLASS:GetFuelRate(EntTbl, GasGenerator)
			local Share = IDLE_FUEL + (1 - IDLE_FUEL) * max(GasGenerator - IDLE_FLOW, 0) / (1 - IDLE_FLOW)

			return EntTbl.FuelUse * EntTbl.PeakPower * RPM_PER_KW * Share
		end

		--- Rated at full power already.
		function CLASS:GetFuelScale()
			return 1
		end

		function CLASS:GetPeakFuelRate(EntTbl)
			return self:GetFuelRate(EntTbl, 1)
		end

		--- Its sound follows the gas generator: rising as it spools up, falling as it runs down, and loudest
		--- at full throttle even with the output held still.
		--- @param EntTbl table
		--- @return number # rpm, the gas generator's speed mapped onto the output's idle-redline band
		--- @return number # Load
		--- @return number # Level
		function CLASS:GetSound(EntTbl)
			local Spool = EntTbl.Spool
			local Load  = max(EntTbl.GasGenerator - IDLE_FLOW, 0) / (1 - IDLE_FLOW)
			local Idle  = EntTbl.IdleRPM

			return Spool * (Idle + (EntTbl.LimitRPM - Idle) * Load), Load, Spool
		end

		function CLASS:IsResting(EntTbl, Omega)
			return EntTbl.Spool == 0 and EntTbl.GasGenerator == 0 and BASE.IsResting(self, EntTbl, Omega)
		end
	end
end)
