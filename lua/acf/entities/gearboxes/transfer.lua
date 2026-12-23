local ACF       = ACF
local Classes   = ACF.Classes

local Gear2SW = 45 -- About 130 Nm per kg, near the Fabco TC-170 transfer case's 120
-- In the standalone clutch's housing and slipping like one, so near a clutch's torque per kg
local Gear2StSW = 105

Classes.DefineClass("ACF.Gearboxes.Transfer", "ACF.Gearboxes.BaseGearbox", function(CLASS)
	CLASS.Name			= "Transfer Case"
	CLASS.GroupLabel			= "#acf.names.gearbox_group.transfer"
	-- Simple enough to stay cheap at any size
	CLASS.Cost          = ACF.GearSetCost
	CLASS.CreateMenu	= ACF.ManualGearboxMenu
	CLASS.Gears = {
		Min	= 0,
		Max	= 2,
	}
end)

do -- Scalable gearboxes
	Classes.DefineClass("ACF.Gearboxes.2Gear-L", "ACF.Gearboxes.Transfer", function(CLASS)
		CLASS.Name			= "Transfer Case, Inline"
		CLASS.Label			= "#acf.names.gearbox.2gear_l"
		CLASS.ModelName		= "Inline"
		CLASS.ModelLabel		= "#acf.names.gearbox_shape.inline"
		CLASS.Description	= "#acf.descs.gearboxes.2gear_l"
		CLASS.ID			= "2Gear-L"
		CLASS.Model			= "models/engines/linear_s.mdl"
		CLASS.Mass			= Gear2SW
		CLASS.Switch		= 0.3
		CLASS.MaxTorque		= 6000
		CLASS.DualClutch	= true
		CLASS.Preview = {
			FOV = 125,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.2Gear-T", "ACF.Gearboxes.Transfer", function(CLASS)
		CLASS.Name			= "Transfer Case, Transaxial"
		CLASS.Label			= "#acf.names.gearbox.2gear_t"
		CLASS.ModelName		= "Transaxial"
		CLASS.ModelLabel		= "#acf.names.gearbox_shape.transaxial"
		CLASS.Description	= "#acf.descs.gearboxes.2gear_t"
		CLASS.ID			= "2Gear-T"
		CLASS.Model			= "models/engines/transaxial_s.mdl"
		CLASS.Mass			= Gear2SW
		CLASS.Switch		= 0.3
		CLASS.MaxTorque		= 6000
		CLASS.DualClutch	= true
		CLASS.Preview = {
			FOV = 85,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.2Gear-ST", "ACF.Gearboxes.Transfer", function(CLASS)
		CLASS.Name			= "Transfer Case, Straight"
		CLASS.Label			= "#acf.names.gearbox.2gear_st"
		CLASS.ModelName		= "Straight"
		CLASS.ModelLabel		= "#acf.names.gearbox_shape.straight"
		CLASS.Description	= "#acf.descs.gearboxes.2gear_st"
		CLASS.ID			= "2Gear-ST"
		CLASS.Model			= "models/engines/flywheelclutchs.mdl"
		CLASS.Mass			= Gear2StSW
		CLASS.Switch		= 0.3
		CLASS.MaxTorque		= 6000
		CLASS.Preview = {
			FOV = 115,
		}
	end)
end