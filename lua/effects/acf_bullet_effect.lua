
local ACF         = ACF
local Classes     = ACF.Classes
local Bullets     = ACF.BulletEffect
local Clock       = ACF.Utilities.Clock
local Projectiles = ACF.Projectiles

local MIN_BOUNDS = MIN_COORD_FLOAT or -math.pow(2, 14)
local MAX_BOUNDS = MAX_COORD_FLOAT or math.pow(2, 14)

local White = Vector(255, 255, 255)

-- Tracer -> bullet, every tracer that hasn't been destroyed yet
local Tracers = {}

-- Tracer -> frame it was made on
local Born = {}

-- Tracers burn at full brightness whatever the crate is painted, so only the hue is kept (black just burns white)
local function GetTracerColors(Color)
	local Max = math.max(Color.r, Color.g, Color.b)

	if Max < 8 then return White, White end

	local Glow = Vector(Color.r, Color.g, Color.b) * (255 / Max)

	return Glow, LerpVector(0.75, Glow, White) -- The core burns close to white
end

-- Control points are explained in the generator, acf_tracers.py
local function CreateTracer(Bullet, Pos, Color)
	local Effect = CreateParticleSystemNoEntity("acf_tracer", Pos)

	if not Effect then return end

	local Glow, Core = GetTracerColors(Color)

	Bullet.TracerSize = math.Clamp(Bullet.Caliber * 2.5, 3, 25)
	Bullet.TracerGlow = Glow
	Bullet.TracerCore = Core

	Effect:SetControlPoint(0, Pos)
	Effect:SetControlPoint(1, Pos)
	Effect:SetControlPoint(2, Vector(Bullet.TracerSize, 0, 0))
	Effect:SetControlPoint(3, Glow)
	Effect:SetControlPoint(4, Core)
	Effect:SetControlPoint(5, Glow)
	Effect:SetControlPoint(6, Core)
	Effect:SetControlPoint(7, Vector(1, 0, 0))

	Bullet.TracerFade      = 1
	Bullet.TracerHeadScale = 1

	Tracers[Effect] = Bullet
	Born[Effect]    = FrameNumber()

	return Effect
end

-- What the control points are set from, the effect copies them. Every tracer of every frame goes through these, new
-- Vectors there pile up for the garbage collector
local HeadPos  = Vector()
local TailPos  = Vector()
local GlowTint = Vector()
local CoreTint = Vector()
local HeadSize = Vector()

-- The round only moves once per tick, so the tracer is pushed ahead of it every frame to keep it smooth
-- Eye and FovScale are the frame's
local function UpdateTracer(Bullet, Eye, FovScale)
	local Tracer = Bullet.Tracer

	if not Tracer or not Tracer:IsValid() then return end

	-- A predicted round that hit the map waits there for the server hidden, its tracer would lie on the ground otherwise
	local Draw = not Bullet.Stopped and Bullet.Effect.DrawEffect

	Tracer:SetShouldDraw(Draw)

	if not Draw then return end

	local Flight = Bullet.SimFlight
	local Speed  = Flight:Length() * ACF.Scale
	local Since  = math.min(CurTime() - Bullet.TracerTime, engine.TickInterval() * 2)
	local Length = math.min(Bullet.TracerLength, Speed * 0.004) -- Slow rounds don't streak as far

	HeadPos:Set(Flight)
	HeadPos:Mul(ACF.Scale * Since)
	HeadPos:Add(Bullet.SimPos)

	TailPos:Set(Flight)
	TailPos:Mul(Speed > 0 and -Length * ACF.Scale / Speed or 0)
	TailPos:Add(HeadPos)

	Tracer:SetControlPoint(0, HeadPos)
	Tracer:SetControlPoint(1, TailPos)

	-- How far away it looks, zooming in brings it closer
	local Distance = Eye:Distance(HeadPos) * FovScale

	-- Far away the streak fades out and the head grows so it stays a glowing dot instead of vanishing
	local Fade = 1 - math.Clamp((Distance - 2000) / 6000, 0, 0.85)
	local HeadScale = math.Clamp(Distance * 0.012 / (Bullet.TracerSize * 1.1), 1, 12)

	if Fade ~= Bullet.TracerFade then
		Bullet.TracerFade = Fade

		GlowTint:Set(Bullet.TracerGlow)
		GlowTint:Mul(Fade)
		CoreTint:Set(Bullet.TracerCore)
		CoreTint:Mul(Fade)

		Tracer:SetControlPoint(3, GlowTint)
		Tracer:SetControlPoint(4, CoreTint)
	end

	if HeadScale ~= Bullet.TracerHeadScale then
		Bullet.TracerHeadScale = HeadScale

		HeadSize.x = HeadScale

		Tracer:SetControlPoint(7, HeadSize)
	end
end

local function DestroyTracer(Tracer)
	if Tracer:IsValid() then
		-- Stopping a tracer in its first couple frames does nothing, it starts up anyway and stays forever
		-- Young ones stay hidden in the list until they can be stopped
		if FrameNumber() - Born[Tracer] < 4 then
			Tracer:SetShouldDraw(false)

			return
		end

		Tracer:StopEmission(false, true)
	end

	Tracers[Tracer] = nil
	Born[Tracer]    = nil
end

local function RemoveTracer(Bullet)
	local Tracer = Bullet.Tracer

	if not Tracer then return end

	Bullet.Tracer = nil

	DestroyTracer(Tracer)
end

local function IsAlive(Bullet)
	local Effect = Bullet.Effect

	if Bullet.Removed or Bullets[Bullet.Index] ~= Bullet then return false end
	if not IsValid(Effect) or Effect.Kill then return false end

	return Effect.CreateTime > Clock.CurTime - 45
end

-- The tracer never dies on its own, it stays in the world until it's destroyed
-- Effects dont always think (or get removed without it), so tracers are handled here instead of in EFFECT:Think
hook.Add("Think", "ACF_UpdateTracers", function()
	if not next(Tracers) then return end

	local Eye      = EyePos()
	local FovScale = math.tan(math.rad(LocalPlayer():GetFOV() * 0.5))

	for Tracer, Bullet in pairs(Tracers) do
		if Bullet.Tracer ~= Tracer then
			DestroyTracer(Tracer)
		elseif IsAlive(Bullet) then
			UpdateTracer(Bullet, Eye, FovScale)
		else
			RemoveTracer(Bullet)
		end
	end
end)

function EFFECT:Init(Data)
	self.Index = Data:GetDamageType()

	self:SetModel("models/acf/munitions/projectile.mdl")

	if not self.Index then
		self.Kill = true

		return
	end

	self.CreateTime = Clock.CurTime

	local CanDraw = Data:GetAttachment() > 0
	local Bullet  = Bullets[self.Index]
	local Flight  = Data:GetStart() * 10
	local Origin  = Data:GetOrigin()
	local Hit     = Data:GetScale()

	-- Scale encodes the hit type, so if it's 0 it's a new bullet, else it's an update so we need to remove the effect
	if Bullet and not Bullet.Removed and Hit > 0 then
		-- Our own predicted bullet already showed this hit and moved on, see ballistics_cl.lua
		if ACF.Ballistics.MatchPrediction(Bullet, Hit, Origin) then
			if Hit == 1 then Bullet.Effect.Kill = true end

			self:Remove()

			return
		end

		local RoundData = Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", Bullet.AmmoType)

		-- Updating old effect with new values
		Bullet.Effect.DrawEffect = CanDraw
		Bullet.SimFlight = Flight
		Bullet.SimPos = Origin
		Bullet.Stopped = nil -- A predicted bullet waiting at a wall carries on from here

		if Hit == 1 then
			-- Bullet has reached end of flight, remove old effect
			RoundData:ImpactEffect(Bullet.Effect, Bullet)

			Bullet.Effect.Kill = true
		elseif Hit == 2 then
			-- Bullet penetrated, don't remove old effect
			RoundData:PenetrationEffect(Bullet.Effect, Bullet)
		elseif Hit == 3 then
			-- Bullet ricocheted, don't remove old effect
			RoundData:RicochetEffect(Bullet.Effect, Bullet)
		end

		-- We don't need this new effect, so we just remove it
		self:Remove()
	else
		local Crate = Data:GetEntity()

		--TODO: Check if it is actually a crate
		if not IsValid(Crate) then
			self.Kill = true

			return
		end

		-- TODO: Force crates to network and store this information on the client when they're created
		-- Overridden rounds network their data under keys suffixed with their profile
		local Suffix = ACF.GetCrateNWSuffix(Data:GetFlags())

		local Tracer  = Crate:GetNW2Float("Tracer" .. Suffix) > 0
		local Caliber = Crate:GetNW2Float("Caliber" .. Suffix, 10)
		local BulletData = {
			Index         = self.Index,
			Crate         = Crate,
			SimFlight     = Flight,
			SimPos        = Origin,
			SimPosLast    = Origin,
			Caliber       = Caliber,
			TracerTime    = CurTime(),
			TracerLength  = math.Clamp(Caliber * 40, 60, 250),
			RoundMass     = Crate:GetNW2Float("ProjMass" .. Suffix, 10),
			FillerMass    = Crate:GetNW2Float("FillerMass" .. Suffix),
			WPMass        = Crate:GetNW2Float("WPMass" .. Suffix),
			DragCoef      = Crate:GetNW2Float("DragCoef" .. Suffix, 1),
			AmmoType      = Crate:GetNW2String("AmmoType" .. Suffix, "ACF.Ammunition.AP"),
			Color         = Tracer and ACF.GetTracerColor(Crate, Data:GetFlags()) or nil,
			Accel         = Crate:GetNW2Vector("Accel" .. Suffix, ACF.Gravity),
			LastThink     = Clock.CurTime,
			Effect        = self,
		}

		if Tracer then
			BulletData.Tracer = CreateTracer(BulletData, Origin, BulletData.Color)
		end

		-- The index can be reused before we're told the old bullet is gone, so its tracer has to go with it
		if Bullet then
			RemoveTracer(Bullet)
		end

		--Add all that data to the bullet table, overwriting if needed
		Bullets[self.Index] = BulletData
		self.Bullet = BulletData

		-- A missile that broke up flies on as a gib instead of its round's shape
		local FlightModel = Crate:GetNW2String("FlightModel" .. Suffix, "")

		if FlightModel ~= "" then
			self:SetModel(FlightModel)
		else
			self:SetShape(Crate:GetNW2String("FlightShape" .. Suffix, ""))
		end

		self:SetPos(Origin)
		self:SetAngles(Flight:Angle())
		self:SetModelScale(Caliber * 0.1, 0)

		self.DrawEffect = CanDraw

		hook.Run("ACF_OnCreateBulletEffect", self, BulletData)
	end
end

function EFFECT:SetShape(Key)
	if Key == "" then return end -- The entity it was fired from isn't networked yet, the default model will do

	self.Shape       = Key
	self.ShapeLength = Projectiles.GetSize(Key).x
end

function EFFECT:Think()
	local Bullet = self.Bullet

	if Bullet and IsAlive(Bullet) then return true end

	if Bullet then
		RemoveTracer(Bullet)

		Bullet.Removed = true

		if Bullets[self.Index] == Bullet then
			Bullets[self.Index] = nil
		end
	end

	return false
end

function EFFECT:OnRemove()
	if self.Bullet then
		RemoveTracer(self.Bullet)
	end
end

function EFFECT:ApplyMovement(Bullet)
	local Position = Bullet.SimPos
	if Position.x < MIN_BOUNDS or Position.x > MAX_BOUNDS or Position.y < MIN_BOUNDS or Position.y > MAX_BOUNDS or Position.z < MIN_BOUNDS then
		self.Kill = true
		return
	end

	--Moving the effect to the calculated position
	if Position.z < MAX_BOUNDS then
		self:SetPos(Position)
		self:SetAngles(Bullet.SimFlight:Angle())
	end

	local Tracer = Bullet.Tracer

	-- Where the round is as of now, the Think hook draws the tracer ahead of it from here
	if Tracer and Tracer:IsValid() then
		Bullet.TracerTime = CurTime()
	end
end

local MIN_SIZE = 0.0005 -- Length over distance from which a round is drawn, any smaller is under a pixel

function EFFECT:Render()
	if not self.DrawEffect then return end

	local Shape = self.Shape

	if not Shape then return self:DrawModel() end

	local Pos = self:GetPos()

	if self.ShapeLength < Pos:Distance(EyePos()) * MIN_SIZE then return end

	local Transform = Matrix()

	Transform:SetTranslation(Pos)
	Transform:SetAngles(self:GetAngles())

	Projectiles.StartLighting(Pos)
	Projectiles.DrawShape(Shape, Transform)
	Projectiles.EndLighting()
end
