local ACF    = ACF
local Flight = ACF.Flight

local Aircraft  = Flight.Aircraft or {} -- Baseplate -> State
Flight.Aircraft = Aircraft

local VECTOR       = FindMetaTable("Vector")
local TickInterval = engine.TickInterval
local RealGravity  = 386.0886 -- in/s^2
local InchToMeter  = 0.0254
local RadToDeg     = 180 / math.pi
local DegToRad     = math.pi / 180
local abs, huge     = math.abs, math.huge
local SpinStep     = 0.1 -- radians a tick. Turning faster than this, the turning forces below overshoot and spin it up by themselves

--- How much stronger game gravity is than real gravity. Every flight force gets multiplied by this.
function Flight.GetGravityScale()
	return -ACF.Gravity.z / RealGravity
end

local function IsAircraft(Base)
	local Type = Base:ACF_GetUserVar("BaseplateType")

	return Type and ACF.Classes.GetTypeName(Type:GetType()) == "ACF.Baseplates.Aircraft" or false
end

local function ClearForces(State)
	State.Count = 0
	State.Fx, State.Fy, State.Fz = 0, 0, 0
	State.Tx, State.Ty, State.Tz = 0, 0, 0
	State.GFx, State.GFy, State.GFz = 0, 0, 0
	State.GTx, State.GTy, State.GTz = 0, 0, 0
end

-- We do our own drag and damping
local function SetupPhys(State, Phys)
	State.Phys        = Phys
	State.HadDrag     = Phys:IsDragEnabled()
	State.LinDamping, State.AngDamping = Phys:GetDamping()

	Phys:EnableDrag(false)
	Phys:SetDamping(0, 0)
end

local function RestorePhys(State)
	local Phys = State.Phys
	if not IsValid(Phys) then return end

	Phys:EnableDrag(State.HadDrag)
	Phys:SetDamping(State.LinDamping or 0, State.AngDamping or 0)
end

local function Register(Base)
	if Aircraft[Base] then return end

	local State = { Base = Base, Bodies = {}, Order = {}, Queue = {}, Providers = {}, Cursor = 0 }
	ClearForces(State)

	Aircraft[Base] = State
	Base:SetNW2Bool("ACF_Aircraft", true)

	-- Parented parts can move without any event (turrets, actuators)
	ACF.AugmentedTimer(function() Flight.RefreshSlice(State, 16) end, function() return Aircraft[Base] == State end, nil, { MinTime = 0.1, MaxTime = 0.3 })

	-- Shape changes get rebaked, but no more often than this
	ACF.AugmentedTimer(function()
		if State.AeroDirty and CurTime() - (State.WingMoved or -math.huge) > 2 then Flight.StartAeroBake(State) end
	end, function() return Aircraft[Base] == State end, nil, { MinTime = 2, MaxTime = 4 })
end

local function Unregister(Base)
	local State = Aircraft[Base]
	if not State then return end

	Aircraft[Base] = nil
	Base:SetNW2Bool("ACF_Aircraft", false)
	RestorePhys(State)
end

--- Starts or stops flight on a baseplate depending on its type.
function Flight.UpdateBaseplate(Base)
	if IsAircraft(Base) then Register(Base) else Unregister(Base) end
end

function Flight.GetState(Base)
	return Aircraft[Base]
end

--- Keeps notes on what pushes the aircraft for the next moment, in State.Watch and on its wings. Call it for as long as they're needed
function Flight.Watch(State)
	local Watch = State.Watch or { Drag = Vector(), Float = Vector() }

	Watch.Until = CurTime() + 0.5
	State.Watch = Watch

	return Watch
end

-- Parts that only hold it back. Everything else that pushes counts as thrust
local DragParts = { acf_landing_gear = true, acf_control_surface = true, acf_control_rod = true }

-- What has pushed it so far this tick, without the ground
local function GetPushes(State)
	return Vector(State.Fx - State.GFx, State.Fy - State.GFy, State.Fz - State.GFz)
end

local function StartAccumulating(State)
	if State.Count == 0 then
		local Origin = State.Base:GetPos()
		State.Ox, State.Oy, State.Oz = Origin.x, Origin.y, Origin.z
	end

	State.Count = State.Count + 1
end

--- Adds a force in newtons (world frame) at a world position, for the next flush.
--- Use real values, the flush scales them to game gravity.
function Flight.AddForce(Base, Force, Pos)
	Flight.AddForceRaw(Base, Force.x, Force.y, Force.z, Pos.x, Pos.y, Pos.z)
end

local function Accumulate(State, Fx, Fy, Fz, PosX, PosY, PosZ)
	StartAccumulating(State)

	local Rx = (PosX - State.Ox) * InchToMeter
	local Ry = (PosY - State.Oy) * InchToMeter
	local Rz = (PosZ - State.Oz) * InchToMeter
	local Tx, Ty, Tz = Ry * Fz - Rz * Fy, Rz * Fx - Rx * Fz, Rx * Fy - Ry * Fx

	State.Fx, State.Fy, State.Fz = State.Fx + Fx, State.Fy + Fy, State.Fz + Fz
	State.Tx, State.Ty, State.Tz = State.Tx + Tx, State.Ty + Ty, State.Tz + Tz

	return Tx, Ty, Tz
end

--- Same as Flight.AddForce, from plain numbers. Parts that push every tick use this to skip making vectors
function Flight.AddForceRaw(Base, Fx, Fy, Fz, PosX, PosY, PosZ)
	local State = Aircraft[Base]
	if not State then return end

	Accumulate(State, Fx, Fy, Fz, PosX, PosY, PosZ)
end

--- Same as Flight.AddForceRaw, for the ground pushing back: wheels, skids, floats.
--- Moves the aircraft all the same, but the AIO doesn't count it as the aircraft's own, or it trims against the runway
function Flight.AddGroundForceRaw(Base, Fx, Fy, Fz, PosX, PosY, PosZ)
	local State = Aircraft[Base]
	if not State then return end

	local Tx, Ty, Tz = Accumulate(State, Fx, Fy, Fz, PosX, PosY, PosZ)

	State.GFx, State.GFy, State.GFz = State.GFx + Fx, State.GFy + Fy, State.GFz + Fz
	State.GTx, State.GTy, State.GTz = State.GTx + Tx, State.GTy + Ty, State.GTz + Tz
end

--- A kick from a gun or a hit, Push in kg in/s along Dir at a world position. It moves and turns the whole aircraft by what it really weighs.
--- The AIO doesn't trim against it, it's over before that would do anything. False if it isn't an aircraft
function Flight.Shove(Base, Pos, Dir, Push)
	local State = Aircraft[Base]
	if not State or not State.MassProperties or Push ~= Push then return false end

	-- As a force that lasts until the next flush, which scales it to game gravity
	local Force = Dir:GetNormalized() * (Push * InchToMeter / (TickInterval() * Flight.GetGravityScale()))

	Flight.AddGroundForceRaw(Base, Force.x, Force.y, Force.z, Pos.x, Pos.y, Pos.z)

	return true
end

--- Adds a torque in newton meters (world frame), for the next flush.
function Flight.AddTorque(Base, Torque)
	Flight.AddTorqueRaw(Base, Torque.x, Torque.y, Torque.z)
end

function Flight.AddTorqueRaw(Base, Tx, Ty, Tz)
	local State = Aircraft[Base]
	if not State then return end

	StartAccumulating(State)

	State.Tx = State.Tx + Tx
	State.Ty = State.Ty + Ty
	State.Tz = State.Tz + Tz
end

local FullPower = 0.63 -- against sea level, the thinnest air a piston engine still gives all its power in. About 15000 ft, like a WWII fighter's

--- Share of its power an engine gives in the air its aircraft is in. Piston engines hold it all up to a height like they're supercharged
--- and lose it with the air from there, turbines lose some from the start, electric ones don't breathe. Always 1 for anything that isn't an aircraft
function Flight.GetEnginePower(Engine, SelfTbl)
	local Type = SelfTbl.EngineType -- IsElectric is no help, turbines are flagged as that too

	if Type == "Electric" or not next(Aircraft) then return 1 end

	local Con = Engine:CFW_GetContraption()
	if not Con then return 1 end

	for _, State in pairs(Aircraft) do
		if State.Contraption == Con then
			local Share = (State.AirDensity or Flight.AirDensity) / Flight.AirDensity

			if Type == "Turbine" then return ACF.JetAltitude(true, Share) end

			return math.min(Share / FullPower, 1)
		end
	end

	return 1
end

--- Counts an engine driving a propeller or rotor, call it from Act
--- A gearbox gives every engine on it the same request, so each pays the whole load unless Calc splits it by this
function Flight.CountShaftDrive(SelfTbl, Now)
	if SelfTbl.DriveTime ~= Now then
		SelfTbl.DriveTime  = Now
		SelfTbl.LastDrives = SelfTbl.Drives or 1
		SelfTbl.Drives     = 0
	end

	SelfTbl.Drives = SelfTbl.Drives + 1
end

--- How many engines drove it last tick
function Flight.ShaftDrives(SelfTbl)
	return math.max(SelfTbl.LastDrives or 1, 1)
end

local TempVec = Vector()

local function ToLocal(Phys, X, Y, Z)
	VECTOR.SetUnpacked(TempVec, X, Y, Z)
	return VECTOR.Unpack(Phys:WorldToLocalVector(TempVec))
end

local function ToWorld(Phys, X, Y, Z, Scale)
	VECTOR.SetUnpacked(TempVec, X * Scale, Y * Scale, Z * Scale)
	return Phys:LocalToWorldVector(TempVec)
end

-- Real forces act on the whole aircraft, but physics only simulates the physical parts
-- Solve the real rigid body, then push the physical one so it moves the same way
local function Flush(State, Base, Phys, MP, Dt)
	local Real, PhysMP = MP.Real, MP.Phys

	local W = Phys:GetAngleVelocity()
	local Wx, Wy, Wz = W.x * DegToRad, W.y * DegToRad, W.z * DegToRad

	local Fx, Fy, Fz, Tx, Ty, Tz = 0, 0, 0, 0, 0, 0
	local GFx, GFy, GFz, GTx, GTy, GTz = 0, 0, 0, 0, 0, 0
	local Pushed = false

	if State.Count > 0 then
		local COM = Base:LocalToWorld(Real.COM)
		local Rx  = (COM.x - State.Ox) * InchToMeter
		local Ry  = (COM.y - State.Oy) * InchToMeter
		local Rz  = (COM.z - State.Oz) * InchToMeter
		local SFx, SFy, SFz = State.Fx, State.Fy, State.Fz

		-- Torque about the COM instead of the accumulation origin
		local STx = State.Tx - (Ry * SFz - Rz * SFy)
		local STy = State.Ty - (Rz * SFx - Rx * SFz)
		local STz = State.Tz - (Rx * SFy - Ry * SFx)

		Fx, Fy, Fz = ToLocal(Phys, SFx, SFy, SFz)
		Tx, Ty, Tz = ToLocal(Phys, STx, STy, STz)
		Pushed = true

		-- The ground's share, left out of what the AIO sees
		local Gx, Gy, Gz = State.GFx, State.GFy, State.GFz

		if Gx ~= 0 or Gy ~= 0 or Gz ~= 0 then
			GFx, GFy, GFz = ToLocal(Phys, Gx, Gy, Gz)
			GTx, GTy, GTz = ToLocal(Phys, State.GTx - (Ry * Gz - Rz * Gy), State.GTy - (Rz * Gx - Rx * Gz), State.GTz - (Rx * Gy - Ry * Gx))
		end
	end

	local Aero = State.Aero

	if Aero then
		-- Velocity of the real COM, from the baseplate's own
		local V  = Phys:WorldToLocalVector(Phys:GetVelocity())
		local Rx, Ry, Rz = Real.Cx - MP.BaseCx, Real.Cy - MP.BaseCy, Real.Cz - MP.BaseCz
		local Vx = V.x * InchToMeter + Wy * Rz - Wz * Ry
		local Vy = V.y * InchToMeter + Wz * Rx - Wx * Rz
		local Vz = V.z * InchToMeter + Wx * Ry - Wy * Rx

		local DFx, DFy, DFz, DTx, DTy, DTz = Flight.GetFadedDrag(State, Aero, Real, Vx, Vy, Vz, Wx, Wy, Wz, State.AirDensity or Flight.AirDensity)

		if DFx ~= 0 or DFy ~= 0 or DFz ~= 0 or DTx ~= 0 or DTy ~= 0 or DTz ~= 0 then
			Fx, Fy, Fz = Fx + DFx, Fy + DFy, Fz + DFz
			Tx, Ty, Tz = Tx + DTx, Ty + DTy, Tz + DTz
			Pushed = true
		end

		State.DragX, State.DragY, State.DragZ = DFx, DFy, DFz

		local Wings = Aero.Wings

		if Wings and Wings[1] then
			Flight.UpdateGround(State, Wings)

			local LFx, LFy, LFz, LTx, LTy, LTz = Flight.GetFadedLift(State, Wings, Real.Cx, Real.Cy, Real.Cz, Vx, Vy, Vz, Wx, Wy, Wz, State.AirDensity or Flight.AirDensity)

			if LFx ~= 0 or LFy ~= 0 or LFz ~= 0 or LTx ~= 0 or LTy ~= 0 or LTz ~= 0 then
				Fx, Fy, Fz = Fx + LFx, Fy + LFy, Fz + LFz
				Tx, Ty, Tz = Tx + LTx, Ty + LTy, Tz + LTz
				Pushed = true
			end

			State.LiftX, State.LiftY, State.LiftZ = LFx, LFy, LFz
		end
	end

	-- Everything that pushed and turned the aircraft this tick but the ground, real N and N m about the COM in the baseplate frame. The AIO trims against it
	State.ForceX, State.ForceY, State.ForceZ = Fx - GFx, Fy - GFy, Fz - GFz
	State.MomentX, State.MomentY, State.MomentZ = Tx - GTx, Ty - GTy, Tz - GTz
	State.GroundMomentY = GTy -- what the wheels do to the pitch, taking off has to beat it
	State.GroundMomentZ = GTz -- and to the yaw, for the rudder to steer against

	-- Gas cells drag the air around them along: added mass. Forces move it as if it were heavier,
	-- and gravity, which only pulls the real mass, gets offset to match: F' = s F + (1 - s) m g up
	local Added = State.AddedMass or 0

	if Added > 0 then
		local Mass = Real.Mass
		local S    = Mass / (Mass + Added)
		local Ux, Uy, Uz = ToLocal(Phys, 0, 0, (1 - S) * Mass * 9.81)

		Fx, Fy, Fz = Fx * S + Ux, Fy * S + Uy, Fz * S + Uz
		Pushed = true
	end

	if not Pushed and Wx * Wx + Wy * Wy + Wz * Wz < 1e-8 then return end

	local K = Flight.GetGravityScale()
	Fx, Fy, Fz, Tx, Ty, Tz = Fx * K, Fy * K, Fz * K, Tx * K, Ty * K, Tz * K

	local Inv = Real.Inv

	-- Fades our turning forces out in a wild spin, physics has its own that hold up
	local Spin = (Wx * Wx + Wy * Wy + Wz * Wz) * Dt * Dt
	local Gyro = Spin > SpinStep * SpinStep and SpinStep * SpinStep / Spin or 1

	-- Real angular acceleration: I a = T - w x (I w)
	local Lx = Real.XX * Wx + Real.XY * Wy + Real.XZ * Wz
	local Ly = Real.XY * Wx + Real.YY * Wy + Real.YZ * Wz
	local Lz = Real.XZ * Wx + Real.YZ * Wy + Real.ZZ * Wz
	local Qx = Tx - (Wy * Lz - Wz * Ly) * Gyro
	local Qy = Ty - (Wz * Lx - Wx * Lz) * Gyro
	local Qz = Tz - (Wx * Ly - Wy * Lx) * Gyro
	local Ax = Inv.XX * Qx + Inv.XY * Qy + Inv.XZ * Qz
	local Ay = Inv.XY * Qx + Inv.YY * Qy + Inv.YZ * Qz
	local Az = Inv.XZ * Qx + Inv.YZ * Qy + Inv.ZZ * Qz

	-- Torque that gives the physical body the same angular acceleration
	local Px = PhysMP.XX * Ax + PhysMP.XY * Ay + PhysMP.XZ * Az
	local Py = PhysMP.XY * Ax + PhysMP.YY * Ay + PhysMP.YZ * Az
	local Pz = PhysMP.XZ * Ax + PhysMP.YZ * Ay + PhysMP.ZZ * Az

	-- vphysics subtracts its own w x (I w), give it back
	if MP.PhysGyro then
		local Mx = PhysMP.XX * Wx + PhysMP.XY * Wy + PhysMP.XZ * Wz
		local My = PhysMP.XY * Wx + PhysMP.YY * Wy + PhysMP.YZ * Wz
		local Mz = PhysMP.XZ * Wx + PhysMP.YZ * Wy + PhysMP.ZZ * Wz

		Px = Px + (Wy * Mz - Wz * My) * Gyro
		Py = Py + (Wz * Mx - Wx * Mz) * Gyro
		Pz = Pz + (Wx * My - Wy * Mx) * Gyro
	end

	-- The physical body spins about its own COM, move it so the real COM follows F / M instead
	local Dx, Dy, Dz = Real.Cx - PhysMP.Cx, Real.Cy - PhysMP.Cy, Real.Cz - PhysMP.Cz
	local WDx = Wy * Dz - Wz * Dy
	local WDy = Wz * Dx - Wx * Dz
	local WDz = Wx * Dy - Wy * Dx
	local Mr, Mp = Real.Mass, PhysMP.Mass

	local Gx = Mp * (Fx / Mr - (Ay * Dz - Az * Dy) - (Wy * WDz - Wz * WDy) * Gyro)
	local Gy = Mp * (Fy / Mr - (Az * Dx - Ax * Dz) - (Wz * WDx - Wx * WDz) * Gyro)
	local Gz = Mp * (Fz / Mr - (Ax * Dy - Ay * Dx) - (Wx * WDy - Wy * WDx) * Gyro)

	-- ApplyForceCenter pushes at the baseplate's own mass center, not the physical COM
	local Ex, Ey, Ez = PhysMP.Cx - MP.BaseCx, PhysMP.Cy - MP.BaseCy, PhysMP.Cz - MP.BaseCz

	Px = Px + (Ey * Gz - Ez * Gy)
	Py = Py + (Ez * Gx - Ex * Gz)
	Pz = Pz + (Ex * Gy - Ey * Gx)

	-- A NaN or infinity in a body hangs vphysics for good, and the whole server with it
	local Sum = abs(Gx) + abs(Gy) + abs(Gz) + abs(Px) + abs(Py) + abs(Pz)
	if Sum ~= Sum or Sum == huge then return end -- only NaN differs from itself

	-- ApplyForceOffset uses a stale pose, at speed that's a huge lever arm error. Center force + torque only
	Phys:ApplyForceCenter(ToWorld(Phys, Gx, Gy, Gz, Dt / InchToMeter))
	Phys:ApplyTorqueCenter(ToWorld(Phys, Px, Py, Pz, Dt * RadToDeg))

	State.Ax, State.Ay, State.Az = Ax, Ay, Az
end

Flight.QueueBudget = Flight.QueueBudget or 0.0003 -- seconds of body refreshes per tick, shared by every aircraft

hook.Add("Tick", "ACF_Flight", function()
	local Dt = TickInterval()
	local QueueDeadline = SysTime() + Flight.QueueBudget

	for Base, State in pairs(Aircraft) do
		if not IsValid(Base) then
			Aircraft[Base] = nil
			continue
		end

		local Phys = Base:GetPhysicsObject()

		if IsValid(Phys) then
			-- Resizing the baseplate replaces its physics object, and just comparing with the dead one is an error
			if not IsValid(State.Phys) or Phys ~= State.Phys then
				SetupPhys(State, Phys)
				State.Queue[Base] = true
			end

			local Con  = Base:CFW_GetContraption()
			local Held = Con and Con.IsPickedUp or Base:IsPlayerHolding()

			-- The physgun makes what it holds 45678 kg without telling anyone, and takes it back the same way
			-- Remembering that mass would throw a light baseplate into orbit once let go, so masses wait until then
			if not Held then
				if Con ~= State.Contraption or not State.Initialized then
					State.Contraption = Con
					State.Initialized = true
					Flight.InitBodies(State)
				end

				local BaseMass  = Phys:GetMass()
				local TotalMass = Con and Con.totalMass or BaseMass

				if TotalMass ~= State.TotalMass or BaseMass ~= State.BaseMass then
					State.TotalMass = TotalMass
					State.BaseMass  = BaseMass
					Flight.SweepMasses(State)
				end

				if next(State.Queue) then Flight.ProcessQueue(State, 64, QueueDeadline) end
				if State.SumsDirty then Flight.RebuildMassProperties(State) end
			end

			-- First bake as soon as every body is known
			if State.Initialized and not State.Aero and not State.AeroJob and not next(State.Queue) then Flight.StartAeroBake(State) end

			Flight.GetAeroFade(State) -- frozen ones fade too, or their markers would be stuck on the old shape

			if State.MassProperties then
				State.AirDensity = Flight.GetAirDensity(Base:GetPos())

				local Watch = State.Watch

				if Watch and Watch.Until < CurTime() then Watch, State.Watch = nil, nil end

				local Before = Watch and GetPushes(State)
				local Drag   = Watch and Vector()

				for Ent in pairs(State.Providers or {}) do
					if IsValid(Ent) then Ent:ACF_FlightTick(State) else State.Providers[Ent] = nil end

					if Watch then
						local After = GetPushes(State)

						if IsValid(Ent) and DragParts[Ent:GetClass()] then Drag = Drag + After - Before end

						Before = After
					end
				end

				Flight.ApplyBuoyancy(State, Dt)

				if Watch then Watch.Drag, Watch.Float = Phys:WorldToLocalVector(Drag), Phys:WorldToLocalVector(GetPushes(State) - Before) end

				if Phys:IsMotionEnabled() and not Held then
					Flush(State, Base, Phys, State.MassProperties, Dt)
				end

				Flight.ShareVapour(State, Base, Phys)
			end
		end

		ClearForces(State)
	end

	Flight.RunAeroJobs(Aircraft, Flight.AeroBudget)
end)

local function QueueEntity(Con, Ent)
	if not Con then return end

	for _, State in pairs(Aircraft) do
		if State.Contraption == Con then Flight.QueueBody(State, Ent) end
	end
end

local function QueueBranch(Con, Ent)
	QueueEntity(Con, Ent)

	for _, Child in ipairs(Ent:GetChildren()) do
		QueueBranch(Con, Child)
	end
end

-- Reparenting moves a whole branch
-- GetFamilyChildren is the whole family, not just what's under Ent
local function QueueFamily(_, Ent)
	if not IsValid(Ent) then return end

	local Con = Ent:CFW_GetContraption()
	if not Con then return end

	QueueBranch(Con, Ent)
end

hook.Add("cfw.contraption.entityAdded", "ACF_Flight", QueueEntity)
hook.Add("cfw.contraption.entityRemoved", "ACF_Flight", function(Con, Ent)
	for _, State in pairs(Aircraft) do
		if State.Contraption == Con then Flight.RemoveBody(State, Ent) end
	end
end)
hook.Add("cfw.family.added", "ACF_Flight", QueueFamily)
hook.Add("cfw.family.subbed", "ACF_Flight", QueueFamily)

hook.Add("ACF_OnConvexHealthChanged", "ACF_Flight", function(Ent, ConvexID)
	if not next(Aircraft) or not IsValid(Ent) then return end

	local Con = Ent:CFW_GetContraption()
	if not Con then return end

	for _, State in pairs(Aircraft) do
		if State.Contraption == Con then
			Flight.OnConvexHealthChanged(State, Ent, ConvexID)
			Flight.DamageGasCell(State, Ent, ConvexID)
		end
	end
end)

-- lua refresh
for _, Base in ipairs(ACF.ActiveBaseplatesArray or {}) do
	if IsValid(Base) then Flight.UpdateBaseplate(Base) end
end
