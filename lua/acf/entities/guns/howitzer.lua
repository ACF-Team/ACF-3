local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.Howitzer", "ACF.Guns.BaseFieldGun", function(CLASS)
	CLASS.Name        	= "Howitzer"
	CLASS.ID 			= "HW"
	CLASS.IsWeapon		= true
	CLASS.Description 	= "#acf.descs.weapons.hw"
	CLASS.Sound       	= "acf_base/weapons/howitzer_new2.mp3"
	CLASS.Model       	= "models/howitzer/howitzer_105mm.mdl"
	CLASS.MassCenter    = Vector(0, 0, 0)
	CLASS.MuzzleFlash 	= "howie_muzzleflash_noscale"
	CLASS.Mass        	= 860
	CLASS.Spread      	= 0.1
	CLASS.ScaleFactor 	= 0.84 -- Corrective factor to account for improperly scaled base models
	CLASS.Round 		= {
		MaxLength  = 90,
		-- 0.471 of MaxLength, from the 105mm M1 case
		PropLength = 42.39,
		Efficiency = 0.65,
		CaseScale  = 1, -- Bagged charges rather than a case, so nothing wider than the projectile
	}
	CLASS.Preview 		= {
		FOV = 65,
	}
	CLASS.CaliberLimits	= {
		Base = 105,
		Min  = 75,
		Max  = 203,
	}
	CLASS.BreechConfigs = {
		MeasuredCaliber = 20.3,
		Locations = {
			{Name = "Breech", LPos = Vector(-47.538, 0, -1.35938), LAng = Angle(0, 0, 0), Width = 7.992125984252, Height = 7.992125984252},
		}
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 26.5,
		MassShare = 0.5,
		Start     = 25,
		End       = 99,
		Bones     = { "muzzle" },
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.25,
		Front     = -3,
		Rear      = -17.4,
		Bones     = { "breech", "breech_static", "slider", "loadingtray1", "loadingtray2" },
	}
	CLASS.CostScalar	= 0.384

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 26.5, Min = 18, Max = 52, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.75, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/howitzer/howitzer_105mm.mdl", "muzzle", Vector(101.08, 0, -1.08))

ACF.AddHitboxes("models/howitzer/howitzer_105mm.mdl", {
	Breech = {
		Pos       = Vector(-8, 0, -0.8),
		Scale     = Vector(47, 11.25, 9.5),
		Sensitive = true
	},
	Barrel = {
		Pos   = Vector(58.5, 0, -0.7),
		Scale = Vector(86, 6, 6)
	}
})
