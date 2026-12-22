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

	-- Steer Rate slows a double differential's side 0 when negative and side 1 when positive. A link's side
	-- depends on where its target sits, so the left side is read from the links. Nil unless one side drives only
	-- left wheels and the other only right ones.
	local function GetDoubleDiffSign(Gearbox, LeftWheels)
		local LeftSide
		local Found = {}

		for Wheel, Side in pairs(Layout.GetWheelSides(Gearbox)) do
			local Left = LeftWheels[Wheel] and Side or 1 - Side

			if LeftSide and LeftSide ~= Left then return end

			LeftSide, Found[Side] = Left, true
		end

		if not (Found[0] and Found[1]) then return end

		return LeftSide == 1 and 1 or -1
	end

	-- Neutral steering turns one side backward, so its gearboxes must drive no other and have a reverse gear
	local function CanPivot(Gearboxes, Others)
		for Gearbox in pairs(Gearboxes) do
			if Others[Gearbox] or not Gearbox.ClassData:GetReverseGear(Gearbox) then return false end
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

		-- Each side's end gearboxes, with the outputs that drive that side: a dual clutch gearbox brakes and
		-- declutches each output on its own, any other gearbox as a whole
		local LeftGearboxes, RightGearboxes = {}, {}
		for Gearbox in pairs(self.GearboxEnds) do
			for Wheel, Link in pairs(Gearbox:GetDrivenWheels()) do
				local Side = LeftWheels[Wheel] and LeftGearboxes or RightWheels[Wheel] and RightGearboxes

				if Side then
					Side[Gearbox] = Side[Gearbox] or {}
					-- A gearbox without dual clutch has no Left or Right inputs
					Side[Gearbox][not Gearbox.DualClutch and "" or Link.Side == 0 and "Left " or "Right "] = true
				end
			end

			-- A gearbox without dual clutch that drives both sides can't steer them, so it only takes
			-- whole-gearbox calls such as parking
			if not Gearbox.DualClutch and LeftGearboxes[Gearbox] and RightGearboxes[Gearbox] then
				LeftGearboxes[Gearbox], RightGearboxes[Gearbox] = {}, {}
			end
		end
		self.LeftGearboxes, self.RightGearboxes = LeftGearboxes, RightGearboxes

		-- Those no longer steered would keep the last rate they were given
		for Gearbox in pairs(self.DoubleDiffs) do
			if IsValid(Gearbox) then Gearbox:TriggerInput("Steer Rate", 0) end
		end

		local DoubleDiffs = {}
		for _, Gearbox in ipairs(Train.Gearboxes) do
			if Gearbox.ClassData.CanSteerSides then DoubleDiffs[Gearbox] = GetDoubleDiffSign(Gearbox, LeftWheels) end
		end
		self.DoubleDiffs = DoubleDiffs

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
				Gearbox:TriggerInput("Gear", 1)
			end
		end
		self.DriveGearboxes = DriveGearboxes

		self.CanNeutral = CanPivot(LeftGearboxes, RightGearboxes) and CanPivot(RightGearboxes, LeftGearboxes)

		-- Set default shift RPMs to one of the engine's powerbands
		local Engine = next(self.Engines)
		if IsValid(Engine) then
			if self:GetShiftMinRPM() == 0 then self:SetShiftMinRPM(Engine.PeakMinRPM + 100) end
			if self:GetShiftMaxRPM() == 0 then self:SetShiftMaxRPM(Engine.PeakMaxRPM - 100) end
		end

		self.LastInputs = {}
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
