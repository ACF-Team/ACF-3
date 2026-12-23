local ACF = ACF

do -- Clientside settings
	ACF.AddClientSettings(1000, "#acf.menu.missiles.behavior", function(Base)
		local MissileLights = Base:AddSlider("#acf.menu.missiles.lights", 0, 5, 2)
		MissileLights:SetConVar("acf_missiles_missilelights")
		Base:AddHelp("#acf.menu.missiles.lights_desc")
	end)
end

do -- Serverside settings
	ACF.AddServerSettings(1000, "#acf.menu.missiles.behavior", function(Base)
		Base:AddCheckBox("#acf.menu.missiles.flares_ignite"):LinkToServerData("FlaresIgnite")
		Base:AddCheckBox("#acf.menu.missiles.restrict_radar"):LinkToServerData("RestrictRadarInfo")

		Base:AddSlider("#acf.menu.missiles.ghost_period"):LinkToServerData("GhostPeriod")
		Base:AddHelp("#acf.menu.missiles.ghost_period_desc")
	end)
end