include("shared.lua")

-- HUD markers of what the player's radio receives, drawn more precisely the newer the radio
local ACF      = ACF
local Show     = CreateClientConVar("acf_radio_hud", "1", true, false, "Whether datalink markers are drawn.", 0, 1)
local Pictures = {} -- Radio entity index -> the last picture it sent
local Kinds    = { [0] = "Friendly", "Callout", "Contraption", "Missile", "Player" }
local Colors   = { Friendly = Color(90, 200, 255), Callout = Color(255, 210, 70), Contraption = Color(255, 90, 70), Missile = Color(255, 90, 70), Player = Color(255, 90, 70) }
local Short    = { Contraption = "TGT", Missile = "MSL" } -- Labels of sensor contacts
local Trail    = 4 -- Past positions a generation 1 radio remembers of each friendly
local Margin   = 60 -- Pixels the arrows to off-screen markers keep from the screen's edge
local Sounds   = CreateClientConVar("acf_radio_sounds", "1", true, false, "Whether datalink audio cues are played.", 0, 1)
local Heard    = {} -- Entry ID -> when it was last received
local Forget   = 5 -- Seconds past an update before something that returns counts as new again
local Cues     = {
	Friendly    = "buttons/button14.wav",            -- A friendly joined the link
	Callout     = "npc/overwatch/radiovoice/on3.wav", -- A callout, heard as a radio keying up
	Contraption = "buttons/blip1.wav",               -- A new sensor contact
	Player      = "buttons/blip1.wav",
	Missile     = "npc/attack_helicopter/aheli_megabomb_siren1.wav", -- A new missile contact
}

--- @return number # Squared distance to the radio, huge while the client doesn't have it
local function GetDistance(Index)
	local Radio = Entity(Index)

	return IsValid(Radio) and Radio:GetPos():DistToSqr(LocalPlayer():EyePos()) or math.huge
end

--- @return table|nil # The picture of the newest generation still being sent, the closest radio's among those
local function GetPicture()
	local Best, Distance

	for Index, Picture in pairs(Pictures) do
		if CurTime() - Picture.Time > Picture.Interval + 0.5 then
			Pictures[Index] = nil
			continue
		end

		local Away = GetDistance(Index)

		if not Best or Picture.Generation > Best.Generation or Picture.Generation == Best.Generation and Away < Distance then
			Best, Distance = Picture, Away
		end
	end

	return Best
end

-- One sound per kind of news, only for the picture the HUD shows
local function PlayCues(Picture)
	if not Sounds:GetBool() or GetPicture() ~= Picture then return end

	local Now, Played = CurTime(), {}

	for _, Entry in ipairs(Picture.Entries) do
		local Last  = Heard[Entry.ID]
		local Sound = Cues[Entry.Type]

		Heard[Entry.ID] = Now

		if (Last and Now - Last < Picture.Interval + Forget) or Played[Sound] then continue end

		Played[Sound] = true
		surface.PlaySound(Sound)
	end
end

local function ReadVector()
	return Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
end

net.Receive("ACF_Radio_Picture", function()
	local Index   = net.ReadUInt(MAX_EDICT_BITS)
	local Old     = Pictures[Index]
	local Picture = { Generation = net.ReadUInt(2), Interval = net.ReadFloat(), Time = CurTime(), Entries = {}, Trails = {} }

	for I = 1, net.ReadUInt(6) do
		local Entry = { ID = net.ReadInt(32), Type = Kinds[net.ReadUInt(3)], IRST = net.ReadBool(), Position = ReadVector(), Velocity = ReadVector(), Error = net.ReadUInt(12), Age = net.ReadFloat(), Sender = net.ReadString() }

		Picture.Entries[I] = Entry

		if Picture.Generation == 1 and Entry.Type == "Friendly" then
			local Points = Old and Old.Trails[Entry.ID] or {}

			table.insert(Points, 1, Entry.Position)
			Points[Trail + 1] = nil
			Picture.Trails[Entry.ID] = Points
		end
	end

	Pictures[Index] = Picture

	PlayCues(Picture)
end)

local function DrawLine(From, To)
	local A, B = From:ToScreen(), To:ToScreen()

	if A.visible and B.visible then surface.DrawLine(A.x, A.y, B.x, B.y) end
end

-- A flat circle in the world, showing the area a position is somewhere within
local function DrawArea(Center, Radius)
	local Last = Center + Vector(Radius, 0, 0)

	for I = 1, 32 do
		local Angle = I / 32 * math.pi * 2
		local Point = Center + Vector(math.cos(Angle) * Radius, math.sin(Angle) * Radius, 0)

		DrawLine(Last, Point)
		Last = Point
	end
end

local function DrawSymbol(Entry, X, Y)
	local S = 8

	if Entry.Type == "Friendly" then
		surface.DrawCircle(X, Y, S, surface.GetDrawColor())
	elseif Entry.Type == "Callout" then
		surface.DrawLine(X - S, Y, X + S, Y)
		surface.DrawLine(X, Y - S, X, Y + S)
	elseif Entry.IRST then
		surface.DrawOutlinedRect(X - S, Y - S, S * 2, S * 2)
	else
		surface.DrawLine(X - S, Y, X, Y - S)
		surface.DrawLine(X, Y - S, X + S, Y)
		surface.DrawLine(X + S, Y, X, Y + S)
		surface.DrawLine(X, Y + S, X - S, Y)
	end
end

-- An arrow at the screen's edge pointing the way to turn, with the distance inside it
local function DrawArrow(Position, Detail, Color)
	local Offset = WorldToLocal(Position, angle_zero, EyePos(), EyeAngles())
	local X, Y   = -Offset.y, -Offset.z

	if math.abs(X) + math.abs(Y) < 1 then X, Y = 0, 1 end -- Straight behind

	local Length = math.sqrt(X * X + Y * Y)

	X, Y = X / Length, Y / Length

	local HalfW, HalfH = ScrW() * 0.5, ScrH() * 0.5
	local Reach = math.min((HalfW - Margin) / math.max(math.abs(X), 0.001), (HalfH - Margin) / math.max(math.abs(Y), 0.001))
	local PX, PY = HalfW + X * Reach, HalfH + Y * Reach

	draw.NoTexture()
	surface.DrawPoly({
		{ x = PX + X * 14, y = PY + Y * 14 },
		{ x = PX - X * 6 - Y * 9, y = PY - Y * 6 + X * 9 },
		{ x = PX - X * 6 + Y * 9, y = PY - Y * 6 - X * 9 },
	})

	draw.SimpleTextOutlined(Detail, "DermaDefault", PX - X * 30, PY - Y * 22, Color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, ColorAlpha(color_black, Color.a))
end

hook.Add("HUDPaint", "ACF Radio Markers", function()
	if not Show:GetBool() then return end

	local Picture = GetPicture()

	if not Picture then return end

	local Generation = Picture.Generation
	local Elapsed    = CurTime() - Picture.Time
	local Fresh      = 1 - math.min(Elapsed / Picture.Interval, 1) * 0.6 -- Slow links visibly fade until their next update
	local Eye        = LocalPlayer():EyePos()
	local Width      = ScrW()
	local Height     = ScrH()

	for _, Entry in ipairs(Picture.Entries) do
		local Position = Entry.Position + Entry.Velocity * Elapsed -- Moves between updates, the velocity being zero below generation 2
		local Color    = Colors[Entry.Type]
		local Alpha    = Generation >= 2 and 255 or 255 * Fresh

		surface.SetDrawColor(Color.r, Color.g, Color.b, Alpha)

		if Entry.Error > 0 then DrawArea(Position, Entry.Error) end

		local Points = Picture.Trails[Entry.ID]

		if Points then
			for I = 2, #Points do DrawLine(Points[I - 1], Points[I]) end
		end

		local Screen = Position:ToScreen()
		local Coarse = Generation == 0
		local Range  = Eye:Distance(Position) / ACF.MeterToInch

		-- A voice call only places things to the nearest hundred meters
		Range = Coarse and math.max(math.Round(Range, -2), 100) or math.Round(Range)

		local Detail = (Coarse and "~" or "") .. Range .. " m"
		local Faded  = ColorAlpha(Color, Alpha)

		if not Screen.visible or Screen.x < Margin or Screen.x > Width - Margin or Screen.y < Margin or Screen.y > Height - Margin then
			DrawArrow(Position, Detail, Faded)
			continue
		end

		if not Coarse then DrawSymbol(Entry, Screen.x, Screen.y) end

		if not Entry.Velocity:IsZero() then
			DrawLine(Position, Position + Entry.Velocity) -- Where it is a second from now
		end

		local Named  = Entry.Type == "Friendly" or Entry.Type == "Callout"
		local Name   = Named and Entry.Sender or (Entry.IRST and "IRST " or "") .. (Short[Entry.Type] or Entry.Type)

		if Entry.Type == "Callout" then Detail = Detail .. ", " .. math.floor(Entry.Age + Elapsed) .. " s ago" end

		draw.SimpleTextOutlined(Name, "DermaDefaultBold", Screen.x, Screen.y + 10, Faded, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, ColorAlpha(color_black, Alpha))
		draw.SimpleTextOutlined(Detail, "DermaDefault", Screen.x, Screen.y + 24, Faded, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, 1, ColorAlpha(color_black, Alpha))
	end
end)
