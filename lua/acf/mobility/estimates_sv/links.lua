local ACF       = ACF
local Mobility  = ACF.Mobility
local Estimates = Mobility.Estimates

local min, max = math.min, math.max
local Path     = {} -- What the walk in progress is on, so a loop of links ends

-- Figures from the links as made: every engine at its peak, every gearbox in its lowest or its top gear,
-- each sharing its torque between what it drives as its class does.

--- @return number # Nm an engine at its peak puts into each gearbox or wheel it drives
function Estimates.GetEngineShare(Engine)
	local Count = table.Count(Engine:GetDrivenGearboxes()) + table.Count(Engine:GetDrivenWheels())

	return Count > 0 and Engine.PeakTorque / Count or 0
end

-- Nm a gearbox passes on in its lowest gear, its input capped at its rating
local function GetOutput(Gearbox, Known)
	local Output = Known[Gearbox]

	if Output then return Output end

	Known[Gearbox] = 0 -- A loop of links back to this gearbox adds nothing

	local Input = 0

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) then Input = Input + Estimates.GetEngineShare(Engine) end
	end

	for Source in pairs(Gearbox.GearboxIn) do
		local Link = IsValid(Source) and Source:GetDrivenGearboxes()[Gearbox]

		if Link then Input = Input + Estimates.GetLinkTorque(Source, Link, Known) end
	end

	Output = Mobility.Sizing.GetLowGearOutput(Gearbox, Input)

	Known[Gearbox] = Output

	return Output
end

--- @param Gearbox entity
--- @param Link table # From it to something it drives
--- @param Known table # Gearbox to its output, kept by the caller for one estimate
--- @return number # Nm that gets there in its lowest gear
function Estimates.GetLinkTorque(Gearbox, Link, Known)
	return GetOutput(Gearbox, Known) * Gearbox.ClassData:GetOutputShare(Gearbox, Link.Side)
end

--- Over the path that reduces most and the one that reduces least.
--- @return number? # Output turns per engine turn in the lowest gear, nil if no engine drives it
--- @return number? # The same in the top gear
--- @return number? # The highest redline of the engines driving it, rpm
function Estimates.GetGearing(Gearbox)
	if Path[Gearbox] then return end

	Path[Gearbox] = true

	local Low, Top, Redline

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) then Low, Top, Redline = 1, 1, max(Redline or 0, Engine.LimitRPM) end
	end

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then
			local SourceLow, SourceTop, SourceRedline = Estimates.GetGearing(Source)

			if SourceLow then
				Low     = min(Low or SourceLow, SourceLow)
				Top     = max(Top or SourceTop, SourceTop)
				Redline = max(Redline or SourceRedline, SourceRedline)
			end
		end
	end

	Path[Gearbox] = nil

	if not Low then return end

	return Low * Gearbox:GetLowestRatio(), Top * Gearbox:GetHighestRatio(), Redline
end

--- @param Entity entity # An engine or a gearbox
--- @return number # Share of the power entering it that reaches a wheel, over its best path to one
function Estimates.GetPathEfficiency(Entity)
	if Path[Entity] then return 0 end

	local Efficiency = Entity:GetRatedEfficiency()

	if next(Entity:GetDrivenWheels()) then return Efficiency end

	Path[Entity] = true

	local Best = 0

	for Gearbox in pairs(Entity:GetDrivenGearboxes()) do
		if IsValid(Gearbox) then Best = max(Best, Estimates.GetPathEfficiency(Gearbox)) end
	end

	Path[Entity] = nil

	return Best * Efficiency
end
