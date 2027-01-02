local ACF    = ACF
local Flight = ACF.Flight

-- Where an aircraft's mass, lift and thrust sit, for the building gizmo
-- Measured with the same code that flies it, so it works on a frozen one

local InchToMeter = 0.0254
local RefSpeed    = 50           -- m/s
local TestAngle   = math.rad(1)
local MinSlope    = 0.5          -- m^2 of lift slope, anything under it isn't a wing
local Rebuild     = 0.4          -- seconds
local Along       = 0.7          -- how much of a thrust has to point up or forward to count as that

local abs, max, tan, rad = math.abs, math.max, math.tan, math.rad

local GOOD, CLOSE, BAD = 0, 1, 2

-- Lift and drag at a small angle of attack, away from the ground and with every control surface centered
local function Measure(State, Real, Alpha)
	local Aero = State.Aero
	local Vx, Vz = RefSpeed * math.cos(Alpha), -RefSpeed * math.sin(Alpha)
	local Cx, Cy, Cz, Rho = Real.Cx, Real.Cy, Real.Cz, Flight.AirDensity

	local _, _, LFz, LTx, LTy = Flight.EvaluateLift(State, Aero.Wings, Cx, Cy, Cz, Vx, 0, Vz, 0, 0, 0, Rho, true)
	local _, _, DFz, DTx, DTy = Flight.EvaluateDrag(Aero, Cx, Cy, Cz, Vx, 0, Vz, 0, 0, 0, Rho)

	return LFz + DFz, LTx + DTx, LTy + DTy
end

-- The neutral point: where the extra lift lands when the nose comes up. Behind the center of mass is stable
local function GetWingLift(State, Real)
	local Wings = State.Aero and State.Aero.Wings
	if not Wings or not Wings[1] then return end

	local Saved, Centered = {}, {}

	for I, W in ipairs(Wings) do
		Saved[I] = { W.CL, W.Alpha, W.Ground, W.GroundSlope, W.StallUp, W.StallDown }
		W.Ground, W.GroundSlope = nil, nil

		for _, S in ipairs(W.Strips) do
			for _, F in ipairs(S.Flaps or {}) do Centered[F.Ent] = 0 end
		end
	end

	Flight.DeflectionOverride = Centered

	local Fz0, Tx0, Ty0 = Measure(State, Real, -TestAngle)
	local Low = {}

	for I, W in ipairs(Wings) do Low[I] = W.CL end

	local Fz1, Tx1, Ty1 = Measure(State, Real, TestAngle)
	local Height, Total = 0, 0
	local Main, Most = nil, 0

	for I, W in ipairs(Wings) do
		local Share = abs((W.CL - Low[I]) * W.Area * W.Nz)

		Height = Height + W.MidZ * Share
		Total  = Total + Share

		if abs(W.Nz) > Along and Share > Most then Main, Most = W, Share end

		W.CL, W.Alpha, W.Ground, W.GroundSlope, W.StallUp, W.StallDown = unpack(Saved[I], 1, 6)
	end

	Flight.DeflectionOverride = nil

	local Lift = Fz1 - Fz0

	if not Main or Lift / (0.5 * Flight.AirDensity * RefSpeed * RefSpeed * 2 * TestAngle) < MinSlope then return end

	local X, Y  = Real.Cx - (Ty1 - Ty0) / Lift, Real.Cy + (Tx1 - Tx0) / Lift
	local Chord = Main.Area / Main.Span

	return {
		Point = Vector(X, Y, Height / Total) / InchToMeter,
		Foot  = Vector(X, Y, Real.Cz) / InchToMeter,
		Dir   = Vector(0, 0, 1),
		GetLevel = function(COM)
			local Margin = (COM.x * InchToMeter - X) / Chord

			if Margin < 0 then return BAD end

			-- Too far ahead and the tail can't hold the nose up
			return (Margin < 0.05 or Margin > 0.4) and CLOSE or GOOD
		end,
	}
end

local function NewGroup()
	return { Count = 0, Weight = 0, Point = Vector(), Force = Vector(), Torque = Vector(), Ents = {} }
end

local function AddThrust(Group, Ent, Pos, Force, Real)
	local Weight = Force:Length()

	Group.Count  = Group.Count + 1
	Group.Weight = Group.Weight + Weight
	Group.Point  = Group.Point + Pos * Weight
	Group.Force  = Group.Force + Force
	Group.Torque = Group.Torque + (Pos - Real.COM):Cross(Force)
	Group.Ents[Ent] = Pos
end

-- Sorts what pushes the aircraft into what holds it up and what drives it forward. Tail rotors do neither
local function GetThrust(State, Real)
	local Base = State.Base
	local Up, Forward = NewGroup(), NewGroup()
	local HasRotor = false

	for Ent in pairs(State.Providers) do
		if IsValid(Ent) and Ent.GetRatedThrust then
			local Thrust, Dir = Ent:GetRatedThrust()
			local Pos = Base:WorldToLocal(Ent:GetPos())

			Dir = Base:WorldToLocal(Base:GetPos() + Dir)

			if Dir.z > Along then
				AddThrust(Up, Ent, Pos, Dir * Thrust, Real)

				if Ent.CyclicLimit then HasRotor = true end
			elseif Dir.x > Along then
				AddThrust(Forward, Ent, Pos, Dir * Thrust, Real)
			end
		end
	end

	return Up.Count > 0 and Up or nil, Forward.Count > 0 and Forward or nil, HasRotor
end

-- Rotors tilt to hold the center of mass under them, several of them can also share the load unevenly
local function GetHoverLift(Group, Real)
	local COM, F, T = Real.COM, Group.Force, Group.Torque
	local Foot = Vector(COM.x - T.y / F.z, COM.y + T.x / F.z, COM.z)
	local ReachX, ReachY = 1, 1

	for Ent, Pos in pairs(Group.Ents) do
		local Tilt = max(Pos.z - COM.z, 0) * tan(rad(Ent.CyclicLimit or 0))

		ReachX = max(ReachX, abs(Pos.x - Foot.x) + Tilt)
		ReachY = max(ReachY, abs(Pos.y - Foot.y) + Tilt)
	end

	return {
		Point = Group.Point / Group.Weight,
		Foot  = Foot,
		Dir   = F:GetNormalized(),
		GetLevel = function(Center)
			local Used = max(abs(Center.x - Foot.x) / ReachX, abs(Center.y - Foot.y) / ReachY)

			return Used > 0.7 and BAD or Used > 0.35 and CLOSE or GOOD
		end,
	}
end

local function GetForwardThrust(Group, Real)
	local COM, F, T = Real.COM, Group.Force, Group.Torque

	return {
		Point = Group.Point / Group.Weight,
		Foot  = Vector(COM.x, COM.y - T.z / F.x, COM.z + T.y / F.x), -- where its line passes the center of mass
		Dir   = F:GetNormalized(),
	}
end

-- Center of mass with every tank full, and with all of them empty
local function GetFuelTravel(State, Real)
	local Mass0, X0, Y0, Z0 = Real.Mass, Real.Mass * Real.Cx, Real.Mass * Real.Cy, Real.Mass * Real.Cz
	local Mass1, X1, Y1, Z1 = Mass0, X0, Y0, Z0
	local Found = false

	for Ent, Entry in pairs(State.Bodies) do
		if IsValid(Ent) and Ent.GetFuelMasses then
			local Empty, Full = Ent:GetFuelMasses()
			local D0, D1 = Empty - Entry.M, Full - Entry.M

			Mass0, X0, Y0, Z0 = Mass0 + D0, X0 + D0 * Entry.X, Y0 + D0 * Entry.Y, Z0 + D0 * Entry.Z
			Mass1, X1, Y1, Z1 = Mass1 + D1, X1 + D1 * Entry.X, Y1 + D1 * Entry.Y, Z1 + D1 * Entry.Z
			Found = true
		end
	end

	if not Found or Mass0 <= 0 then return end

	return Vector(X0, Y0, Z0) / Mass0 / InchToMeter, Vector(X1, Y1, Z1) / Mass1 / InchToMeter
end

--- Where the mass, lift and thrust of an aircraft sit, in the baseplate's frame and inches.
--- Returns nil until the aircraft has been measured.
function Flight.GetBalance(State)
	local Balance = State.Balance
	if Balance and Balance.Time > CurTime() - Rebuild then return Balance end

	local MP = State.MassProperties
	if not MP or not State.Aero then return end

	local Real = MP.Real
	local Up, Forward, HasRotor = GetThrust(State, Real)

	Balance = {
		Time   = CurTime(),
		Mass   = Real.Mass,
		COM    = Real.COM,
		Lift   = not HasRotor and GetWingLift(State, Real) or nil,
		Hover  = Up and GetHoverLift(Up, Real),
		Thrust = Forward and GetForwardThrust(Forward, Real),
	}

	Balance.Empty, Balance.Full = GetFuelTravel(State, Real)

	State.Balance = Balance

	return Balance
end

util.AddNetworkString("ACF_FlightBalance")

local function WriteMarker(Marker, COM)
	net.WriteBool(Marker ~= nil)
	if not Marker then return end

	net.WriteVector(Marker.Point)
	net.WriteVector(Marker.Foot)
	net.WriteNormal(Marker.Dir)
	net.WriteUInt(Marker.GetLevel and Marker.GetLevel(COM) or GOOD, 2)
end

net.Receive("ACF_FlightBalance", function(_, Player)
	local Base  = ACF.ReadEntity()
	local State = Base and Flight.GetState(Base)
	if not State then return end

	local Now = CurTime()
	if (Player.ACF_NextFlightBalance or 0) > Now then return end

	Player.ACF_NextFlightBalance = Now + 0.2

	if not Base:CPPICanTool(Player, "acf_menu") then return end

	local Balance = Flight.GetBalance(State)
	if not Balance then return end

	local Main = Balance.Lift or Balance.Hover
	local COM  = Balance.COM

	net.Start("ACF_FlightBalance")
		ACF.WriteEntity(Base)
		net.WriteFloat(Balance.Mass)
		net.WriteVector(COM)
		WriteMarker(Balance.Lift, COM)
		WriteMarker(Balance.Hover, COM)
		WriteMarker(Balance.Thrust, COM)
		net.WriteBool(Balance.Empty ~= nil)

		if Balance.Empty then
			net.WriteVector(Balance.Empty)
			net.WriteVector(Balance.Full)
			net.WriteUInt(Main and Main.GetLevel(Balance.Empty) or GOOD, 2)
			net.WriteUInt(Main and Main.GetLevel(Balance.Full) or GOOD, 2)
		end
	net.Send(Player)
end)
