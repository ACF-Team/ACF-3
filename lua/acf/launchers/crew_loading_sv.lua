local ACF         = ACF
local Launchers   = ACF.Launchers
local Debug       = ACF.Debug
local TraceLine   = util.TraceLine
local ENTITY      = FindMetaTable("Entity")
local COLOR_RED   = Color(255, 0, 0)
local COLOR_GREEN = Color(0, 255, 0)
local CREW_TYPES  = { "Loader", "Commander", "Gunner" }

-- How fast a weapon gets loaded and what keeps it from being loaded at all. A weapon has to have:
--   BreechPos, BreechAng -> Where rounds go in, local to the weapon
--   CrewsByType          -> Linked crew
--   CurrentCrate         -> Crate the next round comes from, if there is one
--   Autoloader           -> Linked autoloader, if there is one

local FilterWeapon, FilterParent, FilterCrew

local function IsInTheWay(Entity)
	if Entity == FilterWeapon or Entity == FilterParent then return false end
	if Entity.noradius or Entity:IsPlayer() then return false end

	local Class = ENTITY.GetClass(Entity)

	return Class ~= "acf_missile" and not ACF.GlobalFilter[Class] and ACF.SharesContraptionOrOwner(FilterWeapon, Entity)
end

local TraceResult = {}
local TraceConfig = { start = Vector(), endpos = Vector(), filter = true, output = TraceResult }

local function TracePath(Weapon, From, To, Filter)
	FilterWeapon = Weapon
	FilterParent = ENTITY.GetParent(Weapon)

	TraceConfig.start  = From
	TraceConfig.endpos = To
	TraceConfig.filter = Filter

	TraceLine(TraceConfig)

	if Debug.SetDeveloperLevel(2) then
		Debug.SetTarget(Weapon:CPPIGetOwner())
		Debug.Line(From, TraceResult.HitPos, 1, COLOR_GREEN, true)
		Debug.Line(TraceResult.HitPos, To, 1, COLOR_RED, true)
	end

	return TraceResult.Hit
end

do -- MARK: Loaders
	local BlockedCrew = 0 -- Crew that lost sight of the breech during the last rating

	local function CrewFilter(Entity)
		return Entity ~= FilterCrew and IsInTheWay(Entity)
	end

	local function GetCrewEff(Crew, Weapon, Ammo)
		local BreechPos = Weapon:LocalToWorld(Weapon.BreechPos)
		local CrewPos   = Crew:LocalToWorld(Crew.CrewModel.ScanOffsetL)
		local Distance  = CrewPos:Distance(BreechPos) + CrewPos:Distance(Ammo:GetPos())

		FilterCrew = Crew

		local Hit     = TracePath(Weapon, CrewPos, BreechPos, CrewFilter)
		local ShowHit = ACF.LegalChecks and Hit

		ACF.Hints.Set(Crew, "crew_breech_los", ShowHit, ShowHit and { Gun = Weapon, Blocker = TraceResult.Entity } or nil)
		Crew:UpdateOverlay()

		-- A crew member who can't reach the breech contributes nothing
		if Hit then
			BlockedCrew = BlockedCrew + 1

			return 0
		end

		return Crew.TotalEff * ACF.Normalize(Distance, ACF.LoaderWorstDist, ACF.LoaderBestDist)
	end

	--- Rates how well a weapon's autoloader or crew can load it, and updates the requirements of whichever does it
	--- @param CanAutoload boolean Whether an autoloader can feed this weapon
	--- @return number # The load modifier, always a usable value
	--- @return boolean # Whether the autoloader does the loading
	function Launchers.RateLoaders(Weapon, CanAutoload)
		local Autoloader = Weapon.Autoloader

		if CanAutoload and IsValid(Autoloader) and not ACF.IsDestroyed(Autoloader) then
			local Sum, Blocked = Autoloader:GetReloadEffAuto(Weapon, Weapon.CurrentCrate)

			Weapon:SetRequirement("weapon_autoloader_ready", not Blocked, { Autoloader = Autoloader })
			Weapon:SetRequirement("weapon_loader_sight", true)

			return math.Clamp(Sum, ACF.AutoloaderFallbackCoef, ACF.AutoloaderMaxBonus), true
		end

		local Ammo  = IsValid(Weapon.CurrentCrate) and Weapon.CurrentCrate or Weapon
		local Crews = Weapon.CrewsByType or {}
		local Total = 0
		local Count = 0

		BlockedCrew = 0

		for _, Type in ipairs(CREW_TYPES) do
			local TypeSum, TypeCount = ACF.WeightedLinkSum(Crews[Type], GetCrewEff, Weapon, Ammo)

			Total = Total + TypeSum
			Count = Count + TypeCount
		end

		Weapon:SetRequirement("weapon_autoloader_ready", true)
		-- A crewed weapon only stalls once every last crew member has lost sight of the breech
		Weapon:SetRequirement("weapon_loader_sight", BlockedCrew < Count or Count == 0)

		return math.Clamp(Total, ACF.CrewFallbackCoef, ACF.LoaderMaxBonus), false
	end
end

do -- MARK: Breech room
	local function RoomFilter(Entity)
		return not Entity.IsACFAutoloader and IsInTheWay(Entity)
	end

	--- Checks that a round fits behind a weapon's breech, and updates its requirement
	--- @param Length number? How long the round is, there's nothing to check without it
	--- @param Width number? Size of the opening across the weapon
	--- @param Height number? Size of the opening up the weapon
	function Launchers.CheckBreechRoom(Weapon, Length, Width, Height)
		local Room

		if ACF.LegalChecks and Length then
			local Depth  = Weapon.BreechAng:Forward() * Length
			local Offset = Vector()

			-- The second time around is somewhere random in the opening, just in case
			for Try = 1, 2 do
				if Try == 2 then Offset = Vector(0, Width, Height) / 2 * VectorRand() end

				local From = Weapon.BreechPos + Offset
				local To   = From - Depth

				if TracePath(Weapon, Weapon:LocalToWorld(From), Weapon:LocalToWorld(To), RoomFilter) then
					-- Local to the weapon so the drawing follows it
					Room = {
						Blocker = TraceResult.Entity,
						From    = From,
						To      = To,
						HitPos  = Weapon:WorldToLocal(TraceResult.HitPos),
					}

					break
				end
			end
		end

		Weapon:SetRequirement("weapon_breech_room", not Room, Room)
	end
end
