ACF.Classes.DefineClass("ACF.Guns.BaseFieldGun", "ACF.Guns.BaseScalableGun", function(CLASS)
	-- Like missiles, these are set on the crate's weapon and the gun's own go unused
	MENU_FIELD("ACF.Missiles.Guidance", "Guidance", {Title = "#acf.menu.fields.missiles.guidance", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.Missiles.Guidance.Dumb"})
	MENU_FIELD("ACF.Missiles.Fuze",     "Fuze",     {Title = "#acf.menu.fields.missiles.fuze", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.Missiles.Fuze.Contact"})

	CLASS.GuidanceTakesSpace = true -- Its volume comes out of the round's length

	CLASS.Guidances   = { ["ACF.Missiles.Guidance.Dumb"] = true, ["ACF.Missiles.Guidance.Laser"] = true, ["ACF.Missiles.Guidance.GPSGuided"] = true }
	CLASS.Fuzes       = { ["ACF.Missiles.Fuze.Contact"] = true, ["ACF.Missiles.Fuze.Timed"] = true, ["ACF.Missiles.Fuze.Optical"] = true }
	CLASS.GuidedRound = { -- How a round steers when it has guidance
		Navigation      = "ACF.Missiles.Navigation.PN",
		ViewCone        = 20, -- in degrees
		GLimit          = 12,
		MaxAgilitySpeed = 100, -- in m/s, slower than this it turns worse
	}
end)
