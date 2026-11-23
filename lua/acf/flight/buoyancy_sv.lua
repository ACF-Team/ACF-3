-- Lighter than air: gas cells and hot air envelopes built from armor, lifting with the air they push aside
-- Hydrogen and helium leak out of holes, hydrogen catches fire. Hot air lifts by how much hotter it is than outside

local ACF    = ACF
local Flight = ACF.Flight

local InchToMeter = 0.0254
local Gravity     = 9.81
local Ambient     = 288     -- K
local AirHeat     = 1005    -- J per kg K
local Fabric      = 400     -- K a hot air envelope can take
local LeakRate    = 0.03    -- share of a cell lost per second when it's fully shot through
local BurnRate    = 0.35    -- share of a burning hydrogen cell gone per second
local IgniteOdds  = 0.15    -- chance a hit sets hydrogen alight
local SpreadAfter = 1.5     -- seconds for a fire to reach the next hydrogen cell
local RebuildEvery = 2      -- seconds between looking for new cells
local VentTime    = 30      -- seconds for a wide open vent to let out most of the heat
local HoleVent    = 10      -- how much a leaking hot air cell counts as an open vent

local Gases = {
	Hydrogen = { Lift = true, Burns = true },
	Helium   = { Lift = true },
	HotAir   = { Hot = true },
}

Flight.LiftGases = Gases

-- Every gas cell convex on the aircraft, kept by entity so each entity pushes once
local function Rebuild(State)
	local Old   = State.Gas or {}
	local Cells = {}
	local Count = 0
	local HotVolume = 0

	for Ent in pairs(State.Bodies or {}) do
		local Mesh = IsValid(Ent) and Ent.ACF_Volumetric_Mesh

		if Mesh then
			for ID, Convex in ipairs(Mesh.Convexes) do
				local Kind = Gases[Convex.Material]

				if Kind and Convex.Volume and Convex.Volume > 0 then
					-- Keep what a cell has been through: how full, leaking, burning
					local Cell = Old[Ent] and Old[Ent][ID] or { Fill = 1, Leak = 0 }
					local Volume = Convex.Volume * InchToMeter ^ 3

					Cell.Kind, Cell.Volume, Cell.Center = Convex.Material, Volume, Convex.Centroid

					Cells[Ent] = Cells[Ent] or {}
					Cells[Ent][ID] = Cell

					Count = Count + 1
					if Kind.Hot then HotVolume = HotVolume + Volume end
				end
			end
		end
	end

	-- Air a gas body carries along when it speeds up, half of what it displaces for a round one
	local Volume = 0

	for _, List in pairs(Cells) do
		for _, Cell in pairs(List) do Volume = Volume + Cell.Volume end
	end

	State.Gas = Cells
	State.GasCount = Count
	State.HotVolume = HotVolume
	State.AddedMass = 0.5 * (State.AirDensity or Flight.AirDensity) * Volume
	State.HotAir = State.HotAir or Ambient
	State.GasRebuild = CurTime() + RebuildEvery
end

-- A hydrogen fire: the cell burns off fast and the ones next to it go up soon after
local function Ignite(State, Ent, ID, Cell)
	if Cell.Burning then return end

	Cell.Burning = CurTime()

	local Pos = Ent:LocalToWorld(Cell.Center)
	local Filler = math.Clamp(Cell.Volume * Cell.Fill * 0.01, 0.5, 200)

	ACF.Damage.explosionEffect(Pos, nil, Filler)
	ACF.Damage.createExplosion(Pos, Filler, 0, { Ent }, ACF.Damage.Objects.DamageInfo(Ent, Ent))

	hook.Run("ACF_OnGasCellIgnited", State.Base, Ent, ID)
end

local function Spread(State, From, Cell, Now)
	if not Cell.Burning or Now - Cell.Burning < SpreadAfter or Cell.Spread then return end

	Cell.Spread = true

	local Origin = From:LocalToWorld(Cell.Center)
	local Reach  = (Cell.Volume ^ (1 / 3)) * 1.6 / InchToMeter

	for Ent, List in pairs(State.Gas) do
		if IsValid(Ent) then
			for ID, Other in pairs(List) do
				if Other.Kind == "Hydrogen" and not Other.Burning and Other.Fill > 0.05 and Ent:LocalToWorld(Other.Center):Distance(Origin) < Reach then
					Ignite(State, Ent, ID, Other)
				end
			end
		end
	end
end

--- Lift from every gas cell on the aircraft for this tick, and the leaking, burning and heating behind it
function Flight.ApplyBuoyancy(State, Dt)
	local Now = CurTime()

	if not State.Gas or (State.GasRebuild or 0) < Now then Rebuild(State) end
	if State.GasCount == 0 then
		State.HotHeat, State.HotVent, State.HotLift, State.Buoyancy = 0, 0, 0, 0
		return
	end

	local HotVolume = State.HotVolume

	-- Holes in a hot air envelope let the heat out like the vent does
	local Vent = State.HotVent or 0

	if HotVolume > 0 then
		for _, List in pairs(State.Gas) do
			for _, Cell in pairs(List) do
				if Cell.Leak > 0 and Gases[Cell.Kind].Hot then Vent = Vent + Cell.Leak * HoleVent * Cell.Volume / HotVolume end
			end
		end

		-- Hot air: burners heat it, the envelope and the vent lose it to the air outside
		local Mass  = (State.AirDensity or Flight.AirDensity) * HotVolume
		local Loss  = Flight.HotAirLoss(State, State.HotAir) + Vent * Mass * AirHeat * (State.HotAir - Ambient) / VentTime
		local Heat  = State.HotHeat or 0

		State.HotAir = math.Clamp(State.HotAir + (Heat - Loss) / (Mass * AirHeat) * Dt, Ambient, Fabric)
	end

	State.HotHeat = 0
	State.HotVent = 0

	local Rho = State.AirDensity or Flight.AirDensity
	local Hot = HotVolume > 0 and Rho * (1 - Ambient / State.HotAir) or 0
	local Base = State.Base
	local Total = 0

	State.HotLift = Hot * HotVolume * Gravity

	for Ent, List in pairs(State.Gas) do
		if IsValid(Ent) then
			local Lift, Sum = 0, Vector()

			for _, Cell in pairs(List) do
				if Cell.Burning then
					Cell.Fill = math.max(Cell.Fill - BurnRate * Dt, 0)
					Spread(State, Ent, Cell, Now)
				elseif Cell.Leak > 0 then
					Cell.Fill = math.max(Cell.Fill - Cell.Leak * Dt, 0)
				end

				local Push = Gases[Cell.Kind].Hot and Hot * Cell.Volume or Rho * Cell.Volume * Cell.Fill

				Lift = Lift + Push
				Sum  = Sum + Cell.Center * Push
			end

			if Lift > 0 then
				local Pos = Ent:LocalToWorld(Sum / Lift)
				local Force = Lift * Gravity

				Flight.AddForceRaw(Base, 0, 0, Force, Pos.x, Pos.y, Pos.z)
				Total = Total + Force
			end
		end
	end

	State.Buoyancy = Total
end

--- Holes let the gas out, the worse the hit the faster. Hydrogen may catch fire
function Flight.DamageGasCell(State, Ent, ConvexID)
	local List = State.Gas and State.Gas[Ent]
	local Cell = List and List[ConvexID]
	if not Cell then return end

	local Convex = Ent.ACF_Volumetric_Mesh and Ent.ACF_Volumetric_Mesh.Convexes[ConvexID]
	if not Convex or not Convex.MaxHealth or Convex.MaxHealth <= 0 then return end

	local Damage = 1 - math.Clamp((Convex.Health or 0) / Convex.MaxHealth, 0, 1)

	-- Shot to bits it empties in a few seconds, a few holes take minutes
	Cell.Leak = Damage >= 1 and 10 * LeakRate or LeakRate * Damage

	if Cell.Kind == "Hydrogen" and Damage > (Cell.LastDamage or 0) and math.random() < IgniteOdds then Ignite(State, Ent, ConvexID, Cell) end

	Cell.LastDamage = Damage
end

--- Burners add heat here every tick, W
function Flight.AddHotAirHeat(State, Watts)
	State.HotHeat = (State.HotHeat or 0) + Watts
end

--- Opens the top of the envelope this tick, 0 to 1
function Flight.VentHotAir(State, Share)
	State.HotVent = math.max(State.HotVent or 0, Share)
end

--- Heat the envelope loses through the fabric at a temperature, W. A sport balloon holds its height on about 15 percent of its burner
function Flight.HotAirLoss(State, Temperature)
	return 35 * (State.HotVolume or 0) ^ (2 / 3) * (Temperature - Ambient)
end

--- Temperature the hot air needs to lift this many newtons, capped at what the fabric takes
function Flight.HotAirFor(State, Newtons)
	local Most = (State.AirDensity or Flight.AirDensity) * (State.HotVolume or 0) * Gravity
	if Most <= 0 then return Ambient end

	local Share = Newtons / Most
	if Share >= 1 - Ambient / Fabric then return Fabric end

	return math.max(Ambient / (1 - Share), Ambient)
end

--- Heat to bring the hot air to a temperature in some seconds and keep it there, W. Negative when it has to cool
function Flight.HotAirHeatFor(State, Temperature, Seconds)
	local Mass = (State.AirDensity or Flight.AirDensity) * (State.HotVolume or 0)

	local Now  = State.HotAir or Ambient

	return Flight.HotAirLoss(State, Now) + Mass * AirHeat * (Temperature - Now) / Seconds
end

--- Share of the vent to open to let out this much heat, W
function Flight.HotAirVentFor(State, Watts)
	local Mass = (State.AirDensity or Flight.AirDensity) * (State.HotVolume or 0)
	local Spare = Mass * AirHeat * ((State.HotAir or Ambient) - Ambient) / VentTime

	return Spare > 0 and math.Clamp(Watts / Spare, 0, 1) or 0
end
