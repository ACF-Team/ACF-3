local ACF         = ACF
local Projectiles = ACF.Projectiles
local Meshes      = {} -- Key -> { Mesh, Material, Used }, shared by everything that draws the shape
local Looks       = Material("acf/projectiles/looks") -- 4 by 4 swatches, a single texture so a shape is one mesh
local KeepTime    = 60 -- Seconds a mesh is kept after it was last drawn

--- Swatch of each finish a GeoPrim can be given with SetLook
Projectiles.Looks = {
	Steel = 0, Dark  = 1, Brass = 2,  Copper   = 3,
	Olive = 4, Sand  = 5, Grey  = 6,  Aluminum = 7,
	White = 8, Green = 9, Glass = 10, Red      = 11,
	Cloth = 12, Yellow = 13, Orange = 14, Mint = 15,
}

local function GetUV(Look)
	local Swatch = Projectiles.Looks[Look] or 0

	return (Swatch % 4 + 0.5) / 4, (math.floor(Swatch / 4) + 0.5) / 4
end

--- Returns the mesh of a shape as ENT:GetRenderMesh wants it, or nil if nothing can build the shape
function Projectiles.GetRenderMesh(Key)
	local Entry = Meshes[Key]

	if not Entry then
		local Shape = Projectiles.GetShape(Key)
		if not Shape then return end

		local Triangles = Shape:BuildMesh({}, GetUV)

		for _, Vertex in ipairs(Triangles) do Vertex.pos = Vertex.pos / ACF.InchToCm end -- Triangles share their points

		Entry = { Mesh = Mesh(), Material = Looks } -- Made for the material, it would not draw with the one the thermal view swaps in
		Entry.Mesh:BuildFromTriangles(Triangles)

		Meshes[Key] = Entry
	end

	Entry.Used = RealTime()

	return Entry
end

--- Draws a shape with whatever lighting is set
function Projectiles.DrawShape(Key, Transform)
	local Entry = Projectiles.GetRenderMesh(Key)
	if not Entry then return end

	render.SetMaterial(Entry.Material)

	cam.PushModelMatrix(Transform)
		Entry.Mesh:Draw()
	cam.PopModelMatrix()
end

local Sides = { [0] = Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }

--- Lights the shapes drawn until EndLighting as if they were at a position. Only models get this from the engine
function Projectiles.StartLighting(Pos)
	render.SuppressEngineLighting(true)
	render.SetLocalModelLights()

	for Side, Normal in pairs(Sides) do
		local Light = render.ComputeLighting(Pos, Normal)

		render.SetModelLighting(Side, Light:Unpack())
	end
end

function Projectiles.EndLighting()
	render.SuppressEngineLighting(false)
end

timer.Create("ACF Projectile Meshes", KeepTime, 0, function()
	local Oldest = RealTime() - KeepTime

	for Key, Entry in pairs(Meshes) do
		if Entry.Used < Oldest then
			Entry.Mesh:Destroy()

			Meshes[Key] = nil
		end
	end
end)
