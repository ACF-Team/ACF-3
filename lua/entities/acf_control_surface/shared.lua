DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit           = 40
ENT.ACF_PreventArmoring = false
ENT.ACF_ControlSurface  = true
ENT.ConvexMaterial      = "Wing"

ACF.Entities.AutoRegister(2026123101, function()
	MENU_FIELD("String", "Kind",      {Title = "#acf.menu.fields.acf_control_surface.kind", Default = "Flap", Choices = {
		{ Value = "Flap", Label = "#acf.menu.control_surfaces.flap" },
		{ Value = "GridFin", Label = "#acf.menu.control_surfaces.grid_fin" },
	}})
	MENU_FIELD("Number", "Chord",     {Title = "#acf.menu.fields.acf_control_surface.chord", Min = 2, Max = 120, Default = 12, Decimals = 2})
	MENU_FIELD("Number", "Span",      {Title = "#acf.menu.fields.acf_control_surface.span", Min = 4, Max = 240, Default = 48, Decimals = 2})
	MENU_FIELD("Number", "Width",     {Title = "#acf.menu.fields.acf_control_surface.width", Min = 4, Max = 240, Default = 30, Decimals = 2})
	MENU_FIELD("Number", "Thickness", {Title = "#acf.menu.fields.acf_control_surface.thickness", Min = 0.25, Max = 12, Default = 0.5, Decimals = 2})
	MENU_FIELD("Number", "Hinge",     {Title = "#acf.menu.fields.acf_control_surface.hinge", Min = 0, Max = 0.5, Default = 0, Decimals = 2})
	MENU_FIELD("Number", "MaxDown",   {Title = "#acf.menu.fields.acf_control_surface.max_down", Min = 0, Max = 60, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "MaxUp",     {Title = "#acf.menu.fields.acf_control_surface.max_up", Min = 0, Max = 60, Default = 25, Decimals = 1})
	MENU_FIELD("Number", "Rate",      {Title = "#acf.menu.fields.acf_control_surface.rate", Min = 5, Max = 120, Default = 60, Decimals = 0})

	-- What the AIO uses it for. None of them leaves it to the AIO to work out, like surfaces from before these existed
	MENU_FIELD("Boolean", "Pitch",  {Title = "#acf.menu.fields.acf_control_surface.pitch", Default = false})
	MENU_FIELD("Boolean", "Roll",   {Title = "#acf.menu.fields.acf_control_surface.roll", Default = false})
	MENU_FIELD("Boolean", "Yaw",    {Title = "#acf.menu.fields.acf_control_surface.yaw", Default = false})
	MENU_FIELD("Boolean", "Flaps",  {Title = "#acf.menu.fields.acf_control_surface.flaps", Default = false})
end, "Control Surface")

local GridPlate = 0.12 -- thickness of a grid fin's armor against the chord

function ACF.AircraftLooks.acf_control_surface(Get)
	local IsGrid = Get("Kind") == "GridFin"
	local Chord  = Get("Chord")

	return IsGrid and ACF.AircraftModels.grid_fin or ACF.AircraftModels.control_surface, Vector(Chord, Get("Span"), IsGrid and Chord * GridPlate or Get("Thickness"))
end

ENT.ACF_StaticWireInputs = {
	"Deflection (Angle to move to, in degrees. Positive moves the trailing edge down.)",
	"Fold (1 folds it down flat against the body, 0 swings it out. Grid fins only.)",
}

ENT.ACF_StaticWireOutputs = {
	"Deflection (Current angle, in degrees.)",
	"Entity (The control surface itself.) [ENTITY]",
}

local FoldTime = 1.5 -- seconds

--- 0 when it's out, 1 when a grid fin is folded away
function ENT:GetFold()
	local Now  = CurTime()
	local Last = self.ACF_FoldAt
	local Cur  = self.ACF_Fold or self:GetNW2Float("ACF_FoldTarget", 0)

	if Last ~= Now then
		local Target = self:GetNW2Float("ACF_FoldTarget", 0)

		if Last then
			local Step = (Now - Last) / FoldTime
			Cur = Cur + math.Clamp(Target - Cur, -Step, Step)
		end

		self.ACF_Fold, self.ACF_FoldAt = Cur, Now
	end

	return Cur
end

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
