local ACF     = ACF
local Classes = ACF.Classes

-- An active infrared searchlight of the early Cold War night sights, which needed one to see much; its range follows the gunner's sights it served
Classes.DefineClass("ACF.Components.IRLamp", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Beam Width : %s degrees\nLighting Range : %s m\nMass : %s kg\nCost : %s\n"
	local Help = "While its Active input is on, it lights what its X axis points at for anyone looking through night vision. Bare eyes can't see its light, but anyone in or near its beam looking through night vision or thermal sees it as a bright light, from much farther away than it lights."

	CLASS.Name        = "IR Lamp"
	CLASS.Description = "An infrared searchlight, like those beside a gun to light targets for the gunner's night sight, with a narrow beam reaching far."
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
		Menu:AddLabel(Text:format(Item.BeamWidth, Item.Range, Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help)
	end
end)
