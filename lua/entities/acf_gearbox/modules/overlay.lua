local ACF         	 = ACF

do -- Overlay Text -------------------------------------
	local Round = math.Round

	-- Torque readings are nominal, the same units as engine torque, since that is what the rating holds back
	local function TorqueText(Torque)
		return ("%s Nm / %s ft-lb"):format(Round(Torque), Round(Torque * ACF.NmToFtLb))
	end

	local function IsDamaged(Gearbox)
		return Round(Gearbox:GetEfficiency() * 100) < Round(Gearbox.RatedEfficiency * 100)
	end

	local function EfficiencyText(Gearbox)
		return Round(Gearbox:GetEfficiency() * 100) .. "% of input" .. (IsDamaged(Gearbox) and ", due to damage" or "")
	end

	local function ClutchText(Engagement, Rating, Slipping)
		if Engagement <= 0 then return "Disengaged" end

		return ("%s%% engaged, holds %s Nm, %s"):format(Round(Engagement * 100), Round(Engagement * Rating),
			Slipping and "slipping" or "locked")
	end

	local function EachText(Torque, Count)
		return TorqueText(Torque) .. (Count > 1 and " each" or "")
	end

	-- By side only where a differential gives the wheels different shares
	local function WriteWheelTorque(State, Estimate)
		local Left, Right             = Estimate.LeftWheels, Estimate.RightWheels
		local LeftTorque, RightTorque = Estimate.LeftTorque, Estimate.RightTorque

		if Left > 0 and Right > 0 and LeftTorque ~= RightTorque then
			State:AddKeyValue("Left Wheel Torque", EachText(LeftTorque, Left))
			State:AddKeyValue("Right Wheel Torque", EachText(RightTorque, Right))
		else
			State:AddKeyValue("Wheel Torque", EachText(Left > 0 and LeftTorque or RightTorque, Left + Right))
		end
	end

	function ENT:ACF_UpdateOverlayState(State)
		local Rating    = self.MaxTorque
		local Input     = self.TorqueOutput

		State:AddNumber("Scale", self.ScaleMult)
		State:AddNumber("Current Gear", self.Gear)
		State:AddDivider()
		if self.ClassData.WriteGearOverlay then
			self.ClassData.WriteGearOverlay(self, State)
		else
			local Gears = self.Gears

			for I = 1, self.MaxGear do
				State:AddGearRatio("Gear " .. I, Gears[I])
			end
		end
		State:AddDivider()
		State:AddRatio("Final Drive", self.FinalDrive)
		State:AddRatioFormat("Ratio")
		State:SetDetails(true)

		if self.GearboxRealisticRatio then State:AddKeyValue("Wire Ratios", "Driver/Driven (Realistic)") end

		State:AddDivider()
		State:AddKeyValue("Torque Rating", TorqueText(Rating))
		State:SetDetails(not IsDamaged(self))
		State:AddKeyValue("Efficiency", EfficiencyText(self))
		local Share  = Round(Input / Rating * 100)
		local Capped = self.InputCapped and ", slipping at rating" or ""

		State:SetDetails(not self.InputCapped)
		State:AddKeyValue("Input Torque", ("%s Nm, %s%% of rating%s"):format(Round(Input), Share, Capped))

		local Slipping = self.LeftSlipping or self.RightSlipping or false

		State:SetDetails(not Slipping)

		if self.DualClutch then
			State:AddKeyValue("Left Clutch", ClutchText(self.LClutch, Rating, self.LeftSlipping))
			State:AddKeyValue("Right Clutch", ClutchText(self.RClutch, Rating, self.RightSlipping))
		else
			State:AddKeyValue("Clutch", ClutchText(self.LClutch, Rating, Slipping))
		end

		State:SetDetails(false)
		self.ClassData:WriteStateOverlay(self, State)

		local Estimate = self.WheelEstimate

		if Estimate then
			State:AddDivider()
			State:SetDetails(true)
			State:AddRatioRange("Engine to Wheels", Estimate.LowRatio, Estimate.TopRatio)
			State:SetDetails(false)
			WriteWheelTorque(State, Estimate)
			State:AddKeyValue("Speed at Redline", Estimate.RedlineSpeed .. " km/h in top gear")
		end
	end
end ----------------------------------------------------
