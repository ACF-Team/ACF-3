local ACF      = ACF
local Mobility = ACF.Mobility
local Notify   = ACF.Utilities.Notify

-- A changed gearbox may no longer be able to have all of its links, such as a differential that could only join another one
-- while it was locked. They are all made again, and the owner is told of those that can't be.

local function AddLinks(Links, Source, Targets)
	for _, Target in ipairs(Mobility.Drivetrain.SortEntities(table.GetKeys(Targets))) do
		local Link = Targets[Target]

		Links[#Links + 1] = { Source = Source, Target = Target, From = istable(Link) and Link:GetOrigin() or Source.Out and Source.Out.Pos or Vector() }
	end
end

--- @param Gearbox entity
--- @return table # Source, Target and where it leaves From (local) for each of its links, in the order to make them in
function Mobility.GetLinks(Gearbox)
	local Links       = {}
	local Own, Shared = {}, {}

	for Engine in pairs(Gearbox.Engines) do AddLinks(Links, Engine, { [Gearbox] = true }) end
	for Source in pairs(Gearbox.GearboxIn) do AddLinks(Links, Source, { [Gearbox] = Source:GetDrivenGearboxes()[Gearbox] }) end

	for Target, Link in pairs(Gearbox:GetDrivenGearboxes()) do
		local Group = (next(Target.Engines) or table.Count(Target.GearboxIn) > 1) and Shared or Own

		Group[Target] = Link
	end

	AddLinks(Links, Gearbox, Gearbox:GetDrivenWheels())
	AddLinks(Links, Gearbox, Own)
	AddLinks(Links, Gearbox, Shared) -- Last, so if one has to go it is what joins it to something else

	return Links
end

local function IsLinked(Link)
	return (Link.Source:GetDrivenGearboxes()[Link.Target] or Link.Source:GetDrivenWheels()[Link.Target]) ~= nil
end

--- Makes those that are gone again.
--- @param Links table # From GetLinks
--- @return table # Those that were refused, each with its Reason
function Mobility.RestoreLinks(Links)
	local Lost = {}

	for _, Link in ipairs(Links) do
		if IsValid(Link.Source) and IsValid(Link.Target) and not IsLinked(Link) then
			local Linked, Reason = Link.Source:Link(Link.Target)

			if not Linked then
				Link.Reason     = Reason
				Lost[#Lost + 1] = Link
			end
		end
	end

	return Lost
end

-- Waits a tick, as what updated it may put it back at once
local function Report(Lost)
	timer.Simple(0, function()
		for _, Link in ipairs(Lost) do
			local Source, Target = Link.Source, Link.Target

			if IsValid(Source) and IsValid(Target) and not IsLinked(Link) then
				Mobility.BrokenLinks.Add(Source, Target, "Refused after an update", Link.From, Target.In and Target.In.Pos or Vector())

				-- By hand, as a notice is as wide as its longest line
				Notify.EntityWarning(Target, "Link broken by an update", Link.Reason:gsub("%. ", ".\n"), ACF.Diagnostics.Get("link_broken").Ponder)
			end
		end
	end)
end

--- Makes every link of a gearbox again.
--- @param Gearbox entity
function Mobility.Relink(Gearbox)
	local Links = Mobility.GetLinks(Gearbox)

	for _, Link in ipairs(Links) do Link.Source:Unlink(Link.Target) end

	local Lost = Mobility.RestoreLinks(Links)

	if Lost[1] then Report(Lost) end
end
