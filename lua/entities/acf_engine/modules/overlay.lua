local ACF = ACF

local function AddRunState(Entity, State)
	if ACF.IsDestroyed(Entity) then return end -- The overlay already says so above

	if Entity.Firing then
		State:AddSuccess("Running")
	elseif Entity.Cranking then
		State:AddLabel(Entity.StartingLabel)
	elseif Entity.Active then
		State:AddWarning("Stalled")
	else
		State:AddLabel("Off") -- Not a warning, being switched off is normal and warnings are for things to fix
	end
end

function ENT:ACF_UpdateOverlayState(State)
	AddRunState(self, State)

	State:AddKeyValue("Type", self.Name)
	State:AddEnginePower("Power", self.PeakPower)
	State:AddEngineTorque("Torque", self.PeakTorque)
	State:AddKeyValue("Powerband", ("%s - %s RPM"):format(self.PeakMinRPM, self.PeakMaxRPM))
	State:AddKeyValue("Redline", ("%s RPM"):format(self.LimitRPM))

	if self.TypeData.CanStall then State:AddKeyValue("Launch Clutch", self:HasLaunchClutch() and "Installed" or "None") end
end
