DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 2

ACF.Entities.AutoRegister(2026122801, function()
	MENU_FIELD("Number", "MaxForwardLean",  {Title = "#acf.menu.fields.acf_suspension_controller.max_forward_lean",  Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxBackwardLean", {Title = "#acf.menu.fields.acf_suspension_controller.max_backward_lean", Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxLeftLean",     {Title = "#acf.menu.fields.acf_suspension_controller.max_left_lean",     Min = 0, Max = 15, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "MaxRightLean",    {Title = "#acf.menu.fields.acf_suspension_controller.max_right_lean",    Min = 0, Max = 15, Default = 5, Decimals = 1})
end, "Suspension Controller", "Suspension Controllers")

ENT.ACF_StaticWireInputs = {
	"Active (If set to a non-zero value, leans the vehicle with its wire hydraulics.)",
	"FrontLean (Percentage of lean, 100 leans fully forward and -100 fully backward.)",
	"SideLean (Percentage of lean, 100 leans fully right and -100 fully left.)",
}

ENT.ACF_StaticWireOutputs = {
	"Entity (The suspension controller itself.) [ENTITY]",
}
