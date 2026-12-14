local ACF         = ACF
local Mobility    = ACF.Mobility
local Contraption = ACF.Contraption
local Estimates   = Mobility.Estimates or {}

Mobility.Estimates = Estimates

-- Rough figures for builders from the drivetrain as linked: what the gearing gives at the wheels and what holds
-- the vehicle back. Every engine at its peak, every gearbox in its lowest or its top gear, each sharing its
-- torque evenly between what it drives.

local min, max     = math.min, math.max
local Round        = math.Round
local GRAVITY      = 9.81
local RPM_TO_RADS  = math.pi / 30
local MS_TO_KMH    = 3.6
local MAX_GRIP_CLIMB = 45 -- degrees, the steepest slope tire friction holds, as it is capped at 1
local SAMPLES      = 16 -- Even speed steps up to the top speed, each with its time to reach
local SUBSTEPS     = 8
local REACHED      = 0.99 -- A power-limited top speed is only ever approached, so the last step stops at this share
local PerOutput    = {} -- Gearbox to the torque each of its outputs gets, for one estimate
local Path         = {}
local Drive        = {} -- Total torque and largest gear speed, radius and grip over what turns wheels, for one estimate

--- Radius in m. Of the wheel's three bounding box sizes, the middle one is taken as its diameter.
--- @param Wheel entity
--- @return number
function Estimates.GetWheelRadius(Wheel)
	local Size    = Wheel:OBBMaxs() - Wheel:OBBMins()
	local X, Y, Z = Size.x, Size.y, Size.z

	return 0.5 * max(min(X, Y), min(max(X, Y), Z)) * ACF.InchToMeter
end

local function CountOutputs(Gearbox)
	return table.Count(Gearbox:ACF_GetUserVar("Wheels")) + table.Count(Gearbox:ACF_GetUserVar("GearboxOut"))
		+ table.Count(Gearbox:ACF_GetUserVar("Effectors"))
end

-- Nm an engine at its peak puts into each gearbox or wheel it drives
local function EngineShare(Engine)
	local Live  = Engine.ACF_LiveData
	local Count = table.Count(Live.Gearboxes) + table.Count(Live.Wheels)

	return Count > 0 and Engine.PeakTorque / Count or 0
end

-- Nm each output of a gearbox gets in its lowest gear, its input capped at its rating
local function GetPerOutput(Gearbox)
	local Known = PerOutput[Gearbox]

	if Known then return Known end

	PerOutput[Gearbox] = 0 -- A loop of links back to this gearbox adds nothing

	local Input = 0

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) then Input = Input + EngineShare(Engine) end
	end

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then Input = Input + GetPerOutput(Source) end
	end

	local Ratio = Gearbox:GetLowestRatio()
	local Count = CountOutputs(Gearbox)
	local Each  = 0

	if Ratio > Mobility.Drivetrain.MinRatio and Count > 0 then
		Each = min(Input, Gearbox.MaxTorque) * Gearbox.RatedEfficiency / Ratio / Count
	end

	PerOutput[Gearbox] = Each

	return Each
end

-- Output turns per engine turn in the lowest and the top gear, over the path that reduces most and the one that
-- reduces least, and the highest redline of the engines driving it
local function GetGearing(Gearbox)
	if Path[Gearbox] then return end

	Path[Gearbox] = true

	local Low, Top, Redline

	for Engine in pairs(Gearbox.Engines) do
		if IsValid(Engine) then Low, Top, Redline = 1, 1, max(Redline or 0, Engine.LimitRPM) end
	end

	for Source in pairs(Gearbox.GearboxIn) do
		if IsValid(Source) then
			local SourceLow, SourceTop, SourceRedline = GetGearing(Source)

			if SourceLow then
				Low     = min(Low or SourceLow, SourceLow)
				Top     = max(Top or SourceTop, SourceTop)
				Redline = max(Redline or SourceRedline, SourceRedline)
			end
		end
	end

	Path[Gearbox] = nil

	if not Low then return end

	return Low * Gearbox:GetLowestRatio(), Top * Gearbox:GetHighestRatio(), Redline
end

-- How many wheels there are, the largest radius and the best grip among them
local function SurveyWheels(Wheels)
	local GetGrip = Mobility.Drivetrain.Adapters.Wheel.GetGrip
	local Count, Radius, Grip = 0, 0, 0

	for Wheel in pairs(Wheels) do
		if IsValid(Wheel) then
			local Phys = Wheel:GetPhysicsObject()

			Count  = Count + 1
			Radius = max(Radius, Estimates.GetWheelRadius(Wheel))
			Grip   = max(Grip, IsValid(Phys) and GetGrip(Phys) or 0)
		end
	end

	return Count, Radius, Grip
end

-- Adds these wheels to the vehicle's drive, each getting Torque in Nm and turning at most Spin in rad/s
local function AddDrive(Wheels, Torque, Spin)
	local Count, Radius, Grip = SurveyWheels(Wheels)

	Drive.Torque    = Drive.Torque + Torque * Count
	Drive.GearSpeed = max(Drive.GearSpeed, Spin * Radius)
	Drive.Radius    = max(Drive.Radius, Radius)
	Drive.Grip      = max(Drive.Grip, Grip)
end

--- What a gearbox gives its own wheels, nil if it drives none or no engine drives it.
--- @param Gearbox entity
--- @return table|nil # Reduction and TopReduction (engine turns per wheel turn), RedlineSpeed (km/h in top gear), WheelTorque (Nm over all its wheels in the lowest gear)
function Estimates.ForGearbox(Gearbox)
	local Wheels = Gearbox:ACF_GetUserVar("Wheels")

	if not next(Wheels) then return end

	local Low, Top, Redline = GetGearing(Gearbox)

	if not Low or Low <= 0 or Top <= 0 then return end

	local Each       = GetPerOutput(Gearbox)
	local _, Radius  = SurveyWheels(Wheels)

	table.Empty(PerOutput)

	return {
		Reduction    = Round(1 / Low, 1),
		TopReduction = Round(1 / Top, 2),
		RedlineSpeed = Round(Redline * RPM_TO_RADS * Top * Radius * MS_TO_KMH),
		WheelTorque  = Round(Each * table.Count(Wheels)),
	}
end

-- Share of an engine's power that reaches a wheel, over its best path to one
local function PathEfficiency(Entity, IsEngine)
	if Path[Entity] then return 0 end

	local Live = IsEngine and Entity.ACF_LiveData

	if IsEngine and next(Live.Wheels) then return 1 end
	if not IsEngine and next(Entity:ACF_GetUserVar("Wheels")) then return Entity.RatedEfficiency end

	Path[Entity] = true

	local Best = 0

	for Gearbox in pairs(IsEngine and Live.Gearboxes or Entity:ACF_GetUserVar("GearboxOut")) do
		if IsValid(Gearbox) then Best = max(Best, PathEfficiency(Gearbox)) end
	end

	Path[Entity] = nil

	return IsEngine and Best or Best * Entity.RatedEfficiency
end

-- m/s where the power reaching the wheels meets rolling resistance and drag: Drag * v^3 + Rolling * v = Power
local function SolveSpeed(Power, Rolling, Drag)
	if Drag <= 0 then return Rolling > 0 and Power / Rolling or math.huge end

	local P = Rolling / Drag
	local Q = -Power / Drag
	local Root = math.sqrt(Q * Q * 0.25 + P * P * P / 27)
	local A, B = -Q * 0.5 + Root, -Q * 0.5 - Root

	return (A < 0 and -(-A) ^ (1 / 3) or A ^ (1 / 3)) + (B < 0 and -(-B) ^ (1 / 3) or B ^ (1 / 3))
end

-- s to reach each of SAMPLES even steps up to the top speed on flat ground, pushed by the least of what the
-- lowest gear, the best tire grip and the power allow, less rolling resistance and drag. math.huge from the
-- first step it can't reach.
local function GetTimes(Mass, Force, Power, Rolling, Drag, Speed, Gearing)
	if Mass <= 0 or Speed <= 0 then return end

	local Times      = {}
	local Time, From = 0, 0

	for Sample = 1, SAMPLES do
		local To   = Speed * (Sample == SAMPLES and not Gearing and REACHED or Sample / SAMPLES)
		local Step = (To - From) / SUBSTEPS

		for I = 1, SUBSTEPS do
			local Mid = From + Step * (I - 0.5)
			local Net = min(Force, Power / Mid) - Rolling - Drag * Mid * Mid

			Time = Net > 0 and Time + Mass * Step / Net or math.huge
		end

		Times[Sample] = Round(Time, 1) -- Coarse like the mass, so burning fuel doesn't refresh the overlay
		From          = To
	end

	return Times
end

--- What moves a vehicle and what holds it back, nil if it has no contraption.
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
		local Wheels = Gearbox:ACF_GetUserVar("Wheels")

		if next(Wheels) then
			local Low, Top, Redline = GetGearing(Gearbox)

			if Low then AddDrive(Wheels, GetPerOutput(Gearbox), Redline * RPM_TO_RADS * Top) end
		end
	end

	for Engine in pairs(Engines) do
		local Live = Engine.ACF_LiveData

		if next(Live.Wheels) then AddDrive(Live.Wheels, EngineShare(Engine), Engine.LimitRPM * RPM_TO_RADS) end

		Power = Power + Engine.PeakPower * 1000 * PathEfficiency(Engine, true)
	end

	table.Empty(PerOutput)

	if Drive.Torque <= 0 or Drive.Radius <= 0 then return Result end

	local Force     = Drive.Torque / Drive.Radius -- At the largest wheel, where the torque pushes the least
	local GearSpeed = Drive.GearSpeed
	local DragAtOne = Contraption.GetDrivingDrag(Con, Baseplate, 1)
	local Speed     = min(SolveSpeed(Power, Rolling, DragAtOne), GearSpeed)

	-- What's left of the push once rolling resistance is overcome lifts the vehicle up the slope
	local Spare = Mass > 0 and Force / (Mass * GRAVITY) - ACF.RollingResistance or 0

	local Climb = math.deg(math.asin(math.Clamp(Spare, 0, 1)))

	Result.Climb    = Round(min(Climb, MAX_GRIP_CLIMB))
	Result.GripCaps = Climb > MAX_GRIP_CLIMB
	Result.TopSpeed = Round(Speed * MS_TO_KMH)
	Result.Drag     = Round(Contraption.GetDrivingDrag(Con, Baseplate, Speed), -1)
	Result.Gearing  = Speed >= GearSpeed
	Result.Times    = GetTimes(Mass, min(Force, Drive.Grip * Mass * GRAVITY), Power, Rolling, DragAtOne, Speed,
		Result.Gearing)

	return Result
end
