-- Flame, smoke, heat and glare of a burning missile, out of the aircraft effects
local ACF = ACF

local min, max = math.min, math.max

local Motors = {
	Smoky     = { Tint = Color(236, 236, 234), Smoke = 1 },
	Smokeless = { Tint = Color(225, 226, 230), Smoke = 0.35 },
}

-- Seconds until a motor that ran out is dark
local DieDown = 2

local LightColor = Color(255, 128, 48)
local Burning    = {}

do -- The server moves missiles by hand, once a tick. The game doesn't smooth that, it looks like they skip
	local Tick   = engine.TickInterval()
	local Settle = 3 -- seconds after launch until it's drawn where it really is

	-- What launched it is drawn a bit in the past like everything the game smooths, missiles aren't. At the speed of a jet that's
	-- tens of meters, so they'd show up far in front of their rack. They're held back as much at first and catch up from there
	local function HoldBack(Missile, Flight, Pos, Now)
		local Mount = Missile.Mount
		local Share = Mount and (Now - Mount.Time) / Settle or 1

		if Share >= 1 or not IsValid(Mount.Parent) then return end

		local Behind

		if Flight.Moved then
			local Carrier = Mount.Parent

			while IsValid(Carrier:GetParent()) do Carrier = Carrier:GetParent() end

			Behind = Pos + Carrier:GetPos() - Carrier:GetNetworkOrigin()
		else
			Behind = Mount.Parent:LocalToWorld(Mount.Pos) -- Let go, but it hasn't moved yet
		end

		Flight.Shown = LerpVector(math.ease.InOutQuad(Share), Behind, Flight.Shown)
	end

	--- Glides the missile from tick to tick. Call it every frame
	function ACF.SmoothFlight(Missile)
		local Flight = Missile.Flight

		-- GetPos gives the render origin back when there's one
		if Flight then Missile:SetRenderOrigin() end

		-- Still on its rack
		if IsValid(Missile:GetParent()) then
			local Mount = Missile.Mount or {}

			Mount.Parent   = Missile:GetParent()
			Mount.Pos      = Missile:GetLocalPos()
			Mount.Time     = CurTime()
			Missile.Mount  = Mount
			Missile.Flight = nil

			return
		end

		local Pos = Missile:GetPos()
		local Now = CurTime()

		if not Flight or Pos:DistToSqr(Flight.To) > 16000000 then
			Flight = { From = Pos, To = Pos, Shown = Pos, Time = Now, Span = Tick }
			Missile.Flight = Flight

			HoldBack(Missile, Flight, Pos, Now)
			Missile:SetRenderOrigin(Flight.Shown)

			return
		end

		if Pos ~= Flight.To then
			-- Ticks come in on whatever frame is next, these go by an even clock
			local Last = max(Flight.Time, Now - Tick * 4)

			Flight.Span  = max(math.Round((Now - Last) / Tick), 1) * Tick
			Flight.Time  = Lerp(0.1, Last + Flight.Span, Now)
			Flight.From  = Flight.To
			Flight.To    = Pos
			Flight.Moved = true
		end

		-- One tick behind, there's always somewhere to go then
		local Share = math.Clamp(1 + (Now - Tick - Flight.Time) / Flight.Span, -0.5, 1.6)

		Flight.Shown = Flight.From + (Flight.To - Flight.From) * Share
		HoldBack(Missile, Flight, Pos, Now)
		Missile:SetRenderOrigin(Flight.Shown)
	end
end

-- Model -> where its nozzle is
local Nozzles = {}

local function GetNozzle(Missile)
	local Model  = Missile:GetModel()
	local Nozzle = Nozzles[Model]

	if not Nozzle then
		local Index   = Missile:LookupAttachment("exhaust")
		local Exhaust = Index > 0 and Missile:GetAttachment(Index)

		Nozzle = Vector(Missile:OBBMins().x, 0, 0)

		if Exhaust then
			local Found = Missile:WorldToLocal(Exhaust.Pos)

			-- The attachment can still be where the missile was a frame ago
			if Found:Length() < Missile:BoundingRadius() * 1.5 then
				Nozzle         = Found
				Nozzles[Model] = Found
			end
		end
	end

	return (LocalToWorld(Nozzle, angle_zero, Missile.Flight and Missile.Flight.Shown or Missile:GetPos(), Missile:GetAngles()))
end

--- DriveEffects of the missile entities
function ACF.DriveMotor(Missile, Fx, Eye, Distance)
	local Size  = Missile:GetMotorSize()
	local Motor = Motors[Missile:GetMotorType()]
	local Power = 1

	if Size > 0 then
		Fx.Size, Fx.Lit = Size, CurTime()
	elseif Fx.Lit then
		Size  = Fx.Size
		Power = 1 - (CurTime() - Fx.Lit) / DieDown
	end

	if Size <= 0 or Power <= 0 or not Motor then
		Burning[Missile] = nil

		return false
	end

	local Pos = GetNozzle(Missile)
	local Out = -Missile:GetForward()
	local R   = Size * 0.26

	Burning[Missile] = { Pos = Pos, Out = Out, Radius = R, Power = Power, Frame = FrameNumber() }

	-- The flame goes first, then the smoke, the glow is last
	ACF.DriveFlame(Fx, "Flame", Missile, "Solid", Pos, Out, R, Power ^ 4, Eye, Distance)
	ACF.DriveHeat(Fx, "Heat", Pos + Out * R * 4, Out, R * 3, Power, Distance, 5000)
	ACF.DriveSmoke(Fx, "Smoke", "acf_missile_trail", Pos + Out * R * 9, Out, R, Motor.Tint, Motor.Smoke * Power ^ 3, true)

	local Sparks = Fx:Set("Sparks", Power == 1 and Distance < 5000 and "acf_rocket_sparks" or nil, Pos, Out)

	if Sparks then
		local Ang = Out:Angle()

		Sparks:SetControlPoint(0, Pos + Out * R * 2)
		Sparks:SetControlPointOrientation(0, Ang:Forward(), Ang:Right(), Ang:Up())
		Sparks:SetControlPoint(2, Vector(R, R, R))
	end

	ACF.RenderLight(Missile:EntIndex(), Size * 175 * Power, LightColor, Pos + Out * 40)

	return true
end

do -- Glare. Goes on last, the heat and the smoke would hide it
	local Glare = Material("acf/particles/motor_glare")
	local Halo  = Color(255, 132, 48, 150)
	local Core  = Color(255, 226, 180)

	-- Of the distance. It's too bright to ever get smaller than this
	local Smallest = 0.055

	hook.Add("PostDrawTranslucentRenderables", "ACF Missile Glare", function(_, Skybox, Skybox3D)
		if Skybox or Skybox3D then return end
		if not next(Burning) then return end

		local Eye   = EyePos()
		local Frame = FrameNumber() - 2

		render.SetMaterial(Glare)

		for Missile, Motor in pairs(Burning) do
			if Motor.Frame < Frame or not IsValid(Missile) then
				Burning[Missile] = nil
			else
				local To   = Eye - Motor.Pos
				local Far  = To:Length()
				-- The missile covers most of it from the front
				local Seen = 0.6 + 0.4 * To:Dot(Motor.Out) / Far
				local Wide = max(Motor.Radius * 18, Far * Smallest) * Seen * Motor.Power * math.Rand(0.92, 1.08)
				local Pos  = Motor.Pos + Motor.Out * min(Motor.Radius * 2, Far * 0.5)

				Halo.a = 150 * Motor.Power
				Core.a = 255 * Motor.Power

				render.DrawSprite(Pos, Wide * 1.7, Wide * 1.7, Halo)
				render.DrawSprite(Pos, Wide * 0.6, Wide * 0.6, Core)
			end
		end
	end)
end
