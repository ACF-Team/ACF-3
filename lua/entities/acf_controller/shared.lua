DEFINE_BASECLASS("acf_base_simple")

ENT.ACF_InvisibleToBallistics = true

-- Number of Gun1/Gun2/Gun3 slots, shared by every module that iterates or looks up weapons by slot
ENT.NUM_WEAPONS = 3

-- Camera index of the view through a linked optic controller's optics, after the Cam1/Cam2/Cam3 slots
ENT.OPTIC_CAM = 4

function ENT:GetWeapon(Slot)
	local Getter = self["GetGun" .. Slot]
	if not Getter then return NULL end

	local Gun = Getter(self)

	return IsValid(Gun) and Gun.IsACFWeapon and Gun or NULL
end

-- The controller's live settings are NetworkVars (see below). AIOUseDefaults is a request for the default
-- config, applied by init.lua's ACF_OnVerifyClientData on spawn (always true from the menu, matching the
-- previous behavior).
ACF.Entities.AutoRegister(2026111701, function()
	MENU_FIELD("Boolean", "AIOUseDefaults", {Title = "#acf.menu.fields.acf_controller.aio_use_defaults", Default = true})

	LINKED_ENTITY_FIELD("Seat",             {AcceptableClasses = {prop_vehicle_prisoner_pod = true}})
	LINKED_ENTITY_FIELD("Baseplate",        {AcceptableClasses = {acf_baseplate = true}})
	LINKED_ENTITY_FIELD("Gearbox",          {AcceptableClasses = {acf_gearbox = true}})
	LINKED_ENTITY_FIELD("TurretComputer",   {AcceptableClasses = {acf_turret_computer = true}})
	LINKED_ENTITY_FIELD("GuidanceComputer", {AcceptableClasses = {acf_computer = true}})
	LINKED_ENTITY_FIELD("Radar",            {AcceptableClasses = {acf_radar = true, acf_irst = true}})
	LINKED_ENTITY_FIELD("OpticController",  {AcceptableClasses = {acf_optic_controller = true}})

	LINKED_ENTITY_ARRAY_FIELD("SteerPlates", {AcceptableClasses = {prop_physics = true}})
	LINKED_ENTITY_ARRAY_FIELD("Turrets",     {AcceptableClasses = {acf_turret = true}})
	LINKED_ENTITY_ARRAY_FIELD("Guns",        {AcceptableClasses = {acf_gun = true}})
	LINKED_ENTITY_ARRAY_FIELD("Racks",       {AcceptableClasses = {acf_rack = true}})
	LINKED_ENTITY_ARRAY_FIELD("Receivers",   {AcceptableClasses = {acf_receiver = true}})

	-- Saved from and restored to the network vars with the same names
	FIELD("Entity", "Gun1")
	FIELD("Entity", "Gun2")
	FIELD("Entity", "Gun3")
	FIELD("Entity", "Cam1Parent")
	FIELD("Entity", "Cam2Parent")
	FIELD("Entity", "Cam3Parent")
end, "Controller", "Controllers")

ENT.Editable = true
function ENT:SetupDataTables()
	self:NetworkVar( "Bool", "DisableAIOCam", { KeyName = "disableaiocam", Edit = { type = "Bool", order = 100, title = "#acf.menu.aio.setting.disableaiocam", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disableaiocam" } } )
	self:NetworkVar( "Bool", "DisableAIOHUD", { KeyName = "disableaiohud", Edit = { type = "Bool", order = 101, title = "#acf.menu.aio.setting.disableaiohud", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disableaiohud" } } )
	self:NetworkVar( "Bool", "DisableFiring", { KeyName = "disablefiring", Edit = { type = "Bool", order = 102, title = "#acf.menu.aio.setting.disablefiring", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disablefiring" } } )
	self:NetworkVar( "Bool", "DisableAmmoSelect", { KeyName = "disableammoselect", Edit = { type = "Bool", order = 103, title = "#acf.menu.aio.setting.disableammoselect", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disableammoselect" } } )
	self:NetworkVar( "Bool", "DisableAutoShifter", { KeyName = "disableautoshifter", Edit = { type = "Bool", order = 104, title = "#acf.menu.aio.setting.disableautoshifter", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disableautoshifter"  } } )
	self:NetworkVar( "Bool", "DisableMobility", { KeyName = "disablemobility", Edit = { type = "Bool", order = 105, title = "#acf.menu.aio.setting.disablemobility", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disablemobility"  } } )
	self:NetworkVar( "Bool", "FlipAD", { KeyName = "flipad", Edit = { type = "Bool", order = 106, title = "#acf.menu.aio.setting.flipad", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.flipad" } } )
	self:NetworkVar( "Bool", "ThrottleIgnoresAD", { KeyName = "throttleignoresad", Edit = { type = "Bool", order = 107, title = "#acf.menu.aio.setting.throttleignoresad", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.throttleignoresad" } } )
	self:NetworkVar( "Bool", "ForceCarSteering", { KeyName = "forceawd", Edit = { type = "Bool", order = 108, title = "#acf.menu.aio.setting.forcecarsteering", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.forcecarsteering"  } } )
	self:NetworkVar( "Float", "ReloadAngle", { KeyName = "reloadangle", Edit = { type = "Float", order = 109, title = "#acf.menu.aio.setting.reloadangle", category = "#acf.menu.aio.category.miscellaneous", min = -30, max = 30, tooltip = "#acf.menu.aio.tooltip.reloadangle" } } )
	self:NetworkVar( "Float", "ReloadAngleHorizontal", { KeyName = "reloadangle2", Edit = { type = "Float", order = 110, title = "#acf.menu.aio.setting.reloadanglehorizontal", category = "#acf.menu.aio.category.miscellaneous", min = -30, max = 30, tooltip = "#acf.menu.aio.tooltip.reloadanglehorizontal" } } )
	self:NetworkVar( "Bool", "DisableTurretLock", { KeyName = "disableturretlock", Edit = { type = "Bool", order = 111, title = "#acf.menu.aio.setting.disableturretlock", category = "#acf.menu.aio.category.miscellaneous", tooltip = "#acf.menu.aio.tooltip.disableturretlock" } } )

	self:NetworkVar( "Float", "ZoomSpeed", { KeyName = "zoomspeed", Edit = { type = "Float", order = 200, title = "#acf.menu.aio.setting.zoomspeed", category = "#acf.menu.aio.category.camera_settings", min = 0.001, max = 90, tooltip = "#acf.menu.aio.tooltip.zoomspeed"  } } )
	self:NetworkVar( "Float", "ZoomMin", { KeyName = "zoommin", Edit = { type = "Float", order = 201, title = "#acf.menu.aio.setting.zoommin", category = "#acf.menu.aio.category.camera_settings" , min = 0.001, max = 90, tooltip = "#acf.menu.aio.tooltip.zoommin"  } } )
	self:NetworkVar( "Float", "ZoomMax", { KeyName = "zoommax", Edit = { type = "Float", order = 202, title = "#acf.menu.aio.setting.zoommax", category = "#acf.menu.aio.category.camera_settings" , min = 0.001, max = 90, tooltip = "#acf.menu.aio.tooltip.zoommax"  } } )
	self:NetworkVar( "Float", "SlewMin", { KeyName = "slewmin", Edit = { type = "Float", order = 203, title = "#acf.menu.aio.setting.slewmin", category = "#acf.menu.aio.category.camera_settings" , min = 0.001, max = 10, tooltip = "#acf.menu.aio.tooltip.slewmin"  } } )
	self:NetworkVar( "Float", "SlewMax", { KeyName = "slewmax", Edit = { type = "Float", order = 204, title = "#acf.menu.aio.setting.slewmax", category = "#acf.menu.aio.category.camera_settings" , min = 0.001, max = 10, tooltip = "#acf.menu.aio.tooltip.slewmax"  } } )

	self:NetworkVar( "Int", "CamCount", { KeyName = "camcount", Edit = { type = "Int", order = 300, title = "#acf.menu.aio.setting.camcount", category = "#acf.menu.aio.category.camera_specific_settings", min = 1, max = 3, tooltip = "#acf.menu.aio.tooltip.camcount" } } )
	self:NetworkVar( "Vector", "Cam1Offset", { KeyName = "cam1offset", Edit = { type = "Generic", order = 301, title = "#acf.menu.aio.setting.cam1offset", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam1offset" } } )
	self:NetworkVar( "Int", "Cam1Orbit", { KeyName = "cam1orbit", Edit = { type = "Float", order = 302, title = "#acf.menu.aio.setting.cam1orbit", category = "#acf.menu.aio.category.camera_specific_settings" , min = 0, max = 400, tooltip = "#acf.menu.aio.tooltip.cam1orbit" } } )
	self:NetworkVar( "Entity", "Cam1Parent", { KeyName = "cam1parent", Edit = { type = "Entity", order = 303, title = "#acf.menu.aio.setting.cam1parent", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam1parent" } } )
	self:NetworkVar( "Vector", "Cam2Offset", { KeyName = "cam2offset", Edit = { type = "Generic", order = 304, title = "#acf.menu.aio.setting.cam2offset", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam2offset" } } )
	self:NetworkVar( "Int", "Cam2Orbit", { KeyName = "cam2orbit", Edit = { type = "Float", order = 305, title = "#acf.menu.aio.setting.cam2orbit", category = "#acf.menu.aio.category.camera_specific_settings" , min = 0, max = 400, tooltip = "#acf.menu.aio.tooltip.cam2orbit" } } )
	self:NetworkVar( "Entity", "Cam2Parent", { KeyName = "cam2parent", Edit = { type = "Entity", order = 306, title = "#acf.menu.aio.setting.cam2parent", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam2parent" } } )
	self:NetworkVar( "Vector", "Cam3Offset", { KeyName = "cam3offset", Edit = { type = "Generic", order = 307, title = "#acf.menu.aio.setting.cam3offset", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam3offset" } } )
	self:NetworkVar( "Int", "Cam3Orbit", { KeyName = "cam3orbit", Edit = { type = "Float", order = 308, title = "#acf.menu.aio.setting.cam3orbit", category = "#acf.menu.aio.category.camera_specific_settings" , min = 0, max = 400, tooltip = "#acf.menu.aio.tooltip.cam3orbit" } } )
	self:NetworkVar( "Entity", "Cam3Parent", { KeyName = "cam3parent", Edit = { type = "Entity", order = 309, title = "#acf.menu.aio.setting.cam3parent", category = "#acf.menu.aio.category.camera_specific_settings", tooltip = "#acf.menu.aio.tooltip.cam3parent" } } )
	self:NetworkVar( "Entity", "Gun1", { KeyName = "gun1", Edit = { type = "Entity", order = 500, title = "#acf.menu.aio.setting.gun1", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.gun1" } } )
	self:NetworkVar( "Entity", "Gun2", { KeyName = "gun2", Edit = { type = "Entity", order = 501, title = "#acf.menu.aio.setting.gun2", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.gun2" } } )
	self:NetworkVar( "Entity", "Gun3", { KeyName = "gun3", Edit = { type = "Entity", order = 502, title = "#acf.menu.aio.setting.gun3", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.gun3" } } )
	self:NetworkVar( "Bool", "LockWeaponSlots", { KeyName = "lockweaponslots", Edit = { type = "Bool", order = 503, title = "#acf.menu.aio.setting.lockweaponslots", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.lockweaponslots" } } )
	self:NetworkVar( "Bool", "EnableFCS", { KeyName = "enablefcs", Edit = { type = "Bool", order = 504, title = "#acf.menu.aio.setting.enablefcs", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.enablefcs" } } )
	self:NetworkVar( "Bool", "EnableTimeFuse", { KeyName = "enabletimefuse", Edit = { type = "Bool", order = 505, title = "#acf.menu.aio.setting.enabletimefuse", category = "#acf.menu.aio.category.weapon_settings", tooltip = "#acf.menu.aio.tooltip.enabletimefuse" } } )
	self:NetworkVar( "Float", "SmokeFuse", { KeyName = "smokefuse", Edit = { type = "Float", order = 506, title = "#acf.menu.aio.setting.smokefuse", category = "#acf.menu.aio.category.weapon_settings", min = 0, max = 1, tooltip = "#acf.menu.aio.tooltip.smokefuse" } } )
	self:NetworkVar( "Float", "SmokeDelay", { KeyName = "smokedelay", Edit = { type = "Float", order = 507, title = "#acf.menu.aio.setting.smokedelay", category = "#acf.menu.aio.category.weapon_settings", min = 0, max = 5, tooltip = "#acf.menu.aio.tooltip.smokedelay" } } )
	self:NetworkVar( "Float", "Fire1Delay", { KeyName = "fire1delay", Edit = { type = "Float", order = 508, title = "#acf.menu.aio.setting.fire1delay", category = "#acf.menu.aio.category.weapon_settings", min = 0, max = 5, tooltip = "#acf.menu.aio.tooltip.fire1delay" } } )
	self:NetworkVar( "Float", "Fire2Delay", { KeyName = "fire2delay", Edit = { type = "Float", order = 509, title = "#acf.menu.aio.setting.fire2delay", category = "#acf.menu.aio.category.weapon_settings", min = 0, max = 5, tooltip = "#acf.menu.aio.tooltip.fire2delay" } } )
	self:NetworkVar( "Float", "Fire3Delay", { KeyName = "fire3delay", Edit = { type = "Float", order = 510, title = "#acf.menu.aio.setting.fire3delay", category = "#acf.menu.aio.category.weapon_settings", min = 0, max = 5, tooltip = "#acf.menu.aio.tooltip.fire3delay" } } )

	self:NetworkVar( "Int", "HUDType", { KeyName = "hudtype", Edit = { type = "Combo", order = 400, title = "#acf.menu.aio.setting.hudtype", category = "#acf.menu.aio.category.hud_settings", values = {Minimal = 0, ["Sosna-U"] = 1, ["EMES-15"] = 2}, tooltip = "#acf.menu.aio.tooltip.hudtype" } } )
	self:NetworkVar( "Float", "HUDScale", { KeyName = "hudscale", Edit = { type = "Float", order = 401, title = "#acf.menu.aio.setting.hudscale", category = "#acf.menu.aio.category.hud_settings", min = 0, max = 3, tooltip = "#acf.menu.aio.tooltip.hudscale" } } )
	self:NetworkVar( "Vector", "HUDColor", { KeyName = "hudcolor", Edit = { type = "VectorColor", order = 402, title = "#acf.menu.aio.setting.hudcolor", category = "#acf.menu.aio.category.hud_settings", tooltip = "#acf.menu.aio.tooltip.hudcolor" } } )
	self:NetworkVar( "Vector", "HUDColor2", { KeyName = "hudcolor2", Edit = { type = "VectorColor", order = 403, title = "#acf.menu.aio.setting.hudcolor2", category = "#acf.menu.aio.category.hud_settings", tooltip = "#acf.menu.aio.tooltip.hudcolor2" } } )
	self:NetworkVar( "String", "HUDMaterial", { KeyName = "hudmaterial", Edit = { type = "String", order = 404, title = "#acf.menu.aio.setting.hudmaterial", category = "#acf.menu.aio.category.hud_settings", tooltip = "#acf.menu.aio.tooltip.hudmaterial" } } )

	self:NetworkVar( "Int", "ThrottleIdle", { KeyName = "throttleidle", Edit = { type = "Int", order = 600, title = "#acf.menu.aio.setting.throttleidle", category = "#acf.menu.aio.category.drivetrain_settings", min = 0, max = 100, tooltip = "#acf.menu.aio.tooltip.throttleidle" } } )
	self:NetworkVar( "Int", "SpeedUnit", { KeyName = "speedunit", Edit = { type = "Combo", order = 601, title = "#acf.menu.aio.setting.speedunit", category = "#acf.menu.aio.category.drivetrain_settings", values = {KPH = 0, MPH = 1}, tooltip = "#acf.menu.aio.tooltip.speedunit" } } )
	self:NetworkVar( "Int", "FuelUnit", { KeyName = "fuelunit", Edit = { type = "Combo", order = 602, title = "#acf.menu.aio.setting.fuelunit", category = "#acf.menu.aio.category.drivetrain_settings", values = {L = 0, G = 1}, tooltip = "#acf.menu.aio.tooltip.fuelunit" } } )

	self:NetworkVar( "Int", "BrakeEngagement", { KeyName = "brakeengagement", Edit = { type = "Combo", order = 701, title = "#acf.menu.aio.setting.brakeengagement", category = "#acf.menu.aio.category.brake_settings", values = {Manual = 0, Automatic = 1}, tooltip = "#acf.menu.aio.tooltip.brakeengagement" } } )
	self:NetworkVar( "Int", "DisableWeldBrake", { KeyName = "disableweldbrake", Edit = { type = "Bool", order = 702, title = "#acf.menu.aio.setting.disableweldbrake", category = "#acf.menu.aio.category.brake_settings", tooltip = "#acf.menu.aio.tooltip.disableweldbrake"  } } )
	self:NetworkVar( "Int", "BrakeStrength", { KeyName = "brakestrength", Edit = { type = "Int", order = 703, title = "#acf.menu.aio.setting.brakestrength", category = "#acf.menu.aio.category.brake_settings", min = 0.001, max = 1000, tooltip = "#acf.menu.aio.tooltip.brakestrength"  } } )
	self:NetworkVar( "Int", "BrakeStrengthTop", { KeyName = "brakestrengthtop", Edit = { type = "Int", order = 704, title = "#acf.menu.aio.setting.brakestrengthtop", category = "#acf.menu.aio.category.brake_settings", min = 0.001, max = 1000, tooltip = "#acf.menu.aio.tooltip.brakestrengthtop"  } } )
	self:NetworkVar( "Int", "SpeedLow", { KeyName = "speedlow", Edit = { type = "Int", order = 705, title = "#acf.menu.aio.setting.speedlow", category = "#acf.menu.aio.category.brake_settings", min = 0.001, max = 1000, tooltip = "#acf.menu.aio.tooltip.speedlow"  } } )
	self:NetworkVar( "Int", "SpeedTop", { KeyName = "speedtop", Edit = { type = "Int", order = 706, title = "#acf.menu.aio.setting.speedtop", category = "#acf.menu.aio.category.brake_settings", min = 0.001, max = 1000, tooltip = "#acf.menu.aio.tooltip.speedtop"  } } )

	self:NetworkVar( "Float", "ShiftTime", { KeyName = "shifttime", Edit = { type = "Int", order = 800, title = "#acf.menu.aio.setting.shifttime", category = "#acf.menu.aio.category.shifting_settings", min = 100, max = 3000, tooltip = "#acf.menu.aio.tooltip.shifttime"  } } )
	self:NetworkVar( "Int", "ShiftMinRPM", { KeyName = "shiftminrpm", Edit = { type = "Int", order = 801, title = "#acf.menu.aio.setting.shiftminrpm", category = "#acf.menu.aio.category.shifting_settings", min = 0, max = 10000, tooltip = "#acf.menu.aio.tooltip.shiftminrpm"  } } )
	self:NetworkVar( "Int", "ShiftMaxRPM", { KeyName = "shiftmaxrpm", Edit = { type = "Int", order = 802, title = "#acf.menu.aio.setting.shiftmaxrpm", category = "#acf.menu.aio.category.shifting_settings", min = 0, max = 10000, tooltip = "#acf.menu.aio.tooltip.shiftmaxrpm"  } } )

	self:NetworkVar( "Float", "SteerPercent1", { KeyName = "steerpercent1", Edit = { type = "Float", order = 900, title = "#acf.menu.aio.setting.steerpercent1", category = "#acf.menu.aio.category.car_steering_settings", min = -1, max = 1, tooltip = "#acf.menu.aio.tooltip.steerpercent1" } } )
	self:NetworkVar( "Float", "SteerPercent2", { KeyName = "steerpercent2", Edit = { type = "Float", order = 901, title = "#acf.menu.aio.setting.steerpercent2", category = "#acf.menu.aio.category.car_steering_settings", min = -1, max = 1, tooltip = "#acf.menu.aio.tooltip.steerpercent2" } } )
	self:NetworkVar( "Float", "SteerPercent3", { KeyName = "steerpercent3", Edit = { type = "Float", order = 902, title = "#acf.menu.aio.setting.steerpercent3", category = "#acf.menu.aio.category.car_steering_settings", min = -1, max = 1, tooltip = "#acf.menu.aio.tooltip.steerpercent3" } } )
	self:NetworkVar( "Float", "SteerPercent4", { KeyName = "steerpercent4", Edit = { type = "Float", order = 903, title = "#acf.menu.aio.setting.steerpercent4", category = "#acf.menu.aio.category.car_steering_settings", min = -1, max = 1, tooltip = "#acf.menu.aio.tooltip.steerpercent4" } } )
	self:NetworkVar( "Float", "SteerRate", { KeyName = "steerrate", Edit = { type = "Float", order = 904, title = "#acf.menu.aio.setting.steerrate", category = "#acf.menu.aio.category.car_steering_settings", min = -45, max = 45, tooltip = "#acf.menu.aio.tooltip.steerrate" } } )
	self:NetworkVar( "Int", "SteerLow", { KeyName = "steerlow", Edit = { type = "Int", order = 905, title = "#acf.menu.aio.setting.steerlow", category = "#acf.menu.aio.category.car_steering_settings", min = 0, max = 1000, tooltip = "#acf.menu.aio.tooltip.steerlow" } } )
	self:NetworkVar( "Int", "SteerTop", { KeyName = "steertop", Edit = { type = "Int", order = 906, title = "#acf.menu.aio.setting.steertop", category = "#acf.menu.aio.category.car_steering_settings", min = 0, max = 1000, tooltip = "#acf.menu.aio.tooltip.steertop" } } )
end

-- Thank you march (https://github.com/marchc1/imagestickers/blob/master/lua/imagestickers/properties.lua)
local EditAIOSettings = {
	MenuLabel = "#acf.menu.aio.edit",
	Order = 99999,
	PrependSpacer = true,
	MenuIcon = "icon16/image_edit.png",

	Filter = function(_, ent, _)
		if not IsValid(ent) then return false end
		if not ent.IsACFController then return false end
		return true
	end,

	Action = function(_, ent)
		-- Create a popout window with the control embedded in it
		local window = g_ContextMenu:Add( "DFrame" )
		window:SetSize(400, 500)
		window:SetTitle(language.GetPhrase("acf.menu.aio.window_title"):format(ent:EntIndex()))
		window:Center()
		window:SetSizable(true)
		window:SetDraggable(true)
		window:MoveToFront()

		local Notice = window:Add("DLabel")
		Notice:Dock(TOP)
		Notice:DockMargin(5, 5, 5, 5)
		Notice:SetText("#acf.menu.aio.notice")
		Notice:SetDark(true)
		Notice:SizeToContents()
		Notice:SetFont("ACF_Label")

		local control = window:Add("DEntityProperties")
		function control:EditVariable(varname, item)
			local row = self:CreateRow(item.category, item.title)
			row:Setup(item.type, item)
			row.DataUpdate = function(_)
				if not IsValid(self.m_Entity) then self:EntityLost() return end
				row:SetValue(self.m_Entity:GetNetworkKeyValue(varname))
			end

			row.DataChanged = function(_, val)
				if not IsValid(self.m_Entity) then self:EntityLost() return end
				self.m_Entity:EditValue(varname, tostring(val))
			end

			row:SetTooltip(item.tooltip or "")
		end

		-- Pass entity to control to populate it
		control:SetEntity(ent)
		control:Dock(FILL)
		window.Properties = control

		-- Close window if entity is removed while open
		control.OnEntityLost = function()
			window:Remove()
		end
	end
}

hook.Add( "CanProperty", "block_aio_default_property", function( _, property, ent )
	if (property == "editentity" and ent.IsACFController) then return false end
end )

properties.Add("edit.aio_settings", EditAIOSettings)