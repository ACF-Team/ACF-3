-- What the main gearbox drives, and what the controller may do with each part of it
do
	local Layout = ACF.Mobility.Drivetrain.Layout

	-- Those driving a wheel themselves, and the rest
	local function SplitGearboxes(Gearboxes)
		local Ends, Intermediates = {}, {}

		for _, Gearbox in ipairs(Gearboxes) do
			local Set = next(Gearbox:GetDrivenWheels()) and Ends or Intermediates

			Set[Gearbox] = true
		end

		return Ends, Intermediates
	end

	-- The side of a double differential that drives left wheels, 0 or 1. It depends on where its targets sit, so it
	-- is read from the links. Nil unless one side drives only left wheels and the other only right ones.
	local function GetLeftSide(Gearbox, LeftWheels)
		local LeftSide
		local Found = {}

		for Wheel, Side in pairs(Layout.GetWheelSides(Gearbox)) do
			local Left = LeftWheels[Wheel] and Side or 1 - Side

			if LeftSide and LeftSide ~= Left then return end

			LeftSide, Found[Side] = Left, true
		end

		return Found[0] and Found[1] and LeftSide or nil
	end

	-- A gearbox's outputs that drive left wheels, right wheels and either
	local function GetOutputs(Gearbox, LeftWheels)
		local Outputs = { None = {}, Left = {}, Right = {}, Both = {} }

		for Wheel, Link in pairs(Gearbox:GetDrivenWheels()) do
			if IsValid(Wheel) then
				Outputs[LeftWheels[Wheel] and "Left" or "Right"][Link.Side] = true
				Outputs.Both[Link.Side] = true
			end
		end

		Outputs.DrivesLeft, Outputs.DrivesRight = next(Outputs.Left) ~= nil, next(Outputs.Right) ~= nil

		-- Without dual clutch it can't slow one side alone, and stays engaged as the vehicle brakes
		if not Gearbox.DualClutch and Outputs.DrivesLeft and Outputs.DrivesRight then
			Outputs.Left, Outputs.Right, Outputs.Both = {}, {}, {}
		end

		return Outputs
	end

	-- Neutral steering turns one side backward, so no gearbox may drive both and each needs a reverse gear
	local function CanPivot(Ends, Outputs)
		for Gearbox in pairs(Ends) do
			local Own = Outputs[Gearbox]

			if Own.DrivesLeft and Own.DrivesRight or not Gearbox.ClassData:GetReverseGear(Gearbox) then return false end
		end

		return true
	end

	--- Intentionally Supported drivetrains:
	--- Single Transaxial gearbox with dual clutch -> basic ww2 style
	--- Single Transaxial gearbox with transfers -> basic neutral steer style
	--- Main gearbox with transfers to wheels -> basic wheeled
	function ENT:AnalyzeDrivetrain(MainGearbox)
		-- Need a list of all linked wheels
		if not IsValid(MainGearbox) then return end

		local baseplate = self:ACF_GetUserVar("Baseplate")
		if not baseplate then return end

		-- What this analysis was made from, so RefreshDrivetrain can tell when it goes stale
		local Train = Layout.New(MainGearbox)

		self.AnalyzedGearbox, self.AnalyzedBaseplate, self.AnalyzedParts = MainGearbox, baseplate, Train:GetParts()

		-- Recalculate the drive train components
		self.Wheels  = Train.Wheels
		self.Engines = {}
		for _, Engine in ipairs(Train.Engines) do self.Engines[Engine] = true end
		self.GearboxEnds, self.GearboxIntermediates = SplitGearboxes(Train.Gearboxes)
		self.SteerPlatesSorted = {}

		self.GearboxEndCount = table.Count(self.GearboxEnds)

		-- Process gears
		local ForwardGears = {}
		local ReverseGears = {}
		for Index, Ratio in ipairs(MainGearbox.Gears) do
			if Ratio > 0 then table.insert(ForwardGears, Index) elseif Ratio < 0 then table.insert(ReverseGears, Index) end -- A 0 gear drives neither way
		end
		table.sort(ForwardGears, function(A, B) return MainGearbox.Gears[A] < MainGearbox.Gears[B] end)
		table.sort(ReverseGears, function(A, B) return MainGearbox.Gears[A] > MainGearbox.Gears[B] end)

		self.ForwardGears, self.ReverseGears = ForwardGears, ReverseGears

		-- They are put in drive or reverse instead of a gear
		if MainGearbox.ClassData.ShiftsItself then self.ForwardGears, self.ReverseGears = {1}, {2} end

		-- Determine the Left/Right wheels assuming the vehicle is built north
		local LeftWheels, RightWheels = {}, {}
		local avg, count = 0, 0
		for Wheel in pairs(self.Wheels) do
			avg, count = avg + baseplate:WorldToLocal(Wheel:GetPos()).y, count + 1
		end
		avg = avg / count

		for Wheel in pairs(self.Wheels) do
			if baseplate:WorldToLocal(Wheel:GetPos()).y > avg then LeftWheels[Wheel] = true else RightWheels[Wheel] = true end
		end
		self.LeftWheels, self.RightWheels = LeftWheels, RightWheels

		local Outputs, DoubleDiffs = {}, {}
		for _, Gearbox in ipairs(Train.Gearboxes) do
			local LeftSide = Gearbox.ClassData.CanSteerSides and GetLeftSide(Gearbox, LeftWheels)

			if LeftSide or self.GearboxEnds[Gearbox] then Outputs[Gearbox] = GetOutputs(Gearbox, LeftWheels) end

			if LeftSide then
				DoubleDiffs[Gearbox] = true
				Outputs[Gearbox].Left, Outputs[Gearbox].Right = { [LeftSide] = true }, { [1 - LeftSide] = true }
			end
		end

		-- Those no longer steered would keep what they were last told
		for Gearbox, Old in pairs(self.DriveOutputs) do
			if IsValid(Gearbox) and not Outputs[Gearbox] then Gearbox:Steer(Old.None, 0) end
		end
		self.DriveOutputs, self.DoubleDiffs = Outputs, DoubleDiffs

		for v in pairs(self:ACF_GetUserVar("SteerPlates")) do
			local PhysObj = v:GetPhysicsObject()
			if IsValid(PhysObj) then PhysObj:EnableGravity(false) end
			self.SteerPlatesSorted[#self.SteerPlatesSorted + 1] = v
		end

		table.sort(self.SteerPlatesSorted, function(A, B)
			return baseplate:WorldToLocal(A:GetPos()).x > baseplate:WorldToLocal(B:GetPos()).x
		end)

		self.CanSteer = #self.SteerPlatesSorted > 0 -- Steer if there are any steer plates

		self.Reversers = Train:GetReversers(MainGearbox)

		-- The main gearbox is left to the shifter, which a neutral or reverse here would fight
		local DriveGearboxes = {}
		for Gearbox in pairs(self.GearboxEnds) do DriveGearboxes[Gearbox] = true end
		for Gearbox in pairs(self.Reversers) do DriveGearboxes[Gearbox] = true end
		DriveGearboxes[MainGearbox] = nil

		-- Those still in the drivetrain but no longer shifted would keep the neutral or reverse they were
		-- last given
		for Gearbox in pairs(self.DriveGearboxes) do
			local Kept = self.GearboxEnds[Gearbox] or self.GearboxIntermediates[Gearbox]

			if Kept and IsValid(Gearbox) and not DriveGearboxes[Gearbox] then
				Gearbox:SetDirection(1)
			end
		end
		self.DriveGearboxes = DriveGearboxes

		self.CanNeutral = CanPivot(self.GearboxEnds, Outputs)

		-- Set default shift RPMs to one of the engine's powerbands
		local Engine = next(self.Engines)
		if IsValid(Engine) then
			if self:GetShiftMinRPM() == 0 then self:SetShiftMinRPM(Engine.PeakMinRPM + 100) end
			if self:GetShiftMaxRPM() == 0 then self:SetShiftMaxRPM(Engine.PeakMaxRPM - 100) end
		end

		for _, Gearbox in ipairs(Train.Gearboxes) do Gearbox:ForgetCommands() end

		self.LastThrottle = nil
		self.LastGear = 0
		self.LastTrueGear = 0
		self.BrakeScale = nil -- Worked out again from the wheels now found
	end

	local function SameKeys(A, B)
		for Key in pairs(A) do if not B[Key] then return false end end
		for Key in pairs(B) do if not A[Key] then return false end end

		return true
	end

	--- Analyzes the drivetrain again when it changed since the last analysis, such as wheels or steer plates linked later,
	--- a baseplate linked after the gearbox, or any of its gearboxes reconfigured
	function ENT:RefreshDrivetrain()
		local Gearbox = self:ACF_GetUserVar("Gearbox")
		if not (IsValid(Gearbox) and IsValid(self:ACF_GetUserVar("Baseplate"))) then return end

		if self.AnalyzedGearbox == Gearbox and self.AnalyzedBaseplate == self:ACF_GetUserVar("Baseplate")
			and table.Count(self:ACF_GetUserVar("SteerPlates")) == #self.SteerPlatesSorted
			and SameKeys(Layout.New(Gearbox):GetParts(), self.AnalyzedParts) then
			return
		end

		-- Welds of wheels that leave the drivetrain would never be released otherwise
		for Wheel, Weld in pairs(self.ControllerWelds) do
			if IsValid(Weld) then Weld:Remove() end

			self.ControllerWelds[Wheel] = nil
		end

		self:AnalyzeDrivetrain(Gearbox)
	end
end
