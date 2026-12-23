local ACF     = ACF
local Classes = ACF.Classes
local Clock   = ACF.Utilities.Clock

Classes.DefineClass("ACF.Missiles.Fuze.Contact", "ACF.Missiles.Fuze", function(CLASS)
	CLASS.Name = "Contact"
	CLASS.Label = "#acf.names.fuze.contact"
	CLASS.MinDelay = 0
	CLASS.MaxDelay = 10

	MENU_FIELD("Number", "ArmingDelay", {Title = "#acf.menu.fields.fuzes.arming_delay", Default = 0})

	function CLASS:OnLoaded()
		self.Name = self.ID -- Workaround
	end

	function CLASS:OnFirst(_)
		self.Primer = self.ArmingDelay
	end

	function CLASS:Configure()
		self.TimeStarted = Clock.CurTime
	end

	function CLASS:WriteDisplayConfig(State)
		State:AddSubKeyValue("Primer", math.Round(self.Primer, 2))
	end

	-- Shared so the ammo menu can price missile rounds clientside.
	function CLASS:GetCost()
		return 0
	end

	if CLIENT then
		CLASS.Description = "#acf.descs.fuzes.contact"

		function CLASS:AddMenuControls(Base, ToolData)
			local Min = ACF.GetGunValue(ToolData.Weapon, "ArmDelay") or self.MinDelay

			local Delay = Base:AddSlider("#acf.menu.fields.fuzes.arming_delay", Min, self.MaxDelay, 2)
			ACF.MissileMenu.FuzeSlider(Delay, "ArmingDelay")
		end
	else

		function CLASS:VerifyData(Weapon)
			local Min = (Weapon and Weapon.ArmDelay) or self.MinDelay

			self.ArmingDelay = math.Clamp(self.ArmingDelay or 0, Min, self.MaxDelay)
		end

		function CLASS:IsArmed()
			return Clock.CurTime - self.TimeStarted >= self.Primer
		end

		-- Do nothing, projectiles auto-detonate on contact anyway.
		function CLASS:GetDetonate()
			return false
		end

		function CLASS:OnLast(Entity)
			Entity.ArmingDelay = nil
		end
	end
end)