ACF.Classes.DefineClass("ACF.Guns.SmokeDischarger", "ACF.Guns.BaseGun", function(CLASS)
	CLASS.Name             = "Smoke Discharger"
	CLASS.ID               = "SD"
	CLASS.IsWeapon         = true
	CLASS.IsCountermeasure = true
	CLASS.Description      = "#acf.descs.guns.smokedischarger"
	CLASS.Model            = "models/missiles/launcher7_40mm.mdl"
	CLASS.Sound            = "acf_base/weapons/smoke_launch.mp3"
	CLASS.MuzzleFlash      = "gl_muzzleflash_noscale"
	CLASS.Cleanup          = "acf_smokelauncher"
	CLASS.DefaultAmmo      = "ACF.Ammunition.SM"
	CLASS.Spread           = 0.32
	CLASS.CostScalar       = 0.168 -- 7 smoke launchers
	CLASS.CaliberLimits    = {
		Base = 40,
		Min  = 40,
		Max  = 40,
	}
	CLASS.Blacklist = {
		["ACF.Ammunition.AP"]   = true,
		["ACF.Ammunition.APHE"] = true,
		["ACF.Ammunition.FL"]   = true,
		["ACF.Ammunition.FLR"]  = true,
		["ACF.Ammunition.HE"]   = true,
		["ACF.Ammunition.HEAT"] = true,
		["ACF.Ammunition.HP"]   = true,
	}
	CLASS.LimitConVar = { -- Shared with smoke launchers
		Name          = "_acf_smokelauncher",
		Amount        = 12,
		LegacyDefault = 10,
		Text          = "Maximum amount of ACF smoke launchers a player can create."
	}
end)

ACF.Classes.DefineClass("ACF.Guns.7x40mmSmokeDischarger", "ACF.Guns.SmokeDischarger", function(CLASS)
	CLASS.Name           = "7x 40mm Smoke Discharger"
	CLASS.ID             = "7x40mmSD"
	CLASS.IsWeaponOption = true
	CLASS.Description    = "#acf.descs.guns.7x40mmsmokedischarger"
	CLASS.Caliber        = 40
	CLASS.Mass           = 26
	CLASS.Year           = 1970
	CLASS.MagSize        = 7
	CLASS.MagReload      = 10
	CLASS.Cyclic         = 240
	CLASS.Round          = {
		MaxLength  = 17.5,
		PropLength = 0.05,
		CaseScale  = 1, -- Countermeasure, no meaningful propellant case
	}
	CLASS.Preview = {
		FOV = 77,
	}

	-- See launchers/tubes_sv.lua. Fanned out so a salvo makes a wide screen, from right to left
	CLASS.Tubes = {
		{ Position = Vector(15.5, -2, 0),     Angle = Angle(0, -15, 0) },
		{ Position = Vector(15.5, -1, -1.73), Angle = Angle(0, -10, 0) },
		{ Position = Vector(15.5, -1, 1.74),  Angle = Angle(0, -5, 0) },
		{ Position = Vector(15.5, 0, 0),      Angle = Angle(0, 0, 0) },
		{ Position = Vector(15.5, 1, -1.73),  Angle = Angle(0, 5, 0) },
		{ Position = Vector(15.5, 1, 1.74),   Angle = Angle(0, 10, 0) },
		{ Position = Vector(15.5, 2, 0),      Angle = Angle(0, 15, 0) },
	}
end)
