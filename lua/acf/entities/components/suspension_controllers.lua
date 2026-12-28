local ACF     = ACF
local Classes = ACF.Classes

local Sliders = {
	{ Field = "MaxForwardLean",  Title = "#acf.menu.fields.acf_suspension_controller.max_forward_lean" },
	{ Field = "MaxBackwardLean", Title = "#acf.menu.fields.acf_suspension_controller.max_backward_lean" },
	{ Field = "MaxLeftLean",     Title = "#acf.menu.fields.acf_suspension_controller.max_left_lean" },
	{ Field = "MaxRightLean",    Title = "#acf.menu.fields.acf_suspension_controller.max_right_lean" },
}

Classes.DefineClass("ACF.Components.SuspensionController", "ACF.Components.BaseComponent", function(CLASS)
	local Text = "Mass : %s kg\nCost : %s\n"
	local Help = "A vehicle needs one of these before its elastics and hydraulics can be adjusted by E2, Starfall or wire hydraulic controllers. While Active, it leans the vehicle with its wire hydraulics."

	CLASS.Name        = "Suspension Controller"
	CLASS.Description = "#acf.descs.components.suspensioncontroller"
	CLASS.Icon        = "icon16/arrow_updown.png"
	CLASS.Model       = "models/beer/wiremod/hydraulic.mdl"
	CLASS.Entity      = "acf_suspension_controller"
	CLASS.Mass        = 20
	CLASS.Cost        = 5

	function CLASS.CreateMenu(Item, Menu, Ctx)
		Menu:AddLabel(Text:format(Item.Mass, ACF.FormatCost(Item.Cost)))
		Menu:AddHelp(Help)

		for _, Data in ipairs(Sliders) do
			local Slider = Menu:AddSlider(Data.Title, 0, 15, 1)

			function Slider:OnValueChanged(Value)
				local Degrees = math.Round(Value, 1)

				self:SetValue(Degrees)
				Ctx:Set(Data.Field, Degrees)
			end

			Slider:SetValue(Ctx:Get(Data.Field) or 5)
		end
	end
end)
