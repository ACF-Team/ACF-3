DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 16
ENT.ACF_NoAeroBake = true -- the air goes in, what it costs is in the engine's thrust

ACF.IntakeShapes = {
	Round     = { Model = ACF.AircraftModels.intake_round, Area = math.pi / 4 },
	Rectangle = { Model = ACF.AircraftModels.intake_rectangle, Area = 1 },
	Wedge     = { Model = ACF.AircraftModels.intake_wedge, Area = 0.5 },
	HalfRound = { Model = ACF.AircraftModels.intake_half, Area = math.pi / 8 },
}

ACF.Entities.AutoRegister(2026112205, function()
	MENU_FIELD("String", "Shape",     {Title = "#acf.menu.fields.acf_intake.shape", Default = "Round", Choices = {
		{ Value = "Round", Label = "#acf.menu.intakes.round" },
		{ Value = "Rectangle", Label = "#acf.menu.intakes.rectangle" },
		{ Value = "HalfRound", Label = "#acf.menu.intakes.half_round" },
		{ Value = "Wedge", Label = "#acf.menu.intakes.wedge" },
	}})
	MENU_FIELD("Number", "Width",     {Title = "#acf.menu.fields.acf_intake.width", Min = 4, Max = 120, Default = 24, Decimals = 1})
	MENU_FIELD("Number", "Height",    {Title = "#acf.menu.fields.acf_intake.height", Min = 4, Max = 120, Default = 24, Decimals = 1})
	MENU_FIELD("Number", "Thickness", {Title = "#acf.menu.fields.acf_intake.thickness", Min = 0.5, Max = 6, Default = 1, Decimals = 1})
	LINKED_ENTITY_ARRAY_FIELD("Engines", {AcceptableClasses = {acf_jet = true}})
end, "Intake")

-- The opening faces up
function ACF.AircraftLooks.acf_intake(Get)
	local Shape = ACF.IntakeShapes[Get("Shape")] or ACF.IntakeShapes.Round

	return Shape.Model, Vector(Get("Width"), Get("Height"), Get("Thickness"))
end

ENT.ACF_StaticWireOutputs = {
	"Health (How much of the intake is left, 0 to 1.)",
	"Entity (The intake itself.) [ENTITY]",
}
