AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

local Energy = 46e6 -- J per kg of fuel, propane and petrol alike
local Fuels  = { ["ACF.FuelTypes.Petrol"] = true, ["ACF.FuelTypes.JetFuel"] = true }

function ENT:ACF_PreSpawn()
	self:SetScaledModel("models/holograms/hq_cylinder.mdl")
	self:SetMaterial("phoenix_storms/metalset_1-2")
end

function ENT:ACF_PostUpdateEntityData()
	local Power = self:ACF_GetUserVar("Power")

	-- Balloon burners: about 3 MW in a coil the size of a bucket
	self:SetSize(Vector(10, 10, 14) * math.Clamp((Power / 3000) ^ 0.3, 0.6, 2))
	ACF.Contraption.SetMass(self, 8 + Power / 300)

	self.Power = Power * 1000
	self.Burn  = self.Burn or 0
	self.Vent  = self.Vent or 0
end

--- How hard to burn, 0 to 1
function ENT:SetBurn(Value)
	self.Burn = math.Clamp(Value, 0, 1)
end

--- How far to open the vent, 0 to 1
function ENT:SetVent(Value)
	self.Vent = math.Clamp(Value, 0, 1)
end

ACF.AddInputAction("acf_burner", "Burn", function(Entity, Value)
	Entity:SetBurn(Value)
end)

ACF.AddInputAction("acf_burner", "Vent", function(Entity, Value)
	Entity:SetVent(Value)
end)

--- Whether it runs on what's in a tank of this fuel type. It takes fuel from tanks on its parent, no links
function ENT:CanBurn(FuelType)
	return Fuels[FuelType] or false
end

local function FindFuel(Parent)
	local Group = ACF.Mobility.Fuel.Groups[Parent]
	if not Group then return end

	for Tank in pairs(Group.Tanks) do
		if IsValid(Tank) and Fuels[Tank.FuelType] and Tank:CanConsume() then return Tank end
	end
end

--- Called by the flight core every tick. Heats every hot air envelope on the aircraft
function ENT:ACF_FlightTick(State)
	local Burn = self.Burn or 0
	local Heat, Use = 0, 0

	if Burn > 0 and not ACF.IsDestroyed(self) then
		local Tank = FindFuel(self:GetParent())

		if Tank or not ACF.RequireFuel then
			Heat = self.Power * Burn

			if Tank then
				local Liters = Heat / Energy * engine.TickInterval() / (Tank.FuelDensity or 0.75)

				Tank:Consume(Liters)
				Use = Liters / engine.TickInterval() * 60
			end
		end
	end

	if Heat > 0 then Flight.AddHotAirHeat(State, Heat) end
	if (self.Vent or 0) > 0 then Flight.VentHotAir(State, self.Vent) end

	self.Heating = Heat

	if (self.NextOutput or 0) < CurTime() then
		self.NextOutput = CurTime() + 0.25

		WireLib.TriggerOutput(self, "Temperature", math.Round((State.HotAir or 288) - 273, 1))
		WireLib.TriggerOutput(self, "Fuel Use", math.Round(Use, 1))

		self:SetNW2Float("ACF_BurnerFlame", Heat / self.Power)
	end
end

function ENT:GetCost()
	return 1 + (self.Power or 0) / 1e6
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Power", math.Round((self.Power or 0) / 1e6, 2), " MW")
	State:AddNumber("Burning", math.Round((self.Burn or 0) * 100), "%")
	State:AddNumber("Vent", math.Round((self.Vent or 0) * 100), "%")
end
