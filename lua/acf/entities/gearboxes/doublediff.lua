jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF       = ACF
local Classes   = ACF.Classes

-- Weight
local GearDDSW = 45

-- Torque Rating
local GearDDST = 4500

local function InitGearbox(Gearbox)
	Gearbox.DoubleDiff = true
	Gearbox.SteerRate  = 0

	Gearbox:SetBodygroup(1, 1)
end

Classes.DefineClass("ACF.Gearboxes.DoubleDiff", "ACF.Gearboxes.BaseGearbox", function(CLASS)
	CLASS.Name			= "Double Differential"
	-- Regenerative steering is as involved as an automatic's shifting
	CLASS.Cost			= { Base = 1, PerGear = 0, PerKNm = 0.3, Exponent = 0.5 }
	CLASS.CreateMenu	= ACF.ManualGearboxMenu
	CLASS.CanSteerSides	= true
	CLASS.Gears = {
		Min	= 0,
		Max	= 1,
	}
	CLASS.OnSpawn = InitGearbox
	CLASS.OnUpdate = InitGearbox
	CLASS.SetupInputs = function(_, List)
		List[#List + 1] = "Steer Rate (From -1 to 1, defines the rate of steering.\nSetting it outside the +-0.5 bounds will produce pivot steering.)"
	end
	CLASS.OnLast = function(Gearbox)
		Gearbox.DoubleDiff = nil
		Gearbox.SteerRate  = nil

		Gearbox:SetBodygroup(1, 0)
	end

	if SERVER then -- MARK: Drivetrain
		local max = math.max
		local min = math.min

		--- It steers by slowing one side, then reversing it.
		--- @param EntTbl table
		--- @param Side number # 0 left, 1 right
		function CLASS:GetSideRatio(EntTbl, Side)
			local GearRatio = EntTbl.GearRatio
			local Rate      = EntTbl.SteerRate * 2

			if Rate == 0 then return GearRatio end
			if Side == 0 then return GearRatio * (min(0, Rate) + 1) end

			return GearRatio * (1 - max(0, Rate))
		end
	end
end)

do -- Scalable Gearboxes
	Classes.DefineClass("ACF.Gearboxes.DoubleDiff-L", "ACF.Gearboxes.DoubleDiff", function(CLASS)
		CLASS.Name			= "Double Differential, Inline"
		CLASS.ModelName		= "Inline"
		CLASS.Description	= "An inline light duty regenerative steering transmission."
		CLASS.ID			= "DoubleDiff-L"
		CLASS.Model			= "models/engines/linear_s.mdl"
		CLASS.Mass			= GearDDSW
		CLASS.Switch		= 0.2
		CLASS.MaxTorque		= GearDDST
		CLASS.DualClutch	= true
		CLASS.Preview = {
			FOV = 125,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.DoubleDiff-T", "ACF.Gearboxes.DoubleDiff", function(CLASS)
		CLASS.Name			= "Double Differential, Transaxial"
		CLASS.ModelName		= "Transaxial"
		CLASS.Description	= "A light duty regenerative steering transmission."
		CLASS.ID			= "DoubleDiff-T"
		CLASS.Model			= "models/engines/transaxial_s.mdl"
		CLASS.Mass			= GearDDSW
		CLASS.Switch		= 0.2
		CLASS.MaxTorque		= GearDDST
		CLASS.DualClutch	= true
		CLASS.Preview = {
			FOV = 85,
		}
	end)
end