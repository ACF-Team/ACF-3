local ACF      = ACF
local Mobility = ACF.Mobility
local Ports    = Mobility.Ports or {}

Mobility.Ports = Ports

--- Side (0 left, 1 right) and output plane of a gearbox facing a world position. A single-output gearbox has
--- only side 0.
--- @param Gearbox entity
--- @param WorldPos vector
--- @return number
--- @return table
function Ports.GetSide(Gearbox, WorldPos)
	if Gearbox.SingleOutput or Gearbox:WorldToLocal(WorldPos).y < 0 then return 0, Gearbox.OutL end

	return 1, Gearbox.OutR
end
