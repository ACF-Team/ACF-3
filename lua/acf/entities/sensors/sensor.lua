local ACF     = ACF
local Classes = ACF.Classes

Classes.DefineClass("ACF.Sensors.Sensor", function() end)

Classes.AddSboxLimit({
	Name   = "_acf_sensor",
	Amount = 16,
	Text   = "Maximum amount of ACF sensors a player can create."
})

Classes.DefineClass("ACF.Sensors.Radar", "ACF.Sensors.Sensor", function(CLASS)
	-- Shared info panel for every radar group (Item is the selected item class).
	function CLASS.CreateMenu(Item, Menu)
		local ViewCone  = (Item.ViewCone or 180) * 2
		local ViewRange = Item.Range and (math.Round(Item.Range * ACF.InchToMeter, 2) .. " m") or "Unlimited"

		Menu:AddLabel(string.format("View Cone : %s degrees\nView Range : %s\nMass : %s kg\n", ViewCone, ViewRange, Item.Mass))
	end
end)

Classes.DefineClass("ACF.Sensors.Receiver", "ACF.Sensors.Sensor", function(CLASS)
	function CLASS.CreateMenu(Item, Menu)
		Menu:AddLabel(language.GetPhrase("acf.menu.components.receiver_stats"):format(Item.Mass, ACF.FormatCost(Item.Cost or 0)))
	end
end)

Classes.DefineClass("ACF.Sensors.Optic", "ACF.Sensors.Sensor", function(CLASS)
	local Text = "acf.menu.components.optic_stats"
	local Help = "#acf.menu.components.optic_help"

	function CLASS.CreateMenu(Item, Menu)
		Menu:AddLabel(language.GetPhrase(Text):format(Item.MinFOV, Item.Mass, ACF.FormatCost(Item.Cost or 0)))
		Menu:AddHelp(Help)
	end
end)

Classes.DefineClass("ACF.Sensors.IRST", "ACF.Sensors.Sensor", function(CLASS)
	local Text = "acf.menu.components.irst_stats"
	local Help = "#acf.menu.components.irst_help"

	function CLASS.CreateMenu(Item, Menu)
		Menu:AddLabel(language.GetPhrase(Text):format(Item.ViewCone * 2, Item.GimbalCone * 2, Item.SlewRate, Item.Mass, ACF.FormatCost(Item.Cost or 0)))
		Menu:AddHelp(Help)
	end
end)
