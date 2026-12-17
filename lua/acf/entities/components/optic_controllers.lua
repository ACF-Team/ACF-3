local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.OpticController", "ACF.Components.BaseComponent", function(CLASS)
	local Help = "Link it to optics and a seat. Its Active input gives the seat's driver, or its owner without a seat, a view through the working optic with the lowest priority, falling back to the next once that one breaks. Its Cycle input, or the camera cycle key of an AIO controller linked to it, steps through them in priority order."

	CLASS.Name        = "Optic Controller"
	CLASS.Description = "Looks through linked optics, which hold only their own settings, and takes the inputs that aim them and pick their view."
	CLASS.Icon        = "icon16/monitor.png"
	CLASS.Model       = "models/props_lab/reciever01d.mdl"
	CLASS.Entity      = "acf_optic_controller"

	function CLASS.CreateMenu(_, Menu)
		Menu:AddHelp(Help)
	end
end)
