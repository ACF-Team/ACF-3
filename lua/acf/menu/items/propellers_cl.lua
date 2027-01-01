local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_propeller",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.propellers",
	Icon     = "arrow_rotate_clockwise",
	Order    = 2,

	Contexts = { Prop = "acf_propeller" },

	Actions = {
		{ Bind = "left",  Context = "Prop", Preview = true, Desc = "Spawn a new propeller, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select a propeller, then a gearbox, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Prop = Contexts.Prop

		Menu:AddTitle("#acf.menu.propellers.settings")
		Menu:AddLabel("#acf.menu.propellers.desc")
		Menu:AddPresets(Prop)
		ACF.GhostAircraftPart(Prop)

		Menu:AddField(Prop, "Diameter")
		Menu:AddField(Prop, "Blades")
		Menu:AddField(Prop, "BladeWidth")
		Menu:AddField(Prop, "PitchMode")
		Menu:AddField(Prop, "Pitch")
		Menu:AddField(Prop, "Design")

		local Size = Menu:AddLabel()

		local function UpdateSize()
			if not IsValid(Size) then return end

			local D     = Prop:Get("Diameter")
			local Pitch = 0.75 * math.pi * D * math.tan(math.rad(Prop:Get("Pitch")))

			Size:SetText(language.GetPhrase("acf.menu.propellers.size"):format(math.Round(D), math.Round(Pitch)))
		end

		Prop:OnChange("PropellerSize", nil, UpdateSize)
		UpdateSize()

		local Moving = Menu:AddCollapsible("#acf.menu.propellers.moving", false, "icon16/arrow_switch.png")

		Moving:AddLabel("#acf.menu.propellers.moving_desc")
		Moving:AddField(Prop, "PitchMin")
		Moving:AddField(Prop, "PitchMax")
		Moving:AddField(Prop, "PitchRate")
		Moving:AddField(Prop, "GovernorRPM")

		Menu:AddField(Prop, "Reverse")
		Menu:AddLabel("#acf.menu.propellers.info_desc")
	end,
})
