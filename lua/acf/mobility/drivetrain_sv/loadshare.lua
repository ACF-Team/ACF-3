jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local LoadShare  = Drivetrain.LoadShare or {}

Drivetrain.LoadShare = LoadShare
LoadShare.__index    = LoadShare

local max = math.max

local IMMOVABLE = Drivetrain.ImmovableInertia

--- Outputs locked together and held by the ground turn at one speed however torque is split between them, so
--- only the group's total load can be observed. A split in their learned loads is the drivetrain's own doing
--- and feeds back until axles fight each other or the vehicle steers. So each output gets the share of the
--- total that turns it in step with the rest. A real difference in grip shows as slip, which the windup of
--- its compliant clutch carries.
--- @param Bodies table
--- @param Clutches table
function LoadShare.New(Bodies, Clutches)
	local Index  = {}
	local Joins  = {}
	local Joined = {}

	for I, Body in ipairs(Bodies) do Index[Body] = I end

	-- The bodies each clutch joins, input first, indexed once. One touching a body not in Bodies is left out.
	for _, Clutch in ipairs(Clutches) do
		local Terms = {}

		for Terminal = 1, Clutch.Terminals do
			local I = Index[Clutch:GetBody(Terminal)]

			if not I then Terms = nil break end

			Terms[Terminal] = I
		end

		if Terms then
			Joins[#Joins + 1]   = Clutch
			Joined[#Joined + 1] = Terms
		end
	end

	return setmetatable({
		Bodies        = Bodies,
		Joins         = Joins,
		Joined        = Joined,
		Parent        = {},
		Ratio         = {}, -- Speed relative to the parent's
		Gain          = {}, -- Torque gain from the parent's frame
		RootOf        = {}, -- Per output this tick: its group's root, and its speed relative to it
		RatioOf       = {},
		Total         = {}, -- Per root, in its frame: load the outputs put on it
		Weight        = {}, -- Per root, in its frame: the outputs' inertia
		Members       = {},
		WoundRoot     = {}, -- Per clutch this tick: its output's root, or false when it carries no windup
		WoundTorque   = {}, -- and the torque its windup holds, in the root's frame
		Forward       = {}, -- Per root, in its frame: windup torque held one way, and the other
		Backward      = {},
	}, LoadShare)
end

-- Root of a body's locked group, with the body's speed and torque gain relative to it
local function Find(Parent, Ratio, Gain, I)
	local R, G = 1, 1

	while Parent[I] ~= I do
		R = R * Ratio[I]
		G = G * Gain[I]
		I = Parent[I]
	end

	return I, R, G
end

-- Joins B's group to A's, with Ratio and Gain as on a clutch from A to B. Returns whether they were apart
local function Join(Parent, Ratios, Gains, A, B, Ratio, Gain)
	local RootA, RatioA, GainA = Find(Parent, Ratios, Gains, A)
	local RootB, RatioB, GainB = Find(Parent, Ratios, Gains, B)

	if RootA == RootB then return false end

	Parent[RootB] = RootA
	Ratios[RootB] = Ratio * RatioA / RatioB
	Gains[RootB]  = Gain * GainA / GainB

	return true
end

-- Whether a clutch held locked last tick. Only valid before it is prepared for the next one.
local function HeldLocked(Clutch)
	return Clutch.MaxImpulse > 0 and not Clutch.Saturated and Clutch.Gain > 0
end

function LoadShare:Group()
	local Joins  = self.Joins
	local Joined = self.Joined
	local Parent = self.Parent
	local Ratio  = self.Ratio
	local Gain   = self.Gain

	for I = 1, #self.Bodies do
		Parent[I] = I
		Ratio[I]  = 1
		Gain[I]   = 1
	end

	-- A differential joins both sides to its carrier even when they turn apart. Its locker splits torque
	-- between them by its own slip, which loads learned per side would fight.
	for I = 1, #Joins do
		local Clutch = Joins[I]

		if HeldLocked(Clutch) then
			local Terms = Joined[I]

			for Terminal = 2, #Terms do
				Join(Parent, Ratio, Gain, Terms[1], Terms[Terminal], Clutch.Ratio, Clutch.Gain)
			end
		end
	end
end

function LoadShare:Apply()
	local Bodies  = self.Bodies
	local Parent  = self.Parent
	local Ratio   = self.Ratio
	local Gain    = self.Gain
	local RootOf  = self.RootOf
	local RatioOf = self.RatioOf
	local Total   = self.Total
	local Weight  = self.Weight
	local Members = self.Members
	local Count   = #Bodies
	local Learned = 0

	-- Only outputs that made a prediction have a learned load to share
	for I = 1, Count do
		if Bodies[I].Predicted then Learned = Learned + 1 end
	end

	if Learned < 2 then return end

	self:Group()

	for I = 1, Count do
		Total[I]   = 0
		Weight[I]  = 0
		Members[I] = 0
	end

	for I = 1, Count do
		local Body = Bodies[I]

		if Body.Predicted then
			local Root, R, G = Find(Parent, Ratio, Gain, I)

			RootOf[I], RatioOf[I] = Root, R

			Total[Root]   = Total[Root] + Body.Load * R / G
			Weight[Root]  = Weight[Root] + Body.Inertia * R * R / G
			Members[Root] = Members[Root] + 1
		end
	end

	-- A load in proportion to its inertia and speed ratio turns each output in step with the rest, so the
	-- loads move no torque between them. They still sum to the group's total.
	for I = 1, Count do
		local Body = Bodies[I]

		if Body.Predicted then
			local Root = RootOf[I]

			if Members[Root] > 1 and Weight[Root] > 0 then
				Body.Load = Total[Root] * Body.Inertia * RatioOf[I] / Weight[Root]
			end
		end
	end
end

-- A compliant clutch that held locked on an output that can turn carries torque in its windup
local function IsWound(Clutch)
	return Clutch.Frequency > 0 and HeldLocked(Clutch) and Clutch.Output.Inertia < IMMOVABLE
end

--- For a parked drivetrain. Clutches in a locked group can be wound up against each other, as the two sides
--- of a locked axle are through the ground. That torque would push the wheels every tick and keep the vehicle
--- awake, so opposing windup within a group is cancelled. Windup in the same direction is each wheel holding
--- the vehicle by its own grip, and stays where it is.
function LoadShare:Settle()
	local Joins    = self.Joins
	local Joined   = self.Joined
	local Parent   = self.Parent
	local Ratio    = self.Ratio
	local Gain     = self.Gain
	local RootOf   = self.WoundRoot
	local TorqueOf = self.WoundTorque
	local Forward  = self.Forward
	local Backward = self.Backward

	self:Group()

	for I = 1, #self.Bodies do
		Forward[I]  = 0
		Backward[I] = 0
	end

	-- Spring rate scales with output inertia, so windup times inertia stands for the torque held
	for I = 1, #Joins do
		local Clutch = Joins[I]

		RootOf[I] = false

		if IsWound(Clutch) then
			local Root, R, G = Find(Parent, Ratio, Gain, Joined[I][2])
			local Torque     = Clutch.Output.Inertia * Clutch.Windup * R / G

			RootOf[I], TorqueOf[I] = Root, Torque

			if Torque > 0 then
				Forward[Root] = Forward[Root] + Torque
			else
				Backward[Root] = Backward[Root] - Torque
			end
		end
	end

	-- The smaller direction cancels as much of the larger, leaving the group's net torque unchanged
	for I = 1, #Joins do
		local Root = RootOf[I]

		if Root then
			local With, Against = Forward[Root], Backward[Root]

			if TorqueOf[I] <= 0 then With, Against = Against, With end

			if With > 0 and Against > 0 then
				Joins[I].Windup = Joins[I].Windup * max(With - Against, 0) / With
			end
		end
	end
end
