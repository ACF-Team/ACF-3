AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF         = ACF
local Flight      = ACF.Flight
local Mobility    = ACF.Mobility
local MobilityObj = Mobility.Objects

local InchToMeter = 0.0254
local DrivenFor   = 0.15 -- seconds without the engine asking before it counts as unpowered
local SpinUp      = 1.5  -- seconds for the rotor to catch the shaft, the engine feels it while it does
local Friction    = 0.01 -- share of its spin the rotor loses per second to its bearings
local GroundMask  = bit.bor(MASK_SOLID_BRUSHONLY, MASK_WATER)
local StrikeMask  = bit.bor(MASK_SOLID, MASK_WATER)
local StrikeRays  = 3
local EntityEvery = 0.5
local GoldenAngle = 137.508
local CollectiveRate = 40 -- deg/s
local CyclicRate     = 60 -- deg/s

local abs, min, max, sqrt, rad, Clamp = math.abs, math.min, math.max, math.sqrt, math.rad, math.Clamp

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.rotor_hub)
end

function ENT:ACF_PostUpdateEntityData()
	local D      = self:ACF_GetUserVar("Diameter")
	local Blades = math.Round(self:ACF_GetUserVar("Blades"))
	local Chord  = self:ACF_GetUserVar("Chord")
	local Hub    = self:ACF_GetUserVar("Hub")
	local Hub2   = max(D * 0.05, 4)
	local Length = max(D * 0.03, 4)

	if not Flight.RotorHinges[Hub] then Hub = "Teetering" end

	-- Thrust along Up, the mast comes in from below
	local Design = self:ACF_GetUserVar("Design")
	local Look   = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US

	ACF.DressAircraftPart(self, ACF.AircraftModels.rotor_hub, Design, { hub = Hub == "Articulated" and 2 or Hub == "Hingeless" and 3 or Blades == 2 and Look.TwoBladeHub or 0 })

	self:SetNW2Int("ACF_RotorTip", Look.Tip)
	self:SetNW2Float("ACF_RotorHub", Hub2)
	self:SetSize(Vector(Hub2, Hub2, Length))
	self.In = ACF.LocalPlane(Vector(0, 0, -Length * 0.5), Vector(0, 0, 1))

	-- Blades from real ones: R22 about 25 kg, UH-60 about 115 kg
	local R     = D * 0.5 * InchToMeter
	local C     = Chord * InchToMeter
	local Blade = 28 * C * R + 1
	local Mass  = Blades * Blade * 1.2 + 5

	ACF.Contraption.SetMass(self, Mass)

	self.Rotor = {
		Radius    = R,
		Blades    = Blades,
		Solidity  = Blades * C / (math.pi * R),
		Twist     = rad(self:ACF_GetUserVar("Twist")),
		Hinge     = Flight.RotorHinges[Hub],
		BladeMass = Blade,
		Lock      = Flight.RotorLock(C, R, Blade),
		Spin      = self:ACF_GetUserVar("Reverse") and -1 or 1,
	}

	self.RotorState   = self.RotorState or {}
	self.RotorMass    = Mass
	self.RotorInertia = Blades * Blade * R * R / 3
	self.PropDiameter = 2 * R -- the slipstream code takes rotors as well
	self.Gearboxes    = self.Gearboxes or {}
	self.BladeHealth  = 1

	local Low, High = self:ACF_GetUserVar("CollectiveMin"), self:ACF_GetUserVar("CollectiveMax")

	self.CollectiveLow, self.CollectiveHigh = min(Low, High), max(Low, High)
	self.CyclicLimit = self:ACF_GetUserVar("CyclicMax")
	self.Collective  = Clamp(self.Collective or self.CollectiveLow, self.CollectiveLow, self.CollectiveHigh)
	self.TargetCollective = Clamp(self.TargetCollective or self.Collective, self.CollectiveLow, self.CollectiveHigh)
	self.CyclicX, self.CyclicY = self.CyclicX or 0, self.CyclicY or 0
	self.TargetCyclicX, self.TargetCyclicY = self.TargetCyclicX or 0, self.TargetCyclicY or 0

	if not self.StrikeTrace then
		local Rotor = self

		self.GroundTrace = { mask = GroundMask, output = {} }
		self.StrikeTrace = {
			mask   = StrikeMask,
			output = {},
			filter = function(Ent)
				local Own = Rotor.StrikeOwn

				return Ent ~= Rotor and not (Own and Own[Ent])
			end,
		}
	end

	self:SetNW2Int("ACF_RotorBlades", Blades)
	self:SetNW2Float("ACF_RotorDiameter", D)
	self:SetNW2Float("ACF_RotorChord", Chord)
	self:SetNW2Int("ACF_RotorSpin", self.Rotor.Spin)
end

do -- Linking to gearboxes, same as propellers
	local function GenerateLinkTable(Entity, Target)
		local InPos      = Target.In and Target.In.Pos or Vector()
		local InPosWorld = Target:LocalToWorld(InPos)
		local Plane, Side

		if Entity:WorldToLocal(InPosWorld).y < 0 then
			Plane, Side = Entity.OutL, 0
		else
			Plane, Side = Entity.OutR, 1
		end

		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Target.In, Entity, Plane)

		if Excessive then
			Mobility.LinkFailure.Angle(Entity, Plane, Target, Target.In, Angle)

			return nil, Angle
		end

		local Link = MobilityObj.Link(Entity, Target)

		Link:SetOrigin(Plane.Pos)
		Link:SetTargetPos(InPos)
		Link:SetAxis(Plane.Dir)
		Link.OutDirection = Plane.Dir
		Link.Side = Side
		Link.RopeLen = (Entity:LocalToWorld(Plane.Pos) - InPosWorld):Length()

		return Link, Angle
	end

	ACF.RegisterClassLink("acf_rotor", "acf_gearbox", function(This, Gearbox)
		if Gearbox:ACF_GetUserVar("Effectors")[This] then return false, "This rotor is already connected to this gearbox!" end

		local Link, Angle = GenerateLinkTable(Gearbox, This)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(Angle) .. " deg)" end

		Gearbox:ACF_GetUserVar("Effectors")[This] = Link
		This.Gearboxes[Gearbox] = Link

		Gearbox:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return true, "Rotor linked successfully."
	end)

	ACF.RegisterClassUnlink("acf_rotor", "acf_gearbox", function(This, Gearbox)
		if not Gearbox:ACF_GetUserVar("Effectors")[This] then return false, "This rotor is not connected to this gearbox!" end

		Gearbox:ACF_GetUserVar("Effectors")[This] = nil
		This.Gearboxes[Gearbox] = nil

		Gearbox:UpdateLinkHints()

		return true, "Rotor unlinked successfully."
	end)
end

--- Collective in degrees at three quarters of the radius, held to the menu's limits
function ENT:SetTargetCollective(Degrees)
	self.TargetCollective = Clamp(Degrees, self.CollectiveLow, self.CollectiveHigh)
end

--- Disc tilt from the swashplate in degrees, forward and right positive, held inside the cyclic limit
function ENT:SetTargetCyclic(Forward, Right)
	local Limit = self.CyclicLimit
	local Size  = sqrt(Forward * Forward + Right * Right)

	if Size > Limit and Size > 0 then Forward, Right = Forward * Limit / Size, Right * Limit / Size end

	self.TargetCyclicX, self.TargetCyclicY = Forward, Right
end

ACF.AddInputAction("acf_rotor", "Collective", function(Entity, Value)
	Entity:SetTargetCollective(Value)
end)

ACF.AddInputAction("acf_rotor", "CyclicPitch", function(Entity, Value)
	Entity:SetTargetCyclic(Value, Entity.WireCyclicRoll or 0)
	Entity.WireCyclicPitch = Value
end)

ACF.AddInputAction("acf_rotor", "CyclicRoll", function(Entity, Value)
	Entity:SetTargetCyclic(Entity.WireCyclicPitch or 0, Value)
	Entity.WireCyclicRoll = Value
end)

local function HealthScale(SelfTbl)
	local EntACF = SelfTbl.ACF
	if not EntACF or not EntACF.MaxHealth or EntACF.MaxHealth <= 0 then return 1 end

	return max(EntACF.Health / EntACF.MaxHealth, 0)
end

--- Torque the rotor takes at InputRPM. A rotor turning faster than its shaft overruns the freewheel and takes none
function ENT:Calc(InputRPM)
	local SelfTbl = self:GetTable()

	SelfTbl.ShaftRPM = InputRPM
	SelfTbl.CalcTime = CurTime()

	if ACF.IsDestroyed(self, SelfTbl) then return 0 end

	local Shaft = abs(InputRPM) * math.pi / 30
	local Omega = SelfTbl.Omega or 0

	if Shaft < Omega - 0.5 then return 0 end

	-- Bringing a heavy rotor up to speed takes a while, the engine bogs down doing it
	local Catch = SelfTbl.RotorInertia * max(Shaft - Omega, 0) / SpinUp

	return (max(SelfTbl.AeroTorque or 0, 0) + Catch) / Flight.ShaftDrives(SelfTbl)
end

-- How hard it pushes comes from how fast it turns and the air, the torque passed on has the mass ratio in it
function ENT:Act(Torque)
	if Torque == 0 then return end

	local SelfTbl = self:GetTable()
	local Clutch  = 0

	for Gearbox, Link in pairs(SelfTbl.Gearboxes) do
		if IsValid(Gearbox) then
			local Value = Link.Side == 0 and Gearbox.LClutch or Gearbox.RClutch
			Clutch = max(Clutch, Value or 1)
		end
	end

	SelfTbl.Clutch     = Clutch
	SelfTbl.DrivenTime = CurTime()

	Flight.CountShaftDrive(SelfTbl, SelfTbl.DrivenTime)
end

local function Approach(Value, Target, Step)
	return Value + Clamp(Target - Value, -Step, Step)
end

local function GroundHeight(SelfTbl, Pos, Radius)
	local Wait = (SelfTbl.GroundWait or 0) - 1

	SelfTbl.GroundWait = Wait
	if Wait > 0 then return SelfTbl.GroundFactor or 1 end

	SelfTbl.GroundWait = 8

	local Ray  = SelfTbl.GroundTrace
	local Down = 2.5 * Radius / InchToMeter

	Ray.start  = Pos
	Ray.endpos = Pos - Vector(0, 0, Down)

	local Trace  = util.TraceLine(Ray)
	local Factor = Trace.Hit and Flight.RotorGroundEffect(Radius, Trace.Fraction * Down * InchToMeter) or 1

	SelfTbl.GroundFactor = Factor

	return Factor
end

--- Called by the flight core every tick before it pushes the aircraft. Forces are in newtons, real values
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Base    = State.Base
	local Phys    = State.Phys
	local Now     = CurTime()
	local Dt      = engine.TickInterval()
	local Rotor   = SelfTbl.Rotor
	local Dead    = ACF.IsDestroyed(self, SelfTbl)

	-- Blades follow the swashplate at the servos' pace
	SelfTbl.Collective = Approach(SelfTbl.Collective, SelfTbl.TargetCollective, CollectiveRate * Dt)
	SelfTbl.CyclicX    = Approach(SelfTbl.CyclicX, SelfTbl.TargetCyclicX, CyclicRate * Dt)
	SelfTbl.CyclicY    = Approach(SelfTbl.CyclicY, SelfTbl.TargetCyclicY, CyclicRate * Dt)

	local Forward = self:GetForward()
	local Left    = -self:GetRight()
	local Up      = self:GetUp()
	local Pos     = self:GetPos()
	local Vel     = Phys:GetVelocityAtPoint(Pos) * InchToMeter
	local Vx, Vy, Vz = Vel:Dot(Forward), Vel:Dot(Left), Vel:Dot(Up)
	local Omega   = SelfTbl.Omega or 0
	local Ground  = GroundHeight(SelfTbl, Pos, Rotor.Radius)
	local Health  = Dead and 0 or sqrt(HealthScale(SelfTbl)) * SelfTbl.BladeHealth

	local Spin = Rotor.Spin
	local Turn = Phys:LocalToWorldVector(Phys:GetAngleVelocity()) * (math.pi / 180)
	local Tx, Ty, Tz, Thrust, H, Torque, Mx, My = Flight.RotorForces(Rotor, SelfTbl.RotorState, Vx, Vy, Vz, Turn:Dot(Forward), Turn:Dot(Left), Omega,
		rad(SelfTbl.Collective), rad(SelfTbl.CyclicX), rad(-SelfTbl.CyclicY), Ground, State.AirDensity or Flight.AirDensity, Dt)

	Thrust, H, Mx, My = Thrust * Health, H * Health, Mx * Health, My * Health

	-- In its own wake the thrust comes and goes
	local Ring = SelfTbl.RotorState.Ring or 0

	if Ring > 0 then
		SelfTbl.Buffet = ((SelfTbl.Buffet or 0) + (math.Rand(-1, 1) - (SelfTbl.Buffet or 0)) * 0.2)
		Thrust = Thrust * (1 + 0.3 * Ring * SelfTbl.Buffet)
	end

	SelfTbl.AeroTorque = Torque

	-- Driven while the shaft keeps up, freewheeling once the air turns it faster
	local Driven = not Dead and SelfTbl.DrivenTime and SelfTbl.CalcTime and Now - SelfTbl.DrivenTime < DrivenFor and Now - SelfTbl.CalcTime < DrivenFor
	local Shaft  = Driven and abs(SelfTbl.ShaftRPM or 0) * (SelfTbl.Clutch or 1) * math.pi / 30 or 0
	local Inertia = SelfTbl.RotorInertia
	local Drive  = 0

	if Driven and Shaft >= Omega - 0.5 then
		local New = Omega + (Shaft - Omega) * min(Dt / SpinUp, 1)

		Drive = Torque + Inertia * (New - Omega) / Dt
		Omega = New
	else
		Omega = max(Omega - (Torque / Inertia + Friction * Omega) * Dt, 0)
	end

	SelfTbl.Omega   = Omega
	SelfTbl.SpinRPM = Omega * 30 / math.pi

	local Fx, Fy, Fz = 0, 0, 0
	local Px, Py, Pz = Pos:Unpack()

	if Thrust ~= 0 then
		local Nx = Forward.x * Tx + Left.x * Ty + Up.x * Tz
		local Ny = Forward.y * Tx + Left.y * Ty + Up.y * Tz
		local Nz = Forward.z * Tx + Left.z * Ty + Up.z * Tz

		Fx, Fy, Fz = Nx * Thrust, Ny * Thrust, Nz * Thrust
	end

	-- Profile drag of the blades against the way the hub moves through the air
	local Side = sqrt(Vx * Vx + Vy * Vy)

	if H > 0 and Side > 0.1 then
		local Hx, Hy = -Vx / Side * H, -Vy / Side * H

		Fx = Fx + Forward.x * Hx + Left.x * Hy
		Fy = Fy + Forward.y * Hx + Left.y * Hy
		Fz = Fz + Forward.z * Hx + Left.z * Hy
	end

	if Fx ~= 0 or Fy ~= 0 or Fz ~= 0 then Flight.AddForceRaw(Base, Fx, Fy, Fz, Px, Py, Pz) end

	-- Hub moment and the engine's drive twisting the airframe back. The disc flaps free of the mast, so turning the aircraft
	-- doesn't fight its spin the way a propeller does, it trails behind instead
	local Back = -Drive * Spin
	local Gx   = Forward.x * Mx + Left.x * My + Up.x * Back
	local Gy   = Forward.y * Mx + Left.y * My + Up.y * Back
	local Gz   = Forward.z * Mx + Left.z * My + Up.z * Back

	if Omega > 0 then self:CheckStrike(SelfTbl, Pos, Up, Omega) end

	if Gx ~= 0 or Gy ~= 0 or Gz ~= 0 then Flight.AddTorqueRaw(Base, Gx, Gy, Gz) end

	-- Bent blades shake everything
	if Thrust ~= 0 and SelfTbl.BladeHealth < 1 then
		Flight.AddTorque(Base, VectorRand():Cross(Up) * (abs(Thrust) * Rotor.Radius * 0.05 * (1 - SelfTbl.BladeHealth)))
	end

	-- Downwash speed far below the disc, for the tail and anything else under it
	local Area = math.pi * Rotor.Radius * Rotor.Radius

	SelfTbl.WashSpeed = Thrust > 0 and sqrt(Vz * Vz + 2 * Thrust / ((State.AirDensity or Flight.AirDensity) * Area)) - Vz or 0
	SelfTbl.Thrust    = Thrust

	if (SelfTbl.NextOutput or 0) < Now then
		SelfTbl.NextOutput = Now + 0.1

		local RS = SelfTbl.RotorState

		WireLib.TriggerOutput(self, "RPM", math.Round(SelfTbl.SpinRPM))
		WireLib.TriggerOutput(self, "Thrust", math.Round(Thrust))
		WireLib.TriggerOutput(self, "Torque", math.Round(Torque))
		WireLib.TriggerOutput(self, "Collective", math.Round(SelfTbl.Collective, 1))

		self:SetNW2Float("ACF_RotorRPM", SelfTbl.SpinRPM)
		self:SetNW2Float("ACF_RotorCollective", SelfTbl.Collective)
		self:SetNW2Float("ACF_RotorTiltX", math.deg(RS.TiltX or 0))
		self:SetNW2Float("ACF_RotorTiltY", math.deg(RS.TiltY or 0))
		self:SetNW2Float("ACF_RotorConing", math.deg(RS.Coning or 0))

		if (SelfTbl.NextOverlay or 0) < Now then
			SelfTbl.NextOverlay = Now + 0.5
			self:UpdateOverlay()
		end
	end
end

-- A few rays across the disc every few ticks, anything in the way that isn't part of this aircraft gets hit by the blades
function ENT:CheckStrike(SelfTbl, Pos, Axis, Omega)
	local Wait = (SelfTbl.StrikeWait or 0) - 1

	SelfTbl.StrikeWait = Wait
	if Wait > 0 or SelfTbl.BladeHealth <= 0 then return end

	SelfTbl.StrikeWait = math.random(3, 6)

	local Now    = CurTime()
	local Ray    = SelfTbl.GroundTrace
	local Radius = SelfTbl.Rotor.Radius / InchToMeter
	local Root   = max(self:ACF_GetUserVar("Diameter") * 0.05, 4) * 0.5
	local Phase  = (SelfTbl.StrikePhase or 0) + GoldenAngle
	local Ang    = self:GetAngles()

	SelfTbl.StrikePhase = Phase % 360

	if (SelfTbl.NextEntityStrike or 0) < Now then
		local Con = self:CFW_GetContraption()

		SelfTbl.NextEntityStrike = Now + EntityEvery
		SelfTbl.StrikeOwn        = Con and Con.ents
		Ray = SelfTbl.StrikeTrace
	end

	for I = 1, StrikeRays do
		local Dir = Angle(Ang)

		Dir:RotateAroundAxis(Axis, Phase + I * 360 / StrikeRays)

		local Out = Dir:Forward()

		Ray.start  = Pos + Out * Root
		Ray.endpos = Pos + Out * Radius * 0.98

		local Trace = util.TraceLine(Ray)

		if Trace.Hit and not Trace.StartSolid then
			self:Strike(SelfTbl, Trace, Omega, Radius)
			return
		end
	end
end

function ENT:Strike(SelfTbl, Trace, Omega, Radius)
	local TipSpeed = Omega * Radius * InchToMeter

	-- Rotor blades are long and thin, a strike at speed takes most of them
	local Loss = Clamp(TipSpeed / 300, 0.2, 0.9)

	SelfTbl.BladeHealth = max(SelfTbl.BladeHealth - Loss, 0)

	local Hit = Trace.Entity

	if IsValid(Hit) and (Hit:IsPlayer() or Hit:IsNPC()) then
		local Info = DamageInfo()

		Info:SetDamage(TipSpeed)
		Info:SetDamageType(DMG_SLASH)
		Info:SetAttacker(self.CPPIGetOwner and self:CPPIGetOwner() or self)
		Info:SetInflictor(self)
		Info:SetDamagePosition(Trace.HitPos)
		Hit:TakeDamageInfo(Info)
	end

	local Effect = EffectData()

	Effect:SetOrigin(Trace.HitPos)
	Effect:SetNormal(Trace.HitNormal)
	Effect:SetMagnitude(3)
	Effect:SetScale(1.5)
	util.Effect("MetalSpark", Effect)

	self:EmitSound(SelfTbl.BladeHealth > 0 and "physics/metal/metal_box_impact_hard2.wav" or "physics/metal/metal_box_break2.wav", 95, math.random(80, 100))

	if SelfTbl.BladeHealth <= 0 then self:SetNW2Int("ACF_RotorBlades", 0) end

	hook.Run("ACF_OnPropellerStrike", self, Trace, SelfTbl.BladeHealth)
	self:UpdateOverlay()
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	for Gearbox in pairs(self.Gearboxes or {}) do
		if IsValid(Gearbox) then self:Unlink(Gearbox) end
	end
end

--- About what it can hold up, in newtons, and the world direction it pushes in
function ENT:GetRatedThrust()
	local Rotor = self.Rotor

	return 4300 * Rotor.Solidity * math.pi * Rotor.Radius ^ 2, self:GetUp()
end

function ENT:GetCost()
	return 2 + (self.PropDiameter or 0) * 0.5
end

function ENT:ACF_UpdateOverlayState(State)
	local Rotor = self.Rotor or {}

	State:AddKeyValue("Size", ("%s in, %d blades, %s in chord"):format(math.Round(self:ACF_GetUserVar("Diameter")), Rotor.Blades or 2, math.Round(self:ACF_GetUserVar("Chord"), 1)))
	State:AddNumber("RPM", math.Round(self.SpinRPM or 0))
	State:AddNumber("Thrust", math.Round(self.Thrust or 0), " N")
	State:AddNumber("Collective", math.Round(self.Collective or 0, 1), " deg")
	State:AddNumber("Mass", math.Round(self.RotorMass or 0, 1), " kg")

	if (self.BladeHealth or 1) < 1 then
		State:AddError(self.BladeHealth > 0 and ("Damaged blades, %d%% left"):format(self.BladeHealth * 100) or "Blades gone")
	end
end
