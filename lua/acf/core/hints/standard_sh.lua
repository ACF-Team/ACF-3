-- Build hints for mistakes that stay wrong until the builder fixes them
local ACF = ACF

local function Register(Id, Data)
	return ACF.Diagnostics.Register("Warning", Id, Data)
end

local function Name(Entity, Fallback)
	return IsValid(Entity) and tostring(Entity) or Fallback
end

do -- MARK: Crew hints
	-- The sight line itself is drawn at acf_developer 2 by the gun and rack
	Register("crew_breech_los", {
		Title  = "Cannot See Breech",
		Detail = function(Data)
			return "This crew cannot see the breech of " .. Name(Data.Gun, "its weapon") .. ", blocked by "
				.. Name(Data.Blocker, "another entity") .. "."
		end,
		Help   = "Move the crew or the blocking entity so the crew has a clear line of sight to the breech.",
	})

	-- Data.Reason says why the links were removed, when they were removed for the player
	Register("crew_unlinked", {
		Title  = "Not Linked",
		Detail = function(Data)
			if Data.Reason then return "Links removed: " .. Data.Reason .. "." end

			return "This crew must be linked to something it can operate."
		end,
		Help   = "Link the crew to something it can operate, such as a weapon or a turret. Links are removed if the crew is "
			.. "reparented, changes occupation or ends up out of range.",
	})

	Register("driver_yaw", {
		Title  = "Driver Misaligned",
		Detail = function(Data)
			return "The driver must face the baseplate's forward. Yaw deviation: " .. (Data.Deviation or "?")
				.. ", acceptable: " .. (Data.Limit or "?") .. "."
		end,
		Help   = "Rotate the driver so it faces the baseplate's forward direction, within the shown limit.",
		Ponder = "acf.tankbasics.crew_basics",
	})
end

do -- MARK: Autoloader hints
	Register("autoloader_mount_points", {
		Title  = "Unsupported Rack",
		Detail = "The autoloader is linked to a rack with multiple mount points, which is unsupported.",
		Help   = "Link the autoloader to a rack with a single mount point.",
	})

	Register("autoloader_no_weapon", {
		Title  = "No Weapon",
		Detail = "The autoloader is not linked to a weapon.",
		Help   = "Link the autoloader to a gun or rack.",
	})

	Register("autoloader_no_ammo", {
		Title  = "No Ammo Crate",
		Detail = "The autoloader is not linked to an ammo crate.",
		Help   = "Link the autoloader to an ammo crate the weapon can use.",
	})

	Register("autoloader_misaligned", {
		Title  = "Misaligned",
		Detail = "Autoloader or ammo are probably backwards or greatly misaligned.",
		Help   = "Turn the autoloader to face the right way and move it closer to the breech and the ammo.",
	})
end

do -- MARK: Ammo hints
	Register("weapon_no_ammo", {
		Title  = "No Ammo Crate",
		Detail = "This weapon is not linked to an ammo crate.",
		Help   = "Link the weapon to an ammo crate of a compatible type that is within range.",
	})

	Register("ammo_no_weapon", {
		Title  = "No Weapon",
		Detail = "This crate is not linked to a weapon.",
		Help   = "Link this crate to a weapon that can use its ammo.",
	})

	Register("weapon_not_loading", {
		Title  = "Not Loading",
		Detail = "Ammo is available but the weapon is not loading. Fire it or use the Reload input to try again.",
		Help   = "Fire the weapon or use the Reload input to start a reload.",
	})

	Register("weapon_ammo_stage", {
		Title  = "No First Stage Ammo",
		Detail = function(Data)
			return "No linked crate is at ammo stage " .. (Data.Stage or "?") .. "."
		end,
		Help   = "Link a first stage crate or lower the stage of a linked crate, weapons only load from first stage crates.",
	})
end

do -- MARK: Fuel hints
	Register("fueltank_leaking", {
		Title  = "Leaking",
		Detail = "Leaking fuel.",
		Help   = "The leak will seal itself over time.",
	})
end

do -- MARK: Mobility hints
	Register("engine_no_gearbox", {
		Title  = "No Output",
		Detail = "This engine drives nothing.",
		Help   = "Link the engine to a gearbox, a wheel or another engine.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("engine_weak", {
		Title  = "Too Weak",
		Detail = function(Data)
			return "Engine too weak for this weight, aim for about " .. (Data.Power or "?") .. " kW" ..
				(Data.IsShared and " in total." or ".")
		end,
		Help   = "Most of its power goes into just moving this much weight, so little is left to speed up with. Use a " ..
			"stronger engine or make the vehicle lighter. Changing the gears won't fix it, they can't add power.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("engine_stalled", {
		Title  = "Stalled",
		Detail = "Stalled under load.",
		Help   = "A heavy load stalls an engine, such as stopping in gear. Give this engine a launch clutch in the " ..
			"ACF menu, which slips instead. Without one, open the clutch or shift to neutral to stop.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("gearbox_no_input", {
		Title  = "No Input",
		Detail = "Nothing drives this gearbox.",
		Help   = "Link an engine or another gearbox to this gearbox.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("gearbox_no_output", {
		Title  = "No Output",
		Detail = "This gearbox drives nothing.",
		Help   = "Link this gearbox to wheels or other gearboxes.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	local function SizingExceeded(Data)
		return "Rating exceeded by " .. ((Data.Percent or 0) - 100) .. "%"
	end

	-- Data.Source is the gearbox ahead whose reduction multiplies the most torque into this one
	local function SizingCause(Data)
		local Source = Data.Source

		if not IsValid(Source) then return "" end

		return " Gearbox [" .. Source:EntIndex() .. "] multiplies torque by " .. (Data.Multiplier or "?") .. "x."
	end

	Register("gearbox_undersized", {
		Title  = "Undersized",
		Detail = function(Data)
			return SizingExceeded(Data) .. ", set scale to " .. (Data.Scale or "?") .. "." .. SizingCause(Data)
		end,
		Help   = "Increase this gearbox's scale, or move the reduction from the gearboxes before it into this " ..
			"gearbox or a later one.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	-- No scale is sufficient here, so the detail leaves the scale out
	Register("gearbox_undersized_max", {
		Title  = "Undersized at Max Scale",
		Detail = function(Data)
			return SizingExceeded(Data) .. " at max scale." .. SizingCause(Data)
		end,
		Help   = "Even the largest scale can't take this much torque. Move the reduction from the gearboxes " ..
			"before it into this gearbox or a later one, or split the load between several gearboxes.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("gearbox_oversized", {
		Title  = "Oversized",
		Detail = function(Data)
			return "Uses " .. (Data.Percent or "?") .. "% of its rating, scale " .. (Data.Scale or "?") .. " is enough."
		end,
		Help   = "This gearbox is bigger than it needs to be. Lower its scale to save on mass and cost.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("cvt_wrong_target", {
		Title  = "Wrong Target RPM",
		Detail = function(Data)
			local Held = (Data.Low or "?") .. " - " .. (Data.High or "?") .. " RPM"

			if (Data.Speedup or 1) ~= 1 then
				return "Input turns " .. Data.Speedup .. "x as fast as the engine, holding it at " .. Held .. "."
			end

			return "Holds the engine at " .. Held .. ", set the target to " .. (Data.PeakMin or "?") .. " - " .. (Data.PeakMax or "?") .. "."
		end,
		Help   = "Set this CVT's target RPM to the engine's powerband, and any gearboxes between them to a ratio of 1. " ..
			"Put the reduction in the gearboxes after the CVT instead.",
		Ponder = "acf.tankbasics.drivetrain",
	})

	Register("controller_no_baseplate", {
		Title  = "No Baseplate",
		Detail = "This controller is not linked to a baseplate.",
		Help   = "Link the controller to the vehicle's baseplate.",
		Ponder = "acf.tankbasics.baseplates",
	})

	Register("controller_no_gearbox", {
		Title  = "No Gearbox",
		Detail = "This controller is not linked to a gearbox.",
		Help   = "Link the controller to the main gearbox, the one the engines are linked to.",
		Ponder = "acf.tankbasics.baseplates",
	})

	Register("controller_shift_rpm", {
		Title  = "No Shift RPM",
		Detail = function(Data)
			return "Shift RPMs are set to " .. (Data.RPM or 0) .. ", the controller will not shift gears."
		end,
		Help   = "Set the shift RPMs under Edit Properties in the context menu, or enable Disable Auto Shifter if you shift gears yourself.",
		Ponder = "acf.tankbasics.baseplates",
	})

	Register("controller_no_reverse", {
		Title  = "No Reverse",
		Detail = "No reverse gear.",
		Help   = "Give the main gearbox a gear with a negative ratio, or put a gearbox with a negative second " ..
			"gear, such as a transfer case, between it and the wheels.",
		Ponder = "acf.tankbasics.baseplates",
	})

	Register("controller_backward", {
		Title  = "Drives Backward",
		Detail = function(Data)
			local Gearbox = Data.Gearbox
			local Which   = Data.Count == 1 and IsValid(Gearbox) and "Gearbox [" .. Gearbox:EntIndex() .. "] turns its"
				or (Data.Count or "Some") .. " gearboxes turn their"

			return Which .. " wheels backward when driving forward."
		end,
		Help   = "Change the sign of that gearbox's Final Drive, or turn the gearbox around. Fix My Drivetrain can do this " ..
			"too, right click an engine or gearbox in the context menu.",
		Ponder = "acf.tankbasics.baseplates",
	})

	Register("controller_parent", {
		Title  = "Bad Parent",
		Detail = "This controller must be parented to the baseplate or its contraption.",
		Help   = "Parent the controller to the baseplate or to something in its contraption.",
		Ponder = "acf.tankbasics.baseplates",
	})
end

do -- MARK: Sensor hints
	Register("sensorsync_no_sensors", {
		Title  = "No Sensors",
		Detail = "This synchronizer is not linked to any sensors.",
		Help   = "Link the synchronizer to one or more sensors.",
	})
end

do -- MARK: Turret hints
	Register("turret_computer_no_gun", {
		Title  = "No Gun",
		Detail = "This computer is not linked to a gun.",
		Help   = "Link the computer to a gun.",
	})

	Register("turret_motor_no_drive", {
		Title  = "No Turret Drive",
		Detail = "This motor is not linked to a turret drive.",
		Help   = "Link the motor to a turret drive.",
	})

	Register("turret_gyro_no_drive", {
		Title  = "No Turret Drive",
		Detail = "This gyro is not linked to a turret drive.",
		Help   = "Link the gyro to a turret drive, dual axis gyros can take one horizontal and one vertical drive.",
	})

	Register("turret_controller_no_turret", {
		Title  = "No Turret",
		Detail = "This controller is not linked to a turret.",
		Help   = "Link the controller to a nearby turret drive in the same contraption.",
	})

	Register("turret_controller_no_crew", {
		Title  = "No Crew",
		Detail = "This remote controller is not linked to a crew member.",
		Help   = "Link the controller to a gunner, commander or pilot with the same parent, placed in front of them where they can see it.",
	})
end

-- Problems that stop an entity from working, shown in red by the entity's own overlay rather than raised through ACF.Legality
do -- MARK: Status errors
	local function RegisterError(Id, Data)
		return ACF.Diagnostics.Register("Error", Id, Data)
	end

	RegisterError("rack_jammed", {
		Title  = "Jammed",
		Detail = "This rack is jammed.",
		Help   = "Repair the rack to full health to clear the jam.",
	})

	RegisterError("actuator_overloaded", {
		Title  = "Overloaded",
		Detail = "Overloaded, can only retract.",
		Help   = "Reduce the load, or use a wider bore or shorter stroke to raise the load limit.",
	})
end
