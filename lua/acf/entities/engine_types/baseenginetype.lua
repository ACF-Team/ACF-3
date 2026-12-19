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
end)
