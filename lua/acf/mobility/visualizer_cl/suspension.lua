-- What holds the wheels up, shown while looking at one
local ACF        = ACF
local Visualizer = ACF.Mobility.Visualizer

local TURNS   = 6
local STEPS   = 14 -- Per turn
local SIDES   = 5 -- Of the wire
local WIRE    = 0.13 -- Radius, for a coil with a radius of 1
local EDGE    = 0.22
local COIL    = 0.15 -- Radius, for a wheel with a radius of 1
local LENGTH  = 10 -- The wire is made for a coil this long, so stretching it doesn't thin it out
local FADED   = 0.35
local ARM     = 1.2 -- Width
local REACH   = 2.5 -- How much of an arm is shown, for a wheel with a radius of 1
local LIGHT   = Color(200, 236, 246)
local DARK    = Color(11, 24, 32, 200)
local CLEAR   = ColorAlpha(LIGHT, 0)
local Meshes  = {}

-- Along X, from 0 to 1
local function Build(Tint, Radius)
	local Triangles, Rings = {}, {}

	for Step = 0, TURNS * STEPS do
		local Angle  = Step / STEPS * math.pi * 2
		local Out    = Vector(0, math.cos(Angle), math.sin(Angle))
		local Center = Vector(Step / (TURNS * STEPS), Out.y, Out.z)
		local Ring   = {}

		for Side = 1, SIDES do
			local Turn = Side / SIDES * math.pi * 2

			Ring[Side] = Center + Out * math.cos(Turn) * Radius + Vector(math.sin(Turn) * Radius / LENGTH, 0, 0)
		end

		Rings[#Rings + 1] = Ring
	end

	for I = 1, #Rings - 1 do
		for Side = 1, SIDES do
			local Next       = Side % SIDES + 1
			local A, B, C, D = Rings[I][Side], Rings[I][Next], Rings[I + 1][Next], Rings[I + 1][Side]

			for _, Pos in ipairs({ A, C, B, A, D, C }) do Triangles[#Triangles + 1] = { pos = Pos, color = Tint } end
		end
	end

	local Mesh = Mesh()
	Mesh:BuildFromTriangles(Triangles)

	return Mesh
end

local function BuildAll()
	Meshes.Edge      = Build(DARK, EDGE)
	Meshes.Coil      = Build(LIGHT, WIRE)
	Meshes.FadedEdge = Build(ColorAlpha(DARK, DARK.a * FADED), EDGE)
	Meshes.FadedCoil = Build(ColorAlpha(LIGHT, 255 * FADED), WIRE)
end

--- @return number # How wide to draw the spring of a wheel
function Visualizer.GetCoilRadius(Wheel)
	local _, Maxs = Visualizer.GetBounds(Wheel)

	return math.max(Maxs.x, Maxs.y, Maxs.z) * COIL
end

--- Needs a 3D context and a color material.
function Visualizer.DrawSpring(From, To, Radius, IsFaded)
	if not Meshes.Coil then BuildAll() end

	local Way       = To - From
	local Transform = Matrix()

	Transform:SetTranslation(From)
	Transform:SetAngles(Way:Angle())
	Transform:Scale(Vector(Way:Length(), Radius, Radius))

	cam.PushModelMatrix(Transform)
	Meshes[IsFaded and "FadedEdge" or "Edge"]:Draw()
	Meshes[IsFaded and "FadedCoil" or "Coil"]:Draw()
	cam.PopModelMatrix()
end

--- Fades towards its far end. Needs a 3D context and a color material.
--- @param Longest number? # Units after which it is gone, as they often reach well out of the vehicle
function Visualizer.DrawArm(From, To, Longest)
	local Way = To - From

	if Longest and Way:Length() > Longest then To = From + Way:GetNormalized() * Longest end

	render.StartBeam(2)
	render.AddBeam(From, ARM, 0, LIGHT)
	render.AddBeam(To, ARM, 1, CLEAR)
	render.EndBeam()
end

--- Needs a 3D context.
--- @param Focus table # The wheel looked at. Those slaved to it only show their springs
function Visualizer.DrawSuspension(View, Focus)
	render.SetColorMaterialIgnoreZ()

	for _, Node in ipairs(View.List) do
		if Node.Suspension and (Node == Focus or Node.Sources[1] == Focus) then
			local Radius = Visualizer.GetCoilRadius(Node.Entity)

			for _, Part in ipairs(Node.Suspension) do
				if IsValid(Part.Anchor) and (Part.IsSpring or Node == Focus) then
					local From, To = Node.Entity:LocalToWorld(Part.Near), Part.Anchor:LocalToWorld(Part.Far)

					if Part.IsSpring then
						Visualizer.DrawSpring(From, To, Radius, Node ~= Focus)
					else
						Visualizer.DrawArm(From, To, Radius / COIL * REACH)
					end
				end
			end
		end
	end
end
