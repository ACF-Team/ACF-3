AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

local abs, min, max, sqrt, Clamp = math.abs, math.min, math.max, math.sqrt, math.Clamp

local InchToMeter = 0.0254
local Gravity     = 9.81

-- Gas spring: n for the air in the strut, the gas column is this much longer than the stroke, and the share of the stroke it sits at under the aircraft's weight
local Polytropic = 1.1
local Column     = 1.25
local StaticAt   = 0.6
local Damping    = 0.35 -- of critical at the static point
local Orifice    = 1.2  -- times the static load at 3 m/s of sink, the oil through the orifice
local Rebound    = 1.5  -- extending is damped harder than compressing
local StopAt     = 0.7  -- share of the stroke the rubber stop starts at. Thrust pushes the nose down a lot harder than the weight on it does
local StopTicks  = 6    -- it takes about this many ticks to push back out what went past
local StopEnd    = 1.2  -- squashed flat by here, a gear that got teleported or bent doesn't explode
local StopSoak   = 0.12 -- share of what's still coming it takes out each tick

local TrackTicks  = 4  -- ticks the strut's speed is measured over
local GroundReach = 24 -- inches under the tyre it looks for the ground

local BreakLoad  = 4    -- times what it's rated for
local BreakTime  = 0.1  -- seconds the load is averaged over, a stone under the tyre isn't a crash
local BreakRate  = 3    -- of its health per second, for each time its rating over that

local TaxiSpeed  = 15   -- m/s, the taxi drive gives out past this
local TaxiPush   = 0.15 -- of the weight on the wheel
local GearDrag   = 1.0  -- Cd of the wheel and leg, on their frontal area
local SteerRate  = 90   -- deg/s
local AnchorPull = 4    -- 1/s, how fast a leg's foot gets pulled back to where it touched down
local Settle     = 0.5  -- share of a slide the tyre takes out each tick, split between the wheels on the ground

-- Tyres on the ground under them: grip and rolling drag. Anything else counts as a hard surface
local Grounds = {
	[MAT_GRASS]    = { Grip = 0.55, Roll = 0.06 },
	[MAT_DIRT]     = { Grip = 0.6, Roll = 0.05 },
	[MAT_SAND]     = { Grip = 0.45, Roll = 0.15 },
	[MAT_SNOW]     = { Grip = 0.3, Roll = 0.08 },
	[MAT_SLOSH]    = { Grip = 0.4, Roll = 0.1 },
	[MAT_FOLIAGE]  = { Grip = 0.5, Roll = 0.07 },
}
local Hard = { Grip = 0.8, Roll = 0.015 }

local GroundRay = { mask = MASK_SOLID }

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.gear_strut)
end

function ENT:ACF_PostUpdateEntityData()
	local Specs = ACF.LandingGearSpecs(self:ACF_GetUserVar("WheelDiameter"), self:ACF_GetUserVar("StrutLength"), self:ACF_GetUserVar("Stroke"), self:ACF_GetUserVar("Kind"), self:ACF_GetUserVar("Reach"))
	local IsLeg = Specs.IsLeg

	self.Specs = Specs

	local Design  = self:ACF_GetUserVar("Design")
	local Look    = ACF.AircraftDesigns[Design] or ACF.AircraftDesigns.US
	local Retract = self:ACF_GetUserVar("Retract")
	local Steered = not IsLeg and self:ACF_GetUserVar("Steerable")
	local Taxi    = not IsLeg and self:ACF_GetUserVar("TaxiDrive")
	local Twin    = Specs.Radius >= 20 -- airliner size, two wheels on one axle

	ACF.DressAircraftPart(self, IsLeg and ACF.AircraftModels.rocket_leg_mount or ACF.AircraftModels.gear_strut, Design, {
		pivot    = Retract == "Fixed" and 2 or (Retract == "Left" or Retract == "Right") and 1 or 0,
		steering = Steered and 1 or 0,
	})

	self:SetNW2Float("ACF_GearLeg", Specs.Leg)
	self:SetNW2Int("ACF_GearLegType", Twin and 3 or Steered and Look.SteeredLeg or Look.Leg)
	self:SetNW2Int("ACF_GearTyres", Twin and 2 or Look.Tyres)
	self:SetNW2Bool("ACF_GearDriven", Taxi)
	self:SetSize(Specs.Size)
	ACF.Contraption.SetMass(self, Specs.HousingMass)

	self.Fixed     = Retract == "Fixed"
	self.Steerable = Steered
	self.MaxSteer  = self:ACF_GetUserVar("MaxSteer")
	self.TaxiDrive = Taxi
	self.Brake     = self.Brake or 0
	self.Steer     = self.Steer or 0
	self.Drive     = self.Drive or 0

	self:SetNW2Float("ACF_GearRate", 1 / self:ACF_GetUserVar("RetractTime"))
	self:SetNW2String("ACF_GearSwing", IsLeg and "Fold" or Retract)
	self:SetNW2Float("ACF_GearReach", Specs.Reach or 0)
	self:SetNW2Float("ACF_GearLength", Specs.Length)
	self:SetNW2Float("ACF_GearDiameter", Specs.Radius * 2)
	self:SetNW2Float("ACF_GearWidth", Specs.Width)
	self:SetNW2Float("ACF_GearPiston", Specs.Length - Specs.Housing + Specs.Stroke * 0.5)

	-- A gear that's just been made starts where the menu says, with no wait
	if self.Down == nil then
		self.Down = self.Fixed or not self:ACF_GetUserVar("StartRetracted")
		self:SetNW2Float("ACF_GearTarget", self.Down and 1 or 0)
		self.ACF_Extend = self.Down and 1 or 0
	end

	-- Changed settings mean a new wheel
	self:RemoveWheel()
	self.Planted = nil
end

--- Lowers or raises the gear
function ENT:SetDeploy(Down)
	if self.Fixed then Down = true end
	if Down == self.Down then return end

	self.Down = Down
	self:SetNW2Float("ACF_GearTarget", Down and 1 or 0)

	-- Nothing to hold on to while it moves
	if not Down then self:RemoveWheel() end
end

ACF.AddInputAction("acf_landing_gear", "Deploy", function(Entity, Value)
	Entity:SetDeploy(Value ~= 0)
end)

ACF.AddInputAction("acf_landing_gear", "Brake", function(Entity, Value)
	Entity.Brake = Clamp(Value, 0, 1)
end)

ACF.AddInputAction("acf_landing_gear", "Steer", function(Entity, Value)
	Entity.Steer = Clamp(Value, -1, 1)
end)

ACF.AddInputAction("acf_landing_gear", "Drive", function(Entity, Value)
	Entity.Drive = Clamp(Value, -1, 1)
end)

-- The baseplate at the top of the parent chain, what the wheel holds up
local function FindRoot(Ent)
	local Parent = Ent:GetParent()
	if not IsValid(Parent) then return end

	while IsValid(Parent:GetParent()) do Parent = Parent:GetParent() end

	if Parent:GetClass() == "acf_baseplate" then return Parent end
end

--- Puts the wheel on the airframe. Only once it's all the way down
--- One body: a frictionless sphere sliding along the leg, between all the way out and all the way in. Its grip is worked out in ACF_FlightTick
function ENT:BuildWheel()
	local Root = FindRoot(self)
	if not IsValid(Root) or not IsValid(Root:GetPhysicsObject()) then return false end

	-- An aircraft that's just been made doesn't know its mass yet, the wheel needs its share of it
	local State = Flight.GetState(Root)
	local MP    = State and State.MassProperties
	if State and not MP then return false end

	local Specs = self.Specs
	local Hub   = self:LocalToWorld(Specs.Hub)
	local Wheel = ents.Create("acf_landing_gear_part")
	if not IsValid(Wheel) then return false end

	Wheel.Gear, Wheel.Kind, Wheel.Size = self, "Wheel", Specs.Radius
	Wheel:SetPos(Hub)
	Wheel:SetAngles(self:GetAngles())
	Wheel:Spawn()
	Wheel:Activate()

	Wheel:SetNW2Entity("ACF_Gear", self)
	Wheel:SetNW2Float("ACF_GearDiameter", Specs.Radius * 2)
	Wheel:SetNW2Float("ACF_GearWidth", Specs.Width)
	Wheel:SetNW2Float("ACF_GearLeg", Specs.Leg)
	Wheel:SetNW2Float("ACF_GearPiston", Specs.Length - Specs.Housing + Specs.Stroke * 0.5)
	Wheel:SetBodygroup(1, self:GetNW2Int("ACF_GearTyres", 0))
	Wheel:SetColor(self:GetColor())

	local Owner = self:CPPIGetOwner()
	if IsValid(Owner) and Wheel.CPPISetOwner then Wheel:CPPISetOwner(Owner) end

	self.Wheel, self.Root = Wheel, Root
	self.MassRatio = nil
	self:ScaleWheel(MP and MP.Phys.Mass / MP.Real.Mass or 1)

	-- Already moving and turning with the aircraft, or it'd be an anchor in the air
	local RootPhys, WheelPhys = Root:GetPhysicsObject(), Wheel:GetPhysicsObject()

	WheelPhys:SetVelocity(RootPhys:GetVelocityAtPoint(Hub))
	WheelPhys:SetAngleVelocity(WheelPhys:WorldToLocalVector(RootPhys:LocalToWorldVector(RootPhys:GetAngleVelocity())))

	-- A slider that only goes between two points, constraint.Slider has no ends
	local Slider = ents.Create("phys_slideconstraint")
	if not IsValid(Slider) then self:RemoveWheel() return false end

	Slider:SetPos(Hub + self:GetUp() * Specs.Stroke)
	Slider:SetKeyValue("slideaxis", tostring(Hub))
	Slider:SetKeyValue("spawnflags", 2) -- limit the ends
	Slider:SetPhysConstraintObjects(RootPhys, WheelPhys)
	Slider:Spawn()
	Slider:Activate()

	Wheel:DeleteOnRemove(Slider)
	constraint.NoCollide(Root, Wheel, 0, 0)

	self:DeleteOnRemove(Wheel)
	self:SetNW2Bool("ACF_GearBuilt", true)

	-- The weight is shared between more wheels now
	self.NextShare, self.Strain = 0, 0
	self.Track = nil

	for Gear in pairs(State and State.LandingGears or {}) do
		if IsValid(Gear) then Gear.NextShare = 0 end
	end

	return true
end

--- Physics only carries the physical share of the aircraft, the wheel gets the same share of its real mass
function ENT:ScaleWheel(Ratio)
	if self.MassRatio and abs(Ratio - self.MassRatio) < self.MassRatio * 0.02 then return end

	local Phys = IsValid(self.Wheel) and self.Wheel:GetPhysicsObject()
	if not IsValid(Phys) then return end

	self.MassRatio = Ratio
	Phys:SetMass(max(self.Specs.WheelMass * Ratio, 0.1))
end

function ENT:RemoveWheel()
	local Wheel = self.Wheel
	if not Wheel then return end

	self.Wheel = nil
	self:SetNW2Bool("ACF_GearBuilt", false)

	if IsValid(Wheel) then Wheel:Remove() end

	self.Load, self.Compression = 0, 0
end

-- Shot off, or removed by something else: the gear has to be made whole again
-- Removal only lands at the end of the frame, so an old wheel can report in after the new one is made. That one doesn't count
function ENT:OnPartRemoved(Part)
	if Part ~= self.Wheel then return end

	timer.Simple(0, function()
		if IsValid(self) and self.Wheel == Part then self:RemoveWheel() end
	end)
end

function ENT:Think()
	local Extend = self:GetExtend()

	if self.Specs and self.Specs.IsLeg then
		self.Planted = self.Down and Extend >= 1 and not self.Collapsed and not ACF.IsDestroyed(self)

		-- How far the ground pushes it in, for drawing
		local Push = math.Round((self.Compression or 0) * self.Specs.Stroke, 1)

		if Push ~= self.SentPush then
			self.SentPush = Push
			self:SetNW2Float("ACF_GearPush", Push)
		end
	elseif self.Down and Extend >= 1 and not self.Collapsed and not ACF.IsDestroyed(self) then
		-- Make the wheel once it locks down, again if the aircraft it's on changed
		local Root = FindRoot(self)

		if not IsValid(self.Wheel) or Root ~= self.Root then
			self:RemoveWheel()
			if IsValid(Root) then self:BuildWheel() end
		end
	elseif self.Wheel then
		self:RemoveWheel()
	end

	if (self.NextOutput or 0) < CurTime() then
		self.NextOutput = CurTime() + 0.15

		WireLib.TriggerOutput(self, "Deployed", math.Round(Extend, 2))
		WireLib.TriggerOutput(self, "Weight On Wheels", (self.Load or 0) > (self.StaticLoad or 0) * 0.05 and 1 or 0)
		WireLib.TriggerOutput(self, "Load", math.Round(self.Load or 0))
		WireLib.TriggerOutput(self, "Compression", math.Round((self.Compression or 0) * 100))

		self:UpdateOverlay()
	end

	self:NextThink(CurTime() + 0.1)

	return true
end

-- How much of the aircraft's weight each gear holds up standing still, every gear that's down shares it
-- Fewest kilos per gear that balance the weight about the centre of mass, front to back and side to side
local function ShareLoads(State)
	local Gears = State.LandingGears
	if not Gears then return end

	local MP = State.MassProperties
	local Real = MP.Real
	local COM  = State.Base:LocalToWorld(Real.COM)
	local List = {}
	local Front, Side -- across the legs, a rocket stands on the end of its baseplate

	for Gear in pairs(Gears) do
		if IsValid(Gear) and Gear.Specs and (Gear.Planted or IsValid(Gear.Wheel)) then
			if not Front then Front, Side = Gear:GetForward(), Gear:GetRight() end

			local P = (Gear:LocalToWorld(Gear.Specs.Top) - COM) * InchToMeter

			List[#List + 1] = { Gear = Gear, X = P:Dot(Front), Y = P:Dot(Side) }
		else
			Gears[Gear] = nil
		end
	end

	local N = #List
	if N == 0 then return end

	local Weight = Real.Mass * Gravity

	-- A A^T, 3 by 3, for sum = W, moments zero. A little on the diagonal keeps one or two gears solvable
	local S1, Sx, Sy, Sxx, Sxy, Syy = N, 0, 0, 0, 0, 0

	for _, G in ipairs(List) do
		Sx, Sy = Sx + G.X, Sy + G.Y
		Sxx, Sxy, Syy = Sxx + G.X * G.X, Sxy + G.X * G.Y, Syy + G.Y * G.Y
	end

	Sxx, Syy = Sxx + 1e-4, Syy + 1e-4

	-- Solve [S1 Sx Sy; Sx Sxx Sxy; Sy Sxy Syy] l = [W 0 0]
	local Det = S1 * (Sxx * Syy - Sxy * Sxy) - Sx * (Sx * Syy - Sxy * Sy) + Sy * (Sx * Sxy - Sxx * Sy)
	if abs(Det) < 1e-9 then Det = 1e-9 end

	local L1 = Weight * (Sxx * Syy - Sxy * Sxy) / Det
	local L2 = Weight * -(Sx * Syy - Sy * Sxy) / Det
	local L3 = Weight * (Sx * Sxy - Sy * Sxx) / Det

	for _, G in ipairs(List) do
		G.Gear.StaticLoad = max(L1 + L2 * G.X + L3 * G.Y, Weight * 0.05 / N)
	end
end

-- How heavy the aircraft feels pushed at a point along a direction: 1 / m = 1 / M + (r x n) I^-1 (r x n), real body, kg
local function BodyMassAt(State, Pos, Dir)
	local Real = State.MassProperties.Real
	local Inv  = Real.Inv
	local Base = State.Base

	local P = Base:WorldToLocal(Pos) * InchToMeter
	local N = Base:WorldToLocal(Pos + Dir) - Base:WorldToLocal(Pos)

	local Rx, Ry, Rz = P.x - Real.Cx, P.y - Real.Cy, P.z - Real.Cz
	local Cx, Cy, Cz = Ry * N.z - Rz * N.y, Rz * N.x - Rx * N.z, Rx * N.y - Ry * N.x

	local Ix = Inv.XX * Cx + Inv.XY * Cy + Inv.XZ * Cz
	local Iy = Inv.XY * Cx + Inv.YY * Cy + Inv.YZ * Cz
	local Iz = Inv.XZ * Cx + Inv.YZ * Cy + Inv.ZZ * Cz

	return 1 / (1 / Real.Mass + Cx * Ix + Cy * Iy + Cz * Iz)
end

-- What's under the wheel, and how far off it the wheel is, inches. False with nothing under it, nil when it can't tell
local function ReadGround(SelfTbl, Wheel, Pos, Up, Radius)
	GroundRay.start  = Pos
	GroundRay.endpos = Pos - Up * (Radius + GroundReach)
	GroundRay.filter = { Wheel, SelfTbl.Root }

	local Trace = util.TraceLine(GroundRay)

	SelfTbl.Ground = Trace.Hit and Grounds[Trace.MatType] or Hard

	if not Trace.Hit then return false end
	if Trace.StartSolid then return end

	-- On a slope the tyre touches off to the side
	local Slope = Trace.HitNormal:Dot(Up)
	if Slope < 0.5 then return end

	return (Pos - Trace.HitPos):Dot(Up) - Radius / Slope
end

--- Force of the strut X m in and going in at V m/s, N. Then what it's rated for and what it holds up standing still
--- Mu is the mass one push may stop, Body how heavy the aircraft feels at the top
local function StrutForce(SelfTbl, Specs, X, V, Body, Mu, K, Dt)
	local Stroke = Specs.Stroke * InchToMeter

	-- Gas spring sized so the aircraft's weight sits it at StaticAt of the stroke
	local Rated  = Specs.Rated * Gravity
	local Static = SelfTbl.StaticLoad or Rated * 0.3
	local L0     = Column * Stroke
	local Rest   = StaticAt * Stroke
	local F0     = Static / ((L0 / (L0 - Rest)) ^ Polytropic - 1)
	local XC     = Clamp(X, 0, Stroke) -- past the stroke it's all on the stop
	local Gas    = F0 * ((L0 / (L0 - XC)) ^ Polytropic - 1)
	local Stiff  = F0 * Polytropic * L0 ^ Polytropic / (L0 - XC) ^ (Polytropic + 1)

	local C = 2 * Damping * sqrt(Stiff * Static / Gravity) + Orifice * Static / 9 * abs(V)
	if V < 0 then C = C * Rebound end

	-- The damper is held back so one push can't do more than stop what it pushes on
	local Force = Gas + C * V / (1 + C * K * Dt / Mu)

	-- The rubber at the end of the stroke, the slider's own end gives way under a whole aircraft
	-- Pushes back what went past and stops what's still coming
	local Past = min(X, Stroke * StopEnd) - Stroke * StopAt

	if Past > 0 then
		Force = Force + Body * (Past / (StopTicks * Dt) + max(V, 0) * StopSoak) / (K * Dt) * Settle
	end

	return Force, Rated, Static
end

-- Loaded too far past what it's rated for it starts to bend. Not while someone holds the aircraft with the physgun, nothing pushes back then
local function Strain(self, SelfTbl, State, Force, Rated, Dt)
	local Held = State.Contraption and State.Contraption.IsPickedUp

	SelfTbl.Strain = (SelfTbl.Strain or 0) + (Force - (SelfTbl.Strain or 0)) * min(Dt / BreakTime, 1)

	if SelfTbl.Strain > Rated * BreakLoad and not Held then self:Overload(SelfTbl.Strain / Rated, Dt) end
end

-- The tyre. The sphere touching the ground has no friction, the grip is worked out here along the way the wheel points
local function Grip(self, SelfTbl, State, Force, Static, Up, Contact, K, Dt)
	local Ground  = SelfTbl.Ground or Hard
	local Turn    = math.rad(-(SelfTbl.SteerAngle or 0))
	local Forward = self:GetForward() * math.cos(Turn) - self:GetRight() * math.sin(Turn)
	local Side    = Up:Cross(Forward)
	Forward = Side:Cross(Up)
	local Vel     = State.Phys:GetVelocityAtPoint(Contact) * InchToMeter
	local VF, VS  = Vel:Dot(Forward), Vel:Dot(Side)

	-- Effective masses at the tyre along its two ways, refreshed with the shares
	if not SelfTbl.MassForward or SelfTbl.NextShare ~= SelfTbl.MassAt then
		SelfTbl.MassAt = SelfTbl.NextShare
		SelfTbl.MassForward = BodyMassAt(State, Contact, Forward)
		SelfTbl.MassSide    = BodyMassAt(State, Contact, Side)
	end

	-- A foot stays planted where it came down
	local Brake = SelfTbl.Brake or 0

	if SelfTbl.Planted then
		local Slip = (Contact - (SelfTbl.Anchor or Contact)) * InchToMeter

		SelfTbl.Anchor = SelfTbl.Anchor or Contact
		VF, VS = VF + Slip:Dot(Forward) * AnchorPull, VS + Slip:Dot(Side) * AnchorPull
		Brake  = 1
	end

	-- Never more than takes this much of the slide out in a tick, or it'd push back and forth
	local OnGround = max(State.GearsDown or 1, 1)
	local StopF = SelfTbl.MassForward * abs(VF) / (K * Dt) * Settle / OnGround
	local StopS = SelfTbl.MassSide * abs(VS) / (K * Dt) * Settle / OnGround
	local Grip  = Ground.Grip * Force

	local FS = -(VS > 0 and 1 or -1) * min(StopS, Grip)
	local FF = -(VF > 0 and 1 or -1) * min(StopF, Ground.Roll * Force + Grip * Brake)

	if SelfTbl.TaxiDrive and (SelfTbl.Drive or 0) ~= 0 then
		FF = FF + SelfTbl.Drive * TaxiPush * Static * Clamp(1 - abs(VF) / TaxiSpeed, 0, 1)
	end

	-- Both together can't be more than the tyre grips
	local Total = sqrt(FF * FF + FS * FS)

	if Total > Grip then
		FF, FS = FF * Grip / Total, FS * Grip / Total
		SelfTbl.Anchor = nil -- sliding
	end

	local Fx = Forward.x * FF + Side.x * FS
	local Fy = Forward.y * FF + Side.y * FS
	local Fz = Forward.z * FF + Side.z * FS

	Flight.AddGroundForceRaw(State.Base, Fx, Fy, Fz, Contact.x, Contact.y, Contact.z)

	State.GearsCounted = (State.GearsCounted or 0) + 1
	SelfTbl.Rolling = VF
end

--- A rocket's leg has no wheel to roll, so it feels for the ground with a trace and pushes on the airframe right there
function ENT:LegTick(State, SelfTbl, Specs, K, Dt)
	if not SelfTbl.Planted then
		State.LandingGears[self] = nil
		SelfTbl.Load, SelfTbl.Compression, SelfTbl.Strain, SelfTbl.Anchor = 0, 0, 0, nil
		return
	end

	State.LandingGears[self] = true

	local Up  = self:GetUp()
	local Top = self:LocalToWorld(Specs.Top)

	if (SelfTbl.NextShare or 0) < CurTime() then
		SelfTbl.NextShare = CurTime() + 1
		ShareLoads(State)
		SelfTbl.BodyMass = BodyMassAt(State, Top, Up)
	end

	local Con = State.Contraption
	local Own = Con and Con.ents or {}

	GroundRay.start  = Top
	GroundRay.endpos = Top - Up * (Specs.Length + Specs.Radius)
	GroundRay.filter = function(Ent) return not Own[Ent] and not Ent:IsPlayer() end

	local Trace = util.TraceLine(GroundRay)

	if not Trace.Hit or Trace.StartSolid then
		SelfTbl.Load, SelfTbl.Compression, SelfTbl.Strain, SelfTbl.Anchor = 0, 0, 0, nil
		return
	end

	SelfTbl.Ground = Grounds[Trace.MatType] or Hard

	local Normal  = Trace.HitNormal
	local Contact = Trace.HitPos
	local Body    = SelfTbl.BodyMass or State.MassProperties.Real.Mass
	local X = Specs.Length * InchToMeter * (1 - Trace.Fraction) * (1 + Specs.Radius / Specs.Length)
	local V = -State.Phys:GetVelocityAtPoint(Contact):Dot(Normal) * InchToMeter

	local Force, Rated, Static = StrutForce(SelfTbl, Specs, X, V, Body, Body, K, Dt)

	Force = max(Force, 0)
	SelfTbl.Load, SelfTbl.Compression = Force, Clamp(X / (Specs.Stroke * InchToMeter), 0, 1)

	if Force <= 0 then return end

	Flight.AddGroundForceRaw(State.Base, Normal.x * Force, Normal.y * Force, Normal.z * Force, Contact.x, Contact.y, Contact.z)

	Strain(self, SelfTbl, State, Force, Rated, Dt)
	Grip(self, SelfTbl, State, Force, Static, Normal, Contact, K, Dt)
end

--- Called by the flight core every tick. The strut's spring and damper, then what the tyre does on the ground, and the drag
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Specs   = SelfTbl.Specs
	local Extend  = self:GetExtend()
	local Base    = State.Base
	local MP      = State.MassProperties
	local Dt      = engine.TickInterval()
	local K       = Flight.GetGravityScale()

	State.LandingGears = State.LandingGears or {}

	-- How many wheels were on the ground last tick, they share taking a slide out
	local Tick = engine.TickCount()

	if State.GearsTick ~= Tick then
		State.GearsTick, State.GearsDown, State.GearsCounted = Tick, State.GearsCounted or 0, 0
	end

	-- Steering moves at its own pace whether it's down or not, the client draws the wheel turned
	if SelfTbl.Steerable then
		local Want = SelfTbl.Steer * SelfTbl.MaxSteer
		local Cur  = SelfTbl.SteerAngle or 0
		local Step = SteerRate * Dt

		Cur = Cur + Clamp(Want - Cur, -Step, Step)

		if Cur ~= SelfTbl.SteerAngle then
			SelfTbl.SteerAngle = Cur
			self:SetNW2Float("ACF_GearSteer", Cur)
		end
	end

	-- Drag from the wheel and the leg hanging out, whatever state they're in
	if Extend > 0 then
		local Pos = self:LocalToWorld(Specs.DragAt)
		local V = State.Phys:GetVelocityAtPoint(Pos) * InchToMeter
		local Speed = V:Length()

		if Speed > 1 then
			local Area = Specs.Area * InchToMeter * InchToMeter
			local Drag = 0.5 * (State.AirDensity or Flight.AirDensity) * Speed * GearDrag * Area * Extend

			Flight.AddForceRaw(Base, -V.x * Drag, -V.y * Drag, -V.z * Drag, Pos.x, Pos.y, Pos.z)
		end
	end

	if Specs.IsLeg then return self:LegTick(State, SelfTbl, Specs, K, Dt) end

	local Wheel = SelfTbl.Wheel

	if not IsValid(Wheel) or SelfTbl.Root ~= Base then
		State.LandingGears[self] = nil
		SelfTbl.Load, SelfTbl.Compression = 0, 0
		return
	end

	State.LandingGears[self] = true

	local Ratio = MP.Phys.Mass / MP.Real.Mass
	local Up    = self:GetUp()
	local Top   = self:LocalToWorld(Specs.Top)

	if (SelfTbl.NextShare or 0) < CurTime() then
		SelfTbl.NextShare = CurTime() + 1
		ShareLoads(State)
		self:ScaleWheel(Ratio)
		SelfTbl.BodyMass = BodyMassAt(State, Top, Up)
	end

	local WheelPhys, BasePhys = Wheel:GetPhysicsObject(), State.Phys
	local Pos = Wheel:GetPos()

	-- How far in, m, and how fast it's going in, m/s
	local Stroke = Specs.Stroke * InchToMeter
	local X = (Specs.Length - (Top - Pos):Dot(Up)) * InchToMeter
	local V = (WheelPhys:GetVelocity() - BasePhys:GetVelocityAtPoint(Top)):Dot(Up) * InchToMeter
	local Out, OutV = X, V -- the wheel's own

	-- Seams in flat ground kick the wheel up, harder the faster it rolls. The strut goes by the ground under it instead
	local Gap = ReadGround(SelfTbl, Wheel, Pos, Up, Specs.Radius)
	if Gap then X = X - Gap * InchToMeter end

	-- Bumps are gone in a tick or two at speed, so the damper goes by how far the strut moved over a few
	local Track = SelfTbl.Track

	if not Track then
		Track = { At = 0 }
		for I = 1, TrackTicks do Track[I] = X - V * Dt * (TrackTicks + 1 - I) end
		SelfTbl.Track = Track
	end

	local Slot = Track.At % TrackTicks + 1

	V = (X - Track[Slot]) / (TrackTicks * Dt)
	Track[Slot], Track.At = X, Slot

	-- What the damper pushes on: the wheel hanging free on one end, and on the other the aircraft as it feels at the top of the leg,
	-- which turning makes much lighter than its whole mass. On the ground the tyre's held there, so then it's only the aircraft
	local Body = SelfTbl.BodyMass or MP.Real.Mass
	local Mu   = (SelfTbl.Load or 0) > 0 and Body or Body * Specs.WheelMass / (Body + Specs.WheelMass)
	local Force, Rated, Static = StrutForce(SelfTbl, Specs, X, V, Body, Mu, K, Dt)

	-- Hanging out past full length: the slider's end gives a little under the wheel, the top out stop pulls it back in
	if Out < 0 then
		local Mass = WheelPhys:GetMass()
		local Pull = Mass * (-Out / (3 * Dt) - OutV) / Dt * 0.5

		if Pull > 0 then
			WheelPhys:ApplyForceCenter(Up * (Pull * Dt / InchToMeter))
			Flight.AddGroundForceRaw(Base, -Up.x * Pull / (K * Ratio), -Up.y * Pull / (K * Ratio), -Up.z * Pull / (K * Ratio), Top.x, Top.y, Top.z)
		end
	end

	if X <= 0 then Force = 0 end -- all the way out, nothing touching it
	Force = max(Force, 0)

	if Force <= 0 then SelfTbl.Strain = 0 end

	-- In the air it only pushes its wheel back out
	if Gap == false then
		if Force > 0 then WheelPhys:ApplyForceCenter(Up * (-Force * K * Ratio * Dt / InchToMeter)) end

		SelfTbl.Load, SelfTbl.Compression, SelfTbl.Strain = 0, 0, 0
		return
	end

	SelfTbl.Load, SelfTbl.Compression = Force, Clamp(X / Stroke, 0, 1)

	if Force <= 0 then return end

	-- The airframe through the flight core, the real body takes it. The wheel gets the physical share straight
	Flight.AddGroundForceRaw(Base, Up.x * Force, Up.y * Force, Up.z * Force, Top.x, Top.y, Top.z)
	WheelPhys:ApplyForceCenter(Up * (-Force * K * Ratio * Dt / InchToMeter))

	Strain(self, SelfTbl, State, Force, Rated, Dt)
	Grip(self, SelfTbl, State, Force, Static, Up, Pos - Up * Specs.Radius, K, Dt)
end

--- Too hard a landing: bends the gear in proportion to how far over it went, and for how long
function ENT:Overload(Times, Dt)
	local Health = self.ACF and self.ACF.Health
	if not Health then return end

	local Loss = self.ACF.MaxHealth * BreakRate * (Times - BreakLoad) * Dt

	self.ACF.Health = max(Health - Loss, 0)

	if self.ACF.Health <= 0 then self:Collapse() end
end

--- Broken: the wheel comes off and the leg can't hold anything until it's repaired
function ENT:Collapse()
	self.Collapsed, self.Planted = true, nil
	self:RemoveWheel()
	self:EmitSound("physics/metal/metal_box_break" .. math.random(1, 2) .. ".wav", 90)
end

function ENT:ACF_PostDamage()
	if ACF.IsDestroyed(self) then self:Collapse() end
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	self:RemoveWheel()
end

function ENT:GetCost()
	return 1 + (self.Specs and self.Specs.Rated or 0) / 1000 * 0.4
end

function ENT:ACF_UpdateOverlayState(State)
	local Specs = self.Specs or {}

	State:AddKeyValue("State", self.Collapsed and "Collapsed" or (self.Wheel or self.Planted) and "Down and locked" or self.Down and "Lowering" or "Raised")
	State:AddNumber("Rated", math.Round((Specs.Rated or 0) / 1000, 2), " t")
	State:AddNumber("Load", math.Round((self.Load or 0) / Gravity / 1000, 2), " t")
	State:AddNumber("Compression", math.Round((self.Compression or 0) * 100), "%")

	if self.StaticLoad and Specs.Rated and self.StaticLoad / Gravity > Specs.Rated then State:AddWarning("Carries more than it's rated for") end
	if not FindRoot(self) then State:AddWarning("Parent it to an ACF baseplate") end
end
