local ACF    = ACF
local Flight = ACF.Flight

-- Tells clients where the wing tips are and how hard the wings pull, vapour_cl draws the rest

local abs, floor, max = math.abs, math.floor, math.max

local MToInch  = 1 / 0.0254
local MinSpeed = 40 / 0.0254 -- nothing condenses slower than this
local Interval = 0.1

-- Vertical ones make vapour too but hardly any
local function LiesFlat(W)
	return abs(W.Nz) > 0.7 and W.AspectRatio > 0.8
end

local function ToEnd(W, Strip, Side)
	-- Strips are placed by their middle, half of one is left to the end
	local Out = W.Sy * Side > 0 and 0.5 or -0.5

	return Vector(Strip.X + W.Sx * W.StripWidth * Out, Strip.Y + W.Sy * W.StripWidth * Out, Strip.Z + W.Sz * W.StripWidth * Out) * MToInch
end

local function FindTips(State, Base)
	local Main, Most = {}, 0

	for _, W in ipairs(State.Aero.Wings or {}) do
		if LiesFlat(W) then Most = max(Most, W.Area * W.Slope) end
	end

	for _, W in ipairs(State.Aero.Wings or {}) do
		if LiesFlat(W) and W.Area * W.Slope > Most * 0.5 then Main[#Main + 1] = W end
	end

	State.VapourWings = Main

	for Name, Side in pairs({ L = 1, R = -1 }) do
		local Tip, Root, TipOf

		for _, W in ipairs(Main) do
			for _, S in ipairs(W.Strips) do
				local Y = S.Y * Side

				if Y > 0 then
					if not Tip or Y > Tip.Y * Side then Tip, TipOf = S, W end
					if not Root or Y < Root.Y * Side then Root = S end
				end
			end
		end

		-- The points are on the quarter chord line
		Base:SetNW2Vector("ACF_VapourTip" .. Name, Tip and ToEnd(TipOf, Tip, Side) or vector_origin)
		Base:SetNW2Vector("ACF_VapourRoot" .. Name, Root and Vector(Root.X, Root.Y, Root.Z) * MToInch or vector_origin)
		Base:SetNW2Float("ACF_VapourTipChord" .. Name, Tip and Tip.Chord * MToInch or 0)
		Base:SetNW2Float("ACF_VapourRootChord" .. Name, Root and Root.Chord * MToInch or 0)
	end
end

--- Runs every tick for every aircraft
function Flight.ShareVapour(State, Base, Phys)
	local Now = CurTime()

	if (State.NextVapour or 0) > Now then return end

	State.NextVapour = Now + Interval

	if not State.Aero then return end

	if State.VapourAero ~= State.Aero then
		State.VapourAero = State.Aero
		FindTips(State, Base)
	end

	local Flying = Phys:IsMotionEnabled() and Phys:GetVelocity():LengthSqr() > MinSpeed * MinSpeed

	Base:SetNW2Bool("ACF_VapourFlying", Flying)

	if not Flying then return end

	local CL, Area = 0, 0

	for _, W in ipairs(State.VapourWings) do
		CL   = CL + (W.CL or 0) * W.Area * (W.Nz > 0 and 1 or -1)
		Area = Area + W.Area
	end

	Base:SetNW2Float("ACF_VapourLoad", Area > 0 and floor(CL / Area * 20 + 0.5) / 20 or 0)
end
