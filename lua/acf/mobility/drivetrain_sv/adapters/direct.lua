jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF      = ACF
local Adapters = ACF.Mobility.Drivetrain.Adapters
local Direct   = setmetatable(Adapters.Direct or {}, { __index = Adapters.BaseDriver })

Adapters.Direct = Direct
Direct.__index  = Direct

-- Nm. Beyond any engine, yet finite, so two held wheels turning at different speeds slip instead of having no
-- answer
local CRANK_CAPACITY = 1e9

--- An engine's crank coupled straight to its wheels, with no gears or clutch between. A wrecked engine turns
--- nothing but still brakes them. Its engine registers as the source, so this enrolls nowhere.
--- @param Entity entity
--- @param Shaft table? # nil for an engine that doesn't work
--- @param Train table
function Direct.New(Entity, Shaft, Train)
	return setmetatable({
		Entity = Entity,
		EntTbl = Entity:GetTable(),
		Shaft  = Shaft,
		Train  = Train,
		Links  = {},
		Brakes = {},
	}, Direct)
end

function Direct:GetSideBody()
	return self.Shaft
end

function Direct:AddBrake(Target)
	local Brakes = self.Brakes

	Brakes[#Brakes + 1] = Target
end

function Direct:AddLink(Clutch, Link, Target, Sign)
	Clutch.Ratio = Sign -- Nothing gears it

	Adapters.BaseDriver.AddLink(self, Clutch, Link, Target, Sign)

	self.Links[#self.Links].Capacity = CRANK_CAPACITY
end

--- Each wheel adjusts its clutch as it does a gearbox's, with the engine's driver modifier and brake.
function Direct:PreStep()
	local EntTbl = self.EntTbl
	local Brake  = EntTbl.Disabled and 0 or EntTbl.Brake

	self:AdjustLinks(EntTbl.DriverCrewMod, Brake, Brake)

	for _, Braked in ipairs(self.Brakes) do
		Braked:AdjustBrake(Brake)
	end
end

function Direct:PostStep()
	self:React()
end
