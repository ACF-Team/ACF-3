DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 2

ACF.Entities.AutoRegister(2026122801, function()
	MENU_FIELD("Number", "MaxForwardLean",  {Title = "#acf.menu.fields.acf_suspension_controller.max_forward_lean",  Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxBackwardLean", {Title = "#acf.menu.fields.acf_suspension_controller.max_backward_lean", Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxLeftLean",     {Title = "#acf.menu.fields.acf_suspension_controller.max_left_lean",     Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxRightLean",    {Title = "#acf.menu.fields.acf_suspension_controller.max_right_lean",    Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxHeight",       {Title = "#acf.menu.fields.acf_suspension_controller.max_height",        Min = 0, Max = 20, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "FrontLeanSpeed",  {Title = "#acf.menu.fields.acf_suspension_controller.front_lean_speed",  Min = 1, Max = 50, Default = 10, Decimals = 1})
	MENU_FIELD("Number", "SideLeanSpeed",   {Title = "#acf.menu.fields.acf_suspension_controller.side_lean_speed",   Min = 1, Max = 50, Default = 10, Decimals = 1})
	MENU_FIELD("Number", "HeightSpeed",     {Title = "#acf.menu.fields.acf_suspension_controller.height_speed",      Min = 1, Max = 50, Default = 10, Decimals = 1})
end, "Suspension Controller", "Suspension Controllers")

ENT.ACF_StaticWireInputs = {
	"Active (If set to a non-zero value, leans, raises and lowers the vehicle with its wire hydraulics.)",
	"FrontLean (Amount of lean, 1 leans fully forward and -1 fully backward.)",
	"SideLean (Amount of lean, 1 leans fully right and -1 fully left.)",
	"Height (Change in ride height, 1 is fully raised and -1 fully lowered.)",
}

ENT.ACF_StaticWireOutputs = {
	"Entity (The suspension controller itself.) [ENTITY]",
}
