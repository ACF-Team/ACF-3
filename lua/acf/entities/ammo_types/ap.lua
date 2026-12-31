local ACF   	= ACF
local Classes   = ACF.Classes

Classes.DefineClass("ACF.Ammunition.AP", "ACF.Ammunition.BaseAmmo", function(CLASS)
	CLASS.Name		 = "Armor Piercing"
	CLASS.SpawnIcon   = "acf/icons/shell_ap.png"
	CLASS.Description = "#acf.descs.ammo.ap"
	CLASS.Blacklist = {
		["ACF.Guns.GrenadeLauncher"] = true,
		["ACF.Guns.Mortar"] = true,
		["ACF.Guns.SmokeLauncher"] = true,
	}

	-- What its shell looks like, see ACF.Projectiles.BuildShell
	CLASS.ShellStyle = { Look = "Dark", Nose = 1.4 }

	MENU_FIELD("Number",  "RoundLength", {Title = "#acf.menu.fields.ammunition.round_length", Default = 0})
	MENU_FIELD("Number",  "PropRatio",   {Title = "#acf.menu.fields.ammunition.prop_ratio", Default = 0})
	MENU_FIELD("Number",  "PropellantScale", {Title = "#acf.menu.fields.ammunition.propellant_scale", Default = -1}) -- Negative until derived from PropRatio
	MENU_FIELD("Number",  "CaseScale",   {Title = "#acf.menu.fields.ammunition.case_scale", Default = 1})
	MENU_FIELD("Number",  "NeckingScale", {Title = "#acf.menu.fields.ammunition.necking_scale", Default = -1}) -- Negative until derived from CaseScale
	MENU_FIELD("Boolean", "TwoPiece",    {Title = "#acf.menu.fields.ammunition.two_piece", Default = false})
	MENU_FIELD("Boolean", "Tracer", 	 {Title = "#acf.menu.fields.ammunition.tracer", Default = false})

	-- Set from the round list, not menu fields so they don't count when comparing or converting rounds
	FIELD("Boolean", "OverrideTracerColor", {Default = false})
	FIELD("Number",  "TracerColor",         {Default = 0xFFFFFF, Min = 0, Max = 0xFFFFFF, Decimals = 0}) -- 0xRRGGBB, crate color unless OverrideTracerColor

	-- NOTE: round inputs are the MENU_FIELDs above. A runtime back-reference to the weapon
	-- instance (self.Weapon) is assigned by the crate/menu before convert; it is intentionally
	-- NOT a declared field (it's a live class instance, not serialized).

	--- What part of the round to show: the model of the weapon's Round if it has one, otherwise the key of its own shape
	--- @param Part string "Round", "Projectile" or "Charge" for the halves of a two piece round, "Flight" for what comes out
	--- of the gun or "Missile" for one in flight
	--- @return table Look Table with either Model and Offset or Shape
	function CLASS:GetLook(Part)
		local Round = Part ~= "Flight" and self.Weapon and self.Weapon.Round
		local Model = Round and (not Round.IgnoreRackModel and Round.RackModel or Round.Model)

		if Model then return ACF.GetModelLook(Model) end

		return { Shape = self:GetShapeKey(Part) }
	end

	function CLASS:GetShapeKey(Part)
		local Data   = self.BulletData
		local Weapon = self.Weapon

		if Part ~= "Flight" and Weapon and Weapon.GetBodyKey then return Weapon:GetBodyKey(Data, Part) end

		local ProjLength = Data.ProjLength + Data.GuidanceLength
		local Length     = Part == "Flight" and ProjLength or Data.RoundLength
		local GetKey     = ACF.Projectiles.GetKey

		-- Each half gets half the space of the round
		if Part == "Charge" or Part == "Projectile" then Length = Length * 0.5 end
		if Part == "Charge" then return GetKey(self, Part, Data.CaseDiameter, Length) end
		if Weapon and Weapon.FiresBombs then return GetKey(self, "Bomb", Data.Caliber, Length) end
		if Part == "Round" then return GetKey(self, Part, Data.Caliber, Length, ProjLength, Data.CaseDiameter, Data.PropLength, self:GetShapeDetails(Data)) end

		return GetKey(self, Part, Data.Caliber, Length, self:GetShapeDetails(Data))
	end

	--- Sizes in cm that Build functions get after the usual ones, for ammo types whose shape depends on more than those
	function CLASS:GetShapeDetails() end

	function CLASS:BuildRound(Bore, Length, ProjLength, CaseDiameter, CaseLength, ...)
		local Round = ACF.GeoPrim.New("Group")

		Round:AddChild(ACF.Projectiles.BuildCase(Bore, CaseDiameter, CaseLength))
		Round:AddChild(self:BuildProjectile(Bore, ProjLength, ...), Length - ProjLength)

		return Round
	end

	function CLASS:BuildProjectile(Bore, Length) return ACF.Projectiles.BuildShell(self.ShellStyle, Bore, Length) end
	function CLASS:BuildFlight(...) return self:BuildProjectile(...) end
	function CLASS:BuildBomb(Bore, Length) return ACF.Projectiles.BuildBomb(self.ShellStyle, Bore, Length) end
	function CLASS:BuildCharge(Diameter, Length) return ACF.Projectiles.BuildCharge(Diameter, Length) end

	CLASS.PenFactor    = 1 -- Penetration over ACF.Penetration, approached by large penetrators
	CLASS.PenSizeScale = ACF.SteelPenSizeScale -- Penetrator diameter in cm the factor scales with, as tanh(diameter / this)

	--- The mass that penetrates, the whole shot for steel AP
	function CLASS:GetPenetratorMass(Bullet) return Bullet.ProjMass end

	-- Small penetrators fall short of ACF.Penetration, which was fitted to naval shells
	local function GetPenFactor(Ammo, Bullet) return Ammo.PenFactor * math.tanh(Bullet.Diameter / Ammo.PenSizeScale) end

	function CLASS:GetPenetration(Bullet, Speed)
		if not isnumber(Speed) then
			Speed = Bullet.Flight and Bullet.Flight:Length() / ACF.Scale * ACF.InchToMeter or Bullet.MuzzleVel
		end

		return ACF.Penetration(Speed, self:GetPenetratorMass(Bullet), Bullet.Diameter * 10) * GetPenFactor(self, Bullet)
	end

	--- Inverse of GetPenetration, solved for Speed; override alongside GetPenetration for other formulas.
	function CLASS:CalcSpeed(Bullet, Penetration)
		return ACF.CalcSpeed(Penetration / GetPenFactor(self, Bullet), self:GetPenetratorMass(Bullet), Bullet.Diameter * 10)
	end

	--- Mass and speed used to report the round's kinetic energy; override for ammo types that deal damage
	--- through something other than the shell itself (e.g. HEAT's jet).
	function CLASS:GetKineticEnergyData(Bullet)
		return Bullet.ProjMass, Bullet.MuzzleVel
	end

	function CLASS:GetDisplayData(Data)
		local Display = {
			MaxPen = self:GetPenetration(Data, Data.MuzzleVel)
		}

		hook.Run("ACF_OnRequestDisplayData", self, Data, Display)

		return Display
	end

	function CLASS:UpdateRoundData()
		local Data    = self.BulletData
		local GUIData = self.GUIData

		ACF.UpdateRoundSpecs(self)

		-- Pointed nose, see ACF.APNoseFactor
		Data.ProjMass   = Data.ProjArea * Data.ProjLength * ACF.SteelDensity * ACF.APNoseFactor
		Data.MuzzleVel  = ACF.MuzzleVelocity(Data.PropMass, Data.ProjMass, Data.Efficiency)
		Data.DragCoef   = Data.ProjArea * 0.0001 / Data.ProjMass
		Data.CartMass   = Data.PropMass + Data.ProjMass

		hook.Run("ACF_OnUpdateRound", self, self, Data, GUIData)

		for K, V in pairs(self:GetDisplayData(Data)) do
			GUIData[K] = V
		end
	end

	function CLASS:BaseConvert()
		self.BulletData = {}

		local Data = ACF.RoundBaseGunpowder(self)

		Data.ShovePower = 0.2
		Data.LimitVel   = 800 --Most efficient penetration speed in m/s
		Data.Ricochet   = 60 --Base ricochet angle

		self:UpdateRoundData()

		return self.BulletData, self.GUIData
	end

	function CLASS:VerifyData()
		ACF.VerifyRoundLengthData(self)

		if not isnumber(self.CaseScale) then self.CaseScale = 1 end
		if not isnumber(self.NeckingScale) then self.NeckingScale = -1 end
		if not isnumber(self.PropellantScale) then self.PropellantScale = -1 end
		if self.TwoPiece == nil then self.TwoPiece = false end
		if self.Tracer == nil then self.Tracer = false end
	end

	-- Shared with the client so the spawn menu can price a crate without spawning it.
	local Conversion = ACF.PointConversion

	function CLASS:GetCost(BulletData)
		return (BulletData.ProjMass * Conversion.Steel) + (BulletData.PropMass * Conversion.Propellant)
	end

	if SERVER then
		local Ballistics = ACF.Ballistics

		function CLASS:OnLast(Entity)
			Entity.RoundLength = nil
			Entity.PropRatio = nil
			Entity.PropellantScale = nil
			Entity.CaseScale = nil
			Entity.NeckingScale = nil
			Entity.TwoPiece = nil
			Entity.Tracer = nil

			-- Cleanup the leftovers aswell
			Entity.RoundProjectile = nil
			Entity.RoundPropellant = nil
			Entity.RoundData10 = nil
		end

		function CLASS:Create(Gun, BulletData)
			if Gun:GetClass() == "acf_gun" and ACF.Missiles.IsGuidedRound(self) then
				return ACF.Missiles.FireGuidedRound(Gun, BulletData, self)
			end

			Ballistics.CreateBullet(BulletData)
		end

		-- ServerConvert is inherited from ACF.Ammunition.BaseAmmo.

		function CLASS:Network(Entity, BulletData)
			Entity:SetNW2String("AmmoType", "ACF.Ammunition.AP")
			Entity:SetNW2Float("Caliber", BulletData.Diameter)
			Entity:SetNW2Float("ProjMass", BulletData.ProjMass)
			Entity:SetNW2Float("PropMass", BulletData.PropMass)
			Entity:SetNW2Float("DragCoef", BulletData.DragCoef)
			Entity:SetNW2Float("Tracer", BulletData.Tracer)

			Entity:SetNW2String("FlightShape", self:GetShapeKey("Flight"))
		end

		function CLASS:GetCrateName()
		end

		function CLASS:UpdateCrateOverlay(BulletData, State)
			local Data = self:GetDisplayData(BulletData)
			State:AddNumber("Muzzle Velocity", BulletData.MuzzleVel, " m/s")
			State:AddNumber("Max Penetration", Data.MaxPen, " mm")
		end

		function CLASS:PropImpact(Bullet, Trace)
			local Target = Trace.Entity
			local Filter = Bullet.Filter

			if ACF.Check(Target) then
				local Speed  = Bullet.Flight:Length() / ACF.Scale
				local Energy = ACF.Kinetic(Speed, Bullet.ProjMass)

				Bullet.Speed  = Speed
				Bullet.Energy = Energy

				local HitRes = Ballistics.DoRoundImpact(Bullet, Trace)
				local Overkill = HitRes.Overkill or 0 -- TODO: Sometimes Overkill ends up being nil, but that should never be the case??

				if Overkill > 0 then
					table.insert(Filter, Target) -- "Penetrate" (Ignoring the prop for the retry trace)

					-- Remaining penetration capacity after the hit, converted back to speed to keep multi-layer penetration consistent
					local RemainingPen = Bullet:GetPenetration() * (1 - HitRes.Loss)
					-- Never faster than it came in. APFSDS's CalcSpeed gives 1160 km/s near its max penetration
					local NewSpeed = math.min(self:CalcSpeed(Bullet, RemainingPen), Speed * ACF.InchToMeter)

					Bullet.Flight = Bullet.Flight:GetNormalized() * NewSpeed * ACF.MeterToInch

					return "Penetrated"
				elseif HitRes.Ricochet then
					return "Ricochet"
				else
					return false
				end
			else
				table.insert(Filter, Target)

				return "Penetrated"
			end
		end

		function CLASS:WorldImpact(Bullet, Trace)
			if ACF.Check(Trace.Entity) then
				return Ballistics.PenetrateMapEntity(Bullet, Trace)
			else
				return Ballistics.PenetrateGround(Bullet, Trace)
			end
		end

		function CLASS:OnFlightEnd(Bullet)
			Ballistics.RemoveBullet(Bullet)
		end
	else
		local Effects = ACF.Utilities.Effects

		ACF.RegisterAmmoDecal("ACF.Ammunition.AP", "damage/ap_pen", "damage/ap_rico")

		-- Default ammo menu graph: penetration over distance. Overridden by ammo types with bespoke behavior.
		function CLASS:PlotAmmoGraph(Panel, _, BulletData)
			local Colors  = ACF.GraphColors
			local PenText = language.GetPhrase("acf.menu.ammo.penetration")

			-- MaxPen is display data, so it lives on GUIData rather than the bullet
			Panel:SetYRange(0, math.ceil(self.GUIData.MaxPen or 0) * 1.1)

			Panel:PlotPoint(language.GetPhrase("acf.menu.ammo.300m"), 300, self:GetRangedPenetration(BulletData, 300), Colors.Blue)
			Panel:PlotPoint(language.GetPhrase("acf.menu.ammo.800m"), 800, self:GetRangedPenetration(BulletData, 800), Colors.Blue)

			Panel:PlotFunction(PenText, Colors.RedAlt, function(X)
				return self:GetRangedPenetration(BulletData, X)
			end)
		end

		-- Default ammo menu visual: a side profile of the case/projectile, built from a GeoPrim tree (see
		-- acf/core/geo_prim_sh.lua) so the shape has one definition shared with any future volume queries.
		-- Overridden by ammo types with a distinct shape (e.g. HEAT's shaped charge, APFSDS's sabot/rod).
		function CLASS:DrawAmmoVisual(Panel, w, h, _, BulletData)
			local GeoPrim  = ACF.GeoPrim
			local Margin   = 10
			local DrawW    = w - Margin * 2
			local Diameter = BulletData.Diameter or BulletData.Caliber

			local Length = BulletData.ProjLength + BulletData.PropLength

			if Length <= 0 then return end

			-- Cap Scale by the case, the widest part, so the case/bore step survives the height budget
			local CaseDia = BulletData.CaseDiameter

			if CaseDia <= 0 then return end

			local Scale      = math.min(DrawW / Length, ((h - Margin * 2) * 0.6) / CaseDia)
			local DiameterPx = CaseDia * Scale
			local CenterY    = h * 0.5

			local Propellant = GeoPrim.New("Cylinder", { Radius = CaseDia * 0.5, Height = BulletData.PropLength })
			Propellant:SetMaterial("Propellant")

			local Penetrator = GeoPrim.New("Cylinder", { Radius = Diameter * 0.5, Height = BulletData.ProjLength })
			Penetrator:SetMaterial("Steel Penetrator")

			local X = Margin
			X = Propellant:Draw(Panel, X, CenterY, Scale, DiameterPx, Color(180, 150, 60), Color(30, 30, 30))
			local BodyStartX = X
			Penetrator:Draw(Panel, X, CenterY, Scale, DiameterPx, Color(120, 120, 130), Color(30, 30, 30))

			-- Tracer, a colored segment at the base of the projectile, drawn last (and not as a Body child --
			-- Draw() paints an entire subtree in one Color, so a child never gets a color of its own) so it
			-- takes hover priority and actually renders red instead of inheriting the penetrator's gray.
			if BulletData.Tracer and BulletData.Tracer > 0 then
				local Tracer = GeoPrim.New("Cylinder", { Radius = Diameter * 0.5, Height = BulletData.Tracer })
				Tracer:SetMaterial("Tracer")
				Tracer:Draw(Panel, BodyStartX, CenterY, Scale, DiameterPx, Color(220, 40, 30), Color(30, 30, 30))
			end
		end

		local DecalIndex = ACF.GetAmmoDecalIndex

		function CLASS:ClientConvert()
			self:VerifyData()
			self:BaseConvert()

			return self.BulletData
		end

		function CLASS:GetRangedPenetration(Bullet, Range)
			local Speed = ACF.GetRangedSpeed(Bullet.MuzzleVel, Bullet.DragCoef, Range) * ACF.InchToMeter

			return math.Round(self:GetPenetration(Bullet, Speed), 2), math.Round(Speed, 2)
		end

		function CLASS:OnCreateAmmoPreview(_, Setup)
			local Look = self:GetLook("Round")

			Setup.Model = Look.Model
			Setup.Shape = Look.Shape
			Setup.FOV   = 60
		end

		function CLASS:ImpactEffect(_, Bullet)
			local EffectTable = {
				Origin = Bullet.SimPos,
				Normal = Bullet.SimFlight:GetNormalized(),
				Scale = Bullet.SimFlight:Length(),
				Magnitude = Bullet.RoundMass,
				Radius = Bullet.Caliber,
				DamageType = DecalIndex(Bullet.AmmoType),
			}

			Effects.CreateEffect("ACF_Impact", EffectTable)
		end

		function CLASS:PenetrationEffect(_, Bullet)
			local EffectTable = {
				Origin = Bullet.SimPos,
				Normal = Bullet.SimFlight:GetNormalized(),
				Scale = Bullet.SimFlight:Length(),
				Magnitude = Bullet.RoundMass,
				Radius = Bullet.Caliber,
				DamageType = DecalIndex(Bullet.AmmoType),
			}

			Effects.CreateEffect("ACF_Penetration", EffectTable)
		end

		function CLASS:RicochetEffect(_, Bullet)
			local EffectTable = {
				Origin = Bullet.SimPos,
				Normal = Bullet.SimFlight:GetNormalized(),
				Scale = Bullet.SimFlight:Length(),
				Magnitude = Bullet.RoundMass,
				Radius = Bullet.Caliber,
				DamageType = DecalIndex(Bullet.AmmoType),
			}

			Effects.CreateEffect("ACF_Ricochet", EffectTable)
		end

		function CLASS:OnCreateAmmoInformation(Base)
			local RoundStats = Base:AddLabel()
			ACF.AmmoMenu.Reactive(RoundStats, function()
				self:UpdateRoundData()

				local Text		= language.GetPhrase("acf.menu.ammo.round_stats_ap")
				local MuzzleVel	= math.Round(self.BulletData.MuzzleVel * ACF.Scale, 2)
				local ProjMass	= ACF.FormatMass(self.BulletData.ProjMass)
				local PropMass	= ACF.FormatMass(self.BulletData.PropMass)

				RoundStats:SetText(Text:format(MuzzleVel, ProjMass, PropMass))
			end)

			local MaxPenLabel = Base:AddLabel()
			ACF.AmmoMenu.Reactive(MaxPenLabel, function()
				local Text   = language.GetPhrase("acf.menu.ammo.pen_stats_ap")
				local MaxPen = math.Round(self.GUIData.MaxPen, 2)
				MaxPenLabel:SetText(Text:format(MaxPen))
			end)
		end
	end
end)