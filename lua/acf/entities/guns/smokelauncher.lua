local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.SmokeLauncher", "ACF.Guns.BaseScalableGun", function(CLASS)
	CLASS.Name        	= "Smoke Launcher"
	CLASS.ID 			= "SL"
	CLASS.IsWeapon		= true
	CLASS.IsCountermeasure = true
	CLASS.Description 	= "#acf.descs.weapons.sl"
	CLASS.Sound       	= "acf_base/weapons/smoke_launch.mp3"
	CLASS.Model       	= "models/launcher/40mmsl.mdl"
	CLASS.MuzzleFlash 	= "gl_muzzleflash_noscale"
	CLASS.Cleanup     	= "acf_smokelauncher"
	CLASS.DefaultAmmo 	= "ACF.Ammunition.SM"
	CLASS.Spread      	= 0.32
	CLASS.Mass        	= 3.77
	-- Manually loaded like a cannon: no cyclic rate, no magazine. Reload time keys off the loaded round.
	CLASS.ScaleFactor 	= 0.96 -- Corrective factor to account for improperly scaled base models
	CLASS.LimitConVar 	= {
		Name = "_acf_smokelauncher",
		Amount = 12,
		LegacyDefault = 10,
		Text = "Maximum amount of ACF smoke launchers a player can create."
	}
	CLASS.Round 		= {
		MaxLength  = 17.5,
		PropLength = 0.05,
		CaseScale  = 1, -- Countermeasure, no meaningful propellant case
	}
	CLASS.Preview 		= {
		FOV = 75,
	}
	CLASS.CaliberLimits	= {
		Base = 40,
		Min  = 40,
		Max  = 81,
	}
	CLASS.BreechConfigs = {
		MeasuredCaliber = 8.1,
		Locations = {
			{Name = "Breech", LPos = Vector(-7.09631, 0, -0.180664), LAng = Angle(0, 0, 0), Width = 3.1889763779528, Height = 3.1889763779528},
			{Name = "Barrel", LPos = Vector(9.8606, 0, -0.182617), LAng = Angle(180, 0, 0), Width = 3.1889763779528, Height = 3.1889763779528},
		}
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 5.4,
		MassShare = 0.4,
		Start     = 2.5,
		End       = 3.4,
		Bones     = { "muzzle" },
		Direction = Vector(0, 1, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.3,
		Front     = -1,
		Rear      = -3.2,
		Bones     = { "breech_static" },
	}
	CLASS.CostScalar	= 0.024

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 5.4, Min = 5.1, Max = 12, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.85, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/launcher/40mmsl.mdl", "muzzle", Vector(5), Angle(0, 0, 180))

ACF.AddHitboxes("models/launcher/40mmsl.mdl", {
	Base = {
		Pos   = Vector(0.7, 0, -0.1),
		Scale = Vector(8, 3, 2)
	}
})
