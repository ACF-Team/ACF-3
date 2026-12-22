local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.OpticController", "ACF.Components.BaseComponent", function(CLASS)
	local Help = "Link it to optics and a seat. While Active is on, the seat's driver, or the owner if there's no seat, looks through the optic with the lowest priority. Cycle, or a linked AIO controller's camera key, switches between optics."

	CLASS.Name        = "Optic Controller"
	CLASS.Description = "Lets a player look through linked optics, aim them and switch between thermal and night vision."
	CLASS.Icon        = "icon16/monitor.png"
	CLASS.Model       = "models/props_lab/reciever01d.mdl"
	CLASS.Entity      = "acf_optic_controller"

	function CLASS.CreateMenu(_, Menu)
		Menu:AddHelp(Help)
	end
end)
