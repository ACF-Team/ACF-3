local ACF         	 = ACF
local Mobility    	 = ACF.Mobility
local Sizing      	 = Mobility.Sizing
local Estimates   	 = Mobility.Estimates
local Utilities   	 = ACF.Utilities
local Notify      	 = Utilities.Notify
local ANGLE_MARGIN   = 0.8 -- Share of the driveshaft angle limit past which a link is about to break

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid

do -- Link, sizing and estimate checks ---------------------
	local function CheckRopes(Entity, Target)
		local NiceName = Target == "Wheels" and "Prop" or "Gearbox"
		local Ropes = Entity:ACF_GetUserVar(Target)

		if not next(Ropes) then return end

		local Contraption = Entity:CFW_GetContraption()
		local IsAircraft  = Contraption and Contraption:ACF_IsAircraft()

		local function BreakLink(Ent, Link, Reason, Extra)
			Entity:Unlink(Ent)
			Mobility.BrokenLinks.Add(Entity, Ent, Reason, Link:GetOrigin(), Ent.In and Ent.In.Pos or Vector())
			Notify.EntityWarning(Ent, "Gearbox to " .. NiceName .. " connection broken", Reason .. "." .. (Extra or ""),
				ACF.Diagnostics.Get("link_broken").Ponder)
		end

		for Ent, Link in pairs(Ropes) do
			local OutPos = Entity:LocalToWorld(Link:GetOrigin())
			local InPos = Ent.In and Ent:LocalToWorld(Ent.In.Pos) or Ent:GetPos()

			-- make sure it is not stretched too far
			if OutPos:Distance(InPos) > Link.RopeLen * 1.5 then
				BreakLink(Ent, Link, "Excessive distance")
				continue
			end

			local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

			if Excessive then
				BreakLink(Ent, Link, "Excessive driveshaft angle (" .. math.Round(Angle) .. " of " .. ACF.MaxDriveshaftAngle .. " deg)")
				continue
			end

			if IsAircraft then
				local WheelPhys = Ent:GetPhysicsObject()
				-- We check the physical stress of the BoxPhys.
				-- If the stress is greater than half the mass of the BoxPhys,
				-- we break the link connection and return.
				-- This prevents aircraft baseplates from being used on grounded
				-- vehicles.
				local Stress = math.max(WheelPhys:GetStress())
				if Stress > 15 then
					BreakLink(Ent, Link, "Excess stress on linked props", "\n(aircraft baseplates cannot have wheel-like gearbox connections)")
					continue
				end
			end
		end
	end

	-- Torque and brakes skip wheels that are parented, frozen or carrying the gearbox. Frozen wheels are only flagged
	-- while the vehicle itself moves, since whole vehicles are usually frozen while they are built
	local function CheckWheels(Entity)
		local Unusable

		if next(Entity:ACF_GetUserVar("Wheels")) then
			local Chassis = Entity:GetAncestor()
			local BoxPhys = Chassis:GetPhysicsObject()
			local Moving  = IsPhysObjValid(BoxPhys) and BoxPhys:IsMotionEnabled()

			for Wheel in pairs(Entity:ACF_GetUserVar("Wheels")) do
				local Reason

				if IsValid(Wheel:GetParent()) then
					Reason = "Parented"
				elseif Wheel == Chassis then
					Reason = "Carrying this gearbox"
				elseif Moving then
					local Phys = Wheel:GetPhysicsObject()

					if IsPhysObjValid(Phys) and not Phys:IsMotionEnabled() then Reason = "Frozen" end
				end

				if Reason then
					Unusable = Unusable or {}
					Unusable[#Unusable + 1] = { Wheel = Wheel, Reason = Reason }
				end
			end
		end

		Entity:SetRequirement("gearbox_wheels_free", not Unusable, Unusable and { Wheels = Unusable })
	end

	local function AddBentShaft(Bent, Angle, From, FromPos, To, ToPos)
		Bent[#Bent + 1] = { Angle = math.Round(Angle), From = From, FromPos = FromPos, To = To, ToPos = ToPos }
	end

	-- Covers the engines linked into this gearbox too, since engines only check their links while running
	local function CheckAngles(Entity)
		local Warn = ACF.MaxDriveshaftAngle * ANGLE_MARGIN
		local Bent

		for Engine in pairs(Entity.Engines) do
			if IsEntityValid(Engine) then
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Entity, Entity.In, Engine, Engine.Out)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Engine, Engine.Out.Pos, Entity, Entity.In.Pos)
				end
			end
		end

		for _, Links in ipairs({ Entity:ACF_GetUserVar("GearboxOut"), Entity:ACF_GetUserVar("Wheels") }) do
			for Ent, Link in pairs(Links) do
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Entity, Link:GetOrigin(), Ent, Ent.In and Ent.In.Pos or Vector())
				end
			end
		end

		Entity:SetRequirement("driveshaft_angle", not Bent, Bent and { Links = Bent, Limit = ACF.MaxDriveshaftAngle })
	end

	local OVERSIZED = 1.1 -- A rating this many times the most torque that can reach it is far too big

	-- Run on the gearbox's timer, since changes to the engines and gearboxes feeding it don't notify it
	local function CheckSizing(Entity)
		local Rating = Entity.MaxTorque
		local Most   = Sizing.GetMostInput(Entity)
		local Scale, ScaleRating = Sizing.GetScaleFor(Entity, Most)
		local Under  = Most > Rating
		local Maxed  = Under and ScaleRating < Most
		local Over   = Most > 0 and Rating > Most * OVERSIZED and Scale < Entity.ScaleMult
		local Data   = (Under or Over) and {
			Most    = math.Round(Most),
			Rating  = math.Round(Rating),
			Percent = math.Round(Most / Rating * 100),
			Scale   = Scale,
		}

		if Under then
			local Source, Mult = Sizing.GetMultiplier(Entity)

			Data.Source     = Source
			Data.Multiplier = Mult and math.Round(Mult, 1)
		end

		ACF.Hints.Set(Entity, "gearbox_undersized", Under and not Maxed, Data)
		ACF.Hints.Set(Entity, "gearbox_undersized_max", Maxed, Data)
		ACF.Hints.Set(Entity, "gearbox_oversized", Over, Data)
	end

	-- On the timer for the same reason, and because mass changes don't notify it either
	local function UpdateWheelEstimate(Entity)
		local Estimate = Estimates.ForGearbox(Entity)

		if ACF.SameData(Estimate, Entity.WheelEstimate) then return end

		Entity.WheelEstimate = Estimate

		Entity:UpdateOverlay()
	end

	function ENT:ACF_PostSpawn()
		timer.Create("ACF Gearbox Clock " .. self:EntIndex(), 3, 0, function()
			if IsEntityValid(self) then
				CheckRopes(self, "GearboxOut")
				CheckRopes(self, "Wheels")
				CheckWheels(self)
				CheckAngles(self)
				CheckSizing(self)
				UpdateWheelEstimate(self)
				self:UpdateLinkHints()
			else
				timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
			end
		end)
	end

	local OUTPUT_FIELDS = { "Wheels", "GearboxOut", "Effectors" }

	-- A differential gives both sides the same torque, so a side driving nothing takes all of it unless 0 slip
	-- or the Lock input locks the differential
	local function HasEmptySide(Gearbox)
		if not Gearbox.ClassData:IsOpen(Gearbox) then return false end

		local Left, Right = false, false

		for _, Field in ipairs(OUTPUT_FIELDS) do
			for _, Link in pairs(Gearbox:ACF_GetUserVar(Field)) do
				if Link.Side == 0 then Left = true else Right = true end
			end
		end

		return Left ~= Right
	end

	function ENT:UpdateLinkHints()
		ACF.Hints.Set(self, "gearbox_no_input", not (next(self.Engines) or next(self.GearboxIn)))
		ACF.Hints.Set(self, "gearbox_no_output", not (next(self:ACF_GetUserVar("Wheels"))
			or next(self:ACF_GetUserVar("GearboxOut")) or next(self:ACF_GetUserVar("Effectors"))))
		ACF.Hints.Set(self, "differential_empty_side", HasEmptySide(self))
	end
end ----------------------------------------------------
