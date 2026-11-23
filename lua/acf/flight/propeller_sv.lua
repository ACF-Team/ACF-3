local ACF    = ACF
local Flight = ACF.Flight

-- Propeller thrust and power from blade element momentum theory, worked out once per blade count
-- Coefficients over blade angle at 3/4 radius and advance ratio J = V / (n D), so any diameter and RPM reads the same table
-- T = CT rho n^2 D^4, P = CP rho n^3 D^5

local pi, sin, cos, atan, atan2, exp, acos = math.pi, math.sin, math.cos, math.atan, math.atan2, math.exp, math.acos
local abs, min, max, sqrt, rad, floor = math.abs, math.min, math.max, math.sqrt, math.rad, math.floor

local Version   = 2
local Folder    = "acf/propellers"
local Elements  = 12
local RootX     = 0.2
local BetaStep  = 2.5 -- degrees
local BetaCount = 25  -- 0 to 60
local JStep     = 0.1
local JCount    = 41  -- 0 to 4
local Budget    = 0.001 -- seconds of table work per tick

-- Clark Y blade section
local Alpha0    = rad(-3)
local Slope     = 2 * pi * 0.9
local ClMax     = 1.3
local ClMin     = -0.7
local StallFade = rad(8)

local Tables = Flight.PropTables or {}
local Jobs   = Flight.PropJobs or {}
Flight.PropTables, Flight.PropJobs = Tables, Jobs

-- Typical blade planform, activity factor around 95
local function ChordRatio(X)
	return 0.085 - 0.03 * X
end

-- Drag climbs steeply near the stall
local function SectionDrag(Cl)
	return 0.01 + 0.012 * (Cl - 0.4) ^ 2 + 0.15 * max(abs(Cl - 0.4) - 0.6, 0) ^ 2
end

local function Section(Alpha)
	local A  = Alpha - Alpha0
	local Cl = Slope * A
	local Cd = SectionDrag(Cl)

	local Over = 0
	if Cl > ClMax then Over = A - ClMax / Slope elseif Cl < ClMin then Over = ClMin / Slope - A end

	-- Past the stall it turns into a flat plate
	if Over > 0 then
		local T        = min(Over / StallFade, 1)
		local Attached = math.Clamp(Cl, ClMin, ClMax)

		Cl = Attached + (1.1 * sin(2 * A) - Attached) * T
		Cd = SectionDrag(Attached) * (1 - T) + (0.02 + 1.8 * sin(A) ^ 2) * T
	end

	return Cl, Cd
end

-- One blade element. Vi is the axial speed the disc adds, Wt the swirl it leaves at the blade
-- Returns blade thrust minus momentum thrust, thrust, torque and the tip loss
local function Element(B, X, Beta, V, Vi, Wt, U, R, C, DR)
	local Va  = V + Vi
	local Ut  = U - Wt
	local Phi = atan2(Va, Ut)
	local Cl, Cd = Section(Beta - Phi)
	local W2  = Va * Va + Ut * Ut
	local Cn  = Cl * cos(Phi) - Cd * sin(Phi)
	local Ct  = Cl * sin(Phi) + Cd * cos(Phi)

	-- Prandtl tip loss
	local F = 1
	local S = abs(sin(Phi))

	if S > 1e-4 then F = 2 / pi * acos(min(exp(-B * (1 - X) / (2 * X * S)), 1)) end

	F = max(F, 0.05)

	local Thrust = 0.5 * B * W2 * C * Cn * DR

	return Thrust - 4 * pi * R * F * Va * Vi * DR, Thrust, 0.5 * B * W2 * C * Ct * R * DR, F
end

--- Thrust and power coefficients of a B bladed propeller at blade angle Beta75 (radians, at 3/4 radius) and advance ratio J
function Flight.SolvePropeller(B, Beta75, J)
	local PD = 0.75 * pi * math.tan(Beta75) -- geometric pitch over diameter, one helix for the whole blade
	local DX = (1 - RootX) / Elements
	local T, Q = 0, 0

	for I = 1, Elements do
		local X    = RootX + (I - 0.5) * DX
		local R    = 0.5 * X
		local U    = 2 * pi * R
		local C    = ChordRatio(X)
		local Beta = atan(PD / (pi * X))
		local DR   = 0.5 * DX

		local Vi, Wt = 0, 0
		local DT, DQ

		-- Induced speed by bisection, the blade's thrust falls as it rises and the momentum's grows
		-- Then the swirl from the torque, a few rounds of both
		for _ = 1, 3 do
			local Lo, Hi = -0.5 * J - 0.05 * U, U + J

			if Element(B, X, Beta, J, Lo, Wt, U, R, C, DR) <= 0 then
				Vi = Lo
			elseif Element(B, X, Beta, J, Hi, Wt, U, R, C, DR) >= 0 then
				Vi = Hi
			else
				for _ = 1, 20 do
					local Mid = 0.5 * (Lo + Hi)

					if Element(B, X, Beta, J, Mid, Wt, U, R, C, DR) > 0 then Lo = Mid else Hi = Mid end
				end

				Vi = 0.5 * (Lo + Hi)
			end

			local _, Thrust, Torque, F = Element(B, X, Beta, J, Vi, Wt, U, R, C, DR)
			local Va = max(J + Vi, 0.01 * U)

			DT, DQ = Thrust, Torque
			Wt = math.Clamp(Torque / (4 * pi * R * R * F * Va * DR), 0, 0.5 * U)
		end

		T, Q = T + DT, Q + DQ
	end

	-- Hub, blade shanks and real sections, NACA 640's Clark Y props peak about 4% under plain theory
	return T * 0.96, 2 * pi * Q
end

local function FileName(B)
	return ("%s/v%d_b%d.json"):format(Folder, Version, B)
end

local function Load(B)
	local Data = file.Read(FileName(B), "DATA")
	if not Data then return end

	local Tab = util.JSONToTable(Data)
	if not Tab or not Tab.CT or #Tab.CT ~= BetaCount * JCount then return end

	return Tab
end

local function Build(B)
	local Tab = { CT = {}, CP = {} }
	local CT, CP = Tab.CT, Tab.CP

	for BI = 1, BetaCount do
		local Beta = rad((BI - 1) * BetaStep)

		for JI = 1, JCount do
			local Index = (BI - 1) * JCount + JI

			CT[Index], CP[Index] = Flight.SolvePropeller(B, Beta, (JI - 1) * JStep)
			coroutine.yield()
		end
	end

	file.CreateDir(Folder)
	file.Write(FileName(B), util.TableToJSON(Tab))

	return Tab
end

--- The coefficient table for B blades, nil while it's still being worked out (a few seconds the first time on a server)
function Flight.GetPropTable(B)
	local Tab = Tables[B]
	if Tab then return Tab end

	Tab = Load(B)

	if Tab then
		Tables[B] = Tab
		return Tab
	end

	if not Jobs[B] then Jobs[B] = coroutine.create(Build) end
end

hook.Add("Tick", "ACF_PropellerTables", function()
	if not next(Jobs) then return end

	local Deadline = SysTime() + Budget

	for B, Job in pairs(Jobs) do
		while SysTime() < Deadline do
			local Ok, Result = coroutine.resume(Job, B)

			if not Ok then
				Jobs[B] = nil
				ErrorNoHalt("ACF propeller table for " .. B .. " blades failed: " .. tostring(Result) .. "\n")
				break
			end

			if coroutine.status(Job) == "dead" then
				Jobs[B] = nil
				Tables[B] = Result
				break
			end
		end

		if SysTime() >= Deadline then return end
	end
end)

--- CT and CP at advance ratio J and blade angle Beta (degrees at 3/4 radius)
function Flight.PropCoefficients(Tab, J, Beta)
	local JF = math.Clamp(J / JStep, 0, JCount - 1.001)
	local BF = math.Clamp(Beta / BetaStep, 0, BetaCount - 1.001)
	local JI, BI = floor(JF), floor(BF)
	local JT, BT = JF - JI, BF - BI
	local A = BI * JCount + JI + 1
	local C = A + JCount
	local CT, CP = Tab.CT, Tab.CP

	local T0 = CT[A] + (CT[A + 1] - CT[A]) * JT
	local T1 = CT[C] + (CT[C + 1] - CT[C]) * JT
	local P0 = CP[A] + (CP[A + 1] - CP[A]) * JT
	local P1 = CP[C] + (CP[C + 1] - CP[C]) * JT

	return T0 + (T1 - T0) * BT, P0 + (P1 - P0) * BT
end

--- Thrust (N) and shaft torque (N m) of a propeller turning at RPM with the air coming in at V (m/s, along its axis)
--- D in meters, Beta in degrees at 3/4 radius
function Flight.PropellerForces(Tab, D, Beta, RPM, V, Rho)
	local N = RPM / 60
	if N < 0.5 or not Tab then return 0, 0 end

	local CT, CP = Flight.PropCoefficients(Tab, max(V, 0) / (N * D), Beta)

	-- Tips past Mach 0.85 or so lose thrust and soak up power
	local Tip = sqrt((pi * N * D) ^ 2 + V * V) / 343

	if Tip > 0.85 then
		CT = CT * max(0.3, 1 - 1.5 * (Tip - 0.85))
		CP = CP * (1 + 2 * (Tip - 0.85))
	end

	local N2 = N * N

	return CT * Rho * N2 * D ^ 4, CP * Rho * N2 * D ^ 5 / (2 * pi)
end
