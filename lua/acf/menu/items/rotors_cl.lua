local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_rotor",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.rotors",
	Icon     = "arrow_refresh",
	Order    = 3,

	Contexts = { Rotor = "acf_rotor" },

	Actions = {
		{ Bind = "left",  Context = "Rotor", Preview = true, Desc = "Spawn a new rotor, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select a rotor, then a gearbox, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Rotor = Contexts.Rotor

		Menu:AddTitle("#acf.menu.rotors.settings")
		Menu:AddLabel("#acf.menu.rotors.desc")
		Menu:AddPresets(Rotor)
		ACF.GhostAircraftPart(Rotor)

		Menu:AddField(Rotor, "Diameter")
		Menu:AddField(Rotor, "Blades")
		Menu:AddField(Rotor, "Chord")
		Menu:AddField(Rotor, "Hub")
		Menu:AddField(Rotor, "RatedRPM")
		Menu:AddField(Rotor, "Design")

		local Tip = Menu:AddLabel()

		local function UpdateTip()
			if not IsValid(Tip) then return end

			local Speed = Rotor:Get("Diameter") * 0.0254 * math.pi * Rotor:Get("RatedRPM") / 60

			Tip:SetText(language.GetPhrase("acf.menu.rotors.tip"):format(math.Round(Speed), Speed / 340))
		end

		Rotor:OnChange("RotorTip", nil, UpdateTip)
		UpdateTip()

		local Blades = Menu:AddCollapsible("#acf.menu.rotors.blades", false, "icon16/arrow_switch.png")

		Blades:AddLabel("#acf.menu.rotors.blades_desc")
		Blades:AddField(Rotor, "CollectiveMin")
		Blades:AddField(Rotor, "CollectiveMax")
		Blades:AddField(Rotor, "CyclicMax")
		Blades:AddField(Rotor, "Twist")

		Menu:AddField(Rotor, "Reverse")
		Menu:AddLabel("#acf.menu.rotors.info_desc")
	end,
})
