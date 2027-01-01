local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

-- The ends of a gearbox's shafts move with its size
local function GetPlane(Entity, Plane, Settings)
	local Own = Settings[Entity]

	return ACF.LocalPlane(Plane.Pos * (Own and Own.Scale / Entity.ScaleMult or 1), Plane.Dir)
end

--- Whether every link would still hold with other sizes. Shows the owner those that wouldn't.
--- @param Settings table # By gearbox
--- @return boolean
function Tuning.CanKeepLinks(Settings)
	local Holds = true

	for Gearbox in pairs(Settings) do
		for _, Link in ipairs(Mobility.GetLinks(Gearbox)) do
			local Source, Target = Link.Source, Link.Target

			if Source == Gearbox or Source.Out then -- One from another gearbox is among its own
				local Input  = Target.In and GetPlane(Target, Target.In, Settings)
				local InPos  = Target:LocalToWorld(Input and Input.Pos or vector_origin)
				local Output = GetPlane(Source, Source.Out or select(2, Mobility.Ports.GetSide(Source, InPos)), Settings)

				local Bends, Angle = ACF.IsDriveshaftAngleExcessive(Target, Input, Source, Output)

				if Bends then
					Holds = false

					Mobility.LinkFailure.Angle(Source, Output, Target, Input, Angle)
				end
			end
		end
	end

	return Holds
end
