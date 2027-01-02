local ACF    = ACF
local Flight = ACF.Flight

local InchToMeter = 0.0254
local MoveEpsilon = 1e-3 -- meters, float noise far from the map origin is bigger than 0.1 mm
local TurnEpsilon = 0.05 -- degrees
local AeroMove    = 1    -- inches
local AeroTurn    = 3    -- degrees

local PHYSICAL = 1
local PARENTED = 2
local DETACHED = 3

local abs = math.abs

-- Parented parts still have a body of their own. Nothing feels it, unless it's also welded or otherwise constrained:
-- then physics hangs its weight on the aircraft like any other body. Common on chips, and a light baseplate notices
local function IsConstrained(Ent)
	local Constraints = Ent.Constraints
	if not Constraints then return false end

	for _, Constraint in pairs(Constraints) do
		if IsValid(Constraint) and Constraint.Type ~= "NoCollide" then return true end
	end

	return false
end

local function Classify(Ent)
	if IsValid(Ent:GetParent()) then return IsConstrained(Ent) and PHYSICAL or PARENTED end
	if ACF.IsEntityEligiblePhysmass(Ent) then return PHYSICAL end

	return DETACHED
end

local function ReadPose(Base, Ent, Entry)
	if Ent == Base then return Base:WorldToLocal(Ent:LocalToWorld(Entry.MC)), angle_zero end

	-- What's on a control rod counts as if it never turned
	local Pos, Ang = Flight.GetNeutralPose(Ent)

	return Base:WorldToLocal(LocalToWorld(Entry.MC, angle_zero, Pos, Ang)), Base:WorldToLocalAngles(Ang)
end

-- Position and own inertia in the baseplate frame (meters, kg m^2)
-- Local Y is -Right, the sign cancels out in the products
local function SetPose(Entry, Pos, Ang)
	local F, R, U = Ang:Forward(), Ang:Right(), Ang:Up()
	local Ix, Iy, Iz = Entry.Ix, Entry.Iy, Entry.Iz

	Entry.X, Entry.Y, Entry.Z = Pos.x * InchToMeter, Pos.y * InchToMeter, Pos.z * InchToMeter
	Entry.P, Entry.Yaw, Entry.R = Ang.p, Ang.y, Ang.r

	Entry.IXX = Ix * F.x * F.x + Iy * R.x * R.x + Iz * U.x * U.x
	Entry.IYY = Ix * F.y * F.y + Iy * R.y * R.y + Iz * U.y * U.y
	Entry.IZZ = Ix * F.z * F.z + Iy * R.z * R.z + Iz * U.z * U.z
	Entry.IXY = Ix * F.x * F.y + Iy * R.x * R.y + Iz * U.x * U.y
	Entry.IXZ = Ix * F.x * F.z + Iy * R.x * R.z + Iz * U.x * U.z
	Entry.IYZ = Ix * F.y * F.z + Iy * R.y * R.z + Iz * U.y * U.z
end

-- What ACF set it to, the physics can say otherwise: the physgun makes whatever it holds 45678 kg
-- Weight tool masses only live in the physics
local function MassOf(Ent, Phys)
	local Data = not Ent.ACF_UserWeighable and Ent.ACF

	return Data and Data.Mass or Phys:GetMass()
end

local function MakeEntry(Base, Ent)
	if Ent.ACF_FlightIgnore then return end -- landing gear wheels and struts, they're scaled and pushed by their gear

	local Phys = Ent:GetPhysicsObject()
	if not IsValid(Phys) then return end

	local M = MassOf(Ent, Phys)
	if M <= 0 then return end

	-- Pasted parented parts can read back inertia in the 1e15s. Nothing is harder to turn than all its mass a box diagonal away
	local Inertia = Phys:GetInertia()
	local Size    = (Ent:OBBMaxs() - Ent:OBBMins()) * InchToMeter
	local Most    = M * Size:LengthSqr()
	local Entry   = {
		Phys = Phys,
		Kind = Classify(Ent),
		M    = M,
		MC   = Phys:GetMassCenter(),
		Ix   = Inertia.x <= Most and Inertia.x or Most,
		Iy   = Inertia.y <= Most and Inertia.y or Most,
		Iz   = Inertia.z <= Most and Inertia.z or Most,
	}

	SetPose(Entry, ReadPose(Base, Ent, Entry))

	return Entry
end

local function RefreshBody(State, Ent)
	if not IsValid(Ent) then
		Flight.RemoveBody(State, Ent)
		return
	end

	local Entry = MakeEntry(State.Base, Ent)

	if Entry and not State.Bodies[Ent] then
		State.Order[#State.Order + 1] = Ent
	end

	-- Parts that push the aircraft themselves, propellers and the like
	State.Providers = State.Providers or {}
	State.Providers[Ent] = Entry and Ent.ACF_FlightTick and true or nil
	State.Bodies[Ent] = Entry
	State.SumsDirty   = true
	State.AeroDirty   = true
end

-- Cheaper than a full refresh, only reads where the body is now
local function UpdatePose(State, Ent, Entry)
	-- A rebuilt physics object leaves the old one NULL, and comparing against that throws
	if not IsValid(Ent) or not IsValid(Entry.Phys) or Ent:GetPhysicsObject() ~= Entry.Phys then
		State.Queue[Ent] = true
		return
	end

	-- Welded or cut loose since
	if Classify(Ent) ~= Entry.Kind then
		State.Queue[Ent] = true
		return
	end

	local Pos, Ang = ReadPose(State.Base, Ent, Entry)

	if abs(Pos.x * InchToMeter - Entry.X) < MoveEpsilon and abs(Pos.y * InchToMeter - Entry.Y) < MoveEpsilon and abs(Pos.z * InchToMeter - Entry.Z) < MoveEpsilon
		and abs(math.AngleDifference(Ang.p, Entry.P)) < TurnEpsilon and abs(math.AngleDifference(Ang.y, Entry.Yaw)) < TurnEpsilon and abs(math.AngleDifference(Ang.r, Entry.R)) < TurnEpsilon then
		return
	end

	SetPose(Entry, Pos, Ang)
	State.SumsDirty = true

	-- The shape only needs a rebake once it moved for real since the last one (turrets slewing)
	local AX = Entry.AeroX
	if not AX or abs(Pos.x - AX) > AeroMove or abs(Pos.y - Entry.AeroY) > AeroMove or abs(Pos.z - Entry.AeroZ) > AeroMove
		or abs(math.AngleDifference(Ang.p, Entry.AeroP)) > AeroTurn or abs(math.AngleDifference(Ang.y, Entry.AeroYaw)) > AeroTurn
		or abs(math.AngleDifference(Ang.r, Entry.AeroR)) > AeroTurn then
		State.AeroDirty = true

		-- A wing on the move, sweeping or folding. Waiting for the next round would have it fly as it was seconds ago
		if State.Aero and State.Aero.Lifters and State.Aero.Lifters[Ent] then
			State.WingMoved = CurTime()
			Flight.StartAeroBake(State, true)
		end
	end
end

--- Queues every body of the aircraft's contraption, and the old ones so the ones that left get dropped.
function Flight.InitBodies(State)
	local Base  = State.Base
	local Con   = State.Contraption
	local Queue = State.Queue

	-- The baseplate goes in right away so there's always something to fly
	if not State.Bodies[Base] then RefreshBody(State, Base) end

	for Ent in pairs(State.Bodies) do Queue[Ent] = true end

	if Con then
		for Ent in pairs(Con.ents) do Queue[Ent] = true end
	end

	State.Cursor = math.random(1, math.max(#State.Order, 1))
end

function Flight.QueueBody(State, Ent)
	State.Queue[Ent] = true
end

function Flight.RemoveBody(State, Ent)
	State.Queue[Ent] = nil
	if State.Providers then State.Providers[Ent] = nil end

	if not State.Bodies[Ent] then return end

	State.Bodies[Ent] = nil
	State.SumsDirty   = true
	State.AeroDirty   = true
end

--- Refreshes queued bodies. Always does a few, then stops at Budget bodies or once past Deadline (SysTime).
function Flight.ProcessQueue(State, Budget, Deadline)
	local Queue = State.Queue

	for I = 1, Budget do
		if Deadline and I > 4 and SysTime() > Deadline then return end

		local Ent = next(Queue)
		if Ent == nil then return end

		Queue[Ent] = nil

		local Con = State.Contraption
		if IsValid(Ent) and (Ent == State.Base or (Con and Con.ents[Ent])) then
			RefreshBody(State, Ent)
		else
			Flight.RemoveBody(State, Ent)
		end
	end
end

--- Re-reads where the next few bodies are, round robin. Catches parts that move without telling us.
function Flight.RefreshSlice(State, Count)
	local Order = State.Order
	local Kept  = #Order

	if Kept == 0 then return end

	-- Drop removed bodies from the order once enough of them pile up
	local Live = 0
	for _ in pairs(State.Bodies) do Live = Live + 1 end

	if Kept > Live * 2 + 8 then
		local New = {}
		for Ent in pairs(State.Bodies) do New[#New + 1] = Ent end
		State.Order, Order, Kept = New, New, #New
		State.Cursor = math.random(1, math.max(Kept, 1))
	end

	local Bodies = State.Bodies

	for _ = 1, math.min(Count, Kept) do
		local Cursor = State.Cursor % Kept + 1
		State.Cursor = Cursor

		local Ent   = Order[Cursor]
		local Entry = Bodies[Ent]
		if Entry then UpdatePose(State, Ent, Entry) end
	end
end

--- Mass changed somewhere. Inertia scales with mass in vphysics, so only the masses need reading.
function Flight.SweepMasses(State)
	for Ent, Entry in pairs(State.Bodies) do
		local Phys = Entry.Phys

		if not IsValid(Phys) then
			State.Queue[Ent] = true
		else
			local M = MassOf(Ent, Phys)

			if M ~= Entry.M then
				local Scale = M / Entry.M

				Entry.M   = M
				Entry.Ix  = Entry.Ix * Scale
				Entry.Iy  = Entry.Iy * Scale
				Entry.Iz  = Entry.Iz * Scale
				Entry.IXX = Entry.IXX * Scale
				Entry.IYY = Entry.IYY * Scale
				Entry.IZZ = Entry.IZZ * Scale
				Entry.IXY = Entry.IXY * Scale
				Entry.IXZ = Entry.IXZ * Scale
				Entry.IYZ = Entry.IYZ * Scale

				State.SumsDirty = true
			end
		end
	end
end

local function NewSums()
	return {
		M = 0, X = 0, Y = 0, Z = 0,
		XX = 0, YY = 0, ZZ = 0, XY = 0, XZ = 0, YZ = 0,
		IXX = 0, IYY = 0, IZZ = 0, IXY = 0, IXZ = 0, IYZ = 0,
	}
end

local function Add(S, E)
	local M, X, Y, Z = E.M, E.X, E.Y, E.Z

	S.M  = S.M + M
	S.X  = S.X + M * X
	S.Y  = S.Y + M * Y
	S.Z  = S.Z + M * Z
	S.XX = S.XX + M * X * X
	S.YY = S.YY + M * Y * Y
	S.ZZ = S.ZZ + M * Z * Z
	S.XY = S.XY + M * X * Y
	S.XZ = S.XZ + M * X * Z
	S.YZ = S.YZ + M * Y * Z

	S.IXX = S.IXX + E.IXX
	S.IYY = S.IYY + E.IYY
	S.IZZ = S.IZZ + E.IZZ
	S.IXY = S.IXY + E.IXY
	S.IXZ = S.IXZ + E.IXZ
	S.IYZ = S.IYZ + E.IYZ
end

-- Mass, COM and inertia tensor about the COM
local function Finish(S)
	local M = S.M
	if M <= 0 then return end

	local Cx, Cy, Cz = S.X / M, S.Y / M, S.Z / M
	local XX = S.XX - M * Cx * Cx
	local YY = S.YY - M * Cy * Cy
	local ZZ = S.ZZ - M * Cz * Cz

	return {
		Mass = M,
		Cx = Cx, Cy = Cy, Cz = Cz,
		COM = Vector(Cx, Cy, Cz) / InchToMeter,
		XX = S.IXX + YY + ZZ,
		YY = S.IYY + XX + ZZ,
		ZZ = S.IZZ + XX + YY,
		XY = S.IXY - (S.XY - M * Cx * Cy),
		XZ = S.IXZ - (S.XZ - M * Cx * Cz),
		YZ = S.IYZ - (S.YZ - M * Cy * Cz),
	}
end

local function Invert(T)
	local A, B, C, D, E, F = T.XX, T.YY, T.ZZ, T.XY, T.XZ, T.YZ

	local C11 = B * C - F * F
	local C12 = E * F - D * C
	local C13 = D * F - B * E
	local Det = A * C11 + D * C12 + E * C13

	if Det <= 0 then return end

	return {
		XX = C11 / Det,
		XY = C12 / Det,
		XZ = C13 / Det,
		YY = (A * C - E * E) / Det,
		YZ = (D * E - A * F) / Det,
		ZZ = (A * B - D * D) / Det,
	}
end

-- Same test vphysics uses to skip its gyroscopic term
local function HasGyroscopicTerm(Phys)
	local I = Phys:GetInertia()
	local X, Y, Z = 1 / I.x, 1 / I.y, 1 / I.z
	local DX, DY, DZ = Y - Z, Z - X, X - Y

	return DX * DX + DY * DY + DZ * DZ >= 0.01 * (X * X + Y * Y + Z * Z)
end

--- Sums the cached bodies into the real (whole aircraft) and physical mass properties.
function Flight.RebuildMassProperties(State)
	State.SumsDirty = false

	local BasePhys = State.Phys
	if not IsValid(BasePhys) then
		State.MassProperties = nil
		return
	end

	local All, Phys = NewSums(), NewSums()
	local Count = 0

	for _, Entry in pairs(State.Bodies) do
		local Kind = Entry.Kind

		Add(All, Entry)
		if Kind == PHYSICAL then Add(Phys, Entry) end

		Count = Count + 1
	end

	local Real    = Finish(All)
	local Physics = Finish(Phys)
	local Inv     = Real and Invert(Real)

	if not Physics or not Inv then
		State.MassProperties = nil
		return
	end

	Real.Inv = Inv

	local BaseMC = BasePhys:GetMassCenter()

	State.MassProperties = {
		Real     = Real,
		Phys     = Physics,
		BaseCx   = BaseMC.x * InchToMeter,
		BaseCy   = BaseMC.y * InchToMeter,
		BaseCz   = BaseMC.z * InchToMeter,
		PhysGyro = HasGyroscopicTerm(BasePhys),
		Count    = Count,
	}
end
