local SetDrawColor = surface.SetDrawColor
local DrawRect = surface.DrawRect
local DrawLine = surface.DrawLine
local DrawOutlinedRect = surface.DrawOutlinedRect
local DrawCircle = surface.DrawCircle
local DrawText = draw.DrawText
local Round = math.Round

return function(State)
	local Warnings   = { "STALL", "OVERLOAD" }
	local GearStates = { [0] = "UP", [1] = "MOVING", [2] = "DOWN" }
	local FlapStates = { [0] = "UP", [1] = "TAKEOFF", [2] = "LANDING" }
	local WarnColor  = Color(200, 0, 0, 255)

	-- The aircraft we're flying, nil when not
	function State.FlightAircraft(Controller)
		if not Controller:GetNWBool("AHS_Flight", false) then return end

		local Pod  = LocalPlayer():GetVehicle()
		local Base = IsValid(Pod) and Pod:GetParent()

		return IsValid(Base) and Base or nil
	end

	-- Where it's really going, from how far it moved since last frame, smoothed. The client has no physics for it to ask
	local function FlightPath(Aircraft)
		local Pos, Now = Aircraft:GetPos(), RealTime()
		local Last = State.FlightPathLast

		State.FlightPathLast = { Aircraft, Pos, Now }

		if not Last or Last[1] ~= Aircraft then State.FlightPathVel = nil return end

		local Dt = Now - Last[3]
		if Dt <= 0 then return State.FlightPathVel end

		local Vel = (Pos - Last[2]) / Dt
		local Old = State.FlightPathVel

		State.FlightPathVel = Old and LerpVector(math.min(Dt * 10, 1), Old, Vel) or Vel

		return State.FlightPathVel
	end

	-- Screen position of a world direction, seen from the camera so it lines up with the real horizon
	local function Project(Dir)
		return (EyePos() + Dir * 50000):ToScreen()
	end

	-- Climb and dive rungs every 5 degrees: solid above the horizon, dashed below, end ticks pointing at the horizon
	local function PitchLadder(Yaw, AnchorX, Col, Font, Scale)
		local Top, Bottom = ScrH() / 2 - 135 * Scale, ScrH() / 2 + 150 * Scale

		for Pitch = -85, 85, 5 do
			local C = Project(Angle(-Pitch, Yaw, 0):Forward())
			if not C.visible or C.y < Top or C.y > Bottom or math.abs(C.x - AnchorX) > 230 * Scale then continue end

			local Side = Project(Angle(-Pitch, Yaw - 1, 0):Forward())
			local RX, RY = Side.x - C.x, Side.y - C.y
			local Len = math.sqrt(RX * RX + RY * RY)
			if Len == 0 then continue end

			RX, RY = RX / Len, RY / Len

			-- U is along the rung, V is towards the ground
			local function Line(U1, V1, U2, V2)
				DrawLine(C.x + (RX * U1 - RY * V1) * Scale, C.y + (RY * U1 + RX * V1) * Scale, C.x + (RX * U2 - RY * V2) * Scale, C.y + (RY * U2 + RX * V2) * Scale)
			end

			SetDrawColor(Col)

			for S = -1, 1, 2 do
				if Pitch == 0 then
					Line(S * 40, 0, S * 210, 0)
				else
					if Pitch > 0 then
						Line(S * 40, 0, S * 100, 0)
					else
						for U = 40, 88, 24 do Line(S * U, 0, S * (U + 12), 0) end
					end

					Line(S * 100, 0, S * 100, Pitch > 0 and 8 or -8)
					DrawText(math.abs(Pitch), Font, C.x + RX * S * 116 * Scale, C.y + RY * S * 116 * Scale - 7 * Scale, Col, TEXT_ALIGN_CENTER)
				end
			end
		end
	end

	-- Compass strip with the current heading boxed under it. World yaw 90 is north
	local function HeadingTape(Yaw, x, y, Col, Font, Scale)
		local Heading = (90 - Yaw) % 360

		SetDrawColor(Col)

		for Mark = math.ceil((Heading - 30) / 5) * 5, Heading + 30, 5 do
			local X = x + (Mark - Heading) * 5 * Scale
			local Major = Mark % 10 == 0

			DrawRect(X, y - (Major and 8 or 4) * Scale, 1, (Major and 8 or 4) * Scale)

			if Major then DrawText(("%02d"):format(Mark % 360 / 10), Font, X, y - 23 * Scale, Col, TEXT_ALIGN_CENTER) end
		end

		DrawOutlinedRect(x - 18 * Scale, y + 3 * Scale, 36 * Scale, 17 * Scale)
		DrawText(("%03d"):format(Round(Heading) % 360), Font, x, y + 5 * Scale, Col, TEXT_ALIGN_CENTER)
	end

	-- Moving scale with the current value boxed in the middle. Out is -1 for the left tape, 1 for the right one
	local function Tape(Value, Step, Major, PerUnit, Out, x, y, Col, Font, Scale)
		local Span  = 110 * Scale
		local Range = Span / (PerUnit * Scale)
		local Align = Out < 0 and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT
		local Floor = Out < 0 and 0 or -math.huge -- Altitude goes below sea level, speed has no negatives

		SetDrawColor(Col)

		for Mark = math.ceil((Value - Range) / Step) * Step, Value + Range, Step do
			local Y = y - (Mark - Value) * PerUnit * Scale
			if Mark < Floor or math.abs(Y - y) < 12 * Scale then continue end

			local Long = Mark % Major == 0
			local Size = (Long and 12 or 6) * Scale

			DrawRect(Out < 0 and x - Size or x, Y, Size, 1)

			if Long then DrawText(Mark + 0, Font, x + Out * 16 * Scale, Y - 7 * Scale, Col, Align) end
		end

		DrawRect(Out < 0 and x - 6 * Scale or x, y, 6 * Scale, 1)
		DrawOutlinedRect(Out < 0 and x - 62 * Scale or x + 10 * Scale, y - 10 * Scale, 52 * Scale, 20 * Scale)
		DrawText(Value, Font, x + Out * 16 * Scale, y - 7 * Scale, Col, Align)
	end

	-- Ground pointer on an arc under the aim point
	local function BankScale(Roll, x, y, Col, Scale)
		local R = 170 * Scale

		SetDrawColor(Col)

		for _, Mark in ipairs({ -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60 }) do
			local S, C = math.sin(math.rad(Mark)), math.cos(math.rad(Mark))
			local Size = (Mark % 30 == 0 and 12 or 6) * Scale

			DrawLine(x + S * R, y + C * R, x + S * (R + Size), y + C * (R + Size))
		end

		local A = math.rad(math.Clamp(Roll, -60, 60))
		local S, C = math.sin(A), math.cos(A)
		local TipX, TipY = x + S * (R - 2 * Scale), y + C * (R - 2 * Scale)
		local BaseX, BaseY = x + S * (R - 14 * Scale), y + C * (R - 14 * Scale)
		local WX, WY = C * 6 * Scale, -S * 6 * Scale

		DrawLine(TipX, TipY, BaseX + WX, BaseY + WY)
		DrawLine(BaseX + WX, BaseY + WY, BaseX - WX, BaseY - WY)
		DrawLine(BaseX - WX, BaseY - WY, TipX, TipY)
	end

	-- The whole flying HUD, the same over every HUD style
	function State.DrawFlightHUD(Controller, Aircraft, Col, Font, Scale)
		local x, y = ScrW() / 2, ScrH() / 2
		local Angles = Aircraft:GetAngles()

		-- Below walking pace there's no path worth showing
		local PathVel = FlightPath(Aircraft)
		if PathVel and PathVel:LengthSqr() < 200 * 200 then PathVel = nil end

		local AoA
		if PathVel then
			local Local = Aircraft:WorldToLocal(Aircraft:GetPos() + PathVel)
			AoA = math.deg(math.atan2(-Local.z, Local.x))
		end

		-- Gun cross where the nose and its guns point
		local Nose = (Aircraft:GetPos() + Aircraft:GetForward() * 50000):ToScreen()
		local Path = PathVel and Project(PathVel:GetNormalized())
		local Anchor = Path and Path.visible and Path or Nose

		-- The ladder sits under wherever it's going, like the real ones
		PitchLadder(PathVel and PathVel:Angle().y or Angles.y, Anchor.x, Col, Font, Scale)

		SetDrawColor(Col)

		if Nose.visible then
			local Gap, Arm = 4 * Scale, 12 * Scale

			DrawRect(Nose.x - Gap - Arm, Nose.y, Arm, 1)
			DrawRect(Nose.x + Gap, Nose.y, Arm, 1)
			DrawRect(Nose.x, Nose.y - Gap - Arm, 1, Arm)
			DrawRect(Nose.x, Nose.y + Gap, 1, Arm)
		end

		-- Flight path marker: a ring with wings and a tail
		if Path and Path.visible then
			local r = 7 * Scale

			DrawCircle(Path.x, Path.y, r, Col)
			DrawRect(Path.x - r - 10 * Scale, Path.y, 10 * Scale, 1)
			DrawRect(Path.x + r, Path.y, 10 * Scale, 1)
			DrawRect(Path.x, Path.y - r - 7 * Scale, 1, 7 * Scale)
		end

		local Feet = Controller:GetAltitudeUnit() == 1
		local Left, Right = x - 260 * Scale, x + 260 * Scale

		HeadingTape(Angles.y, x, y - 170 * Scale, Col, Font, Scale)
		Tape(Controller:GetNWInt("AHS_IAS"), 10, 50, 1.5, -1, Left, y, Col, Font, Scale)
		Tape(Controller:GetNWInt("AHS_Alt"), Feet and 50 or 20, Feet and 200 or 100, Feet and 0.3 or 0.75, 1, Right, y, Col, Font, Scale)
		BankScale(Angles.r, x, y, Col, Scale)

		DrawText(Controller:GetSpeedUnitInfo().Name, Font, Left, y - 128 * Scale, Col, TEXT_ALIGN_RIGHT)
		DrawText(Feet and "FT MSL" or "M MSL", Font, Right, y - 128 * Scale, Col, TEXT_ALIGN_LEFT)

		DrawText(("MACH %.2f"):format(Controller:GetNWFloat("AHS_Mach")), Font, Left, y - 166 * Scale, Col, TEXT_ALIGN_RIGHT)
		DrawText(("G %.1f"):format(Controller:GetNWFloat("AHS_G")), Font, Left, y - 148 * Scale, Col, TEXT_ALIGN_RIGHT)
		DrawText(AoA and ("AOA %.1f"):format(AoA) or "AOA -", Font, Left, y + 120 * Scale, Col, TEXT_ALIGN_RIGHT)
		DrawText("THR " .. Controller:GetNWInt("AHS_Throttle") .. "%", Font, Left, y + 138 * Scale, Col, TEXT_ALIGN_RIGHT)

		local FuelUnit = Controller:GetFuelUnit() == 0 and " L" or " G"
		DrawText("FUEL " .. Controller:GetNWFloat("AHS_Fuel") .. FuelUnit, Font, Left, y + 156 * Scale, Col, TEXT_ALIGN_RIGHT)

		local Climb = Controller:GetNWFloat("AHS_VS")
		DrawText(Feet and ("VS %+d FPM"):format(math.Round(Climb * 196.85, -1)) or ("VS %+.1f M/S"):format(Climb), Font, Right + 70 * Scale, y - 7 * Scale, Col, TEXT_ALIGN_LEFT)

		local Gear = GearStates[Controller:GetNWInt("AHS_LandingGear", -1)]
		if Gear then DrawText("GEAR " .. Gear, Font, Right, y + 120 * Scale, Col, TEXT_ALIGN_LEFT) end

		local Step, Steps = Controller:GetNWInt("AHS_Flaps", -1), Controller:GetNWInt("AHS_FlapSteps", 2)
		local Flaps = Step > 0 and (Steps > 2 and ("%d / %d"):format(Step, Steps) or FlapStates[Step]) or FlapStates[Step]
		if Flaps then DrawText("FLAPS " .. Flaps, Font, Right, y + 138 * Scale, Col, TEXT_ALIGN_LEFT) end

		if Controller:GetNWBool("AHS_Airbrake") then DrawText("AIRBRAKE", Font, Right, y + 174 * Scale, Col, TEXT_ALIGN_LEFT) end

		local Sweep = Controller:GetNWInt("AHS_Sweep", -99)
		if Sweep ~= -99 then DrawText(("SWEEP %d%s"):format(Sweep, Controller:GetNWBool("AHS_SweepHeld") and " HELD" or ""), Font, Left, y + 174 * Scale, Col, TEXT_ALIGN_RIGHT) end

		-- Where the instructor flies to
		if Controller:GetNWBool("AHS_MouseAim", true) then
			DrawCircle(x, y, 8 * Scale, Col)
		else
			local Text = "CRUISE"

			-- What it holds with the keys let go
			if Controller:GetNWBool("AHS_Holding") then
				local Bank, Nose, Keep = Controller:GetNWInt("AHS_HoldBank"), Controller:GetNWInt("AHS_HoldNose"), Controller:GetNWInt("AHS_HoldAltitude", -99999)
				local Side = Bank == 0 and "LEVEL" or ("BANK %d %s"):format(math.abs(Bank), Bank > 0 and "R" or "L")

				Text = Text .. "  " .. Side .. "  " .. (Keep > -99999 and ("ALT HOLD %d"):format(Keep) or ("NOSE %+d"):format(Nose))
			end

			DrawText(Text, Font, x, y + 135 * Scale, Col, TEXT_ALIGN_CENTER)
		end

		local Warn = Warnings[Controller:GetNWInt("AHS_Warn", 0)]
		if Warn and CurTime() % 0.6 < 0.4 then DrawText(Warn, Font, x, y + 115 * Scale, WarnColor, TEXT_ALIGN_CENTER) end
	end

	-- Sitting in faces the camera the way the nose points, mouse aim would yank it round otherwise
	hook.Add("Think", "ACFAddonControllerFlightAlign", function()
		if State.FlightAligned then return end

		local Controller = State.MyController
		if not IsValid(Controller) then return end

		local Base = State.FlightAircraft(Controller)
		if not Base then return end

		local Angles = Base:GetAngles()

		State.FlightAligned = true
		State.CamAng = Angle(Angles.p, Angles.y, 0)
	end)

	-- G strain, 0 clear to 1 out cold. Blackout builds above 5 G, redout below -2 G, both drain in about 3 seconds
	local Black, Red = 0, 0

	hook.Add("Think", "ACFAddonControllerGStrain", function()
		local Controller = State.MyController

		if not IsValid(Controller) or not State.FlightAircraft(Controller) then
			Black, Red = 0, 0
			return
		end

		local G, Dt = Controller:GetNWFloat("AHS_PilotG"), FrameTime()

		Black = math.Clamp(Black + (G > 5 and (G - 5) * 0.1 or -0.3) * Dt, 0, 1)
		Red   = math.Clamp(Red + (G < -2 and (-2 - G) * 0.15 or -0.3) * Dt, 0, 1)
	end)

	local Grey = {
		["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
		["$pp_colour_contrast"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
	}

	-- Colour goes first
	hook.Add("RenderScreenspaceEffects", "ACFAddonControllerGStrain", function()
		if Black <= 0.15 then return end

		Grey["$pp_colour_colour"] = 1 - math.min((Black - 0.15) / 0.3, 1)
		DrawColorModify(Grey)
	end)

	-- A ring around the middle of the screen, fading from one alpha on the inner edge to another on the outer
	local function Ring(Inner, Outer, InnerAlpha, OuterAlpha)
		local x, y = ScrW() / 2, ScrH() / 2

		local function Vertex(Angle, Radius, Alpha)
			mesh.Position(Vector(x + math.cos(Angle) * Radius, y + math.sin(Angle) * Radius, 0))
			mesh.Color(0, 0, 0, Alpha)
			mesh.AdvanceVertex()
		end

		render.SetColorMaterial()
		mesh.Begin(MATERIAL_QUADS, 48)

		for I = 0, 47 do
			local A, B = I / 48 * math.pi * 2, (I + 1) / 48 * math.pi * 2

			Vertex(A, Outer, OuterAlpha)
			Vertex(B, Outer, OuterAlpha)
			Vertex(B, Inner, InnerAlpha)
			Vertex(A, Inner, InnerAlpha)
		end

		mesh.End()
	end

	-- Then the edges close in until it's all black, over the HUD too
	hook.Add("HUDPaint", "ACFAddonControllerGStrain", function()
		local W, H = ScrW(), ScrH()

		if Black > 0.4 then
			local Corner = math.sqrt(W * W + H * H) / 2
			local Inner  = Corner * (1 - (Black - 0.4) / 0.6)
			local Alpha  = 255 * math.min((Black - 0.4) / 0.1, 1)

			Ring(Inner, Inner + Corner * 0.35, 0, Alpha)
			Ring(Inner + Corner * 0.35, Corner * 1.5, Alpha, Alpha)
		end

		if Black > 0.85 then
			surface.SetDrawColor(0, 0, 0, 255 * math.min((Black - 0.85) / 0.15, 1))
			surface.DrawRect(0, 0, W, H)
		end

		if Red > 0 then
			surface.SetDrawColor(160, 0, 0, 220 * Red)
			surface.DrawRect(0, 0, W, H)
		end
	end)

	return function()
		State.FlightAligned = nil
		Black, Red = 0, 0
	end
end
