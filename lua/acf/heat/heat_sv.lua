-- Temperatures in kelvin above ambient: running engines warm toward a temperature set by their load, firing guns heat with every shot, and everything cools back down
local ACF  = ACF
local Heat = ACF.Heat

Heat.Interval     = 0.5 -- Seconds between updates
Heat.MaxTemp      = 100 -- Kelvin above ambient shown as full heat, which nothing goes past
Heat.IdleTemp     = 50 -- Kelvin above ambient an idling engine settles at
Heat.FullLoadTemp = 100 -- Kelvin above ambient an engine settles at on full power
Heat.ElectricHeat = 0.4 -- Share of a fuel engine's heat an electric motor gives off at the same load
Heat.WarmTime     = 15 -- Seconds a running engine takes to get most of the way to its temperature
Heat.CoolTime     = 120 -- Seconds anything takes to lose most of its heat
Heat.ShotTemp     = 5000 -- Kelvin a gun gains per kilogram of propellant burnt in each kilogram of gun
Heat.MinTemp      = 0.5 -- Kelvin above ambient below which a part is back at ambient
Heat.NetworkStep  = 0.02 -- Networked values are rounded to this fraction of MaxTemp

Heat.Values   = Heat.Values or {} -- Entity -> kelvin above ambient
Heat.Watchers = Heat.Watchers or {} -- Optic controller in thermal -> true while someone looks through it

local Values = Heat.Values
local Sent   = {} -- Entity -> last networked value
local Last   = {} -- Entity -> time of its last update

--- Temperature a running engine warms toward, from idle at no load to full load at peak power
--- @param Engine entity
--- @return number Kelvin above ambient
function Heat.GetEngineTemp(Engine)
	local Power = Engine.Throttle * Engine.Torque * Engine.FlyRPM / 9548.8
	local Temp  = Heat.IdleTemp + (Heat.FullLoadTemp - Heat.IdleTemp) * math.Clamp(Power / Engine.PeakPower, 0, 1)

	return Engine.IsElectric and Temp * Heat.ElectricHeat or Temp
end

local function Network(Ent, Value)
	local Step    = Heat.NetworkStep
	local Rounded = math.Round(Value / Heat.MaxTemp / Step) * Step

	if (Sent[Ent] or 0) == Rounded then return end

	Sent[Ent] = Rounded ~= 0 and Rounded or nil
	Ent:SetNW2Float("ACF_Heat", Rounded)
end

--- Moves an entity's heat toward a target temperature, at most once per update interval, so it is cheap to call every tick
--- @param Ent entity
--- @param Target number Kelvin above ambient the entity warms or cools toward, 0 to cool down
function Heat.Update(Ent, Target)
	local Now  = CurTime()
	local Time = Now - (Last[Ent] or Now - Heat.Interval)

	if Time < Heat.Interval then return end

	local Value = Values[Ent] or 0
	local Rate  = Target > Value and Heat.WarmTime or Heat.CoolTime

	Value = Target + (Value - Target) * math.exp(-Time / Rate)

	if Value >= Heat.MinTemp or Target > 0 then
		Values[Ent] = Value
		Last[Ent]   = Now
	else
		Values[Ent] = nil
		Last[Ent]   = nil
	end
end

-- Cools whatever isn't updating itself, and networks the latest heat of everything once per interval, however often it was updated
local function Cool()
	local Now = CurTime()

	for Ent in pairs(Values) do
		if not IsValid(Ent) then
			Values[Ent] = nil
			Last[Ent]   = nil
			Sent[Ent]   = nil
		elseif Now - (Last[Ent] or 0) >= Heat.Interval * 2 then
			Heat.Update(Ent, 0)
		end
	end

	if not next(Heat.Watchers) then return end

	for Ent, Value in pairs(Values) do Network(Ent, Value) end

	for Ent in pairs(Sent) do
		if not IsValid(Ent) then Sent[Ent] = nil elseif not Values[Ent] then Network(Ent, 0) end
	end
end

--- Heats a gun by its shot's propellant over the gun's mass, so a big charge in a light gun heats it fastest
--- @param Gun entity
--- @param PropMass number Kilograms of propellant burnt by the shot
function Heat.Fire(Gun, PropMass)
	local Phys = Gun:GetPhysicsObject()

	if not IsValid(Phys) then return end

	Values[Gun] = math.min((Values[Gun] or 0) + PropMass * Heat.ShotTemp / math.max(Phys:GetMass(), 1), Heat.MaxTemp)

	Heat.Update(Gun, 0)
end

timer.Create("ACF Heat", Heat.Interval, 0, Cool)
