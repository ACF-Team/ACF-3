local ACF        = ACF
local Ballistics = ACF.Ballistics
local Clock      = ACF.Utilities.Clock
local VIEW_CONE  = math.cos(math.rad(50))
local AGILITY    = 50 -- Degrees per second
local ZERO       = Vector()

-- The computer of the weapon the missile was fired from, as long as the missile can see what it points at
local function GetComputer(Missile, Position, Heading)
	if not Missile.UseGuidance then return end
	if Clock.CurTime < Missile.GuideTime then return end

	local Computer = Missile.GuidanceData:GetComputer()

	if not (Computer and Computer.IsComputer) then return end
	if Computer.HitPos == ZERO then return end
	if (Computer.HitPos - Position):GetNormalized():Dot(Heading) < VIEW_CONE then return end

	return Computer
end

local function TurnTowards(Position, Heading, Target, Limit)
	local Current     = Heading:Angle()
	local Expected    = (Target - Position):GetNormalized():Angle()
	local _, LocalAng = WorldToLocal(Target, Expected, Position, Current)
	local Pitch       = math.Clamp(LocalAng.p, -Limit, Limit)
	local Yaw         = math.Clamp(LocalAng.y, -Limit, Limit)
	local Roll        = math.Clamp(LocalAng.r, -Limit, Limit)
	local _, WorldAng = LocalToWorld(ZERO, Angle(Pitch, Yaw, Roll), Position, Current)

	return WorldAng
end

-- Follows the line of sight of its weapon's computer, and drifts off whenever it can't.
-- The body sets LaunchVel, DiffVel, AccelLength and AccelTime for its speed, GuideTime, and SpiralRadius and SpiralSpeed if it corkscrews
Ballistics.RegisterMotion("BeamRider", function(Bullet, DeltaTime)
	local Missile  = Bullet.Body
	local Position = Bullet.Pos
	local Heading  = Bullet.Flight:GetNormalized()
	local Computer = GetComputer(Missile, Position, Heading)
	local Speed    = Missile.LaunchVel + Missile.DiffVel * math.Clamp(1 - (Missile.AccelTime - Clock.CurTime) / Missile.AccelLength, 0, 1)
	local NextDir, NextAng

	if Computer then
		local Origin   = Computer:LocalToWorld(Computer.Offset)
		local Distance = Origin:Distance(Position) + Speed * 0.15

		NextAng = TurnTowards(Position, Heading, Origin + Computer.TraceDir * Distance, AGILITY * DeltaTime)
		NextDir = NextAng:Forward()

		Missile.Inaccuracy = 0
	else
		NextDir = (Heading + VectorRand() * Missile.Inaccuracy * DeltaTime * 0.005):GetNormalized()
		NextAng = NextDir:Angle()

		Missile.Inaccuracy = Missile.Inaccuracy + DeltaTime * 50
	end

	Missile.CurDir = NextAng:Forward()

	if Missile.SpiralRadius then
		local Current = Missile.SpiralAngle
		local Radius  = Missile.SpiralRadius

		NextAng:RotateAroundAxis(NextAng:Forward(), Current)

		local Offset = NextDir * Speed * DeltaTime + NextAng:Up() * math.sin(Current) * Radius + NextAng:Right() * math.cos(Current) * Radius

		NextDir = (Offset - NextDir):GetNormalized()

		Missile.SpiralAngle = (Current + Missile.SpiralSpeed * DeltaTime) % 360
	end

	Bullet.Flight  = NextDir * Speed
	Bullet.NextPos = Position + Bullet.Flight * DeltaTime
	Bullet.TraceTo = Bullet.NextPos

	Missile.ACF_Velocity = Bullet.Flight
end)
