local ACF       = ACF
local Estimates = ACF.Mobility.Estimates

local Round       = math.Round
local RPM_TO_RADS = ACF.RPMToRadS
local MS_TO_KMH   = 3.6
local Known       = {} -- Scratch, for the torque each gearbox on the way passes on

--- What a gearbox gives its own wheels, nil if it drives none or no engine drives it.
--- @param Gearbox entity
--- @return table|nil # LowRatio and TopRatio (legacy, from the engine to the wheels), RedlineSpeed (km/h in top gear), LeftWheels and RightWheels (how many), LeftTorque and RightTorque (Nm on each wheel there in the lowest gear)
function Estimates.ForGearbox(Gearbox)
	local Wheels = Gearbox:GetDrivenWheels()

	if not next(Wheels) then return end

	local Low, Top, Redline = Estimates.GetGearing(Gearbox)

	if not Low or Low <= 0 or Top <= 0 then return end

	local _, Radius = Estimates.SurveyWheels(Wheels)
	local Count     = { [0] = 0, 0 } -- By side, 0 left and 1 right
	local Torque    = { [0] = 0, 0 }

	for _, Link in pairs(Wheels) do
		local Side = Link.Side

		Count[Side]  = Count[Side] + 1
		Torque[Side] = Round(Estimates.GetLinkTorque(Gearbox, Link, Known))
	end

	table.Empty(Known)

	return {
		LowRatio     = Round(Low, ACF.GearRatioDecimals),
		TopRatio     = Round(Top, ACF.GearRatioDecimals),
		RedlineSpeed = Round(Redline * RPM_TO_RADS * Top * Radius * MS_TO_KMH),
		LeftWheels   = Count[0],
		RightWheels  = Count[1],
		LeftTorque   = Torque[0],
		RightTorque  = Torque[1],
	}
end
