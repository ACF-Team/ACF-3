local ACF = ACF

ACF.Menu.RegisterPage({
	ID       = "acf_control_surface",
	Category = "#acf.menu.fun",
	Name     = "#acf.menu.control_surfaces",
	Icon     = "shape_rotate_clockwise",
	Order    = 2,

	Contexts = { Surface = "acf_control_surface" },

	Actions = {
		{ Bind = "left", Context = "Surface", Preview = true, Desc = "Spawn a new control surface, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Surface = Contexts.Surface

		Menu:AddTitle("#acf.menu.control_surfaces.settings")
		Menu:AddLabel("#acf.menu.control_surfaces.old")
		Menu:AddLabel("#acf.menu.control_surfaces.desc")
		Menu:AddPresets(Surface)

		Menu:AddField(Surface, "Kind")
		Menu:AddField(Surface, "Chord")
		Menu:AddField(Surface, "Span")

		local Width    = Menu:AddField(Surface, "Width")
		local FlapOnly = { Menu:AddField(Surface, "Thickness"), Menu:AddField(Surface, "Hinge") }

		Menu:AddField(Surface, "MaxDown")
		Menu:AddField(Surface, "MaxUp")
		Menu:AddField(Surface, "Rate")

		Menu:AddTitle("#acf.menu.control_surfaces.axes")
		Menu:AddLabel("#acf.menu.control_surfaces.axes_desc")
		Menu:AddField(Surface, "Pitch")
		Menu:AddField(Surface, "Roll")
		Menu:AddField(Surface, "Yaw")
		Menu:AddField(Surface, "Flaps")

		local Base    = Menu:AddCollapsible("#acf.menu.control_surfaces.info", nil, "icon16/shape_rotate_clockwise.png")
		local Preview = Base:AddModelPreview(ACF.AircraftModels.control_surface, true, "Primary")

		Preview:UpdateSettings({ FOV = 120, Height = 120, AngOffset = Angle(0, -90, 0) })
		Preview:UpdateModel(ACF.AircraftModels.control_surface)

		local function UpdatePreviewSize()
			if not IsValid(Preview) then return end

			local IsGrid = Surface:Get("Kind") == "GridFin"
			local Model  = IsGrid and ACF.AircraftModels.grid_fin or ACF.AircraftModels.control_surface

			if Preview.ACF_Model ~= Model then
				Preview.ACF_Model = Model
				Preview:UpdateModel(Model)
			end

			Preview:SetModelScale(Vector(Surface:Get("Chord"), Surface:Get("Span"), Surface:Get(IsGrid and "Width" or "Thickness")))

			if IsValid(Width) then Width:SetVisible(IsGrid) end

			for _, Panel in ipairs(FlapOnly) do
				if IsValid(Panel) then Panel:SetVisible(not IsGrid) end
			end

			Menu:InvalidateLayout()
		end

		Surface:OnChange("ControlSurfacePreview", nil, UpdatePreviewSize)
		UpdatePreviewSize()

		Base:AddLabel("#acf.menu.control_surfaces.info_desc")
	end,
})
