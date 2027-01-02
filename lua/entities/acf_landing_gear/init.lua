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

local MinSlope = 0.5 -- cosine between the leg and the ground's normal, anything steeper is a wall to it
local Spokes   = { 0, 0.7, -0.7 } -- where along the tyre it feels for the ground, in radii. The front one climbs a step before the middle gets there

local BreakLoad  = 4    -- times what it's rated for
local BreakTime  = 0.1  -- seconds the load is averaged over, a stone under the tyre isn't a crash
local BreakRate  = 3    -- of its health per second, for each time its rating over that

local TaxiSpeed  = 15   -- m/s, the taxi drive gives out past this
local TaxiPush   = 0.15 -- of the weight on the wheel
local GearDrag   = 1.0  -- Cd of the wheel and leg, on their frontal area
local SteerRate  = 90   -- deg/s
local CenterLine = 2    -- inches, a wheel closer to the middle than this has no outside to lean to
local AnchorPull = 4    -- 1/s, how fast a foot or a braked wheel gets pulled back to where it stopped
local Settle     = 0.5  -- share of a slide the tyre takes out each tick, split between the wheels on the ground

-- Brakes only have so much room in a wheel, a heavy aircraft has more to stop with them for its weight on the wheels
local BrakeHold  = 0.55 -- of the weight on the wheel, for an aircraft of BrakeMass
local BrakeMass  = 2000 -- kg
local BrakeFade  = 0.25 -- power it drops with as the aircraft gets heavier
local BrakeSlow  = 3    -- m/s, under this they grab harder, and hold all the tyre grips standing still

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

	ACF.DressAircraftPart(self)

	self:SetNW2Float("ACF_GearLeg", Specs.Leg)
	self:SetNW2Int("ACF_GearLegType", Twin and 3 or Steered and Look.SteeredLeg or Look.Leg)
	self:SetNW2Int("ACF_GearTyres", Twin and 2 or Look.Tyres)
	self:SetNW2Bool("ACF_GearDriven", Taxi)
	-- The wheel's a part of the airframe that weighs nothing itself, so the gear weighs the same up or down
	ACF.Contraption.SetMass(self, IsLeg and Specs.HousingMass or Specs.Mass)

	self.Fixed     = Retract == "Fixed"
	self.Steerable = Steered
	self.MaxSteer  = self:ACF_GetUserVar("MaxSteer")
	self.TaxiDrive = Taxi
	self.Brake     = self.Brake or 0
	self.Steer     = self.Steer or 0
	self.Drive     = self.Drive or 0

	self:SetNW2Float("ACF_GearRate", 1 / self:ACF_GetUserVar("RetractTime"))
	self:SetNW2String("ACF_GearSwing", IsLeg and "Fold" or Retract)
	self:SetNW2Float("ACF_GearSwingAngle", self:ACF_GetUserVar("RetractAngle") or 90)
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

--- Puts the wheel on the gear. Only once it's all the way down
--- It's there to be seen and shot at, parented like any other part. A loose body on a slider blew up vphysics: light enough
--- to carry its share of the aircraft it got launched, and heavy enough not to be it still did when the aircraft was moved.
--- What holds the aircraft up is worked out in GroundTick
function ENT:BuildWheel()
	local Root = FindRoot(self)
	if not IsValid(Root) then return false end

	local Specs = self.Specs
	local Wheel = ents.Create("acf_landing_gear_part")
	if not IsValid(Wheel) then return false end

	Wheel.Gear, Wheel.Kind, Wheel.Size = self, "Wheel", Specs.Radius
	Wheel:SetPos(self:LocalToWorld(Specs.Hub))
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

	Wheel:SetParent(self)

	self.Wheel, self.Root = Wheel, Root
	self:DeleteOnRemove(Wheel)
	self:SetNW2Bool("ACF_GearBuilt", true)

	self.Strain, self.WheelPush = 0, 0

	return true
end

function ENT:RemoveWheel()
	local Wheel = self.Wheel
	if not Wheel then return end

	self.Wheel = nil
	self:SetNW2Bool("ACF_GearBuilt", false)

	if IsValid(Wheel) then Wheel:Remove() end

	self.Load, self.Compression = 0, 0
end

-- Which way the camber leans this wheel, degrees to the gear's own right. Positive camber leans the top of it away from the middle of the
-- aircraft, so it depends on the side it's on and which way round the gear was put there. Only for looks, the tyre grips the same
local function UpdateCamber(self, Root)
	local Side = IsValid(Root) and not self.Specs.IsLeg and Root:WorldToLocal(self:GetPos()).y or 0
	local Lean, Splay = 0, 0

	if abs(Side) > CenterLine then
		local Out = Root:GetRight() * (Side < 0 and 1 or -1)

		Lean = (self:ACF_GetUserVar("Camber") or 0) * (self:GetRight():Dot(Out) < 0 and -1 or 1)

		-- Which way is up for the aircraft, seen from the leg. One that's splayed out needs as much camber for its wheel to stand upright
		local Up = Root:GetUp()

		Splay = math.Round(math.deg(math.atan2(Up:Dot(self:GetRight()), Up:Dot(self:GetUp()))), 1)
	end

	if Lean == self.Lean and Splay == self.Splay then return end

	self.Lean, self.Splay = Lean, Splay
	self:SetNW2Float("ACF_GearLean", Lean)
	self:SetNW2Float("ACF_GearSplay", Splay)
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

	if self.Specs then UpdateCamber(self, FindRoot(self)) end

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

	State.BrakeHold = BrakeHold * (BrakeMass / max(Real.Mass, 1)) ^ BrakeFade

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

-- The ground under a tyre or a foot: how far it pushes the strut in, m, then where and which way. Nil with nothing there
-- A wheel feels along its tyre and goes by whatever pushes it in the furthest. Nothing on the aircraft itself counts as ground
local function ReadGround(self, SelfTbl, State, Specs, Up)
	local Con    = State.Contraption
	local Own    = Con and Con.ents or {}
	local Base   = State.Base
	local Top    = self:LocalToWorld(Specs.Top)
	local Radius = Specs.Radius
	local Turn   = math.rad(-(SelfTbl.SteerAngle or 0))
	local Along  = self:GetForward() * math.cos(Turn) - self:GetRight() * math.sin(Turn)
	local Most, Contact, Normal, Material = 0

	GroundRay.filter = function(Ent) return Ent ~= Base and not Own[Ent] and not Ent:IsPlayer() end

	for I = 1, Specs.IsLeg and 1 or #Spokes do
		local Spoke = Spokes[I]
		local Reach = Specs.Length + Radius * sqrt(1 - Spoke * Spoke)
		local Start = Top + Along * (Spoke * Radius)

		GroundRay.start  = Start
		GroundRay.endpos = Start - Up * Reach

		local Trace = util.TraceLine(GroundRay)

		if Trace.Hit and not Trace.StartSolid and Trace.HitNormal:Dot(Up) >= MinSlope then
			local Push = Reach * (1 - Trace.Fraction)

			if Push > Most then
				Most, Contact, Normal, Material = Push, Trace.HitPos, Trace.HitNormal, Trace.MatType
			end
		end
	end

	if not Contact then return end

	SelfTbl.Ground = Grounds[Material] or Hard

	return Most * InchToMeter, Contact, Normal
end

--- Force of the strut X m in and going in at V m/s, N. Then what it's rated for and what it holds up standing still
--- Body is how heavy the aircraft feels along the strut, the most one push may stop
local function StrutForce(SelfTbl, Specs, X, V, Body, K, Dt)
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
	local Force = Gas + C * V / (1 + C * K * Dt / Body)

	-- The rubber at the end of the stroke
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

-- The tyre's grip and rolling drag, along the way the wheel points
local function Grip(self, SelfTbl, State, Force, Static, Up, Contact, Foot, K, Dt)
	local Ground  = SelfTbl.Ground or Hard
	local Turn    = math.rad(-(SelfTbl.SteerAngle or 0))
	local Forward = self:GetForward() * math.cos(Turn) - self:GetRight() * math.sin(Turn)
	local Side    = Up:Cross(Forward)
	Forward = Side:Cross(Up)
	local Vel     = State.Phys:GetVelocityAtPoint(Contact) * InchToMeter
	local VF, VS  = Vel:Dot(Forward), Vel:Dot(Side)

	-- Effective masses at the tyre along its two ways, refreshed with the shares
	if not SelfTbl.MassForward or State.NextShare ~= SelfTbl.MassAt then
		SelfTbl.MassAt = State.NextShare
		SelfTbl.MassForward = BodyMassAt(State, Contact, Forward)
		SelfTbl.MassSide    = BodyMassAt(State, Contact, Side)
	end

	-- A foot stays planted where it came down, a braked wheel where it stopped. Taking out speed alone lets it creep down a slope
	local Brake = SelfTbl.Planted and 1 or SelfTbl.Brake or 0

	if Brake > 0 then
		local Slip = (Foot - (SelfTbl.Anchor or Foot)) * InchToMeter

		SelfTbl.Anchor = SelfTbl.Anchor or Foot
		VF, VS = VF + Slip:Dot(Forward) * AnchorPull, VS + Slip:Dot(Side) * AnchorPull
	else
		SelfTbl.Anchor = nil
	end

	-- Never more than takes this much of the slide out in a tick, or it'd push back and forth
	local OnGround = max(State.GearsDown or 1, 1)
	local StopF = SelfTbl.MassForward * abs(VF) / (K * Dt) * Settle / OnGround
	local StopS = SelfTbl.MassSide * abs(VS) / (K * Dt) * Settle / OnGround
	local Grip  = Ground.Grip * Force

	local FS = -(VS > 0 and 1 or -1) * min(StopS, Grip)
	local Most  = Grip

	if not SelfTbl.Planted then
		Most = min(Grip, Force * Lerp(abs(VF) / BrakeSlow, Ground.Grip, State.BrakeHold or Ground.Grip))
	end

	local Hold  = Ground.Roll * Force + Most * Brake
	local FF = -(VF > 0 and 1 or -1) * min(StopF, Hold)

	if StopF > Hold then SelfTbl.Anchor = nil end -- more than the brake holds, it rolls on and tries again from there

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

-- The wheel follows the ground, only sent when it moved enough to see
local function MoveWheel(SelfTbl, Specs, Push)
	local Wheel = SelfTbl.Wheel
	if not IsValid(Wheel) or abs(Push - (SelfTbl.WheelPush or 0)) < 0.05 then return end

	SelfTbl.WheelPush = Push
	Wheel:SetLocalPos(Specs.Hub + Vector(0, 0, Push))
end

local function Unload(SelfTbl, Specs)
	SelfTbl.Load, SelfTbl.Compression, SelfTbl.Strain, SelfTbl.Anchor = 0, 0, 0, nil

	MoveWheel(SelfTbl, Specs, 0)
end

--- A gear feels for the ground with traces and pushes on the airframe right there, whether it's on a wheel or a foot
function ENT:GroundTick(State, SelfTbl, Specs, K, Dt)
	if not (SelfTbl.Planted or IsValid(SelfTbl.Wheel)) then
		if State.LandingGears[self] then
			State.LandingGears[self] = nil
			State.NextShare = 0
		end

		Unload(SelfTbl, Specs)
		return
	end

	-- One more or one less to share the weight with. Shared right away, a gear that thinks it holds up the whole aircraft is a lot too stiff
	if not State.LandingGears[self] then
		State.LandingGears[self] = true
		State.NextShare = 0
	end

	-- The physgun makes the aircraft weigh tons while it's held, sharing that a moment longer throws it when it's let go
	if State.SharedMass ~= State.MassProperties or (State.NextShare or 0) < CurTime() then
		State.SharedMass = State.MassProperties
		State.NextShare  = CurTime() + 1
		ShareLoads(State)
	end

	local Up = self:GetUp()
	local X, Contact, Normal = ReadGround(self, SelfTbl, State, Specs, Up)

	if not X then return Unload(SelfTbl, Specs) end

	local Stroke = Specs.Stroke * InchToMeter

	-- The ground pushes along its normal, the strut only takes the part along the leg. The leg's sides hold the rest
	local Slope = Normal:Dot(Up)
	local V     = -State.Phys:GetVelocityAtPoint(Contact):Dot(Normal) * InchToMeter / Slope
	local Body  = BodyMassAt(State, Contact, Normal) * Slope * Slope

	local Force, Rated, Static = StrutForce(SelfTbl, Specs, X, V, Body, K, Dt)

	Force = max(Force, 0)
	SelfTbl.Load, SelfTbl.Compression = Force, Clamp(X / Stroke, 0, 1)
	MoveWheel(SelfTbl, Specs, SelfTbl.Compression * Specs.Stroke)

	if Force <= 0 then return end

	local Push = Force / Slope

	Flight.AddGroundForceRaw(State.Base, Normal.x * Push, Normal.y * Push, Normal.z * Push, Contact.x, Contact.y, Contact.z)

	Strain(self, SelfTbl, State, Force, Rated, Dt)

	-- Where on the tyre it touches jumps around, the wheel's middle doesn't
	local Foot = Specs.IsLeg and Contact or self:LocalToWorld(Specs.Hub) + Up * (X / InchToMeter)

	Grip(self, SelfTbl, State, Push, Static, Normal, Contact, Foot, K, Dt)
end

--- Called by the flight core every tick. The strut's spring and damper, then what the tyre does on the ground, and the drag
function ENT:ACF_FlightTick(State)
	local SelfTbl = self:GetTable()
	local Specs   = SelfTbl.Specs
	local Extend  = self:GetExtend()
	local Base    = State.Base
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

	self:GroundTick(State, SelfTbl, Specs, K, Dt)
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

	local Root = FindRoot(self)

	if not Root then
		State:AddWarning("Parent it to an ACF baseplate")
	elseif not Flight.GetState(Root) then
		State:AddWarning("Only works on an aircraft baseplate")
	end
end
