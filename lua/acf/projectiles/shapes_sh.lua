-- A shape is a GeoPrim tree of what a round looks like. Shapes go by a text key both realms can rebuild them from,
-- so an entity only networks the key: the type that builds it, which of its parts, and the sizes of that part in cm
local ACF         = ACF
local Classes     = ACF.Classes
local Projectiles = ACF.Projectiles
local Shapes      = setmetatable({}, { __mode = "v" }) -- Key -> shape, rebuilt if nothing used it for a while

--- Makes the key of a shape. Class:Build<Part>(...) returns it as a GeoPrim with its tail at 0
--- @param Class table The ammo type or missile that builds it, or an instance of one
--- @param Part string For ammo "Round", "Projectile", "Charge", "Flight" or "Bomb"
--- @param ... number The sizes Build<Part> takes
function Projectiles.GetKey(Class, Part, ...)
	local Key = { Classes.GetTypeName(Class:GetType()), Part, ... }

	for Index = 3, #Key do Key[Index] = math.Round(Key[Index], 2) end

	return table.concat(Key, ";")
end

--- Returns the shape of a key, centered on its middle, or nil if nothing can build it
function Projectiles.GetShape(Key)
	local Shape = Shapes[Key]
	if Shape then return Shape end

	local Values = string.Explode(";", Key)
	local Class  = Classes.GetTypeByName(Values[1])
	local Build  = Class and Values[2] and Class["Build" .. Values[2]]

	if not Build then return end

	for Index = 3, #Values do Values[Index] = tonumber(Values[Index]) end

	Shape = Build(Class, unpack(Values, 3))
	Shape:SetOffset(Shape:GetLength() * -0.5)

	Shapes[Key] = Shape

	return Shape
end

--- Length and diameter of a shape in inches, as a vector
function Projectiles.GetSize(Key)
	local Shape    = Projectiles.GetShape(Key)
	local Diameter = Shape:GetRadius() * 2

	return Vector(Shape:GetLength(), Diameter, Diameter) / ACF.InchToCm
end

--- Points of the convex hull around a shape in inches, for PhysicsInitConvex
function Projectiles.GetHull(Key)
	local Points = Projectiles.GetShape(Key):GetHull()

	for _, Point in ipairs(Points) do Point:Div(ACF.InchToCm) end

	return Points
end
