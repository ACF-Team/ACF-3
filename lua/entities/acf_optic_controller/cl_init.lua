include("shared.lua")

local Controllers = ACF.Optics.Controllers or {} -- Controller -> true, for every optic controller on the client

ACF.Optics.Controllers = Controllers

function ENT:Initialize()
	Controllers[self] = true
end

function ENT:OnRemove()
	Controllers[self] = nil
end

language.Add("Cleanup_acf_optic_controller", "ACF Optic Controllers")
language.Add("Cleaned_acf_optic_controller", "Cleaned up all ACF Optic Controllers")
language.Add("SBoxLimit__acf_optic_controller", "You've hit the ACF Optic Controller limit!")
