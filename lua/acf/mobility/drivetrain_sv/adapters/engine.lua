jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF      = ACF
local Adapters = ACF.Mobility.Drivetrain.Adapters
local Engine   = setmetatable(Adapters.Engine or {}, { __index = Adapters.Base })

Adapters.Engine = Engine
Engine.__index  = Engine

local RPM_TO_RADS = ACF.RPMToRadS

--- An engine on its shaft. How it runs there is its engine type's to say, which this asks every tick. Its
--- friction clutch holds the shaft to the engine block by the losses that don't grow with speed, so the
--- vehicle can roll against it or be held by it.
--- @param Entity entity
--- @param Shaft table
--- @param Friction table
function Engine.New(Entity, Shaft, Friction)
	local EntTbl = Entity:GetTable()
	local Object = setmetatable({
		Entity     = Entity,
		EntTbl     = EntTbl,
		Type       = EntTbl.TypeData,
		Shaft      = Shaft,
		Friction   = Friction,
		Throttle   = 0,
		Drive      = 0,
	}, Engine)

	Shaft:AddSource(Object)

	Object.Type:OnBuilt(EntTbl)

	return Object
end

function Engine:SetState(Firing, Cranking)
	local EntTbl = self.EntTbl

	if Firing == EntTbl.Firing and Cranking == EntTbl.Cranking then return end

	EntTbl.Firing   = Firing
	EntTbl.Cranking = Cranking

	self.Entity:OnRunStateChanged()
end

function Engine:GetTorque(Omega)
	local Torque, Drive = self.Type:GetShaftTorque(self.EntTbl, self.Throttle, Omega)

	self.Drive = Drive

	return Torque
end

function Engine:PreStep(DeltaTime)
	local Entity   = self.Entity
	local EntTbl   = self.EntTbl
	local Type     = self.Type
	local Friction = self.Friction
	local Omega    = self.Shaft.Omega

	self:SetState(Type:UpdateState(EntTbl, Omega, DeltaTime))

	local Throttle = Type:GetThrottle(EntTbl, Omega)

	self.Throttle         = Throttle
	EntTbl.FuelThrottle   = Throttle -- The throttle it burns on, after the governor and rev limiter
	Friction.Output.Omega = 0
	Friction.Capacity     = Type:GetHold(EntTbl, Omega, Throttle)

	if Type:IsBurning(EntTbl) then
		EntTbl.ConsumeFuel(Entity, DeltaTime, EntTbl) -- Can switch the engine off
	else
		EntTbl.FuelUsage = 0
	end
end

function Engine:PostStep(DeltaTime)
	local EntTbl = self.EntTbl
	local Omega  = self.Shaft.Omega
	local Drive  = self.Drive

	EntTbl.FlyRPM = Omega / RPM_TO_RADS
	EntTbl.Torque = Drive

	self.Type:PostStep(EntTbl, Omega, Drive, self.Friction.Impulse, DeltaTime)
end

--- Registers as a source: what a running engine reaches can't skip its step.
function Engine:Enroll(Sources)
	Sources[#Sources + 1] = self
end

function Engine:GetShaft()
	return self.Shaft
end

--- @return number # rpm it idles at, 0 while it is switched off
function Engine:GetIdle()
	local EntTbl = self.EntTbl

	return EntTbl.Active and EntTbl.IdleRPM or 0
end

function Engine:IsResting()
	return self.Type:IsResting(self.EntTbl, self.Shaft.Omega)
end

--- Zeroes the creep left once it counts as stopped, which losses that fade with speed would never take out.
function Engine:Rest()
	self.Shaft.Omega   = 0
	self.EntTbl.FlyRPM = 0
end
