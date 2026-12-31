-- Known racks as settings of the procedural ones, by the class names they had before they were converted
local ACF       = ACF
local Launchers = ACF.Launchers
local Designs   = {}

Launchers.RackDesigns = Designs -- ID -> design

--- Adds a rack people can pick by name
--- @param Data table { Name, Type, Caliber (mm), Length (cm), Count, Standing?, Middle? }. Middle is where the old model had the middle of its mount points
function Launchers.RegisterRackDesign(ID, Data)
	Data.ID = ID

	Designs[ID] = Data
end

--- Serialized form of a design
function Launchers.GetRackData(Design)
	return {
		Type = "ACF.Racks." .. Design.Type,
		Data = { Caliber = Design.Caliber, Length = Design.Length, Count = Design.Count, Standing = Design.Standing },
	}
end

--- Like GetRackData with the missiles where the old model had them, for racks that already sit on something
function Launchers.GetConvertedRack(Design)
	local Data   = Launchers.GetRackData(Design)
	local Mounts = ACF.Classes.GetTypeByName(Data.Type):GetMounts(Design.Caliber, Design.Length, Design.Count, Design.Standing and 1 or 0)
	local Middle = Vector()

	for _, Mount in ipairs(Mounts) do Middle:Add(Mount.Position / #Mounts) end

	Data.Data.Offset = Design.Middle - Middle

	return Data
end

do -- MARK: Pods, tubes are the exact caliber of their missiles
	local function Register(ID, Name, Caliber, Length, Count, Middle)
		Launchers.RegisterRackDesign(ID, { Name = Name, Type = "Pod", Caliber = Caliber, Length = Length, Count = Count, Middle = Middle })
	end

	Register("40mm7xPOD", "7x 40mm FFAR Pod", 40, 60, 7, Vector(1.2, 0, 0))
	Register("57mm16xPOD", "16x 57mm S-5 Pod", 57, 85, 16, Vector(1.1, 0, -0.1))
	Register("57mm32xPOD", "32x 57mm S-5 Pod", 57, 85, 32, Vector(11.4, 0, -0.9))
	Register("70mm7xPOD", "7x 70mm Hydra Pod", 70, 106, 7, Vector(2.2, 0, 0))
	Register("70mm19xPOD", "19x 70mm Hydra Pod", 70, 106, 19, Vector(0, 0, -0.1))
	Register("80mm20xPOD", "20x 80mm S-8 Pod", 80, 127, 20, Vector(0, 0, -0.5))
	Register("127mm4xPOD", "4x 127mm Zuni Pod", 127, 200, 4, Vector(0, 0, -0.1))
	Register("1xBGM-71E", "1x BGM-71E Launcher", 152, 117, 1, Vector(0.2, 0, 0))
	Register("2xBGM-71E", "2x BGM-71E Launcher", 152, 117, 2, Vector(-4.9, 0, 0))
	Register("4xBGM-71E", "4x BGM-71E Launcher", 152, 117, 4, Vector(-4.9, 0, -5.7))
	Register("1xKornet", "1x 9M133 Kornet Launcher", 152, 120, 1, Vector(-2.8, 0, 0))
	Register("1xAtaka", "1x 9M120 Ataka Launcher", 130, 183, 1, Vector(0, 0, 3))
	Register("1xSPG9", "1x SPG-9 Launcher", 73, 100, 1, Vector())
	Register("380mmRW61", "1x Raketenwerfer 61 Launcher", 380, 150, 1, Vector(7.4, 0, 0))
	Register("1xFIM-92", "1x FIM-92 Launcher", 70, 152, 1, Vector(0.4, 0, 0))
	Register("2xFIM-92", "2x FIM-92 Launcher", 70, 152, 2, Vector(0.2, 0, 0.4))
	Register("4xFIM-92", "4x FIM-92 Launcher", 70, 152, 4, Vector(0.4, 0, -0.5))
	Register("1xStrela-1", "1x 9M31 Strela Launcher", 120, 180, 1, Vector(0.1, 2.7, 0.1))
	Register("2xStrela-1", "2x 9M31 Strela Launcher", 120, 180, 2, Vector(0.2, 2.7, 0.1))
	Register("4xStrela-1", "4x 9M31 Strela Launcher", 120, 180, 4, Vector(0.7, -0.1, 3.7))
end

do -- MARK: Rails, take anything up to their size
	local function Register(ID, Name, Caliber, Length, Count, Middle, Standing)
		Launchers.RegisterRackDesign(ID, { Name = Name, Type = "Rail", Caliber = Caliber, Length = Length, Count = Count, Middle = Middle, Standing = Standing or false })
	end

	Register("1xRK", "1x Universal Rack", 500, 434, 1, Vector(0, 0, 2.5))
	Register("1xRK_small", "1x Small Universal Rack", 274.32, 289, 1, Vector(0, 0, 2.5))
	Register("2xRK", "2x Universal Rack", 500, 434, 2, Vector(4, 0, -1.7))
	Register("3xRK", "3x BRU-42 Rack", 325, 145, 3, Vector(-4, 0, -3.1))
	Register("4xRK", "4x Universal Rack", 460, 434, 4, Vector(0, 0, 2.3))
	Register("2xAGM-114", "2x AGM-114 Rack", 180, 160, 2, Vector(0, 0.1, 4.9))
	Register("4xAGM-114", "4x AGM-114 Rack", 180, 160, 4, Vector(0, 0.1, -4.1))
	Register("1xAT3RK", "1x 9M14 Malyutka Rack", 125, 86, 1, Vector(3.4, -0.2, 0.9), true)
	Register("1xAT3RKS", "1x Small 9M14 Malyutka Rack", 125, 86, 1, Vector(21, -0.2, 6.1), true)
	Register("3xUARRK", "3x HVAR Rack", 127, 173, 3, Vector(-4.5, 0, 5.3))
	Register("6xUARRK", "6x Artillery Rocket Rack", 180, 370, 6, Vector())
end
