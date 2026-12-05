do
	local GearboxEndMap = {
		[1] = "One Final, Dual Clutch",
		[2] = "Two Final, Dual Clutch"
	}

	local function ReverseText(Controller)
		local Count, Name = 0, nil

		for Gearbox in pairs(Controller.Reversers) do
			if IsValid(Gearbox) then Count, Name = Count + 1, Gearbox.Name end
		end

		if Count == 1 then return Name .. ", gear 2" end
		if Count > 1 then return Count .. " gearboxes, gear 2" end

		return Controller.MainReverses and "Main gearbox's reverse gear" or "None"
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