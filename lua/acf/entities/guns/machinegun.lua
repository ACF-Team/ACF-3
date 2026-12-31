local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.Machinegun", "ACF.Guns.BaseScalableGun", function(CLASS)
	CLASS.Name        		= "Machinegun"
	CLASS.ID		  		= "MG"
	CLASS.IsWeapon			= true
	CLASS.Description 		= "#acf.descs.weapons.mg"
	CLASS.Model       		= "models/machinegun/machinegun_20mm.mdl"
	CLASS.Sound       		= "acf_base/weapons/mg_fire4.mp3"
	CLASS.MuzzleFlash 		= "mg_muzzleflash_noscale"
	CLASS.IsAutomatic 		= true
	CLASS.IsBelted			= true
	CLASS.Spread      		= 0.16
	CLASS.Mass        		= 53
	CLASS.ScaleFactor 		= 1.0 -- Corrective factor to account for improperly scaled base models
	CLASS.CyclicCeilMult 	= 2 -- How high above base cyclic the gun can be set to
	CLASS.Round 			= {
		MaxLength  = 22, -- Relative to the Base caliber, in cm. 12.7x99mm and 14.5x114mm rounds run about 11 calibers
		PropLength = 13, -- Relative to the Base caliber, in cm. Reaches real energy of .50 M2 AP and 14.5mm B-32
		CaseScale  = 1.61, -- 12.7x99mm (.50 BMG): 20.4mm case over a 12.7mm projectile
	}
	CLASS.Preview 			= {
		Height = 60,
		FOV    = 60,
	}
	CLASS.CaliberLimits		= {
		Base = 20,
		Min  = 5.56,
		Max  = 15,
	}
	CLASS.Cyclic 			= {
		Min = 900,
		Max = 600,
	}
	CLASS.LimitConVar 		= {
		Name = "_acf_machinegun",
		Amount = 4,
		Text = "Maximum amount of ACF machine guns a player can create."
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 84.8,
		MassShare = 0.4,
		Start     = 10,
		End       = 50,
		Bones     = { "muzzle" },
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.3,
		Front     = -7,
		Rear      = -13,
		Bones     = { "breech_static" },
	}
	CLASS.CostScalar		= 0.48

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 84.8, Min = 55, Max = 115, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.7, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/machinegun/machinegun_20mm.mdl", "muzzle", Vector(53.05, 0, -0.11), Angle(0, 0, 90))

ACF.AddHitboxes("models/machinegun/machinegun_20mm.mdl", {
	Base = {
		Pos   = Vector(20.1, 0.2, -1.5),
		Scale = Vector(68, 2, 6),
	}
})
