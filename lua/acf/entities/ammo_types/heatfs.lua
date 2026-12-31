local ACF       = ACF
local Classes   = ACF.Classes

Classes.DefineClass("ACF.Ammunition.HEATFS", "ACF.Ammunition.HEAT", function(CLASS, BASE)
	CLASS.Name		 = "High Explosive Anti-Tank Fin Stabilized"
	CLASS.SpawnIcon   = "acf/icons/shell_heatfs.png"
	CLASS.Description = "#acf.descs.ammo.heatfs"
	CLASS.Blacklist = ACF.GetWeaponBlacklist({
		["ACF.Guns.Cannon"] = true,
		["ACF.Guns.Mortar"] = true, -- This was just M before... made it mortar, not sure if intentional but I doubt it
		["ACF.Guns.Howitzer"] = true,
		["ACF.Guns.ShortBarrelledCannon"] = true,
		["ACF.Guns.SemiautomaticCannon"] = true
	})

	CLASS.MaxStandoffRatio = 0.75

	function CLASS:UpdateRoundData()
		local Data    = self.BulletData
		local GUIData = self.GUIData

		ACF.UpdateRoundSpecs(self)

		local CapLength       = GUIData.MinProjLength * 0.5
		local BodyLength      = Data.ProjLength - CapLength
		local FreeVol, FreeLength, FreeRadius = ACF.RoundShellCapacity(Data.PropMass, Data.ProjArea, Data.Caliber, BodyLength)
		local Standoff        = (CapLength + FreeLength * self.StandoffRatio) * 1e-2 * ACF.HEATStandOffMul-- cm to m
		local WarheadVol      = FreeVol * (1 - self.StandoffRatio)
		local WarheadLength   = FreeLength * (1 - self.StandoffRatio)
		local WarheadDiameter = 2 * FreeRadius
		local MinConeAng      = math.deg(math.atan(FreeRadius / WarheadLength))

		-- Migrates rounds saved with an absolute LinerAngle in degrees. Needs MinConeAng, so it can
		-- only run here rather than in VerifyData. Runs once, LinerAngle is cleared right after.
		if not isnumber(self.LinerAngleRatio) then
			if isnumber(self.LinerAngle) then
				self.LinerAngleRatio = math.Remap(math.Clamp(self.LinerAngle, MinConeAng, 90), MinConeAng, 90, 0, 1)
				self.LinerAngle = nil
			else
				self.LinerAngleRatio = 1
			end
		end

		local LinerAngleRatio = math.Clamp(self.LinerAngleRatio, 0, 1)
		local LinerAngle      = math.Remap(LinerAngleRatio, 0, 1, MinConeAng, 90) -- Cone angle is angle between cone walls, not between a wall and the center line
		local LinerMass, ConeVol, ConeLength = self:ConeCalc(LinerAngle, FreeRadius)

		-- Charge length increases jet velocity, but with diminishing returns. All explosive sorrounding the cone has 100% effectiveness,
		--  but the explosive behind it sees it reduced. Most papers put the maximum useful head length (explosive length behind the
		--  cone) at around 1.5-1.8 times the charge's diameter. Past that, adding more explosive won't do much.
		local RearFillLen  = WarheadLength - ConeLength  -- Length of explosive behind the liner
		local Exponential  = math.exp(2 * RearFillLen / (WarheadDiameter * ACF.MaxChargeHeadLen))
		local EquivFillLen = WarheadDiameter * ACF.MaxChargeHeadLen * ((Exponential - 1) / (Exponential + 1)) -- Equivalent length of explosive
		local FrontFillVol = WarheadVol * ConeLength / WarheadLength - ConeVol -- Volume of explosive sorounding the liner
		local RearFillVol  = WarheadVol * RearFillLen / WarheadLength -- Volume behind the liner
		local EquivFillVol = WarheadVol * EquivFillLen / WarheadLength + FrontFillVol -- Equivalent total explosive volume
		local LengthPct    = Data.ProjLength / (Data.Caliber * 7.8)
		local OverEnergy   = math.min(math.Remap(LengthPct, 0.6, 1, 1, 0.3), 1) -- Excess explosive power makes the jet lose velocity
		local FillerEnergy = OverEnergy * EquivFillVol * ACF.OctolDensity * 1e3 * ACF.TNTPower * ACF.OctolEquivalent * ACF.HEATEfficiency
		local FillerVol    = FrontFillVol + RearFillVol
		local FillerMass   = FillerVol * ACF.OctolDensity

		-- At lower cone angles, the explosive crushes the cone inward, expelling a jet. The steeper the cone, the faster the jet, but the less mass expelled
		local MinVelMult = math.Remap(LinerAngle, 0, 90, 0.5, 0.99)
		local JetMass    = LinerMass * math.Remap(LinerAngle, 0, 90, 0.25, 1)
		local JetAvgVel  = (2 * FillerEnergy / JetMass) ^ 0.5  -- Average velocity of the copper jet
		local JetMinVel  = JetAvgVel * MinVelMult              -- Minimum velocity of the jet (the rear)
		-- Calculates the maximum velocity, considering the velocity distribution is linear from the rear to the tip (integrated this by hand, pain :) )
		local JetMaxVel  = 0.5 * (3 ^ 0.5 * (8 * FillerEnergy - JetMass * JetMinVel ^ 2) ^ 0.5 / JetMass ^ 0.5 - JetMinVel) -- Maximum velocity of the jet (the tip)

		-- Both the "magic numbers" are unitless, tuning constants that were used to fit the breakup time to real world values, I suggest they not be messed with
		local BreakupTime    = 2.6e-6 * (5e9 * JetMass / (JetMaxVel - JetMinVel)) ^ 0.3333 * ACF.HEATBreakUpMul  -- Jet breakup time in seconds
		local BreakupDist    = JetMaxVel * BreakupTime

		GUIData.MinConeAng = MinConeAng

		Data.ConeAng         = LinerAngle
		Data.MinConeAng      = MinConeAng
		Data.LinerAngleRatio = LinerAngleRatio
		Data.FillerMass      = FillerMass
		local NonCasingVol  = ACF.RoundShellCapacity(Data.PropMass, Data.ProjArea, Data.Caliber, Data.ProjLength)
		Data.CasingMass		= (GUIData.ProjVolume - NonCasingVol) * ACF.SteelDensity
		Data.ProjMass       = Data.FillerMass + Data.CasingMass + LinerMass
		Data.MuzzleVel      = ACF.MuzzleVelocity(Data.PropMass, Data.ProjMass, Data.Efficiency)
		Data.BoomFillerMass	= Data.FillerMass * ACF.HEATBoomConvert * ACF.OctolEquivalent -- In TNT equivalent
		Data.LinerMass      = LinerMass
		Data.JetMass        = JetMass
		Data.JetMinVel      = JetMinVel
		Data.JetMaxVel      = JetMaxVel
		Data.JetAvgVel	  	= JetAvgVel
		Data.BreakupTime    = BreakupTime
		Data.Standoff       = Standoff
		Data.BreakupDist    = BreakupDist
		Data.DragCoef		= Data.ProjArea * 0.0001 / Data.ProjMass
		Data.CartMass		= Data.PropMass + Data.ProjMass

		hook.Run("ACF_OnUpdateRound", self, self, Data, GUIData)

		-- Recalculate the standoff for missiles
		if Data.MissileStandoff then
			Data.Standoff = (FreeLength * self.StandoffRatio + Data.MissileStandoff) * 1e-2 * ACF.HEATStandOffMul
		end
		-- God weeped when this spaghetto was written (for missile roundinject)
		if Data.FillerMul or Data.LinerMassMul then
			local LinerMassMul = Data.LinerMassMul or 1
			Data.LinerMass     = LinerMass * LinerMassMul
			local FillerMul    = Data.FillerMul or 1
			Data.FillerEnergy  = OverEnergy * EquivFillVol * ACF.CompBDensity * 1e3 * ACF.TNTPower * ACF.CompBEquivalent * ACF.HEATEfficiency * FillerMul
			local _FillerEnergy = Data.FillerEnergy
			local _LinerAngle   = Data.ConeAng
			local _MinVelMult   = math.Remap(_LinerAngle, 0, 90, 0.5, 0.99)
			local _JetMass      = LinerMass * math.Remap(_LinerAngle, 0, 90, 0.25, 1)
			local _JetAvgVel    = (2 * _FillerEnergy / _JetMass) ^ 0.5
			local _JetMinVel    = _JetAvgVel * _MinVelMult
			local _JetMaxVel    = 0.5 * (3 ^ 0.5 * (8 * _FillerEnergy - _JetMass * _JetMinVel ^ 2) ^ 0.5 / _JetMass ^ 0.5 - JetMinVel)
			Data.BreakupTime   = 1.6e-6 * (5e9 * _JetMass / (_JetMaxVel - _JetMinVel)) ^ 0.3333 * ACF.HEATBreakUpMul
			Data.BreakupDist   = _JetMaxVel * Data.BreakupTime
			Data.JetMass       = _JetMass
			Data.JetMinVel     = _JetMinVel
			Data.JetMaxVel     = _JetMaxVel
			Data.JetAvgVel	  	= _JetAvgVel
		end

		-- Jet's cross-sectional area (cm^2), same role as ProjArea for a kinetic round.
		Data.JetArea = (Data.JetMass / ACF.CopperDensity) / (Data.BreakupDist * 100)

		for K, V in pairs(self:GetDisplayData(Data)) do
			GUIData[K] = V
		end
	end

	-- A warhead between a spike and a finned tail
	function CLASS:BuildProjectile(Bore, Length)
		local AddPiece = ACF.Projectiles.AddPiece
		local Shell    = ACF.GeoPrim.New("Group")
		local Boom     = Length * 0.35
		local Taper    = math.min(Bore * 0.4, Length * 0.1)
		local Spike    = Length * 0.25
		local Body     = Length - Boom - Taper - Spike

		AddPiece(Shell, 0, "Aluminum", "Cylinder", { Radius = Bore * 0.16, Height = Boom })
		AddPiece(Shell, 0, "Aluminum", "Fins", { Radius = Bore * 0.15, Span = Bore * 0.34, Chord = Boom * 0.5, TipChord = Boom * 0.3, Thickness = Bore * 0.03, Count = 6 })
		AddPiece(Shell, Boom, "Dark", "Cone", { Radius = Bore * 0.2, TipRadius = Bore * 0.49, Height = Taper })
		AddPiece(Shell, Boom + Taper, "Dark", "Cylinder", { Radius = Bore * 0.49, Height = Body })
		AddPiece(Shell, Boom + Taper + Body * 0.7, "Yellow", "Cylinder", { Radius = Bore * 0.493, Height = Body * 0.1 })
		AddPiece(Shell, Length - Spike, "Steel", "Cone", { Radius = Bore * 0.3, TipRadius = Bore * 0.14, Height = Spike * 0.2 })
		AddPiece(Shell, Length - Spike * 0.8, "Steel", "Cylinder", { Radius = Bore * 0.12, Height = Spike * 0.8 })

		return Shell
	end

	-- Shared with the client so the spawn menu can price a crate without spawning it.
	local Conversion = ACF.PointConversion

	function CLASS:GetCost(BulletData)
		return (BulletData.CasingMass * Conversion.Steel) + (BulletData.PropMass * Conversion.Propellant) + (BulletData.FillerMass * Conversion.Octol) + (BulletData.LinerMass * Conversion.Copper)
	end

	if SERVER then



		function CLASS:Network(Entity, BulletData)
			BASE.Network(self, Entity, BulletData)

			Entity:SetNW2String("AmmoType", "ACF.Ammunition.HEATFS")
		end
	else
		ACF.RegisterAmmoDecal("ACF.Ammunition.HEATFS", "damage/heat_pen", "damage/heat_rico", function(Caliber) return Caliber * 0.1667 end)

		function CLASS:OnCreateAmmoControls(Base)
			ACF.AmmoMenu.Slider(Base, "#acf.menu.ammo.liner_angle_ratio", 0, 1, 2, "LinerAngleRatio", function(Value)
				self.LinerAngleRatio = math.Round(Value, 2)
				self:UpdateRoundData()
			end)

			ACF.AmmoMenu.Slider(Base, "#acf.menu.ammo.standoff_ratio", 0, 0.75, 2, "StandoffRatio", function(Value)
				self.StandoffRatio = math.Round(Value, 2)
				self:UpdateRoundData()
			end)
		end
	end
end)