jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local System     = Drivetrain.System or {}

Drivetrain.System = System
System.__index    = System

local huge = math.huge

--- One drivetrain's bodies, clutches and limits, solved together each tick.
function System.New()
	return setmetatable({
		Bodies   = {},
		Clutches = {},
		Limits   = {},
		Touching = {}, -- Per body, the clutches on it, from Finalize
	}, System)
end

function System:AddBody(Body)
	self.Bodies[#self.Bodies + 1] = Body

	return Body
end

function System:AddClutch(Clutch)
	self.Clutches[#self.Clutches + 1] = Clutch

	return Clutch
end

function System:AddLimit(Limit)
	self.Limits[#self.Limits + 1] = Limit

	return Limit
end

--- Called once everything is added, before the first step.
--- @return boolean # False when its clutches form no tree, which it can't be stepped as
function System:Finalize()
	self.Solver = Drivetrain.TreeSolver.New(self.Bodies, self.Clutches)

	if not self.Solver then return false end

	self.LoadShare = Drivetrain.LoadShare.New(self.Bodies, self.Clutches)

	local Touching = self.Touching

	for _, Clutch in ipairs(self.Clutches) do
		for Terminal = 1, Clutch.Terminals do
			local Body = Clutch:GetBody(Terminal)
			local List = Touching[Body] or {}

			List[#List + 1] = Clutch
			Touching[Body]  = List
		end
	end

	for _, Limit in ipairs(self.Limits) do
		Limit:Attach(self)
	end

	return true
end

local MAX_ORIENTS   = 3 -- Solves per tick, repeated only when a lossy clutch was solved the wrong way round
local MAX_RESTRICTS = 3 -- Rounds of limits per solve

--- @return boolean # Whether the solver found its impulses
function System:Solve(DeltaTime)
	local Clutches = self.Clutches
	local Limits   = self.Limits
	local Solver   = self.Solver

	for I = 1, #Clutches do Clutches[I]:Prepare(DeltaTime) end
	for I = 1, #Limits do Limits[I]:Prepare(DeltaTime) end

	Solver:Prepare()

	local Solved = Solver:Solve()

	-- Fixing clutches at a limit can shift torque onto others, as through a differential, so the limits are
	-- checked again
	for _ = 1, MAX_RESTRICTS do
		local Restricted = false

		for I = 1, #Limits do
			if Limits[I]:Restrict() then Restricted = true end
		end

		if not Restricted then break end

		Solved = Solver:Solve()
	end

	return Solved
end

--- @param DeltaTime number
--- @param Parked boolean? # No engine turns it, so it only holds its outputs
--- @return boolean # Whether it was solved and every impulse is finite
function System:Step(DeltaTime, Parked)
	local Bodies   = self.Bodies
	local Clutches = self.Clutches
	local Solved   = false
	local Sum      = 0

	-- Runs before Prepare clears which clutches held locked last tick
	self.LoadShare:Apply()

	for I = 1, #Bodies do Bodies[I]:Integrate(DeltaTime) end

	-- A lossy clutch's gain depends on which way power flows through it, known only once solved. One solved
	-- the wrong way round would add power, so the tick is solved again with it turned.
	for _ = 1, MAX_ORIENTS do
		Solved = self:Solve(DeltaTime)

		local Turned = false

		for I = 1, #Clutches do
			if Clutches[I]:Orient() then Turned = true end
		end

		if not Turned then break end
	end

	-- One NaN or infinite impulse makes the sum NaN or infinite
	for I = 1, #Clutches do
		local Clutch = Clutches[I]

		Sum = Sum + Clutch.Impulse

		Clutch:Commit()
	end

	for I = 1, #Clutches do Clutches[I]:Wind(DeltaTime) end

	if Parked then self.LoadShare:Settle() end

	return Solved and Sum == Sum and Sum ~= huge and Sum ~= -huge
end
