local ACF   = ACF
local Clock = ACF.Utilities.Clock

local sqrt, sin, cos = math.sqrt, math.sin, math.cos
local min, max, abs  = math.min, math.max, math.abs

-- Where what's picked would land if it was let go right now, for the pilot to see.
-- It's flown there with the same maths as the real thing: Missiles.CalcFlight without the guidance, or Ballistics.CalcBulletFlight

local Tick        = engine.TickInterval()
local Every       = 3      -- ticks between two of them
local Budget      = 0.0005 -- seconds per tick for all aircraft together, a long fall goes on in the next tick
local MaxFall     = 90     -- seconds a store is followed for
local MaxShell    = 8      -- the same for shells, so it's only there when strafing and not in level flight
local Leg         = 12     -- ticks flown between two traces
local ShortLeg    = 4      -- the same next to the aircraft
local Clear       = 1500   -- units flown before anything but the map can be hit, the aircraft itself is in the way
local Unguided    = { UAR = true, FFAR = true, ARTY = true, BOMB = true, GBOMB = true, GBU = true } -- GBUs are shown falling on their own

util.AddNetworkString("ACF_Controller_CCIP")

local function Init(Entity)
	Entity.CCIPFall = nil -- The one being worked out
	Entity.CCIPSent = nil -- Whether the pilot has one on screen
end

--- What decides how a missile falls, nil for those that don't just fall
function ENT:GetStoreBallistics(Missile)
	if not Unguided[Missile.ShortName] then return end

	local Burn, Boost = 0, 0

	if not Missile.NoThrust then
		Burn, Boost = Missile.MaxMotorLength, Missile.SpeedBoost
	end

	return {
		Boost = Boost, Burn = Burn * (1 - Missile.StarterPercent), FullBurn = Burn, Thrust = Missile.MaxThrust, CanDelay = Missile.CanDelay,
		ProjMass = Missile.ProjMass, PropMass = Missile.PropMass, Drag = Missile.DragCoef * ACF.Scale / ACF.DragDiv,
		Fin = Missile.FinMultiplier, Torque = Missile.TorqueMul / Missile.AreaOfInertia,
	}
end

local function GetShellBallistics(Gun)
	local Bullet = Gun.BulletData
	if not Bullet or (Bullet.MuzzleVel or 0) <= 0 then return end

	return {
		Shell = true, Boost = Bullet.MuzzleVel * ACF.MeterToInch, Burn = 0, ProjMass = 1, PropMass = 0,
		Drag = Bullet.DragCoef / ACF.DragDiv, Fin = 0,
	}
end

-- From the middle of the mounts that have something left, or of all of them once they're empty
local function StartFall(SelfTbl, Base, Group)
	local Pos, Dir, Vel, Count = Vector(), Vector(), Vector(), 0
	local Data, Delay

	for _, Mount in ipairs(Group.Mounts) do
		if not IsValid(Mount) or Group.Loaded > 0 and (Mount.CurrentShot or 0) <= 0 then continue end

		if Group.IsGun then
			local Shell = GetShellBallistics(Mount)

			if Shell then SelfTbl.RackStores[Mount] = { Ballistics = Shell } end -- An empty gun goes by its last round
		end

		local Store = SelfTbl.RackStores[Mount]
		if not Store or not Store.Ballistics then continue end

		Data  = Store.Ballistics
		Count = Count + 1

		-- From where and as fast as they're really fired
		if Group.IsGun then
			Pos:Add(Mount:LocalToWorld(Mount.Muzzle))
			Dir:Add(Mount:GetForward())
			Vel:Add(Base:GetVelocity())
		else
			local Point = Mount.MountPoints[Mount.PointIndex]

			Pos:Add(IsValid(Point.Missile) and Point.Missile:GetPos() or Mount:LocalToWorld(Point.Position))
			Dir:Add(Mount:LocalToWorldAngles(Point.Angle):Forward())
			Vel:Add(Mount.ACF_Velocity or Base:GetVelocity())
			Delay = Mount.LaunchDelay
		end
	end

	if not Data then return end

	Pos:Div(Count)
	Vel:Div(Count)
	Dir:Normalize()
	Vel:Add(Dir * Data.Boost)

	return {
		Name = Group.Name, Data = Data, Time = 0, Gone = 0, Origin = Base:GetPos(), Delay = Data.CanDelay and Delay or 0,
		Burn = Data.Burn, Mass = Data.ProjMass + Data.PropMass,
		PX = Pos.x, PY = Pos.y, PZ = Pos.z, VX = Vel.x, VY = Vel.y, VZ = Vel.z,
		DX = Dir.x, DY = Dir.y, DZ = Dir.z, RX = 0, RY = 0, RZ = 0,
	}
end

-- Flies it for some ticks. In plain numbers, it's thousands of steps for a long fall
local function Fly(Fall, Ticks)
	local Data = Fall.Data
	local PX, PY, PZ, VX, VY, VZ = Fall.PX, Fall.PY, Fall.PZ, Fall.VX, Fall.VY, Fall.VZ
	local DX, DY, DZ, RX, RY, RZ = Fall.DX, Fall.DY, Fall.DZ, Fall.RX, Fall.RY, Fall.RZ
	local Burn, Mass, Time, Delay = Fall.Burn, Fall.Mass, Fall.Time, Fall.Delay
	local Fin, Torque, DragCoef, Thrust = Data.Fin, Data.Torque, Data.Drag, Data.Thrust
	local Gravity = ACF.Gravity.z
	local Turning = Fin > 0 or Burn > 0 -- Without a motor or fins it doesn't matter where the nose points
	local Back    = Data.Shell and Tick * Tick / 2 or 0 -- Shells move by the average of their old and new speed, missiles by the new one

	for _ = 1, Ticks do
		local Speed = sqrt(VX * VX + VY * VY + VZ * VZ)
		local Lift  = Speed * Fin / Mass

		-- The tail fins turn the nose into the airflow
		if Turning then
			local K = Speed * Torque / Mass * Tick

			RX, RY, RZ = RX + (DY * VZ - DZ * VY) * K, RY + (DZ * VX - DX * VZ) * K, RZ + (DX * VY - DY * VX) * K

			local Rate = sqrt(RX * RX + RY * RY + RZ * RZ)

			if Rate > 1e-9 then
				local AX, AY, AZ = RX / Rate, RY / Rate, RZ / Rate
				local Turn = math.rad(Rate * Tick)
				local S, C = sin(Turn), cos(Turn)
				local Dot  = (AX * DX + AY * DY + AZ * DZ) * (1 - C)

				DX, DY, DZ = DX * C + (AY * DZ - AZ * DY) * S + AX * Dot, DY * C + (AZ * DX - AX * DZ) * S + AY * Dot, DZ * C + (AX * DY - AY * DX) * S + AZ * Dot

				local Length = sqrt(DX * DX + DY * DY + DZ * DZ)

				DX, DY, DZ = DX / Length, DY / Length, DZ / Length
			end

			local Damping = 1 - 0.7 * Tick

			RX, RY, RZ = RX * Damping, RY * Damping, RZ * Damping
		end

		local Push = 0

		if Burn > 0 and Time >= Delay then
			Push = min(Burn / Tick, 1) * Thrust
			Burn = max(Burn - Tick, 0)
			Mass = Data.ProjMass + Data.PropMass * Burn / Data.FullBurn
			Push = Push / Mass
		end

		local Drag  = DragCoef * Speed / Mass
		local Along = DX * VX + DY * VY + DZ * VZ
		local AX = DX * Push - (VX - DX * Along) * Lift - VX * Drag
		local AY = DY * Push - (VY - DY * Along) * Lift - VY * Drag
		local AZ = DZ * Push - (VZ - DZ * Along) * Lift - VZ * Drag + Gravity

		VX, VY, VZ = VX + AX * Tick, VY + AY * Tick, VZ + AZ * Tick
		PX, PY, PZ = PX + VX * Tick - AX * Back, PY + VY * Tick - AY * Back, PZ + VZ * Tick - AZ * Back
		Time = Time + Tick
	end

	Fall.PX, Fall.PY, Fall.PZ, Fall.VX, Fall.VY, Fall.VZ = PX, PY, PZ, VX, VY, VZ
	Fall.DX, Fall.DY, Fall.DZ, Fall.RX, Fall.RY, Fall.RZ = DX, DY, DZ, RX, RY, RZ
	Fall.Burn, Fall.Mass, Fall.Time = Burn, Mass, Time
end

local Trace = { output = {} }

-- Flies one leg and looks for something in the way. Returns whether it's over, and the trace if it landed
local function FlyLeg(Fall, Base)
	local Near  = Fall.Gone < Clear
	local Start = Vector(Fall.PX, Fall.PY, Fall.PZ)

	Fall.LegStart = Fall.Time

	Fly(Fall, Near and ShortLeg or Leg)

	-- The fins can throw it out of the world at silly speeds
	local Speed = abs(Fall.VX) + abs(Fall.VY) + abs(Fall.VZ)
	if Speed ~= Speed or Speed > 1e6 then return true end

	local End = Vector(Fall.PX, Fall.PY, Fall.PZ)

	Trace.start  = Start
	Trace.endpos = End
	Trace.filter = Base
	Trace.mask   = Near and MASK_SOLID_BRUSHONLY or MASK_SOLID

	local Result = util.TraceLine(Trace)

	Fall.Gone = Fall.Gone + Start:Distance(End)

	-- It can leave through the sky and come back
	if Result.Hit and not Result.HitSky and not Result.StartSolid then
		Fall.Way = (End - Start):GetNormalized()

		return true, Result
	end

	return Fall.Time >= (Fall.Data.Shell and MaxShell or MaxFall)
end

local function WriteFloats(V)
	net.WriteFloat(V.x)
	net.WriteFloat(V.y)
	net.WriteFloat(V.z)
end

-- Along with what the pilot's side needs to move it on with the aircraft until the next one
local function Send(Entity, SelfTbl, Fall, Result)
	if not Result and not SelfTbl.CCIPSent then return end

	SelfTbl.CCIPSent = Result and true or nil

	net.Start("ACF_Controller_CCIP", Result and true or false)
	net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
	net.WriteBool(Result and true or false)

	if Result then
		net.WriteString(Fall.Name)
		net.WriteBool(Fall.Data.Shell or false)
		net.WriteFloat(Fall.LegStart + (Fall.Time - Fall.LegStart) * Result.Fraction)
		WriteFloats(Result.HitPos)
		WriteFloats(Result.HitNormal)
		WriteFloats(Fall.Origin)
		WriteFloats(Fall.Data.Shell and Fall.ToHit or Fall.Way)
	end

	net.Send(SelfTbl.Driver)
end

local SpentTick, Spent = 0, 0

--- Works on where the picked weapon would land, a bit each tick
function ENT:ProcessCCIP(SelfTbl)
	local Base  = SelfTbl.ACF_LiveData.Baseplate
	local Group = SelfTbl.Flying and IsValid(Base) and not self:GetDisableCCIP() and not self:GetDisableAIOHUD() and self:GetPickedWeapon(SelfTbl)
	local Fall  = SelfTbl.CCIPFall

	if not Group then
		SelfTbl.CCIPFall = nil
		Send(self, SelfTbl)

		return
	end

	if not Fall or Fall.Name ~= Group.Name then
		if not Fall and Clock.CurTime < (SelfTbl.CCIPNext or 0) then return end

		Fall = StartFall(SelfTbl, Base, Group)
		SelfTbl.CCIPFall = Fall
		SelfTbl.CCIPNext = Clock.CurTime + (Every - 0.5) * Tick

		if not Fall then return Send(self, SelfTbl) end

		Fall.Angles = Base:GetAngles()
	end

	local Now = engine.TickCount()

	if SpentTick ~= Now then SpentTick, Spent = Now, 0 end

	local Start = SysTime()

	repeat
		local Done, Result = FlyLeg(Fall, Base)

		if Done then
			SelfTbl.CCIPFall = nil

			if Result then Fall.ToHit = WorldToLocal(Result.HitPos, angle_zero, Fall.Origin, Fall.Angles) end

			Send(self, SelfTbl, Fall, Result)

			break
		end
	until Spent + SysTime() - Start > Budget

	Spent = Spent + SysTime() - Start
end

return Init
