AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF         = ACF
local Flight      = ACF.Flight
local Mobility    = ACF.Mobility
local MobilityObj = Mobility.Objects

local InchToMeter = 0.0254
local DrivenFor   = 0.15 -- seconds without the engine asking before it counts as unpowered
local GroundMask  = bit.bor(MASK_SOLID_BRUSHONLY, MASK_WATER)
local StrikeMask  = bit.bor(MASK_SOLID, MASK_WATER)
local StrikeRays  = 2
local EntityEvery = 0.5 -- seconds between checks against other entities, the ground is checked every few ticks
local GoldenAngle = 137.508

local abs, min, max, sqrt, Clamp = math.abs, math.min, math.max, math.sqrt, math.Clamp

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.prop_hub)
end

function ENT:ACF_PostUpdateEntityData()
	local D      = self:ACF_GetUserVar("Diameter")
	local Blades = math.Round(self:ACF_GetUserVar("Blades"))
	local Width  = self:ACF_GetUserVar("BladeWidth")
	local Mode   = self:ACF_GetUserVar("PitchMode")

	if Mode ~= "Variable" and Mode ~= "ConstantSpeed" then Mode = "Fixed" end

	-- Thrust along Up, the shaft comes in from below, or from above on a pusher
	local Pusher = self:ACF_GetUserVar("Pusher")

	local Design = self:ACF_GetUserVar("Design")
	local Look   = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US

	ACF.DressAircraftPart(self)

	local Length = self:GetSize().z

	-- Wood for fixed pitch, swept ones once there's five or more
	self:SetNW2Int("ACF_PropStyle", Mode == "Fixed" and 0 or Blades >= 5 and 2 or Look.Blade)
	self.In = Pusher and ACF.LocalPlane(Vector(0, 0, Length * 0.5), Vector(0, 0, -1)) or ACF.LocalPlane(Vector(0, 0, -Length * 0.5), Vector(0, 0, 1))

	-- Wooden fixed pitch props are light, metal ones with a pitch change hub are not
	-- Piper Cub 72 in wood about 11 kg, Spitfire's 4 blade Rotol about 180 kg
	local Dm    = D * InchToMeter
	local Fixed = Mode == "Fixed"
	local Ducted = self:ACF_GetUserVar("Ducted")
	local Mass  = (Fixed and 1.2 or 2.2) * Blades * Width * Dm ^ 2.5 + (Fixed and 1 or 15) + (Ducted and 6 * Dm * Dm or 0)

	self.PropDucted = Ducted

	ACF.Contraption.SetMass(self, Mass)

	self.PropDiameter = Dm
	self.PropBlades   = Blades
	self.PropWidth    = Width
	self.PropMode     = Mode
	self.PropMass     = Mass
	self.PropInertia  = 0.8 * Mass * (0.5 * Dm) ^ 2 / 3 -- blades as rods
	self.PropSpin     = self:ACF_GetUserVar("Reverse") and -1 or 1
	self.Gearboxes    = self.Gearboxes or {}
	self.BladeHealth  = 1 -- what's left of the blades after striking things, a fresh one from the menu is straight again

	if not self.StrikeTrace then
		local Prop = self

		-- World and water only, no filter to run
		self.GroundTrace = { mask = GroundMask, output = {} }

		self.StrikeTrace = {
			mask   = StrikeMask,
			output = {},
			filter = function(Ent)
				local Own = Prop.StrikeOwn

				return Ent ~= Prop and not (Own and Own[Ent])
			end,
		}
	end

	local Low, High = self:ACF_GetUserVar("PitchMin"), self:ACF_GetUserVar("PitchMax")
	self.PitchLow, self.PitchHigh = min(Low, High), max(Low, High)
	self.PitchRate = self:ACF_GetUserVar("PitchRate")

	if Mode == "Fixed" then
		self.BladeAngle = self:ACF_GetUserVar("Pitch")
	else
		self.BladeAngle   = Clamp(self.BladeAngle or self:ACF_GetUserVar("Pitch"), self.PitchLow, self.PitchHigh)
		self.TargetPitch  = Clamp(self.TargetPitch or self:ACF_GetUserVar("Pitch"), self.PitchLow, self.PitchHigh)
		self.GovernorRPM  = self.WantedRPM or self:ACF_GetUserVar("GovernorRPM")
	end

	self:SetNW2Int("ACF_PropBlades", Blades)
	self:SetNW2Float("ACF_PropDiameter", D)
	self:SetNW2Float("ACF_PropWidth", Width)
	self:SetNW2Float("ACF_PropPitch", self.BladeAngle)
	self:SetNW2Int("ACF_PropSpin", self.PropSpin)
	self:SetNW2Bool("ACF_PropDucted", Ducted)

	Flight.GetPropTable(Blades, Width)
end

do -- Linking to gearboxes, same as waterjets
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

	ACF.RegisterClassLink("acf_propeller", "acf_gearbox", function(This, Gearbox)
		if Gearbox:ACF_GetUserVar("Effectors")[This] then return false, "This propeller is already connected to this gearbox!" end

		local Link, Angle = GenerateLinkTable(Gearbox, This)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(Angle) .. " deg)" end

		Gearbox:ACF_GetUserVar("Effectors")[This] = Link
		This.Gearboxes[Gearbox] = Link

		Gearbox:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return true, "Propeller linked successfully."
	end)

	ACF.RegisterClassUnlink("acf_propeller", "acf_gearbox", function(This, Gearbox)
		if not Gearbox:ACF_GetUserVar("Effectors")[This] then return false, "This propeller is not connected to this gearbox!" end

		Gearbox:ACF_GetUserVar("Effectors")[This] = nil
		This.Gearboxes[Gearbox] = nil

		Gearbox:UpdateLinkHints()

		return true, "Propeller unlinked successfully."
	end)
end

ACF.AddInputAction("acf_propeller", "Pitch", function(Entity, Value)
	if Entity.PropMode ~= "Variable" then return end

	Entity.TargetPitch = Clamp(Value, Entity.PitchLow, Entity.PitchHigh)
end)

ACF.AddInputAction("acf_propeller", "RPM", function(Entity, Value)
	if Entity.PropMode ~= "ConstantSpeed" then return end

	Entity.WantedRPM   = Value > 0 and Value or nil
	Entity.GovernorRPM = Entity.WantedRPM or Entity:ACF_GetUserVar("GovernorRPM")
end)

local function HealthScale(SelfTbl)
	local EntACF = SelfTbl.ACF
	if not EntACF or not EntACF.MaxHealth or EntACF.MaxHealth <= 0 then return 1 end

	return max(EntACF.Health / EntACF.MaxHealth, 0)
end

--- Torque the propeller needs at InputRPM, what the engine has to give it. Called by the gearbox every tick it drives it
function ENT:Calc(InputRPM)
	local SelfTbl = self:GetTable()

	SelfTbl.ShaftRPM = InputRPM
	SelfTbl.CalcTime = CurTime()

	if ACF.IsDestroyed(self, SelfTbl) then return 0 end

	local Tab = Flight.GetPropTable(SelfTbl.PropBlades, SelfTbl.PropWidth)
	local _, Torque = Flight.PropellerForces(Tab, SelfTbl.PropDiameter, SelfTbl.BladeAngle, abs(InputRPM), SelfTbl.AxialSpeed or 0, SelfTbl.AirDensity or Flight.AirDensity)

	-- The air is turning it faster than that. Like a wheel rolling faster than its engine, it runs free until the engine catches up
	if Torque < 0 and InputRPM > 0 then return 0 end

	return Torque * sqrt(HealthScale(SelfTbl)) * SelfTbl.BladeHealth / Flight.ShaftDrives(SelfTbl)
end

-- Thrust comes from how fast it turns and the air, not from the torque the engine passes on
-- That number has the mass ratio in it, the flight core already moves the whole aircraft by its real mass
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

local function UpdatePitch(SelfTbl, RPM, Dt)
	local Mode = SelfTbl.PropMode
	if Mode == "Fixed" then return end

	local Step  = SelfTbl.PitchRate * Dt
	local Angle = SelfTbl.BladeAngle

	if Mode == "Variable" then
		Angle = Angle + Clamp(SelfTbl.TargetPitch - Angle, -Step, Step)
	elseif RPM > 1 then
		-- Governor: coarser blades soak up more power and slow it down
		local Error = (RPM - SelfTbl.GovernorRPM) / SelfTbl.GovernorRPM

		Angle = Angle + Clamp(Error * 400 * Dt, -Step, Step)
	end

	SelfTbl.BladeAngle = Clamp(Angle, SelfTbl.PitchLow, SelfTbl.PitchHigh)
end

--- Called by the flight core every tick before it pushes the aircraft. Forces are in newtons, real values.
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Base    = State.Base
	local Phys    = State.Phys
	local Now     = CurTime()
	local Dt      = engine.TickInterval()

	local Driven = SelfTbl.DrivenTime and SelfTbl.CalcTime and Now - SelfTbl.DrivenTime < DrivenFor and Now - SelfTbl.CalcTime < DrivenFor

	-- Plain numbers from here on, this runs every tick
	local Axis = self:GetUp()
	local Pos  = self:GetPos()
	local Vel  = Phys:GetVelocityAtPoint(Pos)
	local Ax, Ay, Az = Axis:Unpack()
	local Px, Py, Pz = Pos:Unpack()
	local Vx, Vy, Vz = Vel.x * InchToMeter, Vel.y * InchToMeter, Vel.z * InchToMeter
	local VA = Vx * Ax + Vy * Ay + Vz * Az

	SelfTbl.AxialSpeed = VA
	SelfTbl.AirDensity = State.AirDensity or Flight.AirDensity

	local Tab = Flight.GetPropTable(SelfTbl.PropBlades, SelfTbl.PropWidth)
	local RPM = SelfTbl.SpinRPM or 0
	local Thrust, Torque = 0, 0

	if Driven and not ACF.IsDestroyed(self, SelfTbl) then
		local Shaft = (SelfTbl.ShaftRPM or 0) * (SelfTbl.Clutch or 1)

		Thrust, Torque = Flight.PropellerForces(Tab, SelfTbl.PropDiameter, SelfTbl.BladeAngle, abs(Shaft), VA, SelfTbl.AirDensity)

		-- The engine can't hold it back, only push it. Backwards it's always the engine's doing
		if Torque < 0 and Shaft > 0 then Driven = false else RPM = Shaft end
	else
		Driven = false
	end

	if not Driven then
		RPM, Thrust = Flight.Windmill(Tab, SelfTbl.PropDiameter, SelfTbl.BladeAngle, abs(RPM), VA, SelfTbl.AirDensity, SelfTbl.PropInertia, Dt)
		Torque = 0 -- on a loose shaft nothing twists the aircraft back
	end

	SelfTbl.SpinRPM  = RPM
	SelfTbl.Windmill = not Driven and Thrust < 0

	UpdatePitch(SelfTbl, abs(RPM), Dt)

	if Thrust ~= 0 or Torque ~= 0 then
		local Health = sqrt(HealthScale(SelfTbl))

		Thrust, Torque = Thrust * Health * SelfTbl.BladeHealth, Torque * Health * SelfTbl.BladeHealth

		-- A shroud stops the tips spilling air: a third more standing still, a little less going fast
		if SelfTbl.PropDucted and Driven and RPM ~= 0 then
			local J = math.abs(VA) / (math.abs(RPM) / 60 * SelfTbl.PropDiameter)

			Thrust = Thrust * (1.3 - 0.4 * math.min(J / 1.2, 1))
		end

		-- Running backwards it pushes the other way, and badly
		if RPM < 0 then Thrust = -0.5 * Thrust end
	end

	local Spin  = SelfTbl.PropSpin * (RPM < 0 and -1 or 1)
	local Omega = abs(RPM) * math.pi / 30

	if Thrust ~= 0 then
		local Fx, Fy, Fz = Px, Py, Pz

		-- P-factor: with the air coming in from the side, the blade going against it bites harder
		local Cx, Cy, Cz = Vx - Ax * VA, Vy - Ay * VA, Vz - Az * VA
		local Side = sqrt(Cx * Cx + Cy * Cy + Cz * Cz)

		if Side > 0.1 and Omega > 0 then
			local Radius = 0.5 * SelfTbl.PropDiameter
			local Offset = Radius * min(Side / (Omega * 0.75 * Radius), 0.25) / InchToMeter * Spin / Side

			-- Axis x (-Cross), the side the air comes from turned a quarter round
			Fx = Px + (Ay * -Cz - Az * -Cy) * Offset
			Fy = Py + (Az * -Cx - Ax * -Cz) * Offset
			Fz = Pz + (Ax * -Cy - Ay * -Cx) * Offset
		end

		Flight.AddForceRaw(Base, Ax * Thrust, Ay * Thrust, Az * Thrust, Fx, Fy, Fz)
	end

	-- The engine twists the propeller one way, the airframe gets twisted back
	if Torque ~= 0 then
		local Back = -Torque * Spin

		Flight.AddTorqueRaw(Base, Ax * Back, Ay * Back, Az * Back)
	end

	if Omega > 0 then self:CheckStrike(SelfTbl, Pos, Axis, Omega) end

	-- Bent blades shake the whole aircraft
	if Torque ~= 0 and SelfTbl.BladeHealth < 1 then
		local Shake = VectorRand():Cross(Axis) * (Torque * (1 - SelfTbl.BladeHealth))

		Flight.AddTorque(Base, Shake)
	end

	-- Turning a spinning propeller takes a torque at right angles to the turn, H x W
	if Omega > 0 then
		local W  = Phys:LocalToWorldVector(Phys:GetAngleVelocity())
		local H  = SelfTbl.PropInertia * Omega * Spin * math.pi / 180
		local Wx, Wy, Wz = W:Unpack()

		Flight.AddTorqueRaw(Base, H * (Ay * Wz - Az * Wy), H * (Az * Wx - Ax * Wz), H * (Ax * Wy - Ay * Wx))
	end

	-- Slipstream speed far behind the disc, for the wings and tail it blows over
	local Area = math.pi * (0.5 * SelfTbl.PropDiameter) ^ 2
	local Wash = 0

	if Thrust > 0 then
		Wash = sqrt(VA * VA + 2 * Thrust / (SelfTbl.AirDensity * Area)) - VA
	end

	SelfTbl.WashSpeed = Wash
	SelfTbl.Thrust    = Thrust

	if (SelfTbl.NextOutput or 0) < Now then
		SelfTbl.NextOutput = Now + 0.25

		local Shown = SelfTbl.ShownRPM or 0

		-- Only what changed enough to see
		if abs(RPM - Shown) > 10 or abs(Thrust - (SelfTbl.ShownThrust or 0)) > 10 or SelfTbl.BladeAngle ~= SelfTbl.ShownPitch then
			SelfTbl.ShownRPM, SelfTbl.ShownThrust, SelfTbl.ShownPitch = RPM, Thrust, SelfTbl.BladeAngle

			WireLib.TriggerOutput(self, "RPM", math.Round(abs(RPM)))
			WireLib.TriggerOutput(self, "Thrust", math.Round(Thrust))
			WireLib.TriggerOutput(self, "Pitch", math.Round(SelfTbl.BladeAngle, 1))

			self:SetNW2Float("ACF_PropRPM", RPM)
			self:SetNW2Float("ACF_PropPitch", SelfTbl.BladeAngle)
			self:UpdateOverlay()
		end
	end
end

-- A few rays across the disc every few ticks, anything in the way that isn't part of this aircraft gets hit by the blades
function ENT:CheckStrike(SelfTbl, Pos, Axis, Omega)
	local Wait = (SelfTbl.StrikeWait or 0) - 1

	SelfTbl.StrikeWait = Wait
	if Wait > 0 or SelfTbl.BladeHealth <= 0 then return end

	SelfTbl.StrikeWait = math.random(4, 7)

	local Now    = CurTime()
	local Ray    = SelfTbl.GroundTrace
	local Radius = 0.5 * SelfTbl.PropDiameter / InchToMeter
	local Root   = max(self:ACF_GetUserVar("Diameter") * 0.12, 3) * 0.5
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
		Ray.endpos = Pos + Out * Radius * 0.97

		local Trace = util.TraceLine(Ray)

		if Trace.Hit and not Trace.StartSolid then
			self:Strike(SelfTbl, Trace, Omega, Radius)
			return
		end
	end
end

function ENT:Strike(SelfTbl, Trace, Omega, Radius)
	local TipSpeed = Omega * Radius * InchToMeter

	-- Wood shatters and metal bends, faster tips do more of it
	local Loss = Clamp(TipSpeed / 400, 0.15, 0.8)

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
	Effect:SetMagnitude(2)
	Effect:SetScale(1)
	util.Effect("MetalSpark", Effect)

	self:EmitSound(SelfTbl.BladeHealth > 0 and "physics/metal/metal_box_impact_hard2.wav" or "physics/wood/wood_crate_break4.wav", 90, math.random(90, 110))

	if SelfTbl.BladeHealth <= 0 then self:SetNW2Int("ACF_PropBlades", 0) end

	hook.Run("ACF_OnPropellerStrike", self, Trace, SelfTbl.BladeHealth)
	self:UpdateOverlay()
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	for Gearbox in pairs(self.Gearboxes or {}) do
		if IsValid(Gearbox) then self:Unlink(Gearbox) end
	end
end

--- About what it gives standing still with a fitting engine, in newtons, and the world direction it pushes in
function ENT:GetRatedThrust()
	return 700 * self.PropDiameter ^ 2, self:GetUp()
end

function ENT:GetCost()
	return 1 + (self.PropDiameter or 0) * 0.5
end

function ENT:ACF_UpdateOverlayState(State)
	local D     = self:ACF_GetUserVar("Diameter")
	local Pitch = 0.75 * math.pi * D * math.tan(math.rad(self.BladeAngle or 0))

	State:AddKeyValue("Size", ("%s in x %s in pitch, %d blades, %.1fx wide"):format(math.Round(D), math.Round(Pitch), self.PropBlades or 2, self.PropWidth or 1))
	State:AddNumber("RPM", math.Round(abs(self.SpinRPM or 0)), self.Windmill and " (windmilling)" or "")
	State:AddNumber("Thrust", math.Round(self.Thrust or 0), " N")
	State:AddNumber("Blade Angle", math.Round(self.BladeAngle or 0, 1), " deg")
	State:AddNumber("Mass", math.Round(self.PropMass or 0, 1), " kg")

	if (self.BladeHealth or 1) < 1 then
		State:AddError(self.BladeHealth > 0 and ("Bent blades, %d%% left"):format(self.BladeHealth * 100) or "Blades shattered")
	end
end
