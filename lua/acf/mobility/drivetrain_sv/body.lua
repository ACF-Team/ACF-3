jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Body       = Drivetrain.Body or {}

Drivetrain.Body = Body
Body.__index    = Body

-- Units throughout the drivetrain: rad/s, Nm (as players see it), kg*m^2, Nm*s.
-- A ratio below this is neutral. A zero ratio would otherwise lock the output like a brake.
Drivetrain.MinRatio         = 1e-9
Drivetrain.ImmovableInertia = 1e9 -- kg*m^2. A body this heavy is solved as not moving
Drivetrain.MaxPhysImpulse   = 500000 -- deg*kg*m^2/s. The most physics is handed about one axis in a tick

--- @param Inertia number
function Body.New(Inertia)
	return setmetatable({
		Inertia = Inertia,
		Omega   = 0,
		Sources = {},
	}, Body)
end

--- @param Source table
function Body:AddSource(Source)
	self.Sources[#self.Sources + 1] = Source
end

Body.Load      = 0     -- Nm. Only an output learns one
Body.Predicted = false -- Only an output is read back from physics

function Body:OnImpulse() end

--- Called when stepping resumes after steps were skipped at rest.
function Body:Wake() end

function Body:Integrate(DeltaTime)
	local Sources = self.Sources
	local Torque  = 0

	for I = 1, #Sources do
		-- Summed first, so every source sees the same start-of-tick speed
		Torque = Torque + Sources[I]:GetTorque(self.Omega)
	end

	self.Omega = self.Omega + Torque * DeltaTime / self.Inertia
end
