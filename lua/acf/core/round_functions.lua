local ACF      = ACF
local Classes  = ACF.Classes
local math     = math
local isstring = isstring
local MM_TO_CM = ACF.MmToInch * ACF.InchToCm -- Millimeters to centimeters


--- Ceiling for a round's CaseScale: the widest a class lets its case neck out past the projectile
function ACF.GetMaxCaseScale(Class, Weapon)
	local Round = (Weapon and Weapon.Round) or (Class and Class.Round)

	return (Round and Round.CaseScale) or ACF.AmmoCaseScale
end

local function GetClassWeaponSpecs(Class, Caliber)
	local Round = Class.Round
	if not Round then return end

	-- Scalable guns expose a Caliber MENU_FIELD (for bounds) and CaliberLimits. Fixed-caliber weapons
	-- (missiles) instead carry a plain Class.Caliber with their Round authored at that size, so fall
	-- back to it (Base == Caliber => Scale 1); grouped legacy weapons may only have BaseCaliber.
	local Field   = Class.GetType and Classes.GetTypeFieldByName(Class, "Caliber")
	local Bounds  = Field and Field.Options or {}
	local Limits  = Class.CaliberLimits
	local Base    = (Limits and Limits.Base) or Class.BaseCaliber or Class.Caliber or 1
	-- Caliber bounds come from CaliberLimits; the Caliber MENU_FIELD only carries a Default (no Min/Max),
	-- so falling back to Bounds here would clamp scalable weapons to [Base, Base] and ignore their caliber.
	local Min     = (Limits and Limits.Min) or Bounds.Min or Base
	local Max     = (Limits and Limits.Max) or Bounds.Max or Base
	Caliber       = math.Clamp(tonumber(Caliber) or Base, Min, Max)
	local Scale   = Caliber / Base

	return {
		Caliber    = Caliber,
		MaxLength  = math.min(Round.MaxLength * Scale, Round.LengthLimit or math.huge),
		PropLength = Round.PropLength * Scale,
		ProjLength = Round.ProjLength and Round.ProjLength * Scale,
		Efficiency = Round.Efficiency,
		DefaultLength = Round.DefaultLength and Round.DefaultLength * Scale,
		DefaultPropellant = Round.DefaultPropellant,
		MaxCaseScale = ACF.GetMaxCaseScale(Class),
	}
end

-- Ammo is the ammo-type instance: it carries the round inputs (Projectile/Propellant/Tracer/...), a
-- back-reference to its weapon instance (Ammo.Weapon), and the computed round state in Ammo.BulletData
-- (flight/round data) + Ammo.GUIData (menu bounds/display). BaseConvert pre-seeds Ammo.BulletData with
-- any per-type factors (ProjScale/PropScale/LengthAdj) before calling this.
function ACF.RoundBaseGunpowder(Ammo)
	local Data    = Ammo.BulletData
	local GUIData = {}
	Ammo.GUIData  = GUIData

	local Weapon  = Ammo.Weapon
	-- Weapon is a V2 weapon instance (has GetType) for guns, or a grouped/shim class table for the
	-- not-yet-V2 missile/piledriver systems.
	local Class   = Weapon and (Weapon.GetType and Weapon:GetType() or Weapon)
	local Specs   = Class and GetClassWeaponSpecs(Class, Weapon.Caliber)

	if not Specs then return Data, GUIData end

	local Length = math.Round(Specs.MaxLength * (Data.LengthAdj or 1), 2)
	local Radius = Specs.Caliber * MM_TO_CM * 0.5 -- Radius in cm

	Data.Caliber    = Specs.Caliber * MM_TO_CM -- Bullet caliber will have to stay in cm
	Data.Diameter   = Data.Caliber * (Data.ProjScale or 1) -- Real caliber of the projectile
	Data.ProjArea   = math.pi * (Radius * (Data.ProjScale or 1)) ^ 2
	Data.Efficiency = (Specs.Efficiency or 1) * ACF.Launchers.GetBarrelEfficiency(Weapon, Weapon.BarrelLength)

	-- Un-necked case area; UpdateRoundSpecs scales it into PropArea, since only that re-runs per slider
	Data.PropAreaBase = math.pi * (Radius * (Data.PropScale or 1)) ^ 2
	Data.MaxCaseScale = Specs.MaxCaseScale or ACF.AmmoCaseScale

	GUIData.MaxRoundLength = Length
	GUIData.MinPropLength  = 0.01
	GUIData.MinProjLength  = math.Round(Data.Caliber * 1.5, 2)
	GUIData.MaxPropLength  = math.min(Specs.PropLength, Length - GUIData.MinProjLength)
	GUIData.MaxProjLength  = math.min(Specs.ProjLength or Length, Length - GUIData.MinPropLength)
	-- Missiles cap ProjLength/PropLength well below the airframe's MaxLength, and any round longer
	-- than both components combined is unsatisfiable at every PropRatio. Guns are unaffected, since
	-- their MaxProjLength alone already reaches Length.
	GUIData.MaxRoundLength = math.min(Length, GUIData.MaxProjLength + GUIData.MaxPropLength)
	-- Keeps the bounds consistent for missiles whose ProjLength spec sits below the caliber floor
	GUIData.MinProjLength  = math.min(GUIData.MinProjLength, GUIData.MaxProjLength)
	GUIData.MinCaseScale   = 1
	GUIData.MaxCaseScale   = Data.MaxCaseScale

	-- Without a length a round is as short as it can be, unless its class has a better start
	if Specs.DefaultLength and (Ammo.RoundLength or 0) <= 0 then
		Ammo.RoundLength     = Specs.DefaultLength
		Ammo.PropellantScale = Specs.DefaultPropellant
	end

	ACF.UpdateRoundSpecs(Ammo)

	return Data, GUIData
end

--- Migrates ToolData length fields to the RoundLength/PropRatio representation. Supports plain
--- old-format ToolData (Projectile/Propellant lengths, from dupes/blueprints saved before that
--- representation was replaced) and the older RoundProjectile/RoundPropellant fallback below that.
--- No-ops once RoundLength/PropRatio are already present.
function ACF.VerifyRoundLengthData(ToolData)
	-- Guarding on the value, not just the type: these are declared fields now, so the serializer has
	-- already stamped their defaults (0) by this point and a type check would always pass.
	if isnumber(ToolData.RoundLength) and ToolData.RoundLength > 0 then return end

	local Projectile = isnumber(ToolData.Projectile) and ToolData.Projectile or ACF.CheckNumber(ToolData.RoundProjectile, 0)
	local Propellant = isnumber(ToolData.Propellant) and ToolData.Propellant or ACF.CheckNumber(ToolData.RoundPropellant, 0)
	local Total = Projectile + Propellant

	ToolData.RoundLength = Total
	ToolData.PropRatio   = Total > 0 and (Propellant / Total) or 0
end

--- How much of a round's length a guidance takes up, for weapons where it isn't already part of the body
--- @param Ammo table The ammo type instance, with its bullet data
--- @param Guidance table A guidance or its class
--- @return number Length Length in cm
--- @return boolean Fits Whether the longest round has room for it
function ACF.GetGuidanceLength(Ammo, Guidance)
	local Weapon = Ammo.Weapon

	if Ammo.NoGuidance or not (Weapon and Weapon.GuidanceTakesSpace) then return 0, true end

	local GUIData = Ammo.GUIData
	local Area    = math.pi * (Ammo.BulletData.Caliber * 0.5) ^ 2
	local Length  = math.Round(Guidance.Volume * 1000 / Area, 2) -- From litres to cm3

	return Length, Length + GUIData.MinProjLength + GUIData.MinPropLength <= GUIData.MaxRoundLength
end

-- Guidance that is too big for the round is swapped for none
local function TakeGuidanceLength(Ammo)
	local Weapon = Ammo.Weapon
	if not (Weapon and Weapon.Guidance) then return 0 end

	local Length, Fits = ACF.GetGuidanceLength(Ammo, Weapon.Guidance)
	if Fits then return Length end

	Weapon.Guidance = Classes.GetTypeByName("ACF.Missiles.Guidance.Dumb")()

	return 0
end

--- RoundLength and PropellantScale are stored, PropRatio, ProjLength and PropLength are derived from them.
function ACF.UpdateRoundSpecs(Ammo)
	local Data    = Ammo.BulletData
	local GUIData = Ammo.GUIData

	Data.Tracer   = Ammo.Tracer and math.Round(Data.Caliber * 0.15, 2) or 0
	Data.TwoPiece = Ammo.TwoPiece or false

	-- NeckingScale runs 0 to 1 up to the class's widest case, negative on old rounds until derived from CaseScale
	local MaxCaseScale = Data.MaxCaseScale or ACF.AmmoCaseScale

	if (Ammo.NeckingScale or -1) < 0 then
		local Span = MaxCaseScale - 1

		Ammo.NeckingScale = Span > 0 and math.Clamp(((Ammo.CaseScale or 1) - 1) / Span, 0, 1) or 0
	end

	local CaseScale = 1 + math.Clamp(Ammo.NeckingScale, 0, 1) * (MaxCaseScale - 1)

	Ammo.CaseScale = CaseScale -- Kept for readers of the real ratio

	Data.CaseScale    = CaseScale
	Data.CaseDiameter = Data.Caliber * CaseScale -- Widest point of the round, cased or not

	-- Recomputed from the base, not scaled in place, so repeated slider updates don't compound
	if Data.PropAreaBase then
		Data.PropArea = Data.PropAreaBase * (1 + (CaseScale * CaseScale - 1) * ACF.AmmoCaseFill)
	end

	local GuidanceLength = TakeGuidanceLength(Ammo)
	local MinLength      = GUIData.MinProjLength + GUIData.MinPropLength + GuidanceLength
	local RoundLength    = math.Clamp(Ammo.RoundLength or 0, MinLength, GUIData.MaxRoundLength)
	local FreeLength     = RoundLength - GuidanceLength -- Left for the projectile and propellant

	-- MinProjLength keeps ProjMass above zero
	local RatioMin = math.max(0, 1 - GUIData.MaxProjLength / FreeLength)
	local RatioMax = math.min(1, GUIData.MaxPropLength / FreeLength, 1 - GUIData.MinProjLength / FreeLength)
	-- PropellantScale runs 0 to 1 over what this length allows, negative on old rounds until derived from PropRatio
	if (Ammo.PropellantScale or -1) < 0 then
		local Span = RatioMax - RatioMin

		Ammo.PropellantScale = Span > 0 and math.Clamp(((Ammo.PropRatio or 0) - RatioMin) / Span, 0, 1) or 0
	end

	local PropRatio = Lerp(math.Clamp(Ammo.PropellantScale, 0, 1), RatioMin, RatioMax)

	Ammo.PropRatio = PropRatio -- Kept for readers of the real share

	local PropLength = math.Round(FreeLength * PropRatio, 2)

	-- TelescopeRatio lets the projectile bore into the propellant. Only types that opt in via
	-- CanTelescope have the field, so anything else reads as 0.
	local TelescopeRatio = 0

	if Ammo.CanTelescope then
		local MaxTelescope = Ammo.MaxTelescopeRatio or 1

		-- Negative on old rounds until derived from TelescopeRatio
		if (Ammo.TelescopeScale or -1) < 0 then
			Ammo.TelescopeScale = math.Clamp((Ammo.TelescopeRatio or 0) / MaxTelescope, 0, 1)
		end

		TelescopeRatio      = math.Clamp(Ammo.TelescopeScale, 0, 1) * MaxTelescope
		Ammo.TelescopeRatio = TelescopeRatio -- Kept for readers of the real ratio
	end

	local BaseProjLength  = FreeLength * (1 - PropRatio)
	local TelescopeLength = math.Round(math.min(PropLength * TelescopeRatio, GUIData.MaxProjLength - BaseProjLength), 2)
	local ProjLength      = math.Round(BaseProjLength + TelescopeLength, 2)

	Data.RoundLength     = RoundLength
	Data.GuidanceLength  = GuidanceLength
	Data.PropRatio       = PropRatio
	Data.TelescopeRatio  = TelescopeRatio
	Data.TelescopeLength = TelescopeLength
	Data.ProjLength      = ProjLength
	Data.PropLength      = PropLength

	ACF.UpdateRoundVolumes(Ammo)
end

--- Re-run by ammo types that resize the projectile after UpdateRoundSpecs, since a telescoped rod hollows the case by its area
function ACF.UpdateRoundVolumes(Ammo)
	local Data       = Ammo.BulletData
	local ProjVolume = Data.ProjArea * Data.ProjLength
	local PropVolume = math.max(0, Data.PropArea * Data.PropLength - Data.ProjArea * Data.TelescopeLength)

	Data.PropMass    = PropVolume * ACF.PDensity * 0.001 -- Powder density converted from g to kg
	Data.RoundVolume = ProjVolume + PropVolume

	Ammo.GUIData.ProjVolume = ProjVolume
end

-- Using Simplified Garzke and Dulin Empirical Formula
-- See: http://www.navweaps.com/index_tech/tech-109.pdf
-- Speed in m/s, Mass in kg, Caliber in mm
-- Returns penetration in mm
function ACF.Penetration(Speed, Mass, Caliber)
	local Constant = 0.0004689 -- The constant is actually called "s"

	Mass    = Mass * 2.20462 -- From kg to lb
	Speed   = Speed * 3.28084 -- From m/s to ft/s
	Caliber = Caliber * ACF.MmToInch

	return Constant * Mass ^ 0.55 * Caliber ^ -0.65 * Speed ^ 1.1 * ACF.InchToMm
end

-- Inverse of ACF.Penetration, solved for Speed (Penetration in mm, Mass in kg, Caliber in mm, returns speed in m/s)
function ACF.CalcSpeed(Penetration, Mass, Caliber)
	local Constant = 0.0004689

	Mass        = Mass * 2.20462 -- From kg to lb
	Caliber     = Caliber * ACF.MmToInch
	Penetration = Penetration * ACF.MmToInch

	local Speed = (Penetration / (Constant * Mass ^ 0.55 * Caliber ^ -0.65)) ^ (1 / 1.1)

	return Speed / 3.28084 -- From ft/s to m/s
end

function ACF.MuzzleVelocity(PropMass, ProjMass, Efficiency)
	local Energy = PropMass * ACF.PropImpetus * (Efficiency or 1) * 1000 -- In joules

	return (2 * Energy / ProjMass) ^ 0.5
end

-- Estimates a rocket motor's burnout speed via the rocket equation, drag ignored, in m/s.
function ACF.MissileMuzzleVel(NoThrust, Round, ProjMass, PropMass)
	if NoThrust or PropMass <= 0 then return 0, 0 end

	ProjMass = ProjMass + (Round.InertMass or 0) -- Mass of its body, for missiles that count it

	local FuelConsumption = Round.FuelConsumption * 0.001
	local TotalLength     = PropMass / (FuelConsumption * Round.Thrust)
	local MassStart       = ProjMass + PropMass * (1 - Round.StarterPercent)
	local SpeedBoost      = Round.StarterPercent * TotalLength * Round.Thrust / (ProjMass + PropMass * 0.5)
	local TopSpeed        = SpeedBoost + (1 / FuelConsumption) * math.log(MassStart / ProjMass)
	local AvgSpeed        = (SpeedBoost + TopSpeed) * 0.5

	return TopSpeed * ACF.InchToMeter, AvgSpeed * ACF.InchToMeter
end

function ACF.Kinetic(Speed, Mass)
	Speed = Speed * ACF.InchToMeter -- From in/s to m/s

	return {
		Kinetic = Mass * 0.5 * Speed ^ 2 * 0.001, --Energy in KiloJoules
		Momentum = Speed * Mass,
	}
end

-- The weapon family a round belongs to, kept as a plain string on ToolData. Classes are keyed by
-- fully qualified name now, so the family is read off the FQN root instead of a registry table.
local Destinies = {
	["ACF.Guns"]        = "Weapons",
	["ACF.Missiles"]    = "Missiles",
	["ACF.Piledrivers"] = "Piledrivers",
}

function ACF.FindWeaponrySource(ID)
	if not ID then return end

	local Class = Classes.GetTypeByName(ID)
	local Name  = Class and Classes.GetTypeName(Class) or ID

	for Root, Destiny in pairs(Destinies) do
		if Name == Root or Name:sub(1, #Root + 1) == Root .. "." then
			return Destiny, Root
		end
	end
end

local BlacklistCount = 0
-- This is suboptimal. It works similarly to how engines do iirc for performance data, but still...
-- TODO: Redo this as to be dynamic? Is that possible?
function ACF.GetWeaponBlacklist(Whitelist)
	local Result = {}

	BlacklistCount = BlacklistCount + 1
	local HookName = "ACF Weapon Blacklist " .. BlacklistCount

	hook.Add("ACF_OnLoadAddon", HookName, function()
		for _, TypeFQN in ipairs(Classes.GetSubtypeFQNs("ACF.Weapons.BaseWeapon")) do
			local Allowed = false
			local Class   = Classes.GetTypeByName(TypeFQN)

			while Class do
				if Whitelist[Classes.GetTypeName(Class)] then Allowed = true break end
				if Class.IsWeaponOption then
					Class = Classes.GetBaseClass(Class)
				else
					break
				end
			end

			if not Allowed then
				Result[TypeFQN] = true
			end
		end

		hook.Remove("ACF_OnLoadAddon", HookName)
	end)

	return Result
end

function ACF.RoundShellCapacity(PropMass, ProjArea, Caliber, ProjLength)
	local PropEnergy = ACF.PropImpetus * PropMass
	local MinWall = 0.2 + ((PropEnergy / ProjArea) ^ 0.7) * 0.035 --The minimal shell wall thickness required to survive firing at the current energy level
	local Length = math.max(ProjLength - MinWall, 0)
	local Radius = math.max((Caliber * 0.5) - MinWall, 0)
	local Volume = math.pi * Radius ^ 2 * Length

	return Volume, Length, Radius --Returning the cavity volume and the minimum wall thickness
end

function ACF.RicoProbability(Rico, Speed)
	local MinAngle = math.min(Rico - Speed * 0.066, 89)

	return {
		Min = math.Round(math.max(MinAngle, 0.01), 2),
		Mean = math.Round(math.max(MinAngle + (90 - MinAngle) / 2, 0.01), 2),
		Max = 90
	}
end

-- Formula from https://mathscinotes.wordpress.com/2013/10/03/parameter-determination-for-pejsa-velocity-model/
-- not terribly accurate for acf, particularly small caliber (7.62mm off by 120 m/s at 800m), but is good enough for quick indicator
-- Speed in m/s, Range in m
-- Result in in/s
function ACF.GetRangedSpeed(Speed, DragCoef, Range)
	local V0    = Speed * ACF.MeterToInch * ACF.Scale --initial velocity
	local D0    = DragCoef * V0 ^ 2 / ACF.DragDiv --initial drag
	local K1    = (D0 / (V0 ^ 1.5)) ^ -1 --estimated drag coefficient
	local Limit = 200 * K1 * V0 ^ 0.5 / 3937 -- Maximum possible range

	if Range >= Limit then return 0 end

	return (V0 ^ 0.5 - ((Range * ACF.MeterToInch) / (2 * K1))) ^ 2
end

function ACF.GetWeaponValue(Key, Caliber, Class, Weapon)
	if not isstring(Key) then return end

	if istable(Weapon) and Weapon[Key] then
		return Weapon[Key]
	end

	if not istable(Class) then return end

	local Values = Class[Key]

	if not Values then return end
	if not istable(Values) then return Values end
	if not isnumber(Caliber) then return end

	local Bounds  = Class.CaliberLimits
	local Percent = (Caliber - Bounds.Min) / (Bounds.Max - Bounds.Min)

	return Lerp(Percent, Values.Min, Values.Max)
end

--- Suffix of the network keys a crate's round data goes under, empty for its first kind of round
function ACF.GetCrateNWSuffix(Profile)
	return (Profile or 0) > 0 and "#" .. Profile or ""
end

do -- MARK: Mixed crates
	local function GetLength(BulletData)
		return BulletData.RoundLength or (BulletData.PropLength + BulletData.ProjLength)
	end

	-- Fields every kind has the same value for. Type specific ones like HEAT's standoff drop out
	local function GetSharedFields(List)
		local Shared = {}

		for Key, Value in pairs(List[1]) do
			local Same = true

			for Index = 2, #List do
				if List[Index][Key] ~= Value then Same = false break end
			end

			if Same then Shared[Key] = Value end
		end

		return Shared
	end

	--- Bullet data a crate's slots are sized for, the longest and widest of the kinds it holds.
	--- Has what every kind shares and their biggest RoundLength, CaseScale and CaseDiameter, nothing type specific
	function ACF.GetSlotBulletData(List)
		local First = List[1]
		local Slot  = GetSharedFields(List)

		-- The crate's, not the kind's
		Slot.Caliber     = First.Caliber
		Slot.TwoPiece    = First.TwoPiece
		Slot.CaseScale   = First.CaseScale
		Slot.RoundLength = 0

		for _, BulletData in ipairs(List) do
			Slot.RoundLength = math.max(Slot.RoundLength, GetLength(BulletData))

			-- No CaseScale means the class' widest case
			if Slot.CaseScale and BulletData.CaseScale then
				Slot.CaseScale = math.max(Slot.CaseScale, BulletData.CaseScale)
			else
				Slot.CaseScale = nil
			end

			if BulletData.CaseDiameter then
				Slot.CaseDiameter = math.max(Slot.CaseDiameter or 0, BulletData.CaseDiameter)
			end
		end

		return Slot
	end

	--- Scales round counts to fill Capacity exactly, keeping their proportions. The last one takes what's left
	function ACF.FitRoundCounts(Counts, Capacity)
		local Fitted, Total = {}, 0

		for Index, Count in ipairs(Counts) do
			Fitted[Index] = math.max(0, math.floor(Count))
			Total         = Total + Fitted[Index]
		end

		if Total > 0 and Total ~= Capacity then
			local Left = Capacity

			for Index, Count in ipairs(Fitted) do
				local Scaled = math.min(Left, math.Round(Count * Capacity / Total))

				Fitted[Index] = Index == #Fitted and Left or Scaled
				Left          = Left - Fitted[Index]
			end
		end

		return Fitted
	end

	--- Sets one round count to an exact value, the others split what's left of Capacity in their proportions.
	--- Every count keeps at least one round
	function ACF.SetRoundCount(Counts, Index, Value, Capacity)
		local Amount = #Counts
		local Result = {}

		if Amount == 1 then return { Capacity } end

		Value = math.Clamp(math.Round(Value), 1, math.max(1, Capacity - (Amount - 1)))

		local Left, Weight = math.max(0, Capacity - Value - (Amount - 1)), 0

		for Other, Count in ipairs(Counts) do
			if Other ~= Index then Weight = Weight + math.max(0, Count) end
		end

		-- Largest remainder, so the counts add up exactly
		local Remainders = {}

		for Other, Count in ipairs(Counts) do
			if Other == Index then
				Result[Other] = Value
			else
				local Share = Weight > 0 and Left * math.max(0, Count) / Weight or Left / (Amount - 1)

				Result[Other]     = 1 + math.floor(Share)
				Remainders[Other] = Share - math.floor(Share)
			end
		end

		local Total = 0

		for _, Count in ipairs(Result) do Total = Total + Count end

		while Total < Capacity and next(Remainders) do
			local Best

			for Other, Remainder in pairs(Remainders) do
				if not Best or Remainder > Remainders[Best] then Best = Other end
			end

			Result[Best]     = Result[Best] + 1
			Remainders[Best] = nil
			Total            = Total + 1
		end

		return Result
	end

	local KindColors = {}

	--- Color a kind of round is shown in, by its position in the crate's list
	function ACF.GetRoundKindColor(Index)
		local KindColor = KindColors[Index]

		if not KindColor then
			KindColor = HSVToColor(((Index - 1) * 72 + 120) % 360, 0.6, 0.9)
			KindColors[Index] = KindColor
		end

		return KindColor
	end

	function ACF.PackColor(Col)
		return bit.lshift(Col.r, 16) + bit.lshift(Col.g, 8) + Col.b
	end

	function ACF.UnpackColor(Packed)
		return Color(bit.band(bit.rshift(Packed, 16), 255), bit.band(bit.rshift(Packed, 8), 255), bit.band(Packed, 255))
	end

	-- The color each one follows, the crate's own if it isn't here
	local InheritedColor = { Smoke = "Tracer" }

	--- "Tracer" or "Smoke" color of a crate's kind of round, and whether the kind overrides it
	function ACF.GetKindColor(Entity, Profile, Which)
		local Packed = Entity:GetNW2Int(Which .. "Color" .. ACF.GetCrateNWSuffix(Profile), -1)

		if Packed >= 0 then return ACF.UnpackColor(Packed), true end

		local Inherited = InheritedColor[Which]

		return Inherited and ACF.GetKindColor(Entity, Profile, Inherited) or Entity:GetColor(), false
	end

	--- Tracer color of a crate's kind of round, the crate's own color unless the kind overrides it
	function ACF.GetTracerColor(Entity, Profile)
		local Col = ACF.GetKindColor(Entity, Profile, "Tracer")

		return Col
	end

	--- Smoke color of a crate's kind of round, its tracer color unless the kind overrides it
	function ACF.GetSmokeColor(Entity, Profile)
		local Col = ACF.GetKindColor(Entity, Profile, "Smoke")

		return Col
	end

	--- What a crate calls each kind of round. Custom names stay as they are, the same auto name twice gets a number
	function ACF.NameRoundKinds(CustomNames, AutoNames)
		local Names, Seen = {}, {}

		for Index, AutoName in ipairs(AutoNames) do
			local Custom = string.Trim(CustomNames[Index] or "")

			if Custom ~= "" then
				Names[Index] = Custom
			else
				local Count = (Seen[AutoName] or 0) + 1

				Seen[AutoName] = Count
				Names[Index]   = Count > 1 and AutoName .. " (" .. Count .. ")" or AutoName
			end
		end

		return Names
	end

	--- Whether an ammo type has a "Tracer" or "Smoke" color you can pick
	function ACF.HasKindColor(Type, Which)
		return Type ~= nil and Classes.GetTypeFieldByName(Type, Which .. "Color") ~= nil
	end

	function ACF.HasSmokeColor(Type)
		return ACF.HasKindColor(Type, "Smoke")
	end

	--- Same as ACF.HasSmokeColor, for a crate's kind of round
	function ACF.KindHasSmokeColor(Entity, Profile)
		local Name = Entity:GetNW2String("AmmoType" .. ACF.GetCrateNWSuffix(Profile), "")

		return ACF.HasSmokeColor(Classes.GetTypeByName(Name))
	end
end

do -- MARK: Ammo capacity

	-- Packing constants
	local HEX_SPACING = 0.866 -- sqrt(3)/2 for hexagonal packing Y-axis spacing
	local HEX_OFFSET  = 0.5   -- Z-axis offset for alternating rows

	-- Math functions
	local floor = math.floor
	local max   = math.max
	local cos   = math.cos
	local sin   = math.sin
	local rad   = math.rad
	local deg   = math.deg
	local atan2 = math.atan2
	local pi    = math.pi

	local function GetModelDimensions(Round)
		-- Use ActualLength and ActualWidth if provided
		if Round.ActualLength and Round.ActualWidth then return Round.ActualLength, Round.ActualWidth end

		-- Use the dimensions of the actual model otherwise
		local ModelPath = (not Round.IgnoreRackModel and Round.RackModel) or Round.Model
		local ModelData = ACF.ModelData.GetModelData(ModelPath)

		if not ModelData or not ModelData.Size then
			return nil
		end

		local Size = ModelData.Size

		return Size.x, max(Size.y, Size.z)
	end

	--- What a crate or menu shows for a round that has a model, see CLASS:GetLook in ap.lua
	function ACF.GetModelLook(Model)
		local ModelData = ACF.ModelData.GetModelData(Model)

		return { Model = Model, Offset = ModelData and ModelData.Center and Vector(-ModelData.Center.x, 0, 0) or Vector() }
	end

	ACF.GetModelDimensions = GetModelDimensions

	local function GetRoundProperties(Class, ToolData, BulletData)
		local Caliber = ToolData.Caliber
		local Round   = Class.Round
		local Length, Diameter = GetModelDimensions(Round)

		if Length then
			return Vector(Length, Diameter, Diameter)
		end

		-- The case, not the projectile, sizes the cylinder the crate has to find room for
		Diameter = Caliber * (BulletData.CaseScale or ACF.GetMaxCaseScale(Class)) * MM_TO_CM
		-- RoundLength, not PropLength + ProjLength -- ProjLength already includes any telescoped
		-- overlap into the propellant, so summing them would double-count that overlap.
		Length   = BulletData.RoundLength or (BulletData.PropLength + BulletData.ProjLength)

		-- Two-piece ammo stores each piece separately, so the stored unit is half the round's length.
		if BulletData.TwoPiece then Length = Length * 0.5 end

		return Vector(Length, Diameter, Diameter) / ACF.InchToCm
	end

	ACF.GetRoundProperties = GetRoundProperties

	do -- MARK: Box Ammo Crate Functions

		-- Hex packing given a count and round size
		local function HexDimY(count, size) return (count - 1) * size * HEX_SPACING + size end
		local function HexDimZ(count, size) return count * size + size * HEX_OFFSET end

		-- Inverse: how many fit in a given dimension
		local function HexCountY(dim, size) return floor((dim - size) / (size * HEX_SPACING) + 1) end
		local function HexCountZ(dim, size) return floor((dim - size * HEX_OFFSET) / size) end

		function ACF.GetCrateDimensions(arrangement, roundSize, hexPack)
			if hexPack then
				local dimensions = Vector(
					arrangement.x * roundSize.x,
					HexDimY(arrangement.y, roundSize.y),
					HexDimZ(arrangement.z, roundSize.z)
				)

				return dimensions, true
			end

			return Vector(arrangement.x, arrangement.y, arrangement.z) * roundSize, false
		end

		function ACF.GetRoundOffset(x, y, z, roundSize, hexPack)
			local localX = (x - 1) * roundSize.x

			if hexPack then
				return Vector(
					localX,
					(y - 1) * roundSize.y * HEX_SPACING,
					(z - 1) * roundSize.z + ((y - 1) % 2) * roundSize.z * HEX_OFFSET
				)
			end

			return Vector(localX, (y - 1) * roundSize.y, (z - 1) * roundSize.z)
		end

		function ACF.GetCrateSizeFromProjectileCounts(CountX, CountY, CountZ, Class, ToolData, BulletData, hexPack)
			local roundSize = GetRoundProperties(Class, ToolData, BulletData)

			return ACF.GetCrateDimensions(Vector(CountX, CountY, CountZ), roundSize, hexPack)
		end

		function ACF.GetMaxCounts(roundSize, maxLength, maxWidth, hexPack)
			local maxX = max(1, floor(maxLength / roundSize.x))
			local maxY = hexPack and HexCountY(maxWidth, roundSize.y) or floor(maxWidth / roundSize.y)
			local maxZ = hexPack and HexCountZ(maxWidth, roundSize.z) or floor(maxWidth / roundSize.z)

			return maxX, max(1, maxY), max(1, maxZ)
		end

		function ACF.GetProjectileCountsFromCrateSize(Size, Class, ToolData, BulletData, hexPack)
			local roundSize = GetRoundProperties(Class, ToolData, BulletData)
			local countX    = max(1, floor(Size.x / roundSize.x))
			local countY    = hexPack and HexCountY(Size.y, roundSize.y) or floor(Size.y / roundSize.y)
			local countZ    = hexPack and HexCountZ(Size.z, roundSize.z) or floor(Size.z / roundSize.z)

			return countX, max(1, countY), max(1, countZ)
		end

		--- Cassettes wrap `stacks` layers of rounds around a conveyor `width` by `height` rounds across.
		--- Two piece rounds lie end to end along X, the conveyor leaves no room to pair them across the ring.
		function ACF.GetCassetteGrid(stacks, width, height, twoPiece)
			return Vector(twoPiece and 2 or 1, width + 2 * stacks, height + 2 * stacks)
		end

		--- True for grid cells inside the conveyor, which hold no rounds.
		function ACF.IsCassetteVoid(y, z, stacks, width, height)
			return y > stacks and y <= stacks + width and z > stacks and z <= stacks + height
		end

		--- Most stacks, conveyor width and conveyor height for a crate `gridY` by `gridZ` rounds across.
		--- The stacks wrap both sides of the conveyor, so they eat into its room twice.
		function ACF.GetCassetteMaxCounts(stacks, gridY, gridZ)
			local wrap = 2 * math.Clamp(stacks, 1, 2)

			return 2, max(1, gridY - wrap), max(1, gridZ - wrap)
		end

		function ACF.GetCassetteCapacity(stacks, width, height)
			local grid = ACF.GetCassetteGrid(stacks, width, height)

			return grid.y * grid.z - width * height
		end
	end

	do -- MARK: Drums
		---------------------------------------------------------------------------
		-- Drum geometry:
		-- - Rounds are arranged in rings around a central axis (the drum's Z axis)
		-- - roundSize: x = length, y = diameter, z = diameter (rounds are cylindrical)
		-- - The inner radius is where the innermost faces of a ring meet
		--
		-- Two layouts exist, one per container shape. They differ in how a round sits,
		-- which decides what round length pays for -- and so in what the primary count
		-- (the X slider) even means. The locals stay named for the round orientation,
		-- which is the actual geometric distinction; the player-facing name is in Name:
		-- - Horizontal ("Cylinder", shown as "Carousel"): rounds lie flat pointing inward,
		--   the way a T-72's autoloader holds them, so LENGTH sets the diameter. X is
		--   ROUNDS PER RING; layers stack along Z a DIAMETER apart.
		-- - Vertical ("CylinderVertical", shown as "Drum"): rounds stand on end like
		--   cartridges in a drum magazine, so LENGTH sets the height of each stack. X is
		--   the NUMBER OF HEX RINGS filling the disk; stacks are a LENGTH apart.
		--
		-- Every layout exposes the same interface so callers never branch on shape:
		--   MinPrimary, PrimaryLabel, SecondaryLabel  (fields)
		--   GetMaxPrimary(roundSize, maxDiameter, hexPack)
		--   GetMaxStacks(roundSize, maxHeight, hexPack)
		--   GetPerDisk(primary)   -- rounds in one disk, which is NOT always the primary
		--   GetDimensions(primary, numStacks, roundSize, hexPack)
		--   GetRoundOffset(index, primary, numStacks, roundSize, hexPack)
		--   GetRoundAngle(ringAngle) -- which way a round placed by GetRoundOffset points, its length along X
		--
		-- Capacity is always GetPerDisk(primary) * numStacks.
		---------------------------------------------------------------------------

		local MIN_ROUNDS_PER_RING = 6

		-- Calculate inner radius from rounds per ring and round diameter
		local function GetInnerRadius(roundsPerRing, roundDiameter)
			return (roundsPerRing * roundDiameter) / (2 * pi)
		end

		local Horizontal = {
			Name            = "Carousel",
			MinPrimary      = MIN_ROUNDS_PER_RING,
			PrimaryLabel    = "Projectiles (Per Ring)",
			SecondaryLabel  = "Projectiles (Layers)"
		}

		-- Calculate drum height from layers and round diameter
		local function GetDrumHeight(numLayers, roundDiameter, hexPack)
			if numLayers <= 1 then return roundDiameter end

			return roundDiameter + (numLayers - 1) * roundDiameter * (hexPack and HEX_SPACING or 1)
		end

		function Horizontal.GetMaxPrimary(roundSize, maxDiameter)
			local availableForInner = maxDiameter - 2 * roundSize.x

			if availableForInner <= 0 then return MIN_ROUNDS_PER_RING end

			local maxRounds = floor(availableForInner * pi / roundSize.y)

			return max(MIN_ROUNDS_PER_RING, maxRounds)
		end

		--- A layer is exactly its ring; rounds meet tip to tip so there is no room inside it.
		function Horizontal.GetPerDisk(roundsPerRing)
			return roundsPerRing
		end

		function Horizontal.GetMaxStacks(roundSize, maxHeight, hexPack)
			local roundDiameter = roundSize.y

			if maxHeight < roundDiameter then return 1 end

			return max(1, floor((maxHeight - roundDiameter) / (roundDiameter * (hexPack and HEX_SPACING or 1)) + 1))
		end

		function Horizontal.GetDimensions(roundsPerRing, numLayers, roundSize, hexPack)
			local roundDiameter = roundSize.y
			local innerRadius   = GetInnerRadius(roundsPerRing, roundDiameter)
			local drumDiameter  = (innerRadius + roundSize.x) * 2

			return Vector(drumDiameter, drumDiameter, GetDrumHeight(numLayers, roundDiameter, hexPack))
		end

		function Horizontal.GetRoundOffset(index, roundsPerRing, numLayers, roundSize, hexPack)
			local roundLength   = roundSize.x
			local roundDiameter = roundSize.y

			local ringIndex  = (index - 1) % roundsPerRing
			local layerIndex = floor((index - 1) / roundsPerRing)

			local innerRadius    = GetInnerRadius(roundsPerRing, roundDiameter)
			local positionRadius = innerRadius + roundLength / 2

			-- Base angle with hex offset for alternating layers
			local baseAngle = (ringIndex / roundsPerRing) * 360
			local angle     = baseAngle + (hexPack and layerIndex % 2 == 1 and 180 / roundsPerRing or 0)

			-- XY position (drum axis is Z)
			local angleRad = rad(angle)
			local x        = cos(angleRad) * positionRadius
			local y        = sin(angleRad) * positionRadius

			-- Z position
			local z = 0

			if numLayers > 1 then
				local drumHeight = GetDrumHeight(numLayers, roundDiameter, hexPack)
				z = -drumHeight / 2 + roundDiameter / 2 + layerIndex * roundDiameter * (hexPack and HEX_SPACING or 1)
			end

			-- Round points inward: yaw = angle + 180
			return Vector(x, y, z), Angle(0, angle + 180, 0)
		end

		function Horizontal.GetRoundAngle(ringAngle)
			return Angle(0, ringAngle, 0)
		end

		---------------------------------------------------------------------------
		-- Vertical drums pack each disk as a hexagonal lattice, the densest arrangement
		-- of equal circles. The primary count is the number of RINGS, and every ring is
		-- filled completely, so a disk is always a whole hexagon rather than a ring with
		-- a gap in it:
		--   1 ring  = 6                 3 rings = 6 + 12 + 18 = 36
		--   2 rings = 6 + 12 = 18       4 rings = 6 + 12 + 18 + 24 = 60
		-- Ring r holds 6r rounds, and its furthest rounds sit r diameters out.
		---------------------------------------------------------------------------

		local Vertical = {
			Name            = "Drum",
			MinPrimary      = 1,
			PrimaryLabel    = "Projectiles (Rings)",
			SecondaryLabel  = "Projectiles (Stack)"
		}

		-- Rounds stand on end, so a stack of them is exactly that many round lengths tall
		local function GetStackHeight(numStacks, roundLength)
			return max(1, numStacks) * roundLength
		end

		--- How many rounds a disk of `numRings` rings holds, with no centre round.
		function Vertical.GetPerDisk(numRings)
			local rings = max(1, numRings)

			return 3 * rings * (rings + 1)
		end

		--- Places a slot on the hex lattice, in units of round diameters. Slot 1 is the
		-- first round of ring 1; there is no centre round.
		-- Ring r has six corners r out at 60 degree steps, with r-1 rounds evenly spaced
		-- along each edge between them -- those land on lattice points because a hexagon's
		-- side equals its circumradius.
		local function HexLatticePosition(slot)
			if slot <= 0 then return 0, 0 end

			-- Walk out to the ring holding this slot
			local ring  = 1
			local first = 1

			while slot >= first + 6 * ring do
				first = first + 6 * ring
				ring  = ring + 1
			end

			local offset = slot - first
			local corner = floor(offset / ring) -- which of the six edges, 0-5
			local step   = offset % ring        -- how far along that edge

			local fromAngle = rad(corner * 60)
			local toAngle   = rad((corner + 1) * 60)
			local along     = step / ring

			local x = ring * (cos(fromAngle) + (cos(toAngle) - cos(fromAngle)) * along)
			local y = ring * (sin(fromAngle) + (sin(toAngle) - sin(fromAngle)) * along)

			return x, y
		end

		--- The outermost rounds sit numRings diameters out, plus their own radius
		local function GetDiskRadius(numRings, roundDiameter)
			return (max(1, numRings) + 0.5) * roundDiameter
		end

		function Vertical.GetMaxPrimary(roundSize, maxDiameter)
			-- Solving GetDiskRadius(n, d) <= maxDiameter / 2 for n
			return max(1, floor(maxDiameter / (2 * roundSize.y) - 0.5))
		end

		function Vertical.GetMaxStacks(roundSize, maxHeight)
			return max(1, floor(maxHeight / roundSize.x))
		end

		function Vertical.GetDimensions(numRings, numStacks, roundSize)
			local drumDiameter = GetDiskRadius(numRings, roundSize.y) * 2

			return Vector(drumDiameter, drumDiameter, GetStackHeight(numStacks, roundSize.x))
		end

		function Vertical.GetRoundOffset(index, numRings, numStacks, roundSize)
			local roundLength   = roundSize.x
			local roundDiameter = roundSize.y

			local perDisk    = Vertical.GetPerDisk(numRings)
			local stackIndex = floor((index - 1) / perDisk)
			local x, y       = HexLatticePosition((index - 1) % perDisk + 1)

			-- The lattice is in diameters; scale it out to real units
			x = x * roundDiameter
			y = y * roundDiameter

			-- Stacked bottom-up along Z, one round length per level. The disk is already the
			-- densest arrangement there is, so hex packing has nothing left to buy here.
			local stackHeight = GetStackHeight(numStacks, roundLength)
			local z           = -stackHeight / 2 + roundLength / 2 + stackIndex * roundLength

			-- Cylinders have no meaningful facing; yaw outward so the drum still reads as a ring
			local angle = (x == 0 and y == 0) and 0 or deg(atan2(y, x))

			return Vector(x, y, z), Angle(0, angle, 0)
		end

		function Vertical.GetRoundAngle(ringAngle)
			return Angle(-90, ringAngle, 0)
		end

		--- Drum layouts, keyed by the container shape that uses them.
		ACF.DrumLayouts = {
			Cylinder         = Horizontal,
			CylinderVertical = Vertical,
		}

		--- Resolves a container shape class (or a plain shape name) to its short name.
		local function ShapeName(Shape)
			if not Shape then return end
			if isstring(Shape) then return Shape end

			-- Callers pass either the shape class or a live instance of it. GetType is defined on the
			-- class table, so instances inherit it and both cases normalise to the class here.
			local Class = Shape.GetType and Shape:GetType() or Shape
			local Name  = Classes.GetTypeName(Class)

			return Name and (string.match(Name, "[^.]+$") or Name)
		end

		--- True if the given container shape is a drum of any orientation.
		function ACF.IsDrumShape(Shape)
			return ACF.DrumLayouts[ShapeName(Shape)] ~= nil
		end

		--- True if the given container shape wraps its rounds around a conveyor.
		function ACF.IsCassetteShape(Shape)
			local Class = Classes.GetTypeByName("ACF.ContainerShapes." .. (ShapeName(Shape) or ""))

			return Class and Class.IsCassette or false
		end

		--- Returns the drum layout for a container shape, or nil for non-drum shapes.
		function ACF.GetDrumLayout(Shape)
			return ACF.DrumLayouts[ShapeName(Shape)]
		end

		--- Rounds a crate holds for its counts. Two piece rounds take a charge cell and the projectile cell
		--- above it on box crates and drums, so only whole pairs of layers count. Cassettes pair along X instead.
		function ACF.GetCrateCapacity(Shape, CountX, CountY, CountZ, TwoPiece)
			local Layout = ACF.DrumLayouts[ShapeName(Shape)]
			local Layers = TwoPiece and floor(CountZ / 2) or CountZ

			if Layout then return Layout.GetPerDisk(CountX) * Layers end
			if ACF.IsCassetteShape(Shape) then return ACF.GetCassetteCapacity(CountX, CountY, CountZ) end

			return CountX * CountY * Layers
		end

		function ACF.GetDrumCrateSizeFromProjectileCounts(primary, numStacks, Class, ToolData, BulletData, hexPack, Shape)
			local roundSize = GetRoundProperties(Class, ToolData, BulletData)
			local Layout    = ACF.DrumLayouts[Shape] or Horizontal

			return Layout.GetDimensions(primary, numStacks, roundSize, hexPack)
		end
	end
end