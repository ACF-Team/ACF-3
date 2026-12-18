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
				if Name == "FuelTanks" then continue end -- A shared tank would pull in unrelated engines

				for Entity in pairs(Action(Current)) do
					if not (Checked[Entity] or Queued[Entity]) then
						Queued[Entity] = true
					end
				end
			end
		end
		return Wheels, Engines, Ends, Intermediates
	end

	-- Whether the ratio its reverse engages runs against its gear 1
	local function CanReverse(Gearbox)
		local Forward = Gearbox.Gears[1]
		local Reverse = Gearbox.ClassData:GetReverseRatio(Gearbox)

		return Forward ~= nil and Reverse ~= nil and Forward * Reverse < 0
	end

	-- A gearbox that shifts itself is put in drive or reverse instead of a gear, so its gear 2 is a reverse of
	-- its own, rather than a gear the builder set backwards
	local function IsBuiltInReverse(Gearbox)
		return Gearbox.ClassData.ShiftsItself
	end

	local function HasReverseGear(Gearbox)
		for _, Ratio in ipairs(Gearbox.Gears) do
			if Ratio < 0 then return true end
		end

		return false
	end

	--- Whether every path from an engine to a wheel crosses exactly one reverser, and at least one path exists.
	--- A wheel past no reverser would keep going forward, and two in series cancel out. Engines joined by their
	--- cranks are all among those given, so only what each drives is followed.
	local function OnePerPath(Engines, Reversers)
		local Stack, Seen, Reached = {}, {}, false

		for Engine in pairs(Engines) do
			Stack[#Stack + 1], Seen[Engine] = { Engine, 0 }, { [0] = true }
		end

		while #Stack > 0 do
			local Item           = table.remove(Stack)
			local Current, Count = Item[1], Item[2]

			if Reversers[Current] then Count = Count + 1 end
			if Count > 1 then return false end

			for Wheel in pairs(Current:GetDrivenWheels()) do
				if IsValid(Wheel) then
					if Count ~= 1 then return false end

					Reached = true
				end
			end

			for Next in pairs(Current:GetDrivenGearboxes()) do
				local Counts = Seen[Next] or {}

				if IsValid(Next) and not Counts[Count] then
					Counts[Count], Seen[Next] = true, Counts
					Stack[#Stack + 1] = { Next, Count }
				end
			end
		end

		return Reached
	end

	--- The first reversing gearbox on each path down from the main one. Empty unless every path holds exactly one.
	local function FirstBelow(MainGearbox)
		local Reversers = {}
		local Queue, Seen = { MainGearbox }, { [MainGearbox] = true }

		while #Queue > 0 do
			local Current = table.remove(Queue)

			for Wheel in pairs(Current:GetDrivenWheels()) do
				if IsValid(Wheel) then return {} end
			end

			for Gearbox in pairs(Current:GetDrivenGearboxes()) do
				if IsValid(Gearbox) and not Seen[Gearbox] then
					Seen[Gearbox] = true

					if CanReverse(Gearbox) then Reversers[Gearbox] = true else Queue[#Queue + 1] = Gearbox end
				end
			end
		end

		for Reverser in pairs(Reversers) do
			local Below, Checked = { Reverser }, { [Reverser] = true }

			while #Below > 0 do
				for Gearbox in pairs(table.remove(Below):GetDrivenGearboxes()) do
					if Reversers[Gearbox] then return {} end

					if IsValid(Gearbox) and not Checked[Gearbox] then
						Checked[Gearbox] = true
						Below[#Below + 1] = Gearbox
					end
				end
			end
		end

		return Reversers
	end

	--- Gearboxes other than the main one that shift for reverse. First those with gear 2 set backwards, anywhere,
	--- if every path crosses one: an automatic or CVT left in drive then has its whole range backwards too. Else
	--- the first reversing gearbox below the main one, unless that is an automatic or CVT and the main gearbox,
	--- being neither, has a reverse gear of its own.
	local function DiscoverReversers(MainGearbox, Engines, Ends, Intermediates)
		local SetReversers = {}

		for _, Gearboxes in ipairs({ Ends, Intermediates }) do
			for Gearbox in pairs(Gearboxes) do
				if Gearbox ~= MainGearbox and CanReverse(Gearbox) and not IsBuiltInReverse(Gearbox) then
					SetReversers[Gearbox] = true
				end
			end
		end

		if next(SetReversers) and OnePerPath(Engines, SetReversers) then return SetReversers end

		local Below = FirstBelow(MainGearbox)

		for Gearbox in pairs(Below) do
			if IsBuiltInReverse(Gearbox) and not IsBuiltInReverse(MainGearbox) and HasReverseGear(MainGearbox) then
				return {}
			end
		end

		return Below
	end

	--- Finds the "side" of the gearbox that the wheel is connected to. This corresponds to the wire inputs.
	local function GetLROutput(Gearbox, Wheel)
		local lp = Gearbox:GetAttachment(Gearbox:LookupAttachment("driveshaftL")).Pos
		local rp = Gearbox:GetAttachment(Gearbox:LookupAttachment("driveshaftR")).Pos
		local d1 = Wheel:GetPos():Distance(lp or Vector())
		local d2 = Wheel:GetPos():Distance(rp or Vector())
		if d1 < d2 then return "Left" else return "Right" end
	end

	-- Whether a gearbox drives one of the given wheels, itself or through other gearboxes
	local function DrivesAny(Gearbox, Wheels)
		local Queue, Seen = { Gearbox }, { [Gearbox] = true }

		while #Queue > 0 do
			local Current = table.remove(Queue)

			for Wheel in pairs(Current:GetDrivenWheels()) do
				if IsValid(Wheel) and Wheels[Wheel] then return true end
			end

			for Next in pairs(Current:GetDrivenGearboxes()) do
				if IsValid(Next) and not Seen[Next] then
					Seen[Next] = true
					Queue[#Queue + 1] = Next
				end
			end
		end

		return false
	end

	-- Notes which way a link's side of a double differential drives. False when it drives both ways or neither,
	-- or when the other side already drives that way.
	local function NoteSide(Sides, Link, Left, Right)
		if Left == Right then return false end

		local Way = Left and "Left" or "Right"

		if Sides[Way] and Sides[Way] ~= Link.Side then return false end

		Sides[Way] = Link.Side

		return true
	end

	-- Steer Rate slows a double differential's side 0 when negative and side 1 when positive. A link's side
	-- depends on where its target sits, so the left side is read from the links. Nil unless one side drives only
	-- left wheels and the other only right ones.
	local function GetDoubleDiffSign(Gearbox, LeftWheels, RightWheels)
		local Sides = {}

		for Wheel, Link in pairs(Gearbox:GetDrivenWheels()) do
			if IsValid(Wheel) and istable(Link) and Link.Side
				and not NoteSide(Sides, Link, LeftWheels[Wheel] or false, RightWheels[Wheel] or false) then
				return
			end
		end

		for Target, Link in pairs(Gearbox:GetDrivenGearboxes()) do
			if IsValid(Target) and istable(Link) and Link.Side
				and not NoteSide(Sides, Link, DrivesAny(Target, LeftWheels), DrivesAny(Target, RightWheels)) then
				return
			end
		end

		if Sides.Left == nil or Sides.Left == Sides.Right then return end

		return Sides.Left == 1 and 1 or -1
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

		-- A reconfigure builds a new gear table, which is how RefreshDrivetrain notices a gearbox below the
		-- main one changed
		self.AnalyzedBoxGears = {}
		for Gearbox in pairs(self.GearboxEnds) do self.AnalyzedBoxGears[Gearbox] = Gearbox.Gears end
		for Gearbox in pairs(self.GearboxIntermediates) do self.AnalyzedBoxGears[Gearbox] = Gearbox.Gears end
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
		self.MainReverses = ReverseGears[1] ~= nil

		-- Gear 2 is their reverse whatever its sign, so it may not reverse at all
		if IsBuiltInReverse(MainGearbox) then
			self.ForwardGears, self.ReverseGears = {1}, {2}
			self.MainReverses = CanReverse(MainGearbox)
		end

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
			for Wheel in pairs(Gearbox:GetDrivenWheels()) do
				local Side = LeftWheels[Wheel] and LeftGearboxes or RightWheels[Wheel] and RightGearboxes

				if Side then
					Side[Gearbox] = Side[Gearbox] or {}
					-- A gearbox without dual clutch has no Left or Right inputs
					Side[Gearbox][Gearbox.DualClutch and GetLROutput(Gearbox, Wheel) .. " " or ""] = true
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
		for _, Gearboxes in ipairs({ self.GearboxEnds, self.GearboxIntermediates }) do
			for Gearbox in pairs(Gearboxes) do
				if Gearbox.ClassData.CanSteerSides then
					DoubleDiffs[Gearbox] = GetDoubleDiffSign(Gearbox, LeftWheels, RightWheels)
				end
			end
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

		-- Without another reversing gearbox, the main gearbox reverses on its own reverse gear
		self.Reversers = DiscoverReversers(MainGearbox, self.Engines, self.GearboxEnds, self.GearboxIntermediates)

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

		-- Can't neutral steer if a gearbox is connected to both sides
		self.CanNeutral = true
		for Gearbox in pairs(self.LeftGearboxes) do if self.RightGearboxes[Gearbox] then self.CanNeutral = false break end end
		for Gearbox in pairs(self.RightGearboxes) do if self.LeftGearboxes[Gearbox] then self.CanNeutral = false break end end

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

	local function SameGears(Analyzed)
		for Gearbox, Gears in pairs(Analyzed) do
			if Gearbox.Gears ~= Gears then return false end
		end

		return true
	end

	--- Analyzes the drivetrain again when it changed since the last analysis, such as wheels or steer plates linked later,
	--- a baseplate linked after the gearbox, or any of its gearboxes reconfigured
	function ENT:RefreshDrivetrain()
		local Gearbox = self:ACF_GetUserVar("Gearbox")
		if not (IsValid(Gearbox) and IsValid(self:ACF_GetUserVar("Baseplate"))) then return end

		if self.AnalyzedGearbox == Gearbox and self.AnalyzedBaseplate == self:ACF_GetUserVar("Baseplate") and self.AnalyzedGears == Gearbox.Gears then
			local Wheels, Engines, Ends, Intermediates = DiscoverDriveTrain(Gearbox)

			if SameKeys(Wheels, self.Wheels) and SameKeys(Engines, self.Engines) and SameKeys(Ends, self.GearboxEnds)
				and SameKeys(Intermediates, self.GearboxIntermediates)
				and SameKeys(DiscoverReversers(Gearbox, Engines, Ends, Intermediates), self.Reversers)
				and table.Count(self:ACF_GetUserVar("SteerPlates")) == #self.SteerPlatesSorted
				and SameGears(self.AnalyzedBoxGears) then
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
