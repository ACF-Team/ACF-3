local ACF = ACF

local function GetSetting(Name)
	if Name == "snap_enabled" then
		local Visualizer = ACF.Mobility.Visualizer

		if Visualizer and Visualizer.IsLooking() then return 0 end
	elseif Name == "snap_allentities" then
		local Entity = LocalPlayer():GetEyeTrace().Entity

		if IsValid(Entity) and Entity.IsACFBaseplate then return 1 end
	end

	local ConVar = GetConVar(Name)

	return ConVar and ConVar:GetFloat() or 0
end

local function Attach()
	local Paint = (hook.GetTable().HUDPaintBackground or {}).SmartsnapPaintHUD

	if not isfunction(Paint) then return end

	setfenv(Paint, setmetatable({ ["GetConVarNumber"] = GetSetting }, { __index = _G, __newindex = _G }))
end

hook.Add("InitPostEntity", "ACF_SmartSnap", Attach)

Attach()
