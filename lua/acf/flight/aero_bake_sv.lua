local ACF    = ACF
local Flight = ACF.Flight

-- Works out which parts of the aircraft's surface the air can touch, from the armor convexes
-- Every triangle gets sample points, each one casts a ray along the surface normal against the rest of the aircraft
-- Anything buried, flush against another part or inside a closed hull hits something and doesn't count
-- Nor does what's down an open tube, like a fuel tank ahead of the jet pipe. The air doesn't get in there to push on it
-- What's left gets merged into bins by facing, sharpness and position, so the per tick cost doesn't depend on prop count
-- Dead convexes are left out, and every convex remembers what it added so it can be taken out the moment it dies

local InchToMeter   = 0.0254
local GridSize      = 32    -- inches
local MaxSamples    = 4096
local MinSampleArea = 16    -- in^2
local SurfaceOffset = 0.1   -- inches
local BinSize       = 120   -- inches
local NormalSteps   = 6     -- about 10 degrees
local CheckEvery    = 1
local CoplanarCos   = math.cos(math.rad(1))
local StillMove     = 0.1   -- inches, parts that moved less than this keep what the last bake found
local StillTurn     = 0.1   -- degrees
local FadeLeast     = 0.3   -- seconds a new bake takes to fade in
local FadeUsual     = 1
local FadeMost      = 3.5
local SharpCos      = math.cos(math.rad(25)) -- edges turning more than this make the flow separate

local sqrt, floor, abs, min, max = math.sqrt, math.floor, math.abs, math.min, math.max
local Yield   = coroutine.yield
local SysTime = SysTime

Flight.AeroBudget = Flight.AeroBudget or 0.0005 -- seconds of baking per tick, shared by every aircraft

local Deadline = 0

local function OverBudget()
	return SysTime() > Deadline
end

local function IsAlive(Convex)
	return Convex.MaxHealth <= 0 or Convex.Health > 0
end

-- Convex triangles and planes in the baseplate frame. Local Y is -Right
local function BuildConvex(Convex, Px, Py, Pz, Fx, Fy, Fz, Lx, Ly, Lz, Ux, Uy, Uz)
	local C = Convex.Centroid
	local Cx = Px + Fx * C.x + Lx * C.y + Ux * C.z
	local Cy = Py + Fy * C.x + Ly * C.y + Uy * C.z
	local Cz = Pz + Fz * C.x + Lz * C.y + Uz * C.z

	local Tris, Planes, Seen = {}, {}, {}
	local NT, NP = 0, 0
	local MinX, MinY, MinZ = math.huge, math.huge, math.huge
	local MaxX, MaxY, MaxZ = -math.huge, -math.huge, -math.huge

	for J, Tri in ipairs(Convex.Tris) do
		if J % 16 == 0 and OverBudget() then Yield() end

		local Base = NT

		for I = 1, 3 do
			local V = Tri[I]
			local X = Px + Fx * V.x + Lx * V.y + Ux * V.z
			local Y = Py + Fy * V.x + Ly * V.y + Uy * V.z
			local Z = Pz + Fz * V.x + Lz * V.y + Uz * V.z

			Tris[NT + 1], Tris[NT + 2], Tris[NT + 3] = X, Y, Z
			NT = NT + 3

			if X < MinX then MinX = X end
			if Y < MinY then MinY = Y end
			if Z < MinZ then MinZ = Z end
			if X > MaxX then MaxX = X end
			if Y > MaxY then MaxY = Y end
			if Z > MaxZ then MaxZ = Z end
		end

		local Ax, Ay, Az = Tris[Base + 1], Tris[Base + 2], Tris[Base + 3]
		local E1x, E1y, E1z = Tris[Base + 4] - Ax, Tris[Base + 5] - Ay, Tris[Base + 6] - Az
		local E2x, E2y, E2z = Tris[Base + 7] - Ax, Tris[Base + 8] - Ay, Tris[Base + 9] - Az
		local Nx = E1y * E2z - E1z * E2y
		local Ny = E1z * E2x - E1x * E2z
		local Nz = E1x * E2y - E1y * E2x
		local Len = sqrt(Nx * Nx + Ny * Ny + Nz * Nz)

		if Len > 1e-9 then
			Nx, Ny, Nz = Nx / Len, Ny / Len, Nz / Len

			if Nx * (Ax - Cx) + Ny * (Ay - Cy) + Nz * (Az - Cz) < 0 then
				Nx, Ny, Nz = -Nx, -Ny, -Nz
			end

			local D = Nx * Ax + Ny * Ay + Nz * Az

			-- Triangles of the same face share a plane. A near miss only costs a duplicate test, never a wrong one
			local NormalKey = (floor(Nx * 1000 + 0.5) + 1000) + 2001 * ((floor(Ny * 1000 + 0.5) + 1000) + 2001 * (floor(Nz * 1000 + 0.5) + 1000))
			local DKey      = floor(D * 100 + 0.5)
			local Bucket    = Seen[NormalKey]

			if not Bucket then
				Bucket = {}
				Seen[NormalKey] = Bucket
			end

			if not Bucket[DKey] then
				Bucket[DKey] = true
				Planes[NP + 1], Planes[NP + 2], Planes[NP + 3], Planes[NP + 4] = Nx, Ny, Nz, D
				NP = NP + 4
			end
		end
	end

	return {
		Tris = Tris, NT = NT, Planes = Planes, NP = NP,
		Cx = Cx, Cy = Cy, Cz = Cz,
		MinX = MinX, MinY = MinY, MinZ = MinZ, MaxX = MaxX, MaxY = MaxY, MaxZ = MaxZ,
		Stamp = 0,
	}
end

-- Cheap box check first, most convexes in a cell aren't anywhere near the ray
local function RayHitsBox(C, Ox, Oy, Oz, IX, IY, IZ)
	local T1, T2 = (C.MinX - Ox) * IX, (C.MaxX - Ox) * IX
	local Enter, Exit = min(T1, T2), max(T1, T2)

	T1, T2 = (C.MinY - Oy) * IY, (C.MaxY - Oy) * IY
	Enter, Exit = max(Enter, min(T1, T2)), min(Exit, max(T1, T2))

	T1, T2 = (C.MinZ - Oz) * IZ, (C.MaxZ - Oz) * IZ
	Enter, Exit = max(Enter, min(T1, T2)), min(Exit, max(T1, T2))

	return Exit >= max(Enter, 0)
end

-- Starting inside counts as a hit
local function RayHitsConvex(C, Ox, Oy, Oz, Ux, Uy, Uz)
	local P = C.Planes
	local Enter, Exit = 0, math.huge

	for I = 1, C.NP, 4 do
		local Nx, Ny, Nz = P[I], P[I + 1], P[I + 2]
		local Den  = Nx * Ux + Ny * Uy + Nz * Uz
		local Dist = Nx * Ox + Ny * Oy + Nz * Oz - P[I + 3]

		if abs(Den) < 1e-12 then
			if Dist > 0 then return false end
		else
			local T = -Dist / Den

			if Den < 0 then
				if T > Enter then Enter = T end
			elseif T < Exit then
				Exit = T
			end

			if Enter > Exit then return false end
		end
	end

	return true
end

local function BuildGrid(Convexes, MinX, MinY, MinZ, MaxX, MaxY, MaxZ)
	local NX = floor((MaxX - MinX) / GridSize) + 1
	local NY = floor((MaxY - MinY) / GridSize) + 1
	local NZ = floor((MaxZ - MinZ) / GridSize) + 1
	local Cells = {}

	for I, C in ipairs(Convexes) do
		if I % 16 == 0 and OverBudget() then Yield() end

		local X0, X1 = floor((C.MinX - MinX) / GridSize), floor((C.MaxX - MinX) / GridSize)
		local Y0, Y1 = floor((C.MinY - MinY) / GridSize), floor((C.MaxY - MinY) / GridSize)
		local Z0, Z1 = floor((C.MinZ - MinZ) / GridSize), floor((C.MaxZ - MinZ) / GridSize)

		for Z = Z0, Z1 do
			for Y = Y0, Y1 do
				for X = X0, X1 do
					local Key  = X + NX * (Y + NY * Z)
					local Cell = Cells[Key]

					if not Cell then
						Cell = {}
						Cells[Key] = Cell
					end

					Cell[#Cell + 1] = C
				end
			end
		end
	end

	return { Cells = Cells, NX = NX, NY = NY, NZ = NZ, MinX = MinX, MinY = MinY, MinZ = MinZ }
end

local Stamp = 0

-- Walks the grid along the ray, testing every convex once
local function RayBlocked(Grid, Own, Ox, Oy, Oz, Ux, Uy, Uz)
	Stamp = Stamp + 1
	Own.Stamp = Stamp

	local NX, NY, NZ, Cells = Grid.NX, Grid.NY, Grid.NZ, Grid.Cells
	local X = floor((Ox - Grid.MinX) / GridSize)
	local Y = floor((Oy - Grid.MinY) / GridSize)
	local Z = floor((Oz - Grid.MinZ) / GridSize)

	local StepX, StepY, StepZ = Ux > 0 and 1 or -1, Uy > 0 and 1 or -1, Uz > 0 and 1 or -1
	local Huge = math.huge
	local NextX = Ux ~= 0 and ((X + (Ux > 0 and 1 or 0)) * GridSize + Grid.MinX - Ox) / Ux or Huge
	local NextY = Uy ~= 0 and ((Y + (Uy > 0 and 1 or 0)) * GridSize + Grid.MinY - Oy) / Uy or Huge
	local NextZ = Uz ~= 0 and ((Z + (Uz > 0 and 1 or 0)) * GridSize + Grid.MinZ - Oz) / Uz or Huge
	local DeltaX = Ux ~= 0 and GridSize / abs(Ux) or Huge
	local DeltaY = Uy ~= 0 and GridSize / abs(Uy) or Huge
	local DeltaZ = Uz ~= 0 and GridSize / abs(Uz) or Huge
	local IX = Ux ~= 0 and 1 / Ux or 1e30
	local IY = Uy ~= 0 and 1 / Uy or 1e30
	local IZ = Uz ~= 0 and 1 / Uz or 1e30

	while X >= 0 and X < NX and Y >= 0 and Y < NY and Z >= 0 and Z < NZ do
		local Cell = Cells[X + NX * (Y + NY * Z)]

		if Cell then
			for I = 1, #Cell do
				local C = Cell[I]

				if C.Stamp ~= Stamp then
					C.Stamp = Stamp
					if RayHitsBox(C, Ox, Oy, Oz, IX, IY, IZ) and RayHitsConvex(C, Ox, Oy, Oz, Ux, Uy, Uz) then return true end
				end
			end
		end

		if NextX < NextY and NextX < NextZ then
			X, NextX = X + StepX, NextX + DeltaX
		elseif NextY < NextZ then
			Y, NextY = Y + StepY, NextY + DeltaY
		else
			Z, NextZ = Z + StepZ, NextZ + DeltaZ
		end
	end

	return false
end

local Slant = math.sqrt(0.5)

-- Whether a face looking forward or back sits deep in a tube: straight out is clear, but nothing 45 degrees off it is
local function DownTube(Grid, Own, X, Y, Z, Nx, Ny, Nz)
	local Side = sqrt(Nx * Nx + Ny * Ny)
	local Sx, Sy = -Ny / Side, Nx / Side
	local Tx, Ty, Tz = -Nz * Sy, Nz * Sx, Nx * Sy - Ny * Sx

	return RayBlocked(Grid, Own, X, Y, Z, (Nx + Tx) * Slant, (Ny + Ty) * Slant, (Nz + Tz) * Slant)
		and RayBlocked(Grid, Own, X, Y, Z, (Nx - Tx) * Slant, (Ny - Ty) * Slant, (Nz - Tz) * Slant)
		and RayBlocked(Grid, Own, X, Y, Z, (Nx + Sx) * Slant, (Ny + Sy) * Slant, Nz * Slant)
		and RayBlocked(Grid, Own, X, Y, Z, (Nx - Sx) * Slant, (Ny - Sy) * Slant, Nz * Slant)
end

-- 0 smooth, 1 sharp, 2 a wing's top or bottom. Wings handle their own pressure, only friction stays here
local SMOOTH, SHARP, LIFTING = 0, 1, 2

local function BinKey(Nx, Ny, Nz, X, Y, Z, Kind)
	local Steps  = 2 * NormalSteps + 1
	local Normal = (floor(Nx * NormalSteps + 0.5) + NormalSteps)
		+ Steps * ((floor(Ny * NormalSteps + 0.5) + NormalSteps)
		+ Steps * (floor(Nz * NormalSteps + 0.5) + NormalSteps))
	local Cell = (floor(X / BinSize) + 512) + 1024 * ((floor(Y / BinSize) + 512) + 1024 * (floor(Z / BinSize) + 512))

	return Kind + 3 * (Normal + Steps ^ 3 * Cell)
end

-- Flat per tick layout, 8 numbers per bin: area (m^2), position (m), normal, kind
local Stride = 8
Flight.AeroStride = Stride

local function Derive(Aero, Index)
	local S    = Aero.Sums[Index]
	local Flat = Aero.Bins
	local I    = (Index - 1) * Stride
	local A    = S[1]
	local Nx, Ny, Nz = S[5], S[6], S[7]
	local Len  = sqrt(Nx * Nx + Ny * Ny + Nz * Nz)

	if A <= 1e-6 or Len < 1e-9 then
		for K = 1, Stride do Flat[I + K] = 0 end
		return
	end

	Flat[I + 1] = A * InchToMeter * InchToMeter
	Flat[I + 2] = S[2] / A * InchToMeter
	Flat[I + 3] = S[3] / A * InchToMeter
	Flat[I + 4] = S[4] / A * InchToMeter
	Flat[I + 5] = Nx / Len
	Flat[I + 6] = Ny / Len
	Flat[I + 7] = Nz / Len
	Flat[I + 8] = S[8]
end

-- Builds the triangle adjacency of one convex and decides which triangles are sharp
local function MarkSharpness(C)
	local T     = C.Tris
	local Edges = {}
	local Sharp = {}
	local Exp, Area, TNx, TNy, TNz = C.TExp, C.TArea, C.TNx, C.TNy, C.TNz
	local Count = #Area
	local Best  = {}
	local MinX, MinY, MinZ = C.MinX, C.MinY, C.MinZ

	-- 0.05 in grid relative to the convex, 17 bits per axis fits a double exactly up to 6500 in across
	local function VertexKey(I)
		return floor((T[I] - MinX) * 20 + 0.5) + 131072 * (floor((T[I + 1] - MinY) * 20 + 0.5) + 131072 * floor((T[I + 2] - MinZ) * 20 + 0.5))
	end

	local function Link(J, A, B)
		if A > B then A, B = B, A end

		local Row = Edges[A]
		if not Row then
			Row = {}
			Edges[A] = Row
		end

		local Other = Row[B]

		if Other then
			-- Only exposed neighbors that aren't part of the same flat face count
			local Dot = TNx[J] * TNx[Other] + TNy[J] * TNy[Other] + TNz[J] * TNz[Other]

			if Dot < CoplanarCos then
				if Area[Other] > 0 and Exp[Other] / Area[Other] > 0.5 and Dot > (Best[J] or -2) then Best[J] = Dot end
				if Area[J] > 0 and Exp[J] / Area[J] > 0.5 and Dot > (Best[Other] or -2) then Best[Other] = Dot end
			end
		else
			Row[B] = J
		end
	end

	for J = 1, Count do
		if J % 8 == 0 and OverBudget() then Yield() end

		local I = (J - 1) * 9 + 1
		local K1, K2, K3 = VertexKey(I), VertexKey(I + 3), VertexKey(I + 6)

		Link(J, K1, K2)
		Link(J, K2, K3)
		Link(J, K3, K1)
	end

	-- No usable neighbor at all counts as sharp
	for J = 1, Count do
		Sharp[J] = (Best[J] or -2) < SharpCos
	end

	C.TSharp = Sharp
end

-- Sums up a convex's exposed triangles by the bin they belong in: area, area times position, area times normal, kind
local function BinConvex(C)
	local Binned = {}
	local Exp, PX, PY, PZ, TNx, TNy, TNz, Sharp = C.TExp, C.TPX, C.TPY, C.TPZ, C.TNx, C.TNy, C.TNz, C.TSharp
	local Lift = C.TLift

	for J = 1, #Exp do
		if J % 64 == 0 and OverBudget() then Yield() end

		local A = Exp[J]

		if A > 0 then
			local Kind = (Lift and Lift[J]) and LIFTING or (Sharp[J] and SHARP or SMOOTH)
			local Key  = BinKey(TNx[J], TNy[J], TNz[J], PX[J] / A, PY[J] / A, PZ[J] / A, Kind)
			local P    = Binned[Key]

			if not P then
				P = { 0, 0, 0, 0, 0, 0, 0, Kind }
				Binned[Key] = P
			end

			P[1], P[2], P[3], P[4] = P[1] + A, P[2] + PX[J], P[3] + PY[J], P[4] + PZ[J]
			P[5], P[6], P[7] = P[5] + A * TNx[J], P[6] + A * TNy[J], P[7] + A * TNz[J]
		end
	end

	C.Binned = Binned
end

-- Whether a part is still where the last bake had it
local function IsStill(Pose, Was)
	if not Was then return false end

	local P, W = Pose[1], Was[1]
	local A, B = Pose[2], Was[2]

	return abs(P.x - W.x) < StillMove and abs(P.y - W.y) < StillMove and abs(P.z - W.z) < StillMove
		and abs(math.AngleDifference(A.p, B.p)) < StillTurn and abs(math.AngleDifference(A.y, B.y)) < StillTurn
		and abs(math.AngleDifference(A.r, B.r)) < StillTurn
end

-- How big the body is for its length, for the shock waves it makes: 9 pi / 2 times its thickest cross section over its length, squared.
-- The cross section is halfway between what it shows from the front, where parts one behind the other count more than once,
-- and from behind, where open jet pipes don't count
local function MeasureBody(Aero)
	local Bins = Aero.Bins
	local Front, Rear, SumY, SumZ = 0, 0, 0, 0

	for I = 1, Aero.NBins, Stride do
		local Facing = Bins[I] * Bins[I + 4]

		if Bins[I + 7] == LIFTING then
			Facing = 0
		elseif Facing > 0 then
			Front = Front + Facing
			SumY, SumZ = SumY + Facing * Bins[I + 2], SumZ + Facing * Bins[I + 3]
		else
			Rear = Rear - Facing
		end
	end

	local Section = (Front + Rear) * 0.5

	Aero.Shock  = Aero.Lx > 0 and 4.5 * math.pi * (Section / Aero.Lx) ^ 2 or 0
	Aero.ShockY = Front > 0 and SumY / Front or 0
	Aero.ShockZ = Front > 0 and SumZ / Front or 0
end

--- With Last, only what moved since that bake gets looked at again and the rest is taken from it.
--- What a moving wing covers or lays bare on the fuselage waits for the full bake once it stops
local function Bake(State, Last)
	local Base = State.Base
	local Convexes = {}
	local Built = {}
	local MinX, MinY, MinZ = math.huge, math.huge, math.huge
	local MaxX, MaxY, MaxZ = -math.huge, -math.huge, -math.huge
	local TotalArea = 0
	local Dead = {}

	-- Bodies can change while this is yielding, so walk a copy
	-- Where they all are gets read in one go, or a wing that's sweeping would be further round on one side than the other
	local Ents, Poses = {}, {}
	local Rods = {}

	for Ent, Entry in pairs(State.Bodies) do
		if IsValid(Ent) and IsValid(Base) then
			Ents[#Ents + 1] = Ent

			if Ent == Base then
				Poses[Ent] = { vector_origin, angle_zero }
			else
				-- Control rods at neutral
				local Pos, Ang = Flight.GetNeutralPose(Ent)

				Poses[Ent] = { Base:WorldToLocal(Pos), Base:WorldToLocalAngles(Ang) }
			end

			-- The mass side compares against this before asking for another bake
			Entry.AeroX, Entry.AeroY, Entry.AeroZ = Entry.X / InchToMeter, Entry.Y / InchToMeter, Entry.Z / InchToMeter
			Entry.AeroP, Entry.AeroYaw, Entry.AeroR = Entry.P, Entry.Yaw, Entry.R
		end
	end

	-- Gather the live convexes
	for _, Ent in ipairs(Ents) do
		if OverBudget() then Yield() end
		if IsValid(Ent) and Ent.IsSweep then Rods[Ent] = true end

		local Mesh = IsValid(Ent) and IsValid(Base) and Ent.ACF_Volumetric_Mesh

		-- Landing gear works out its own drag, only while it's down
		if Mesh and Mesh.Convexes and not Ent.ACF_NoAeroBake then
			local Still = Last and IsStill(Poses[Ent], Last.Poses[Ent])

			-- From where it was looked at, or creeping along slower than that it'd never count as moved
			if Still then Poses[Ent] = Last.Poses[Ent] end

			local Pos, Ang = Poses[Ent][1], Poses[Ent][2]
			local F, R, U = Ang:Forward(), Ang:Right(), Ang:Up()
			local Rod = Flight.GetRod(Ent)

			if Rod then Rods[Rod] = true end

			for _, Convex in ipairs(Mesh.Convexes) do
				if OverBudget() then Yield() end

				local Old = Still and Last.Built[Convex]

				if not IsAlive(Convex) then
					Dead[Convex] = true
				elseif Old then
					Convexes[#Convexes + 1], Built[Convex] = Old, Old

					MinX, MinY, MinZ = min(MinX, Old.MinX), min(MinY, Old.MinY), min(MinZ, Old.MinZ)
					MaxX, MaxY, MaxZ = max(MaxX, Old.MaxX), max(MaxY, Old.MaxY), max(MaxZ, Old.MaxZ)
					TotalArea = TotalArea + Old.Area
				elseif Convex.Tris and #Convex.Tris > 0 then
					local C = BuildConvex(Convex, Pos.x, Pos.y, Pos.z, F.x, F.y, F.z, -R.x, -R.y, -R.z, U.x, U.y, U.z)
					C.Source, C.Ent, C.Rod = Convex, Ent, Rod
					Convexes[#Convexes + 1], Built[Convex] = C, C

					MinX, MinY, MinZ = min(MinX, C.MinX), min(MinY, C.MinY), min(MinZ, C.MinZ)
					MaxX, MaxY, MaxZ = max(MaxX, C.MaxX), max(MaxY, C.MaxY), max(MaxZ, C.MaxZ)

					local T = C.Tris
					local Area, TNx, TNy, TNz = {}, {}, {}, {}
					local Sum = 0

					for I = 1, C.NT, 9 do
						local Ax, Ay, Az = T[I], T[I + 1], T[I + 2]
						local E1x, E1y, E1z = T[I + 3] - Ax, T[I + 4] - Ay, T[I + 5] - Az
						local E2x, E2y, E2z = T[I + 6] - Ax, T[I + 7] - Ay, T[I + 8] - Az
						local Nx, Ny, Nz = E1y * E2z - E1z * E2y, E1z * E2x - E1x * E2z, E1x * E2y - E1y * E2x
						local Len = sqrt(Nx * Nx + Ny * Ny + Nz * Nz)
						local J   = #Area + 1

						if Len > 1e-9 then
							Nx, Ny, Nz = Nx / Len, Ny / Len, Nz / Len
							if Nx * (Ax - C.Cx) + Ny * (Ay - C.Cy) + Nz * (Az - C.Cz) < 0 then Nx, Ny, Nz = -Nx, -Ny, -Nz end
						end

						Area[J], TNx[J], TNy[J], TNz[J] = 0.5 * Len, Nx, Ny, Nz
						Sum = Sum + 0.5 * Len
					end

					C.Area, TotalArea = Sum, TotalArea + Sum

					C.TArea, C.TNx, C.TNy, C.TNz = Area, TNx, TNy, TNz
				end
			end
		end
	end

	if #Convexes == 0 then
		return { Sums = {}, Bins = {}, ByConvex = {}, Wings = {}, Dead = Dead, Built = Built, Poses = Poses, Lifters = {}, NBins = 0, Wetted = 0, Total = 0, Convexes = 0, Samples = 0, Lx = 0, Ly = 0, Lz = 0 }
	end

	local Grid    = BuildGrid(Convexes, MinX - GridSize, MinY - GridSize, MinZ - GridSize, MaxX + GridSize, MaxY + GridSize, MaxZ + GridSize)
	local Density = min(1 / MinSampleArea, MaxSamples / TotalArea)
	local Counter = 0

	-- Sample every triangle, keep how much of it the air touches and where
	for _, C in ipairs(Convexes) do
		if C.TExp then continue end -- from the last bake

		local T = C.Tris
		local Area, TNx, TNy, TNz = C.TArea, C.TNx, C.TNy, C.TNz
		local Exp, PX, PY, PZ = {}, {}, {}, {}

		for J = 1, #Area do
			local I = (J - 1) * 9 + 1
			local A = Area[J]
			Exp[J], PX[J], PY[J], PZ[J] = 0, 0, 0, 0

			if A > 0 then
				local Ax, Ay, Az = T[I], T[I + 1], T[I + 2]
				local E1x, E1y, E1z = T[I + 3] - Ax, T[I + 4] - Ay, T[I + 5] - Az
				local E2x, E2y, E2z = T[I + 6] - Ax, T[I + 7] - Ay, T[I + 8] - Az
				local Nx, Ny, Nz = TNx[J], TNy[J], TNz[J]
				local Count      = max(1, floor(A * Density + 0.5))
				local SampleArea = A / Count

				for K = 1, Count do
					Counter = Counter + 1
					if Counter % CheckEvery == 0 and OverBudget() then Yield() end

					-- R2 sequence, spread evenly over the triangle
					local R1 = (0.5 + K * 0.7548776662466927) % 1
					local R2 = (0.5 + K * 0.5698402909980532) % 1
					local S  = sqrt(R1)
					local WB, WC = S * (1 - R2), S * R2
					local X = Ax + E1x * WB + E2x * WC
					local Y = Ay + E1y * WB + E2y * WC
					local Z = Az + E1z * WB + E2z * WC

					local Ox, Oy, Oz = X + Nx * SurfaceOffset, Y + Ny * SurfaceOffset, Z + Nz * SurfaceOffset

					if not RayBlocked(Grid, C, Ox, Oy, Oz, Nx, Ny, Nz) and not (abs(Nx) > 0.7 and DownTube(Grid, C, Ox, Oy, Oz, Nx, Ny, Nz)) then
						Exp[J] = Exp[J] + SampleArea
						PX[J], PY[J], PZ[J] = PX[J] + SampleArea * X, PY[J] + SampleArea * Y, PZ[J] + SampleArea * Z
					end
				end
			end
		end

		C.TExp, C.TPX, C.TPY, C.TPZ = Exp, PX, PY, PZ
	end

	-- Sharpness needs every triangle's exposure first
	for _, C in ipairs(Convexes) do
		if OverBudget() then Yield() end
		if not C.TSharp then MarkSharpness(C) end
	end

	-- Wings need exposure too, and decide which faces the drag leaves alone
	local MP    = State.MassProperties

	for Rod in pairs(Rods) do
		if IsValid(Rod) and IsValid(Base) then Flight.FaceRod(Rod, Base) end
	end

	local Wings = Flight.BakeLifting(Convexes, MP and MP.Real, Base, OverBudget, Yield)

	Flight.BakeWash(State, Wings)

	for Rod in pairs(Rods) do
		if MP and IsValid(Rod) then
			if Rod.IsAirbrake then
				Flight.MeasureAirbrake(Rod, Base, MP.Real, function() if OverBudget() then Yield() end end)
			else
				Rod.Plate = nil
			end
		end
	end

	-- Bin it, remembering what each convex put where
	local Aero = { Sums = {}, Bins = {}, ByConvex = {}, Wetted = 0, Wings = Wings, Lifters = {}, Built = Built, Poses = Poses }

	for _, W in ipairs(Wings) do
		for _, P in ipairs(W.Panels) do Aero.Lifters[P.Ent] = true end
	end

	local Index, NBins = {}, 0

	for _, C in ipairs(Convexes) do
		if OverBudget() then Yield() end

		-- What it adds under each key is the same every time for a part that didn't move
		if not C.Binned then BinConvex(C) end

		local Parts = {}

		for Key, P in pairs(C.Binned) do
			local B = Index[Key]

			if not B then
				NBins = NBins + 1
				B = NBins
				Index[Key] = B
				Aero.Sums[B] = { 0, 0, 0, 0, 0, 0, 0, P[8] }
			end

			local S = Aero.Sums[B]

			for K = 1, 7 do S[K] = S[K] + P[K] end

			Parts[B] = P
			Aero.Wetted = Aero.Wetted + P[1]
		end

		if next(Parts) then Aero.ByConvex[C.Source] = Parts end
	end

	for B = 1, NBins do
		if B % 64 == 0 and OverBudget() then Yield() end
		Derive(Aero, B)
	end

	Aero.NBins    = NBins * Stride
	Aero.Wetted   = Aero.Wetted * InchToMeter * InchToMeter
	Aero.Total    = TotalArea * InchToMeter * InchToMeter
	Aero.Convexes = #Convexes
	Aero.Dead     = Dead
	Aero.NDead    = table.Count(Dead)
	Aero.Samples  = Counter
	Aero.Lx       = (MaxX - MinX) * InchToMeter
	Aero.Ly       = (MaxY - MinY) * InchToMeter
	Aero.Lz       = (MaxZ - MinZ) * InchToMeter

	MeasureBody(Aero)

	return Aero
end

--- Takes a convex's surface out of the bins right away.
function Flight.RemoveAeroConvex(Aero, Convex)
	local Parts = Aero.ByConvex[Convex]
	if not Parts then return false end

	Aero.ByConvex[Convex] = nil
	Aero.Version = (Aero.Version or 0) + 1

	for B, P in pairs(Parts) do
		local S = Aero.Sums[B]

		for K = 1, 7 do S[K] = S[K] - P[K] end

		Aero.Wetted = Aero.Wetted - P[1] * InchToMeter * InchToMeter
		Derive(Aero, B)
	end

	return true
end

--- Starts a new bake for the aircraft unless one is already running. The old result is used until it finishes.
--- Moving is for wings on the move, that one only looks at the parts that did
function Flight.StartAeroBake(State, Moving)
	-- A wing starts to move while the whole aircraft is being looked at: that's out of date already and takes seconds.
	-- The full one comes again after it stops
	if Moving and State.AeroJob and not State.AeroPartial and State.AeroLast then
		State.AeroJob, State.AeroAgainFull = nil, false
		State.AeroSteps, State.AeroWork = 0, 0
	end

	if State.AeroJob then
		State.AeroAgain     = true
		State.AeroAgainFull = State.AeroAgainFull or not Moving
		return
	end

	State.AeroDirty     = false
	State.AeroAgain     = false
	State.AeroAgainFull = false
	State.AeroPartial   = Moving and State.AeroLast and true or false
	State.AeroJob       = coroutine.create(Bake)
	State.AeroStart = SysTime()
end

--- Puts a finished bake to use. It fades in over about as long as they take to come in, so a wing that sweeps
--- or folds flies as smoothly as it moves instead of jumping from one shape to the next
function Flight.SwapAero(State, Result)
	-- One still fading in gets to finish first
	if State.AeroFrom then
		State.AeroNext = Result
		return
	end

	local Now   = CurTime()
	local Since = Now - (State.AeroSwapped or -math.huge)

	-- Anything that died while this was baking or waiting
	for Convex in pairs(Result.ByConvex) do
		if not IsAlive(Convex) then
			Flight.RemoveAeroConvex(Result, Convex)
			Result.Dead[Convex] = true
		end
	end

	State.AeroFrom     = State.Aero
	State.AeroFade     = Since < FadeMost and max(Since, FadeLeast) or FadeUsual
	State.AeroSwapped  = Now
	State.Aero         = Result
	State.DeadConvexes = Result.Dead
end

--- How far the newest bake has faded in, 0 to 1, and the one it's replacing. Nil for that once it's done
function Flight.GetAeroFade(State)
	if not State.AeroFrom then return 1 end

	local Share = (CurTime() - State.AeroSwapped) / State.AeroFade
	if Share < 1 then return Share, State.AeroFrom end

	local Next = State.AeroNext

	State.AeroFrom, State.AeroNext = nil, nil

	if not Next then return 1 end

	Flight.SwapAero(State, Next)

	return 0, State.AeroFrom
end

local Jobs     = {}
local Rotation = 0

local function FinishJob(State, Result)
	State.AeroJob   = nil
	State.AeroTime  = SysTime() - State.AeroStart
	State.AeroTicks = State.AeroSteps
	State.AeroCPU   = State.AeroWork
	State.AeroSteps = 0
	State.AeroWork  = 0

	State.AeroLast = Result

	Flight.SwapAero(State, Result)

	-- The full one that settles it once nothing moves anymore
	if State.AeroPartial then State.AeroDirty = true end

	if State.AeroAgain then Flight.StartAeroBake(State, not State.AeroAgainFull) end
end

--- Runs the bake jobs of every aircraft for up to Budget seconds, starting with a different one each tick.
function Flight.RunAeroJobs(Aircraft, Budget)
	local Count = 0

	for _, State in pairs(Aircraft) do
		if State.AeroJob then
			Count = Count + 1
			Jobs[Count] = State
		end
	end

	if Count == 0 then return end

	Deadline = SysTime() + Budget
	Rotation = Rotation + 1

	for I = 0, Count - 1 do
		local State = Jobs[(Rotation + I) % Count + 1]
		local Job   = State.AeroJob
		local Start = SysTime()
		local Ok, Result = coroutine.resume(Job, State, State.AeroPartial and State.AeroLast)

		State.AeroSteps = (State.AeroSteps or 0) + 1
		State.AeroWork  = (State.AeroWork or 0) + SysTime() - Start

		if not Ok then
			State.AeroJob = nil
			ErrorNoHalt("ACF flight aero bake failed: " .. tostring(Result) .. "\n")
		elseif coroutine.status(Job) == "dead" then
			FinishJob(State, Result)
		end

		if OverBudget() then break end
	end

	for I = 1, Count do Jobs[I] = nil end
end

--- A convex got damaged or repaired. Dying takes it out now and rebakes for whatever it was covering.
function Flight.OnConvexHealthChanged(State, Ent, ConvexID)
	local Mesh   = Ent.ACF_Volumetric_Mesh
	local Convex = Mesh and Mesh.Convexes and Mesh.Convexes[ConvexID]
	if not Convex then return end

	-- Wings reread their panels' health on the next lift
	State.HealthStamp = (State.HealthStamp or 0) + 1

	local Aero = State.Aero

	if not IsAlive(Convex) then
		if Aero and Aero.ByConvex[Convex] then Flight.RemoveAeroConvex(Aero, Convex) end
		if State.AeroFrom and State.AeroFrom.ByConvex[Convex] then Flight.RemoveAeroConvex(State.AeroFrom, Convex) end
		if not State.DeadConvexes then State.DeadConvexes = {} end

		-- Whatever it was covering shows up with the next bake
		if not State.DeadConvexes[Convex] then
			State.DeadConvexes[Convex] = true
			Flight.StartAeroBake(State)
		end
	elseif State.DeadConvexes and State.DeadConvexes[Convex] then
		State.DeadConvexes[Convex] = nil
		State.AeroDirty = true
	end
end
