local ACF = ACF

ACF.Classes.DefineClass("ACF.Guns.Autocannon", "ACF.Guns.BaseScalableGun", function(CLASS)
	CLASS.Name        		= "Autocannon"
	CLASS.ID		 	 	= "AC"
	CLASS.IsWeapon			= true
	CLASS.Description 		= "#acf.descs.weapons.ac"
	CLASS.Model       		= "models/autocannon/autocannon_50mm.mdl"
	CLASS.Sound       		= "acf_base/weapons/ac_fire4.mp3"
	CLASS.MuzzleFlash 		= "auto_muzzleflash_noscale"
	CLASS.IsAutomatic 		= true
	CLASS.IsBelted			= true
	CLASS.Mass        		= 1953 -- Relative to the model's volume
	CLASS.Spread      		= 0.2
	CLASS.ScaleFactor 		= 0.86 -- Corrective factor to account for improperly scaled base models
	CLASS.CyclicCeilMult 	= 2 -- How high above base cyclic the gun can be set to
	CLASS.Round 			= {
		MaxLength  = 55, -- Relative to the Base caliber, in cm, fits 35x228mm
		PropLength = 35, -- Relative to the Base caliber, in cm, reaches real 25 to 35mm energies
		CaseScale  = 1.37, -- 35x228mm (Bushmaster III): 48mm case over a 35mm projectile
	}
	CLASS.Preview			= {
		Height = 80,
		FOV    = 60,
	}
	CLASS.CaliberLimits		= {
		Base = 50,
		Min  = 20,
		Max  = 60,
	}
	CLASS.Cyclic 			= {
		Min = 250,
		Max = 150,
	}
	CLASS.LimitConVar 		= {
		Name = "_acf_autocannon",
		Amount = 2,
		LegacyDefault = 4,
		Text = "Maximum amount of ACF auto cannons a player can create."
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 65.2,
		MassShare = 0.4,
		Start     = 58,
		End       = 118,
		Bones     = { "muzzle", "muzzle_static" },
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.35,
		Front     = 10,
		Rear      = -6.5,
		Bones     = { "breech", "breech_static", "breech_drum" },
	}
	CLASS.CostScalar		= 0.9

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 65.2, Min = 45, Max = 90, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.6, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachment("models/autocannon/autocannon_50mm.mdl", "muzzle", Vector(120), Angle(0, 0, 180))

ACF.AddHitboxes("models/autocannon/autocannon_50mm.mdl", {
	Breech = {
		Pos       = Vector(-3, 0, -1.6),
		Scale     = Vector(52, 15, 19),
		Sensitive = true,
	},
	Barrel = {
		Pos   = Vector(65),
		Scale = Vector(83, 5, 5),
	}
})
