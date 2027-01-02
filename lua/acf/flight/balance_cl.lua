local ACF = ACF

-- Center of mass, lift and thrust of the aircraft you're looking at while building

local Enabled = CreateClientConVar("acf_aircraft_balance", 1, true, false, "Draws the center of mass, lift and thrust of aircraft you look at with the physgun or an ACF tool.", 0, 1)

local MaxDistance = 2048 -- inches
local PollEvery   = 0.5  -- seconds
local KeepFor     = 0.4  -- gaps between the parts would make it blink
local FadeTime    = 0.2
local Font        = "ACF_Title"

local Black  = Color(0, 0, 0)
local White  = Color(255, 255, 255)
local Yellow = Color(255, 215, 60)
local Blue   = Color(108, 184, 255)
local Teal   = Color(90, 230, 210)
local Pink   = Color(255, 110, 230)
local Levels = { [0] = Color(119, 255, 92), Color(255, 160, 50), Color(255, 96, 87) }

local Target, LastLook, NextPoll, Fade = nil, 0, 0, 0

local function ReadMarker()
	if not net.ReadBool() then return end

	return { Point = net.ReadVector(), Foot = net.ReadVector(), Dir = net.ReadNormal(), Level = net.ReadUInt(2) }
end

net.Receive("ACF_FlightBalance", function()
	local Base = ACF.ReadEntity()
	if not Base then return end

	local Data = {
		Mass   = net.ReadFloat(),
		COM    = net.ReadVector(),
		Lift   = ReadMarker(),
		Hover  = ReadMarker(),
		Thrust = ReadMarker(),
	}

	if net.ReadBool() then
		Data.Empty, Data.Full = net.ReadVector(), net.ReadVector()
		Data.EmptyLevel, Data.FullLevel = net.ReadUInt(2), net.ReadUInt(2)
	end

	Data.Received = RealTime()
	Base.ACF_Balance = Data
end)

local function IsBuilding(Player)
	if Player:InVehicle() then return false end

	local Weapon = Player:GetActiveWeapon()
	if not IsValid(Weapon) then return false end

	local Class = Weapon:GetClass()

	return Class == "weapon_physgun" or Class == "gmod_tool" and string.StartsWith(Weapon:GetMode() or "", "acf")
end

-- The baseplate is usually buried in the aircraft, any part of it will do
local function GetAircraft(Player)
	local Trace  = Player:GetEyeTrace()
	local Entity = Trace.Entity

	if not IsValid(Entity) or Trace.StartPos:DistToSqr(Trace.HitPos) > MaxDistance * MaxDistance then return end

	while IsValid(Entity:GetParent()) do Entity = Entity:GetParent() end

	return Entity:GetNW2Bool("ACF_Aircraft", false) and Entity or nil
end

local function DrawThickLine(A, B, Width, Col)
	local DX, DY = B.x - A.x, B.y - A.y
	local Length = math.sqrt(DX * DX + DY * DY)
	local Turn   = -math.deg(math.atan2(DY, DX))
	local X, Y   = (A.x + B.x) * 0.5, (A.y + B.y) * 0.5

	draw.NoTexture()
	surface.SetDrawColor(Black)
	surface.DrawTexturedRectRotated(X, Y, Length + 2, Width + 2, Turn)
	surface.SetDrawColor(Col)
	surface.DrawTexturedRectRotated(X, Y, Length, Width, Turn)
end

-- Part of a circle, in degrees
local function DrawPie(X, Y, Radius, From, To, Col)
	local Points = { { x = X, y = Y } }

	for I = 0, 24 do
		local A = math.rad(From + (To - From) * I / 24)

		Points[#Points + 1] = { x = X + math.cos(A) * Radius, y = Y + math.sin(A) * Radius }
	end

	draw.NoTexture()
	surface.SetDrawColor(Col)
	surface.DrawPoly(Points)
end

local function DrawArrow(A, B, Col)
	local DX, DY = B.x - A.x, B.y - A.y
	local Length = math.sqrt(DX * DX + DY * DY)
	if Length < 1 then return end -- pointing at the camera

	DX, DY = DX / Length, DY / Length

	local X0, Y0 = A.x + DX * 10, A.y + DY * 10
	local X1, Y1 = A.x + DX * 34, A.y + DY * 34

	DrawThickLine({ x = X0, y = Y0 }, { x = X1, y = Y1 }, 3, Col)

	local function Head(Grow, HeadCol)
		surface.SetDrawColor(HeadCol)
		surface.DrawPoly({
			{ x = X1 + DX * (11 + Grow * 1.5), y = Y1 + DY * (11 + Grow * 1.5) },
			{ x = X1 - DY * (7 + Grow) - DX * Grow, y = Y1 + DX * (7 + Grow) - DY * Grow },
			{ x = X1 + DY * (7 + Grow) - DX * Grow, y = Y1 - DX * (7 + Grow) - DY * Grow },
		})
	end

	Head(1, Black)
	Head(0, Col)
end

-- The diagnostics draw with these too
ACF.DrawThickLine = DrawThickLine

local function DrawText(Text, X, Y, Col)
	draw.SimpleTextOutlined(Text, Font, X, Y, Col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Black)
end

local function DrawMassIcon(X, Y)
	DrawPie(X, Y, 11, 0, 360, Black)

	for I = 0, 3 do DrawPie(X, Y, 9, I * 90, I * 90 + 90, I % 2 == 0 and Yellow or Black) end
end

local function Project(Base, Local)
	return Base:LocalToWorld(Local):ToScreen()
end

local function DescribeOffset(Offset)
	local Text = string.format("%.1f in %s heavy", math.abs(Offset.x), Offset.x >= 0 and "nose" or "tail")

	if math.abs(Offset.y) >= 0.5 then
		Text = Text .. string.format(", %.1f in %s heavy", math.abs(Offset.y), Offset.y > 0 and "left" or "right")
	end

	return Text
end

local function DrawMarker(Base, Marker, Name, Col, NameY)
	local Point, Foot = Project(Base, Marker.Point), Project(Base, Marker.Foot)
	if not Point.visible then return end

	if Foot.visible then DrawThickLine(Point, Foot, 1, Col) end

	DrawArrow(Point, Project(Base, Marker.Point + Marker.Dir * 24), Col)
	DrawPie(Point.x, Point.y, 9, 0, 360, Black)
	DrawPie(Point.x, Point.y, 7, 0, 360, Col)
	DrawText(Name, Point.x, Point.y - NameY, Col)
end

local function DrawLift(Base, Marker, Name, Col, Mass)
	DrawMarker(Base, Marker, Name, Col, 58) -- over the arrow

	local Foot = Project(Base, Marker.Foot)

	if Foot.visible and Mass.visible then DrawThickLine(Foot, Mass, 4, Levels[Marker.Level]) end
end

local function DescribeThrust(Offset)
	local Text = ""

	if math.abs(Offset.z) >= 1 then Text = string.format("%.1f in %s", math.abs(Offset.z), Offset.z > 0 and "high" or "low") end

	if math.abs(Offset.y) >= 1 then
		Text = Text .. string.format("%s%.1f in %s", Text ~= "" and ", " or "", math.abs(Offset.y), Offset.y > 0 and "left" or "right")
	end

	return Text ~= "" and "Thrust " .. Text or nil
end

local function DrawFuel(Base, Data)
	if not Data.Empty or Data.Empty:DistToSqr(Data.Full) < 0.25 then return end

	local Empty, Full = Project(Base, Data.Empty), Project(Base, Data.Full)
	if not Empty.visible or not Full.visible then return end

	DrawThickLine(Empty, Full, 2, White)

	for _, End in ipairs({ { Empty, Data.EmptyLevel, "Empty" }, { Full, Data.FullLevel, "Full" } }) do
		local At = End[1]

		DrawPie(At.x, At.y, 5, 0, 360, Black)
		DrawPie(At.x, At.y, 4, 0, 360, Levels[End[2]])

		if math.Distance(Empty.x, Empty.y, Full.x, Full.y) > 60 then DrawText(End[3], At.x, At.y - 21, White) end
	end
end

local function DrawBalance(Base, Data)
	local COM  = Data.COM
	local Mass = Project(Base, COM)
	local Lift, Hover, Thrust = Data.Lift, Data.Hover, Data.Thrust

	-- Its name goes on the side away from the text under the center of mass
	if Thrust then DrawMarker(Base, Thrust, "Thrust", Pink, Project(Base, Thrust.Point).y > Mass.y and -20 or 20) end
	if Lift then DrawLift(Base, Lift, "Lift", Blue, Mass) end
	if Hover then DrawLift(Base, Hover, Lift and "Hover Lift" or "Lift", Teal, Mass) end

	DrawFuel(Base, Data)

	if not Mass.visible then return end

	DrawMassIcon(Mass.x, Mass.y)

	local Y = Mass.y + 4

	local function AddLine(Text, Col)
		Y = Y + 18
		DrawText(Text, Mass.x, Y, Col)
	end

	AddLine(string.format("%d kg", math.Round(Data.Mass)), Yellow)

	if Lift then AddLine((Hover and "Lift: " or "") .. DescribeOffset(COM - Lift.Foot), Levels[Lift.Level]) end
	if Hover then AddLine((Lift and "Hover: " or "") .. DescribeOffset(COM - Hover.Foot), Levels[Hover.Level]) end

	local Offset = Thrust and DescribeThrust(Thrust.Foot - COM)

	if Offset then AddLine(Offset, Pink) end
end

-- Under the info bubble
hook.Add("HUDPaintBackground", "ACF_FlightBalance", function()
	if not Enabled:GetBool() then return end

	local Player = LocalPlayer()
	local Now    = RealTime()

	if not IsBuilding(Player) then
		Target, Fade = nil, 0
		return
	end

	local Looked = GetAircraft(Player)

	if Looked then
		if Looked ~= Target then Target, NextPoll = Looked, 0 end

		LastLook = Now
	end

	if not IsValid(Target) then return end

	local Seen = Now - LastLook < KeepFor

	Fade = math.Approach(Fade, Seen and 1 or 0, FrameTime() / FadeTime)

	if Fade == 0 and not Seen then
		Target = nil
		return
	end

	if Seen and NextPoll < Now then
		NextPoll = Now + PollEvery

		net.Start("ACF_FlightBalance")
			ACF.WriteEntity(Target)
		net.SendToServer()
	end

	local Data = Target.ACF_Balance
	if not Data or Now - Data.Received > PollEvery * 4 then return end

	local Alpha = surface.GetAlphaMultiplier()

	surface.SetAlphaMultiplier(Alpha * Fade)
	DrawBalance(Target, Data)
	surface.SetAlphaMultiplier(Alpha)
end)
