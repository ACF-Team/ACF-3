jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF      = ACF
local Adapters = ACF.Mobility.Drivetrain.Adapters
local Base     = Adapters.Base or {}

Adapters.Base = Base
Base.__index  = Base

-- An adapter ties one entity to the bodies and clutches a drivetrain made for it. The drivetrain steps every
-- adapter each tick. A driver's links also end on one, which then shapes the clutch that reaches it.

do -- MARK: Stepped
	--- Sets its bodies and clutches up for the tick, before the system is solved.
	--- @param DeltaTime number
	function Base:PreStep() end

	--- In place of PreStep while it is quiet: on a sleeping chassis, with no running engine reaching it.
	--- @param DeltaTime number
	function Base:StepAsleep(DeltaTime)
		self:PreStep(DeltaTime)
	end

	--- Hands the solved tick on to its entity and to physics.
	--- @param DeltaTime number
	function Base:PostStep() end

	Base.QuietPost = false -- Whether PostStep is skipped too while it is quiet

	--- Adds itself to the lists the quiet check works from.
	--- @param Sources table # Those that can drive
	--- @param Wheels table # Wheels that may go quiet
	--- @param Boxes table # Gearboxes that may go quiet
	function Base:Enroll() end

	--- Whether it may skip its steps while the chassis sleeps.
	--- @param Reached table # Bodies a running engine reaches through engaged clutches
	--- @param Quiet table # Adapter to true, for those already found to skip
	--- @param Chassis entity
	--- @return boolean? # nil when it must step once more first
	function Base:CanGoQuiet()
		return false
	end

	--- Whether it needs no step until something wakes the drivetrain.
	function Base:IsResting()
		return true
	end

	--- Called once as the whole drivetrain comes to rest.
	function Base:Rest() end
end

do -- MARK: As an output
	--- Scales or caps a clutch driving it, which its driver set just before.
	--- @param Clutch table
	--- @param Link table
	--- @param CrewMod number # Its driver's crew modifier
	--- @param Brake number # Nm its driver brakes the link's side with, 0 while the driver is disabled
	function Base:AdjustClutch() end

	--- Adds what the chassis must take for the torque a clutch put into it.
	--- @param Clutch table
	--- @param Sum vector
	function Base:AddReaction() end

	--- Whether it turns the gearbox driving it at a speed of its own, which a ratio can follow.
	function Base:HoldsSpeed()
		return false
	end

	--- Whether a gearbox driving it must keep stepping for it.
	--- @param Quiet table # Adapter to true
	function Base:HoldsAwake()
		return false
	end
end
