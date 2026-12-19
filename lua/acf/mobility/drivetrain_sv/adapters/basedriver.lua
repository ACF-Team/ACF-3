jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF      = ACF
local Adapters = ACF.Mobility.Drivetrain.Adapters
local Driver   = setmetatable(Adapters.BaseDriver or {}, { __index = Adapters.Base })

Adapters.BaseDriver = Driver
Driver.__index      = Driver

local VECTOR   = FindMetaTable("Vector")
local huge     = math.huge
local Reaction = Vector() -- Scratch, reused by each driver in turn

-- A driver turns its outputs through clutches of its own: a gearbox, or an engine's crank. Each clutch ends
-- on another adapter, its target.

--- @param Clutch table
--- @param Link table
--- @param Target table
--- @param Sign number? # Which way the target counts its turning, for a wheel whose axis the link flips
function Driver:AddLink(Clutch, Link, Target, Sign)
	local Links = self.Links

	Links[#Links + 1] = { Clutch = Clutch, Link = Link, Target = Target, Sign = Sign or 1, Capacity = huge }
end

--- A wheel it is linked to but can't turn, which it may still brake.
--- @param Target table
function Driver:AddBrake() end

--- @param Side number # 0 left, 1 right
--- @return table? # The body that side's outputs hang off, nil when it can turn nothing
function Driver:GetSideBody() end

--- Sets each link back to what its driver worked out and hands it to its target, which may scale it, as a
--- wheel does.
--- @param CrewMod number
--- @param Left number # Nm of brake on its left side
--- @param Right number
function Driver:AdjustLinks(CrewMod, Left, Right)
	for _, Record in ipairs(self.Links) do
		local Clutch = Record.Clutch
		local Link   = Record.Link

		Clutch.Multiplier = 1
		Clutch.Capacity   = Record.Capacity

		Record.Target:AdjustClutch(Clutch, Link, CrewMod, Link.Side == 0 and Left or Right)
	end
end

--- Puts what its targets took on the chassis its entity sits on.
function Driver:React()
	VECTOR.Zero(Reaction)

	for _, Record in ipairs(self.Links) do
		Record.Target:AddReaction(Record.Clutch, Reaction)
	end

	self.Train:ReactOnChassis(self.Entity, Reaction)
end
