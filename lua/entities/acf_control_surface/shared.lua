DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit           = 16
ENT.ACF_PreventArmoring = false
ENT.ACF_ControlSurface  = true
ENT.ConvexMaterial      = "Wing"

ACF.Entities.AutoRegister(2026112201, function()
	MENU_FIELD("Number", "Chord",     {Title = "#acf.menu.fields.acf_control_surface.chord", Min = 2, Max = 120, Default = 12, Decimals = 2})
	MENU_FIELD("Number", "Span",      {Title = "#acf.menu.fields.acf_control_surface.span", Min = 4, Max = 240, Default = 48, Decimals = 2})
	MENU_FIELD("Number", "Thickness", {Title = "#acf.menu.fields.acf_control_surface.thickness", Min = 0.25, Max = 12, Default = 0.5, Decimals = 2})
	MENU_FIELD("Number", "Hinge",     {Title = "#acf.menu.fields.acf_control_surface.hinge", Min = 0, Max = 0.5, Default = 0, Decimals = 2})
	MENU_FIELD("Number", "MaxDown",   {Title = "#acf.menu.fields.acf_control_surface.max_down", Min = 0, Max = 60, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "MaxUp",     {Title = "#acf.menu.fields.acf_control_surface.max_up", Min = 0, Max = 60, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "Rate",      {Title = "#acf.menu.fields.acf_control_surface.rate", Min = 5, Max = 120, Default = 60, Decimals = 0})
end, "Control Surface")

ENT.ACF_StaticWireInputs = {
	"Deflection (Angle to move to, in degrees. Positive moves the trailing edge down.)",
}

ENT.ACF_StaticWireOutputs = {
	"Deflection (Current angle, in degrees.)",
	"Entity (The control surface itself.) [ENTITY]",
}

--- Current deflection in degrees, moving toward the target at the surface's rate
--- Both realms run this, so the client follows along without being sent every step
function ENT:GetDeflection()
	local Now  = CurTime()
	local Last = self.ACF_DeflectionTime
	local Cur  = self.ACF_Deflection or 0

	if Last == Now then return Cur end

	local Target = self:GetNW2Float("ACF_TargetDeflection", 0)

	if Last and Cur ~= Target then
		local Step = self:GetNW2Float("ACF_DeflectionRate", 60) * (Now - Last)

		Cur = Cur + math.Clamp(Target - Cur, -Step, Step)
	end

	self.ACF_Deflection, self.ACF_DeflectionTime = Cur, Now

	return Cur
end
