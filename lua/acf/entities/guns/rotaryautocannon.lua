local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.RotaryAutocannon", "ACF.Guns.BaseScalableGun", function(CLASS)
	CLASS.Name        	= "Rotary Autocannon"
	CLASS.ID 			= "RAC"
	CLASS.IsWeapon		= true
	CLASS.Description 	= "#acf.descs.weapons.rac"
	CLASS.Model       	= "models/rotarycannon/kw/20mmrac.mdl"
	CLASS.MassCenter    = Vector(0, 0, 0)
	CLASS.Sound       	= "acf_base/weapons/mg_fire3.mp3"
	CLASS.MuzzleFlash 	= "mg_muzzleflash_noscale"
	CLASS.IsAutomatic 	= true
	CLASS.IsBelted		= true
	CLASS.Spread      	= 0.48
	CLASS.Mass        	= 212
	CLASS.Cyclic      	= {
		Min = 2000,
		Max = 2000,
	}
	CLASS.ScaleFactor 	= 1.0 -- Corrective factor to account for improperly scaled base models
	CLASS.Round 		= {
		MaxLength  = 20, -- Relative to the Base caliber, in cm. 30x173mm rounds run 290mm, 9.7 calibers
		PropLength = 12, -- Relative to the Base caliber, in cm. Reaches real energy of 20mm Mk149 and 30x173 PGU-14
		CaseScale  = 1.37, -- Sized so a 395g 30mm shot leaves at the GAU-8 PGU-14's 1013 m/s
	}
	CLASS.Preview 		= {
		Height = 90,
		FOV    = 60,
	}
	CLASS.CaliberLimits	= {
		Base = 20,
		Min  = 7.62,
		Max  = 37,
	}
	CLASS.LimitConVar 	= {
		Name = "_acf_rotaryautocannon",
		Amount = 1,
		LegacyDefault = 2,
		Text = "Maximum amount of ACF rotary auto cannons a player can create."
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 84.7,
		MassShare = 0.5,
		Start     = 14.5,
		End       = 51,
		Bones     = { "muzzle", "muzzle_static" },
		Direction = Vector(0, -1, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.3,
		Front     = 6,
		Rear      = -2.9,
		Bones     = { "breech_static" },
	}
	CLASS.CostScalar	= 3

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 84.7, Min = 50, Max = 110, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.6, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/rotarycannon/kw/20mmrac.mdl", "muzzle", Vector(59.6, 0, 1.74))

ACF.AddHitboxes("models/rotarycannon/kw/20mmrac.mdl", {
	Breech = {
		Pos       = Vector(1.7, 0, 0.1),
		Scale     = Vector(16, 9, 8),
		Sensitive = true
	},
	Barrel = {
		Pos   = Vector(35),
		Scale = Vector(50, 4, 4)
	}
})
