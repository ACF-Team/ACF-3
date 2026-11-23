local ACF     = ACF
local Detours = ACF.Detours

-- Other addons can still change everything else, MaxVelocity always stays ours
local SetPerformanceSettings SetPerformanceSettings = Detours.New("physenv.SetPerformanceSettings", function(Settings)
	local Copy = {}

	if istable(Settings) then
		for K, V in pairs(Settings) do Copy[K] = V end
	end

	Copy.MaxVelocity = ACF.MaxVelocity

	return SetPerformanceSettings(Copy)
end)

local function ApplyMaxVelocity()
	SetPerformanceSettings({ MaxVelocity = ACF.MaxVelocity })
end

hook.Add("InitPostEntity", "ACF_Flight_MaxVelocity", ApplyMaxVelocity)

-- Global variable callback might run after this one
ACF.AddServerDataCallback("MaxVelocity", "Flight Max Velocity", function()
	timer.Simple(0, ApplyMaxVelocity)
end)

-- lua refresh
if IsValid(game.GetWorld()) then ApplyMaxVelocity() end
