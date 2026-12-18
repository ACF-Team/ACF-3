local ACF         	 = ACF

do -- Overlay Text -------------------------------------
	function ENT:ACF_UpdateOverlayState(State)
		local Final     = ACF.ConvertGearRatio(self.FinalDrive, self.GearboxRealisticRatio)
		local Torque    = math.Round(self.MaxTorque * ACF.TorqueMult * ACF.NmToFtLb)
		local Output    = math.Round(self.TorqueOutput * ACF.TorqueMult * ACF.NmToFtLb)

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
		State:AddKeyValue("Torque Rating", ("%s Nm / %s ft-lb"):format(math.Round(self.MaxTorque * ACF.TorqueMult), Torque))
		State:AddKeyValue("Torque Output", ("%s Nm / %s ft-lb"):format(math.floor(self.TorqueOutput * ACF.TorqueMult), Output))
	end
end ----------------------------------------------------
