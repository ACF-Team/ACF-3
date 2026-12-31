DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 4

ACF.Entities.AutoRegister(2026091001, function()
	MENU_FIELD("ACF.Sensors.Optic", "Sensor", {
		Title                     = "#acf.menu.fields.acf_optic.sensor",
		InstantiateTypeForDefault = "ACF.Sensors.Optic.Camera.Gen2",
		OnlyAllowSubtypes         = true,
	})
	MENU_FIELD("Number", "ZoomMin",    {Title = "#acf.menu.fields.acf_optic.zoom_min", Min = 1, Max = 90, Default = 1, Decimals = 1})
	MENU_FIELD("Number", "ZoomMax",    {Title = "#acf.menu.fields.acf_optic.zoom_max", Min = 1, Max = 90, Default = 75, Decimals = 1})
	MENU_FIELD("Number", "ZoomSpeed",  {Title = "#acf.menu.fields.acf_optic.zoom_speed", Min = 0.1, Max = 30, Default = 5, Decimals = 1})
	MENU_FIELD("Number", "ZoomSmoothing", {Title = "#acf.menu.fields.acf_optic.zoom_smoothing", Min = 0, Max = 2, Default = 0, Decimals = 2})
	MENU_FIELD("Number", "SlewMin",    {Title = "#acf.menu.fields.acf_optic.slew_min", Min = 0.01, Max = 10, Default = 0.1, Decimals = 2})
	MENU_FIELD("Number", "SlewMax",    {Title = "#acf.menu.fields.acf_optic.slew_max", Min = 0.01, Max = 10, Default = 1, Decimals = 2})
	MENU_FIELD("Number", "GimbalCone", {Title = "#acf.menu.fields.acf_optic.gimbal_cone", Min = 0, Max = 180, Default = 180, Decimals = 0})
	MENU_FIELD("Number", "MinElevation", {Title = "#acf.menu.fields.acf_optic.min_elevation", Min = -90, Max = 0, Default = -90, Decimals = 1})
	MENU_FIELD("Number", "MaxElevation", {Title = "#acf.menu.fields.acf_optic.max_elevation", Min = 0, Max = 90, Default = 90, Decimals = 1})
	MENU_FIELD("Number", "MinAzimuth",   {Title = "#acf.menu.fields.acf_optic.min_azimuth", Min = -180, Max = 0, Default = -180, Decimals = 1})
	MENU_FIELD("Number", "MaxAzimuth",   {Title = "#acf.menu.fields.acf_optic.max_azimuth", Min = 0, Max = 180, Default = 180, Decimals = 1})
	MENU_FIELD("Number", "Priority",   {Title = "#acf.menu.fields.acf_optic.priority", Min = 1, Max = 5, Default = 1, Decimals = 0})
end, "Optic", "Optics")

ENT.TiltMin, ENT.TiltMax = -60, 35 -- Pitch a tilting head turns through, any further and it hits the turntable

--- @return table|nil # The optic's sensor class, nil on the client until it has arrived
local function GetClass(Optic)
	return ACF.Classes.GetTypeByName(Optic:GetNW2String("ACF_OpticType"))
end

--- @return vector # The point the optic aims from, on its head's turning axis at the height of its lens
function ENT:GetPivot()
	local Class = GetClass(self)

	return self:LocalToWorld(Class and Vector(0, 0, Class.Lens.z) or self:OBBCenter())
end

--- @return vector # Where the view starts when looking along the world direction Dir, at the lens of the head turned that way
function ENT:GetLensPos(Dir)
	local Class = GetClass(self)

	if not Class then return self:GetPivot() end

	local Look = self:WorldToLocalDir(Dir):Angle()
	local Axis = Vector(0, 0, Class.TiltAxis or 0)
	local Tilt = Class.TiltAxis and math.Clamp(math.NormalizeAngle(Look.p), self.TiltMin, self.TiltMax) or 0
	local Lens = Class.Lens - Axis

	Lens:Rotate(Angle(Tilt, Look.y, 0))

	return self:LocalToWorld(Axis + Lens)
end

--- @return vector # The local direction Dir kept within the optic's elevation and azimuth limits and gimbal cone, Dir itself while inside them
function ENT:ClampLook(Dir)
	local Look      = Dir:Angle()
	local Elevation = -math.NormalizeAngle(Look.p) -- Up and right are positive, as on turrets
	local Azimuth   = -math.NormalizeAngle(Look.y)
	local Up        = math.Clamp(Elevation, self:GetNW2Float("ACF_OpticMinElevation", -90), self:GetNW2Float("ACF_OpticMaxElevation", 90))
	local Right     = math.Clamp(Azimuth, self:GetNW2Float("ACF_OpticMinAzimuth", -180), self:GetNW2Float("ACF_OpticMaxAzimuth", 180))

	if Up ~= Elevation or Right ~= Azimuth then Dir = Angle(-Up, -Right, 0):Forward() end

	return ACF.ClampToCone(Dir, self:GetNW2Float("ACF_OpticGimbal", 180))
end

function ENT:LocalToWorldDir(Dir) return (LocalToWorld(Dir, angle_zero, vector_origin, self:GetAngles())) end
function ENT:WorldToLocalDir(Dir) return (WorldToLocal(Dir, angle_zero, vector_origin, self:GetAngles())) end
