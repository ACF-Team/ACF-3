do
	local GearboxEndMap = {
		[1] = "One Final, Dual Clutch",
		[2] = "Two Final, Dual Clutch"
	}

	local function ReverseText(Controller)
		local Reversers = Controller.Reversers

		if Reversers[Controller.AnalyzedGearbox] then return "Main gearbox's reverse gear" end

		local Count, Text = 0, "None"

		for Gearbox, Gear in pairs(Reversers) do
			if IsValid(Gearbox) then Count, Text = Count + 1, Gearbox.Name .. ", gear " .. Gear end
		end

		return Count > 1 and Count .. " gearboxes" or Text
	end

	function ENT:ACF_UpdateOverlayState(State)
		State:AddKeyValue("Predicted Drivetrain", GearboxEndMap[self.GearboxEndCount] or "All Wheel Drive")

		if IsValid(self.AnalyzedGearbox) then State:AddKeyValue("Reverse", ReverseText(self)) end
	end

	function ENT:UpdateParentHint()
		local Contraption = self:CFW_GetContraption()

		ACF.Hints.Set(self, "controller_parent", Contraption == nil or Contraption.ACF_Baseplate ~= self:ACF_GetUserVar("Baseplate"))
	end
end