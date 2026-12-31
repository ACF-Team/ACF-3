local ACF     = ACF
ACF.Classes.DefineClass("ACF.Guns.Mortar", "ACF.Guns.BaseFieldGun", function(CLASS)
	CLASS.Name        	= "Mortar"
	CLASS.ID 			= "MO"
	CLASS.IsWeapon		= true
	CLASS.Description 	= "#acf.descs.weapons.mo"
	CLASS.Sound       	= "acf_base/weapons/mortar_new.mp3"
	CLASS.Model			= "models/mortar/mortar_120mm.mdl"
	CLASS.MuzzleFlash 	= "mortar_muzzleflash_noscale"
	CLASS.DefaultAmmo 	= "ACF.Ammunition.HE"
	CLASS.Spread      	= 0.72
	CLASS.Mass        	= 459
	CLASS.ScaleFactor 	= 0.84 -- Corrective factor to account for improperly scaled base models
	CLASS.Round = {
		MaxLength  = 70, -- Relative to the Base caliber, in cm. 81mm M374 bombs run 527mm, 6.5 calibers
		PropLength = 7, -- Relative to the Base caliber, in cm. Reaches real energy of 81mm M374 and 120mm M934
		CaseScale  = 1, -- Propellant rings sit under the fins, narrower than the projectile itself
	}
	CLASS.Preview 		= {
		Height = 80,
		FOV    = 65,
	}
	CLASS.CaliberLimits	= {
		Base = 120,
		Min  = 37,
		Max  = 280,
	}
	CLASS.BreechConfigs = {
		MeasuredCaliber = 28.0,
		Locations = {
			{Name = "Breech", LPos = Vector(-97.4919, 0, 0.015625), LAng = Angle(0, 0, 0), Width = 11.023622047244, Height = 11.023622047244},
			{Name = "Barrel", LPos = Vector(37.0706, 0, 0.015625), LAng = Angle(180, 0, 0), Width = 11.023622047244, Height = 11.023622047244},
		}
	}
	CLASS.FiresBombs	= true -- Its rounds have fins and no case
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 12.3,
		MassShare = 0.5,
		Start     = 2.2,
		End       = 15,
		Bones     = { "muzzle" },
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.35,
		Front     = -2.2,
		Rear      = -35,
		Bones     = { "breech_static" },
	}
	CLASS.CostScalar	= 0.348

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 12.3, Min = 10.7, Max = 25, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.6, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/mortar/mortar_120mm.mdl", "muzzle", Vector(24.02), Angle(0, 0, 90))

ACF.AddHitboxes("models/mortar/mortar_120mm.mdl", {
	Base = {
		Pos   = Vector(-15.4, 0.3),
		Scale = Vector(69, 10, 9)
	}
})
