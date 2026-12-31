local ACF = ACF

local function Build(Menu)
	Menu:AddWikiLink("AIO Controllers", "docs/getting_started/first_tank/baseplate_aio.html")
	Menu:AddWikiLink("AIO Car Steering", "docs/getting_started/first_car.html")

	Menu:AddTitle("All-In-One Controllers")
	Menu:AddLabel("Allows you to easily setup a tank without requiring a complex wiring setup.")

	local Preview = Menu:AddModelPreview("models/hunter/plates/plate025x025.mdl", true, "Primary")
	Preview:UpdateSettings({ FOV = 120, Height = 120 })

	Menu:AddButton("View/Change AIO Keybinds", function() ACF.OpenControllerBindsMenu() end)

	local Instructions = Menu:AddCollapsible("Instructions", true, "icon16/computer_add.png")
	Instructions:AddLabel("Place down the controller. Link each for the given effects: ")
	Instructions:AddLabel("Seat -> Required to control anything")
	Instructions:AddLabel("Main (Not transfer) Gearbox -> Drives mobility")
	Instructions:AddLabel("Turret -> To aim turrets")
	Instructions:AddLabel("Gun -> To shoot guns")
	Instructions:AddLabel("Racks -> To shoot racks")
	Instructions:AddLabel("Baseplates -> To use baseplate seats or to read speed from the controller")
	Instructions:AddLabel("Direct ballistic computer -> To compute compensate for drop of projectiles")
	Instructions:AddLabel("Warning receivers -> To receive warnings about lasers/radars aimed at you")
	Instructions:AddLabel("Only these entities need to be linked. The rest will be automatically detected.")
	Instructions:AddLabel("If you don't want the AIO controller to control something, just don't link it.")
	Instructions:AddLabel("Hold C and right click the controller to edit the settings.")

	local Controls = Menu:AddCollapsible("Controls", false, "icon16/computer_go.png")
	Controls:AddLabel("Mouse1: Fire primary weapon (largest caliber gun)")
	Controls:AddLabel("Mouse2: Fire secondary weapon (any other gun)")
	Controls:AddLabel("Alt: Fire tertiary weapon (any racks)")
	Controls:AddLabel("Shift: Fire smoke launchers")
	Controls:AddLabel("W/S: Move forward/backward")
	Controls:AddLabel("A/D: Turn left/right")
	Controls:AddLabel("Space: Brakes")
	Controls:AddLabel("CTRL: Switch Cameras")
	Controls:AddLabel("R: Unlock turret")
	Controls:AddLabel("1/2/3: Select next ammo type (press again to force reload)")
	Controls:AddLabel("Mouse3: Lase ballistic computer (+ Ctrl to reset)")

	local TroubleShooting = Menu:AddCollapsible("Troubleshooting", false, "icon16/computer_error.png")
	TroubleShooting:AddLabel("If you're using a single gearbox, make sure all your forward gears come before your reverse gears in the readout.")
end

ACF.Menu.RegisterPage({
	ID       = "acf_controller",
	Category = "#acf.menu.entities",
	Name     = "#acf.menu.controllers",
	Icon     = "joystick",
	Order    = 62,

	Contexts = { Controller = "acf_controller" },

	Actions = {
		{ Bind = "left",  Context = "Controller", Preview = true, Desc = "Spawn a new AIO controller, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select entities, then a controller, to link them (hold R to unlink)." },
	},

	Build = Build,
})
