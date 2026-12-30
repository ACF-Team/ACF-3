local ACF       = ACF
local Classes   = ACF.Classes

local Gear1SW = 45 -- Matched to a transfer case's torque per kg

local function InitGearbox(Gearbox)
	local Lock = Gearbox.Inputs and Gearbox.Inputs.Lock

	-- A reconfigure doesn't fire the Lock input again, and one coming from another gearbox type starts
	-- unwired at 0
	Gearbox.DiffSlip   = Gearbox:ACF_GetUserVar("DiffSlip")
	Gearbox.DiffLocked = Lock and Lock.Value ~= 0 or false
end

Classes.DefineClass("ACF.Gearboxes.Differential", "ACF.Gearboxes.BaseGearbox", function(CLASS, BASE)
	CLASS.Name			= "Differential"
	-- Simple enough to stay cheap at any size
	CLASS.Cost          = ACF.GearSetCost
	CLASS.CreateMenu	= ACF.DifferentialGearboxMenu
	CLASS.CanLock		= true
	CLASS.GearRatios	= { Min = 1, Max = 7.5 } -- Its final drive stands for a hub reduction
	CLASS.FinalRatios	= { Min = 1, Max = 4 }
	CLASS.Gears = {
		Min	= 0,
		Max	= 1,
	}
	CLASS.OnSpawn = InitGearbox
	CLASS.OnUpdate = InitGearbox
	CLASS.SetupInputs = function(_, List)
		List[#List + 1] = "Lock (Locks both sides together while nonzero, whatever the slip is set to.)"
	end
	CLASS.OnLast = function(Gearbox)
		Gearbox.DiffSlip     = nil
		Gearbox.DiffSlipping = nil
	end

	if SERVER then -- MARK: Drivetrain
		-- Each side's outputs hang off that side's own shaft. Open, a side with nothing engaged spins free and
		-- takes the drive from the other. A clutch between the sides limits their slip in proportion to the
		-- torque passing through, or locks them. With only one side linked it is always locked, or that side would
		-- get no torque. One that can never slip is built as the plain gearbox it then is, which unlike two pairs of
		-- sides can be joined with another.

		local Round = math.Round
		local abs   = math.abs
		local huge  = math.huge
		local Clamp = math.Clamp

		local SIDE_INERTIA = 1e-4 -- kg*m^2. As light as a gearbox's own shaft, so the sides add no flywheel

		local Drivetrain -- ACF.Mobility.Drivetrain, which loads after this file

		local function HasOneSide(Gearbox)
			return (Gearbox:CountOutputs(0) == 0) ~= (Gearbox:CountOutputs(1) == 0)
		end

		-- The Lock input doesn't count, as it may let go. A changed setting or link rebuilds the adapter
		local function NeverSlips(Gearbox, EntTbl)
			return (EntTbl.DiffSlip or 0) <= 0 or HasOneSide(Gearbox)
		end

		function CLASS:OnBuilt(Adapter, System)
			Drivetrain = ACF.Mobility.Drivetrain

			if NeverSlips(Adapter.Entity, Adapter.EntTbl) then
				Adapter.Class = BASE

				return
			end

			local Input = Adapter.Input
			local Left  = System:AddBody(Drivetrain.Body.New(SIDE_INERTIA))
			local Right = System:AddBody(Drivetrain.Body.New(SIDE_INERTIA))
			local Omega = Input.Omega * Adapter.EntTbl.GearRatio

			Left.Omega  = Omega
			Right.Omega = Omega

			Adapter.Left    = Left
			Adapter.Right   = Right
			Adapter.Carrier = System:AddClutch(Drivetrain.Differential.New(Input, Left, Right, 0, 0))
			Adapter.Locker  = System:AddClutch(Drivetrain.Clutch.New(Left, Right, 1, 1, 0))
		end

		function CLASS:GetSideBody(Adapter, Side)
			return Side == 0 and Adapter.Left or Adapter.Right
		end

		--- Its side shafts already turn at output speed, so a link's ratio is only its sign. Its capacity is
		--- the rating as torque on the output side.
		function CLASS:SetLink(Adapter, Record, Operational, Rating, Efficiency)
			local EntTbl     = Adapter.EntTbl
			local Clutch     = Record.Clutch
			local Engagement = Record.Link.Side == 0 and EntTbl.LClutch or EntTbl.RClutch
			local Ratio      = abs(EntTbl.GearRatio)

			Clutch.Ratio      = Record.Sign
			Clutch.Efficiency = Efficiency
			Clutch.Capacity   = Operational and Ratio > Drivetrain.MinRatio and Engagement * Rating / Ratio or 0
		end

		local function IsLocked(EntTbl)
			local Slip = EntTbl.DiffSlip -- nil between its teardown and its next setup

			return not Slip or Slip <= 0 or EntTbl.DiffLocked
		end

		--- Open, each side gets half, however much it drives. Limited slip evens that out as far as its bias goes.
		function CLASS:GetOutputShare(Gearbox, Side)
			local Even = BASE.GetOutputShare(self, Gearbox, Side)

			if IsLocked(Gearbox:GetTable()) or HasOneSide(Gearbox) then return Even end

			local Count = Gearbox:CountOutputs(Side)
			local Least = Gearbox.DiffSlip * 0.5 -- Share of a side

			return Clamp(Even * Count, Least, 1 - Least) / Count
		end

		function CLASS:PreStep(Adapter, Changed, DeltaTime)
			local EntTbl  = Adapter.EntTbl
			local Carrier = Adapter.Carrier

			if Changed then
				Carrier.Ratio    = EntTbl.GearRatio
				Carrier.Capacity = Adapter.Operational and huge or 0 -- The rating already holds back what feeds it
			end

			if IsLocked(EntTbl) then
				Adapter.Locker.Capacity = huge
			else
				-- Torque sensing, like a real limited slip. It may move (1 - Slip) of each side's half of what
				-- the carrier passed last tick, which is a torque bias of (2 - Slip) / Slip at any torque.
				Adapter.Locker.Capacity = (1 - EntTbl.DiffSlip) * 0.5 * abs(Carrier.Impulse) / DeltaTime
			end
		end

		--- Its sides count too, as a wheel linked to another gearbox as well may reach them.
		function CLASS:IsReached(Adapter, Reached)
			return Reached[Adapter.Input] or Reached[Adapter.Left] or Reached[Adapter.Right] or false
		end

		function CLASS:GetDraw(Adapter)
			return Adapter.Carrier:GetDraw()
		end

		function CLASS:PostStep(Adapter)
			local Locker = Adapter.Locker

			Adapter.EntTbl.DiffSlipping = Locker:IsActive() and Locker.Saturated
		end

		local function DiffText(Gearbox)
			local Slip = Gearbox.DiffSlip

			if Gearbox.DiffLocked then return "Locked by input" end
			if Slip <= 0 then return "Locked (0% slip)" end
			if HasOneSide(Gearbox) then return "Locked (only one side linked)" end
			if Slip >= 1 then return "Open" end

			local Bias = (2 - Slip) / Slip -- Most torque one side may get over the other

			return ("%s%% slip, bias up to %s:1, %s"):format(Round(Slip * 100), Round(Bias, 1),
				Gearbox.DiffSlipping and "slipping" or "holding")
		end

		function CLASS:WriteStateOverlay(Gearbox, State)
			if not Gearbox.DiffSlip then return end -- Torn down, as its removal unlinks it after OnLast

			State:AddKeyValue("Differential", DiffText(Gearbox))
		end
	end
end)

do -- Scalable Gearboxes
	Classes.DefineClass("ACF.Gearboxes.1Gear-L", "ACF.Gearboxes.Differential", function(CLASS)
		CLASS.Name			= "Differential, Inline"
		CLASS.ModelName		= "Inline"
		CLASS.Description	= "#acf.descs.gearboxes.1gear_l"
		CLASS.ID			= "1Gear-L"
		CLASS.Model			= "models/engines/linear_s.mdl"
		CLASS.Mass			= Gear1SW
		CLASS.Switch		= 0.3
		CLASS.MaxTorque		= 6000
		CLASS.CanDualClutch	= true
		CLASS.Preview = {
			FOV = 125,
		}
	end)

	Classes.DefineClass("ACF.Gearboxes.1Gear-T", "ACF.Gearboxes.Differential", function(CLASS)
		CLASS.Name			= "Differential, Transaxial"
		CLASS.ModelName		= "Transaxial"
		CLASS.Description	= "#acf.descs.gearboxes.1gear_t"
		CLASS.ID			= "1Gear-T"
		CLASS.Model			= "models/engines/transaxial_s.mdl"
		CLASS.Mass			= Gear1SW
		CLASS.Switch		= 0.3
		CLASS.MaxTorque		= 6000
		CLASS.CanDualClutch	= true
		CLASS.Preview = {
			FOV = 85,
		}
	end)
end

ACF.SetCustomAttachments("models/engines/transaxial_s.mdl", {
	{ Name = "driveshaftR", Pos = Vector(0, 8, 3.2), Ang = Angle(0, 90, 90) },
	{ Name = "driveshaftL", Pos = Vector(0, -8, 3.2), Ang = Angle(0, -90, 90) },
	{ Name = "input", Pos = Vector(8, 0, 3.2), Ang = Angle(0, 0, 90) },
})
ACF.SetCustomAttachments("models/engines/linear_s.mdl", {
	{ Name = "driveshaftR", Pos = Vector(0, 8, 3.2), Ang = Angle(0, 90, 90) },
	{ Name = "driveshaftL", Pos = Vector(0, -9.6, 3.2), Ang = Angle(0, -90, 90) },
	{ Name = "input", Pos = Vector(0, 1.6, 11.6), Ang = Angle(0, -90, 90) },
})

local Transaxial = {
	{ Model = "models/engines/transaxial_s.mdl", Scale = 1 },
}

local Linears = {
	{ Model = "models/engines/linear_s.mdl", Scale = 1 },
}

for _, Data in ipairs(Transaxial) do
	local Scale = Data.Scale

	ACF.AddHitboxes(Data.Model, {
		Axle = {
			Pos       = Vector(0, 0, 3.25) * Scale,
			Scale     = Vector(6.5, 16, 6.5) * Scale,
			Sensitive = true
		},
		In = {
			Pos   = Vector(5.5, 0, 3.25) * Scale,
			Scale = Vector(4.5, 6.5, 6.5) * Scale
		}
	})
end

for _, Data in ipairs(Linears) do
	local Scale = Data.Scale

	ACF.AddHitboxes(Data.Model, {
		Straight = {
			Pos       = Vector(0, -0.5, 3.25) * Scale,
			Scale     = Vector(6.5, 18, 6.5) * Scale,
			Sensitive = true
		},
		In = {
			Pos   = Vector(0, 4.75, 11) * Scale,
			Scale = Vector(6.5, 7.5, 9) * Scale
		}
	})
end