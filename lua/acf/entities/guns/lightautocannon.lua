local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.LightAutocannon", "ACF.Guns.BaseScalableGun", function(CLASS)
	CLASS.Name        		= "Light Autocannon"
	CLASS.ID				= "LAC"
	CLASS.IsWeapon			= true
	CLASS.Description 		= "#acf.descs.weapons.lac"
	CLASS.Model       		= "models/machinegun/machinegun_40mm_compact.mdl"
	CLASS.Sound       		= "acf_base/weapons/mg_fire3.mp3"
	CLASS.MuzzleFlash 		= "mg_muzzleflash_noscale"
	CLASS.IsAutomatic 		= true
	CLASS.IsBelted			= true
	CLASS.Mass        		= 301
	CLASS.Spread      		= 0.48
	CLASS.ScaleFactor 		= 0.81 -- Corrective factor to account for improperly scaled base models
	CLASS.CyclicCeilMult 	= 2 -- How high above base cyclic the gun can be set to
	CLASS.Round 			= {
		MaxLength  = 32,
		PropLength = 20,
		CaseScale  = 1.08, -- 30x90mm (MK 108): 32.3mm case over a 30mm projectile
	}
	CLASS.LongBarrel 		= {
		Index    = 2,
		Submodel = 4,
		NewPos   = "muzzle2",
	}
	CLASS.Preview 			= {
		Height = 100,
		FOV    = 60,
	}
	CLASS.CaliberLimits		= {
		Base = 40,
		Min  = 20,
		Max  = 57,
	}
	CLASS.Cyclic 		= {
		Min = 600,
		Max = 230,
	}
	CLASS.LimitConVar 		= {
		Name = "_acf_lightautocannon",
		Amount = 2,
		LegacyDefault = 4,
		Text = "Maximum amount of ACF light auto cannons a player can create."
	}
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 34.8,
		MassShare = 0.3,
		Start     = 41,
		End       = 51,
		Bones     = { "muzzle", "barrel" }, -- The attachments are on the second
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.3,
		Front     = -1.5,
		Rear      = -13,
		Bones     = { "breech_static" },
	}
	CLASS.CostScalar		= 0.6

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 34.8, Min = 31, Max = 70, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.7, Max = 1, Decimals = 2}) -- share of the longest round
end)

ACF.SetCustomAttachments("models/machinegun/machinegun_40mm_compact.mdl", {
	{ Name = "muzzle", Pos = Vector(51.04, -0.03), Ang = Angle(0, 0, 90) },
	{ Name = "muzzle2", Pos = Vector(115.39, -0.25), Ang = Angle(0, 0, 90) },
})

ACF.AddHitboxes("models/machinegun/machinegun_40mm_compact.mdl", {
	Base = {
		Pos   = Vector(17.5),
		Scale = Vector(68, 5, 10)
	}
})
