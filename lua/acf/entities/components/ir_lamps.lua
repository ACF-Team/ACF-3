local ACF     = ACF
local Classes = ACF.Classes

-- An active infrared searchlight of the early Cold War night sights, which needed one to see much; its range follows the gunner's sights it served
Classes.DefineClass("ACF.Components.IRLamp", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "acf.menu.components.irlamp_stats"
	local Help = "#acf.menu.components.irlamp_help"

	CLASS.Name        = "IR Lamp"
	CLASS.Label        = "#acf.names.component.ir_lamp"
	CLASS.Description = "#acf.descs.components.irlamp"
	CLASS.Icon        = "icon16/lightbulb.png"
	CLASS.Model       = "models/props_wasteland/light_spotlight02_lamp.mdl"
	CLASS.Entity      = "acf_ir_lamp"
	CLASS.Mass        = 60
	CLASS.Cost        = 5
	CLASS.BeamWidth   = 6 -- Degrees across
	CLASS.Range       = 800 -- Meters it lights
	CLASS.Brightness  = 10 -- Of its projected light, which fades with distance
	CLASS.Preview     = { FOV = 100 }

	function CLASS.CreateMenu(Item, Menu)
		Menu:AddLabel(language.GetPhrase(Text):format(Item.BeamWidth, Item.Range, Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help)
	end
end)
