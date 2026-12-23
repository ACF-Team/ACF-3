local ACF = ACF

local function Build(Menu)
	Menu:AddWikiLink(language.GetPhrase("acf.menu.controllers.wiki"), "docs/getting_started/first_tank/baseplate_aio.html")
	Menu:AddWikiLink(language.GetPhrase("acf.menu.controllers.wiki_steering"), "docs/getting_started/first_car.html")

	Menu:AddTitle("#acf.menu.controllers.title")
	Menu:AddLabel("#acf.menu.controllers.desc")

	local Preview = Menu:AddModelPreview("models/hunter/plates/plate025x025.mdl", true, "Primary")
	Preview:UpdateSettings({ FOV = 120, Height = 120 })

	Menu:AddButton("#acf.menu.controllers.rebind", function() ACF.OpenControllerBindsMenu() end)

	local Instructions = Menu:AddCollapsible("#acf.menu.controllers.instructions", true, "icon16/computer_add.png")
	Instructions:AddLabel("#acf.menu.controllers.place")
	Instructions:AddLabel("#acf.menu.controllers.seat")
	Instructions:AddLabel("#acf.menu.controllers.gearbox")
	Instructions:AddLabel("#acf.menu.controllers.turret")
	Instructions:AddLabel("#acf.menu.controllers.gun")
	Instructions:AddLabel("#acf.menu.controllers.racks")
	Instructions:AddLabel("#acf.menu.controllers.baseplates")
	Instructions:AddLabel("#acf.menu.controllers.computer")
	Instructions:AddLabel("#acf.menu.controllers.warning_receivers")
	Instructions:AddLabel("#acf.menu.controllers.only_these")
	Instructions:AddLabel("#acf.menu.controllers.no_link")
	Instructions:AddLabel("#acf.menu.controllers.edit")

	local Controls = Menu:AddCollapsible("#acf.menu.controllers.controls", false, "icon16/computer_go.png")
	Controls:AddLabel("#acf.menu.controllers.mouse1")
	Controls:AddLabel("#acf.menu.controllers.mouse2")
	Controls:AddLabel("#acf.menu.controllers.alt")
	Controls:AddLabel("#acf.menu.controllers.shift")
	Controls:AddLabel("#acf.menu.controllers.move")
	Controls:AddLabel("#acf.menu.controllers.turn")
	Controls:AddLabel("#acf.menu.controllers.space")
	Controls:AddLabel("#acf.menu.controllers.ctrl")
	Controls:AddLabel("#acf.menu.controllers.unlock")
	Controls:AddLabel("#acf.menu.controllers.ammo")
	Controls:AddLabel("#acf.menu.controllers.lase")

	local TroubleShooting = Menu:AddCollapsible("#acf.menu.controllers.troubleshooting", false, "icon16/computer_error.png")
	TroubleShooting:AddLabel("#acf.menu.controllers.single_gearbox")
end

ACF.Menu.RegisterPage({
	ID       = "acf_controller",
	Category = "#acf.menu.entities",
	Name     = "#acf.menu.controllers",
	Icon     = "joystick",
	Order    = 62,

	Contexts = { Controller = "acf_controller" },

	Actions = {
		{ Bind = "left",  Context = "Controller", Preview = true, Desc = "#acf.menu.controllers.spawn" },
		{ Bind = "right", Commit = "link", Desc = "#acf.menu.controllers.link" },
	},

	Build = Build,
})
