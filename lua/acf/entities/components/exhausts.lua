local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.Exhaust", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Mass : %s kg\nCost : %s\n"
	local Help = "Link it to engines. While ESS is on and a linked engine is running, it burns %s litres of that engine's fuel a minute to lay a smoke trail out of its X axis."

	CLASS.Name        = "Exhaust"
	CLASS.Description = "An exhaust with an engine smoke system that lays a smoke screen behind the vehicle."
	CLASS.Icon        = "icon16/weather_clouds.png"
	CLASS.Model       = "models/sprops/trans/exhaust/tip_2.mdl"
	CLASS.Entity      = "acf_exhaust"
	CLASS.Mass        = 30
	CLASS.Cost        = 2
	CLASS.FuelRate    = 10 -- Litres a minute real engine smoke systems spray, scaled by ACF.FuelRate like engine fuel use

	function CLASS.CreateMenu(Item, Menu)
		Menu:AddLabel(Text:format(Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help:format(math.Round(Item.FuelRate * ACF.FuelRate, 1)))
	end
end)
