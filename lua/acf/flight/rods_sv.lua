local ACF    = ACF
local Flight = ACF.Flight

-- Control rods: whatever is parented to one turns with it
-- The aircraft is always measured as if every rod sat at neutral, and the angle is worked in on top. Or every move of the stick would need a new bake

local InchToMeter = 0.0254
local MaxDepth    = 16   -- parents to look through
local PushFrom    = 0.7  -- share of its strength the air starts pushing it back from
local LeastAngle  = 0.5  -- degrees it always gets
local MaxAngle    = 90
local EaseRate    = 3    -- 1/s, how fast it gets its travel back
local SnapAt      = 1.5  -- times its strength, for a few ticks in a row
local SnapAtOnce  = 2.5
local SnapTicks   = 3
local DebrisLife  = 20   -- seconds
local PlateDrag   = 1.28 -- of a flat plate square to the air
local FlushSine   = math.sin(math.rad(10)) -- an airbrake is only all the way out of the skin from this angle on
local GridCells   = 24   -- a side, for the outline of an airbrake

local abs, min, max, floor, sqrt, sin, cos = math.abs, math.min, math.max, math.floor, math.sqrt, math.sin, math.cos

Flight.Rods = Flight.Rods or {}

--- The closest control rod an entity hangs off, or nil. Swing wings don't count, those really move and get measured where they are
function Flight.GetRod(Ent)
	if not next(Flight.Rods) then return end

	for _ = 1, MaxDepth do
		if not IsValid(Ent) then return end
		if Ent.ACF_ControlRod and not Ent.IsSweep then return Ent end

		Ent = Ent:GetParent()
	end
end

--- Where an entity would be with every rod it hangs off at neutral, in world space
function Flight.GetNeutralPose(Ent)
	local Pos, Ang = Ent:GetPos(), Ent:GetAngles()
	if not next(Flight.Rods) then return Pos, Ang end

	local At = Ent

	for _ = 1, MaxDepth do
		if At.ACF_ControlRod and At.Turned ~= 0 and not At.IsSweep then
			local RodPos, RodAng   = At:GetPos(), At:GetAngles()
			local LocalPos, LocalAng = WorldToLocal(Pos, Ang, RodPos, RodAng)

			RodAng:RotateAroundAxis(RodAng:Up(), -At.Turned)
			Pos, Ang = LocalToWorld(LocalPos, LocalAng, RodPos, RodAng)
		end

		At = At:GetParent()
		if not IsValid(At) then break end
	end

	return Pos, Ang
end

--- Share of a rod's strength that's used up by a bending and a twisting moment at the same time
function Flight.RodStress(Bend, Twist, MaxBend, MaxTwist)
	return sqrt((Bend / MaxBend) ^ 2 + (Twist / MaxTwist) ^ 2)
end

--- Force in N on the rod of a steering surface from one strip of it, and the moments in N m that bend and twist it.
--- F is the strip's flap entry, Normal the strip's whole normal force in N, Press the air's push on it in Pa, D its angle in radians, Aft how far
--- behind the quarter chord the lift acts as a share of the chord
function Flight.RodStripLoad(F, Normal, Press, CL, D, Aft)
	if F.Moving then
		local Push = Normal * F.Frac

		return Push, Push * F.Hang, Push * (F.Arm - Aft * F.StripChord)
	end

	-- A flap carries a bit of the wing's lift, and mostly what its own angle makes. That sits a bit ahead of its middle and pushes it back
	local Push = Press * F.Area * (0.25 * CL + 2 * sin(D))

	return Push, Push * F.Hang, Push * -0.4 * F.RodChord
end

--- Force along an airbrake's normal in N. Slope is the cosine between the air and that normal, Angle how far open it is in radians
function Flight.AirbrakeForce(Area, Press, Slope, Angle)
	return -Press * PlateDrag * Area * Slope * min(abs(sin(Angle)) / FlushSine, 1)
end

-- Every live convex on a rod, as triangles in the rod's own space
local function GetRodTris(Rod, Wait)
	local Tris  = {}
	local Queue = { Rod }

	while Queue[1] do
		local Parent = table.remove(Queue)

		for _, Child in pairs(Parent:GetChildren()) do -- keyed by the children themselves
			local Mesh = not Child.ACF_ControlRod and Child.ACF_Volumetric_Mesh

			if not Child.ACF_ControlRod then Queue[#Queue + 1] = Child end

			for _, Convex in ipairs(Mesh and Mesh.Convexes or {}) do
				if Convex.Tris and (Convex.MaxHealth <= 0 or Convex.Health > 0) then
					Wait()
					if not IsValid(Rod) or not IsValid(Child) then return {} end

					for _, Tri in ipairs(Convex.Tris) do
						local Row = {}

						for I = 1, 3 do Row[I] = Rod:WorldToLocal(Child:LocalToWorld(Tri[I])) end

						Tris[#Tris + 1] = Row
					end
				end
			end
		end
	end

	return Tris
end

--- The outline of whatever is on an airbrake's rod, seen square on: its area, its middle and how it hangs off the rod.
--- Stacked or overlapping props only count once. Only done with a bake, in flight it's a handful of numbers
function Flight.MeasureAirbrake(Rod, Base, Real, Wait)
	local Tris = GetRodTris(Rod, Wait)

	Rod.Plate = nil
	if #Tris == 0 or not IsValid(Rod) or not IsValid(Base) then return end

	-- The way most of its surface faces, across the rod. Edges pull at it evenly from both sides
	local XX, YY, XY = 0, 0, 0

	for _, T in ipairs(Tris) do
		local N    = (T[2] - T[1]):Cross(T[3] - T[1])
		local Area = N:Length()

		if Area > 0 then XX, YY, XY = XX + N.x * N.x / Area, YY + N.y * N.y / Area, XY + N.x * N.y / Area end
	end

	local Facing = 0.5 * math.atan2(2 * XY, XX - YY)
	local Nx, Ny = cos(Facing), sin(Facing)

	Wait()

	-- Laid out flat: A across, away from the rod, B along it
	local MinA, MaxA, MinB, MaxB, Depth = math.huge, -math.huge, math.huge, -math.huge, 0
	local Flat = {}

	for I, T in ipairs(Tris) do
		local Row = {}

		for K = 1, 3 do
			local P = T[K]
			local A, B = P.y * Nx - P.x * Ny, P.z

			Row[K * 2 - 1], Row[K * 2] = A, B
			MinA, MaxA, MinB, MaxB = min(MinA, A), max(MaxA, A), min(MinB, B), max(MaxB, B)
			Depth = Depth + P.x * Nx + P.y * Ny
		end

		Flat[I] = Row
	end

	local StepA, StepB = (MaxA - MinA) / GridCells, (MaxB - MinB) / GridCells
	if StepA <= 0 or StepB <= 0 then return end

	local Half  = Rod:ACF_GetUserVar("Length") * 0.5
	local Cells = {}
	local Count, SumA, SumB, Reach, Hang = 0, 0, 0, 0, 0

	for I, T in ipairs(Flat) do
		if I % 16 == 0 then Wait() end

		local Ax, Ay, Bx, By, Cx, Cy = unpack(T)
		local Det = (Bx - Ax) * (Cy - Ay) - (Cx - Ax) * (By - Ay)

		if abs(Det) > 1e-6 then
			local FromA = max(floor((min(Ax, Bx, Cx) - MinA) / StepA), 0)
			local ToA   = min(floor((max(Ax, Bx, Cx) - MinA) / StepA), GridCells - 1)
			local FromB = max(floor((min(Ay, By, Cy) - MinB) / StepB), 0)
			local ToB   = min(floor((max(Ay, By, Cy) - MinB) / StepB), GridCells - 1)

			for GA = FromA, ToA do
				for GB = FromB, ToB do
					local Key = GA * GridCells + GB

					if not Cells[Key] then
						local X, Y = MinA + (GA + 0.5) * StepA, MinB + (GB + 0.5) * StepB
						local U = ((X - Ax) * (Cy - Ay) - (Cx - Ax) * (Y - Ay)) / Det
						local V = ((Bx - Ax) * (Y - Ay) - (X - Ax) * (By - Ay)) / Det

						if U >= -1e-6 and V >= -1e-6 and U + V <= 1 + 1e-6 then
							Cells[Key] = true
							Count, SumA, SumB = Count + 1, SumA + X, SumB + Y
							Reach, Hang = Reach + X, Hang + max(abs(Y) - Half, 0)
						end
					end
				end
			end
		end
	end

	if Count == 0 or not IsValid(Rod) or not IsValid(Base) then return end

	local A, B, D = SumA / Count, SumB / Count, Depth / (#Tris * 3)
	local Middle  = Vector(Nx * D - Ny * A, Ny * D + Nx * A, B)

	-- It opens away from the middle of the aircraft
	local Pos, Ang = Flight.GetNeutralPose(Rod)
	local Center   = Base:LocalToWorld(Real.COM)
	local Arm      = LocalToWorld(Middle, angle_zero, Pos, Ang)
	local Out      = Arm - Center
	local Forward  = Base:GetForward()

	Out = Out - Forward * Out:Dot(Forward)

	Rod.Plate = {
		Area    = Count * StepA * StepB * InchToMeter * InchToMeter,
		Middle  = Middle,
		Normal  = Vector(Nx, Ny, 0),
		Reach   = abs(Reach / Count) * InchToMeter,
		Hang    = Hang / Count * InchToMeter,
		OpenWay = Ang:Up():Cross(Arm - Pos):Dot(Out) * Rod.Way >= 0 and 1 or -1,
	}
end

--- Gives every rod its positive way round, however it was placed: trailing edge down, or to the right on an upright one.
--- A swing wing's goes back
function Flight.FaceRod(Rod, Base)
	local _, Ang = Flight.GetNeutralPose(Rod)
	local Axis   = Base:WorldToLocal(Base:GetPos() + Ang:Up())

	if Rod.IsSweep then
		local Left = Base:WorldToLocal(Rod:GetPos()).y >= 0 and 1 or -1

		return Rod:SetWay(Axis.z * Left >= 0 and 1 or -1)
	end

	local Way = (abs(Axis.y) > 0.1 and Axis.y < 0 or abs(Axis.y) <= 0.1 and Axis.z >= 0) and 1 or -1

	Rod:SetWay(Way)
end

--- How a rod sits in the baseplate's frame at neutral: its middle in inches, and the axis it turns about, right handed
function Flight.GetRodAxis(Rod, Base)
	local Pos, Ang = Flight.GetNeutralPose(Rod)

	return Base:WorldToLocal(Pos), Base:WorldToLocal(Base:GetPos() + Ang:Up() * Rod.Way)
end

-- It and everything on it, which goes along in one piece
local function GetBranch(Ent, List)
	List[#List + 1] = Ent

	for _, Child in pairs(Ent:GetChildren()) do GetBranch(Child, List) end

	return List
end

--- Breaks a rod off the aircraft with everything on it. Its lift stops now, it comes off next tick
function Flight.SnapRod(State, Rod)
	if Rod.Snapped then return end

	Rod.Snapped = true

	for _, W in ipairs(State.Aero and State.Aero.Wings or {}) do
		for _, P in ipairs(W.Panels) do
			if P.Rod == Rod then P.Broken = true end
		end
	end

	State.HealthStamp = (State.HealthStamp or 0) + 1

	local Base = State.Base

	timer.Simple(0, function()
		if not IsValid(Base) or not IsValid(Rod) or not IsValid(Rod:GetParent()) then return end

		local BasePhys = Base:GetPhysicsObject()
		local Pos, Ang = Rod:GetPos(), Rod:GetAngles()
		local Vel      = IsValid(BasePhys) and BasePhys:GetVelocityAtPoint(Pos) or vector_origin
		local Parts    = GetBranch(Rod, {})

		Rod:SetParent(nil)
		Rod:SetPos(Pos)
		Rod:SetAngles(Ang)

		local Phys = Rod:GetPhysicsObject()

		if IsValid(Phys) then
			Phys:EnableMotion(true)
			Phys:Wake()
			Phys:SetVelocity(Vel)
		end

		timer.Simple(DebrisLife, function()
			for _, Part in ipairs(Parts) do
				if IsValid(Part) then Part:Remove() end
			end
		end)
	end)

	hook.Run("ACF_OnRodSnapped", Base, Rod, Rod.Stress)
end

--- What the load on a rod does to it over a tick. Near its limit the air holds its angle down, far past it snaps.
--- Push is the force on it in N, positive the way its own angle would push
function Flight.StrainRod(State, Rod, Push, Bend, Twist, Dt)
	local Health = Rod.ACF and (Rod.ACF.MaxHealth or 0) > 0 and max(Rod.ACF.Health / Rod.ACF.MaxHealth, 0.01) or 1
	local Stress = Flight.RodStress(Bend, Twist, Rod.MaxBend * Health, Rod.MaxTwist * Health)
	local Angle  = abs(Rod.Cur)
	local Goal   = MaxAngle

	-- The load goes with the angle. One that's turned to take load off isn't held back
	if Stress > 0.05 and Angle > 0.2 and Push * Rod.Cur > 0 then Goal = math.Clamp(Angle * PushFrom / Stress, LeastAngle, MaxAngle) end

	Rod.Stress = Stress
	Rod.Cap    = Goal < Rod.Cap and Goal or Rod.Cap + (Goal - Rod.Cap) * min(EaseRate * Dt, 1)

	if Stress < SnapAt then
		Rod.Over = 0
		return
	end

	Rod.Over = (Rod.Over or 0) + 1

	if Rod.Over >= SnapTicks or Stress >= SnapAtOnce then Flight.SnapRod(State, Rod) end
end
