AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

local InchToMeter = 0.0254
local Knots       = 1.94384 -- to a m/s
local SweepBack   = 0.93 -- of a step's speed it goes back at, or it'd swing to and fro right on it
local HoldTime    = 0.5  -- seconds after the last write of a zero angle that the input still holds it
local PasteWait   = 3    -- seconds a rod that was copied while turned stays there, so everything gets parented where it belongs
local PushedBack  = 4    -- times its own rate the air turns it back at
local LeastTurn   = 0.05 -- degrees, smaller steps than this aren't worth moving all its props for

local abs, rad, Clamp = math.abs, math.rad, math.Clamp

-- Each step of the flaps in rad, 0 is up
local function ReadFlaps(Entity)
	local function Get(Field) return Entity:ACF_GetUserVar(Field) end

	local Stages, Steering = { [0] = 0 }, ACF.ControlRodSteering(Get)

	for I, Step in ipairs(ACF.ReadRodSteps(Get("FlapSteps"), ACF.RodFlapSteps)) do
		Stages[I] = rad(ACF.ControlRodFlap(Step.Angle, Steering, Get("MaxUp"), Get("MaxDown")))
	end

	return Stages
end

-- What the AIO may use it for. A new table every time, so the AIO sees it changed
local function UpdateAxes(Entity)
	local Kind  = Entity:ACF_GetUserVar("Kind")
	local Names = {}
	local Has   = {}

	Entity.IsSweep    = Kind == "Sweep"
	Entity.IsAirbrake = Kind == "Airbrake"
	Entity.SweepSteps = ACF.ReadRodSteps(Entity:ACF_GetUserVar("SweepSteps"), ACF.RodSweepSteps)
	Entity.ACF_Axes   = nil

	if Kind ~= "Steering" then
		Entity.ACF_AxesText = Kind == "Sweep" and "Swing wing" or Kind
		return
	end

	for _, Name in ipairs({ "Pitch", "Roll", "Yaw", "Flaps" }) do
		Has[Name] = Entity:ACF_GetUserVar(Name) or false

		if Has[Name] then Names[#Names + 1] = Name end
	end

	Entity.ACF_AxesText = Names[1] and table.concat(Names, ", ") or "Automatic"

	if not Names[1] then return end

	-- In the flight core's order, nil leaves it to the AIO
	Entity.ACF_Axes = {
		Has.Roll, Has.Pitch, Has.Yaw, Flaps = Has.Flaps, Steers = Has.Roll or Has.Pitch or Has.Yaw,
		Travel = { rad(Entity:ACF_GetUserVar("RollTravel")), rad(Entity:ACF_GetUserVar("PitchTravel")), rad(Entity:ACF_GetUserVar("YawTravel")) },
		Stages = ReadFlaps(Entity),
	}
end

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.ControlRodModel)

	self.Turned = 0  -- degrees about its own axis it's drawn at, as its props have to follow
	self.Cur    = 0  -- degrees, trailing edge down
	self.Wanted = 0
	self.Way    = 1  -- which way round its axis is positive
	self.Cap    = 90 -- degrees, the most the air lets it have
	self.Push   = 0
	self.Stress = 0
	self.Bend   = { 0, 0 }
	self.Twist  = 0

	Flight.Rods[self] = true
end

function ENT:ACF_PostUpdateEntityData()
	ACF.DressAircraftPart(self)
	UpdateAxes(self)

	local Mass, MaxBend, MaxTwist = ACF.ControlRodSpecs(self:ACF_GetUserVar("Diameter"), self:ACF_GetUserVar("Length"))

	self.MaxBend, self.MaxTwist = MaxBend, MaxTwist
	self.Rate = self:ACF_GetUserVar("Rate")

	ACF.Contraption.SetMass(self, Mass)

	self:SetTargetDeflection(self.Wanted)

	-- What it's for decides how its props get measured
	local Con = self:CFW_GetContraption()

	for _, State in pairs(Con and Flight.Aircraft or {}) do
		if State.Contraption == Con then State.AeroDirty = true end
	end
end

-- Neutral is how it was parented, less whatever it was turned by then
local function CheckMount(self)
	local Parent = self:GetParent()
	if Parent == self.Mount then return end

	self.Mount = Parent

	if not IsValid(Parent) then
		self.Neutral = nil
		return
	end

	local Ang = self:GetLocalAngles()

	Ang:RotateAroundAxis(Ang:Up(), -self.Turned)

	self.Neutral = Ang
	self.Cur     = self.Turned * self.Way

	if self.Turned ~= 0 then self.HoldUntil = CurTime() + PasteWait end
end

--- Which way round is positive. Whatever angle it's at stays where it is
function ENT:SetWay(Way)
	if Way == self.Way then return end

	self.Way = Way
	self.Cur = -self.Cur
end

--- Current angle in degrees, moving toward the target at the rod's rate. Turns its props along
function ENT:GetDeflection()
	local Now  = CurTime()
	local Last = self.LastTurn

	if Last == Now then return self.Cur end

	self.LastTurn = Now

	CheckMount(self)

	local Neutral = self.Neutral
	if not Last or not Neutral or Now < (self.HoldUntil or 0) or ACF.IsDestroyed(self) then return self.Cur end

	-- The air is quicker than what turns it
	local Target = Clamp(self.Wanted, -self.Cap, self.Cap)
	local Step   = self.Rate * (Now - Last) * (abs(self.Cur) > self.Cap and PushedBack or 1)
	local Cur    = self.Cur + Clamp(Target - self.Cur, -Step, Step)

	self.Cur = Cur

	local Turn = Cur * self.Way
	local Off  = abs(Turn - self.Turned)

	if Off > LeastTurn or Off > 0 and Cur == self.Wanted then
		local Ang = Angle(Neutral)

		Ang:RotateAroundAxis(Ang:Up(), Turn)

		self.Turned = Turn
		self:SetLocalAngles(Ang)
	end

	return Cur
end

--- Moves toward Degrees, held inside the rod's limits
function ENT:SetTargetDeflection(Degrees)
	-- Finish the step toward the old target first
	self:GetDeflection()

	if self.IsSweep then
		self.Wanted = Clamp(Degrees, -45, 75)
	else
		self.Wanted = Clamp(Degrees, -self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown"))
	end
end

--- Opens or closes an airbrake, away from the aircraft or the only way it can go
function ENT:SetAirbrake(Open)
	local Up, Down = -self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")
	local Way      = self.Plate and self.Plate.OpenWay or 1
	local Target   = Way > 0 and Down or Up

	if Target == 0 then Target = Way > 0 and Up or Down end

	self:SetTargetDeflection(Open and Target or 0)
end

ACF.AddInputAction("acf_control_rod", "Deflection", function(Entity, Value)
	Entity.ACF_InputDeflection = Value
	Entity.ACF_InputTime       = CurTime()

	Entity:SetTargetDeflection(Value)
end)

--- Whether the Deflection input holds it. The AIO trims around those instead of steering with them
function ENT:IsDeflectionHeld()
	if not self.ACF_InputTime then return false end

	return self.ACF_InputDeflection ~= 0 or CurTime() - self.ACF_InputTime < HoldTime
end

--- Sweeps a wing by the airspeed, a step at a time. Every move of it has to be measured again, so it doesn't follow every knot
function ENT:UpdateSweep(State)
	self:GetDeflection()

	if self:IsDeflectionHeld() then return end

	local Steps = self.SweepSteps
	local Speed = State.Phys:GetVelocity():Length() * InchToMeter * Knots
	local At    = math.min(self.SweepStep or 1, #Steps)

	if self.HeldStep then
		At = Clamp(self.HeldStep, 1, #Steps)
	else
		while Steps[At + 1] and Speed > Steps[At + 1].Speed do At = At + 1 end
		while At > 1 and Speed < Steps[At].Speed * SweepBack do At = At - 1 end
	end

	if At ~= self.SweepStep or self.Wanted ~= Steps[At].Angle then
		self.SweepStep = At
		self:SetTargetDeflection(Steps[At].Angle)
	end
end

--- Holds a swing wing at a step picked by hand, nil goes back to sweeping it by the airspeed
function ENT:HoldSweepStep(Step)
	self.HeldStep = Step and Clamp(Step, 1, #self.SweepSteps) or nil
end

--- Called by the flight core every tick
function ENT:ACF_FlightTick(State)
	if self.Snapped then return end
	if self.IsSweep then return self:UpdateSweep(State) end

	local Push, Bend, Twist = self.Push, math.max(abs(self.Bend[1]), abs(self.Bend[2])), abs(self.Twist)

	-- The wings note theirs down as they're worked out, so those are from the last tick
	self.Push, self.Bend[1], self.Bend[2], self.Twist = 0, 0, 0, 0

	local Plate = self.Plate

	if self.IsAirbrake then
		Push, Bend, Twist = 0, 0, 0

		local Angle = rad(self:GetDeflection())

		if Plate and Angle ~= 0 then
			local Pos   = self:LocalToWorld(Plate.Middle)
			local V     = State.Phys:GetVelocityAtPoint(Pos) * InchToMeter
			local Speed = V:Length()

			if Speed > 1 then
				local Normal = self:LocalToWorld(Plate.Normal) - self:GetPos()
				local Press  = 0.5 * (State.AirDensity or Flight.AirDensity) * Speed * Speed
				local Force  = Flight.AirbrakeForce(Plate.Area, Press, V:Dot(Normal) / Speed, Angle)

				Flight.AddForceRaw(State.Base, Normal.x * Force, Normal.y * Force, Normal.z * Force, Pos.x, Pos.y, Pos.z)

				Push, Bend, Twist = self.Cur, abs(Force) * Plate.Hang, abs(Force) * Plate.Reach
			end
		end
	end

	Flight.StrainRod(State, self, Push, Bend, Twist, engine.TickInterval())
end

-- A copy made while it's turned has all its props turned too, so it needs to know by how much
function ENT:PreEntityCopy()
	duplicator.StoreEntityModifier(self, "ACF_RodTurned", { Turned = self.Turned })
end

duplicator.RegisterEntityModifier("ACF_RodTurned", function(_, Entity, Data)
	if Entity:GetClass() ~= "acf_control_rod" then return end

	Entity.Turned = Clamp(tonumber(Data.Turned) or 0, -90, 90)
end)

function ENT:Think()
	local Deflection, Load = self:GetDeflection(), math.Round(self.Stress * 100)

	if Deflection ~= self.SentDeflection or Load ~= self.SentLoad then
		self.SentDeflection, self.SentLoad = Deflection, Load

		WireLib.TriggerOutput(self, "Deflection", Deflection)
		WireLib.TriggerOutput(self, "Load", Load)
		self:UpdateOverlay()
	end

	-- Every tick while it moves, or its props would jerk along with a wired angle
	self:NextThink(CurTime() + (Deflection ~= self.Wanted and 0 or 0.1))

	return true
end

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	Flight.Rods[self] = nil
end

function ENT:GetCost()
	return 1 + self:ACF_GetUserVar("Diameter") ^ 2 * self:ACF_GetUserVar("Length") * 0.005
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Deflection", math.Round(self.Cur or 0, 1), " deg")

	if self.IsSweep then
		for I, Step in ipairs(self.SweepSteps or {}) do State:AddKeyValue("Step " .. I, I == 1 and ("%s deg"):format(Step.Angle) or ("%s deg from %s kt"):format(Step.Angle, Step.Speed)) end
	else
		State:AddKeyValue("Limits", ("%s up, %s down"):format(self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")))
	end

	State:AddKeyValue("Axes", self.ACF_AxesText or "Automatic")
	State:AddNumber("Rate", self:ACF_GetUserVar("Rate"), " deg/s")
	if not self.IsSweep then State:AddNumber("Load", math.Round((self.Stress or 0) * 100), "%") end

	if self.Plate then State:AddNumber("Airbrake area", math.Round(self.Plate.Area * 10.764, 1), " sq ft") end
	if not IsValid(self:GetParent()) then State:AddWarning("Parent it to the aircraft, then props to it") end
	if abs(self.Wanted or 0) > (self.Cap or 90) + 0.5 then State:AddWarning("The air is pushing it back") end
end
