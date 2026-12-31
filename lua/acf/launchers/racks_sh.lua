local ACF         = ACF
local Launchers   = ACF.Launchers
local Projectiles = ACF.Projectiles

-- Ways to lay out circles that touch each other, and the spots a cluster of them can be centered on
local Lattices = {
	{ Shift = 0.5, Step = math.sqrt(3) / 2, Centers = { { 0, 0 }, { 0.5, 0 }, { 0.5, math.sqrt(3) / 6 } } },
	{ Shift = 0, Step = 1, Centers = { { 0, 0 }, { 0.5, 0.5 } } },
}
local REACH = 5 -- Rows and columns to look at each way, enough for 32 tubes
local Packs = {} -- Count -> pack

-- Spots of a lattice from the center out, opposite ones after each other so an incomplete ring stays balanced
local function GetSpots(Lattice, Center)
	local Spots = {}

	for Row = -REACH, REACH do
		for Column = -REACH, REACH do
			local X    = Column + Lattice.Shift * (Row % 2) - Center[1]
			local Y    = Row * Lattice.Step - Center[2]
			local Turn = math.Round(math.atan2(Y, X), 4)

			Spots[#Spots + 1] = { X = X, Y = Y, Distance = math.Round(math.sqrt(X * X + Y * Y), 4), Turn = Turn, Axis = math.Round(Turn % 3.1415, 3) }
		end
	end

	table.sort(Spots, function(A, B)
		if A.Distance ~= B.Distance then return A.Distance < B.Distance end
		if A.Axis ~= B.Axis then return A.Axis < B.Axis end

		return A.Turn < B.Turn
	end)

	return Spots
end

--- Packs tubes into the smallest circle, for tubes that are 1 wide
--- @return table Spots List of { X, Y } from the center out
--- @return number Radius How far from the center the outermost tube is
function Launchers.PackTubes(Count)
	local Best = Packs[Count]

	if not Best then
		for _, Lattice in ipairs(Lattices) do
			for _, Center in ipairs(Lattice.Centers) do
				local Spots  = GetSpots(Lattice, Center)
				local Radius = Spots[Count].Distance

				if not Best or Radius < Best.Radius - 0.001 then Best = { Spots = { unpack(Spots, 1, Count) }, Radius = Radius } end
			end
		end

		Packs[Count] = Best
	end

	return Best.Spots, Best.Radius
end

-- Racks are scalable entities. Their path is the key of their shape and how far it is from the entity's origin

function Launchers.GetRackPath(Rack)
	local Offset = Rack.Offset

	return ("%s/%s %s %s"):format(Rack:GetShapeKey(), math.Round(Offset.x, 2), math.Round(Offset.y, 2), math.Round(Offset.z, 2))
end

--- @return string Key Key of the rack's shape
--- @return table Offset Vector
function Launchers.ReadRackPath(Path)
	local Key, Offset = Path:match("^(.-)/(.+)$")

	return Key, Vector(Offset)
end

--- Where missiles go on a rack: { Position, Direction?, Angle }, local to the entity
function Launchers.GetRackMounts(Path)
	local Key, Offset     = Launchers.ReadRackPath(Path)
	local Class, _, Sizes = Projectiles.ReadKey(Key)
	local Mounts          = Class:GetMounts(unpack(Sizes))

	for _, Mount in ipairs(Mounts) do
		Mount.Position = Mount.Position + Offset
		Mount.Angle    = Angle()
	end

	return Mounts
end

--- The rack's collision mesh
function Launchers.GetRackMesh(Path, Scale)
	local Key, Offset = Launchers.ReadRackPath(Path)
	local Hulls       = Projectiles.GetHulls(Key)

	for _, Hull in ipairs(Hulls) do
		for _, Point in ipairs(Hull) do
			Point:Add(Offset)
			Point:Mul(Scale or 1)
		end
	end

	return Hulls
end
