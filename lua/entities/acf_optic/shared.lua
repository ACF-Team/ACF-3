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
	MENU_FIELD("Number", "Priority",   {Title = "#acf.menu.fields.acf_optic.priority", Min = 1, Max = 5, Default = 1, Decimals = 0})
end, "Optic", "Optics")

--- @return vector # The point the optic turns about
function ENT:GetPivot()
	return self:LocalToWorld(self:OBBCenter())
end

--- @return vector # Where the view starts when looking along the world direction Dir, just outside the optic's model
function ENT:GetLensPos(Dir)
	return self:GetPivot() + Dir * self:BoundingRadius()
end

function ENT:LocalToWorldDir(Dir)
	local Pos = LocalToWorld(Dir, angle_zero, vector_origin, self:GetAngles())

	return Pos
end

function ENT:WorldToLocalDir(Dir)
	local Pos = WorldToLocal(Dir, angle_zero, vector_origin, self:GetAngles())

	return Pos
end
