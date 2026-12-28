local ACF     = ACF
local Classes = ACF.Classes

local Sliders = {
	{ Field = "MaxForwardLean",  Min = 0, Max = 15, Default = 5,  Title = "#acf.menu.fields.acf_suspension_controller.max_forward_lean" },
	{ Field = "MaxBackwardLean", Min = 0, Max = 15, Default = 5,  Title = "#acf.menu.fields.acf_suspension_controller.max_backward_lean" },
	{ Field = "MaxLeftLean",     Min = 0, Max = 15, Default = 5,  Title = "#acf.menu.fields.acf_suspension_controller.max_left_lean" },
	{ Field = "MaxRightLean",    Min = 0, Max = 15, Default = 5,  Title = "#acf.menu.fields.acf_suspension_controller.max_right_lean" },
	{ Field = "MaxHeight",       Min = 0, Max = 20, Default = 5,  Title = "#acf.menu.fields.acf_suspension_controller.max_height" },
	{ Field = "FrontLeanSpeed",  Min = 1, Max = 50, Default = 10, Title = "#acf.menu.fields.acf_suspension_controller.front_lean_speed" },
	{ Field = "SideLeanSpeed",   Min = 1, Max = 50, Default = 10, Title = "#acf.menu.fields.acf_suspension_controller.side_lean_speed" },
	{ Field = "HeightSpeed",     Min = 1, Max = 50, Default = 10, Title = "#acf.menu.fields.acf_suspension_controller.height_speed" },
}

Classes.DefineClass("ACF.Components.SuspensionController", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Mass : %s kg\nCost : %s\n"
	local Help = "A vehicle needs one of these before its elastics and hydraulics can be adjusted by E2, Starfall or wire hydraulic controllers. While Active, it leans, raises and lowers the vehicle with its wire hydraulics."

	CLASS.Name        = "Suspension Controller"
	CLASS.Description = "#acf.descs.components.suspensioncontroller"
	CLASS.Icon        = "icon16/arrow_inout.png"
	CLASS.Model       = "models/props_lab/reciever01a.mdl"
	CLASS.Entity      = "acf_suspension_controller"
	CLASS.Mass        = 20
	CLASS.Cost        = 5

	function CLASS.CreateMenu(Item, Menu, Ctx)
		Menu:AddLabel(Text:format(Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help)

		for _, Data in ipairs(Sliders) do
			local Slider = Menu:AddSlider(Data.Title, Data.Min, Data.Max, 1)

			function Slider:OnValueChanged(Value)
				local Rounded = math.Round(Value, 1)

				self:SetValue(Rounded)
				Ctx:Set(Data.Field, Rounded)
			end

			Slider:SetValue(Ctx:Get(Data.Field) or Data.Default)
		end
	end
end)
