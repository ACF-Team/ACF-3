local ACF = ACF

local abs, max, min, Clamp, Round = math.abs, math.max, math.min, math.Clamp, math.Round

-- What the aircraft is doing, drawn on it in flight. One key goes through the views

local FORCES, STALL, CONTROLS = 1, 2, 4 -- bits of what's being shown, the same as on the server
local Views = {
	{ Mask = FORCES, Name = "FORCES" },
	{ Mask = STALL, Name = "STALL" },
	{ Mask = CONTROLS, Name = "CONTROLS" },
	{ Mask = FORCES + STALL + CONTROLS, Name = "EVERYTHING" },
}

local Stale     = 1    -- seconds without news before it stops drawing
local Smooth    = 12   -- how quick the drawn values follow the sent ones
local PerG      = 0.35 -- length of an arrow per g, as a share of the half span
local MaxLength = 2.5  -- half spans, no arrow goes further
local Least     = 0.02 -- g, anything weaker isn't worth an arrow
local Magnify   = 5    -- arrows of control surfaces are this much longer for their force, they'd be too short to see

local White  = Color(255, 255, 255)
local Grey   = Color(170, 170, 170)
local Black  = Color(0, 0, 0)
local Shade  = Color(0, 0, 0, 170)
local Blue   = Color(108, 184, 255)
local Red    = Color(255, 96, 87)
local Pink   = Color(255, 110, 230)
local Yellow = Color(255, 215, 60)
local Teal   = Color(90, 230, 210)
local Green  = Color(119, 255, 92)
local Orange = Color(255, 160, 50)

local Font = "ACF_FlightDiagnostics"

local function MakeFont()
	surface.CreateFont(Font, { font = "Arial", size = max(Round(ScrH() / 72), 13), weight = 700, antialias = true })
end

MakeFont()
hook.Add("OnScreenSizeChanged", "ACF_FlightDiagnosticsFont", MakeFont)

-- How close a strip is to stalling, 1 is there
local function StallColor(Near)
	if Near >= 1 then return Red end
	if Near >= 0.85 then return Orange end
	if Near >= 0.65 then return Yellow end

	return Green
end

return function(State)
	local View = 0
	local Layout -- where the wings' strips are
	local Data   -- what was sent last
	local Shown = {} -- drawn values, easing towards the sent ones

	net.Receive("ACF_Controller_DiagnosticWings", function()
		local New = { ID = net.ReadUInt(8), HalfSpan = 30 }

		for I = 1, net.ReadUInt(8) do
			local Chord = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
			local Span  = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
			local Half  = Span * (net.ReadFloat() * 0.48) -- a gap between them
			local Wing  = {}

			for J = 1, net.ReadUInt(10) do
				-- A strip lifts at a quarter of its chord
				local Pos, Length = net.ReadVector(), net.ReadFloat()
				local Front, Back = Pos + Chord * (Length * 0.25), Pos - Chord * (Length * 0.75)

				Wing[J] = { Front - Half, Front + Half, Back + Half, Back - Half }
				New.HalfSpan = max(New.HalfSpan, abs(Pos.y))
			end

			New[I] = Wing
		end

		Layout, Shown = New, {}
	end)

	local function ReadForces(New)
		New.Mass   = net.ReadFloat()
		New.COM    = net.ReadVector()
		New.Lift   = net.ReadVector() / 100
		New.Drag   = net.ReadVector() / 100
		New.Thrust = net.ReadVector() / 100
		New.Float  = net.ReadVector() / 100
		New.Wings  = {}

		for I = 1, #Layout do New.Wings[I] = { Force = net.ReadVector() / 100, Pos = net.ReadVector() } end
	end

	local function ReadSurfaces(New)
		New.Surfaces = {}

		for _ = 1, net.ReadUInt(6) do
			local Index = net.ReadUInt(MAX_EDICT_BITS)

			New.Surfaces[Index] = net.ReadVector() / 1000
		end
	end

	local function ReadStall(New)
		New.Near, New.Closest = {}, 0

		for I, Wing in ipairs(Layout) do
			local List = {}

			for J = 1, #Wing do
				local Near = net.ReadUInt(8)

				-- The ones at 255 are gone
				if Near < 255 then
					List[J] = Near / 100
					New.Closest = max(New.Closest, List[J])
				end
			end

			New.Near[I] = List
		end
	end

	local function ReadControls(New)
		New.Axes = {}
		if not net.ReadBool() then return end

		for I = 1, 3 do
			New.Axes[I] = {
				Has   = net.ReadBool(),
				Want  = net.ReadInt(10) / 100,
				Got   = net.ReadInt(10) / 100,
				Trim  = net.ReadInt(10) / 100,
				Short = net.ReadBool(),
			}
		end
	end

	net.Receive("ACF_Controller_Diagnostics", function()
		local ID, Mask = net.ReadUInt(8), net.ReadUInt(3)

		-- The wings changed and where they are now is still on its way
		if not Layout or Layout.ID ~= ID then return end

		local New = { Time = RealTime() }

		if bit.band(Mask, FORCES) ~= 0 then ReadForces(New) end
		if bit.band(Mask, FORCES + CONTROLS) ~= 0 then ReadSurfaces(New) end
		if bit.band(Mask, STALL) ~= 0 then ReadStall(New) end
		if bit.band(Mask, CONTROLS) ~= 0 then ReadControls(New) end

		Data = New
	end)

	local function SetView(New)
		View, Data, Shown = New, nil, {}

		if not IsValid(State.MyController) then return end

		net.Start("ACF_Controller_Diagnostics")
		net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
		net.WriteUInt(Views[New] and Views[New].Mask or 0, 3)
		net.SendToServer()
	end

	hook.Add("ACF_ControllerBindChanged", "ACFControllerDiagnostics", function(ActionID, Down)
		if ActionID ~= "Diagnostics" or not Down then return end

		if View > 0 or State.FlightAircraft(State.MyController) then SetView((View + 1) % (#Views + 1)) end
	end)

	local function GetAircraft()
		if View == 0 or not Data or not Layout or RealTime() - Data.Time > Stale then return end

		return IsValid(State.MyController) and State.FlightAircraft(State.MyController) or nil
	end

	-- News comes some 16 times a second, drawing it as it comes looks jumpy
	local function Ease(Key, Value)
		local Old = Shown[Key]
		local New = Value

		if Old then
			local Share = min(FrameTime() * Smooth, 1)

			New = isvector(Value) and LerpVector(Share, Old, Value) or Lerp(Share, Old, Value)
		end

		Shown[Key] = New

		return New
	end

	local StripColor = Color(0, 0, 0)

	-- The strips right over the wings, seen through the aircraft so the skin can't hide them
	hook.Add("PostDrawTranslucentRenderables", "ACF_FlightDiagnostics", function(Depth, Skybox, Skybox3D)
		if Depth or Skybox or Skybox3D then return end

		local Aircraft = GetAircraft()
		if not Aircraft or not Data.Near then return end

		local World = Matrix()
		World:SetTranslation(Aircraft:GetPos())
		World:SetAngles(Aircraft:GetAngles())

		render.SetColorMaterialIgnoreZ()
		cam.PushModelMatrix(World)

		for I, Wing in ipairs(Layout) do
			for J, Quad in ipairs(Wing) do
				local Near = Data.Near[I] and Data.Near[I][J]

				if Near then
					local Col = StallColor(Near)

					StripColor:SetUnpacked(Col.r, Col.g, Col.b, Near >= 1 and 170 or 90)
					render.DrawQuad(Quad[1], Quad[2], Quad[3], Quad[4], StripColor)
					render.DrawQuad(Quad[4], Quad[3], Quad[2], Quad[1], StripColor)
				end
			end
		end

		cam.PopModelMatrix()
	end)

	local function Write(Text, X, Y, Col, Align)
		return draw.SimpleTextOutlined(Text, Font, X, Y, Col, Align or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 1, Black)
	end

	-- From a point on the aircraft, Force in g's in its own frame
	local function DrawForce(Aircraft, Pos, Force, Col, Width, Name, Unit)
		local G = Force:Length()
		if G < Least then return end

		local Reach = Layout.HalfSpan
		local From  = Aircraft:LocalToWorld(Pos):ToScreen()
		local To    = Aircraft:LocalToWorld(Pos + Force * (min(G * PerG, MaxLength) * Reach / G)):ToScreen()

		if not From.visible or not To.visible then return end

		ACF.DrawThickLine(From, To, Width * Unit, Col)

		local DX, DY = To.x - From.x, To.y - From.y
		local Length = math.sqrt(DX * DX + DY * DY)

		if Length > 4 * Unit then
			local Size = Width * 2.2 * Unit

			DX, DY = DX / Length * Size, DY / Length * Size

			draw.NoTexture()
			surface.SetDrawColor(Col)
			surface.DrawPoly({
				{ x = To.x + DX * 1.6, y = To.y + DY * 1.6 },
				{ x = To.x - DY, y = To.y + DX },
				{ x = To.x + DY, y = To.y - DX },
			})
		end

		if Name then Write(("%s %.2f g"):format(Name, G), To.x + 10 * Unit, To.y, Col) end
	end

	-- What each control surface adds to the lift by being turned
	local function DrawSurfaces(Aircraft, Unit)
		for Index, Force in pairs(Data.Surfaces) do
			local Surface = Entity(Index)

			if IsValid(Surface) then
				local Pos = Aircraft:WorldToLocal(Surface:LocalToWorld(Surface:OBBCenter()))

				DrawForce(Aircraft, Pos, Ease("Surface" .. Index, Force * Magnify), Green, 2, nil, Unit)
			end
		end
	end

	local function DrawForces(Aircraft, Unit)
		for I, Wing in ipairs(Data.Wings) do
			DrawForce(Aircraft, Ease("Pos" .. I, Wing.Pos), Ease("Wing" .. I, Wing.Force), Blue, 2, nil, Unit)
		end

		local COM  = Ease("COM", Data.COM)
		local Down = Aircraft:WorldToLocal(Aircraft:GetPos() - vector_up)

		DrawForce(Aircraft, COM, Down, Yellow, 3, "Weight", Unit)
		DrawForce(Aircraft, COM, Ease("Float", Data.Float), Teal, 3, "Buoyancy", Unit)
		DrawForce(Aircraft, COM, Ease("Thrust", Data.Thrust), Pink, 3, "Thrust", Unit)
		DrawForce(Aircraft, COM, Ease("Drag", Data.Drag), Red, 3, "Drag", Unit)
		DrawForce(Aircraft, COM, Ease("Lift", Data.Lift), Blue, 4, "Lift", Unit)
	end

	-- The panel grows down a line at a time
	local X, Y, Line, Width

	local function AddRow(Name, Value, Col)
		Write(Name, X, Y, Col or White)
		Write(Value, X + Width, Y, Col or White, TEXT_ALIGN_RIGHT)

		Y = Y + Line
	end

	local function ForceRows(Real)
		local Lift, Drag, Thrust = Shown.Lift, Shown.Drag, Shown.Thrust
		if not Lift or not Drag or not Thrust then return 0 end

		if Real then
			local D, T  = Drag:Length(), Thrust:Length()
			local Spare = T - D

			AddRow("Weight", ("%.0f kg"):format(Data.Mass), Yellow)
			AddRow("Lift", ("%.2f g"):format(Lift:Length()), Blue)
			AddRow("Thrust", ("%.2f g"):format(T), Pink)
			AddRow("Drag", ("%.2f g"):format(D), Red)
			AddRow("Lift per drag", D > 0.005 and ("%.1f"):format(Lift:Length() / D) or "-", Grey)
			AddRow("Spare thrust", ("%+.2f g"):format(Spare), Spare >= 0 and Green or Orange)
		end

		return 6
	end

	local function SurfaceRows(Real)
		if Real then AddRow("Control surfaces", ("arrows x%d"):format(Magnify), Green) end

		return 1
	end

	local function StallRows(Real)
		if Real then
			AddRow("Closest to stalling", Data.Closest >= 1 and "STALLED" or ("%d%%"):format(Data.Closest * 100), StallColor(Data.Closest))
		end

		return 1
	end

	local AxisNames = { "Roll", "Pitch", "Yaw" }

	-- Right and nose up go to the right. In the aircraft's frame those are roll +, pitch - and yaw -
	local AxisSigns = { 1, -1, -1 }

	local function DrawBar(Axis, I, Unit)
		local Height = Line * 0.5
		local Middle = X + Width * 0.5
		local Half   = Width * 0.5
		local Sign   = AxisSigns[I]
		local Got    = Clamp(Ease("Got" .. I, Axis.Got) * Sign, -1, 1)
		local Trim   = Clamp(Ease("Trim" .. I, Axis.Trim) * Sign, -1, 1)
		local Col    = Axis.Short and Red or abs(Got) > 0.75 and Orange or Green

		surface.SetDrawColor(60, 60, 60, 220)
		surface.DrawRect(X, Y - Height * 0.5, Width, Height)
		surface.SetDrawColor(Col)
		surface.DrawRect(Middle + min(Got, 0) * Half, Y - Height * 0.5, abs(Got) * Half, Height)
		surface.SetDrawColor(White)
		surface.DrawRect(Middle, Y - Height * 0.5, 1, Height)

		-- What it takes just to keep it from turning by itself
		surface.SetDrawColor(Yellow)
		surface.DrawRect(Middle + Trim * Half - Unit, Y - Height * 0.5 - 3 * Unit, 3 * Unit, Height + 6 * Unit)

		Y = Y + Line
	end

	local function ControlRows(Real, Unit)
		if not Data.Axes[1] then
			if Real then AddRow("No control surfaces to show", "", Grey) end

			return 1
		end

		if Real then
			for _, I in ipairs({ 2, 1, 3 }) do
				local Axis = Data.Axes[I]

				if Axis.Has then
					AddRow(AxisNames[I], Axis.Short and "RUN OUT" or ("%d%%"):format(Round(abs(Axis.Got) * 100)), Axis.Short and Red or White)
					DrawBar(Axis, I, Unit)
				else
					AddRow(AxisNames[I], "NOTHING TO STEER IT", Red)
					Y = Y + Line
				end
			end

			AddRow("Yellow line: holding its trim", "", Yellow)
		end

		return 7
	end

	hook.Add("HUDPaint", "ACF_FlightDiagnostics", function()
		local Aircraft = GetAircraft()
		if not Aircraft then return end

		local Unit = ScrH() / 1080

		if Data.Lift then DrawForces(Aircraft, Unit) end
		if Data.Surfaces then DrawSurfaces(Aircraft, Unit) end

		Line, Width = 20 * Unit, 210 * Unit
		X = 30 * Unit

		local Sections = {}

		if Data.Lift then Sections[#Sections + 1] = ForceRows end
		if Data.Surfaces then Sections[#Sections + 1] = SurfaceRows end
		if Data.Near then Sections[#Sections + 1] = StallRows end
		if Data.Axes then Sections[#Sections + 1] = ControlRows end

		local Rows = 1
		for _, Section in ipairs(Sections) do Rows = Rows + Section(false, Unit) + 0.5 end

		local Top = ScrH() * 0.5 - Rows * Line * 0.5

		draw.RoundedBox(4, X - 10 * Unit, Top - Line, Width + 20 * Unit, Rows * Line + Line * 0.75, Shade)

		Y = Top - Line * 0.25
		AddRow(Views[View].Name, View .. " / " .. #Views, Grey)

		for _, Section in ipairs(Sections) do
			Y = Y + Line * 0.5
			Section(true, Unit)
		end
	end)

	-- A new seat starts with nothing shown
	return function()
		View, Layout, Data, Shown = 0, nil, nil, {}
	end
end
