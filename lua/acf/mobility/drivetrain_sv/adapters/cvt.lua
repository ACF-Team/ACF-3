jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF      = ACF
local Adapters = ACF.Mobility.Drivetrain.Adapters
local Gearbox  = Adapters.Gearbox or {} -- Filled in by gearbox.lua, which loads after this
local CVT      = Adapters.CVT or setmetatable({}, { __index = Gearbox })

Adapters.Gearbox = Gearbox
Adapters.CVT     = CVT
CVT.__index      = CVT
CVT.LaunchClutch = true -- As on a scooter's, so it pulls away and stops without stalling
CVT.Always       = true -- Its ratio follows its speed, so its gearing is worked out every tick

local RPM_TO_RADS = ACF.RPMToRadS

function CVT.New(Entity, Input, Train)
	local Object = Gearbox.New(Entity, Input, Train)

	Object.HeldOutput = false -- Output rpm its engaged outputs last set

	return setmetatable(Object, CVT)
end

--- Input rpm its engaged outputs hold it at. Outputs that held locked last tick set it. One slipping beside
--- them is left out, as it would set a ratio the shaft doesn't turn at and run the engine out of its band.
--- When every output slips they all count: they turn as slowly as the vehicle, which brings the ratio down to
--- where they can pull.
--- @return number? # nil with no output engaged
function CVT:GetLockedRPM()
	local Sum, Count         = 0, 0
	local SlipSum, SlipCount = 0, 0

	for _, Record in ipairs(self.Links) do
		local Clutch = Record.Clutch

		if Clutch:IsActive() and Record.Target:HoldsSpeed() then
			local Speed = Clutch.Output.Omega / Clutch.Ratio

			if Clutch.Saturated then
				SlipSum   = SlipSum + Speed
				SlipCount = SlipCount + 1
			else
				Sum   = Sum + Speed
				Count = Count + 1
			end
		end
	end

	if Count == 0 then Sum, Count = SlipSum, SlipCount end
	if Count == 0 then return end

	return Sum / Count / RPM_TO_RADS
end

--- Its ratio follows the speed its engaged outputs turn it at. With none engaged it keeps the output speed
--- they last set, as a free engine revving up would otherwise shift it tall and leave it there when they
--- engage again.
function CVT:UpdateGearing(Entity, EntTbl)
	local LockedRPM = self:GetLockedRPM()
	local Gear      = EntTbl.Gears[1]

	if LockedRPM then
		self.HeldOutput = LockedRPM * Gear
	elseif self.HeldOutput and Gear > 0 then
		LockedRPM = self.HeldOutput / Gear
	end

	EntTbl.UpdateGearing(Entity, self.Input.Omega / RPM_TO_RADS, LockedRPM, EntTbl)
end
