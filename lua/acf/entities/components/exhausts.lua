local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Components.Exhaust", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Mass : %s kg\nCost : %s\n"
	local Help = "Link it to engines. While its ESS input is on and a linked engine runs, it sprays fuel from that engine's tank into the exhaust, %s litres a minute on this server, laying a trail of smoke from the end of the muffler its X axis points to."

	CLASS.Name        = "Exhaust"
	CLASS.Description = "An exhaust with an engine smoke system, which turns sprayed fuel into a white fog behind the vehicle."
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
