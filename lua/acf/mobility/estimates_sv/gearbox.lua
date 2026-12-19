local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local Round       = math.Round
local RPM_TO_RADS = ACF.RPMToRadS
local MS_TO_KMH   = 3.6
local Known       = {} -- Scratch, for the torque each gearbox on the way passes on

--- What a gearbox gives its own wheels, nil if it drives none or no engine drives it.
--- @param Gearbox entity
--- @return table|nil # Reduction and TopReduction (engine turns per wheel turn), RedlineSpeed (km/h in top gear), WheelTorque (Nm over all its wheels in the lowest gear)
function Estimates.ForGearbox(Gearbox)
	local Wheels = Gearbox:GetDrivenWheels()

	if not next(Wheels) then return end

	local Low, Top, Redline = Estimates.GetGearing(Gearbox)

	if not Low or Low <= 0 or Top <= 0 then return end

	local Each      = Estimates.GetPerOutput(Gearbox, Known)
	local _, Radius = Estimates.SurveyWheels(Wheels)

	table.Empty(Known)

	return {
		Reduction    = Round(1 / Low, 1),
		TopReduction = Round(1 / Top, 2),
		RedlineSpeed = Round(Redline * RPM_TO_RADS * Top * Radius * MS_TO_KMH),
		WheelTorque  = Round(Each * table.Count(Wheels)),
	}
end
