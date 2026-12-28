local ACF     = ACF
local Classes = ACF.Classes

-- Datalink radios by generation: Interval is how often the picture updates, Error how far received positions are off in units, Range in meters
Classes.DefineClass("ACF.Components.Radio", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Update Interval : %s s\nPosition Error : %s\nRange : %s m\nMass : %s kg\nCost : %s\n"
	local Help = "A radio shares what it knows with its owner's other radios, and with the players its owner ticked under Permissions > Datalink Sharing. All generations share callouts and friendly positions, 1 and up also share the targets of linked radars and IRSTs."

	CLASS.Name    = "Radio"
	CLASS.Icon    = "icon16/transmit.png"
	CLASS.Model   = "models/props_lab/reciever01b.mdl"
	CLASS.Entity  = "acf_radio"
	CLASS.Preview = { FOV = 100 }

	function CLASS.CreateMenu(Item, Menu)
		local Error = Item.Error > 0 and Item.Error .. " units" or "None"

		Menu:AddLabel(Text:format(Item.Interval, Error, Item.Range, Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help)
	end
end)

Classes.DefineClass("ACF.Components.Radio.Gen0", "ACF.Components.Radio", function(CLASS)
	CLASS.Name        = "Gen 0 Voice Radio"
	CLASS.Description = "#acf.descs.components.radio.gen0"
	CLASS.Generation  = 0
	CLASS.Interval    = 5
	CLASS.Error       = 400
	CLASS.Range       = 1500
	CLASS.Mass        = 15
	CLASS.Cost        = 1
end)

Classes.DefineClass("ACF.Components.Radio.Gen1", "ACF.Components.Radio", function(CLASS)
	CLASS.Name        = "Gen 1 Tactical Link"
	CLASS.Description = "#acf.descs.components.radio.gen1"
	CLASS.Generation  = 1
	CLASS.Interval    = 1.75
	CLASS.Error       = 175
	CLASS.Range       = 3000
	CLASS.Mass        = 30
	CLASS.Cost        = 4
end)

Classes.DefineClass("ACF.Components.Radio.Gen2", "ACF.Components.Radio", function(CLASS)
	CLASS.Name        = "Gen 2 Sensor Fusion Link"
	CLASS.Description = "#acf.descs.components.radio.gen2"
	CLASS.Generation  = 2
	CLASS.Interval    = 0.2
	CLASS.Error       = 0
	CLASS.Range       = 8000
	CLASS.Mass        = 60
	CLASS.Cost        = 12
end)
