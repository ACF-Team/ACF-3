-- Runs the particle systems of the aircraft parts. The particles are all in acf_exhaust.pcf, its generator lists the control points
local ACF     = ACF
local Effects = ACF.Utilities.Effects

local Clamp, min, sqrt, sin = math.Clamp, math.min, math.sqrt, math.sin
local V = Vector

local FarAway = 15000 -- nothing is drawn past this, unless it says so itself
local Smallest = 0.002 -- of the distance, a flame stays at least this wide. It's bright enough to see from anywhere
local NearBy  = 2600  -- heat shimmer is only made closer than this

-- Entity -> its systems
local Running = {}

-- Systems that ended before they could be stopped
local Young = {}

-- These are held by control points and never end on their own
local Endless = { acf_afterburner = true, acf_afterburner_flat = true, acf_rocket = true, acf_burner = true }

local ThreeOf = Vector()

local function Same(Value)
	ThreeOf:SetUnpacked(Value, Value, Value)

	return ThreeOf
end

-- Tints are 0-255. Night and Day are added light: skin, body, shock cells, nozzle glow, and the discs you see looking into it
-- Blend keeps its colour against a bright sky: body, shock cells, how much of each shows by day
-- Length is in nozzle radii
local Looks = {
	Afterburner = {
		Night = { V(28, 52, 200), V(92, 58, 165), V(255, 215, 215), V(255, 150, 90), V(235, 170, 235) },
		Day   = { V(8, 9, 26), V(30, 13, 14), V(225, 135, 90), V(255, 135, 55), V(190, 105, 60) },
		Blend = { V(255, 176, 170), V(255, 235, 215), 0.34, 1 },
		Light = V(190, 120, 255), Length = 16,
	},
	-- No shock cells to speak of, just burning kerosene
	Pulse = {
		Night = { V(60, 40, 90), V(255, 130, 50), V(70, 40, 20), V(255, 160, 80), V(255, 160, 80) },
		Day   = { V(10, 6, 12), V(190, 84, 28), V(40, 20, 10), V(255, 140, 60), V(200, 110, 55) },
		Blend = { V(255, 140, 60), V(255, 190, 120), 0.95, 0.4 },
		Light = V(255, 150, 70), Length = 14, Beat = 47,
	},
	Ram = {
		Night = { V(40, 80, 230), V(80, 90, 210), V(170, 180, 255), V(255, 170, 110), V(190, 190, 255) },
		Day   = { V(10, 14, 40), V(36, 28, 40), V(110, 90, 100), V(255, 150, 70), V(150, 110, 110) },
		Blend = { V(210, 160, 170), V(235, 205, 215), 0.3, 0.6 },
		Light = V(140, 150, 255), Length = 13,
	},
	Solid = {
		Night = { V(120, 60, 30), V(255, 165, 85), V(255, 225, 180), V(255, 210, 150), V(255, 215, 160) },
		Day   = { V(40, 18, 8), V(190, 105, 45), V(160, 120, 70), V(255, 210, 140), V(255, 200, 130) },
		Blend = { V(255, 200, 120), V(255, 240, 200), 0.9, 0 },
		Flame = V(255, 246, 226), Fire = V(255, 205, 135),
		Light = V(255, 190, 110), Length = 15,
	},
	Liquid = {
		Night = { V(110, 45, 60), V(255, 120, 45), V(255, 190, 130), V(255, 170, 90), V(255, 170, 95) },
		Day   = { V(26, 12, 10), V(150, 62, 18), V(190, 115, 60), V(255, 170, 80), V(240, 140, 65) },
		Blend = { V(255, 145, 60), V(255, 210, 140), 0.8, 0 },
		Flame = V(255, 205, 150), Fire = V(255, 145, 70),
		Light = V(255, 150, 70), Length = 20,
	},
	-- Burns clean, mostly the discs show
	Hypergolic = {
		Night = { V(58, 38, 165), V(112, 60, 105), V(240, 200, 255), V(255, 170, 110), V(235, 180, 225) },
		Day   = { V(10, 8, 26), V(52, 24, 22), V(150, 104, 140), V(255, 150, 80), V(180, 115, 100) },
		Blend = { V(240, 160, 130), V(245, 215, 240), 0.32, 0.8 },
		Light = V(210, 140, 220), Length = 17,
	},
}

-- Stopping a system in its first couple frames does nothing, it starts up anyway and stays forever
-- Returns false if it's still too young
local function EndSystem(System)
	local Effect = System.Effect

	if not IsValid(Effect) then return true end

	if FrameNumber() - System.Born < 4 then
		Effect:SetShouldDraw(false)

		return false
	end

	if Endless[System.Name] then
		Effect:StopEmissionAndDestroyImmediately()
	else
		Effect:StopEmission()
	end

	return true
end

do -- Systems of one entity
	local Fx = {}
	Fx.__index = Fx

	--- Makes sure this system runs under a key and returns it, nil as the name ends it
	function Fx:Set(Key, Name, Pos, Dir)
		local Old = self.Systems[Key]

		if Old and Old.Name == Name and IsValid(Old.Effect) then return Old.Effect end

		if Old then
			if not EndSystem(Old) then Young[Old] = true end

			self.Systems[Key] = nil
		end

		if not Name then return end

		local Effect = CreateParticleSystemNoEntity(Name, Pos, Dir:Angle())
		if not IsValid(Effect) then return end

		self.Systems[Key] = { Name = Name, Effect = Effect, Born = FrameNumber() }

		return Effect
	end

	function Fx:Get(Key)
		local System = self.Systems[Key]

		return System and IsValid(System.Effect) and System.Effect or nil
	end

	function Fx:Clear(Except)
		for Key in pairs(self.Systems) do
			if Key ~= Except then self:Set(Key) end
		end
	end

	--- Speed from where it was last frame, parented entities don't know theirs
	function Fx:Track(Pos)
		local Dt = FrameTime() -- what entities move by

		if self.LastPos and Dt > 0 then
			local Now = self.LastPos:Distance(Pos) / Dt

			-- A jump this big is a teleport
			if Now < 60000 then
				self.Speed = self.Speed + (Now - self.Speed) * min(Dt * 8, 1)
				self.Move  = LerpVector(min(Dt * 20, 1), self.Move, (Pos - self.LastPos) / Dt)
			end

			self.LastPos:Set(Pos)
		else
			self.LastPos = Vector(Pos)
		end
	end

	--- How bright it is around the part, 0 at night to 1 in daylight
	function Fx:GetDay(Pos)
		if (self.NextDay or 0) < RealTime() then
			self.NextDay = RealTime() + 0.5

			local Light = render.GetLightColor(Pos) + render.GetAmbientLightColor()

			self.Day = Clamp((Light.x + Light.y + Light.z) / 3 / 0.6, 0, 1) ^ 0.8
		end

		return self.Day
	end

	local Lights = 0
	local LightFrame

	--- What the flame throws on everything around it. A few a frame at most, they're drawn on every surface they reach
	function Fx:Light(Entity, Pos, Tint, Size, Power)
		if LightFrame ~= FrameNumber() then LightFrame, Lights = FrameNumber(), 0 end
		if Lights >= 4 then return end

		local Light = DynamicLight(0x7200 + Entity:EntIndex() % 256)
		if not Light then return end

		Lights = Lights + 1

		Light.pos        = Pos
		Light.r          = Tint.x
		Light.g          = Tint.y
		Light.b          = Tint.z
		Light.brightness = 2.4 * Power * (0.9 + 0.1 * sin(RealTime() * 67))
		Light.size       = Size
		Light.decay      = Size * 4
		Light.dietime    = CurTime() + 0.1
	end

	--- Runs Entity:DriveEffects(Fx, Eye, Distance) until it returns false. Call it every frame from the entity's Think,
	--- that's after it moved and before the particles do. Any later and the flame trails a frame behind the nozzle
	-- @param Wanted If there's anything to start for.
	function ACF.RunAircraftEffects(Entity, Wanted, Range)
		local Mine = Running[Entity]

		if not Mine then
			if not Wanted then return end

			Mine = setmetatable({ Systems = {}, Speed = 0, Move = Vector() }, Fx)
			Running[Entity] = Mine
		end

		local Eye      = EyePos()
		local Pos      = Entity:GetPos()
		local Distance = Pos:Distance(Eye)

		Mine.Frame = FrameNumber()
		Mine:Track(Pos)

		if Distance > (Range or FarAway) then
			Mine:Clear()
		elseif not Entity:DriveEffects(Mine, Eye, Distance) then
			Mine:Clear()
			Running[Entity] = nil
		end
	end
end

-- Removed and dormant ones don't think anymore
hook.Add("PreRender", "ACF Aircraft Effects", function()
	local Frame = FrameNumber() - 2

	for Entity, Fx in pairs(Running) do
		if Fx.Frame < Frame then
			Fx:Clear()
			Running[Entity] = nil
		end
	end

	for System in pairs(Young) do
		if EndSystem(System) then Young[System] = nil end
	end
end)

local Mult = GetConVar("acf_cl_particlemul")

local function GetMult()
	Mult = Mult or GetConVar("acf_cl_particlemul")

	return Mult and Mult:GetFloat() or 1
end

local function Place(Effect, Pos, Dir)
	local Ang = Dir:Angle()

	Effect:SetControlPoint(0, Pos)
	Effect:SetControlPointOrientation(0, Ang:Forward(), Ang:Right(), Ang:Up())
end

local Tint   = Vector()
local Shares = Vector()

local function Mix(Effect, Index, Night, Day, Share, Scale)
	Tint:SetUnpacked(
		(Night.x + (Day.x - Night.x) * Share) * Scale,
		(Night.y + (Day.y - Night.y) * Share) * Scale,
		(Night.z + (Day.z - Night.z) * Share) * Scale
	)

	Effect:SetControlPoint(Index, Tint)
end

--- A flame out of a nozzle, see Looks
-- @param Power 0 to 1, how bright and long it is.
-- @param Flat If the nozzle is a rectangle.
function ACF.DriveFlame(Fx, Key, Entity, LookName, Pos, Dir, Radius, Power, Eye, Distance, Flat)
	local Look = Looks[LookName]

	Radius = math.max(Radius, Distance * Smallest)

	if Power <= 0.01 then Fx:Set(Key) return end

	local Effect = Fx:Set(Key, Look.Flame and "acf_rocket" or Flat and "acf_afterburner_flat" or "acf_afterburner", Pos, Dir)
	if not Effect then return end

	local Time   = RealTime()
	local Flick  = 1 + 0.10 * sin(Time * 71) + 0.07 * sin(Time * 113 + 1)
	local Beat   = Look.Beat and 0.72 + 0.28 * sin(Time * Look.Beat) or 1
	local Length = Radius * Look.Length * (0.45 + 0.55 * Power) * (0.985 + 0.03 * Flick - 0.015) * Beat
	local Day    = Fx:GetDay(Pos)
	local Night_, Day_ = Look.Night, Look.Day

	-- The ribbons turn into a line from behind, there the discs take over
	local To     = Eye - (Pos + Dir * Length * 0.25)
	local Facing = math.abs(To:Dot(Dir)) / To:Length()
	local Glow   = Power * Beat
	local Side   = (1 - Clamp((Facing - 0.8) / 0.19, 0, 1)) * Glow

	Place(Effect, Pos, Dir)
	Effect:SetControlPoint(1, Pos + Dir * Length)
	Effect:SetControlPoint(2, Same(Radius))
	Effect:SetControlPoint(7, Same(1 / Length))

	Mix(Effect, 3, Night_[1], Day_[1], Day, Side)
	Mix(Effect, 4, Night_[2], Day_[2], Day, Side * Flick)
	Mix(Effect, 5, Night_[3], Day_[3], Day, Side * (2 - Flick))
	Mix(Effect, 6, Night_[4], Day_[4], Day, Glow * Flick)
	Mix(Effect, 11, Night_[5], Day_[5], Day, Glow * Clamp((Facing - 0.45) / 0.5, 0.12, 1))

	Effect:SetControlPoint(8, Look.Blend[1])
	Effect:SetControlPoint(9, Look.Blend[2])
	Shares:SetUnpacked(Look.Blend[3] * Day * Side, Look.Blend[4] * Day * Side, 0)
	Effect:SetControlPoint(10, Shares)

	if Look.Flame then
		Effect:SetControlPoint(12, Look.Flame)
		Mix(Effect, 13, Look.Fire, Look.Fire, 0, Side * (1 - 0.6 * Day))
	end

	-- Hardly shows by day
	if Day < 0.7 and Distance < 7000 then
		Fx:Light(Entity, Pos + Dir * Radius * 4, Look.Light, Radius * 34, Glow * (1 - Day))
	end
end

--- Shimmer behind a hot nozzle
-- @param Range How close it has to be, if not the usual.
function ACF.DriveHeat(Fx, Key, Pos, Dir, Radius, Power, Distance, Range)
	local Effect = Fx:Set(Key, Power > 0.15 and Distance < (Range or NearBy) and "acf_exhaust_heat" or nil, Pos, Dir)
	if not Effect then return end

	Place(Effect, Pos, Dir)
	Effect:SetControlPoint(2, Same(Radius))
end

local Ribbons = { acf_exhaust_trail = "acf_exhaust_ribbon", acf_rocket_trail = "acf_rocket_ribbon" }

local function SetSmoke(Effect, Pos, Dir, Radius, Smoke, Rate, Amount)
	Place(Effect, Pos, Dir)
	Effect:SetControlPoint(2, Same(Radius))
	Effect:SetControlPoint(3, Smoke)

	Shares:SetUnpacked(Rate * GetMult(), Clamp(Amount, 0, 1), 1)
	Effect:SetControlPoint(4, Shares)
end

-- Lit by the sun straight on, white vapour high up would come out grey from the light around it
local function GetSunlit(Tint, Pos)
	local Light = render.ComputeLighting(Pos, vector_up) + render.GetAmbientLightColor()

	return V(Tint.r * Clamp(Light.x * 2, 0.02, 1) ^ 0.45, Tint.g * Clamp(Light.y * 2, 0.02, 1) ^ 0.45, Tint.b * Clamp(Light.z * 2, 0.02, 1) ^ 0.45)
end

ACF.GetSunlit = GetSunlit

--- Smoke or vapour left in the air
-- @param Name The system, acf_exhaust_trail, acf_rocket_trail, acf_puffer, acf_missile_trail or one of acf_vapour.pcf.
-- @param Amount 0 to 1, how thick it is.
-- @param Sunlit For white vapour, see GetSunlit.
-- Puffs can't keep up with a fast part, a ribbon takes over then.
function ACF.DriveSmoke(Fx, Key, Name, Pos, Dir, Radius, Smoke, Amount, Sunlit)
	local Thick  = Amount > 0.02
	local Fast   = Ribbons[Name] and Clamp(Fx.Speed / 1200 - 0.4, 0, 1) or 0
	local Puffs  = Fx:Set(Key, Thick and Fast < 1 and Name or nil, Pos, Dir)
	local Ribbon = Fx:Set(Key .. "Ribbon", Thick and Fast > 0 and Ribbons[Name] or nil, Pos, Dir)

	if not (Puffs or Ribbon) then return end

	local Lit = Fx[Key]

	if not Lit or Lit.Next < RealTime() then
		Lit = { Next = RealTime() + 0.25, Tint = (Sunlit and GetSunlit or Effects.GetLitColor)(Smoke, Pos) }
		Fx[Key] = Lit
	end

	if Puffs then SetSmoke(Puffs, Pos, Dir, Radius, Lit.Tint, 1, Amount * (1 - Fast * 0.7)) end
	if Ribbon then SetSmoke(Ribbon, Pos, Dir, Radius, Lit.Tint, 1, Amount * Fast) end
end

do -- Balloon burner
	local Flame = V(255, 240, 215)
	local Added = V()

	--- @param Size 1 for the stock burner.
	function ACF.DriveBurner(Fx, Pos, Dir, Size, Burn)
		local Effect = Fx:Set("Flame", "acf_burner", Pos, Dir)
		if not Effect then return end

		local Time   = RealTime()
		local Length = 175 * Size * (0.4 + 0.6 * Burn) * (1 + 0.05 * sin(Time * 9) + 0.04 * sin(Time * 23))
		local Ang    = Dir:Angle()

		-- The top wanders about
		local Top = Pos + Dir * Length
			+ Ang:Right() * Length * (0.05 * sin(Time * 3.1) + 0.03 * sin(Time * 7.7))
			+ Ang:Up() * Length * (0.05 * sin(Time * 2.3 + 1) + 0.03 * sin(Time * 6.1))

		Place(Effect, Pos, Dir)
		Effect:SetControlPoint(1, Top)
		Effect:SetControlPoint(2, Same(Size * (0.7 + 0.3 * Burn)))
		Effect:SetControlPoint(7, Same(1 / Length))
		Effect:SetControlPoint(12, Flame)

		local Glow = (0.75 - 0.4 * Fx:GetDay(Pos)) * Burn

		Added:SetUnpacked(255 * Glow, 190 * Glow, 110 * Glow)
		Effect:SetControlPoint(13, Added)
	end
end

do -- Ground wash
	local Down  = {}
	local Trace = { output = Down, mask = bit.bor(MASK_SOLID_BRUSHONLY, CONTENTS_WATER) }
	local Ring  = Vector()
	local Spray = Color(225, 235, 240)

	--- Dust or spray where a rotor, propeller or nozzle blows on the ground
	-- @param Radius How wide the stream is.
	-- @param Reach How far it still blows.
	-- @param Speed How fast the dust runs out, units per second.
	function ACF.DriveWash(Fx, Key, Pos, Dir, Radius, Reach, Speed, Power)
		local At = Fx[Key]

		if not At then
			At = { Next = 0 }
			Fx[Key] = At
		end

		if At.Next < RealTime() then
			At.Next = RealTime() + 0.12

			Trace.start  = Pos
			Trace.endpos = Pos + Dir * Reach

			util.TraceLine(Trace)

			local Share = Power > 0.05 and Down.Hit and not Down.HitSky and not Down.StartSolid and (1 - Down.Fraction) ^ 0.7 * Power or 0

			if Share > 0 then
				local Water = bit.band(Down.Contents or 0, CONTENTS_WATER) ~= 0
				local Base  = Effects.MaterialColors[Down.MatType] or Effects.MaterialColors.Default

				Share = Share * (Water and 0.9 or Effects.DustAmount[Down.MatType] or 0.15)

				At.Pos    = Down.HitPos + Down.HitNormal * 4
				At.Normal = Down.HitNormal
				At.Tint   = Effects.GetLitColor(Water and Spray or Color(math.min(Base.r * 1.5 + 40, 255), math.min(Base.g * 1.5 + 40, 255), math.min(Base.b * 1.5 + 40, 255)), At.Pos + At.Normal * 30)
			end

			At.Share = Share
		end

		if At.Share <= 0.03 then Fx:Set(Key) return end

		local Effect = Fx:Set(Key, "acf_downwash", At.Pos, At.Normal)
		if not Effect then return end

		local Ang = Effects.GetSurfaceAngles(At.Normal)

		Effect:SetControlPoint(0, At.Pos)
		Effect:SetControlPointOrientation(0, Ang:Forward(), Ang:Right(), Ang:Up())

		Ring:SetUnpacked(Radius, Radius, Speed * (0.5 + 0.5 * At.Share))
		Effect:SetControlPoint(1, Ring)
		Effect:SetControlPoint(2, Same(Clamp(Radius * 0.16 + Speed * 0.035, 14, 75)))
		Effect:SetControlPoint(3, At.Tint)

		Shares:SetUnpacked(GetMult() * (0.4 + 0.6 * At.Share), sqrt(At.Share), 1)
		Effect:SetControlPoint(4, Shares)
	end
end
