local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local min, max = math.min, math.max
local Round    = math.Round
local Path     = {} -- What the walk in progress is on, so a loop of links ends

-- Widens Found to every engine that drives a gearbox, and to how fast its input turns for each of their turns
local function FindEngines(Gearbox, Low, Top, Found)
	if Path[Gearbox] then return end

	Path[Gearbox] = true

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) then
			Found.PeakMin = min(Found.PeakMin or math.huge, Engine.PeakMinRPM)
			Found.PeakMax = max(Found.PeakMax or 0, Engine.PeakMaxRPM)
			Found.Low     = min(Found.Low or math.huge, Low)
			Found.Top     = max(Found.Top or 0, Top)
		end
	end

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then
			FindEngines(Source, Low * Source:GetLowestRatio(), Top * Source:GetHighestRatio(), Found)
		end
	end

	Path[Gearbox] = nil
end

--- Whether the target of a CVT keeps its engines out of their powerband. The target is for its input, which gearboxes
--- before it make turn faster or slower than the engine.
--- @param Gearbox entity
--- @return table|nil # If it does: Low and High (rpm it keeps the engine at), PeakMin and PeakMax, Speedup (turns of its input for each of the engine)
function Estimates.GetWrongTarget(Gearbox)
	if not Gearbox.CVT or Gearbox.CVTRatio > 0 then return end -- A wired ratio ignores the target

	local Found = {}

	FindEngines(Gearbox, 1, 1, Found)

	if not Found.Top or Found.Top <= 0 then return end

	local Low, High = Gearbox.MinRPM / Found.Top, Gearbox.MaxRPM / Found.Low

	if High >= Found.PeakMin and Low <= Found.PeakMax then return end

	return {
		Low     = Round(Low),
		High    = Round(High),
		PeakMin = Found.PeakMin,
		PeakMax = Found.PeakMax,
		Speedup = Round(Found.Top, 2),
	}
end
