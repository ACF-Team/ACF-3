local ACF = ACF

-- GeoPrim: a minimal geometric-primitive tree for describing what a projectile is physically made of.
-- Ammo types build one of these once (in UpdateRoundData / BaseConvert), and it becomes the single
-- source of truth for both the ammo menu's 2D visualizer AND any volume-derived quantity (e.g. an
-- explosive filler's mass) that currently gets hand-rolled per ammo type. Primitives are laid out
-- end-to-end along a single local axis ("X" = down the length of the round); Offset is a scalar
-- distance along that axis, not a full 3D position, since every round ACF models is axially symmetric.
-- The same tree also gives the round's render mesh (BuildMesh) and collision hull (GetHull).
--
-- Each shape ("Cylinder", "Cone", "Ogive", "Fins", "Box") is its own subclass rather than a tag switched on everywhere:
-- GeoPrim.New dispatches to the matching subclass, and GetLength/GetRadius/GetShapeVolume/DrawShape are
-- overridden per shape instead of branching on self.Shape at every call site.
local GeoPrim = {}
GeoPrim.__index = GeoPrim

ACF.GeoPrim = GeoPrim

local Shapes = {}

local SEGMENTS      = 16 -- Sides of a round primitive's mesh
local HULL_SEGMENTS = 8 -- Same for its collision hull
local OGIVE_STEPS   = 6 -- Rings along a curved nose

-- Registers a shape subclass under Name (e.g. "Cylinder"), inheriting the base GeoPrim methods.
-- Returns the new class table for the caller to fill in with GetLength/GetRadius/GetShapeVolume/DrawShape.
local function DefineShape(Name, Base)
	local Class = setmetatable({}, { __index = Base or GeoPrim })
	Class.__index = Class
	Shapes[Name] = Class
	return Class
end

-- Shape is one of "Cylinder" (Radius, Height), "Cone" (Radius, TipRadius, Height -- a frustum; TipRadius
-- defaults to 0 for a true point), "Ogive" (same as Cone, but curved), "Fins" (Radius, Span, Chord, TipChord,
-- Thickness, Count) or "Box" (SizeX, SizeY, SizeZ). Height/Chord/SizeX run along the axis.
function GeoPrim.New(Shape, Params)
	local Class = Shapes[Shape]

	if not Class then error("GeoPrim.New: unknown shape '" .. tostring(Shape) .. "'", 2) end

	return setmetatable({
		Params    = Params or {},
		Offset    = 0,     -- distance along the parent's axis where this primitive starts
		Material  = nil,   -- descriptive label shown in visualizer tooltips, e.g. "Steel Penetrator"
		IsVoid    = false, -- true for cavities (hollow point, shaped-charge liner): subtracts volume instead of adding it
		Children  = {},
		CachedVol = nil,
	}, Class)
end

function GeoPrim:SetOffset(Offset)
	self.Offset = Offset
	return self
end

-- Moves this primitive and its children off the axis
function GeoPrim:SetPlace(Y, Z)
	self.Place = Vector(0, Y, Z)
	return self
end

-- Leaves this primitive out of the collision hull, for details that don't change its outline
function GeoPrim:SetNoHull()
	self.NoHull = true
	return self
end

function GeoPrim:SetMaterial(Material)
	self.Material = Material
	return self
end

-- Name of the finish it's rendered with, see ACF.Projectiles.Looks. Children without one use their parent's
function GeoPrim:SetLook(Look)
	self.Look = Look
	return self
end

function GeoPrim:SetVoid(IsVoid)
	self.IsVoid = IsVoid
	return self
end

-- Adds Child as a sub-primitive positioned Offset units along this primitive's axis. Returns Child so
-- calls can be chained: Parent:AddChild(GeoPrim.New(...)):SetMaterial(...).
function GeoPrim:AddChild(Child, Offset)
	Child.Offset = Offset or Child.Offset
	self.Children[#self.Children + 1] = Child
	self.CachedVol = nil
	return Child
end

-- Cached volume of this primitive plus its children, with void children (cavities) subtracted rather
-- than added. Units follow whatever units Params was built with (ACF round geometry is in cm, so this
-- comes out in cm^3). Cache is invalidated automatically by AddChild; call :Invalidate() after mutating
-- Params or IsVoid directly.
function GeoPrim:GetVolume()
	if self.CachedVol then return self.CachedVol end

	local Total = self:GetShapeVolume()

	for _, Child in ipairs(self.Children) do
		local ChildVol = Child:GetVolume()
		Total = Total + (Child.IsVoid and -ChildVol or ChildVol)
	end

	Total = math.max(Total, 0)
	self.CachedVol = Total
	return Total
end

function GeoPrim:Invalidate()
	self.CachedVol = nil
end

-- Builds the tooltip text for a hover region: the material name plus this primitive's own bounding
-- box (length x diameter), converted from cm (the units ACF round geometry is built in) to mm.
function GeoPrim:GetRegionLabel()
	local LengthMm   = math.Round(self:GetLength() * 10)
	local DiameterMm = math.Round(self:GetRadius() * 2 * 10)

	return ("%s\n%dx%d mm"):format(self.Material, DiameterMm, LengthMm)
end

-- Draws this primitive's side-profile silhouette into an ammo visualizer panel (see acf_panel.lua's
-- Panel:AddVisualizer/AddRegion) and recurses into children. X is this primitive's own left edge in
-- panel pixels; a child's edge is X + Child.Offset * Scale. MaxDiameterPx clamps how tall the shape is
-- allowed to draw regardless of physical radius, so an oversized caliber doesn't blow out the panel.
-- Void children are drawn in Panel's background color on top of their parent, so cavities read as a
-- visible cut rather than requiring real polygon subtraction. The shape-specific rasterization lives in
-- each subclass's :DrawShape.
function GeoPrim:Draw(Panel, X, CenterY, Scale, MaxDiameterPx, Color, BGColor)
	local LengthPx = self:GetLength() * Scale

	if LengthPx > 0 then
		local DrawColor = self.IsVoid and (BGColor or Color(40, 40, 45)) or Color

		self:DrawShape(Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)
	end

	for _, Child in ipairs(self.Children) do
		Child:Draw(Panel, X + Child.Offset * Scale, CenterY, Scale, MaxDiameterPx, Color, BGColor)
	end

	return X + LengthPx
end

-- Adds the triangles of this primitive and its children to Triangles, in the format of IMesh:BuildFromTriangles.
-- GetUV returns the texture coordinates of a look, X is where the parent starts. Cavities aren't cut out, so they're skipped
function GeoPrim:BuildMesh(Triangles, GetUV, X, Look)
	if self.IsVoid then return Triangles end

	X    = (X or 0) + self.Offset
	Look = self.Look or Look

	local First = #Triangles + 1

	self:AddTriangles(Triangles, X, GetUV(Look))

	for _, Child in ipairs(self.Children) do
		Child:BuildMesh(Triangles, GetUV, X, Look)
	end

	if self.Place then
		for Index = First, #Triangles do Triangles[Index].pos = Triangles[Index].pos + self.Place end -- Triangles share their points
	end

	return Triangles
end

-- Adds the points of the convex hull around this primitive and its children to Points, for PhysicsInitConvex
function GeoPrim:GetHull(Points, X)
	Points = Points or {}

	if self.IsVoid or self.NoHull then return Points end

	X = (X or 0) + self.Offset

	local First = #Points + 1

	self:AddHullPoints(Points, X)

	for _, Child in ipairs(self.Children) do
		Child:GetHull(Points, X)
	end

	if self.Place then
		for Index = First, #Points do Points[Index] = Points[Index] + self.Place end
	end

	return Points
end

-- Shapes with no surface of their own leave these empty
function GeoPrim:AddTriangles() end
function GeoPrim:AddHullPoints() end

local function AddVertex(Triangles, Pos, Normal, U, V)
	Triangles[#Triangles + 1] = { pos = Pos, normal = Normal, u = U, v = V }
end

-- The six sides of a block, its corners listed around the bottom and then around the top
local BlockSides = { { 1, 2, 3, 4 }, { 5, 6, 7, 8 }, { 1, 2, 6, 5 }, { 2, 3, 7, 6 }, { 3, 4, 8, 7 }, { 4, 1, 5, 8 } }

local function AddBlock(Triangles, Corners, U, V)
	local Center = Vector()

	for _, Corner in ipairs(Corners) do Center:Add(Corner / 8) end

	for _, Side in ipairs(BlockSides) do
		local A, B, C, D = Corners[Side[1]], Corners[Side[2]], Corners[Side[3]], Corners[Side[4]]
		local Normal     = (C - A):Cross(D - B):GetNormalized()

		-- Front faces wind clockwise, which makes this cross product point inwards
		if Normal:Dot((A + C) * 0.5 - Center) > 0 then
			B, D = D, B
		else
			Normal = -Normal
		end

		for _, Corner in ipairs({ A, B, C, A, C, D }) do AddVertex(Triangles, Corner, Normal, U, V) end
	end
end

----------------------------------------------------------------------------------------------------
-- Revolved: base of every shape that is round around the axis. They give a profile, a list of { X, Radius } points
-- from tail to nose, and get their mesh and hull from it
----------------------------------------------------------------------------------------------------

local Revolved = setmetatable({}, { __index = GeoPrim })

local function GetRing(X, Radius, Segments)
	local Ring = {}

	for Index = 0, Segments do
		local Turn = Index / Segments * math.pi * 2

		Ring[Index] = Vector(X, math.cos(Turn) * Radius, math.sin(Turn) * Radius)
	end

	return Ring
end

-- Direction a stretch of the profile faces, X along the axis and Y away from it
local function GetSlope(From, To)
	return Vector(From[2] - To[2], To[1] - From[1]):GetNormalized()
end

function Revolved:AddTriangles(Triangles, X, U, V)
	local Profile = self:GetProfile()
	local Around  = GetRing(0, 1, SEGMENTS)
	local Slopes  = {}

	for Index = 1, #Profile - 1 do Slopes[Index] = GetSlope(Profile[Index], Profile[Index + 1]) end

	local function GetNormal(Slope, Segment)
		return Vector(Slope.x, Around[Segment].y * Slope.y, Around[Segment].z * Slope.y)
	end

	for Index, Slope in ipairs(Slopes) do
		local From, To = Profile[Index], Profile[Index + 1]
		local Back     = GetRing(X + From[1], From[2], SEGMENTS)
		local Front    = GetRing(X + To[1], To[2], SEGMENTS)

		-- Averaged with the stretches next to it, so a curved nose shades smoothly
		local BackSlope  = (Slope + (Slopes[Index - 1] or Slope)):GetNormalized()
		local FrontSlope = (Slope + (Slopes[Index + 1] or Slope)):GetNormalized()

		for Segment = 0, SEGMENTS - 1 do
			local Next = Segment + 1

			if To[2] > 0 then
				AddVertex(Triangles, Back[Segment], GetNormal(BackSlope, Segment), U, V)
				AddVertex(Triangles, Front[Segment], GetNormal(FrontSlope, Segment), U, V)
				AddVertex(Triangles, Front[Next], GetNormal(FrontSlope, Next), U, V)
			end

			if From[2] > 0 then
				AddVertex(Triangles, Back[Segment], GetNormal(BackSlope, Segment), U, V)
				AddVertex(Triangles, Front[Next], GetNormal(FrontSlope, Next), U, V)
				AddVertex(Triangles, Back[Next], GetNormal(BackSlope, Next), U, V)
			end
		end
	end

	for _, End in ipairs({ { Profile[1], -1 }, { Profile[#Profile], 1 } }) do
		local Point, Side = End[1], End[2]

		if Point[2] > 0 then
			local Ring   = GetRing(X + Point[1], Point[2], SEGMENTS)
			local Normal = Vector(Side, 0, 0)

			for Segment = 0, SEGMENTS - 1 do
				AddVertex(Triangles, Vector(X + Point[1], 0, 0), Normal, U, V)
				AddVertex(Triangles, Ring[Side > 0 and Segment + 1 or Segment], Normal, U, V)
				AddVertex(Triangles, Ring[Side > 0 and Segment or Segment + 1], Normal, U, V)
			end
		end
	end
end

function Revolved:AddHullPoints(Points, X)
	for _, Point in ipairs(self:GetProfile()) do
		local Ring = GetRing(X + Point[1], Point[2], HULL_SEGMENTS)

		for Segment = 1, Point[2] > 0 and HULL_SEGMENTS or 1 do Points[#Points + 1] = Ring[Segment] end
	end
end

----------------------------------------------------------------------------------------------------
-- Group: no Params -- a shapeless node that exists purely to parent other primitives under one label.
-- Draws no fill of its own, but registers a single hover region spanning its children's full bounding
-- box, so e.g. a penetrator's cylindrical body and its tapered nose -- two different shapes that must
-- be separate GeoPrims to draw correctly -- can still read as one "Steel Penetrator" on hover instead
-- of two independently-hoverable pieces. GetVolume() already sums a primitive's children regardless of
-- its own shape, so a Group's total volume/mass falls out of the existing recursion for free.
----------------------------------------------------------------------------------------------------

local Group = DefineShape("Group")

function Group:GetLength()
	local Farthest = 0

	for _, Child in ipairs(self.Children) do
		Farthest = math.max(Farthest, Child.Offset + Child:GetLength())
	end

	return Farthest
end

function Group:GetRadius()
	local Radius = 0

	for _, Child in ipairs(self.Children) do
		Radius = math.max(Radius, Child:GetRadius() + (Child.Place and Child.Place:Length() or 0))
	end

	return Radius
end

function Group:GetShapeVolume()
	return 0 -- a Group has no geometry of its own; its total volume is entirely its children's
end

function Group:DrawShape(Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx)
	if not self.Material then return end

	local DiaPx = math.min(self:GetRadius() * 2 * Scale, MaxDiameterPx)

	Panel:AddRegion(X, CenterY - DiaPx * 0.5, LengthPx, DiaPx, self:GetRegionLabel())
end

----------------------------------------------------------------------------------------------------
-- Cylinder: Params = { Radius, Height }
----------------------------------------------------------------------------------------------------

local Cylinder = DefineShape("Cylinder", Revolved)

-- Shared by Cylinder and Box, both of which draw as a plain axis-aligned rect. Top/Bottom are rounded
-- outward (floor/ceil) rather than passing float y/height straight to DrawRect: Cone rounds its own
-- radius outward the same way (see Cone:DrawShape), and this class's radius is often flush against a
-- cone's base (e.g. a projectile body meeting its nose cone) -- if only one side rounded outward, the
-- seam between the two shapes would show a 1px step where the "same" radius resolved to different pixel
-- widths.

local function DrawRect(self, Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)
	local RadiusPx = math.min(self:GetRadius() * Scale, MaxDiameterPx * 0.5)
	local Top      = math.floor(CenterY - RadiusPx)
	local Bottom   = math.ceil(CenterY + RadiusPx)

	draw.NoTexture()
	surface.SetDrawColor(DrawColor)
	surface.DrawRect(X, Top, LengthPx, Bottom - Top)

	if self.Material then
		Panel:AddRegion(X, Top, LengthPx, Bottom - Top, self:GetRegionLabel())
	end

	return RadiusPx, Top, Bottom
end

local MATERIAL_CYLINDER_MAIN_GRADIENT   = Material("gui/center_gradient")
local function DrawCylinder(self, Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)
	local _, Top, Bottom = DrawRect(self, Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)

	local GradientColor = DrawColor:Copy()
	GradientColor:AddBrightness(0.2)
	GradientColor.a = 255
	surface.SetMaterial(MATERIAL_CYLINDER_MAIN_GRADIENT)
	surface.SetDrawColor(GradientColor)

	local Width = LengthPx
	local Height = Bottom - Top

	surface.SetMaterial(MATERIAL_CYLINDER_MAIN_GRADIENT)
	surface.SetDrawColor(GradientColor)
	surface.DrawTexturedRectRotated(X + (Width * 0.5), Top + (Height * 0.5), Height, Width, 90)
end

function Cylinder:GetLength()
	return self.Params.Height or 0
end

function Cylinder:GetRadius()
	return self.Params.Radius or 0
end

function Cylinder:GetShapeVolume()
	local R, H = self.Params.Radius or 0, self.Params.Height or 0
	return math.pi * R * R * H
end

function Cylinder:GetProfile()
	return { { 0, self:GetRadius() }, { self:GetLength(), self:GetRadius() } }
end

Cylinder.DrawShape = DrawCylinder

----------------------------------------------------------------------------------------------------
-- Cone: Params = { Radius, TipRadius, Height } -- a frustum; TipRadius defaults to 0 for a true point
----------------------------------------------------------------------------------------------------

local Cone = DefineShape("Cone", Revolved)

function Cone:GetLength()
	return self.Params.Height or 0
end

function Cone:GetRadius()
	local P = self.Params
	return math.max(P.Radius or 0, P.TipRadius or 0)
end

function Cone:GetShapeVolume()
	local P = self.Params
	local R1, R2, H = P.Radius or 0, P.TipRadius or 0, P.Height or 0
	return (math.pi * H / 3) * (R1 * R1 + R1 * R2 + R2 * R2) -- frustum volume
end

-- Radius at a share of the length, 0 at the base and 1 at the tip
function Cone:GetRadiusAt(Share)
	return Lerp(Share, self.Params.Radius or 0, self.Params.TipRadius or 0)
end

function Cone:GetProfile()
	return { { 0, self:GetRadiusAt(0) }, { self:GetLength(), self:GetRadiusAt(1) } }
end

function Cone:DrawShape(Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)

	-- Rasterized as a stack of columns rather than surface.DrawPoly: a triangle/frustum
	-- polygon here rendered inconsistently (and sometimes not at all) across GMod versions
	-- regardless of vertex winding, so this sidesteps DrawPoly entirely for tapered shapes.
	--
	-- Columns are walked at whole-pixel boundaries (not fractional LengthPx/Cols slices) --
	-- surface.DrawRect rounds x and w independently, so two adjacent fractional-width rects
	-- can round to boundaries that don't quite meet, leaving a 1px seam. Integer columns of
	-- width 1 can't drift apart from each other since there's nothing left to round.
	local StartPx = math.floor(X)
	local EndPx   = math.floor(X + LengthPx)

	surface.SetDrawColor(DrawColor)

	-- Top/Bottom are rounded outward (floor/ceil) rather than passing float y/height straight
	-- to DrawRect: it floors y and height independently, and near the tip -- where RadiusHere
	-- is a fraction of a pixel -- that let one side's rounding collapse to nothing a few
	-- columns before the other side did, making the taper look lopsided instead of symmetric.
	-- Clamped back to the silhouette's own outward-rounded bounds so that outward rounding
	-- can't push a column's rect a pixel past the parent shape's outline.
	local MaxTop    = math.floor(CenterY - MaxDiameterPx * 0.5)
	local MaxBottom = math.ceil(CenterY + MaxDiameterPx * 0.5)

	for PixelX = StartPx, EndPx - 1 do
		local T = (PixelX + 0.5 - X) / LengthPx
		local RadiusHere = math.min(self:GetRadiusAt(math.Clamp(T, 0, 1)) * Scale, MaxDiameterPx * 0.5)
		local Top    = math.max(math.floor(CenterY - RadiusHere), MaxTop)
		local Bottom = math.min(math.ceil(CenterY + RadiusHere), MaxBottom)

		if Bottom > Top then
			surface.DrawRect(PixelX, Top, 1, Bottom - Top)
		end
	end

	if self.Material then
		local TallPx = math.min(self:GetRadius() * 2 * Scale, MaxDiameterPx)
		Panel:AddRegion(X, CenterY - TallPx * 0.5, LengthPx, TallPx, self:GetRegionLabel())
	end
end

----------------------------------------------------------------------------------------------------
-- Ogive: Params = { Radius, TipRadius, Height } -- a nose curving from Radius to TipRadius, tangent to the body behind it
----------------------------------------------------------------------------------------------------

local Ogive = DefineShape("Ogive", Cone)

function Ogive:GetRadiusAt(Share)
	local Tip    = self.Params.TipRadius or 0
	local Depth  = (self.Params.Radius or 0) - Tip
	local Length = math.max(self:GetLength(), Depth) -- The arc needs to be at least as long as it is deep

	if Depth <= 0 then return Tip end

	local Arc = (Depth ^ 2 + Length ^ 2) / (2 * Depth)

	return Tip + math.max(0, math.sqrt(Arc ^ 2 - (Share * Length) ^ 2) + Depth - Arc)
end

function Ogive:GetProfile()
	local Profile = {}

	for Step = 0, OGIVE_STEPS do
		local Share = Step / OGIVE_STEPS

		Profile[Step + 1] = { Share * self:GetLength(), self:GetRadiusAt(Share) }
	end

	return Profile
end

function Ogive:GetShapeVolume()
	local Profile = self:GetProfile()
	local Volume  = 0

	for Index = 1, #Profile - 1 do
		local From, To = Profile[Index], Profile[Index + 1]

		Volume = Volume + math.pi / 3 * (To[1] - From[1]) * (From[2] ^ 2 + From[2] * To[2] + To[2] ^ 2)
	end

	return Volume
end

----------------------------------------------------------------------------------------------------
-- Fins: Params = { Radius, Span, Chord, TipChord, Thickness, Count } -- a ring of fins standing on a body of Radius,
-- their trailing edges at the start of the primitive. Too thin to collide with, so they aren't part of the hull
----------------------------------------------------------------------------------------------------

local Fins = DefineShape("Fins")

function Fins:GetLength()
	return self.Params.Chord or 0
end

function Fins:GetRadius()
	return (self.Params.Radius or 0) + (self.Params.Span or 0)
end

function Fins:GetShapeVolume()
	local P = self.Params

	return P.Count * P.Thickness * P.Span * (P.Chord + P.TipChord) * 0.5
end

function Fins:AddTriangles(Triangles, X, U, V)
	local P     = self.Params
	local Half  = P.Thickness * 0.5
	local Outer = self:GetRadius()

	for Index = 1, P.Count do
		local Turn    = (Index - 0.5) / P.Count * math.pi * 2 -- Four of them make an X
		local Out     = Vector(0, math.cos(Turn), math.sin(Turn))
		local Side    = Vector(0, -Out.z, Out.y) * Half
		local Corners = {}

		for _, Offset in ipairs({ Side, -Side }) do
			Corners[#Corners + 1] = Vector(X, 0, 0) + Out * P.Radius + Offset
			Corners[#Corners + 1] = Vector(X + P.Chord, 0, 0) + Out * P.Radius + Offset
			Corners[#Corners + 1] = Vector(X + P.TipChord, 0, 0) + Out * Outer + Offset
			Corners[#Corners + 1] = Vector(X, 0, 0) + Out * Outer + Offset
		end

		AddBlock(Triangles, Corners, U, V)
	end
end

function Fins:DrawShape(Panel, X, CenterY, Scale, MaxDiameterPx, LengthPx, DrawColor)
	local Outer = math.min(self:GetRadius() * Scale, MaxDiameterPx * 0.5)

	surface.SetDrawColor(DrawColor)
	surface.DrawRect(X, math.floor(CenterY - Outer), LengthPx, math.ceil(Outer * 2))

	if self.Material then
		Panel:AddRegion(X, CenterY - Outer, LengthPx, Outer * 2, self:GetRegionLabel())
	end
end

----------------------------------------------------------------------------------------------------
-- Box: Params = { SizeX, SizeY, SizeZ }
----------------------------------------------------------------------------------------------------

local Box = DefineShape("Box")

function Box:GetLength()
	return self.Params.SizeX or 0
end

function Box:GetRadius()
	local P = self.Params
	return math.max(P.SizeY or 0, P.SizeZ or 0) * 0.5
end

function Box:GetShapeVolume()
	local P = self.Params
	return (P.SizeX or 0) * (P.SizeY or 0) * (P.SizeZ or 0)
end

Box.DrawShape = DrawRect

function Box:AddHullPoints(Points, X)
	local P    = self.Params
	local Y, Z = P.SizeY * 0.5, P.SizeZ * 0.5

	for _, Along in ipairs({ X, X + P.SizeX }) do
		Points[#Points + 1] = Vector(Along, -Y, -Z)
		Points[#Points + 1] = Vector(Along, Y, -Z)
		Points[#Points + 1] = Vector(Along, Y, Z)
		Points[#Points + 1] = Vector(Along, -Y, Z)
	end
end

function Box:AddTriangles(Triangles, X, U, V)
	local Corners = {}

	self:AddHullPoints(Corners, X)

	AddBlock(Triangles, Corners, U, V)
end
