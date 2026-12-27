AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.puffer)
end

function ENT:ACF_PostUpdateEntityData()
	ACF.DressAircraftPart(self, ACF.AircraftModels.puffer, nil, { ports = self:ACF_GetUserVar("TwoWay") and 0 or 1 })
	self:SetSize(Vector(4, 4, 6))
	ACF.Contraption.SetMass(self, 3)

	self.Share   = self:ACF_GetUserVar("Share") / 100
	self.TwoWay  = self:ACF_GetUserVar("TwoWay")
	self.Command = self.Command or 0

	-- The jets it bleeds live in the user data, so a dupe links them again
	if not self:ACF_GetUserVar("Engines") then self:ACF_SetUserVar("Engines", {}) end
	self.Engines = self:ACF_GetUserVar("Engines")
end

--- How hard to blow, -1 to 1. Without a second port it only blows one way
function ENT:SetPuff(Value)
	self.Command = math.Clamp(Value, self.TwoWay and -1 or 0, 1)
end

ACF.AddInputAction("acf_puffer", "Thrust", function(Entity, Value)
	Entity:SetPuff(Value)
end)

ACF.RegisterClassLink("acf_puffer", "acf_jet", function(Puffer, Jet)
	if Puffer.Engines[Jet] then return false, "This puffer already bleeds this engine!" end

	Puffer.Engines[Jet] = true
	Jet.Puffers = Jet.Puffers or {}
	Jet.Puffers[Puffer] = true

	return true, "Puffer linked successfully."
end)

ACF.RegisterClassUnlink("acf_puffer", "acf_jet", function(Puffer, Jet)
	if not Puffer.Engines[Jet] then return false, "This puffer doesn't bleed this engine!" end

	Puffer.Engines[Jet] = nil
	if Jet.Puffers then Jet.Puffers[Puffer] = nil end

	return true, "Puffer unlinked successfully."
end)

--- Most it can push right now, a share of what its engines make. N
function ENT:MaxThrust()
	local Total = 0

	for Jet in pairs(self.Engines) do
		if IsValid(Jet) and Jet.Specs then Total = Total + (Jet.Thrust or 0) + (Jet.Bled or 0) end
	end

	return Total * self.Share
end

--- Called by the flight core every tick before it pushes the aircraft. The air comes out of the engines, so they lose it
function ENT:ACF_FlightTick(State)
	local Command = self.Command or 0
	local Thrust  = 0

	if Command ~= 0 and not ACF.IsDestroyed(self) then
		local Max = self:MaxThrust()

		Thrust = Max * Command

		-- Take it back off the engines
		local Count = table.Count(self.Engines)

		for Jet in pairs(self.Engines) do
			if IsValid(Jet) then Jet.BleedNext = (Jet.BleedNext or 0) + math.abs(Thrust) / Count end
		end
	end

	self.Thrust = Thrust

	if Thrust ~= 0 then
		local Up = self:GetUp()
		local Pos = self:GetPos()

		Flight.AddForceRaw(State.Base, Up.x * Thrust, Up.y * Thrust, Up.z * Thrust, Pos:Unpack())
	end

	if (self.NextOutput or 0) < CurTime() then
		self.NextOutput = CurTime() + 0.15
		WireLib.TriggerOutput(self, "Thrust", math.Round(Thrust))
		self:SetNW2Float("ACF_PufferThrust", Command)
	end
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	for Jet in pairs(self.Engines or {}) do
		if IsValid(Jet) and Jet.Puffers then Jet.Puffers[self] = nil end
	end
end

function ENT:GetCost()
	return 2
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Bleed", math.Round((self.Share or 0) * 100, 1), "% of its engines")
	State:AddNumber("Thrust", math.Round(self.Thrust or 0), " N")

	if not next(self.Engines or {}) then State:AddWarning("Not linked to a jet engine") end
end
