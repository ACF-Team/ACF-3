local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_control_surface",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.control_surfaces",
	Icon     = "shape_rotate_clockwise",
	Order    = 1,

	Contexts = { Surface = "acf_control_surface" },

	Actions = {
		{ Bind = "left", Context = "Surface", Preview = true, Desc = "Spawn a new control surface, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Surface = Contexts.Surface

		Menu:AddTitle("#acf.menu.control_surfaces.settings")
		Menu:AddLabel("#acf.menu.control_surfaces.desc")
		Menu:AddPresets(Surface)

		Menu:AddField(Surface, "Chord")
		Menu:AddField(Surface, "Span")
		Menu:AddField(Surface, "Thickness")
		Menu:AddField(Surface, "Hinge")
		Menu:AddField(Surface, "MaxDown")
		Menu:AddField(Surface, "MaxUp")
		Menu:AddField(Surface, "Rate")

		local Base    = Menu:AddCollapsible("#acf.menu.control_surfaces.info", nil, "icon16/shape_rotate_clockwise.png")
		local Preview = Base:AddModelPreview("models/holograms/cube.mdl", true, "Primary")

		Preview:UpdateSettings({ FOV = 120, Height = 120, AngOffset = Angle(0, -90, 0) })
		Preview:UpdateModel("models/holograms/cube.mdl", "hunter/myplastic")

		local function UpdatePreviewSize()
			if not IsValid(Preview) then return end

			Preview:SetModelScale(Vector(Surface:Get("Chord"), Surface:Get("Span"), Surface:Get("Thickness")))
		end

		Surface:OnChange("ControlSurfacePreview", nil, UpdatePreviewSize)
		UpdatePreviewSize()

		Base:AddLabel("#acf.menu.control_surfaces.info_desc")
	end,
})
