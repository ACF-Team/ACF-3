jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

-- CVT (continuously variable transmission)
local ACF       = ACF
local Classes   = ACF.Classes

-- Weight
local GearCVTSW = 105 -- Below an automatic's torque per kg, as belt CVTs top out near 400 Nm

-- Torque Rating
local GearCVTST = 700

local function InitGearbox(Gearbox)
	Gearbox.CVT      = true
	Gearbox.CVTRatio = 0

	WireLib.TriggerOutput(Gearbox, "Min Target RPM", Gearbox.MinRPM)
	WireLib.TriggerOutput(Gearbox, "Max Target RPM", Gearbox.MaxRPM)
end

Classes.DefineClass("ACF.Gearboxes.CVT", "ACF.Gearboxes.BaseGearbox", function(CLASS, BASE)
	CLASS.Name		= "CVT"
	-- Linear in rating, as it gives any engine speed at any road speed and big ones are rare
	CLASS.Cost		= { Base = 2, PerGear = 0, PerKNm = 1.5, Exponent = 1 }
	CLASS.ShiftsItself = true -- Its ratio follows its speed
	CLASS.Efficiency = 0.87 -- The belt and its clamping pump cost more than an automatic's locked-up gearsets
	CLASS.LowestRatio = 0.05 -- Lowest gear it picks for itself; a wired ratio goes down to ACF.MinCVTRatioLegacy
	CLASS.CreateMenu	= ACF.CVTGearboxMenu
	CLASS.Gears = {
		Min		= 0,
		Max		= 2,
	}
	CLASS.OnSpawn = InitGearbox
	CLASS.OnUpdate = InitGearbox
	CLASS.VerifyData = function(Data)
		local Min, Max = Data.MinRPM, Data.MaxRPM

		Data.Gears[1] = 0.01

		if not Min then
			Min = ACF.CheckNumber(Data.Gear3, 3000)

			Data.Gear3 = nil
		end

		if not Max then
			Max = ACF.CheckNumber(Data.Gear4, 5000)

			Data.Gear4 = nil
		end

		Data.MinRPM = math.Clamp(Min, 1, 9900)
		Data.MaxRPM = math.Clamp(Max, Data.MinRPM + 100, 10000)
	end
	CLASS.SetupInputs = function(_, List)
		List[#List + 1] = "CVT Ratio (Manually sets the gear ratio on the gearbox.)"
	end
	CLASS.SetupOutputs = function(_, List)
		local Count = #List

		List[Count + 1] = "Min Target RPM (Sets the lower targeted RPM for the CVT to maintain.)"
		List[Count + 2] = "Max Target RPM (Sets the upper targeted RPM for the CVT to maintain.)"
	end
	CLASS.OnLast = function(Gearbox)
		Gearbox.CVT      = nil
		Gearbox.CVTRatio = nil
	end
	CLASS.WriteGearOverlay = function(Gearbox, State)
		local Text    = "%s - %s RPM"
		local Gears   = Gearbox.Gears
		local Reverse = ACF.ConvertGearRatio(Gears[2], Gearbox.GearboxRealisticRatio)
		local Min     = math.Round(Gearbox.MinRPM)
		local Max     = math.Round(Gearbox.MaxRPM)

		State:AddGearRatio("Reverse Gear", Reverse, "", not Gearbox.GearboxRealisticRatio, true)
		State:AddKeyValue("Target", Text:format(Min, Max))
	end

	if SERVER then -- MARK: Drivetrain
		local Clamp = math.Clamp
		local abs   = math.abs
		local sqrt  = math.sqrt

		local RPM_TO_RADS = ACF.RPMToRadS

		CLASS.LaunchClutch = true -- As on a scooter's, so it pulls away and stops without stalling

		function CLASS:OnBuilt(Adapter)
			Adapter.HeldOutput = false -- Output rpm its engaged outputs last set
		end

		--- Its ratio follows the speed its engaged outputs turn it at. With none engaged it keeps the output
		--- speed they last set, as a free engine revving up would otherwise shift it tall and leave it there
		--- when they engage again.
		function CLASS:UpdateGearing(Adapter, Entity, EntTbl)
			local Gears     = EntTbl.Gears
			local LockedRPM = Adapter:GetLockedRPM()

			if LockedRPM then
				Adapter.HeldOutput = LockedRPM * Gears[1]
			elseif Adapter.HeldOutput and Gears[1] > 0 then
				LockedRPM = Adapter.HeldOutput / Gears[1]
			end

			EntTbl.UpdateShift(Entity, EntTbl)

			if EntTbl.Gear ~= 1 then return end

			if EntTbl.CVTRatio > 0 then
				Gears[1] = EntTbl.CVTRatio
			else
				local MinRPM = EntTbl.MinRPM
				local Range  = EntTbl.MaxRPM - MinRPM

				-- Solves r * (MinRPM + r * Range) = output RPM, so the input runs from MinRPM to MaxRPM as r
				-- rises. Locked, the input only turns as fast as the ratio sets. A motor driving it backwards
				-- shifts it alike.
				local OutputRPM = abs((LockedRPM or Adapter.Input.Omega / RPM_TO_RADS) * Gears[1])

				Gears[1] = Clamp((sqrt(MinRPM * MinRPM + 4 * Range * OutputRPM) - MinRPM) / (2 * Range),
					self.LowestRatio, 1)
			end

			local GearRatio = Gears[1] * EntTbl.FinalDrive

			EntTbl.GearRatio = GearRatio

			if EntTbl.LastRatio ~= GearRatio then Entity:SendRatio() end
		end

		--- Its first gear runs from the lowest it picks for itself, or a wired ratio may set, to the tallest.
		function CLASS:GetGearBounds(EntTbl, Index)
			if Index ~= 1 then return BASE.GetGearBounds(self, EntTbl, Index) end

			return EntTbl.CVTRatio > 0 and ACF.MinCVTRatioLegacy or self.LowestRatio, ACF.MaxCVTRatioLegacy
		end
	end
end)

do -- Scalable Gearboxes
	Classes.DefineClass("ACF.Gearboxes.CVT-L", "ACF.Gearboxes.CVT", function(CLASS)
		CLASS.Name			= "CVT, Inline"
		CLASS.ModelName		= "Inline"
		CLASS.Description	= "An inline gearbox capable of keeping an engine within a specified RPM range by constantly adjusting the gear ratio."
		CLASS.ID			= "CVT-L"
		CLASS.Model			= "models/engines/linear_s.mdl"
		CLASS.Mass			= GearCVTSW
		CLASS.Switch		= 0.15
		CLASS.MaxTorque		= GearCVTST
		CLASS.CanDualClutch	= true
		CLASS.Preview = {
			FOV = 125,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.CVT-T", "ACF.Gearboxes.CVT", function(CLASS)
		CLASS.Name			= "CVT, Transaxial"
		CLASS.ModelName		= "Transaxial"
		CLASS.Description	= "A transaxial gearbox capable of keeping an engine within a specified RPM range by constantly adjusting the gear ratio."
		CLASS.ID			= "CVT-T"
		CLASS.Model			= "models/engines/transaxial_s.mdl"
		CLASS.Mass			= GearCVTSW
		CLASS.Switch		= 0.15
		CLASS.MaxTorque		= GearCVTST
		CLASS.CanDualClutch	= true
		CLASS.Preview = {
			FOV = 85,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.CVT-ST", "ACF.Gearboxes.CVT", function(CLASS)
		CLASS.Name			= "CVT, Straight"
		CLASS.ModelName		= "Straight"
		CLASS.Description	= "A straight-through gearbox capable of keeping an engine within a specified RPM range by constantly adjusting the gear ratio."
		CLASS.ID			= "CVT-ST"
		CLASS.Model			= "models/engines/t5small.mdl"
		CLASS.Mass			= GearCVTSW
		CLASS.Switch		= 0.15
		CLASS.MaxTorque		= GearCVTST
		CLASS.Preview = {
			FOV = 105,
		}
	end)
end

ACF.SetCustomAttachments("models/engines/t5small.mdl", {
	{ Name = "input", Pos = Vector(), Ang = Angle(0, 0, 90) },
	{ Name = "driveshaftR", Pos = Vector(0, 20), Ang = Angle(0, -180, 90) },
	{ Name = "driveshaftL", Pos = Vector(0, 20), Ang = Angle(0, -180, 90) },
})

local Models = {
	{ Model = "models/engines/t5small.mdl", Scale = 1 },
}

for _, Data in ipairs(Models) do
	local Scale = Data.Scale

	ACF.AddHitboxes(Data.Model, {
		Straight = {
			Pos       = Vector(0, 12.5, -0.75) * Scale,
			Scale     = Vector(6.5, 15, 8) * Scale,
			Sensitive = true
		},
		Clutch = {
			Pos   = Vector(0, 2.5, 0) * Scale,
			Scale = Vector(11, 5, 11) * Scale
		}
	})
end