function ENT:ACF_UpdateOverlayState(State)
	if self.Active then
		State:AddSuccess("Active")
	else
		State:AddLabel("Off") -- Not a warning, being switched off is normal and warnings are for things to fix
	end

	State:AddKeyValue("Type", self.Name)
	State:AddEnginePower("Power", self.PeakPower)
	State:AddEngineTorque("Torque", self.PeakTorque)

	if (self.AirPower or 1) < 0.995 then State:AddNumber("Power In This Air", math.Round(self.AirPower * 100), "%") end

	State:AddKeyValue("Powerband", ("%s - %s RPM"):format(self.PeakMinRPM, self.PeakMaxRPM))
	State:AddKeyValue("Redline", ("%s RPM"):format(self.LimitRPM))
end
