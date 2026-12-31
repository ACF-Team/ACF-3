local ACF           = ACF
local Missiles      = ACF.Missiles
local Ballistics    = ACF.Ballistics
local Clock         = ACF.Utilities.Clock
local GravityCvar   = GetConVar("sv_gravity")
local GravityVector = Vector(0, 0, -GravityCvar:GetFloat())

cvars.AddChangeCallback("sv_gravity", function(_, _, Value)
	GravityVector.z = -Value
end, "ACF Missile Gravity")

-- The acceleration a missile's navigation wants to reach its target with, sideways only and up to a limit
local function GetSteering(Missile, RelPos, VelNorm, Limit, DeltaTime)
	-- Getting the relative velocity and acceleration
	local RelVel = (RelPos - (Missile.LastRelPos or RelPos)) / DeltaTime
	local RelAcc = (RelVel - (Missile.LastRelVel or RelVel)) / DeltaTime
	-- Filtering the acceleration
	Missile.FilteredAcc = (Missile.FilteredAcc or RelAcc) * 0.8 + RelAcc * 0.2
	Missile.LastRelPos  = RelPos
	Missile.LastRelVel  = RelVel
	local Dist          = RelPos:Length()
	local RelSpd        = RelVel:Length()
	local TimeToHit     = math.min(Dist / RelSpd, 60)
	local PredSpeed     = RelSpd + Missile.Thrust / Missile.Mass * math.min(Missile.MotorLength, TimeToHit) * 0.5
	TimeToHit           = math.min(Dist / PredSpeed, 60)
	-- Navigation
	local Nav = Missile.NavigationData:GetAcceleration(Missile, TimeToHit, RelPos, RelVel, Missile.FilteredAcc) - GravityVector
	-- Making the acceleration perpendicular to the velocity and limiting it
	Nav = Nav - Nav:Dot(VelNorm) * VelNorm
	if Nav:Length() > Limit then
		Nav = Nav:GetNormalized() * Limit
	end

	return Nav
end

-- Guidance, navigation, motor and aerodynamics of a launched missile, which is the body of its bullet
Ballistics.RegisterMotion("Powered", function(Bullet, DeltaTime)
	local Missile = Bullet.Body

	-- Only the map can be hit until the missile is clear of its launcher
	if Bullet.GhostedMask and Clock.CurTime >= Missile.GhostPeriod then
		Bullet.Mask        = Bullet.GhostedMask
		Bullet.GhostedMask = nil
	end

	local Pos            = Bullet.Pos
	local Dir            = Missile.CurDir
	local LastVel        = Bullet.Flight
	local LastSpeed      = LastVel:Length()
	local LastSpeedSqr   = LastVel:LengthSqr()
	local VelNorm        = LastVel:GetNormalized()
	local LiftMultiplier = LastSpeedSqr * Missile.FinMultiplier / Missile.Mass -- Lift per sin(AoA)

	-- Torque from the back fins
	local Inertia = Missile.Inertia
	local Torque  = Dir:Cross(LastVel) * LastSpeed * Missile.TorqueMul

	--Guidance calculations
	local Guidance    = Missile.UseGuidance and Missile.GuidanceData:GetGuidance(Missile)
	local TargetPos   = Guidance and Guidance.TargetPos

	if TargetPos then
		local Nav = GetSteering(Missile, TargetPos - Pos, VelNorm, Missile.GLimit, DeltaTime)
		-- Calculating the AoA (and subsequent direction) that produces the desired acceleration
		local TargetAoA = math.deg(math.asin(math.min(Nav:Length() / LiftMultiplier, 1)))
		local AoAAxis   = VelNorm:Cross(Nav):GetNormalized()
		local TargetAng = VelNorm:Angle()
		TargetAng:RotateAroundAxis(AoAAxis, TargetAoA)
		local TargetDir = TargetAng:Forward()
		-- Turning the missile to the target direction
		local Agility   = Missile.Agility * math.min(1, Missile.ControlSurfMul * LastSpeedSqr) / Inertia
		local Axis      = Dir:Cross(TargetDir):GetNormalized()
		local AngDiff   = math.deg(math.acos(math.Clamp(TargetDir:Dot(Dir), -1, 1)))
		Missile.RotAxis = Axis * math.min(Agility, AngDiff / DeltaTime)
	end

	Missile.RotAxis = Missile.RotAxis + Torque / Inertia * DeltaTime
	local DirAng  = Dir:Angle()
	DirAng:RotateAroundAxis(Missile.RotAxis:GetNormalized(), Missile.RotAxis:Length() * DeltaTime)
	Dir = DirAng:Forward()
	Missile.RotAxis = Missile.RotAxis * (1 - 0.7 * DeltaTime)

	local FuelMod = Missiles.UpdateMotor(Missile, DeltaTime)

	local Thrust    = Dir * FuelMod * Missile.Thrust / Missile.Mass
	local Up        = Dir:Cross(LastVel):Cross(Dir):GetNormalized()
	local DotSimple = Up.x * VelNorm.x + Up.y * VelNorm.y + Up.z * VelNorm.z
	local Lift      = -Up * DotSimple * LiftMultiplier

	local Drag      = LastVel * (Missile.DragCoef * LastSpeed) / ACF.DragDiv * ACF.Scale / Missile.Mass
	local Vel       = LastVel + (GravityVector + Thrust + Lift - Drag) * DeltaTime
	local EndPos    = Pos + Vel * DeltaTime

	Missile.ACF_Velocity = Vel
	Missile.CurDir       = Dir

	Bullet.Flight  = Vel
	Bullet.NextPos = EndPos
	Bullet.TraceTo = EndPos
end)

-- A shell that flies like any other, except its fins push it sideways towards whatever its guidance is after
Ballistics.RegisterMotion("GuidedShell", function(Bullet, DeltaTime)
	local Missile   = Bullet.Body
	local Guidance  = Missile.UseGuidance and Missile.GuidanceData:GetGuidance(Missile)
	local TargetPos = Guidance and Guidance.TargetPos

	if TargetPos then
		local Limit = Missile.GLimit * math.min(1, Missile.ControlSurfMul * Bullet.Flight:LengthSqr())

		Bullet.Accel = ACF.Gravity + GetSteering(Missile, TargetPos - Bullet.Pos, Bullet.Flight:GetNormalized(), Limit, DeltaTime)
	else
		Bullet.Accel       = nil
		Missile.LastRelPos = nil -- The next target can be somewhere else
		Missile.LastRelVel = nil
	end

	Ballistics.Motions.Ballistic(Bullet, DeltaTime)

	Missile.ACF_Velocity = Bullet.Flight
	Missile.CurDir       = Bullet.Flight:GetNormalized()
end)
