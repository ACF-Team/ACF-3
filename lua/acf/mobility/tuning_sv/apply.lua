local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

local Serialization = ACF.Classes.Serialization

local BENDS = "The changed gearbox sizes would break a driveshaft link, so nothing was changed. Uncheck the box at the top to keep the current sizes, press Fix It!, and then try moving your gearboxes so that their links won't break."

--- An update fills in what it isn't given, so it gets everything.
--- @param Entity entity
--- @return table # What the menu would send to make it as it is
function Tuning.GetMenuData(Entity)
	local Saved = Serialization.Serialize(Entity.ACF_ClassDef, Entity.ACF_LiveData)
	local Data  = {}

	for _, Field in ipairs(ACF.Classes.GetTypeFields(Entity.ACF_ClassDef)) do
		if Field.Menu then Data[Field.Name] = Saved[Field.Name] end
	end

	return table.Copy(Data)
end

local function GetData(Gearbox, Settings)
	local Data = Tuning.GetMenuData(Gearbox)

	Data.Gears        = Settings.Gears
	Data.FinalDrive   = Settings.FinalDrive
	Data.Reverse      = Settings.Reverse
	Data.MinRPM       = Settings.MinRPM
	Data.MaxRPM       = Settings.MaxRPM
	Data.ShiftPoints  = Settings.ShiftPoints
	Data.DiffSlip     = Settings.DiffSlip or Data.DiffSlip
	Data.GearboxScale = Settings.Scale

	return table.Copy(Data)
end

--- A server can forbid some changes. It is asked about all of them first, so that it's all or nothing.
--- @param Changes table # Menu data by entity
--- @return string? # Why it does
function Tuning.GetForbidden(Changes)
	for Entity, Data in pairs(Changes) do
		local Allowed, Reason = hook.Run("ACF_PreUpdateEntity", Entity:GetClass(), Entity, table.Copy(Data))

		if Allowed == false then return Reason or "This server doesn't allow it." end
	end
end

--- Updates engines and gearboxes, keeping their links.
--- @param Changes table # Menu data by entity
function Tuning.Update(Changes)
	local Links = {}

	for Entity in pairs(Changes) do
		if Entity:GetClass() == "acf_gearbox" then table.Add(Links, Mobility.GetLinks(Entity)) end
	end

	for Entity, Data in pairs(Changes) do
		local Ratio = Entity.CVTRatio

		ACF.Entities.Update(Entity, Data)

		Entity.CVTRatio = Ratio -- An update forgets the one a chip has set
	end

	Mobility.RestoreLinks(Links) -- One may not have held while its other end was still to change
end

--- Changes every gearbox whose settings differ. Checks all of them first, so it either changes them all or nothing.
--- @param Old table # Settings by gearbox, as they are
--- @param New table # As they should be
--- @return table? # Why it didn't: Title and Text
function Tuning.Apply(Old, New)
	if not Tuning.CanKeepLinks(New) then return { Title = "Can't change the gearbox sizes", Text = BENDS } end

	local Changes = {}

	for Gearbox, Own in pairs(New) do
		if not ACF.SameData(Own, Old[Gearbox]) then Changes[Gearbox] = GetData(Gearbox, Own) end
	end

	local Forbidden = Tuning.GetForbidden(Changes)

	if Forbidden then return { Title = "Can't change the gearboxes", Text = Forbidden } end

	Tuning.Update(Changes)
end
