local ACF    = ACF
local Flight = ACF.Flight

-- Finds what can lift on an aircraft, straight from the armor: any thin convex the air touches
-- Touching coplanar panels become one wing, cut into spanwise strips for the per tick lift
-- Every wing gets structural joints where its panels end, sized from the material's YieldStrength

local InchToMeter = 0.0254
local MaxThinness = 0.25 -- thickness against chord and span
local RodThinness = 0.7  -- against the chord, for what hangs on a control rod
local MinArea     = 31   -- in^2, about 0.02 m^2
local FacingFlow  = 0.8  -- normals closer than this to the flight direction are bulkheads, not wings
local Parallel    = math.cos(math.rad(5))
local Touching    = 1    -- inches
local EndReach    = 2    -- inches, panels ending this close to a wing's end count as being at it
local CenterReach = 6   -- inches, a wing crossing the middle by less than this is on one side
local LeastTurn   = 0.5  -- how well a control rod has to line up with the span to steer a wing
local StripLength = 0.5  -- meters
local MaxStrips   = 8
local Slender     = 2    -- a baseplate this many times longer than it's wide is a fuselage floor, not part of a wing

local sqrt, abs, min, max, floor = math.sqrt, math.abs, math.min, math.max, math.floor
local acos, sin, cos, pi = math.acos, math.sin, math.cos, math.pi

-- Set by BakeLifting. Waits for the next tick if this one's share is used up, for the long stretches in here
local IsOver, Wait

local function Pause()
	if IsOver() then Wait() end
end

local function GetYieldStrength(Material)
	local Type = ACF.Classes.GetSubtypeByName("ACF.ArmorTypes.BaseArmorType", "ACF.ArmorTypes." .. tostring(Material))

	return Type and Type.YieldStrength or 0.5, Type and Type.HollowDepth or 0
end

local function Dot(Ax, Ay, Az, Bx, By, Bz) return Ax * Bx + Ay * By + Az * Bz end

local function Normalize(X, Y, Z)
	local L = sqrt(X * X + Y * Y + Z * Z)
	if L < 1e-9 then return 0, 0, 0 end

	return X / L, Y / L, Z / L
end

-- Chord points along the flight direction projected onto the panel, span is what's left
local function PanelAxes(Nx, Ny, Nz)
	-- One sign for every panel, so parallel ones agree
	if abs(Nz) > 0.1 then
		if Nz < 0 then Nx, Ny, Nz = -Nx, -Ny, -Nz end
	elseif Ny < 0 then
		Nx, Ny, Nz = -Nx, -Ny, -Nz
	end

	local Cx, Cy, Cz = Normalize(1 - Nx * Nx, -Nx * Ny, -Nx * Nz)
	local Sx, Sy, Sz = Ny * Cz - Nz * Cy, Nz * Cx - Nx * Cz, Nx * Cy - Ny * Cx

	return Nx, Ny, Nz, Cx, Cy, Cz, Sx, Sy, Sz
end

local function Project(T, NT, Ax, Ay, Az)
	local Lo, Hi = math.huge, -math.huge

	for I = 1, NT, 3 do
		local D = T[I] * Ax + T[I + 1] * Ay + T[I + 2] * Az
		if D < Lo then Lo = D end
		if D > Hi then Hi = D end
	end

	return Lo, Hi
end

-- Outline of a convex seen along the lift, its corners in order as chord and span. Its box says little about a panel turned to the
-- flow: a wing swung back only meets the box at its corners
local function MakeOutline(T, NT, Cx, Cy, Cz, Sx, Sy, Sz)
	local Points = {}

	for I = 1, NT, 3 do
		Points[#Points + 1] = { T[I] * Cx + T[I + 1] * Cy + T[I + 2] * Cz, T[I] * Sx + T[I + 1] * Sy + T[I + 2] * Sz }
	end

	table.sort(Points, function(A, B)
		if A[1] ~= B[1] then return A[1] < B[1] end

		return A[2] < B[2]
	end)

	local Outline = {}

	-- One side of it there, the other one back
	for Way = 1, 2 do
		local Start = #Outline

		for K = 1, #Points do
			local P = Points[Way == 1 and K or #Points + 1 - K]

			while #Outline >= Start + 2 do
				local A, B = Outline[#Outline - 1], Outline[#Outline]
				if (B[1] - A[1]) * (P[2] - A[2]) - (B[2] - A[2]) * (P[1] - A[1]) > 1e-6 then break end

				Outline[#Outline] = nil
			end

			Outline[#Outline + 1] = P
		end

		Outline[#Outline] = nil -- the other way starts with it
	end

	return Outline
end

-- Trailing and leading edge of a panel where a place along its span crosses it
local function GetSection(P, Span)
	local Outline  = P.Outline
	local Rear, Front = math.huge, -math.huge

	Span = math.Clamp(Span, P.S0, P.S1)

	for I, A in ipairs(Outline) do
		local B = Outline[I % #Outline + 1]
		local S0, S1 = min(A[2], B[2]), max(A[2], B[2])

		if Span >= S0 - 1e-4 and Span <= S1 + 1e-4 then
			if S1 - S0 < 1e-4 then
				Rear, Front = min(Rear, A[1], B[1]), max(Front, A[1], B[1])
			else
				local Edge = A[1] + (B[1] - A[1]) * math.Clamp((Span - A[2]) / (B[2] - A[2]), 0, 1)

				Rear, Front = min(Rear, Edge), max(Front, Edge)
			end
		end
	end

	if Rear > Front then return P.C0, P.C1 end

	return Rear, Front
end

-- Widest gap between two outlines, below zero where they overlap. B sits at BC, BS on A's axes
local function GetGap(A, B, BC, BS)
	local OffC, OffS = BC - (B.C0 + B.C1) * 0.5, BS - (B.S0 + B.S1) * 0.5
	local Gap = -math.huge

	for Turn = 1, 2 do
		local Outline = Turn == 1 and A.Outline or B.Outline

		for I, P in ipairs(Outline) do
			local Q = Outline[I % #Outline + 1]
			local Nc, Ns = Q[2] - P[2], P[1] - Q[1] -- points out of it
			local Length = sqrt(Nc * Nc + Ns * Ns)

			if Length > 0.1 then
				Nc, Ns = Nc / Length, Ns / Length

				local Far, Near = -math.huge, math.huge

				for _, V in ipairs(A.Outline) do
					local D = V[1] * Nc + V[2] * Ns
					if Turn == 1 then Far = max(Far, D) else Near = min(Near, D) end
				end

				for _, V in ipairs(B.Outline) do
					local D = (V[1] + OffC) * Nc + (V[2] + OffS) * Ns
					if Turn == 1 then Near = min(Near, D) else Far = max(Far, D) end
				end

				Gap = max(Gap, Near - Far)
			end
		end
	end

	return Gap
end

-- Direction a convex is thinnest along, which is always one of its face normals
-- Exact for a box however it was cut into triangles
local function ThinnestAxis(C)
	local T, NT = C.Tris, C.NT
	local TNx, TNy, TNz = C.TNx, C.TNy, C.TNz
	local Best, Bx, By, Bz = math.huge, 0, 0, 1
	local Tried = {}

	for J = 1, #TNx do
		local Nx, Ny, Nz = TNx[J], TNy[J], TNz[J]
		local Seen = false

		for K = 1, #Tried, 3 do
			if abs(Nx * Tried[K] + Ny * Tried[K + 1] + Nz * Tried[K + 2]) > 0.9999 then Seen = true break end
		end

		if not Seen then
			Tried[#Tried + 1], Tried[#Tried + 2], Tried[#Tried + 3] = Nx, Ny, Nz
			Pause()

			local Lo, Hi = Project(T, NT, Nx, Ny, Nz)

			if Hi - Lo < Best then Best, Bx, By, Bz = Hi - Lo, Nx, Ny, Nz end
		end
	end

	-- A tapered panel's top and bottom lean toward each other, and a mirrored copy picks the other one
	-- All the broad faces on both sides, by area, point through the middle of the panel either way
	local Area = C.TArea
	local Sx, Sy, Sz = 0, 0, 0

	for J = 1, #TNx do
		local D = TNx[J] * Bx + TNy[J] * By + TNz[J] * Bz

		if abs(D) > 0.9 then
			local W = (D > 0 and 1 or -1) * Area[J]
			Sx, Sy, Sz = Sx + TNx[J] * W, Sy + TNy[J] * W, Sz + TNz[J] * W
		end
	end

	if Sx * Sx + Sy * Sy + Sz * Sz > 0 then return Normalize(Sx, Sy, Sz) end

	return Bx, By, Bz
end

-- A convex is a panel if it's much thinner one way than the other two and doesn't face the flow
local function MakePanel(C)
	-- Neither of these change for a part kept from the last bake
	if not C.Thin then C.Thin = { ThinnestAxis(C) } end

	local Ax, Ay, Az = C.Thin[1], C.Thin[2], C.Thin[3]

	if abs(Ax) > FacingFlow then return end

	local Nx, Ny, Nz, Cx, Cy, Cz, Sx, Sy, Sz = PanelAxes(Ax, Ay, Az)
	local T, NT = C.Tris, C.NT
	local C0, C1 = Project(T, NT, Cx, Cy, Cz)
	local S0, S1 = Project(T, NT, Sx, Sy, Sz)
	local N0, N1 = Project(T, NT, Nx, Ny, Nz)
	local Chord, Span, Thick = C1 - C0, S1 - S0, N1 - N0

	-- The back of a wing cut off for a control rod is thick for how short it is
	if Chord <= 0 or Span <= 0 or Thick > (C.Rod and RodThinness or MaxThinness) * Chord or Thick > MaxThinness * Span then return end

	-- How much of the broad faces the air reaches, and whether the span ends are buried in something
	local Face, FaceExp, EndLo, EndLoExp, EndHi, EndHiExp = 0, 0, 0, 0, 0, 0
	local Area, Exp, TNx, TNy, TNz = C.TArea, C.TExp, C.TNx, C.TNy, C.TNz
	local Broad = {}
	local Square, Edges = 0, 0 -- the leading edges, by how much of them faces the flow

	for J = 1, #Area do
		local A  = Area[J]
		local DN = Dot(TNx[J], TNy[J], TNz[J], Nx, Ny, Nz)
		local DS = Dot(TNx[J], TNy[J], TNz[J], Sx, Sy, Sz)

		if abs(DN) > 0.9 then
			Face, FaceExp = Face + A, FaceExp + Exp[J]
			Broad[J] = true
		elseif DS < -0.9 then
			EndLo, EndLoExp = EndLo + A, EndLoExp + Exp[J]
		elseif DS > 0.9 then
			EndHi, EndHiExp = EndHi + A, EndHiExp + Exp[J]
		end

		-- A wing's leading and trailing edges are faired like an airfoil's, even on a plate, however far they're swept.
		-- Ends square to the flow aren't edges
		local DC = Dot(TNx[J], TNy[J], TNz[J], Cx, Cy, Cz)

		if DN * DN < 0.51 and abs(DC) > 0.1 then Broad[J] = true end

		if DN * DN < 0.9 and DC > 0.1 then
			Square, Edges = Square + Exp[J] * DC, Edges + Exp[J] * sqrt(DC * DC + DS * DS)
		end
	end

	if Face <= 0 then return end

	Pause()

	C.Outline = C.Outline or MakeOutline(T, NT, Cx, Cy, Cz, Sx, Sy, Sz)

	Pause()

	-- Buried, or too small to matter (bolts, trim)
	local Exposure = FaceExp / Face
	if Exposure < 0.05 or Face * 0.5 * Exposure < MinArea then return end

	local Convex = C.Source
	local YieldStrength, HollowDepth = GetYieldStrength(Convex.Material)

	-- Camber and incidence from the sections at both span ends: where the leading and trailing edges are against the middle
	-- Symmetric shapes and plain plates come out at zero. A tapered panel's normal leans along the span, so both edges come from the same end
	local EndTol = 0.5 + 0.1 * Thick
	local Ends = {
		{ Lo = math.huge, Hi = -math.huge, NLo = math.huge, NHi = -math.huge },
		{ Lo = math.huge, Hi = -math.huge, NLo = math.huge, NHi = -math.huge },
	}

	for I = 1, NT, 3 do
		local SP = T[I] * Sx + T[I + 1] * Sy + T[I + 2] * Sz
		local E  = SP < S0 + EndTol and Ends[1] or SP > S1 - EndTol and Ends[2]

		if E then
			local CP = T[I] * Cx + T[I + 1] * Cy + T[I + 2] * Cz
			local NP = T[I] * Nx + T[I + 1] * Ny + T[I + 2] * Nz

			if CP < E.Lo then E.Lo = CP end
			if CP > E.Hi then E.Hi = CP end
			if NP < E.NLo then E.NLo = NP end
			if NP > E.NHi then E.NHi = NP end
		end
	end

	-- Middle of each edge from its extent, triangles share corners unevenly
	for _, E in ipairs(Ends) do
		E.LeLo, E.LeHi, E.TeLo, E.TeHi = math.huge, -math.huge, math.huge, -math.huge
	end

	for I = 1, NT, 3 do
		local SP = T[I] * Sx + T[I + 1] * Sy + T[I + 2] * Sz
		local E  = SP < S0 + EndTol and Ends[1] or SP > S1 - EndTol and Ends[2]

		if E then
			local CP = T[I] * Cx + T[I + 1] * Cy + T[I + 2] * Cz
			local NP = T[I] * Nx + T[I + 1] * Ny + T[I + 2] * Nz

			if CP > E.Hi - 0.5 then E.LeLo, E.LeHi = min(E.LeLo, NP), max(E.LeHi, NP) end
			if CP < E.Lo + 0.5 then E.TeLo, E.TeHi = min(E.TeLo, NP), max(E.TeHi, NP) end
		end
	end

	-- Camber as how far the section's middle sits off its own chord line, so a leaning normal doesn't look like camber
	for _, E in ipairs(Ends) do
		E.LE, E.TE = (E.LeLo + E.LeHi) * 0.5, (E.TeLo + E.TeHi) * 0.5
		E.MLo, E.MHi = math.huge, -math.huge
	end

	for I = 1, NT, 3 do
		local SP = T[I] * Sx + T[I + 1] * Sy + T[I + 2] * Sz
		local E  = SP < S0 + EndTol and Ends[1] or SP > S1 - EndTol and Ends[2]

		if E and E.Hi - E.Lo > 0.5 then
			local CP = T[I] * Cx + T[I + 1] * Cy + T[I + 2] * Cz
			local NP = T[I] * Nx + T[I + 1] * Ny + T[I + 2] * Nz
			local Off = NP - (E.TE + (E.LE - E.TE) * (CP - E.Lo) / (E.Hi - E.Lo))

			if Off < E.MLo then E.MLo = Off end
			if Off > E.MHi then E.MHi = Off end
		end
	end

	local Camber, Tilt, Weight = 0, 0, 0

	for _, E in ipairs(Ends) do
		local Section = E.Hi - E.Lo

		if Section > 0.5 then
			Camber = Camber + (E.MLo + E.MHi) * 0.5
			Tilt   = Tilt + Section * math.atan2(E.LE - E.TE, Section)
			Weight = Weight + Section
		end
	end

	if Weight > 0 then Camber, Tilt = Camber / Weight, Tilt / Weight end

	-- Real edges and chord at each end, a swept panel's box is longer than either
	local LE0, LE1 = Ends[1].Hi > Ends[1].Lo and Ends[1].Hi or C1, Ends[2].Hi > Ends[2].Lo and Ends[2].Hi or C1
	local Back0, Back1 = Ends[1].Hi > Ends[1].Lo and Ends[1].Lo or C0, Ends[2].Hi > Ends[2].Lo and Ends[2].Lo or C0
	local Chord0, Chord1 = LE0 - Back0, LE1 - Back1

	return {
		C = C, Convex = Convex, Ent = C.Ent, Broad = Broad,
		Nx = Nx, Ny = Ny, Nz = Nz, Cx = Cx, Cy = Cy, Cz = Cz, Sx = Sx, Sy = Sy, Sz = Sz,
		C0 = C0, C1 = C1, S0 = S0, S1 = S1, N0 = N0, N1 = N1, Chord0 = Chord0, Chord1 = Chord1,
		Outline = C.Outline,
		-- Middle of its box
		Mx = (Cx * (C0 + C1) + Sx * (S0 + S1) + Nx * (N0 + N1)) * 0.5,
		My = (Cy * (C0 + C1) + Sy * (S0 + S1) + Ny * (N0 + N1)) * 0.5,
		Mz = (Cz * (C0 + C1) + Sz * (S0 + S1) + Nz * (N0 + N1)) * 0.5,
		Chord = Chord, Span = Span, Thick = Thick,
		Area = Face * 0.5 * Exposure, -- one side's planform, scaled by how much of it is out in the air
		Square = Square, Edges = Edges,
		BuriedLo = EndLo > 0 and EndLoExp / EndLo < 0.5,
		BuriedHi = EndHi > 0 and EndHiExp / EndHi < 0.5,
		Yield = YieldStrength * 1e6, HollowDepth = HollowDepth,
		IsControl = C.Rod and true or IsValid(C.Ent) and C.Ent.ACF_ControlSurface or false,
		Rod = C.Rod,
		Camber = Camber,
		-- Thin airfoil theory, a NACA 4412 comes out near its real -4 degrees
		ZeroLift = Tilt + 2 * Camber,
	}
end

local function Find(Parent, I)
	while Parent[I] ~= I do
		Parent[I] = Parent[Parent[I]]
		I = Parent[I]
	end

	return I
end

local function SamePlaneAndTouching(A, B)
	if Dot(A.Nx, A.Ny, A.Nz, B.Nx, B.Ny, B.Nz) < Parallel then return false end

	-- B's middle on A's axes. Its sizes are near enough the same either way, the axes are within a few degrees
	local BC = Dot(B.Mx, B.My, B.Mz, A.Cx, A.Cy, A.Cz)
	local BS = Dot(B.Mx, B.My, B.Mz, A.Sx, A.Sy, A.Sz)
	local BN = Dot(B.Mx, B.My, B.Mz, A.Nx, A.Ny, A.Nz)
	local OverlapC = min(A.C1, BC + B.Chord * 0.5) - max(A.C0, BC - B.Chord * 0.5)
	local OverlapS = min(A.S1, BS + B.Span * 0.5) - max(A.S0, BS - B.Span * 0.5)

	if OverlapC < -Touching or OverlapS < -Touching then return false end

	-- A swept or tapered panel's box reaches well past it, a tail just behind the wing root isn't touching the wing
	Pause()

	if GetGap(A, B, BC, BS) > Touching + 1 then return false end

	-- Within each other's thickness: stacked plates, wedge airfoil halves, panels laid end to end
	local Offset = abs((A.N0 + A.N1) * 0.5 - BN)
	if Offset <= (A.Thick + B.Thick) * 0.5 + 0.5 then return true end

	-- A control surface on the trailing edge of a wing box sits between its skins
	-- Only a surface and a wing: a tail close behind a flap would chain onto the wing through it
	if A.IsControl ~= B.IsControl and Offset <= 0.5 * max(A.Chord, B.Chord) then return true end

	-- Further apart but well on top of each other is the top and bottom skin of one wing box
	-- Closer than half a chord, two wings would act as one anyway
	local Chord, Span = min(A.Chord, B.Chord), min(A.Span, B.Span)

	return Offset <= 0.5 * Chord and OverlapC >= 0.5 * Chord and OverlapS >= 0.25 * Span
end

-- Finite wing lift slope, per radian
local function LiftSlope(AspectRatio)
	return 2 * math.pi * AspectRatio / (2 + sqrt(AspectRatio * AspectRatio + 4))
end

Flight.LiftSlope = LiftSlope

-- A wing on a fuselage lifts across it too, the body between the roots isn't dead area
-- Raymer's fuselage lift factor, Factor * (1 + d/b)^2, no more than Cap times the wing as if it went through the body
Flight.BodyLift = { Factor = 1.07, Cap = 0.98 }

--- Lift a half wing gets from the body it's fixed to, as a multiplier on its own, and the share of the total that stays on the wing.
--- Gap is the body's half width at the root, Tip the half span, both from the middle. Covered is the wing area inside the body
function Flight.CarryOver(Gap, Tip, Exposed, Covered)
	if Gap <= 0 or Tip <= Gap or Exposed <= 0 then return 1, 1 end

	local Ratio = Gap / Tip
	local Total = math.min(Flight.BodyLift.Factor * (1 + Ratio) ^ 2, Flight.BodyLift.Cap * (Exposed + Covered) / Exposed)

	-- The wing itself carries about (1 + d/b) of it, the body the rest
	return math.max(Total, 1), math.min(1 / (1 + Ratio), 1)
end

-- How a control surface works on a strip from thin airfoil theory, with E its share of the local chord
-- Tau is the angle of attack it adds per radian, CmK the pitching moment, CDK the extra drag (Raymer, plain flap)
local function FlapFactors(E)
	local Theta = acos(math.Clamp(2 * E - 1, -1, 1))
	local Tau   = 1 - (Theta - sin(Theta)) / pi
	local CmK   = 0.5 * sin(Theta) * (1 - cos(Theta))

	-- All moving surfaces are just turning the whole wing
	local CDK = 0.9 * E ^ 1.38 * math.Clamp((1 - E) / 0.4, 0, 1)

	return Tau, CmK, CDK
end

-- +1 when the surface's own trailing edge down pushes the wing's lift up
local function ControlSign(Ent, Base, Nx, Ny, Nz, Cx, Cy, Cz)
	local Ang = Base:WorldToLocalAngles(Ent:GetAngles())
	local Up, Forward = Ang:Up(), Ang:Forward()
	local SignN = Dot(Up.x, Up.y, Up.z, Nx, Ny, Nz) >= 0 and 1 or -1
	local SignC = Dot(Forward.x, Forward.y, Forward.z, Cx, Cy, Cz) >= 0 and 1 or -1

	return SignN * SignC
end

-- How a control rod sits in a wing: +1 when turning it up in its own count moves the trailing edge down, and how well it lines up with the span.
-- Then where it crosses the wing in inches, how far the hinge moves forward along the span, and how far it reaches
local function RodAxes(Rod, Base, Nx, Ny, Nz, Cx, Cy, Cz, Sx, Sy, Sz)
	if not IsValid(Rod) or not IsValid(Base) then return {} end

	local Pos, Axis = Flight.GetRodAxis(Rod, Base)
	local Ax, Ay, Az = Axis.x, Axis.y, Axis.z
	local Turn  = Dot(Ay * Cz - Az * Cy, Az * Cx - Ax * Cz, Ax * Cy - Ay * Cx, Nx, Ny, Nz)
	local Along = Dot(Ax, Ay, Az, Sx, Sy, Sz)

	if abs(Turn) < LeastTurn then return {} end

	return {
		Sign  = Turn > 0 and 1 or -1, Bite = abs(Turn),
		S     = Dot(Pos.x, Pos.y, Pos.z, Sx, Sy, Sz), C = Dot(Pos.x, Pos.y, Pos.z, Cx, Cy, Cz),
		Slope = abs(Along) > 0.1 and Dot(Ax, Ay, Az, Cx, Cy, Cz) / Along or 0,
		Half  = Rod:ACF_GetUserVar("Length") * 0.5 * abs(Along),
	}
end

local function BuildWing(Panels, Real, Base, Index, HalfSpan)
	-- Area weighted normal, then axes from it
	local Nx, Ny, Nz, Area = 0, 0, 0, 0

	for _, P in ipairs(Panels) do
		Nx, Ny, Nz = Nx + P.Nx * P.Area, Ny + P.Ny * P.Area, Nz + P.Nz * P.Area
		Area = Area + P.Area
	end

	Nx, Ny, Nz = Normalize(Nx, Ny, Nz)
	local Cx, Cy, Cz, Sx, Sy, Sz
	Nx, Ny, Nz, Cx, Cy, Cz, Sx, Sy, Sz = PanelAxes(Nx, Ny, Nz)

	local S0, S1 = math.huge, -math.huge
	local Lo, Hi = nil, nil
	local AllControls = true
	local Axes = {}

	for _, P in ipairs(Panels) do
		local Ent = P.Ent

		-- Turning about something else than the span does nothing for the lift, like a swing wing on a rod
		local Rod = P.Rod
		if Rod and not Axes[Rod] then Axes[Rod] = RodAxes(Rod, Base, Nx, Ny, Nz, Cx, Cy, Cz, Sx, Sy, Sz) end

		if Rod then
			P.Control = Axes[Rod].Sign

			if not P.Control then AllControls = false end
		elseif IsValid(Ent) and Ent.ACF_ControlSurface then
			P.Control = ControlSign(Ent, Base, Nx, Ny, Nz, Cx, Cy, Cz)
		else
			AllControls = false
		end

		-- The middle of its box, a tapered panel's centroid sits off toward the root and the leading edge
		local Mid  = Dot(P.Mx, P.My, P.Mz, Sx, Sy, Sz)
		P.WS0, P.WS1 = Mid - P.Span * 0.5, Mid + P.Span * 0.5
		P.WC  = Dot(P.Mx, P.My, P.Mz, Cx, Cy, Cz)
		P.WN  = Dot(P.Mx, P.My, P.Mz, Nx, Ny, Nz)

		if P.WS0 < S0 then S0, Lo = P.WS0, P end
		if P.WS1 > S1 then S1, Hi = P.WS1, P end
	end

	-- Stacked skins and spars all end at about the same place, the one with the longest chord there says whether that end is fixed
	for _, P in ipairs(Panels) do
		if not P.Control then
			if P.WS0 < S0 + EndReach and (Lo.Control or P.Chord0 > Lo.Chord0) then Lo = P end
			if P.WS1 > S1 - EndReach and (Hi.Control or P.Chord1 > Hi.Chord1) then Hi = P end
		end
	end

	local Span = (S1 - S0) * InchToMeter
	local AreaM = Area * InchToMeter * InchToMeter
	if Span <= 0 or AreaM <= 0 then return end

	-- Which end is fixed to the airframe. A half wing on a fuselage or a fin flies like a whole wing twice its span
	local FixedLo, FixedHi = Lo.BuriedLo, Hi.BuriedHi

	-- A missile rail or tank on the tip buries that end too, the outer end of the outermost wing on a side is still a tip
	if FixedLo and FixedHi and abs(Sy) > 0.7 then
		local Center = Real.Cy / InchToMeter
		local Y0, Y1 = S0 * Sy - Center, S1 * Sy - Center

		if min(Y0, Y1) > -CenterReach and max(Y0, Y1) > 0.75 * HalfSpan or max(Y0, Y1) < CenterReach and min(Y0, Y1) < -0.75 * HalfSpan then
			FixedLo = abs(Y0) < abs(Y1)
			FixedHi = not FixedLo
		end
	end

	local Root
	local AspectRatio = Span * Span / AreaM

	if FixedLo ~= FixedHi then
		AspectRatio = AspectRatio * 2
		Root = FixedLo and S0 or S1
	else
		-- Free at both ends (one plate through the fuselage) or held at both, the root is wherever it passes the COM
		Root = math.Clamp(Dot(Real.Cx, Real.Cy, Real.Cz, Sx, Sy, Sz) / InchToMeter, S0, S1)
	end

	AspectRatio = max(AspectRatio, 0.1)

	-- Spanwise strips, each panel shares its area by overlap
	local Count  = math.Clamp(floor(Span / StripLength + 0.5), 2, MaxStrips)
	local Width  = (S1 - S0) / Count
	local Strips = {}
	local RatioSum, RatioArea = 0, 0
	local HasRods = nil

	-- Where a panel crosses a strip: how much of the strip, and the panel's trailing and leading edge in the middle of that
	local function Cross(P, A, B)
		local From, To = max(A, P.WS0), min(B, P.WS1)
		if To <= From then return 0 end

		local Rear, Front = GetSection(P, P.S0 + (From + To) * 0.5 - P.WS0)

		return To - From, Rear, Front
	end

	-- The strips only see the middle of a panel's outline each, so they're measured against what they see together
	for _, P in ipairs(Panels) do
		P.Seen = 0
		Pause()

		for K = 1, Count do
			local Overlap, Rear, Front = Cross(P, S0 + (K - 1) * Width, S0 + K * Width)

			if Overlap > 0 then P.Seen = P.Seen + Overlap * (Front - Rear) end
		end
	end

	for K = 1, Count do
		local A, B = S0 + (K - 1) * Width, S0 + K * Width
		local SArea, SN, SZero = 0, 0, 0
		local Low, High = math.huge, -math.huge
		local Front, Rear = -math.huge, math.huge
		local Shares, Controls, OnRods = {}, {}, {}

		Pause()

		for PI, P in ipairs(Panels) do
			local Overlap, Back, Lead = Cross(P, A, B)

			if Overlap > 0 then
				-- A tapered panel has more of its area where it's wider
				local Share = P.Seen > 0 and P.Area * Overlap * (Lead - Back) / P.Seen or 0

				SArea = SArea + Share
				SN    = SN + Share * P.WN
				SZero = SZero + Share * P.ZeroLift
				Shares[#Shares + 1] = { PI, Share * InchToMeter * InchToMeter * (IsValid(P.Ent) and P.Ent.ACF_GridArea or 1) }

				-- Chord points forward. Panels one behind the other add up to one longer chord
				local Box = P.WC - (P.C0 + P.C1) * 0.5

				Front, Rear = max(Front, Box + Lead), min(Rear, Box + Back)
				Low, High   = min(Low, P.WN - P.Thick * 0.5), max(High, P.WN + P.Thick * 0.5)

				if P.Control and P.Rod then
					-- All of a rod's props in a strip are one surface, a top and bottom skin don't steer twice
					local R = OnRods[P.Rod]

					if not R then
						R = { PI = PI, Most = 0, Area = 0, From = B, To = A, Front = -math.huge, Rear = math.huge }
						OnRods[P.Rod] = R
					end

					if Share > R.Most then R.PI, R.Most = PI, Share end

					R.Area = R.Area + Share
					R.From, R.To = min(R.From, max(A, P.WS0)), max(R.To, min(B, P.WS1))
					R.Front, R.Rear = max(R.Front, Box + Lead), min(R.Rear, Box + Back)
				elseif P.Control then
					Controls[#Controls + 1] = { PI, Overlap / (B - A), Lead - Back }
				end
			end
		end

		if SArea > 0 then
			local Chord = Front - Rear
			local CC, SS, NN = Front - 0.25 * Chord, (A + B) * 0.5, SN / SArea

			-- A wing box's skins make it as thick as the gap between them
			RatioSum  = RatioSum + SArea * (High - Low) / Chord
			RatioArea = RatioArea + SArea

			local Flaps

			for _, Control in ipairs(Controls) do
				local P = Panels[Control[1]]
				local E = min(Control[3] / Chord, 1)
				local Tau, CmK, CDK = FlapFactors(E)

				Flaps = Flaps or {}
				Flaps[#Flaps + 1] = {
					PI = Control[1], Ent = P.Ent, Sign = P.Control, Frac = Control[2],
					Tau = Tau, CmK = CmK, CDK = CDK, Moving = E > 0.9,
				}
			end

			for Rod, R in pairs(OnRods) do
				local At    = Axes[Rod]
				local Width = R.Front - R.Rear
				local E     = min(Width / Chord, 1)
				local Moves = E > 0.9

				-- One along the front or the middle of the wing doesn't steer it
				if Moves or R.Rear - Rear < 0.1 * Chord then
					local Tau, CmK, CDK = FlapFactors(E)
					local Hinge = At.C + (SS - At.S) * At.Slope
					local Out   = SS - At.S

					HasRods = true
					Flaps   = Flaps or {}
					Flaps[#Flaps + 1] = {
						PI = R.PI, Ent = Rod, Sign = At.Sign, Frac = min((R.To - R.From) / (B - A), 1),
						Tau = Tau * At.Bite, CmK = CmK * At.Bite, CDK = CDK, Moving = Moves, IsRod = true,
						Area = R.Area * InchToMeter * InchToMeter, RodChord = Width * InchToMeter, StripChord = Chord * InchToMeter,
						Arm  = (CC - Hinge) * InchToMeter, Hang = max(abs(Out) - At.Half, 0) * InchToMeter, Side = Out > 0 and 1 or 2,
					}
				end
			end

			Strips[#Strips + 1] = {
				X = (Cx * CC + Sx * SS + Nx * NN) * InchToMeter,
				Y = (Cy * CC + Sy * SS + Ny * NN) * InchToMeter,
				Z = (Cz * CC + Sz * SS + Nz * NN) * InchToMeter,
				S = (SS - Root) * InchToMeter, -- signed distance from the root along the span
				Chord  = Chord * InchToMeter,
				Shares = Shares,
				Flaps  = Flaps,
				Zero   = SZero / SArea, -- added to the angle of attack, cambered and pitched up sections lift at zero
			}
		end
	end

	-- Joints: where each panel's inboard end is, everything further out hangs off it
	-- A panel crossing the root joins at the root
	local Joints = {}

	local function JointAt(Coord, Side)
		for _, J in ipairs(Joints) do
			if J.Side == Side and abs(J.Coord - Coord) < Touching then return J end
		end

		local J = { Coord = Coord, Side = Side, Members = {}, Outboard = {} }
		Joints[#Joints + 1] = J

		return J
	end

	for PI, P in ipairs(Panels) do
		-- Control surfaces hang off the wing in front of them, only an all moving one has a root of its own
		-- A grid fin is a deep box, it holds
		if P.Control and (not AllControls or P.Ent.ACF_GridArea) then continue end

		if P.WS0 < Root - Touching and P.WS1 > Root + Touching then
			table.insert(JointAt(Root, 1).Members, PI)
			table.insert(JointAt(Root, -1).Members, PI)
		elseif P.WS1 <= Root + Touching then
			table.insert(JointAt(P.WS1, -1).Members, PI)
		else
			table.insert(JointAt(P.WS0, 1).Members, PI)
		end
	end

	for _, J in ipairs(Joints) do
		local Coord = (J.Coord - Root) * InchToMeter
		J.S = Coord
		J.Strength = {}

		-- Bending strength of the panels at the joint as one beam: yield * I / distance to the outermost fibre
		-- One solid panel is chord * t^2 / 6, the skins of a box are much stiffer for their weight like a real wing box
		-- Hollow material carries its load in a skin on the outside of it: chord * t * HollowDepth / 6, or a thin wing would need spars to fly
		-- Health is applied per tick
		local Sum, Mid = 0, 0

		for _, PI in ipairs(J.Members) do
			local P = Panels[PI]
			local A = P.Chord * P.Thick

			Sum, Mid = Sum + A, Mid + A * P.WN
		end

		Mid = Mid / max(Sum, 1e-9)

		local Fibre = 0
		local Low, High = math.huge, -math.huge

		for _, PI in ipairs(J.Members) do
			local P = Panels[PI]
			Fibre = max(Fibre, abs(P.WN - Mid) + P.Thick * 0.5)
			Low, High = min(Low, P.WN - P.Thick * 0.5), max(High, P.WN + P.Thick * 0.5)
		end

		-- All of the joint counts as one section, so a wing cut into a top and a bottom half holds as much as one in a single piece
		local Depth = max(High - Low, 0.1)

		Fibre = max(Fibre * InchToMeter, 1e-4)

		for _, PI in ipairs(J.Members) do
			local P = Panels[PI]
			local T, Offset = P.Thick * InchToMeter, (P.WN - Mid) * InchToMeter
			local I = P.Chord * InchToMeter * T * (T * T / 12 + Offset * Offset)

			J.Strength[#J.Strength + 1] = { PI, P.Yield * I / Fibre * max(P.HollowDepth / Depth, 1) }
		end

		-- Everything on this side from here out comes off with it
		for PI, P in ipairs(Panels) do
			local Mid = ((P.WS0 + P.WS1) * 0.5 - Root) * InchToMeter
			if (J.Side > 0 and Mid >= Coord) or (J.Side < 0 and Mid <= Coord) then J.Outboard[#J.Outboard + 1] = PI end
		end

		-- The baseplate is the airframe, it can lift but it never comes off
		J.Breakable = true

		for _, PI in ipairs(J.Members) do
			if Panels[PI].Ent == Base then J.Breakable = false end
		end

		for _, PI in ipairs(J.Outboard) do
			if Panels[PI].Ent == Base then J.Breakable = false end
		end
	end

	-- Thin plates stall early and low, thicker sections hold on longer
	local ThickRatio = RatioArea > 0 and RatioSum / RatioArea or 0.05
	local Camber     = 0

	for _, P in ipairs(Panels) do Camber = Camber + P.Camber * P.Area end
	Camber = Camber / Area
	local Slope = LiftSlope(AspectRatio)
	-- NACA 0012 wings top out near 1.3, a 4412 near 1.5
	local MaxCL = math.Clamp(0.8 + 4 * ThickRatio, 0.8, 1.5) + math.Clamp(5 * Camber, 0, 0.4)

	-- How square its leading edges sit to the air. Shock waves only see what goes straight across them
	local Square, Edges = 0, 0

	for _, P in ipairs(Panels) do Square, Edges = Square + P.Square, Edges + P.Edges end

	-- A flat lying half wing fixed to the body at one end: the body between it and its other half lifts too
	-- Measured from the baseplate's middle, the one line most builds are mirrored about
	local Carry, WingShare = 1, 1

	if FixedLo ~= FixedHi and abs(Nz) > 0.7 then
		local Inner, Outer = FixedLo and S0 or S1, FixedLo and S1 or S0
		local Gap, Tip = abs(Inner) * InchToMeter, abs(Outer) * InchToMeter
		local RootChord = (FixedLo and Lo.Chord0 or Hi.Chord1) * InchToMeter

		Carry, WingShare = Flight.CarryOver(Gap, Tip, AreaM, RootChord * Gap)
	end

	return {
		Index = Index, Panels = Panels, Strips = Strips, Joints = Joints,
		Nx = Nx, Ny = Ny, Nz = Nz, Cx = Cx, Cy = Cy, Cz = Cz, Sx = Sx, Sy = Sy, Sz = Sz,
		Span = Span, FullSpan = FixedLo ~= FixedHi and Span * 2 or Span, Area = AreaM, AspectRatio = AspectRatio, ThickRatio = ThickRatio, StripWidth = Width * InchToMeter,
		SweepCos = Edges > 0 and Square / Edges or 1, IsGrid = IsValid(Panels[1].Ent) and Panels[1].Ent.ACF_GridArea and true or nil,
		Slope = Slope, MaxCL = MaxCL, StallAngle = MaxCL / Slope,
		Carry = Carry, WingShare = WingShare,
		CenterX = 0,
		HasRods = HasRods,
		Upstream = {},
	}
end

--- Finds the lifting panels and wings among the baked convexes. Marks the broad faces it uses in C.TLift.
--- Runs inside the aero bake coroutine, so it can yield.
function Flight.BakeLifting(Convexes, Real, Base, OverBudget, Yield)
	IsOver, Wait = OverBudget, Yield

	local Panels = {}

	for _, C in ipairs(Convexes) do
		if OverBudget() then Yield() end

		-- Most parts can't lift, and one kept from the last bake still won't
		-- and airbrakes work theirs out themselves
		local P = not C.NoPanel and not (IsValid(C.Ent) and C.Ent.ACF_NoLift) and not (IsValid(C.Rod) and C.Rod.IsAirbrake) and MakePanel(C)

		if not P then
			C.NoPanel = true
		else
			Panels[#Panels + 1] = P
			C.TLift = P.Broad
		end
	end

	local Wings = {}
	if #Panels == 0 or not Real then return Wings end

	-- A long baseplate runs under the wing and the tail alike. Grouped with them it would make them one wing
	-- with a chord as long as the aircraft and its lift way up front, so it lifts on its own
	local function IsFloor(P)
		return P.Ent == Base and P.Chord > Slender * P.Span
	end

	-- Group touching coplanar panels
	local Parent = {}
	for I = 1, #Panels do Parent[I] = I end

	for I = 1, #Panels do
		if OverBudget() then Yield() end

		for J = I + 1, #Panels do
			if not IsFloor(Panels[I]) and not IsFloor(Panels[J]) and SamePlaneAndTouching(Panels[I], Panels[J]) then
				local A, B = Find(Parent, I), Find(Parent, J)
				if A ~= B then Parent[A] = B end
			end
		end
	end

	-- How far out the widest wing goes, in inches from the middle
	local HalfSpan = 0
	for _, P in ipairs(Panels) do
		HalfSpan = max(HalfSpan, abs(P.My - Real.Cy / InchToMeter) + P.Span * 0.5 * abs(P.Sy))
	end

	local Groups = {}
	for I = 1, #Panels do
		local R = Find(Parent, I)
		Groups[R] = Groups[R] or {}
		table.insert(Groups[R], Panels[I])
	end

	for _, Group in pairs(Groups) do
		if OverBudget() then Yield() end

		local Wing = BuildWing(Group, Real, Base, #Wings + 1, HalfSpan)

		if Wing and #Wing.Strips > 0 then
			local X, Y, Z, A = 0, 0, 0, 0
			for _, S in ipairs(Wing.Strips) do
				local Share = 0
				for _, Sh in ipairs(S.Shares) do Share = Share + Sh[2] end
				X, Y, Z, A = X + S.X * Share, Y + S.Y * Share, Z + S.Z * Share, A + Share
			end

			Wing.CenterX = A > 0 and X / A or 0
			Wing.MidX, Wing.MidY, Wing.MidZ = Wing.CenterX, A > 0 and Y / A or 0, A > 0 and Z / A or 0
			Wings[#Wings + 1] = Wing
		end
	end

	-- Front to back, so a tail can read the downwash of what's ahead of it in the same tick
	table.sort(Wings, function(A, B) return A.CenterX > B.CenterX end)

	for I, W in ipairs(Wings) do
		W.Index = I

		for J = 1, I - 1 do
			local U = Wings[J]

			if abs(Dot(W.Nx, W.Ny, W.Nz, U.Nx, U.Ny, U.Nz)) > 0.9 and U.CenterX > W.CenterX then
				-- Downwash only reaches what's behind it, within about half its span vertically, where the spans overlap
				local Lo0, Hi0, Lo1, Hi1 = math.huge, -math.huge, math.huge, -math.huge
				local GapSum, GapArea = 0, 0

				for _, S in ipairs(W.Strips) do
					local D = Dot(S.X, S.Y, S.Z, U.Sx, U.Sy, U.Sz)
					Lo0, Hi0 = min(Lo0, D), max(Hi0, D)
				end

				for _, S in ipairs(U.Strips) do
					local D = Dot(S.X, S.Y, S.Z, U.Sx, U.Sy, U.Sz)
					Lo1, Hi1 = min(Lo1, D), max(Hi1, D)
				end

				for _, S in ipairs(W.Strips) do
					GapSum  = GapSum + Dot(S.X, S.Y, S.Z, U.Nx, U.Ny, U.Nz)
					GapArea = GapArea + 1
				end

				local UN = 0
				for _, S in ipairs(U.Strips) do UN = UN + Dot(S.X, S.Y, S.Z, U.Nx, U.Ny, U.Nz) end
				UN = UN / #U.Strips

				local Overlap  = max(0, min(Hi0, Hi1) - max(Lo0, Lo1)) / max(Hi0 - Lo0, 1e-6)
				local Height   = abs(GapSum / GapArea - UN)
				local Strength = Overlap * max(0, 1 - Height / (0.5 * U.Span))

				if Strength > 0 then W.Upstream[#W.Upstream + 1] = { J, Strength } end
			end
		end
	end

	return Wings
end

--- Links every wing strip to the propellers whose slipstream blows over it
function Flight.BakeWash(State, Wings)
	local Base  = State.Base
	local Props = {}

	for Ent in pairs(State.Providers or {}) do
		if IsValid(Ent) and Ent.PropDiameter then
			local Pos  = Base:WorldToLocal(Ent:GetPos())
			local Axis = Base:WorldToLocal(Base:GetPos() + Ent:GetUp())

			Props[#Props + 1] = {
				Ent = Ent, R = Ent.PropDiameter * 0.5,
				X = Pos.x * InchToMeter, Y = Pos.y * InchToMeter, Z = Pos.z * InchToMeter,
				Ax = Axis.x, Ay = Axis.y, Az = Axis.z,
			}
		end
	end

	for _, W in ipairs(Wings) do
		local Half = W.StripWidth * 0.5

		for _, S in ipairs(W.Strips) do
			local Wash

			for _, P in ipairs(Props) do
				local Dx, Dy, Dz = S.X - P.X, S.Y - P.Y, S.Z - P.Z
				local Behind = -(Dx * P.Ax + Dy * P.Ay + Dz * P.Az)

				if Behind > 0 and Behind < 20 * P.R then
					-- The slipstream narrows a little behind the disc
					local Radius = 0.9 * P.R
					local Ox, Oy, Oz = Dx + P.Ax * Behind, Dy + P.Ay * Behind, Dz + P.Az * Behind
					local Along  = Ox * W.Sx + Oy * W.Sy + Oz * W.Sz
					local Across = Ox * Ox + Oy * Oy + Oz * Oz - Along * Along

					if Across < Radius * Radius then
						local Reach = sqrt(Radius * Radius - Across)
						local Cover = min(Along + Half, Reach) - max(Along - Half, -Reach)

						if Cover > 0 then
							Wash = Wash or {}
							Wash[#Wash + 1] = {
								Ent = P.Ent, Frac = min(Cover / (2 * Half), 1),
								-- Half its final speed at the disc, all of it well behind (actuator disc)
								Grow = 0.5 * (1 + Behind / sqrt(Behind * Behind + P.R * P.R)),
								Ax = P.Ax, Ay = P.Ay, Az = P.Az,
							}
						end
					end
				end
			end

			S.Wash = Wash
		end
	end
end

