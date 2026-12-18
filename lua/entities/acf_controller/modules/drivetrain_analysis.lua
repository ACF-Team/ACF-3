-- What the main gearbox drives, and what the controller may do with each part of it
do
	--- Finds the components of the drive train
	--- Input is the "main" gearbox of the drivetrain
	--- returns multiple arrays, one for Wheels, engines, wheel gearboxes and intermediate gearboxes
	--- This should be enough for general use, obviously it can't cover every edge case.
	local function DiscoverDriveTrain(Target)
		local Queued  = { [Target] = true }
		local Checked = {}
		local Current, Class, Sources

		local Wheels, Engines, Ends, Intermediates = {}, {}, {}, {}

		while next(Queued) do
			Current = next(Queued)
			Class   = Current:GetClass()
			Sources = ACF.GetAllLinkSources(Class)

			Queued[Current] = nil
			Checked[Current] = true

			if Class == "acf_engine" then
				Engines[Current] = true
			elseif Class == "acf_gearbox" then
				if Sources.Wheels and next(Sources.Wheels(Current)) then Ends[Current] = true else Intermediates[Current] = true end
			elseif Class == "prop_physics" then
				Wheels[Current] = true
			end

			for Name, Action in pairs(Sources) do
				if Name == "FuelTanks" then continue end -- Shared tanks would pull in unrelated engines on the same parent

				for Entity in pairs(Action(Current)) do
					if not (Checked[Entity] or Queued[Entity]) then
						Queued[Entity] = true
					end
				end
			end
		end
		return Wheels, Engines, Ends, Intermediates
	end

	--- Finds the "side" of the gearbox that the wheel is connected to. This corresponds to the wire inputs.
	local function GetLROutput(Gearbox, Wheel)
		local lp = Gearbox:GetAttachment(Gearbox:LookupAttachment("driveshaftL")).Pos
		local rp = Gearbox:GetAttachment(Gearbox:LookupAttachment("driveshaftR")).Pos
		local d1 = Wheel:GetPos():Distance(lp or Vector())
		local d2 = Wheel:GetPos():Distance(rp or Vector())
		if d1 < d2 then return "Left" else return "Right" end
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
		self.AnalyzedGearbox, self.AnalyzedBaseplate, self.AnalyzedGears = MainGearbox, baseplate, MainGearbox.Gears

		-- Recalculate the drive train components
		self.Wheels, self.Engines, self.GearboxEnds, self.GearboxIntermediates = DiscoverDriveTrain(MainGearbox)
		self.SteerPlatesSorted = {}

		self.GearboxEndCount = table.Count(self.GearboxEnds)
		-- PrintTable({Wheels = self.Wheels, Engines = self.Engines, GearboxEnds = self.GearboxEnds, GearboxIntermediates = self.GearboxIntermediates})

		-- Process gears
		local ForwardGears = {}
		local ReverseGears = {}
		for Index, Ratio in ipairs(MainGearbox.Gears) do
			if Ratio > 0 then table.insert(ForwardGears, Index) else table.insert(ReverseGears, Index) end
		end
		table.sort(ForwardGears, function(A, B) return MainGearbox.Gears[A] < MainGearbox.Gears[B] end)
		table.sort(ReverseGears, function(A, B) return MainGearbox.Gears[A] > MainGearbox.Gears[B] end)

		self.ForwardGears, self.ReverseGears = ForwardGears, ReverseGears
		if MainGearbox.Automatic then self.ForwardGears = {1} self.ReverseGears = {2} end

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

		-- Determine the Left/Right gearboxes from the Left/Right wheels
		local GetWheels = ACF.GetAllLinkSources("acf_gearbox").Wheels
		local LeftGearboxes, RightGearboxes = {}, {} -- LUTs from gearbox to output direction
		for Gearbox in pairs(self.GearboxEnds) do
			for Wheel in pairs(GetWheels(Gearbox)) do
				if LeftWheels[Wheel] then LeftGearboxes[Gearbox] = GetLROutput(Gearbox, Wheel) end
				if RightWheels[Wheel] then RightGearboxes[Gearbox] = GetLROutput(Gearbox, Wheel) end
			end
		end
		self.LeftGearboxes, self.RightGearboxes = LeftGearboxes, RightGearboxes

		self.GearboxLeft, self.GearboxLeftDir = next(LeftGearboxes)
		self.GearboxRight, self.GearboxRightDir = next(RightGearboxes)

		for v in pairs(self:ACF_GetUserVar("SteerPlates")) do
			local PhysObj = v:GetPhysicsObject()
			if IsValid(PhysObj) then PhysObj:EnableGravity(false) end
			self.SteerPlatesSorted[#self.SteerPlatesSorted + 1] = v
		end

		table.sort(self.SteerPlatesSorted, function(A, B)
			return baseplate:WorldToLocal(A:GetPos()).x > baseplate:WorldToLocal(B:GetPos()).x
		end)

		self.CanSteer = #self.SteerPlatesSorted > 0 -- Steer if there are any steer plates

		-- Can't neutral steer if a gearbox is connected to both sides
		self.HasTransfers = (next(self.LeftGearboxes) or next(self.RightGearboxes)) ~= MainGearbox

		self.CanNeutral = true
		for Gearbox in pairs(self.LeftGearboxes) do if self.RightGearboxes[Gearbox] then self.CanNeutral = false break end end
		for Gearbox in pairs(self.RightGearboxes) do if self.LeftGearboxes[Gearbox] then self.CanNeutral = false break end end

		for Wheel in pairs(self.Wheels) do self.SteerAngles[Wheel] = 0 end

		-- Set default shift RPMs to one of the engine's powerbands
		local Engine = next(self.Engines)
		if IsValid(Engine) then
			if self:GetShiftMinRPM() == 0 then self:SetShiftMinRPM(Engine.PeakMinRPM + 100) end
			if self:GetShiftMaxRPM() == 0 then self:SetShiftMaxRPM(Engine.PeakMaxRPM - 100) end
		end

		self.LastInputs = {}
		self.LastGear = 0
		self.LastTrueGear = 0
	end

	local function SameKeys(A, B)
		for Key in pairs(A) do if not B[Key] then return false end end
		for Key in pairs(B) do if not A[Key] then return false end end

		return true
	end

	--- Analyzes the drivetrain again when it changed since the last analysis, such as wheels or steer plates linked later,
	--- a baseplate linked after the gearbox or a reconfigured main gearbox
	function ENT:RefreshDrivetrain()
		local Gearbox = self:ACF_GetUserVar("Gearbox")
		if not (IsValid(Gearbox) and IsValid(self:ACF_GetUserVar("Baseplate"))) then return end

		if self.AnalyzedGearbox == Gearbox and self.AnalyzedBaseplate == self:ACF_GetUserVar("Baseplate") and self.AnalyzedGears == Gearbox.Gears then
			local Wheels, Engines, Ends, Intermediates = DiscoverDriveTrain(Gearbox)

			if SameKeys(Wheels, self.Wheels) and SameKeys(Engines, self.Engines) and SameKeys(Ends, self.GearboxEnds)
				and SameKeys(Intermediates, self.GearboxIntermediates) and table.Count(self:ACF_GetUserVar("SteerPlates")) == #self.SteerPlatesSorted then
				return
			end
		end

		-- Welds of wheels that leave the drivetrain would never be released otherwise
		for Wheel, Weld in pairs(self.ControllerWelds) do
			if IsValid(Weld) then Weld:Remove() end

			self.ControllerWelds[Wheel] = nil
		end

		self:AnalyzeDrivetrain(Gearbox)
	end
end
