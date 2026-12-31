local ACF         = ACF
local Classes     = ACF.Classes
local Projectiles = ACF.Projectiles

-- Every motor burns the same propellant, so thrust only depends on how much there is and how long it lasts
local FuelConsumption = 0.018 -- in g/s/f
local GuidanceDensity = 1.5 -- in kg/l
local SkinThickness   = 0.2 -- in cm

Classes.DefineClass("ACF.Missiles.Procedural", "ACF.Missiles.BaseMissile", function(CLASS)
	CLASS.Name			= "Custom Missiles"
	CLASS.ID 			= "CUSTOM"
	CLASS.Description	= "#acf.descs.missiles.procedural"
	CLASS.Sound			= "acf_missiles/missiles/missile_rocket.mp3"
	CLASS.Effect		= "Rocket Motor"
	CLASS.Spread		= 1
	CLASS.Blacklist		= { ["ACF.Ammunition.FL"] = true }
	CLASS.LimitConVar 	= {
		Name = "_acfm_custom",
		Amount = 16,
		Text = "Maximum number of custom missiles that can be loaded at once. Differentiates from the acf_rack limit."
	}
end)

-- A missile made from its caliber, length, guidance, warhead and motor. Length and the split between
-- warhead and motor are the round's own RoundLength and PropellantScale
Classes.DefineClass("ACF.Missiles.Procedural.Missile", "ACF.Missiles.Procedural", function(CLASS, BASE)
	CLASS.Name			= "Custom Missile"
	CLASS.ID			= "CustomMissile"
	CLASS.Description	= "#acf.descs.missiles.procedural_missile"
	CLASS.IsScalable	= true
	CLASS.CaliberLimits	= { Base = 100, Min = 40, Max = 400 }
	CLASS.Year			= 1950
	CLASS.Navigation	= "ACF.Missiles.Navigation.PN"
	CLASS.SeekCone		= 10
	CLASS.ViewCone		= 30
	CLASS.ArmDelay		= 0.2
	CLASS.HitDeviate	= true

	CLASS.GuidanceTakesSpace = true

	CLASS.Guidances = {
		["ACF.Missiles.Guidance.Dumb"]            = true,
		["ACF.Missiles.Guidance.RadioMCLOS"]      = true,
		["ACF.Missiles.Guidance.RadioSACLOS"]     = true,
		["ACF.Missiles.Guidance.WireMCLOS"]       = true,
		["ACF.Missiles.Guidance.WireSACLOS"]      = true,
		["ACF.Missiles.Guidance.Laser"]           = true,
		["ACF.Missiles.Guidance.GPSGuided"]       = true,
		["ACF.Missiles.Guidance.Infrared"]        = true,
		["ACF.Missiles.Guidance.AntiRadiation"]   = true,
		["ACF.Missiles.Guidance.AntiMissile"]     = true,
		["ACF.Missiles.Guidance.SemiActiveRadar"] = true,
		["ACF.Missiles.Guidance.ActiveRadar"]     = true,
	}
	CLASS.Fuzes = {
		["ACF.Missiles.Fuze.Contact"]  = true,
		["ACF.Missiles.Fuze.Timed"]    = true,
		["ACF.Missiles.Fuze.Optical"]  = true,
		["ACF.Missiles.Fuze.Radio"]    = true,
		["ACF.Missiles.Fuze.Altitude"] = true,
	}

	-- Lengths of the base caliber in cm, the instance's own Round has the rest
	CLASS.Round = { MaxLength = 250, PropLength = 250, LengthLimit = 400, CaseScale = 1, DefaultLength = 150, DefaultPropellant = 0.6 }

	MENU_FIELD("Number", "Caliber",  {Title = "#acf.menu.caliber", Default = 100})
	MENU_FIELD("Number", "BurnTime", {Title = "#acf.menu.missiles.burn_time", Default = 2, Min = 0.3, Max = 10, Decimals = 2}) -- in seconds

	function CLASS:VerifyData()
		local Limits = self.CaliberLimits

		self.Caliber = math.Clamp(self.Caliber or Limits.Base, Limits.Min, Limits.Max)
	end

	function CLASS:WeaponEquals(Other)
		return BASE.WeaponEquals(self, Other) and self.Caliber == Other.Caliber
	end

	--- Whether it's no bigger than what the rack was made for
	function CLASS:FitsRack(Rack)
		local Limits = ACF.GetRackLimits(Rack)
		if not Limits then return false, "Custom missiles are not compatible with " .. Rack.Name .. "!" end

		if self.Length > Limits.Length then
			return false, ("Missiles can't be longer than %s cm to be loaded into %s"):format(Limits.Length, Rack.Name)
		end

		-- Tubes ask for their exact caliber instead
		if not Rack.Caliber and self.Caliber > Limits.Diameter then
			return false, ("Missiles can't be wider than %s mm to be loaded into %s"):format(Limits.Diameter, Rack.Name)
		end

		return true
	end

	function CLASS:GetBodySize()
		return self.Length / ACF.InchToCm, self.Caliber * ACF.MmToInch
	end

	--- Works out everything the fixed missiles have written down
	function CLASS:UpdateStats(Data)
		local Diameter  = Data.Caliber
		local Length    = Data.RoundLength
		local PropMass  = Data.PropMass
		local Area      = math.pi * (Diameter * 0.5) ^ 2
		local Skin      = math.pi * Diameter * Length * SkinThickness * ACF.AluminumDensity
		local InertMass = Skin + self.Guidance.Volume * GuidanceDensity
		local Mass      = Data.ProjMass + PropMass + InertMass
		local IsGuided  = self.Guidance.Volume > 0
		local TurnRate  = math.min(7500 / Length, 90) -- in deg/s, short missiles are the nimble ones
		local Inertia   = (3 * self.Caliber ^ 2 + Length ^ 2) / 12 * Mass -- As Missiles.Create has it

		Data.TwoPiece = false
		Data.CartMass = Mass

		self.Name       = math.Round(self.Caliber, 2) .. "mm " .. CLASS.Name
		self.Length     = Length
		self.Mass       = Mass
		self.ReloadTime = 4 + 0.08 * Mass
		self.Agility    = TurnRate * Inertia * 1e-10
		self.ExhaustPos = Vector(Length * -0.5 / ACF.InchToCm)
		self.Round      = {
			MaxLength       = Data.ProjLength + Data.PropLength,
			CaseScale       = 1,
			Armor           = 1,
			InertMass       = InertMass,
			Thrust          = PropMass / (FuelConsumption * 0.001 * self.BurnTime), -- in kg*in/s^2
			FuelConsumption = FuelConsumption,
			StarterPercent  = 0.1,
			MaxAgilitySpeed = 150, -- in m/s
			DragCoef        = 4e-5 * Area,
			FinMul          = 2.8e-5 * Length * Diameter,
			GLimit          = 20,
			TailFinMul      = IsGuided and 0.001 or 0.4, -- Nothing else keeps an unguided one straight
			CanDelayLaunch  = true,
			PenMul          = 1,
			FillerMul       = 1,
			LinerMassMul    = 1,
			Standoff        = Data.GuidanceLength + Diameter, -- The nose and what's behind it, in cm
		}
	end

	--- Key of what it looks like, see ACF.Projectiles
	--- @param Part string "Missile" for one in flight, anything else for one with its fins folded
	function CLASS:GetBodyKey(Data, Part)
		return Projectiles.GetKey(self, Part == "Missile" and Part or "Stowed", Data.Caliber, Data.RoundLength, Data.GuidanceLength, Data.ProjLength)
	end

	function CLASS:BuildMissile(...) return Projectiles.BuildMissile(false, ...) end
	function CLASS:BuildStowed(...) return Projectiles.BuildMissile(true, ...) end
end)
