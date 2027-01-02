DEFINE_BASECLASS("acf_base_simple")

ENT.ACF_InvisibleToBallistics = true

-- Number of Gun1/Gun2/Gun3 slots, shared by every module that iterates or looks up weapons by slot
ENT.NUM_WEAPONS = 3

-- Camera index of the view through a linked optic controller's optics, after the Cam1/Cam2/Cam3 slots
ENT.OPTIC_CAM = 4

-- Bind ID -> the method it calls on a linked optic controller
ENT.OPTIC_BINDS = { CycleVision = "CycleVision", PointTrack = "TogglePointTrack" }

function ENT:GetWeapon(Slot)
	local Getter = self["GetGun" .. Slot]
	if not Getter then return NULL end

	local Gun = Getter(self)

	return IsValid(Gun) and Gun.IsACFWeapon and Gun or NULL
end

--- What everything on the HUD with a distance in it gets multiplied with. ACF goes by 12 units to a foot, GMX maps are built at 16
--- Only for showing, how aircraft fly and shells fall has nothing to do with it
function ENT:GetMapScale()
	return gmx and gmx.GetAirDensityAtPos and 12 / 16 or 1
end

-- Indexed by the SpeedUnit setting, Scale is from m/s
ENT.SpeedUnits = { [0] = { Name = "KPH", Scale = 3.6 }, { Name = "MPH", Scale = 2.23694 }, { Name = "KTS", Scale = 1.94384 } }

function ENT:GetSpeedUnitInfo()
	return self.SpeedUnits[self:GetSpeedUnit()] or self.SpeedUnits[0]
end

-- Indexed by the DistanceUnit setting, Scale is from meters
ENT.DistanceUnits = {
	[0] = { Format = "%.0f m", Scale = 1 },
	{ Format = "%.2f km", Scale = 0.001 },
	{ Format = "%.2f mi", Scale = 1 / 1609.344 },
	{ Format = "%.2f NM", Scale = 1 / 1852 },
}

function ENT:FormatDistance(Meters)
	local Unit = self.DistanceUnits[self:GetDistanceUnit()] or self.DistanceUnits[0]

	return Unit.Format:format(Meters * Unit.Scale * self:GetMapScale())
end

-- The controller's live settings are NetworkVars (see below). AIOUseDefaults is a request for the default
-- config, applied by init.lua's ACF_OnVerifyClientData on spawn (always true from the menu, matching the
-- previous behavior).
ACF.Entities.AutoRegister(2026123101, function()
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

	-- How the stores of an aircraft are released, JSON
	FIELD("String", "WeaponModes", {Default = "", MaxLength = 1024, SingleLine = true})
end, "Controller", "Controllers")

ENT.Editable = true
function ENT:SetupDataTables()
	self:NetworkVar( "Bool", "DisableAIOCam", { KeyName = "disableaiocam", Edit = { type = "Bool", order = 100, category = "Miscellaneous", tooltip = "Disables the AIO camera" } } )
	self:NetworkVar( "Bool", "DisableAIOHUD", { KeyName = "disableaiohud", Edit = { type = "Bool", order = 101, category = "Miscellaneous", tooltip = "Disables rendering AIO HUD" } } )
	self:NetworkVar( "Bool", "DisableFiring", { KeyName = "disablefiring", Edit = { type = "Bool", order = 102, category = "Miscellaneous", tooltip = "Disables the AIO's control of your guns" } } )
	self:NetworkVar( "Bool", "DisableAmmoSelect", { KeyName = "disableammoselect", Edit = { type = "Bool", order = 103, category = "Miscellaneous", tooltip = "Disables the AIO ammo selector" } } )
	self:NetworkVar( "Bool", "DisableAutoShifter", { KeyName = "disableautoshifter", Edit = { type = "Bool", order = 104, category = "Miscellaneous", tooltip = "Disables automatic shifting"  } } )
	self:NetworkVar( "Bool", "DisableMobility", { KeyName = "disablemobility", Edit = { type = "Bool", order = 105, category = "Miscellaneous", tooltip = "Disables the AIO's control of your mobility"  } } )
	self:NetworkVar( "Bool", "FlipAD", { KeyName = "flipad", Edit = { type = "Bool", order = 106, category = "Miscellaneous", tooltip = "Flips A and D for steering" } } )
	self:NetworkVar( "Bool", "ThrottleIgnoresAD", { KeyName = "throttleignoresad", Edit = { type = "Bool", order = 107, category = "Miscellaneous", tooltip = "Useful for cars if you want to steer without power" } } )
	self:NetworkVar( "Bool", "ForceCarSteering", { KeyName = "forceawd", Edit = { type = "Bool", order = 108, category = "Miscellaneous", tooltip = "Override to consider mobility as all wheel drive"  } } )
	self:NetworkVar( "Float", "ReloadAngle", { KeyName = "reloadangle", Edit = { type = "Float", order = 109, category = "Miscellaneous", min = -30, max = 30, tooltip = "If nonzero, Elevates the primary weapon to this angle when loading" } } )
	self:NetworkVar( "Float", "ReloadAngleHorizontal", { KeyName = "reloadangle2", Edit = { type = "Float", order = 110, category = "Miscellaneous", min = -30, max = 30, tooltip = "If nonzero, Rotates the primary weapon to this angle when firing" } } )
	self:NetworkVar( "Bool", "DisableTurretLock", { KeyName = "disableturretlock", Edit = { type = "Bool", order = 111, category = "Miscellaneous", tooltip = "Disables the turret lock toggle, keeping turrets always active while in the seat instead of toggled with Reload" } } )
	self:NetworkVar( "Bool", "DisableCCIP", { KeyName = "disableccip", Edit = { type = "Bool", order = 112, category = "Miscellaneous", tooltip = "Aircraft: hides the mark where the picked gun, rocket or bomb would land" } } )

	self:NetworkVar( "Float", "ZoomSpeed", { KeyName = "zoomspeed", Edit = { type = "Float", order = 200, category = "Camera Settings", min = 0.001, max = 90, tooltip = "FOV zoom rate with scroll"  } } )
	self:NetworkVar( "Float", "ZoomMin", { KeyName = "zoommin", Edit = { type = "Float", order = 201, category = "Camera Settings" , min = 0.001, max = 90, tooltip = "FOV when zoomed in (closer to 0)"  } } )
	self:NetworkVar( "Float", "ZoomMax", { KeyName = "zoommax", Edit = { type = "Float", order = 202, category = "Camera Settings" , min = 0.001, max = 90, tooltip = "FOV when zoomed out (closer to 90)"  } } )
	self:NetworkVar( "Float", "SlewMin", { KeyName = "slewmin", Edit = { type = "Float", order = 203, category = "Camera Settings" , min = 0.001, max = 10, tooltip = "Camera rotation rate when zoomed in"  } } )
	self:NetworkVar( "Float", "SlewMax", { KeyName = "slewmax", Edit = { type = "Float", order = 204, category = "Camera Settings" , min = 0.001, max = 10, tooltip = "Camera rotation rate when zoomed out"  } } )

	self:NetworkVar( "Int", "CamCount", { KeyName = "camcount", Edit = { type = "Int", order = 300, category = "Camera Specific Settings", min = 1, max = 3, tooltip = "Number of cameras to use" } } )
	self:NetworkVar( "Vector", "Cam1Offset", { KeyName = "cam1offset", Edit = { type = "Generic", order = 301, category = "Camera Specific Settings", tooltip = "Offset for first camera" } } )
	self:NetworkVar( "Int", "Cam1Orbit", { KeyName = "cam1orbit", Edit = { type = "Float", order = 302, category = "Camera Specific Settings" , min = 0, max = 400, tooltip = "Orbit distance for first camera" } } )
	self:NetworkVar( "Entity", "Cam1Parent", { KeyName = "cam1parent", Edit = { type = "Entity", order = 303, category = "Camera Specific Settings", tooltip = "Parent for first camera (defaults to vehicle)" } } )
	self:NetworkVar( "Vector", "Cam2Offset", { KeyName = "cam2offset", Edit = { type = "Generic", order = 304, category = "Camera Specific Settings", tooltip = "Offset for second camera" } } )
	self:NetworkVar( "Int", "Cam2Orbit", { KeyName = "cam2orbit", Edit = { type = "Float", order = 305, category = "Camera Specific Settings" , min = 0, max = 400, tooltip = "Orbit distance for second camera" } } )
	self:NetworkVar( "Entity", "Cam2Parent", { KeyName = "cam2parent", Edit = { type = "Entity", order = 306, category = "Camera Specific Settings", tooltip = "Parent for second camera (defaults to vehicle)" } } )
	self:NetworkVar( "Vector", "Cam3Offset", { KeyName = "cam3offset", Edit = { type = "Generic", order = 307, category = "Camera Specific Settings", tooltip = "Offset for third camera" } } )
	self:NetworkVar( "Int", "Cam3Orbit", { KeyName = "cam3orbit", Edit = { type = "Float", order = 308, category = "Camera Specific Settings" , min = 0, max = 400, tooltip = "Orbit distance for third camera" } } )
	self:NetworkVar( "Entity", "Cam3Parent", { KeyName = "cam3parent", Edit = { type = "Entity", order = 309, category = "Camera Specific Settings", tooltip = "Parent for third camera (defaults to vehicle)" } } )
	self:NetworkVar( "Entity", "Gun1", { KeyName = "gun1", Edit = { type = "Entity", order = 500, category = "Weapon Settings", tooltip = "Primary weapon (auto-detected if unset)" } } )
	self:NetworkVar( "Entity", "Gun2", { KeyName = "gun2", Edit = { type = "Entity", order = 501, category = "Weapon Settings", tooltip = "Secondary weapon (auto-detected if unset)" } } )
	self:NetworkVar( "Entity", "Gun3", { KeyName = "gun3", Edit = { type = "Entity", order = 502, category = "Weapon Settings", tooltip = "Tertiary weapon, e.g. a rack (auto-detected if unset)" } } )
	self:NetworkVar( "Bool", "LockWeaponSlots", { KeyName = "lockweaponslots", Edit = { type = "Bool", order = 503, category = "Weapon Settings", tooltip = "Locks Gun1/2/3 as set above, disabling auto-detection of newly linked weapons" } } )
	self:NetworkVar( "Bool", "EnableFCS", { KeyName = "enablefcs", Edit = { type = "Bool", order = 504, category = "Weapon Settings", tooltip = "Enables drop and drift compensation." } } )
	self:NetworkVar( "Bool", "EnableTimeFuse", { KeyName = "enabletimefuse", Edit = { type = "Bool", order = 505, category = "Weapon Settings", tooltip = "Sets the primary weapon's Fuze wire input to the FCS's computed travel time" } } )
	self:NetworkVar( "Float", "SmokeFuse", { KeyName = "smokefuse", Edit = { type = "Float", order = 506, category = "Weapon Settings", min = 0, max = 1, tooltip = "IF nonzero, airburst fuse time in seconds for smoke launchers" } } )
	self:NetworkVar( "Float", "SmokeDelay", { KeyName = "smokedelay", Edit = { type = "Float", order = 507, category = "Weapon Settings", min = 0, max = 5, tooltip = "If nonzero, overrides the fire delay for smoke launchers/countermeasures" } } )
	self:NetworkVar( "Float", "Fire1Delay", { KeyName = "fire1delay", Edit = { type = "Float", order = 508, category = "Weapon Settings", min = 0, max = 5, tooltip = "If nonzero, overrides Gun1's fire delay (e.g. missiles)" } } )
	self:NetworkVar( "Float", "Fire2Delay", { KeyName = "fire2delay", Edit = { type = "Float", order = 509, category = "Weapon Settings", min = 0, max = 5, tooltip = "If nonzero, overrides Gun2's fire delay (e.g. missiles)" } } )
	self:NetworkVar( "Float", "Fire3Delay", { KeyName = "fire3delay", Edit = { type = "Float", order = 510, category = "Weapon Settings", min = 0, max = 5, tooltip = "If nonzero, overrides Gun3's fire delay (e.g. missiles)" } } )

	self:NetworkVar( "Int", "HUDType", { KeyName = "hudtype", Edit = { type = "Combo", order = 400, category = "HUD Settings", values = {Minimal = 0, ["Sosna-U"] = 1, ["EMES-15"] = 2}, tooltip = "HUD style" } } )
	self:NetworkVar( "Float", "HUDScale", { KeyName = "hudscale", Edit = { type = "Float", order = 401, category = "HUD Settings", min = 0, max = 3, tooltip = "HUD scale" } } )
	self:NetworkVar( "Vector", "HUDColor", { KeyName = "hudcolor", Edit = { type = "VectorColor", order = 402, category = "HUD Settings", tooltip = "HUD color" } } )
	self:NetworkVar( "Vector", "HUDColor2", { KeyName = "hudcolor2", Edit = { type = "VectorColor", order = 403, category = "HUD Settings", tooltip = "HUD color 2 (for peripherals)" } } )
	self:NetworkVar( "String", "HUDMaterial", { KeyName = "hudmaterial", Edit = { type = "String", order = 404, category = "HUD Settings", tooltip = "If set, draws this material as a fullscreen HUD overlay instead of the built in HUD (saves performance)" } } )

	self:NetworkVar( "Int", "ThrottleIdle", { KeyName = "throttleidle", Edit = { type = "Int", order = 600, category = "Drivetrain Settings", min = 0, max = 100, tooltip = "If nonzero, engines are throttled to this value forever" } } )
	self:NetworkVar( "Int", "SpeedUnit", { KeyName = "speedunit", Edit = { type = "Combo", order = 601, category = "Drivetrain Settings", values = {KPH = 0, MPH = 1, Knots = 2}, tooltip = "Unit speed should be displayed in" } } )
	self:NetworkVar( "Int", "AltitudeUnit", { KeyName = "altitudeunit", Edit = { type = "Combo", order = 601.5, category = "Drivetrain Settings", values = {M = 0, FT = 1}, tooltip = "Aircraft: unit altitude should be displayed in" } } )
	self:NetworkVar( "Int", "DistanceUnit", { KeyName = "distanceunit", Edit = { type = "Combo", order = 601.75, category = "Drivetrain Settings", values = {Meters = 0, Kilometers = 1, Miles = 2, ["Nautical Miles"] = 3}, tooltip = "Unit radar target distances should be displayed in" } } )
	self:NetworkVar( "Int", "FuelUnit", { KeyName = "fuelunit", Edit = { type = "Combo", order = 602, category = "Drivetrain Settings", values = {L = 0, G = 1}, tooltip = "Unit fuel levels should be displayed in" } } )

	self:NetworkVar( "Int", "BrakeEngagement", { KeyName = "brakeengagement", Edit = { type = "Combo", order = 701, category = "Brake Settings", values = {Manual = 0, Automatic = 1}, tooltip = "How the brake is used to stop" } } )
	self:NetworkVar( "Int", "DisableWeldBrake", { KeyName = "disableweldbrake", Edit = { type = "Bool", order = 702, category = "Brake Settings", tooltip = "Disables weld brake and only uses ACF brakes to stop the vehicle (useful for very light cars)"  } } )
	self:NetworkVar( "Int", "BrakeStrength", { KeyName = "brakestrength", Edit = { type = "Int", order = 703, category = "Brake Settings", min = 0.001, max = 1000, tooltip = "Brake strength (at low speed)"  } } )
	self:NetworkVar( "Int", "BrakeStrengthTop", { KeyName = "brakestrengthtop", Edit = { type = "Int", order = 704, category = "Brake Settings", min = 0.001, max = 1000, tooltip = "Brake strength (at top speed)"  } } )
	self:NetworkVar( "Int", "SpeedLow", { KeyName = "speedlow", Edit = { type = "Int", order = 705, category = "Brake Settings", min = 0.001, max = 1000, tooltip = "low speed for brake setting"  } } )
	self:NetworkVar( "Int", "SpeedTop", { KeyName = "speedtop", Edit = { type = "Int", order = 706, category = "Brake Settings", min = 0.001, max = 1000, tooltip = "top speed for brake setting"  } } )

	self:NetworkVar( "Float", "ShiftTime", { KeyName = "shifttime", Edit = { type = "Int", order = 800, category = "Shifting Settings", min = 100, max = 3000, tooltip = "Delay between gear shifts"  } } )
	self:NetworkVar( "Int", "ShiftMinRPM", { KeyName = "shiftminrpm", Edit = { type = "Int", order = 801, category = "Shifting Settings", min = 0, max = 10000, tooltip = "Shifts gear down at this RPM"  } } )
	self:NetworkVar( "Int", "ShiftMaxRPM", { KeyName = "shiftmaxrpm", Edit = { type = "Int", order = 802, category = "Shifting Settings", min = 0, max = 10000, tooltip = "Shifts gear up at this RPM"  } } )

	self:NetworkVar( "Float", "SteerPercent1", { KeyName = "steerpercent1", Edit = { type = "Float", order = 900, category = "Car Steering Settings", min = -1, max = 1, tooltip = "Percent of the steer angle used to steer 1st wheel pair" } } )
	self:NetworkVar( "Float", "SteerPercent2", { KeyName = "steerpercent2", Edit = { type = "Float", order = 901, category = "Car Steering Settings", min = -1, max = 1, tooltip = "Percent of the steer angle used to steer 2nd wheel pair" } } )
	self:NetworkVar( "Float", "SteerPercent3", { KeyName = "steerpercent3", Edit = { type = "Float", order = 902, category = "Car Steering Settings", min = -1, max = 1, tooltip = "Percent of the steer angle used to steer 3rd wheel pair" } } )
	self:NetworkVar( "Float", "SteerPercent4", { KeyName = "steerpercent4", Edit = { type = "Float", order = 903, category = "Car Steering Settings", min = -1, max = 1, tooltip = "Percent of the steer angle used to steer 4th wheel pair" } } )
	self:NetworkVar( "Float", "SteerRate", { KeyName = "steerrate", Edit = { type = "Float", order = 904, category = "Car Steering Settings", min = -45, max = 45, tooltip = "Speed wheels are steered at" } } )
	self:NetworkVar( "Int", "SteerLow", { KeyName = "steerlow", Edit = { type = "Int", order = 905, category = "Car Steering Settings", min = 0, max = 1000, tooltip = "Steer angle at low speed" } } )
	self:NetworkVar( "Int", "SteerTop", { KeyName = "steertop", Edit = { type = "Int", order = 906, category = "Car Steering Settings", min = 0, max = 1000, tooltip = "Steer angle at top speed" } } )

	self:NetworkVar( "Int", "HeliControl", { KeyName = "helicontrol", Edit = { type = "Combo", order = 1000, category = "Flight Settings", values = {["Mouse Aim"] = 0, Keyboard = 1}, tooltip = "Helicopters. Mouse aim points the nose where you look, keyboard flies it with WASD and turns it with the mouse" } } )
end

-- Thank you march (https://github.com/marchc1/imagestickers/blob/master/lua/imagestickers/properties.lua)
local EditAIOSettings = {
	MenuLabel = "Edit AIO Settings",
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
		window:SetTitle("AIO Controller Settings [" .. ent:EntIndex() .. "]")
		window:Center()
		window:SetSizable(true)
		window:SetDraggable(true)
		window:MoveToFront()

		local Notice = window:Add("DLabel")
		Notice:Dock(TOP)
		Notice:DockMargin(5, 5, 5, 5)
		Notice:SetText("MOST changes made here are update live on the AIO controller.\nRedupe and paste if nothing seems to update.\nHover over an option to see its description.")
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