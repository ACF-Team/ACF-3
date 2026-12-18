local ACF         = ACF
local Estimates   = ACF.Mobility.Estimates
local Contraption = ACF.Contraption

local min, max       = math.min, math.max
local Round          = math.Round
local GRAVITY        = 9.81
local RPM_TO_RADS    = ACF.RPMToRadS
local MS_TO_KMH      = 3.6
local MAX_GRIP_CLIMB = 45 -- degrees, the steepest slope tire friction holds, as it is capped at 1
local Known          = {} -- Scratch, for the torque each gearbox on the way passes on
-- Total torque and largest gear speed, radius and grip over what turns wheels, for one estimate
local Drive          = {}

-- Adds these wheels to the vehicle's drive, each getting Torque in Nm and turning at most Spin in rad/s
local function AddDrive(Wheels, Torque, Spin)
	local Count, Radius, Grip = Estimates.SurveyWheels(Wheels)

	Drive.Torque    = Drive.Torque + Torque * Count
	Drive.GearSpeed = max(Drive.GearSpeed, Spin * Radius)
	Drive.Radius    = max(Drive.Radius, Radius)
	Drive.Grip      = max(Drive.Grip, Grip)
end

--- What moves a vehicle and what holds it back, nil if it has no contraption. Rough figures for builders from
--- the drivetrain as linked.
--- @param Baseplate entity
--- @return table|nil # Mass and PhysicalMass (kg), Rolling (N). With driven wheels also Climb (degrees of slope in the lowest gear), GripCaps (tire grip caps the climb), TopSpeed (km/h), Drag (N at that speed), Gearing (redline in top gear caps the top speed), Times (s to reach each even step up to the top speed)
function Estimates.ForVehicle(Baseplate)
	local Con = Baseplate:CFW_GetContraption()

	if not Con then return end

	Contraption.UpdateMassRatio(Baseplate)

	local Mass    = Con.ACF_TotalMass or 0
	local Rolling = ACF.RollingResistance * Mass * GRAVITY -- Parented parts included, as the drivetrain moves them too
	local Result  = {
		Mass         = Round(Mass, -1), -- To 10 kg, so burning fuel doesn't keep refreshing the overlay
		PhysicalMass = Round(Con.ACF_PhysicalMass or 0, -1),
		Rolling      = Round(Rolling, -1),
	}

	local Power   = 0
	local Engines = Con.entsbyclass.acf_engine or {}

	Drive.Torque, Drive.GearSpeed, Drive.Radius, Drive.Grip = 0, 0, 0, 0

	for Gearbox in pairs(Con.entsbyclass.acf_gearbox or {}) do
		local Wheels = Gearbox:GetDrivenWheels()

		if next(Wheels) then
			local Low, Top, Redline = Estimates.GetGearing(Gearbox)

			if Low then AddDrive(Wheels, Estimates.GetPerOutput(Gearbox, Known), Redline * RPM_TO_RADS * Top) end
		end
	end

	for Engine in pairs(Engines) do
		local Wheels = Engine:GetDrivenWheels()

		if next(Wheels) then
			AddDrive(Wheels, Estimates.GetEngineShare(Engine), Engine.LimitRPM * RPM_TO_RADS)
		end

		Power = Power + Engine.PeakPower * 1000 * Estimates.GetPathEfficiency(Engine)
	end

	table.Empty(Known)

	if Drive.Torque <= 0 or Drive.Radius <= 0 then return Result end

	local Force     = Drive.Torque / Drive.Radius -- At the largest wheel, where the torque pushes the least
	local GearSpeed = Drive.GearSpeed
	local DragAtOne = Contraption.GetDrivingDrag(Con, Baseplate, 1)
	local Speed     = min(Estimates.SolveSpeed(Power, Rolling, DragAtOne), GearSpeed)

	-- What's left of the push once rolling resistance is overcome lifts the vehicle up the slope
	local Spare = Mass > 0 and Force / (Mass * GRAVITY) - ACF.RollingResistance or 0

	local Climb = math.deg(math.asin(math.Clamp(Spare, 0, 1)))

	Result.Climb    = Round(min(Climb, MAX_GRIP_CLIMB))
	Result.GripCaps = Climb > MAX_GRIP_CLIMB
	Result.TopSpeed = Round(Speed * MS_TO_KMH)
	Result.Drag     = Round(Contraption.GetDrivingDrag(Con, Baseplate, Speed), -1)
	Result.Gearing  = Speed >= GearSpeed
	Result.Times    = Estimates.GetTimes(Mass, min(Force, Drive.Grip * Mass * GRAVITY), Power, Rolling,
		DragAtOne, Speed, Result.Gearing)

	return Result
end
