local ACF            = ACF
local Clipping       = ACF.Clipping
local DrawModel      = FindMetaTable("Entity").DrawModel
local EnableClipping = render.EnableClipping
local PushClipPlane  = render.PushCustomClipPlane
local PopClipPlane   = render.PopCustomClipPlane

local UV_SIZE = 48 -- Units one repeat of a seal's texture spans

local Normal      = Vector()
local Transform   = Matrix()
local ModelVerts  = {} -- Model path -> the render mesh's triangle vertices, every submesh together
local ModelMats   = {} -- Model path -> its first submesh's material path
local Materials   = {} -- Material path -> IMaterial

local function GetModelVerts(Model)
	local Verts = ModelVerts[Model]
	if Verts then return Verts end

	Verts = {}

	for _, SubMesh in ipairs(util.GetModelMeshes(Model) or {}) do
		ModelMats[Model] = ModelMats[Model] or SubMesh.material

		for _, Vert in ipairs(SubMesh.triangles) do Verts[#Verts + 1] = Vert.pos end
	end

	ModelVerts[Model] = Verts

	return Verts
end

local function GetMaterial(Path)
	local Found = Materials[Path]

	if not Found then
		Found = Material(Path)
		Materials[Path] = Found
	end

	return Found
end

local function DestroySeals(Entity)
	local Seals = Entity.ACF_ClipSeals

	if Seals and Seals.Mesh then Seals.Mesh:Destroy() end

	Entity.ACF_ClipSeals = nil
end

-- Seals the sealed clips' cuts through the visible model, which is finer than the physics one
local function BuildSeals(Entity, Clips, Scale, Model)
	local Tris = {}
	local Sealed

	for _, Clip in ipairs(Clips) do
		if Clip.Seal then Sealed = true break end
	end

	if Sealed then
		local Verts = {}

		for I, Vert in ipairs(GetModelVerts(Model)) do
			Verts[I] = Vector(Vert.x * Scale.x, Vert.y * Scale.y, Vert.z * Scale.z)
		end

		local Surface, Caps = Clipping.CutConvex(Verts, Clips)

		if Surface then
			for I, Clip in ipairs(Clips) do
				if Clip.Seal then
					local Facing = -Clip.Normal
					local Angles = Clip.Normal:Angle()
					local Right, Up = Angles:Right(), Angles:Up()

					for _, Pos in ipairs(Caps[I]) do
						Tris[#Tris + 1] = { pos = Pos, normal = Facing, u = Pos:Dot(Right) / UV_SIZE, v = Pos:Dot(Up) / UV_SIZE }
					end
				end
			end
		end
	end

	local Seals = { Clips = Clips, Scale = Scale, Model = Model }

	if Tris[1] then
		Seals.Mesh = Mesh()
		Seals.Mesh:BuildFromTriangles(Tris)
	end

	Entity.ACF_ClipSeals = Seals
	Entity:CallOnRemove("ACF_ClipSeals", DestroySeals)

	return Seals
end

-- Rebuilt whenever Improved Clipping swaps in a new clip list, or the entity is resized or changes shape
local function GetSeals(Entity, Clips)
	local Scale = Entity.Scale
	if not Scale then return end

	local Model = Entity:GetModel()
	local Seals = Entity.ACF_ClipSeals

	if not Seals or Seals.Clips ~= Clips or Seals.Scale ~= Scale or Seals.Model ~= Model then
		DestroySeals(Entity)

		Seals = BuildSeals(Entity, Clips, Scale, Model)
	end

	return Seals.Mesh
end

--- Draws a scaled entity's model cut by its Improved Clipping clips, then the seals of the sealed ones.
--- @param Entity entity # A scalable entity that set ImprovedClippingExternalMesh
--- @param Clips table # Its clips, the list Improved Clipping holds
function Clipping.DrawModel(Entity, Clips)
	local Pos    = Entity:GetPos()
	local Angles = Entity:GetAngles()
	local Was    = EnableClipping(true)
	local Inside = false

	for I = 1, #Clips do
		local Clip = Clips[I]

		Normal:Set(Clip.Normal)
		Normal:Rotate(Angles)

		PushClipPlane(Normal, Normal:Dot(Pos) + Clip.Distance)

		if Clip.Inside then Inside = true end
	end

	DrawModel(Entity)

	if Inside then
		render.CullMode(MATERIAL_CULLMODE_CW)
		DrawModel(Entity)
		render.CullMode(MATERIAL_CULLMODE_CCW)
	end

	for _ = 1, #Clips do PopClipPlane() end

	EnableClipping(Was)

	local Seals = GetSeals(Entity, Clips)
	if not Seals then return end

	local R, G, B, A = Entity:GetColor4Part()
	local Path       = Entity:GetMaterial()
	local Blend      = render.GetBlend()

	Transform:Identity() -- SetAngles keeps the matrix's scale, so reusing it lets float error shrink the seals
	Transform:SetTranslation(Pos)
	Transform:SetAngles(Angles)

	render.SetMaterial(GetMaterial(Path ~= "" and Path or ModelMats[Entity:GetModel()] or "models/debug/debugwhite"))
	render.SetColorModulation(R / 255, G / 255, B / 255)
	render.SetBlend(Blend * A / 255)
	cam.PushModelMatrix(Transform)
		Seals:Draw()
	cam.PopModelMatrix()
	render.SetBlend(Blend)
	render.SetColorModulation(1, 1, 1)
end
