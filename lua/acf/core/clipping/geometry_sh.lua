local ACF      = ACF
local Clipping = ACF.Clipping
local Abs      = math.abs

-- Clips are Improved Clipping's: { Normal, Distance, Seal, Inside } in entity-local space, keeping the Normal side.
-- Meshes are lists of convexes, each a flat list of triangle vertices, as ACF.ModelData.GetModelMesh returns.

local ON_PLANE      = 0.01 -- Units a vertex can sit off a clip plane and still lie on its cut
local MIN_THICKNESS = 1    -- Units, as GetConvexThickness measures it: a wide slab measures its thickness, a cube a third of its side

local function Push(List, A, B, C)
	local Count = #List

	List[Count + 1] = A
	List[Count + 2] = B
	List[Count + 3] = C
end

-- Keeps the parts of the triangles in front of the plane, in their original winding
local function ClipTriangles(Verts, Normal, Distance)
	local Result = {}

	for I = 1, #Verts - 2, 3 do
		local A, B, C    = Verts[I], Verts[I + 1], Verts[I + 2]
		local DA, DB, DC = Normal:Dot(A) - Distance, Normal:Dot(B) - Distance, Normal:Dot(C) - Distance
		local InA, InB, InC = DA > 0, DB > 0, DC > 0

		if InA == InB and InB == InC then
			if InA then Push(Result, A, B, C) end
		else
			-- P is alone on its side of the plane, Q and R follow it in winding order
			local P, Q, R, DP, DQ, DR, InP

			if InB == InC then
				P, Q, R, DP, DQ, DR, InP = A, B, C, DA, DB, DC, InA
			elseif InA == InC then
				P, Q, R, DP, DQ, DR, InP = B, C, A, DB, DC, DA, InB
			else
				P, Q, R, DP, DQ, DR, InP = C, A, B, DC, DA, DB, InC
			end

			local PQ = P + (Q - P) * (DP / (DP - DQ))
			local PR = P + (R - P) * (DP / (DP - DR))

			if InP then
				Push(Result, P, PQ, PR)
			else
				Push(Result, PQ, Q, R)
				Push(Result, PQ, R, PR)
			end
		end
	end

	return Result
end

-- 1 if the convex's triangles wind so (B - A) x (C - A) points outwards, -1 otherwise
local function GetWinding(Verts)
	local Center = Vector()

	for I = 1, #Verts do Center:Add(Verts[I]) end

	Center:Div(#Verts)

	for I = 1, #Verts - 2, 3 do
		local A = Verts[I]
		local Facing = (Verts[I + 1] - A):Cross(Verts[I + 2] - A):Dot(A - Center)

		if Abs(Facing) > 1e-6 then return Facing > 0 and 1 or -1 end
	end

	return 1
end

local function IsClockwise(O, A, B)
	return (A.U - O.U) * (B.V - O.V) - (A.V - O.V) * (B.U - O.U) <= 0
end

local function SortPoints(A, B)
	if A.U ~= B.U then return A.U < B.U end

	return A.V < B.V
end

-- Seals a plane's cut through a closed convex body, given the body's vertices lying on the plane: their hull, fanned
-- into triangles that face away from the kept side
local function BuildCap(Points, Normal, Winding)
	local Cap = {}
	if #Points < 3 then return Cap end

	local Angles = Normal:Angle()
	local Right, Up = Angles:Right(), Angles:Up()

	for I, Point in ipairs(Points) do
		Points[I] = { Pos = Point, U = Point:Dot(Right), V = Point:Dot(Up) }
	end

	table.sort(Points, SortPoints)

	-- Monotone chain, dropping repeated and collinear points
	local Hull = {}

	for Pass = 1, 2 do
		local Start = #Hull

		for Step = 1, #Points do
			local Point = Points[Pass == 1 and Step or #Points + 1 - Step]

			while #Hull >= Start + 2 and IsClockwise(Hull[#Hull - 1], Hull[#Hull], Point) do
				Hull[#Hull] = nil
			end

			Hull[#Hull + 1] = Point
		end

		Hull[#Hull] = nil -- Each half's last point starts the other
	end

	if #Hull < 3 then return Cap end

	local First = Hull[1].Pos
	local Flip  = (Hull[2].Pos - First):Cross(Hull[3].Pos - First):Dot(Normal) * Winding > 0

	for I = 2, #Hull - 1 do
		local B, C = Hull[I].Pos, Hull[I + 1].Pos

		if Flip then
			Push(Cap, First, C, B)
		else
			Push(Cap, First, B, C)
		end
	end

	return Cap
end

local function CollectOnPlane(Points, Verts, Normal, Distance)
	for I = 1, #Verts do
		local Vert = Verts[I]

		if Abs(Normal:Dot(Vert) - Distance) < ON_PLANE then Points[#Points + 1] = Vert end
	end
end

--- Cuts a closed convex with the clips, sealing every cut so each later one is taken through a closed body.
--- @param Verts table # The convex's triangle vertices
--- @param Clips table # Improved Clipping clips
--- @return table? # What is left of the convex's own triangles, nil if the clips remove all of it
--- @return table? # Per clip index, the triangles sealing its cut, facing out of the body
function Clipping.CutConvex(Verts, Clips)
	local Winding = GetWinding(Verts)
	local Surface = Verts
	local Caps    = {}

	for I, Clip in ipairs(Clips) do
		local Normal, Distance = Clip.Normal, Clip.Distance
		local Points = {}

		Surface = ClipTriangles(Surface, Normal, Distance)

		local Left = #Surface

		for J = 1, I - 1 do
			Caps[J] = ClipTriangles(Caps[J], Normal, Distance)
			Left    = Left + #Caps[J]

			CollectOnPlane(Points, Caps[J], Normal, Distance)
		end

		if Left == 0 then return end

		CollectOnPlane(Points, Surface, Normal, Distance)

		Caps[I] = BuildCap(Points, Normal, Winding)
	end

	return Surface, Caps
end

local function GetConvexVolume(Verts)
	local Center = Vector()
	local Volume = 0

	for I = 1, #Verts do Center:Add(Verts[I]) end

	Center:Div(#Verts)

	-- One tetrahedron per triangle from a point inside, so the triangles' winding doesn't matter
	for I = 1, #Verts - 2, 3 do
		local A = Verts[I] - Center

		Volume = Volume + Abs(A:Dot((Verts[I + 1] - Center):Cross(Verts[I + 2] - Center)))
	end

	return Volume / 6
end

-- Twice the volume over the area, as volumetrics' MinWidth: about the thickness of a slab
local function GetConvexThickness(Verts)
	local Area = 0

	for I = 1, #Verts - 2, 3 do
		local A = Verts[I]

		Area = Area + (Verts[I + 1] - A):Cross(Verts[I + 2] - A):Length() * 0.5
	end

	return Area > 0 and 2 * GetConvexVolume(Verts) / Area or 0
end

--- Cuts every convex of a mesh with the clips, keeping each one closed.
--- @return table? # The clipped mesh, nil if the clips remove all of it
function Clipping.ClipMesh(Mesh, Clips)
	local Result = {}

	for _, Verts in ipairs(Mesh) do
		local Surface, Caps = Clipping.CutConvex(Verts, Clips)

		if Surface then
			local Closed = {}

			for I = 1, #Surface do Closed[I] = Surface[I] end

			for _, Cap in ipairs(Caps) do
				for I = 1, #Cap do Closed[#Closed + 1] = Cap[I] end
			end

			-- Slivers left by a cut make degenerate physics, so they count as cut away
			if GetConvexThickness(Closed) >= MIN_THICKNESS then Result[#Result + 1] = Closed end
		end
	end

	if Result[1] then return Result end
end

--- Returns the volume of a mesh of closed convexes, in cubic units.
function Clipping.GetMeshVolume(Mesh)
	local Volume = 0

	for _, Verts in ipairs(Mesh) do
		if Verts[1] then Volume = Volume + GetConvexVolume(Verts) end
	end

	return Volume
end

--- Returns the share of the mesh's volume the clips leave, 1 if they would leave nothing.
function Clipping.GetVolumeRatio(Mesh, Clips)
	local Full    = Clipping.GetMeshVolume(Mesh)
	local Clipped = Full > 0 and Clipping.ClipMesh(Mesh, Clips)

	if not Clipped then return 1 end

	return math.min(1, Clipping.GetMeshVolume(Clipped) / Full)
end
