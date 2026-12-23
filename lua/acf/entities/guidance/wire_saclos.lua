local Classes = ACF.Classes
Classes.DefineClass("ACF.Missiles.Guidance.WireSACLOS", "ACF.Missiles.Guidance.WireMCLOS", function(CLASS)
	CLASS.Name = "Wire (SACLOS)"
	CLASS.Label = "#acf.names.guidance.wire_saclos"
	-- Shared so the ammo menu can price missile rounds clientside.
	function CLASS:GetCost()
		return 5
	end

	if CLIENT then
		CLASS.Description = "#acf.descs.guidance.wiresaclos"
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
			if self.WireSnapped then return {} end
			if not self:OnRange(Missile) then
				self:SnapRope(Missile)

				return {}
			end

			local HitPos = self:CheckComputer()

			return { TargetPos = HitPos }
		end
	end
end)