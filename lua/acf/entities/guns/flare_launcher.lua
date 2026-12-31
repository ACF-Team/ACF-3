local ACF     = ACF

ACF.Classes.DefineClass("ACF.Guns.FlareLauncher", "ACF.Guns.BaseGun", function(CLASS)
	CLASS.Name        	= "Flare Launcher"
	CLASS.ID          	= "FGL"
	CLASS.IsWeapon		= true
	CLASS.IsCountermeasure = true
	CLASS.Model       	= "models/missiles/blackjellypod.mdl"
	CLASS.Description 	= "#acf.descs.guns.flarelauncher"
	CLASS.MuzzleFlash 	= "gl_muzzleflash_noscale"
	CLASS.ROFMod      	= 0.6
	CLASS.Spread      	= 1.5
	CLASS.CaliberLimits	= {
		Base = 40,
		Min  = 40,
		Max  = 40,
	}
	CLASS.CostScalar  = 0.15 -- 6 points at the fixed 40mm caliber
	CLASS.Sound       	= "acf_missiles/missiles/flare_launch.mp3"
	CLASS.Cleanup     	= "acf_flarelauncher"
	CLASS.Blacklist   	= {
		["ACF.Ammunition.AP"] = true,
		["ACF.Ammunition.APHE"] = true,
		["ACF.Ammunition.FL"] = true,
		["ACF.Ammunition.HE"] = true,
		["ACF.Ammunition.HEAT"] = true,
		["ACF.Ammunition.HP"] = true,
		["ACF.Ammunition.SM"] = true
	}
	CLASS.DefaultAmmo 	= "ACF.Ammunition.FLR"
	CLASS.Barrel		= { -- See launchers/barrels_sh.lua
		Length    = 9.7,
		MassShare = 0.3,
		Start     = 0,
		End       = 5,
		Bones     = { "muzzle" },
		Direction = Vector(1, 0, 0),
	}
	CLASS.Breech		= {
		MassShare = 0.3,
		Front     = -1,
		Rear      = -5,
		Bones     = { "breech_static" },
	}
	CLASS.LimitConVar 	= {
		Name = "_acf_flarelauncher",
		Amount = 4,
		Text = "Maximum amount of ACF Flare Launchers a player can create."
	}

	MENU_FIELD("Number", "BarrelLength", {Title = "#acf.menu.weapons.barrel_length", Default = 9.7, Min = 7.8, Max = 13, Decimals = 1}) -- in calibers
	MENU_FIELD("Number", "BreechLength", {Title = "#acf.menu.weapons.breech_length", Default = 1, Min = 0.67, Max = 1, Decimals = 2}) -- share of the longest round, flares are never shorter
end)

ACF.Classes.DefineClass("ACF.Guns.40mmFlareLauncher", "ACF.Guns.FlareLauncher", function(CLASS)
	CLASS.Name				= "40mm Flare Launcher"
	CLASS.ID				= "40mmFGL"
	CLASS.IsWeaponOption	= true
	CLASS.Description		= "#acf.descs.guns.40mmflarelauncher"
	CLASS.Model				= "models/missiles/blackjellypod.mdl"
	CLASS.Caliber			= 40
	CLASS.Mass				= 75
	CLASS.Year				= 1970
	CLASS.MagSize			= 30
	CLASS.MagReload			= 10
	CLASS.Cyclic			= 300
	CLASS.Round 			= {
		MaxLength  				= 9,
		PropLength 				= 0.025,
		CaseScale  = 1, -- Countermeasure, no meaningful propellant case
	}
	CLASS.Preview 			= {
		FOV = 115,
	}
end)

ACF.SetCustomAttachment("models/missiles/blackjellypod.mdl", "muzzle", Vector(6, 0, 3.2))

cleanup.Register("acf_flarelauncher")

if SERVER then return end

language.Add("Cleanup_acf_flarelauncher", "ACF Flare Launchers")
language.Add("Cleaned_acf_flarelauncher", "Cleaned up all ACF Flare Launchers")
language.Add("SBoxLimit__acf_flarelauncher", "You've reached the ACF Flare Launcher limit!")