local ACF         	 = ACF

do -- Overlay Text -------------------------------------
	local Round = math.Round

	-- Torque readings are nominal, the same units as engine torque, since that is what the rating holds back
	local function TorqueText(Torque)
		return ("%s Nm / %s ft-lb"):format(Round(Torque), Round(Torque * ACF.NmToFtLb))
	end

	local function EfficiencyText(Gearbox)
		local Rated   = Round(Gearbox.RatedEfficiency * 100)
		local Current = Round(Gearbox:GetEfficiency() * 100)

		if Current >= Rated then return Rated .. "% of input" end

		return Current .. "% of input, due to damage"
	end

	local function ClutchText(Engagement, Rating, Slipping)
		if Engagement <= 0 then return "Disengaged" end

		return ("%s%% engaged, holds %s Nm, %s"):format(Round(Engagement * 100), Round(Engagement * Rating),
			Slipping and "slipping" or "locked")
	end

	function ENT:ACF_UpdateOverlayState(State)
		local Final     = ACF.ConvertGearRatio(self.FinalDrive, self.GearboxRealisticRatio)
		local Rating    = self.MaxTorque
		local Input     = self.TorqueOutput

		local RatioFormat = self.GearboxRealisticRatio and "Driver/Driven (Realistic)" or "Driven/Driver (Legacy)"
		State:AddNumber("Scale", self.ScaleMult)
		State:AddNumber("Current Gear", self.Gear)
		State:AddDivider()
		if self.ClassData.WriteGearOverlay then
			self.ClassData.WriteGearOverlay(self, State)
		else
			local Gears = self.Gears

			for I = 1, self.MaxGear do
				local Ratio = ACF.ConvertGearRatio(Gears[I], self.GearboxRealisticRatio)
				State:AddGearRatio("Gear " .. I, Ratio, "", not self.GearboxRealisticRatio)
			end
		end
		State:AddDivider()
		State:AddNumber("Final Drive", Final)
		State:AddKeyValue("Ratio", RatioFormat)
		State:AddDivider()
		State:AddKeyValue("Torque Rating", TorqueText(Rating))
		State:AddKeyValue("Efficiency", EfficiencyText(self))
		local Share  = Round(Input / Rating * 100)
		local Capped = self.InputCapped and ", slipping at rating" or ""

		State:AddKeyValue("Input Torque", ("%s Nm, %s%% of rating%s"):format(Round(Input), Share, Capped))

		if self.DualClutch then
			State:AddKeyValue("Left Clutch", ClutchText(self.LClutch, Rating, self.LeftSlipping))
			State:AddKeyValue("Right Clutch", ClutchText(self.RClutch, Rating, self.RightSlipping))
		else
			State:AddKeyValue("Clutch",
				ClutchText(self.LClutch, Rating, self.LeftSlipping or self.RightSlipping))
		end

		self.ClassData:WriteStateOverlay(self, State)

		local Estimate = self.WheelEstimate

		if Estimate then
			State:AddDivider()
			State:AddKeyValue("Engine to Wheels", Estimate.Reduction == Estimate.TopReduction
				and Estimate.Reduction .. ":1"
				or ("%s:1 in the lowest gear, %s:1 in top gear"):format(Estimate.Reduction, Estimate.TopReduction))
			State:AddKeyValue("Wheel Torque", TorqueText(Estimate.WheelTorque))
			State:AddKeyValue("Speed at Redline", Estimate.RedlineSpeed .. " km/h in top gear")
		end
	end
end ----------------------------------------------------
