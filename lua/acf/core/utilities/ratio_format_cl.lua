-- How the player reads gear ratios, in the menu and on overlays. Gearboxes always store and use legacy ones.
local CVAR_NAME = "acf_realistic_gear_ratios"
local CVAR      = CreateClientConVar(CVAR_NAME, 0, true, false, "Shows gear ratios as Driver/Driven instead of Driven/Driver.", 0, 1)

function ACF.UsesRealisticRatios()
	return CVAR:GetBool()
end

--- @param Value boolean
function ACF.SetRealisticRatios(Value)
	CVAR:SetBool(Value)
end

cvars.AddChangeCallback(CVAR_NAME, function()
	hook.Run("ACF_OnRatioFormatChanged")
end, "ACF_RatioFormat")
