local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.OpticController", "ACF.Components.BaseComponent", function(CLASS)
	local Help = "#acf.menu.components.optic_controller_help"

	CLASS.Name        = "Optic Controller"
	CLASS.Label        = "#acf.names.component.optic_controller"
	CLASS.Description = "#acf.descs.components.opticcontroller"
	CLASS.Icon        = "icon16/monitor.png"
	CLASS.Model       = "models/props_lab/reciever01d.mdl"
	CLASS.Entity      = "acf_optic_controller"

	function CLASS.CreateMenu(_, Menu)
		Menu:AddHelp(Help)
	end
end)
