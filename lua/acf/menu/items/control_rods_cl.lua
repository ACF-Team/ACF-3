local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_control_rod",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.control_rods",
	Icon     = "shape_rotate_clockwise",
	Order    = 1,

	Contexts = { Rod = "acf_control_rod" },

	Actions = {
		{ Bind = "left", Context = "Rod", Preview = true, Desc = "Spawn a new control rod, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Rod = Contexts.Rod

		Menu:AddTitle("#acf.menu.control_rods.settings")
		Menu:AddLabel("#acf.menu.control_rods.desc")
		Menu:AddPresets(Rod)
		ACF.GhostAircraftPart(Rod)

		Menu:AddField(Rod, "MaxDown")
		Menu:AddField(Rod, "MaxUp")
		Menu:AddField(Rod, "Rate")

		Menu:AddTitle("#acf.menu.control_rods.strength")
		Menu:AddField(Rod, "Diameter")
		Menu:AddField(Rod, "Length")

		local Stats = Menu:AddLabel()

		Menu:AddLabel("#acf.menu.control_rods.strength_desc")

		Menu:AddTitle("#acf.menu.control_rods.axes")
		Menu:AddLabel("#acf.menu.control_rods.axes_desc")

		local Steering = {
			Menu:AddField(Rod, "Pitch"),
			Menu:AddField(Rod, "Roll"),
			Menu:AddField(Rod, "Yaw"),
			Menu:AddField(Rod, "Flaps"),
		}

		Menu:AddField(Rod, "Airbrake")

		local Info = Menu:AddCollapsible("#acf.menu.control_rods.info", nil, "icon16/shape_rotate_clockwise.png")

		Info:AddLabel("#acf.menu.control_rods.info_desc")

		local function Update()
			if IsValid(Stats) then
				local Mass, Bend, Twist = ACF.ControlRodSpecs(Rod:Get("Diameter"), Rod:Get("Length"))

				Stats:SetText(language.GetPhrase("acf.menu.control_rods.stats"):format(ACF.FormatMass(Mass), math.Round(Bend / 1000, 1), math.Round(Twist / 1000, 1)))
			end

			for _, Panel in ipairs(Steering) do
				if IsValid(Panel) then Panel:SetVisible(not Rod:Get("Airbrake")) end
			end

			Menu:InvalidateLayout()
		end

		Rod:OnChange("ControlRodStats", nil, Update)
		Update()
	end,
})
