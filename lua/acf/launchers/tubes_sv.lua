local Launchers  = ACF.Launchers
local ANGLE_NONE = Angle()

-- Where rounds leave a weapon and in what order. Each tube is a table, local to the weapon:
--   Position -> Its muzzle
--   Angle    -> Where it points, nil for straight ahead

local Tubes = {}
Tubes.__index = Tubes

--- @param List table The tubes in firing order
--- @param Scale number? How much to scale their positions by
function Launchers.CreateTubes(List, Scale)
	local New = { Index = 1 }

	for Index, Tube in ipairs(List) do
		New[Index] = { Index = Index, Position = Tube.Position * (Scale or 1), Angle = Tube.Angle or ANGLE_NONE }
	end

	return setmetatable(New, Tubes)
end

function Tubes:Count()
	return #self
end

--- The tube to fire from, the next call gives the one after it
function Tubes:Next()
	local Tube = self[self.Index]

	self.Index = self.Index % #self + 1

	return Tube
end

--- The middle of all the muzzles
function Tubes:GetCenter()
	local Center = Vector()

	for _, Tube in ipairs(self) do Center:Add(Tube.Position) end

	return Center / #self
end

--- Starts over from the first tube
function Tubes:Reset()
	self.Index = 1
end
