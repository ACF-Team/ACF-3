-- Known missiles as settings of the custom missile, by the class names they had before they were converted
local ACF      = ACF
local Missiles = ACF.Missiles
local Designs  = {}
local MISSILE  = "ACF.Missiles.Procedural.Missile"

Missiles.Designs = Designs -- ID -> design

--- Adds a missile people can pick by name
--- @param ID string "Group.Name", the group is only for sorting
--- @param Data table { Name, Group, Description?, Caliber (mm), Length (cm), Propellant (0 to 1), BurnTime (s), Guidance?, AmmoType }
function Missiles.RegisterDesign(ID, Data)
	Data.ID = ID

	Designs[ID] = Data
end

--- Finds a design by its ID, with or without the group, or by the name its class had. Nil if there's none
function Missiles.GetDesign(ID)
	if not isstring(ID) then return end

	ID = ID:gsub("^ACF%.Missiles%.", "")

	if Designs[ID] then return Designs[ID] end

	for Key, Design in SortedPairs(Designs) do
		if Key:match("%.(.+)$") == ID then return Design end
	end
end

--- Turns serialized crate data into a crate of a design. Keeps the guidance, fuze and ammo types it already has
function Missiles.ApplyDesign(Data, Design)
	local Weapon   = istable(Data.Weapon) and Data.Weapon.Data or {}
	local AmmoType = Data.AmmoType

	if not istable(AmmoType) then AmmoType = { Type = AmmoType or Design.AmmoType, Data = { FillerRatio = 1 } } end

	-- Every kind of round the crate holds, older ones only have the ammo type
	for _, Round in ipairs({ AmmoType, unpack(Data.Rounds or {}) }) do
		Round.Data = Round.Data or {}

		Round.Data.RoundLength     = Design.Length
		Round.Data.PropellantScale = Design.Propellant
	end

	Data.AmmoType = AmmoType
	Data.Caliber  = Design.Caliber
	Data.Weapon   = {
		Type = MISSILE,
		Data = {
			Caliber  = Design.Caliber,
			BurnTime = Design.BurnTime,
			Guidance = Weapon.Guidance or { Type = Design.Guidance or "ACF.Missiles.Guidance.Dumb", Data = {} },
			Fuze     = Weapon.Fuze,
		}
	}

	return Data
end

do -- MARK: Air-To-Air Missiles
	local Group = "Air-To-Air Missiles"

	Missiles.RegisterDesign("AirToAir.AIM-120", {
		Name = "AIM-120 AMRAAM", Group = Group, Description = "#acf.descs.missiles.airtoair_aim_120",
		Caliber = 180, Length = 370, Propellant = 0.85, BurnTime = 1.27, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.ActiveRadar",
	})
	Missiles.RegisterDesign("AirToAir.AIM-7", {
		Name = "AIM-7 Sparrow", Group = Group, Description = "#acf.descs.missiles.airtoair_aim_7",
		Caliber = 200, Length = 370, Propellant = 0.7, BurnTime = 0.52, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.SemiActiveRadar",
	})
	Missiles.RegisterDesign("AirToAir.AIM-9", {
		Name = "AIM-9 Sidewinder", Group = Group, Description = "#acf.descs.missiles.airtoair_aim_9",
		Caliber = 127, Length = 289, Propellant = 0.82, BurnTime = 0.95, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Infrared",
	})
	Missiles.RegisterDesign("AirToAir.AIM-54", {
		Name = "AIM-54 Phoenix", Group = Group, Description = "#acf.descs.missiles.airtoair_aim_54",
		Caliber = 380, Length = 400, Propellant = 0.69, BurnTime = 1.17, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.ActiveRadar",
	})
end

do -- MARK: Surface-To-Air Missiles
	local Group = "Surface-To-Air Missiles"

	Missiles.RegisterDesign("SurfaceToAir.FIM-92", {
		Name = "FIM-92 Stinger", Group = Group, Description = "#acf.descs.missiles.surfacetoair_fim_92",
		Caliber = 70, Length = 152, Propellant = 0.83, BurnTime = 0.96, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Infrared",
	})
	Missiles.RegisterDesign("SurfaceToAir.Strela-1", {
		Name = "9M31 Strela-1", Group = Group, Description = "#acf.descs.missiles.surfacetoair_strela_1",
		Caliber = 120, Length = 180, Propellant = 0.75, BurnTime = 0.59, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Infrared",
	})
end

do -- MARK: Anti-Tank Guided Missiles
	local Group = "Anti-Tank Guided Missiles"

	Missiles.RegisterDesign("AntiTankGuided.AGM-114", {
		Name = "AGM-114 Hellfire", Group = Group, Description = "#acf.descs.missiles.antitankguided_agm_114",
		Caliber = 180, Length = 160, Propellant = 0.69, BurnTime = 1.59, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.Laser",
	})
	Missiles.RegisterDesign("AntiTankGuided.AT-2", {
		Name = "9M17 Fleyta", Group = Group, Description = "#acf.descs.missiles.antitankguided_at_2",
		Caliber = 148, Length = 116, Propellant = 0.44, BurnTime = 1.03, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.RadioSACLOS",
	})
	Missiles.RegisterDesign("AntiTankGuided.AT-3", {
		Name = "9M14 Malyutka", Group = Group, Description = "#acf.descs.missiles.antitankguided_at_3",
		Caliber = 125, Length = 86, Propellant = 0.54, BurnTime = 5.48, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.WireMCLOS",
	})
	Missiles.RegisterDesign("AntiTankGuided.BGM-71E", {
		Name = "BGM-71E TOW", Group = Group, Description = "#acf.descs.missiles.antitankguided_bgm_71e",
		Caliber = 152, Length = 117, Propellant = 0.55, BurnTime = 1.5, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.WireSACLOS",
	})
	Missiles.RegisterDesign("AntiTankGuided.9M133", {
		Name = "9M133 Kornet", Group = Group, Description = "#acf.descs.missiles.antitankguided_9m133",
		Caliber = 152, Length = 120, Propellant = 0.58, BurnTime = 2.41, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.Laser",
	})
	Missiles.RegisterDesign("AntiTankGuided.Ataka", {
		Name = "9M120 Ataka", Group = Group, Description = "#acf.descs.missiles.antitankguided_ataka",
		Caliber = 130, Length = 183, Propellant = 0.86, BurnTime = 1.07, AmmoType = "ACF.Ammunition.HEAT", Guidance = "ACF.Missiles.Guidance.RadioSACLOS",
	})
end

do -- MARK: Anti-Radiation Missiles
	local Group = "Anti-Radiation Missiles"

	Missiles.RegisterDesign("AntiRadiation.AGM-45", {
		Name = "AGM-45 Shrike", Group = Group, Description = "#acf.descs.missiles.antiradiation_agm_45",
		Caliber = 203, Length = 305, Propellant = 0.84, BurnTime = 1.62, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.AntiRadiation",
	})
	Missiles.RegisterDesign("AntiRadiation.AGM-122", {
		Name = "AGM-122 Sidearm", Group = Group, Description = "#acf.descs.missiles.antiradiation_agm_122",
		Caliber = 127, Length = 287, Propellant = 0.79, BurnTime = 0.95, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.AntiRadiation",
	})
end

do -- MARK: Guided Bomb Units
	local Group = "Guided Bomb Units"

	Missiles.RegisterDesign("GuidedBomb.Walleye", {
		Name = "AGM-62 Walleye", Group = Group, Description = "#acf.descs.missiles.guidedbomb_walleye",
		Caliber = 318, Length = 345, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.RadioMCLOS",
	})
	Missiles.RegisterDesign("GuidedBomb.909kg", {
		Name = "909kg GBU-10 Paveway II", Group = Group, Description = "#acf.descs.missiles.guidedbomb_909kg",
		Caliber = 460, Length = 320, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Laser",
	})
	Missiles.RegisterDesign("GuidedBomb.227kg", {
		Name = "227kg GBU-12 Paveway II", Group = Group, Description = "#acf.descs.missiles.guidedbomb_227kg",
		Caliber = 273, Length = 220, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Laser",
	})
	Missiles.RegisterDesign("GuidedBomb.454kg", {
		Name = "454kg GBU-16 Paveway II", Group = Group, Description = "#acf.descs.missiles.guidedbomb_454kg",
		Caliber = 360, Length = 250, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE", Guidance = "ACF.Missiles.Guidance.Laser",
	})
end

do -- MARK: Free Falling Bombs
	local Group = "Free Falling Bombs"

	Missiles.RegisterDesign("FreeFallingBomb.50kg", {
		Name = "50kg Free Falling Bomb", Group = Group, Description = "#acf.descs.missiles.freefallingbomb_50kg",
		Caliber = 200, Length = 109, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FreeFallingBomb.250kg", {
		Name = "250kg Free Falling Bomb", Group = Group, Description = "#acf.descs.missiles.freefallingbomb_250kg",
		Caliber = 325, Length = 145, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FreeFallingBomb.500kg", {
		Name = "500kg Free Falling Bomb", Group = Group, Description = "#acf.descs.missiles.freefallingbomb_500kg",
		Caliber = 400, Length = 240, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FreeFallingBomb.1000kg", {
		Name = "1000kg Free Falling Bomb", Group = Group, Description = "#acf.descs.missiles.freefallingbomb_1000kg",
		Caliber = 500, Length = 270, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FreeFallingBomb.100kg", {
		Name = "100kg Free Falling Bomb", Group = Group, Description = "#acf.descs.missiles.freefallingbomb_100kg",
		Caliber = 273, Length = 106, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
end

do -- MARK: Gliding Bombs
	local Group = "Gliding Bombs"

	Missiles.RegisterDesign("GlidingBomb.100kg", {
		Name = "100kg Glide Bomb", Group = Group, Description = "#acf.descs.missiles.glidingbomb_100kg",
		Caliber = 250, Length = 100, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("GlidingBomb.250kg", {
		Name = "250kg Glide Bomb", Group = Group, Description = "#acf.descs.missiles.glidingbomb_250kg",
		Caliber = 320, Length = 150, Propellant = 0, BurnTime = 2, AmmoType = "ACF.Ammunition.HE",
	})
end

do -- MARK: Unguided Aerial Rockets
	local Group = "Unguided Aerial Rockets"

	Missiles.RegisterDesign("UnguidedRocket.HVAR", {
		Name = "HVAR Rocket", Group = Group, Description = "#acf.descs.missiles.unguidedrocket_hvar",
		Caliber = 127, Length = 173, Propellant = 0.95, BurnTime = 0.84, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("UnguidedRocket.SPG-9", {
		Name = "SPG-9 Rocket", Group = Group, Description = "#acf.descs.missiles.unguidedrocket_spg_9",
		Caliber = 73, Length = 100, Propellant = 0.75, BurnTime = 0.3, AmmoType = "ACF.Ammunition.HEAT",
	})
	Missiles.RegisterDesign("UnguidedRocket.RW61", {
		Name = "Raketenwerfer 61", Group = Group, Description = "#acf.descs.missiles.unguidedrocket_rw61",
		Caliber = 380, Length = 150, Propellant = 0.52, BurnTime = 2.03, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("UnguidedRocket.S-24", {
		Name = "S-24 Rocket", Group = Group, Description = "#acf.descs.missiles.unguidedrocket_s_24",
		Caliber = 240, Length = 233, Propellant = 0.64, BurnTime = 1.04, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("UnguidedRocket.RS82", {
		Name = "RS-82 Rocket", Group = Group, Description = "#acf.descs.missiles.unguidedrocket_rs82",
		Caliber = 82, Length = 60, Propellant = 0.55, BurnTime = 0.84, AmmoType = "ACF.Ammunition.HE",
	})
end

do -- MARK: Folding-Fin Aerial Rockets
	local Group = "Folding-Fin Aerial Rockets"

	Missiles.RegisterDesign("FoldingFinRocket.40mm", {
		Name = "40mm Pod Rocket", Group = Group, Description = "#acf.descs.missiles.foldingfinrocket_40mm",
		Caliber = 40, Length = 60, Propellant = 0.79, BurnTime = 0.3, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FoldingFinRocket.70mm", {
		Name = "70mm Pod Rocket", Group = Group, Description = "#acf.descs.missiles.foldingfinrocket_70mm",
		Caliber = 70, Length = 106, Propellant = 0.9, BurnTime = 1.8, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FoldingFinRocket.Zuni", {
		Name = "127mm Pod Rocket", Group = Group, Description = "#acf.descs.missiles.foldingfinrocket_zuni",
		Caliber = 127, Length = 200, Propellant = 0.85, BurnTime = 1.37, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FoldingFinRocket.57mm", {
		Name = "57mm Pod Rocket", Group = Group, Description = "#acf.descs.missiles.foldingfinrocket_57mm",
		Caliber = 57, Length = 85, Propellant = 0.92, BurnTime = 0.79, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("FoldingFinRocket.80mm", {
		Name = "80mm Rocket Pod", Group = Group, Description = "#acf.descs.missiles.foldingfinrocket_80mm",
		Caliber = 80, Length = 127, Propellant = 0.94, BurnTime = 1.36, AmmoType = "ACF.Ammunition.HE",
	})
end

do -- MARK: Artillery Rockets
	local Group = "Artillery Rockets"

	Missiles.RegisterDesign("Artillery.Type63", {
		Name = "Type 63 Rocket", Group = Group, Description = "#acf.descs.missiles.artillery_type63",
		Caliber = 107, Length = 80, Propellant = 0.31, BurnTime = 1.12, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("Artillery.SAKR-10", {
		Name = "SAKR-10 Rocket", Group = Group, Description = "#acf.descs.missiles.artillery_sakr_10",
		Caliber = 122, Length = 287, Propellant = 0.67, BurnTime = 0.88, AmmoType = "ACF.Ammunition.HE",
	})
	Missiles.RegisterDesign("Artillery.SS-40", {
		Name = "SS-40 Rocket", Group = Group, Description = "#acf.descs.missiles.artillery_ss_40",
		Caliber = 180, Length = 370, Propellant = 0.6, BurnTime = 0.72, AmmoType = "ACF.Ammunition.HE",
	})
end
