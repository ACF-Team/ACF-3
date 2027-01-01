local ACF    = ACF
local Flight = ACF.Flight

local abs, max, Clamp, Round = math.abs, math.max, math.Clamp, math.Round

-- What the aircraft is doing, for its pilot to see: the forces on it, how close each part of its wings is to stalling
-- and how much the controls have left. Nothing is measured or sent until they ask for it

local InchToMeter = 0.0254
local FORCES, STALL, CONTROLS = 1, 2, 4 -- bits of what's being shown
local Short       = 0.05 -- share of an axis' full travel it can miss before it counts as run out

util.AddNetworkString("ACF_Controller_Diagnostics")
util.AddNetworkString("ACF_Controller_DiagnosticWings")

function ENT:SetDiagnosing(SelfTbl, Mask)
	SelfTbl.Diagnosing      = Mask > 0 and Mask or nil
	SelfTbl.DiagnosticWings = nil
	SelfTbl.FlightMoments   = nil
end

net.Receive("ACF_Controller_Diagnostics", function(_, Ply)
	local Entity = Entity(net.ReadUInt(MAX_EDICT_BITS))
	local Mask   = net.ReadUInt(3)

	if not IsValid(Entity) or not Entity.IsACFController or Entity.Driver ~= Ply then return end

	Entity:SetDiagnosing(Entity:GetTable(), Mask)
end)

-- Where every strip of every wing is, only when they've changed
local function SendWings(SelfTbl, Wings)
	if SelfTbl.DiagnosticWings == Wings then return end

	SelfTbl.DiagnosticWings  = Wings
	SelfTbl.DiagnosticLayout = ((SelfTbl.DiagnosticLayout or 0) + 1) % 256

	net.Start("ACF_Controller_DiagnosticWings")
	net.WriteUInt(SelfTbl.DiagnosticLayout, 8)
	net.WriteUInt(#Wings, 8)

	for _, W in ipairs(Wings) do
		for _, N in ipairs({ W.Cx, W.Cy, W.Cz, W.Sx, W.Sy, W.Sz, W.StripWidth / InchToMeter }) do net.WriteFloat(N) end

		net.WriteUInt(#W.Strips, 10)

		for _, S in ipairs(W.Strips) do
			net.WriteVector(Vector(S.X, S.Y, S.Z) / InchToMeter)
			net.WriteFloat(S.Chord / InchToMeter)
		end
	end

	net.Send(SelfTbl.Driver)
end

-- In hundredths of a g, a network vector only keeps 1/32 of a unit
local function WriteForce(Force, Weight)
	net.WriteVector(Force * (100 / Weight))
end

local function WriteForces(State, Real, Wings)
	local Weight = Real.Mass * 9.81
	local Watch  = State.Watch
	local Surface = Vector(State.LiftX or 0, State.LiftY or 0, State.LiftZ or 0)
	local Drag    = Vector(State.DragX or 0, State.DragY or 0, State.DragZ or 0)
	local Total   = Vector(State.ForceX or 0, State.ForceY or 0, State.ForceZ or 0)
	local Thrust  = Total - Surface - Drag - Watch.Drag - Watch.Float

	-- Lift is what's square to the airflow. The part of it along the airflow is the drag of making lift
	local Air   = Surface + Drag + Watch.Drag
	local Way   = State.Phys:WorldToLocalVector(State.Phys:GetVelocity()):GetNormalized()
	local Along = Way * Air:Dot(Way)

	net.WriteFloat(Real.Mass)
	net.WriteVector(Real.COM)
	WriteForce(Air - Along, Weight)
	WriteForce(Along, Weight)
	WriteForce(Thrust, Weight)
	WriteForce(Watch.Float, Weight)

	for _, W in ipairs(Wings) do
		WriteForce(W.Force or vector_origin, Weight)
		net.WriteVector((W.Acts or Vector(W.MidX, W.MidY, W.MidZ)) / InchToMeter)
	end
end

-- What every control surface adds to the lift where it is now, in thousandths of a g. They're a lot weaker than the wings
local function WriteSurfaces(State, Real)
	local List = {}

	for Ent, Force in pairs(State.Watch.Surfaces or {}) do
		if IsValid(Ent) and #List < 63 then List[#List + 1] = { Ent, Force } end
	end

	net.WriteUInt(#List, 6)

	for _, S in ipairs(List) do
		net.WriteUInt(S[1]:EntIndex(), MAX_EDICT_BITS)
		WriteForce(S[2] * 10, Real.Mass * 9.81)
	end
end

-- Percent of the way to the stall, up to double it. 255 is a strip that's gone
local function WriteStall(Wings)
	for _, W in ipairs(Wings) do
		for I = 1, #W.Strips do
			local Near = W.Near and W.Near[I] or 0

			net.WriteUInt(Near < 0 and 255 or Clamp(Round(Near * 100), 0, 200), 8)
		end
	end
end

-- Asked for, got and held against the aircraft's own trim on each axis, as a share of what the surfaces can do right now
local function WriteControls(SelfTbl)
	local Moments = not SelfTbl.FlightHeli and SelfTbl.FlightMoments

	net.WriteBool(Moments and true or false)
	if not Moments then return end

	for Axis = 1, 3 do
		local Want, Got, Trim = Moments.Want[Axis], Moments.Got[Axis], Moments.Trim[Axis]
		local Up, Down = 0, 0

		for _, S in ipairs(SelfTbl.Mixer or {}) do
			local Used = S.Used[Axis]

			if S.Hi then
				Up   = Up + max(Used * S.Hi, Used * S.Lo)
				Down = Down - math.min(Used * S.Hi, Used * S.Lo)
			end
		end

		local function Write(Moment)
			local Most = Moment > 0 and Up or Down

			net.WriteInt(Most > 0 and Clamp(Round(Moment / Most * 100), -500, 500) or 0, 10)
		end

		net.WriteBool(Up + Down > 0)
		Write(Want)
		Write(Got)
		Write(Trim)
		net.WriteBool(abs(Want - Got) > (Want > 0 and Up or Down) * Short)
	end
end

function ENT:SendDiagnostics(SelfTbl)
	local Base  = self:ACF_GetUserVar("Baseplate")
	local State = IsValid(Base) and Flight.GetState(Base)
	local Wings = State and State.Aero and State.Aero.Wings

	if not SelfTbl.Flying or not Wings or not State.MassProperties or not IsValid(State.Phys) then return end

	Flight.Watch(State)
	SendWings(SelfTbl, Wings)

	local Mask = SelfTbl.Diagnosing

	net.Start("ACF_Controller_Diagnostics", true)
	net.WriteUInt(SelfTbl.DiagnosticLayout, 8)
	net.WriteUInt(Mask, 3)

	if bit.band(Mask, FORCES) ~= 0 then WriteForces(State, State.MassProperties.Real, Wings) end
	if bit.band(Mask, FORCES + CONTROLS) ~= 0 then WriteSurfaces(State, State.MassProperties.Real) end
	if bit.band(Mask, STALL) ~= 0 then WriteStall(Wings) end
	if bit.band(Mask, CONTROLS) ~= 0 then WriteControls(SelfTbl) end

	net.Send(SelfTbl.Driver)
end
