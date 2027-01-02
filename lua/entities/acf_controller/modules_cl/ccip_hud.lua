local DrawLine   = surface.DrawLine
local DrawCircle = surface.DrawCircle
local DrawText   = draw.DrawText

local Stale  = 0.5 -- seconds without news before it's gone
local Settle = 14  -- how quick a small jump between two of them is smoothed out

return function(State)
	local WarnColor = Color(200, 0, 0)
	local Mark -- The last one sent

	local function ReadFloats()
		return Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
	end

	-- Where it lands with the aircraft where it is now: the same fall moved along with it, then back onto the slope it hit
	local function GetImpact(From, Aircraft)
		local Pos = Aircraft:GetPos()

		-- Shells go where the nose goes
		if From.IsGun then
			local ToHit = Aircraft:LocalToWorld(From.Way) - Pos
			local Steep = From.Normal:Dot(ToHit)
			local Far   = Steep < 0 and From.Normal:Dot(From.Hit - Pos) / Steep or 1

			return Pos + ToHit * math.Clamp(Far, 0.5, 2)
		end

		local Moved = Pos - From.Origin
		local Steep = From.Normal:Dot(From.Way)
		if Steep > -0.05 then return From.Hit end

		return From.Hit + Moved - From.Way * (From.Normal:Dot(Moved) / Steep)
	end

	local function GetJump(From)
		return From.Jump and From.Jump * math.exp((From.Received - CurTime()) * Settle) or vector_origin
	end

	net.Receive("ACF_Controller_CCIP", function()
		local Controller = Entity(net.ReadUInt(MAX_EDICT_BITS))

		if not net.ReadBool() or not IsValid(Controller) or Controller ~= State.MyController then Mark = nil return end

		local New = { Name = net.ReadString(), IsGun = net.ReadBool(), Time = net.ReadFloat(), Hit = ReadFloats(), Normal = ReadFloats(), Origin = ReadFloats(), Way = ReadFloats(), Received = CurTime() }

		-- Glides over small steps, but jumps when the ground does, like past a ridge
		local Aircraft = State.FlightAircraft(Controller)

		if Aircraft and Mark and Mark.Name == New.Name then
			local Impact = GetImpact(New, Aircraft)
			local Jump   = GetImpact(Mark, Aircraft) + GetJump(Mark) - Impact

			if Jump:Length() < Impact:Distance(Aircraft:GetPos()) * 0.1 then New.Jump = Jump end
		end

		Mark = New
	end)

	--- A circle where the picked weapon would land, with a line from where the aircraft is going
	function State.DrawCCIP(Controller, Aircraft, Col, Font, Scale)
		if not Mark or CurTime() - Mark.Received > Stale then return end

		local List   = State.GetFlightWeapons(Controller)
		local Weapon = List and List[List.Picked]
		if not Weapon or Weapon.Name ~= Mark.Name then return end

		local Pos    = Aircraft:GetPos()
		local Impact = GetImpact(Mark, Aircraft) + GetJump(Mark)
		local Range  = Impact:Distance(Pos)
		local Radius = 13 * Scale
		local Edge   = Radius * 3
		local W, H   = ScrW(), ScrH()

		local function OnScreen(P)
			return P.visible and P.x > Edge and P.x < W - Edge and P.y > Edge and P.y < H - Edge
		end

		if Weapon.Loaded == 0 then Col = WarnColor end

		surface.SetDrawColor(Col)

		local At      = Impact:ToScreen()
		local Path    = State.FlightPathVel and State.FlightPathVel:GetNormalized()
		local Towards = Path and (Pos + Path * Range):ToScreen()

		if OnScreen(At) then
			DrawCircle(At.x, At.y, Radius, Col)
			surface.DrawRect(At.x - 1, At.y - 1, 3, 3)

			if Mark.IsGun then
				for Side = -1, 1, 2 do
					DrawLine(At.x + Side * Radius, At.y, At.x + Side * Radius * 1.6, At.y)
					DrawLine(At.x, At.y + Side * Radius, At.x, At.y + Side * Radius * 1.6)
				end
			elseif Towards and Towards.visible then
				local X, Y   = Towards.x - At.x, Towards.y - At.y
				local Length = math.sqrt(X * X + Y * Y)

				if Length > Radius * 2.2 then
					X, Y = X / Length * Radius, Y / Length * Radius
					DrawLine(At.x + X, At.y + Y, Towards.x - X, Towards.y - Y)
				end
			end
		elseif Towards and OnScreen(Towards) and not Mark.IsGun then
			-- Out of view: a dashed line that way, up to the edge of the screen
			local Way = (Impact - Pos) / Range
			local Seen, Hidden = 0, 1

			for _ = 1, 9 do
				local Middle = (Seen + Hidden) / 2

				if OnScreen((Pos + LerpVector(Middle, Path, Way) * Range):ToScreen()) then Seen = Middle else Hidden = Middle end
			end

			At = (Pos + LerpVector(Seen, Path, Way) * Range):ToScreen()

			local X, Y   = At.x - Towards.x, At.y - Towards.y
			local Length = math.sqrt(X * X + Y * Y)
			if Length < Radius then return end

			X, Y = X / Length, Y / Length

			for Dash = Radius, Length - Radius, Radius * 1.6 do
				DrawLine(Towards.x + X * Dash, Towards.y + Y * Dash, Towards.x + X * (Dash + Radius * 0.8), Towards.y + Y * (Dash + Radius * 0.8))
			end

			X, Y = X * Radius, Y * Radius
			DrawLine(At.x, At.y, At.x - X - Y * 0.6, At.y - Y + X * 0.6)
			DrawLine(At.x, At.y, At.x - X + Y * 0.6, At.y - Y - X * 0.6)
		else
			return
		end

		local Left = At.x + Radius * (Mark.IsGun and 2.1 or 1.7)

		DrawText(("%d m"):format(math.Round(Range * 0.0254 * Controller:GetMapScale(), -1)), Font, Left, At.y - 14 * Scale, Col, TEXT_ALIGN_LEFT)
		DrawText(Weapon.Loaded == 0 and "EMPTY" or ("%.1f S"):format(Mark.Time), Font, Left, At.y, Col, TEXT_ALIGN_LEFT)
	end

	return function() Mark = nil end
end
