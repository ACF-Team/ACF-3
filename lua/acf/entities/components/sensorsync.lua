local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.SensorSync", "ACF.Components.BaseComponent", function(CLASS)
	CLASS.Name        = "Sensor Synchronizer"
	CLASS.Icon        = "icon16/transmit_blue.png"
	CLASS.ID          = "SensorSync"
	CLASS.Description = "#acf.descs.components.sensorsync"
	CLASS.Model       = "models/hunter/plates/plate025x025.mdl"
	CLASS.Entity      = "acf_sensorsync"
	CLASS.Preview     = { FOV = 90 }
	CLASS.LimitConVar = {
		Name   = "_acf_sensorsync",
		Amount = 2,
		Text   = "Maximum amount of ACF Sensor Synchronizers a player can create."
	}

	function CLASS.CreateMenu(_, Menu)
		Menu:AddLabel("Link sensors to this entity to combine their detection zones into its outputs.")
	end
end)
