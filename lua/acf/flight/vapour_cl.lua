-- Water the air drops when an aircraft pulls hard, gets near the speed of sound or flies high. Particles are in acf_vapour.pcf
-- Air speeding up over something gets thinner and colder. Cold enough and it's cloud until it slows down again
-- What it should look like and when is from NASA SP-514, Patterns in the Sky
local ACF = ACF

local Clamp, min, max, sqrt, log, sin, abs = math.Clamp, math.min, math.max, math.sqrt, math.log, math.sin, math.abs

local InchToMeter = 0.0254
local MachOne     = 340 -- m/s, what the drag rise goes by
local White       = Color(250, 252, 255)

local function Smooth(X, From, To)
	X = Clamp((X - From) / (To - From), 0, 1)

	return X * X * (3 - 2 * X)
end

local Sea = { Share = 1, Heat = 288.15, Spread = 6, Water = 1, Pressure = 101325, Density = 1.225 }

--- The air somewhere, against what's at sea level
-- GMX knows how thick it is at a position. Without it it's sea level everywhere
function ACF.GetAirAt(Pos)
	local Lookup = gmx and gmx.GetAirDensityAtPos
	if not Lookup then return Sea end

	local Share = Lookup(Pos) / 2 -- 2 is what physenv has by default
	if abs(Share - 1) < 0.001 then return Sea end
	if Share <= 0.001 then return end

	-- How high up on earth the air is like this, the temperature comes from that
	local Height  = min((1 - Share ^ 0.235) / 2.2558e-5, 20000)
	local Heat    = max(288.15 - 0.0065 * Height, 216.65)
	local Density = 1.225 * Share

	return {
		Share    = Share,
		Heat     = Heat,
		Spread   = max(6 + 0.002 * Height, 1.5), -- degrees it has to cool before there's cloud, dryer higher up
		Water    = Clamp(Share ^ 2.2, 0.15, 1.3),
		Pressure = Density * 287 * Heat,
		Density  = Density,
	}
end

-- Humidity isn't even, clouds of all of this come and go at the same speed and lift. 0.7 to 1.3 of the usual spread
local function GetPatch(Pos)
	local X, Y, Z = Pos.x / 9000, Pos.y / 9000, Pos.z / 5000

	return 1 + 0.12 * sin(X + 1.3 * sin(Y * 0.7)) + 0.1 * sin(Y * 1.6 + Z) + 0.08 * sin(X * 2.9 - Y * 2.3 + Z * 1.7)
end

local function GetAir(Fx, Pos)
	if (Fx.NextAir or 0) < RealTime() then
		Fx.NextAir = RealTime() + 0.2
		Fx.Air     = ACF.GetAirAt(Pos)
	end

	return Fx.Air
end

-- Degrees the air cools when its pressure drops this much
local function Cooling(Air, Drop)
	return 0.2857 * Air.Heat * min(Drop / Air.Pressure, 0.6)
end

local Three = Vector()

local function Set(Effect, Index, X, Y, Z)
	Three:SetUnpacked(X, Y or X, Z or X)
	Effect:SetControlPoint(Index, Three)
end

local function DriveWing(Fx, Base, Name, Side, Back, Load, OnWing, OffTip)
	local Tip   = Base:GetNW2Vector("ACF_VapourTip" .. Name)
	local Chord = Base:GetNW2Float("ACF_VapourTipChord" .. Name)

	if Chord <= 0 then return end

	local RootChord = Base:GetNW2Float("ACF_VapourRootChord" .. Name)
	local Root      = Base:GetNW2Vector("ACF_VapourRoot" .. Name)
	local Up        = Load < 0 and -1 or 1
	local Mean      = (Chord + RootChord) * 0.5
	local Radius    = Clamp(Mean * 0.035, 1.5, 9)

	-- Off the back of the tip
	local From = Base:LocalToWorld(Tip - Vector(Chord * 0.7, 0, 0))
	local Gap  = Fx.Speed * 0.03

	ACF.DriveSmoke(Fx, "Vortex" .. Name, "acf_vortex", From + Back * Gap * 0.5, Back, Radius, White, OffTip, true)

	local Start = Fx:Set("Start" .. Name, OffTip > 0.02 and "acf_vortex_root" or nil, From, Back)

	if Start then
		Start:SetControlPoint(0, From)
		Start:SetControlPoint(1, From + Back * Gap)
		Set(Start, 2, Radius)
		Start:SetControlPoint(3, Fx["Vortex" .. Name].Tint)
		Set(Start, 4, 1, OffTip, 1)
		Set(Start, 7, 1 / max(Gap, 1))
	end

	-- Strongest halfway out, only a hard pull fills it from the body to the tip
	local Raise = Up * Mean * 0.1
	local In    = Root + Vector(RootChord * -0.15, Root.y * -0.3, Raise)
	local Out   = Tip + Vector(Chord * -0.15, Side * Chord * -0.35, Raise * 0.5)
	local A     = Base:LocalToWorld(LerpVector(0.35 * (1 - OnWing), In, Out))
	local B     = Base:LocalToWorld(LerpVector(1 - 0.3 * (1 - OnWing), In, Out))
	local Puff  = Clamp(Mean * 0.36, 8, 90)

	ACF.DriveSmoke(Fx, "Wing" .. Name, "acf_wing_vapour", A, Back, Puff, White, OnWing, true)

	local Sheet = Fx:Get("Wing" .. Name)

	if Sheet then
		Sheet:SetControlPoint(1, B)
		Sheet:SetControlPoint(6, A)
		Sheet:SetControlPointOrientation(6, Base:GetForward(), Base:GetRight(), Base:GetUp() * Up)
	end

	local Torn  = Clamp(OnWing * 1.6 - 0.5, 0, 1)
	local Inner = LerpVector(0.15 + 0.2 * (1 - OnWing), Root - Vector(RootChord * 0.6, 0, 0), Tip - Vector(Chord * 0.6, 0, 0))
	local Outer = LerpVector(0.9, Root - Vector(RootChord * 0.6, 0, 0), Tip - Vector(Chord * 0.6, 0, 0))

	Inner.z, Outer.z = Inner.z + Raise * 0.7, Outer.z + Raise * 0.5

	A = Base:LocalToWorld(Inner)
	B = Base:LocalToWorld(Outer)

	ACF.DriveSmoke(Fx, "Torn" .. Name, "acf_wing_tatters", A, Back, Puff, White, Torn, true)

	local Tatters = Fx:Get("Torn" .. Name)

	if Tatters then
		Tatters:SetControlPoint(1, B)
		Tatters:SetControlPoint(5, Back * Fx.Speed * -0.72)
	end
end

-- @param Depth How far the rim sits behind the front.
local function DriveCone(Fx, Key, Middle, Back, Radius, Depth, Amount, Eye)
	local Effect = Fx:Set(Key, Amount > 0.02 and "acf_vapour_cone" or nil, Middle, Back)
	if not Effect then return end

	local Lit = Fx.ConeLit

	if not Lit or Lit.Next < RealTime() then
		Lit = { Next = RealTime() + 0.25, Tint = ACF.GetSunlit(White, Middle) }
		Fx.ConeLit = Lit
	end

	local To     = (Eye - Middle):GetNormalized()
	local Facing = abs(To:Dot(Back))
	local Across = Back:Cross(To):GetNormalized() * Radius
	local Ang    = Back:Angle()
	local Rim    = Middle + Back * Depth * 0.6

	Effect:SetControlPoint(0, Middle - Back * Depth * 0.4)
	Effect:SetControlPoint(1, Rim)
	Set(Effect, 2, Radius)
	Effect:SetControlPoint(3, Lit.Tint)

	-- Discs lie flat on up
	Effect:SetControlPoint(5, Middle)
	Effect:SetControlPointOrientation(5, Ang:Up(), Ang:Right(), Back)

	Effect:SetControlPoint(6, Middle + Back * Depth * 0.2 + Across)
	Effect:SetControlPoint(7, Middle + Back * Depth * 0.2 - Across)
	Set(Effect, 8, Radius * 0.2 + Depth * 0.6, Amount * (1 - Smooth(Facing, 0.12, 0.6)), Amount * Smooth(Facing, 0.05, 0.45))
	Set(Effect, 9, 1 / max(Depth, 1))
end

--- Everything around the airframe, called every frame for a baseplate
function ACF.DriveVapour(Fx, Base, Eye)
	local Pos   = Base:GetPos()
	local Air   = GetAir(Fx, Pos)
	local Speed = Fx.Speed * InchToMeter

	if not Air or Speed < 30 then Fx:Clear() return end

	local Back = -Fx.Move:GetNormalized()
	local Load = Base:GetNW2Float("ACF_VapourLoad", 0)

	-- The server only sends steps
	Load    = Lerp(min(RealFrameTime() * 9, 1), Fx.Load or Load, Load)
	Fx.Load = Load

	local Spread = Air.Spread * GetPatch(Pos)
	local Pull   = min(abs(Load), 1.6)
	local Wind   = 0.5 * Air.Density * Speed * Speed
	local OnWing = Clamp((Cooling(Air, 1.6 * Pull * Wind) - Spread) / 18, 0, 1) ^ 0.8 * Air.Water

	-- A lot colder in the core of a vortex, they show up first
	local OffTip = Clamp((Cooling(Air, Air.Density * (1.3 * Pull * Speed) ^ 2) - Spread) / 12, 0, 1) * Air.Water

	-- Comes and goes a little
	local Time = RealTime()
	local Beat = 1 + 0.06 * sin(Time * 23) + 0.05 * sin(Time * 41 + 1)

	OnWing = min(OnWing * Beat, 1)

	DriveWing(Fx, Base, "L", 1, Back, Load, OnWing, min(OffTip, 1))
	DriveWing(Fx, Base, "R", -1, Back, Load, OnWing, min(OffTip, 1))

	-- Air going past the body gets over the speed of sound first and drops back through a shock
	local Mach  = Speed / MachOne
	local Local = Mach + 0.28
	local Drop  = Air.Heat * (1 - (1 + 0.2 * Mach * Mach) / (1 + 0.2 * Local * Local))
	local Share = Smooth(Mach, 0.86, 0.95) * (1 - 0.7 * Smooth(Mach, 1.03, 1.2)) * (1 - Smooth(Mach, 1.2, 1.5))

	Drop = Drop * Share

	-- It fades going out from the body, thick wet air reaches the dew point further out
	local Reach  = Drop > Spread and log(Drop / Spread) * 1.05 or 0
	local Cone   = Clamp((Reach - 0.2) / 0.5, 0, 1) * min(Air.Water, 1)
	local TipL   = Base:GetNW2Vector("ACF_VapourTipL")
	local TipR   = Base:GetNW2Vector("ACF_VapourTipR")
	local Half   = max(TipL.y, -TipR.y)

	Reach = Reach * Half * (1 + 0.025 * sin(Time * 31) + 0.02 * sin(Time * 53 + 2))

	-- Leans back the faster it goes
	local Lean  = 0.4 + min(sqrt(max(Mach * Mach - 1, 0)), 0.9)
	local Root  = (Base:GetNW2Vector("ACF_VapourRootL") + Base:GetNW2Vector("ACF_VapourRootR")) * 0.5
	local Chord = Base:GetNW2Float("ACF_VapourRootChordL")

	Root.y = 0

	DriveCone(Fx, "Cone", Base:LocalToWorld(Root - Vector(Chord * 0.42, 0, 0)), Back, Reach, Reach * Lean, Cone * (0.9 + 0.1 * Beat), Eye)
	DriveCone(Fx, "NoseCone", Base:LocalToWorld(Root + Vector(Chord * 0.42, 0, 0)), Back, Reach * 0.36, Reach * 0.36 * Lean, Cone * 0.65 * Beat, Eye)
end

--- Water out of an engine freezes when it's cold enough outside
-- @param Burn 0 to 1, how much fuel goes through it.
function ACF.DriveContrail(Fx, Key, Pos, Back, Radius, Burn)
	local Air  = GetAir(Fx, Pos)
	local Cold = Air and Clamp((235 - Air.Heat) / 8, 0, 1) or 0

	-- It's vapour a bit longer before it freezes
	local Amount = Fx.Speed > 1500 and Cold * min(Burn * 1.5, 1) or 0

	ACF.DriveSmoke(Fx, Key, "acf_contrail", Pos + Back * Radius * 24, Back, Radius, White, Amount, true)

	-- The newest point of it is held at the engine until the next one comes, so they have to come at the same pace for everyone
	local Effect = Fx:Get(Key)

	if Effect then Set(Effect, 4, 1, Amount, 1) end
end
