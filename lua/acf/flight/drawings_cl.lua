-- Drawings of jet engines and propellers for their menu pages. They go by the same numbers as the real thing
local ACF = ACF

local max, min, sqrt, rad, sin, cos = math.max, math.min, math.sqrt, math.rad, math.sin, math.cos

local Casing = Color(150, 155, 162)
local Metal  = Color(205, 208, 212)
local Dark   = Color(95, 100, 108)
local Cold   = Color(70, 130, 200)
local Packed = Color(120, 110, 200)
local Fire   = Color(255, 150, 50)
local Hot    = Color(215, 90, 50)
local Lit    = Color(225, 125, 150)
local Text   = Color(235, 235, 235)

local function Phrase(Name) return language.GetPhrase("acf.menu." .. Name) end

-- A part of the engine both above and below the middle, from X1 to X2. In and Out are how far from the middle it starts and ends, at both ends
local function Ring(Mid, X1, X2, In1, Out1, In2, Out2, Tint)
	draw.NoTexture()
	surface.SetDrawColor(Tint)
	surface.DrawPoly({ { x = X1, y = Mid - Out1 }, { x = X2, y = Mid - Out2 }, { x = X2, y = Mid - In2 }, { x = X1, y = Mid - In1 } })
	surface.DrawPoly({ { x = X1, y = Mid + In1 }, { x = X2, y = Mid + In2 }, { x = X2, y = Mid + Out2 }, { x = X1, y = Mid + Out1 } })
end

-- Rows of blades on the shaft
local function Blades(Mid, X1, X2, Out1, Out2, Count)
	surface.SetDrawColor(Metal)

	for I = 1, Count do
		local Share = Count > 1 and (I - 1) / (Count - 1) or 0.5
		local X     = Lerp(Share, X1, X2)
		local Tall  = Lerp(Share, Out1, Out2)

		surface.DrawRect(X - 1, Mid - Tall, 3, Tall * 2)
	end
end

local function Region(Panel, Mid, X1, X2, Out, Name)
	Panel:AddRegion(X1, Mid - Out, X2 - X1, Out * 2, Phrase("jets.parts." .. Name))
end

local function DrawTurbine(Panel, Specs, X, Mid, Long, Tall)
	local function At(Share) return X + Long * Share end

	local Bypass = Specs.Bypass
	local Burner = Specs.Afterburner
	local Core   = Tall * max(1 / sqrt(1 + Bypass), 0.42) -- the air goes through the core and around it by their areas
	local Shaft  = Core * 0.25

	-- Fan, compressor, combustor, turbine, burner and nozzle end here
	local F  = Bypass > 0 and 0.1 or 0.02
	local C  = Burner and 0.36 or 0.45
	local B  = Burner and 0.5 or 0.64
	local T  = Burner and 0.6 or 0.8
	local N  = Burner and 0.86 or 0.84
	local DuctEnd = Bypass > 2.5 and 0.62 or T -- Big fans blow out around the core instead of behind it

	if Bypass > 0 then
		Ring(Mid, At(0), At(DuctEnd), 0, Tall, 0, Tall, Cold)
		Region(Panel, Mid, At(F), At(DuctEnd), Tall, "duct")
		Ring(Mid, At(F), At(C), 0, Core, 0, Core, Dark)
		Blades(Mid, At(0.02), At(F - 0.02), Tall * 0.96, Tall * 0.96, 2)
		Region(Panel, Mid, At(0), At(F), Tall, "fan")
	end

	if Specs.Centrifugal then
		Ring(Mid, At(F), At(C), Shaft, Core, Shaft, Core, Cold)
		Ring(Mid, At(Lerp(0.3, F, C)), At(C), 0, Shaft * 1.2, 0, Core * 0.94, Metal)
	else
		Ring(Mid, At(F), At(C), Shaft, Core, Shaft * 2.1, Core * 0.9, Packed)
		Blades(Mid, At(F + 0.02), At(C - 0.01), Core * 0.95, Core * 0.84, 8)
	end

	Region(Panel, Mid, At(F), At(C), Core, Specs.Centrifugal and "centrifugal" or "axial")

	Ring(Mid, At(C), At(B), Shaft * 1.6, Core * 0.9, Shaft * 1.6, Core * 0.9, Fire)
	Region(Panel, Mid, At(C), At(B), Core, "combustor")

	Ring(Mid, At(B), At(T), Shaft, Core * 0.9, Shaft, Core, Hot)
	Blades(Mid, At(B + 0.02), At(T - 0.02), Core * 0.84, Core * 0.95, Bypass > 2.5 and 5 or 3)
	Region(Panel, Mid, At(B), At(T), Core, "turbine")

	local Back = DuctEnd < T and Core or Tall

	if Burner then
		-- The air from the duct joins in, that's what the boost is made of
		Ring(Mid, At(T), At(N), 0, Tall, 0, Tall, Lit)
		surface.SetDrawColor(Metal)

		for I = -2, 2 do surface.DrawRect(At(T + 0.03), Mid + I * Tall * 0.36 - 2, 4, 5) end

		Region(Panel, Mid, At(T), At(N), Tall, "burner")
	else
		Ring(Mid, At(T), At(N), 0, Back, 0, Back, Hot)
	end

	Ring(Mid, At(N), At(1), 0, Back, 0, Back * (Burner and 0.82 or 0.7), Burner and Lit or Hot)
	Region(Panel, Mid, At(N), At(1), Back, "nozzle")

	-- Shaft and casing
	surface.SetDrawColor(Dark)
	surface.DrawRect(At(F * 0.3), Mid - Shaft * 0.5, Long * (T - F * 0.3), Shaft)

	Ring(Mid, At(0), At(DuctEnd), Tall, Tall + 4, Tall, Tall + 4, Casing)
	Ring(Mid, At(DuctEnd < T and F or DuctEnd), At(N), Back, Back + 4, Back, Back + 4, Casing)
	Ring(Mid, At(N), At(1), Back, Back + 4, Back * (Burner and 0.82 or 0.7), Back * (Burner and 0.82 or 0.7) + 4, Casing)
end

local Simple = {}

function Simple.Pulsejet(Panel, X, Mid, Long, Tall)
	local A, B, C = X + Long * 0.08, X + Long * 0.42, X + Long * 0.55

	Ring(Mid, X, A, 0, Tall, 0, Tall, Cold)
	Blades(Mid, X + 4, A - 4, Tall * 0.9, Tall * 0.9, 3)
	Region(Panel, Mid, X, A, Tall, "valves")
	Ring(Mid, A, B, 0, Tall, 0, Tall, Fire)
	Region(Panel, Mid, A, B, Tall, "pulse")
	Ring(Mid, B, C, 0, Tall, 0, Tall * 0.55, Hot)
	Ring(Mid, C, X + Long, 0, Tall * 0.55, 0, Tall * 0.55, Hot)
	Region(Panel, Mid, B, X + Long, Tall * 0.75, "tailpipe")
	Ring(Mid, X, B, Tall, Tall + 4, Tall, Tall + 4, Casing)
	Ring(Mid, B, C, Tall, Tall + 4, Tall * 0.55, Tall * 0.55 + 4, Casing)
	Ring(Mid, C, X + Long, Tall * 0.55, Tall * 0.55 + 4, Tall * 0.55, Tall * 0.55 + 4, Casing)
end

function Simple.Ramjet(Panel, X, Mid, Long, Tall)
	local A, B, C = X + Long * 0.35, X + Long * 0.72, X + Long * 0.84

	Ring(Mid, X, A, 0, Tall * 0.75, 0, Tall, Cold)
	Ring(Mid, X - Long * 0.06, A, 0, 0, 0, Tall * 0.5, Dark)
	Region(Panel, Mid, X, A, Tall, "ram")
	Ring(Mid, A, B, 0, Tall, 0, Tall, Fire)
	Region(Panel, Mid, A, B, Tall, "ramburn")
	Ring(Mid, B, C, 0, Tall, 0, Tall * 0.6, Hot)
	Ring(Mid, C, X + Long, 0, Tall * 0.6, 0, Tall * 0.9, Hot)
	Region(Panel, Mid, B, X + Long, Tall, "nozzle")
	Ring(Mid, X, A, Tall * 0.75, Tall * 0.75 + 4, Tall, Tall + 4, Casing)
	Ring(Mid, A, B, Tall, Tall + 4, Tall, Tall + 4, Casing)
	Ring(Mid, B, C, Tall, Tall + 4, Tall * 0.6, Tall * 0.6 + 4, Casing)
	Ring(Mid, C, X + Long, Tall * 0.6, Tall * 0.6 + 4, Tall * 0.9, Tall * 0.9 + 4, Casing)
end

function Simple.Motorjet(Panel, X, Mid, Long, Tall)
	local A, B, C = X + Long * 0.12, X + Long * 0.42, X + Long * 0.84

	Ring(Mid, X, B, 0, Tall, 0, Tall, Cold)
	Blades(Mid, X + 6, A - 4, Tall * 0.95, Tall * 0.95, 2)
	Region(Panel, Mid, X, A, Tall, "ducted")
	Ring(Mid, A, B, 0, Tall * 0.55, 0, Tall * 0.55, Dark)
	Blades(Mid, A + 10, B - 10, Tall * 0.72, Tall * 0.72, 4)
	Region(Panel, Mid, A, B, Tall, "piston")
	Ring(Mid, B, C, 0, Tall, 0, Tall, Fire)
	Region(Panel, Mid, B, C, Tall, "ramburn")
	Ring(Mid, C, X + Long, 0, Tall, 0, Tall * 0.7, Hot)
	Region(Panel, Mid, C, X + Long, Tall, "nozzle")
	Ring(Mid, X, C, Tall, Tall + 4, Tall, Tall + 4, Casing)
	Ring(Mid, C, X + Long, Tall, Tall + 4, Tall * 0.7, Tall * 0.7 + 4, Casing)
end

--- A jet engine cut open, front on the left
function ACF.DrawJet(Panel, W, H, Specs)
	local Room = H - 64
	local Long = min(W * 0.8, Room * Specs.Length / Specs.Diameter)
	local Tall = max(min(Long * Specs.Diameter / Specs.Length, Room), 44) * 0.5 -- Long thin ones are drawn a bit thicker, or there's nothing to see
	local X    = (W - Long) * 0.5
	local Mid  = H * 0.5 + 6

	if Specs.Turbine then
		DrawTurbine(Panel, Specs, X, Mid, Long, Tall)
	else
		Simple[Specs.Type](Panel, X, Mid, Long, Tall)
	end

	draw.SimpleText(Phrase("jets.hover"), "ACF_Note", W * 0.5, 8, Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	draw.SimpleText(Phrase("jets.front"), "ACF_Bold", 10, H - 8, Text, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(Phrase("jets.back"), "ACF_Bold", W - 10, H - 8, Text, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
end

-- A blade from the front, turned by Angle. Chords are like the ones it flies with
local function DrawBlade(X, Y, Radius, Angle, Width)
	local Ax, Ay = sin(Angle), -cos(Angle)
	local Bx, By = -Ay, Ax
	local Last

	draw.NoTexture()
	surface.SetDrawColor(Metal)

	for I = 2, 20 do
		local Share = I / 20
		local Half  = (0.085 - 0.03 * Share) * Width * Radius * (I == 20 and 0.5 or 1)
		local Px, Py = X + Ax * Radius * Share, Y + Ay * Radius * Share
		local Now   = { Px - Bx * Half, Py - By * Half, Px + Bx * Half, Py + By * Half }

		if Last then surface.DrawPoly({ { x = Last[1], y = Last[2] }, { x = Now[1], y = Now[2] }, { x = Now[3], y = Now[4] }, { x = Last[3], y = Last[4] } }) end

		Last = Now
	end
end

-- Half the thickness of a blade section along its chord, 0 to 1, and how far it bows up
local function Section(Share)
	local Thick = 0.6 * (0.2969 * sqrt(Share) - 0.126 * Share - 0.3516 * Share ^ 2 + 0.2843 * Share ^ 3 - 0.1036 * Share ^ 4)

	return Thick, 0.16 * Share * (1 - Share)
end

--- A propeller from the front, and one of its blades from the tip
-- @param Low, High How far the blades move, the same for a fixed pitch one. Beta is where they are now.
function ACF.DrawPropeller(Panel, W, H, Count, Width, Low, High, Beta, Ducted)
	local Radius = (H - 48) * 0.5
	local X, Y   = W * 0.27, H * 0.5

	for I = 1, Count do DrawBlade(X, Y, Radius, math.pi * 2 * I / Count, Width) end

	surface.DrawCircle(X, Y, Radius, Casing)
	if Ducted then surface.DrawCircle(X, Y, Radius + 4, Casing) surface.DrawCircle(X, Y, Radius + 5, Casing) end

	draw.RoundedBox(Radius * 0.14, X - Radius * 0.14, Y - Radius * 0.14, Radius * 0.28, Radius * 0.28, Dark)
	Panel:AddRegion(X - Radius, Y - Radius, Radius * 2, Radius * 2, Phrase("propellers.parts.disc"))

	-- It goes around towards the right, flies up
	local Cx, Cy = W * 0.74, H * 0.56
	local Chord  = min(W * 0.34, H * 0.62)

	local function Line(Degrees, Tint)
		local A = rad(Degrees)

		surface.SetDrawColor(Tint)
		surface.DrawLine(Cx - cos(A) * Chord * 0.62, Cy + sin(A) * Chord * 0.62, Cx + cos(A) * Chord * 0.62, Cy - sin(A) * Chord * 0.62)
	end

	Line(0, Dark)

	if High > Low then
		Line(Low, Cold)
		Line(High, Hot)
	end

	local A = rad(Beta)
	local Ux, Uy = cos(A), -sin(A)
	local Nx, Ny = -sin(A), -cos(A)
	local Last

	draw.NoTexture()
	surface.SetDrawColor(Metal)

	for I = 0, 16 do
		local Share = (I / 16) ^ 1.5
		local Thick, Bow = Section(Share)
		local Along = (0.35 - Share) * Chord
		local Px, Py = Cx + Ux * Along, Cy + Uy * Along
		local Now = {
			Px + Nx * (Bow + Thick) * Chord, Py + Ny * (Bow + Thick) * Chord,
			Px + Nx * (Bow - Thick) * Chord, Py + Ny * (Bow - Thick) * Chord,
		}

		-- It runs from right to left, clockwise is from the bottom up
		if Last then surface.DrawPoly({ { x = Now[1], y = Now[2] }, { x = Last[1], y = Last[2] }, { x = Last[3], y = Last[4] }, { x = Now[3], y = Now[4] } }) end

		Last = Now
	end

	draw.SimpleText(Phrase("propellers.angle"):format(math.Round(Beta, 1)), "ACF_Bold", Cx, 10, Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	draw.SimpleText(Phrase("propellers.turns"), "ACF_Note", Cx, H - 10, Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	Panel:AddRegion(Cx - Chord * 0.62, 20, Chord * 1.24, H - 40, Phrase(High > Low and "propellers.parts.moving" or "propellers.parts.fixed"))
end
