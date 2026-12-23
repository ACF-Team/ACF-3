local Classes 	= ACF.Classes
Classes.DefineClass("ACF.Missiles.Guidance.RadioSACLOS", "ACF.Missiles.Guidance.RadioMCLOS", function(CLASS)
	CLASS.Name = "Radio (SACLOS)"
	CLASS.Label = "#acf.names.guidance.radio_saclos"
	-- Shared so the ammo menu can price missile rounds clientside.
	function CLASS:GetCost()
		return 5
	end

	if CLIENT then
		CLASS.Description = "#acf.descs.guidance.radiosaclos"
	else
		local ZERO = Vector()


		function CLASS:CheckComputer()
			local Computer = self:GetComputer()

			if not Computer then return end
			if not Computer.IsComputer then return end
			if Computer.HitPos == ZERO then return end

			return Computer.HitPos
		end

		function CLASS:GetGuidance(Missile)
			if not self:CheckLOS(Missile) then return {} end

			local HitPos = self:CheckComputer()

			return { TargetPos = HitPos }
		end
	end
end)