local ACF   	= ACF
local Classes   = ACF.Classes
local Effects   = ACF.Utilities.Effects

Classes.DefineClass("ACF.Ammunition.GLATGM", "ACF.Ammunition.HEATFS", function(CLASS, BASE)
	CLASS.Name		 = "Gun-Launched Anti-Tank Missile"
	CLASS.SpawnIcon   = "acf/icons/shell_glatgm.png"
	CLASS.Description = "#acf.descs.ammunition.glatgm"
	CLASS.NoGuidance  = true -- Always follows the computer
	CLASS.Blacklist = ACF.GetWeaponBlacklist({
		["ACF.Guns.Cannon"] = true,
		["ACF.Guns.Howitzer"] = true,
		["ACF.Guns.ShortBarrelledCannon"] = true,
	})

	CLASS.MaxStandoffRatio = .4

	--- Picks the missile model for a given caliber, matching the model used by the entity in flight.
	local function GetFlightModel(Caliber)
		if Caliber < 12 then
			return "models/missiles/glatgm/9m117.mdl"
		elseif Caliber >= 14 then
			return "models/missiles/glatgm/mgm51.mdl"
		else
			return "models/missiles/glatgm/9m112.mdl"
		end
	end

	-- The caliber in mm a flight model is made for
	local function GetModelCaliber(Caliber)
		if Caliber < 12 then return 100 end

		return Caliber >= 14 and 150 or 125
	end

	function CLASS:ResolveModel(Context, Class, Weapon, TwoPiece)
		if Context == "Crate" and self.BulletData then
			local ModelPath = GetFlightModel(self.BulletData.Caliber)
			local ModelData = ACF.ModelData.GetModelData(ModelPath)
			local Offset    = ModelData and ModelData.Center and Vector(-ModelData.Center.x, 0, 0) or Vector()

			return {
				Model         = ModelPath,
				Offset        = Offset,
				Bodygroup     = self.Bodygroup,
				NeedsRotation = false,
				FOV           = self.MenuFOV,
			}
		end

		return BASE.ResolveModel(self, Context, Class, Weapon, TwoPiece)
	end

	function CLASS:BaseConvert()
		self.BulletData = {}

		local Data = ACF.RoundBaseGunpowder(self)

		self.GUIData.MinConeAng	 = 0
		self.GUIData.MinFillerVol = 0

		Data.ShovePower		= 0.1
		Data.LimitVel		= 100 -- Most efficient penetration speed in m/s
		Data.Ricochet		= 91 -- Base ricochet angle
		Data.DetonatorAngle	= 91

		self:UpdateRoundData()

		return self.BulletData, self.GUIData
	end

	if SERVER then
		local Ballistics = ACF.Ballistics
		local Clock      = ACF.Utilities.Clock

		function CLASS:Create(Gun, BulletData)
			if Gun:GetClass() == "acf_ammo" then
				Ballistics.CreateBullet(BulletData)

				return
			end

			local Velocity     = math.Clamp(BulletData.MuzzleVel / ACF.Scale, 200, 1600)
			local Caliber      = BulletData.Caliber * 10
			local LaunchVel    = math.Round(Velocity * 0.2, 2) * ACF.MeterToInch
			local AccelLength  = math.Round(math.Clamp(BulletData.ProjMass / BulletData.PropMass + BulletData.Caliber / 7, 0.2, 10), 2)
			local IsSubcaliber = Caliber < 100
			local Guidance     = Classes.GetTypeByName("ACF.Missiles.Guidance.RadioSACLOS")()
			local Fuze         = Classes.GetTypeByName("ACF.Missiles.Fuze.Timed")()

			Fuze.FuzeTimer = 20 -- Self destructs

			local Missile = ACF.Missiles.FireRound(Gun, BulletData, {
				Motion   = "BeamRider",
				Model    = GetFlightModel(BulletData.Caliber),
				Scale    = Caliber / GetModelCaliber(BulletData.Caliber),
				Guidance = Guidance,
				Fuze     = Fuze,
				Fields   = {
					Name         = math.Round(Caliber, 2) .. "mm Gun Launched Missile",
					ShortName    = math.Round(Caliber, 2) .. "mmGLATGM",
					EntType      = "Gun Launched Anti-Tank Guided Missile",
					ForcedMass   = BulletData.CartMass,
					LaunchVel    = LaunchVel,
					DiffVel      = math.Round(Velocity * 0.5, 2) * ACF.MeterToInch - LaunchVel,
					AccelLength  = AccelLength,
					AccelTime    = Clock.CurTime + AccelLength,
					GuideTime    = Clock.CurTime + 0.25, -- Flies straight out of the barrel first
					Inaccuracy   = 0,
					SpiralRadius = IsSubcaliber and 120 / Caliber or nil,
					SpiralSpeed  = IsSubcaliber and 360 / AccelLength or nil,
					SpiralAngle  = 0,
				},
			})

			if not Missile then return end

			Missile:SetNW2Float("FlareSize", 50)

			ParticleEffectAttach("Rocket Motor GLATGM", PATTACH_POINT_FOLLOW, Missile, 1)

			return Missile
		end

		function CLASS:Network(Entity, BulletData)
			BASE.Network(self, Entity, BulletData)

			Entity:SetNW2String("AmmoType", "ACF.Ammunition.GLATGM")
		end

		function CLASS:UpdateCrateOverlay(BulletData, State)
			local Data      = self:GetDisplayData(BulletData)
			local Velocity  = math.Clamp(BulletData.MuzzleVel / ACF.Scale, 200, 1600) -- Minimum initial launch velocity of 40m/s and lowest peak at 100m/s while top speed is 800m/s
			local PeakVel   = math.Round(Velocity * 0.5, 2)
			local LaunchVel = math.Round(Velocity * 0.2, 2)
			local Accel     = math.Round(math.Clamp(BulletData.ProjMass / BulletData.PropMass + BulletData.Caliber / 7, 0.2, 10), 2)

			State:AddNumber("Peak Velocity", PeakVel, " m/s")
			State:AddNumber("Launch Velocity", LaunchVel, " m/s")
			State:AddNumber("Acceleration", Accel, " s")
			State:AddNumber("Max Penetration", math.floor(Data.MaxPen), " mm")
			State:AddNumber("Blast Radius", Data.BlastRadius, " m")
			State:AddNumber("Blast Energy", math.floor(BulletData.BoomFillerMass * ACF.HEPower), " kJ")
		end

		function CLASS:HEATExplosionEffect(Bullet, Pos)
			local EffectTable = {
				Origin = Pos,
				Normal = Bullet.Flight:GetNormalized(),
				Radius = math.max(Bullet.FillerMass ^ 0.33 * 8 * ACF.MeterToInch, 1),
			}

			Effects.CreateEffect("ACF_GLATGMExplosion", EffectTable)
		end
	else
		ACF.RegisterAmmoDecal("ACF.Ammunition.GLATGM", "damage/heat_pen", "damage/heat_rico", function(Caliber) return Caliber * 0.1667 end)
		local DecalIndex = ACF.GetAmmoDecalIndex

		function CLASS:PenetrationEffect(Effect, Bullet)
			local Detonated = Bullet.Detonated
			local EffectName = Detonated and "ACF_Penetration" or "ACF_GLATGMExplosion"
			local BoomFillerMass = Bullet.FillerMass * ACF.HEATBoomConvert
			local Scale = Detonated and Bullet.SimFlight:Length() or math.max(BoomFillerMass ^ 0.33 * 3 * ACF.MeterToInch, 1)

			local EffectTable = {
				Origin = Bullet.SimPos,
				Normal = Bullet.SimFlight:GetNormalized(),
				Radius = Bullet.Caliber,
				Scale = Scale,
				Magnitude = Detonated and Bullet.RoundMass or nil,
				DamageType = Detonated and DecalIndex(Bullet.AmmoType) or nil,
			}

			Effects.CreateEffect(EffectName, EffectTable)

			if not Detonated then
				Bullet.Detonated = true

				Effect:SetModel("models/Gibs/wood_gib01e.mdl")
			end
		end

		function CLASS:PreCreateTracerControls()
			return false
		end

		function CLASS:OnCreateAmmoPreview(Preview, Setup, _, BulletData)
			BASE.OnCreateAmmoPreview(self, Preview, Setup)

			local Caliber = BulletData.Caliber
			local FOV, Height

			if Caliber < 12 then
				FOV   = 65
			elseif Caliber >= 14 then
				Height = 100
				FOV    = 60
			else
				FOV = 80
			end

			Setup.Model  = GetFlightModel(Caliber)
			Setup.FOV    = FOV
			Setup.Height = Height or Setup.Height
		end

		function CLASS:OnCreateAmmoControls(Base)
			ACF.AmmoMenu.Slider(Base, "#acf.menu.ammo.liner_angle_ratio", 0, 1, 2, "LinerAngleRatio", function(Value)
				self.LinerAngleRatio = math.Round(Value, 2)
				self:UpdateRoundData()
			end)

			ACF.AmmoMenu.Slider(Base, "Extra Standoff Ratio", 0, 0.4, 2, "StandoffRatio", function(Value)
				self.StandoffRatio = math.Round(Value, 2)
				self:UpdateRoundData()
			end)
		end

		function CLASS:OnCreateAmmoInformation(Base, _, BulletData)
			local RoundStats = Base:AddLabel()
			ACF.AmmoMenu.Reactive(RoundStats, function()
				self:UpdateRoundData()

				local Text		= "Peak Velocity: %s m/s\nLaunch Velocity: %s m/s\nAcceleration: %s s\nProjectile Mass : %s\nPropellant Mass : %s\nExplosive Mass : %s"
				local Velocity  = math.Clamp(BulletData.MuzzleVel / ACF.Scale, 200, 1600) -- Minimum initial launch velocity of 40m/s and lowest peak at 100m/s while top speed is 800m/s
				local PeakVel	= math.Round(Velocity * 0.5, 2)
				local LaunchVel = math.Round(Velocity * 0.2, 2)
				local Accel     = math.Round(math.Clamp(BulletData.ProjMass / BulletData.PropMass + BulletData.Caliber / 7, 0.2, 10), 2)
				local ProjMass	= ACF.FormatMass(BulletData.ProjMass)
				local PropMass	= ACF.FormatMass(BulletData.PropMass)
				local Filler	= ACF.FormatMass(BulletData.FillerMass)

				RoundStats:SetText(Text:format(PeakVel, LaunchVel, Accel, ProjMass, PropMass, Filler))
			end)

			local FillerStats = Base:AddLabel()
			ACF.AmmoMenu.Reactive(FillerStats, function()
				self:UpdateRoundData()

				local Text	   = "Blast Radius : %s m\nFragments : %s\nFragment Mass : %s\nFragment Velocity : %s m/s"
				local Blast	   = math.Round(self.GUIData.BlastRadius, 2)
				local FragMass = ACF.FormatMass(self.GUIData.FragMass)
				local FragVel  = math.Round(self.GUIData.FragVel, 2)

				FillerStats:SetText(Text:format(Blast, self.GUIData.Fragments, FragMass, FragVel))
			end)

			local Penetrator = Base:AddLabel()
			ACF.AmmoMenu.Reactive(Penetrator, function()
				self:UpdateRoundData()

				local Text     = "Copper mass : %s g\nJet mass : %s g\nJet velocity : %s m/s - %s m/s"
				local CuMass   = math.Round(BulletData.LinerMass * 1e3, 0)
				local JetMass  = math.Round(BulletData.JetMass * 1e3, 0)
				local MinVel   = math.Round(BulletData.JetMinVel, 0)
				local MaxVel   = math.Round(BulletData.JetMaxVel, 0)

				Penetrator:SetText(Text:format(CuMass, JetMass, MinVel, MaxVel))
			end)

			local PenStats = Base:AddLabel()
			ACF.AmmoMenu.Reactive(PenStats, function()
				self:UpdateRoundData()

				local Text   = "Penetration at passive standoff :\nAt %s mm : %s mm RHA\nMaximum penetration :\nAt %s mm : %s mm RHA"
				local Standoff1 = math.Round(BulletData.Standoff * 1e3, 0)
				local Pen1 = math.Round(self:GetPenetration(BulletData, BulletData.Standoff), 1)
				local Standoff2 = math.Round(BulletData.BreakupDist * 1e3, 0)
				local Pen2 = math.Round(self:GetPenetration(BulletData, BulletData.BreakupDist), 1)

				PenStats:SetText(Text:format(Standoff1, Pen1, Standoff2, Pen2))
			end)
		end
	end
end)