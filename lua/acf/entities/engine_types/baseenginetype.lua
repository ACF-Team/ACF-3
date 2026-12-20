jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF         = ACF
local Classes     = ACF.Classes
Classes.DefineClass("ACF.EngineTypes.BaseEngineType", function(CLASS)
	CLASS.ShortName         = "Engine"
	CLASS.StartingLabel     = "Cranking"
	CLASS.MinThrottle       = 0
	CLASS.IsElectric        = false
	-- The engine field that sizes it; turbines and motors go by Power
	CLASS.Scaling           = "Displacement"
	CLASS.Fuel              = { ["ACF.FuelTypes.Petrol"] = true }
	CLASS.MaxRedline        = 12000

	-- Stats follow y = k * x^b fits to real engines, x in L. The redline goes by the volume of one cylinder,
	-- which sets the piston speed, so more cylinders at a size rev higher
	CLASS.TorqueLaw   = { 86.3, 1.018 } -- Nm
	CLASS.MassLaw     = { 102, 0.60 } -- kg
	CLASS.RedlineLaw  = { 5150, -0.558 } -- rpm
	CLASS.FlywheelLaw = { 0.0258, 1.51 } -- FlywheelMass, which the engine entity scales to its inertia
	CLASS.IdleShare   = 0.12 -- Of the redline

	-- Motored friction after Chen-Flynn, FMEP = A + B * p_max + C * Sf + D * Sf^2, with p_max the
	-- compression pressure
	CLASS.Rubbing     = 0.42 -- bar, A + B * p_max
	CLASS.Pumping     = 0 -- bar, against a closed throttle
	-- Mean piston speed at the limiter in m/s, about the same for engines of any size
	CLASS.PistonSpeed = 18
	CLASS.CycleRevs   = 2 -- Crank turns per cycle of the displacement

	local SPEED_LINEAR    = 0.05 -- bar*s/m, C
	local SPEED_QUADRATIC = 85e-5 -- bar*s^2/m^2, D
	local BAR             = 1e5

	local function Law(Pair, X)
		return Pair[1] * X ^ Pair[2]
	end

	-- Each stat gets (Size, Layout), the idle (Redline, Layout). The layout carries its options, such as a
	-- turbine's Geared, for the types that need them
	function CLASS:GetTorque(Size)
		return Law(self.TorqueLaw, Size)
	end

	function CLASS:GetMass(Size, Layout)
		return Law(self.MassLaw, Size) * (Layout.MassFactor or 1)
	end

	function CLASS:GetRedline(Size, Layout)
		return math.min(Law(self.RedlineLaw, Size / Layout.Cylinders), self.MaxRedline)
	end

	function CLASS:GetIdle(Redline)
		return Redline * self.IdleShare
	end

	function CLASS:GetFlywheel(Size)
		return Law(self.FlywheelLaw, Size)
	end

	--- Torque in Nm that makes its curve peak at a power between an idle and a limit.
	function CLASS:GetTorqueForPower(Power, Idle, Limit)
		local Probe = { Torque = 1, TorqueCurve = self.TorqueCurve, RPM = { Idle = Idle, Limit = Limit } }

		ACF.AddEnginePerformanceData(Probe)

		return Power / Probe.PeakPower
	end

	--- Friction torque in Nm: the constant part, and the parts linear and quadratic in speed at the limiter.
	--- @param Engine table The engine's stats
	--- @return number, number, number
	function CLASS:GetLosses(Engine)
		local PerBar     = BAR * (Engine.Displacement or 0) * 1e-3 / (2 * math.pi * self.CycleRevs)
		local SpeedAtMax = 0.5 * math.pi * self.PistonSpeed -- Sf = omega * stroke / 2 = pi / 2 * mean speed

		return (self.Rubbing + self.Pumping) * PerBar, SPEED_LINEAR * SpeedAtMax * PerBar,
			SPEED_QUADRATIC * SpeedAtMax * SpeedAtMax * PerBar
	end

	--- Fuel mass per second for each Nm * rpm of its work, before the losses GetFuelScale takes off.
	function CLASS.CalculateFuelUsage(Entity)
		return ACF.FuelRate * Entity.Efficiency * 3e-8
	end

	if SERVER then -- MARK: Running
		-- How a piston engine runs, which other engine types inherit and override. Its running state is kept
		-- on the engine's entity table, which its per-tick methods get, so it outlasts a drivetrain rebuild.

		local Remap = math.Remap
		local Clamp = math.Clamp
		local abs   = math.abs
		local max   = math.max
		local min   = math.min

		local REV_LIMIT     = 0.99 -- Share of the redline where the rev limiter cuts the throttle
		-- Share of the redline where, with the rev limiter off, its torque has fallen away to nothing
		local OVERREV       = 1.25
		-- The idle governor is fully open once the engine is this share of idle below idle
		local GOVERNOR_BAND = 0.2
		-- The idle governor may open to this many times the throttle the engine idles on unloaded. It holds
		-- idle against small loads but stalls in a high gear, as a real idle control does.
		local IDLE_RESERVE  = 2
		local STALL_SHARE   = 0.5  -- Share of idle below which it stops firing
		local CATCH_SHARE   = 0.6  -- Share of idle it must be turned at to fire, by its starter or its wheels
		local STARTER_SHARE = 0.3  -- Starter torque, as a share of peak torque
		local CRANK_TIME    = 2    -- s a starter cranks before giving up
		local RESTART_DELAY = 1    -- s a stalled engine waits before cranking again while still switched on
		local REST_OMEGA    = 0.1  -- rad/s below which a switched off engine counts as stopped
		local CRANK_LEVEL   = 0.6  -- Loudness of an engine being turned over by its starter, against one firing
		local RPM_TO_RADS   = ACF.RPMToRadS

		CLASS.CanStall = true -- So its shaft gets a launch clutch

		--- Gives an engine the fields this type keeps its running state in. Runs again on a reconfigure, so
		--- what the engine already has is kept.
		function CLASS:InitState() end

		--- Called when the engine's drivetrain is built.
		function CLASS:OnBuilt() end

		--- Firing, cranking or stalled, from the speed the shaft starts the tick at. A stalled engine left
		--- switched on cranks again by itself, and turning it past its catch speed, as rolling the vehicle in
		--- gear does, makes it fire without the starter.
		--- @return boolean # Firing
		--- @return boolean # Cranking
		function CLASS:UpdateState(EntTbl, Omega, DeltaTime)
			local Firing    = EntTbl.Firing
			local Cranking  = EntTbl.Cranking
			local IdleOmega = EntTbl.IdleRPM * RPM_TO_RADS

			if not EntTbl.Active then
				Firing   = false
				Cranking = false
			elseif Firing then
				if Omega < STALL_SHARE * IdleOmega then
					Firing = false

					EntTbl.StarterClock = 0
				end
			elseif Omega >= CATCH_SHARE * IdleOmega then
				Firing   = true
				Cranking = false
			else
				local Clock = EntTbl.StarterClock + DeltaTime

				if Clock >= (Cranking and CRANK_TIME or RESTART_DELAY) then
					Cranking = not Cranking
					Clock    = 0
				end

				EntTbl.StarterClock = Clock
			end

			return Firing, Cranking
		end

		--- Share of throttle the idle governor opens at this speed.
		function CLASS:GetGovernor(EntTbl, Omega)
			local IdleRPM = EntTbl.IdleRPM

			return Clamp((IdleRPM - Omega / RPM_TO_RADS) / (GOVERNOR_BAND * IdleRPM), 0, 1)
		end

		--- The idle governor's opening, capped at the engine's idle authority.
		function CLASS:GetIdleThrottle(EntTbl, Omega)
			local Governor = self:GetGovernor(EntTbl, Omega)

			if Governor == 0 then return 0 end -- At or above idle

			-- Not kept between ticks, as damage lowers the engine's torque without a rebuild
			return min(Governor, self:GetIdleAuthority(EntTbl))
		end

		--- The driver's throttle, opened by the idle governor and cut by the rev limiter.
		function CLASS:GetThrottle(EntTbl, Omega)
			if not EntTbl.Firing then return 0 end
			if EntTbl.revLimiterEnabled and Omega > REV_LIMIT * EntTbl.LimitRPM * RPM_TO_RADS then return 0 end

			return max(EntTbl.Throttle, self:GetIdleThrottle(EntTbl, Omega))
		end

		--- Share of its torque left past its redline, where Over is how far past as a share of it. None with
		--- the rev limiter. With it off the torque fades out by OVERREV instead: at full throttle its losses
		--- are already in the curve, so nothing else would stop it revving.
		function CLASS:GetOverrevShare(EntTbl, Over)
			if EntTbl.revLimiterEnabled then return 0 end

			return max(1 - Over / (OVERREV - 1), 0)
		end

		function CLASS:GetStarter(EntTbl)
			return EntTbl.Cranking and STARTER_SHARE * EntTbl.PeakTorqueHeld or 0
		end

		--- Torque its friction clutch holds against the block. Full throttle leaves none, as the torque
		--- curve is net of friction.
		function CLASS:GetHold(EntTbl, _, Throttle)
			return (1 - abs(Throttle)) * EntTbl.LossConstant
		end

		--- Whether it uses fuel this tick.
		function CLASS:IsBurning(EntTbl)
			return EntTbl.Firing
		end

		--- Torque on the shaft at a throttle and speed. Net of its losses, as the torque curve is.
		--- @param EntTbl table
		--- @param Throttle number
		--- @param Omega number
		--- @return number # Nm
		function CLASS:GetDrive(EntTbl, Throttle, Omega)
			local Limit = EntTbl.LimitRPM * RPM_TO_RADS
			local Over  = abs(Omega) / Limit - 1
			local Share = 1

			if Over >= 0 and Throttle * Omega >= 0 then Share = self:GetOverrevShare(EntTbl, Over) end

			if Throttle == 0 or Share == 0 then return 0 end

			local Position = Remap(abs(Omega), EntTbl.IdleRPM * RPM_TO_RADS, Limit, 0, 1)

			return Share * Throttle * EntTbl.PeakTorque * ACF.GetTorque(EntTbl.TorqueCurve, Position)
		end

		--- Its total losses at a speed, which is what turning it over with the throttle closed takes.
		--- @param EntTbl table
		--- @param Omega number
		--- @return number # Nm
		function CLASS:GetLossTorque(EntTbl, Omega)
			local Speed = abs(Omega) / (EntTbl.LimitRPM * RPM_TO_RADS)

			return EntTbl.LossConstant + EntTbl.LossLinear * Speed + EntTbl.LossQuadratic * Speed * Speed
		end

		--- What it puts on its shaft: its drive and its starter, less the losses that grow with speed. Those
		--- that don't are its friction clutch's to hold.
		--- @param EntTbl table
		--- @param Throttle number
		--- @param Omega number
		--- @return number # Nm on the shaft
		--- @return number # Nm of it that are its drive
		function CLASS:GetShaftTorque(EntTbl, Throttle, Omega)
			local Speed = Omega / (EntTbl.LimitRPM * RPM_TO_RADS)
			local Drive = self:GetDrive(EntTbl, Throttle, Omega)

			return Drive + self:GetStarter(EntTbl)
				- (1 - abs(Throttle)) * (EntTbl.LossLinear * Speed + EntTbl.LossQuadratic * Speed * abs(Speed)),
				Drive
		end

		--- The most throttle the idle governor may open: IDLE_RESERVE times what the engine idles on unloaded.
		--- @param EntTbl table
		--- @return number
		function CLASS:GetIdleAuthority(EntTbl)
			local Omega  = EntTbl.IdleRPM * RPM_TO_RADS
			local Drive  = self:GetDrive(EntTbl, 1, Omega)
			local Losses = self:GetLossTorque(EntTbl, Omega)

			if Drive + Losses <= 0 then return 1 end

			return min(1, IDLE_RESERVE * Losses / (Drive + Losses))
		end

		--- Fuel pays for the work combustion does: what reaches the shaft plus the losses on the way. That is
		--- linear in throttle, and an idling engine burns what its own friction takes.
		--- @param EntTbl table
		--- @param Throttle number # What GetThrottle gave
		--- @param Omega number
		--- @return number # Fuel mass per second, before the fuel's density
		function CLASS:GetFuelRate(EntTbl, Throttle, Omega)
			local Indicated = abs(self:GetDrive(EntTbl, Throttle, Omega))
				+ abs(Throttle) * self:GetLossTorque(EntTbl, Omega)

			return EntTbl.FuelUse * Indicated * abs(Omega) / RPM_TO_RADS
		end

		--- Its rated consumption is brake-specific at peak power, while fuel is charged on indicated work.
		--- This scales it back by the losses there.
		--- @param EntTbl table
		--- @return number
		function CLASS:GetFuelScale(EntTbl)
			local Omega = (EntTbl.PeakPowerRPM or EntTbl.LimitRPM) * RPM_TO_RADS
			local Drive = self:GetDrive(EntTbl, 1, Omega)

			if Drive <= 0 then return 1 end

			return Drive / (Drive + self:GetLossTorque(EntTbl, Omega))
		end

		--- What it burns flat out at peak power, as the menu quotes it.
		--- @param EntTbl table
		--- @return number # Fuel mass per second, before the fuel's density
		function CLASS:GetPeakFuelRate(EntTbl)
			return self:GetFuelRate(EntTbl, 1, (EntTbl.PeakPowerRPM or EntTbl.LimitRPM) * RPM_TO_RADS)
		end

		--- Called when no tank has anything left for it.
		--- @return boolean # Whether it stays switched on
		function CLASS:RunDry()
			return false
		end

		--- A piston engine is heard firing, quieter while its starter turns it over, and not at all when
		--- stalled.
		--- @param EntTbl table
		--- @return number # rpm its note follows
		--- @return number # Load, 0 to 1, what it adds to the loudness
		--- @return number # Level, 0 to 1, how loud it is overall
		function CLASS:GetSound(EntTbl)
			local Firing = EntTbl.Firing

			return abs(EntTbl.FlyRPM), Firing and abs(EntTbl.Throttle) or 0,
				Firing and 1 or EntTbl.Cranking and CRANK_LEVEL or 0
		end

		--- Called every tick, after its drivetrain has stepped.
		--- @param EntTbl table
		--- @param Omega number # Its shaft's speed after the step
		--- @param Drive number # Nm it drove with
		--- @param Held number # Nm*s its friction clutch held
		--- @param DeltaTime number
		function CLASS:PostStep() end

		--- Whether it is off and stopped, so nothing it reaches needs stepping for its sake.
		function CLASS:IsResting(EntTbl, Omega)
			return not EntTbl.Active and abs(Omega) < REST_OMEGA
		end
	end
end)
