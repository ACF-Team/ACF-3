local SetDrawColor = surface.SetDrawColor
local DrawLine     = surface.DrawLine
local DrawText     = draw.DrawText

local Fonts = {}

local function GetFont(Scale)
	local Size = math.Round(15 * Scale)
	local Name = Fonts[Size]

	if not Name then
		Name = "ACFFlightHUD" .. Size
		surface.CreateFont(Name, { font = "Arial", size = Size, weight = 600, antialias = true })
		Fonts[Size] = Name
	end

	return Name
end

local function Circle(X, Y, R, Segments)
	local Step = math.pi * 2 / Segments
	local LastX, LastY = X + R, Y

	for I = 1, Segments do
		local A = I * Step
		local NX, NY = X + math.cos(A) * R, Y + math.sin(A) * R

		DrawLine(LastX, LastY, NX, NY)
		LastX, LastY = NX, NY
	end
end

return function(State)
	local function GetAircraft()
		local Pod = LocalPlayer():GetVehicle()
		local Base = IsValid(Pod) and Pod:GetParent()

		return IsValid(Base) and Base or nil
	end

	hook.Add("HUDPaintBackground", "ACFAddonControllerFlightHUD", function()
		local Controller = State.MyController
		if not IsValid(Controller) then return end
		if not Controller:GetNWBool("AHS_Flight", false) then return end

		local Base = GetAircraft()
		if not Base then return end

		-- Sitting in faces the camera the way the nose points, mouse aim would yank it round otherwise
		if not State.FlightAligned then
			State.FlightAligned = true
			State.CamAng = Angle(Base:GetAngles().p, Base:GetAngles().y, 0)
		end

		if Controller:GetDisableAIOHUD() then return end

		local Scale = Controller:GetHUDScale()
		local ColData = Controller:GetHUDColor() or Vector(1, 1, 1)
		local Col = Color(ColData.x * 255, ColData.y * 255, ColData.z * 255, 255)
		local Font = GetFont(Scale)
		local W, H = ScrW(), ScrH()
		local CX, CY = W * 0.5, H * 0.5

		SetDrawColor(Col)

		-- Where the instructor is flying to
		if Controller:GetNWBool("AHS_MouseAim", true) then Circle(CX, CY, 10 * Scale, 24) end

		-- Where the nose points
		local Nose = (Base:GetPos() + Base:GetForward() * 50000):ToScreen()

		if Nose.visible then
			local S = 14 * Scale

			DrawLine(Nose.x - S, Nose.y, Nose.x - S * 0.4, Nose.y)
			DrawLine(Nose.x + S * 0.4, Nose.y, Nose.x + S, Nose.y)
			DrawLine(Nose.x, Nose.y - S * 0.4, Nose.x, Nose.y - S)
			Circle(Nose.x, Nose.y, S * 0.4, 12)
		end

		local Unit = Controller:GetSpeedUnit() == 0 and "km/h" or "mph"
		local Left, Right = CX - 220 * Scale, CX + 220 * Scale
		local Top, Line = CY - 30 * Scale, 20 * Scale

		DrawText(("SPD %d %s"):format(Controller:GetNWInt("AHS_IAS", 0), Unit), Font, Left, Top, Col, TEXT_ALIGN_RIGHT)
		DrawText(("ALT %d m"):format(Controller:GetNWInt("AHS_Alt", 0)), Font, Left, Top + Line, Col, TEXT_ALIGN_RIGHT)
		DrawText(("VS %+.1f m/s"):format(Controller:GetNWFloat("AHS_VS", 0)), Font, Left, Top + Line * 2, Col, TEXT_ALIGN_RIGHT)

		DrawText(("THR %d%%"):format(Controller:GetNWInt("AHS_Throttle", 0)), Font, Right, Top, Col, TEXT_ALIGN_LEFT)
		DrawText(("G %.1f"):format(Controller:GetNWFloat("AHS_G", 0)), Font, Right, Top + Line, Col, TEXT_ALIGN_LEFT)
		DrawText(("AOA %d"):format(Controller:GetNWInt("AHS_AoA", 0)), Font, Right, Top + Line * 2, Col, TEXT_ALIGN_LEFT)

		DrawText(Controller:GetNWBool("AHS_MouseAim", true) and "MOUSE AIM" or "MANUAL", Font, CX, CY + 60 * Scale, Col, TEXT_ALIGN_CENTER)
	end)

	return function()
		State.FlightAligned = nil
	end
end
