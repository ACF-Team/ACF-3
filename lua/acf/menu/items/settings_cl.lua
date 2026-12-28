local ACF = ACF

do -- Clientside settings
	local Ent_Info = GetConVar("acf_show_entity_info")
	local InfoHelp = {
		[0] = "#acf.menu.settings.show_ent_info.never_desc",
		[1] = "#acf.menu.settings.show_ent_info.not_seated_desc",
		[2] = "#acf.menu.settings.show_ent_info.always_desc"
	}

	ACF.AddMenuItem(1, "#acf.menu.settings", "#acf.menu.settings.client", "user", ACF.GenerateClientSettings)

	ACF.AddClientSettings(1, "#acf.menu.settings.ent_info", function(Base)
		local InfoValue = InfoHelp[Ent_Info:GetInt()] and Ent_Info:GetInt() or 1

		Base:AddLabel("#acf.menu.settings.show_ent_info")

		local Info = Base:AddComboBox()
		Info:AddChoice("#acf.menu.settings.show_ent_info.never", 0)
		Info:AddChoice("#acf.menu.settings.show_ent_info.not_seated", 1)
		Info:AddChoice("#acf.menu.settings.show_ent_info.always", 2)

		local InfoDesc = Base:AddHelp()
		InfoDesc:SetText(InfoHelp[InfoValue])

		function Info:OnSelect(_, _, Data)
			if not InfoHelp[Data] then
				Data = 1
			end

			Ent_Info:SetInt(Data)

			InfoDesc:SetText(InfoHelp[Data])
		end

		Info:ChooseOptionID(InfoValue + 1)

		local HitBox = Base:AddCheckBox("#acf.menu.settings.draw_hitbox")
		HitBox:SetConVar("acf_drawboxes")
		Base:AddHelp("#acf.menu.settings.draw_hitbox_desc")

		local MultTorque = Base:AddCheckBox("#acf.menu.settings.menu_multiplytorquemult")
		MultTorque:SetConVar("acf_menu_multiplytorquemult")

		local Rounds = Base:AddSlider("#acf.menu.settings.max_rounds", 0, ACF.MaxRoundsDrawn, 0)
		Rounds:SetConVar("acf_maxroundsdrawn")

		Base:AddHelp("#acf.menu.settings.max_rounds_desc")
	end)

	ACF.AddClientSettings(100, "#acf.menu.settings.sound_volume", function(Base)
		local Volume = Base:AddSlider("#acf.menu.settings.sound_volume_client", 0, 1, 2)
		Volume:SetClientData("Volume", "OnValueChanged")
		Volume:DefineSetter(function(Panel, _, _, Value)
			Value = math.Clamp(tonumber(Value) or 1, 0, 1)

			Panel:SetValue(Value)

			ACF.Volume = Value

			return Value
		end)
	end)

	ACF.AddClientSettings(101, "#acf.menu.settings.effects_visual_elements", function(Base)
		local Ropes = Base:AddCheckBox("#acf.menu.settings.effects_visual_elements.rope_links")
		Ropes:SetConVar("acf_mobilityropelinks")

		local Damage = Base:AddCheckBox("#acf.menu.settings.effects_visual_elements.draw_damage")
		Damage:SetConVar("acf_drawdamage")

		local TrueVisualsOpacity = Base:AddSlider("#acf.menu.settings.effects_visual_elements.true_visuals_opacity", 0, 1, 2)
		TrueVisualsOpacity:SetConVar("acf_truevisuals_opacity")

		Base:AddHelp("#acf.menu.settings.effects_visual_elements.true_visuals_opacity_desc")
		-- local AdvShafts = Base:AddCheckBox("#acf.menu.settings.effects_visual_elements.adv_shafts")
		-- AdvShafts:SetConVar("acf_advancedmobilityropelinks")

		local Particles = Base:AddSlider("#acf.menu.settings.effects_visual_elements.particle_mult", 0.1, 1, 2)
		Particles:SetConVar("acf_cl_particlemul")

		Base:AddHelp("#acf.menu.settings.effects_visual_elements.particle_mult_desc")

		Base:AddLabel("#acf.menu.settings.effects_visual_elements.ammo_refill")
		local AmmoSupplyColor = Base:AddPanel("DColorMixer")
		AmmoSupplyColor:SetColor(ACF.AmmoSupplyColor)
		AmmoSupplyColor:SetClientData("AmmoSupplyColor", "ValueChanged")
		AmmoSupplyColor:DefineSetter(function(_, _, _, Value)
			ACF.AmmoSupplyColor = Value

			return Value
		end)

		Base:AddLabel("#acf.menu.settings.effects_visual_elements.fuel_refill")
		local FuelSupplyColor = Base:AddPanel("DColorMixer")
		FuelSupplyColor:SetColor(ACF.FuelSupplyColor)
		FuelSupplyColor:SetClientData("FuelSupplyColor", "ValueChanged")
		FuelSupplyColor:DefineSetter(function(_, _, _, Value)
			ACF.FuelSupplyColor = Value

			return Value
		end)

		Base:AddLabel("#acf.menu.settings.effects_visual_elements.crew_revive")
		local CrewSupplyColor = Base:AddPanel("DColorMixer")
		CrewSupplyColor:SetColor(ACF.CrewSupplyColor)
		CrewSupplyColor:SetClientData("CrewSupplyColor", "ValueChanged")
		CrewSupplyColor:DefineSetter(function(_, _, _, Value)
			ACF.CrewSupplyColor = Value

			return Value
		end)
	end)

	ACF.AddClientSettings(201, "#acf.menu.settings.legal_checks", function(Base)
		local Hints = Base:AddCheckBox("#acf.menu.settings.legal_checks.legal_hints")
		Hints:SetConVar("acf_legalhints")
		Base:AddHelp("#acf.menu.settings.legal_checks.legal_hints_desc")

		local Visuals = Base:AddCheckBox("#acf.menu.settings.legal_checks.legal_visuals")
		Visuals:SetConVar("acf_legalvisuals")

		local ShameMsgs = Base:AddCheckBox("#acf.menu.settings.legal_checks.legal_shame")
		ShameMsgs:SetConVar("acf_legalshame")
		Base:AddHelp("#acf.menu.settings.legal_checks.legal_shame_desc")
	end)

	ACF.AddClientSettings(301, "#acf.menu.settings.debris", function(Base)
		local Debris = Base:AddCheckBox("#acf.menu.settings.debris.clientside")
		Debris:SetConVar("acf_debris")

		local AutoLod = Base:AddCheckBox("#acf.menu.settings.debris.autolod")
		AutoLod:SetConVar("acf_debris_autolod")

		local Collisions = Base:AddCheckBox("#acf.menu.settings.debris.collision")
		Collisions:SetConVar("acf_debris_collision")

		Base:AddHelp("#acf.menu.settings.debris.collision_desc")

		local Lifetime = Base:AddSlider("#acf.menu.settings.debris.lifetime", 1, 300)
		Lifetime:SetConVar("acf_debris_lifetime")

		Base:AddHelp("#acf.menu.settings.debris.lifetime_desc")

		local Multiplier = Base:AddSlider("#acf.menu.settings.debris.gib_mult", 0.01, 1, 2)
		Multiplier:SetConVar("acf_debris_gibmultiplier")

		Base:AddHelp("#acf.menu.settings.debris.gib_mult_desc")

		local GibLifetime = Base:AddSlider("#acf.menu.settings.debris.gib_lifetime", 1, 300)
		GibLifetime:SetConVar("acf_debris_giblifetime")

		Base:AddHelp("#acf.menu.settings.debris.gib_lifetime_desc")
	end)

	ACF.AddClientSettings(401, "#acf.menu.settings.tool_category", function(Base)
		local Category = Base:AddCheckBox("#acf.menu.settings.tool_category.option")
		Category:SetConVar("acf_tool_category")

		Base:AddHelp("#acf.menu.settings.tool_category.option_desc")
	end)
end

do -- Serverside settings
	ACF.AddMenuItem(101, "#acf.menu.settings", "#acf.menu.settings.server", "server", ACF.GenerateServerSettings)

	local function SetDefinedServerSettingsToPreset(UseUnrestricted)
		for SettingKey, SettingData in pairs(ACF.__DefinedSettings) do
			-- Unrestricting turns the categories off and leaves the saved values under them alone
			if SettingData.UnrestrictedValue ~= nil and not (UseUnrestricted and SettingData.Category) then
				local Value = SettingData.Default
				if UseUnrestricted then Value = SettingData.UnrestrictedValue end
				if Value ~= nil then ACF.SetServerData(SettingKey, Value, true) end
			end
		end
	end

	ACF.AddServerSettings(1, "#acf.menu.settings.general", function(Base)
		Base:AddButton("#acf.menu.settings.general.default_values", function()
			SetDefinedServerSettingsToPreset(false)
		end)

		Base:AddButton("#acf.menu.settings.general.unrestricted_values", function()
			SetDefinedServerSettingsToPreset(true)
		end)

		Base:AddCheckBox("#acf.menu.settings.general.allow_admin"):          LinkToServerData("ServerDataAllowAdmin")
			Base:AddHelp("#acf.menu.settings.general.allow_admin_desc")

		Base:AddCheckBox("#acf.menu.settings.general.name_and_shame"):         LinkToServerData("NameAndShame")

		Base:AddSlider("#acf.menu.settings.general.fuel_factor"):              LinkToServerData("FuelFactor")

		Base:AddSlider("#acf.menu.settings.general.torque_multiplier"):        LinkToServerData("TorqueMult")
			Base:AddHelp("#acf.menu.settings.general.torque_multiplier_desc")

		Base:AddSlider("#acf.menu.settings.general.smoke_wind"):               LinkToServerData("SmokeWind")
			Base:AddHelp("#acf.menu.settings.general.smoke_wind_desc")
	end)

	-- Greys out a setting while its restriction category is off
	local function LinkRestriction(Panel, Key)
		local Category = ACF.__DefinedSettings[Key].Category

		function Panel:Think()
			local Enforced = ACF.GetServerBool(Category, true)

			self:SetMouseInputEnabled(Enforced)
			self:SetAlpha(Enforced and 255 or 80)
		end

		Panel:LinkToServerData(Key)
	end

	ACF.AddServerSettings(2, "#acf.menu.settings.restrictions", function(Base)
		Base:AddHelp("#acf.menu.settings.restrictions.desc")

		Base:AddCheckBox("#acf.menu.settings.restrictions.build"):LinkToServerData("EnforceBuildRules")
			Base:AddHelp("#acf.menu.settings.restrictions.build_desc")

		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.legal_checks"), "LegalChecks")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.legal_checks_vehicle"), "VehicleLegalChecks")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.fun_menu.arbitrary_parents"), "AllowArbitraryParents")
			Base:AddHelp("#acf.menu.settings.fun_menu.arbitrary_parents_desc")
		LinkRestriction(Base:AddSlider("#acf.menu.settings.general.max_driveshaft_angle"), "MaxDriveshaftAngle")

		Base:AddCheckBox("#acf.menu.settings.restrictions.chips"):LinkToServerData("EnforceChipRules")
			Base:AddHelp("#acf.menu.settings.restrictions.chips_desc")

		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.legality_detours"), "LegalityDetours")
			Base:AddHelp("#acf.menu.settings.general.legality_detours_desc")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.allow_dynamic_linking"), "AllowDynamicLinking")
			Base:AddHelp("#acf.menu.settings.general.allow_dynamic_linking_desc")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.allow_wire_flir"), "AllowWireFLIR")
			Base:AddHelp("#acf.menu.settings.general.allow_wire_flir_desc")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.restrict_info"), "RestrictInfo")
			Base:AddHelp("#acf.menu.settings.general.restrict_info_desc")

		Base:AddCheckBox("#acf.menu.settings.restrictions.requirements"):LinkToServerData("EnforceRequirements")
			Base:AddHelp("#acf.menu.settings.restrictions.requirements_desc")

		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.crew_required"), "CrewRequired")
			Base:AddHelp("#acf.menu.settings.general.crew_required_desc")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.crew_morale_deaths"), "CrewMoraleDeathEnabled")
			Base:AddHelp("#acf.menu.settings.general.crew_morale_deaths_desc")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.require_fuel"), "RequireFuel")
		LinkRestriction(Base:AddCheckBox("#acf.menu.settings.general.lethal_entity_player_checks"), "LethalEntityPlayerChecks")
			Base:AddHelp("#acf.menu.settings.general.lethal_entity_player_checks_desc")

		Base:AddCheckBox("#acf.menu.settings.restrictions.limits"):LinkToServerData("EnforceLimits")
			Base:AddHelp("#acf.menu.settings.restrictions.limits_desc")

		LinkRestriction(Base:AddSlider("#acf.menu.settings.general.cost_limit_ground"), "CostLimitGround")
			Base:AddHelp("#acf.menu.settings.general.cost_limit_ground_desc")
		LinkRestriction(Base:AddSlider("#acf.menu.settings.general.cost_limit_air"), "CostLimitAir")
			Base:AddHelp("#acf.menu.settings.general.cost_limit_air_desc")
		LinkRestriction(Base:AddSlider("#acf.menu.settings.general.max_armor_volume_air"), "MaxArmorVolumeAir")
			Base:AddHelp("#acf.menu.settings.general.max_armor_volume_air_desc")
	end)

	ACF.AddServerSettings(51, "#acf.menu.settings.weapons", function(Base)
		Base:AddCheckBox("#acf.menu.settings.weapons.gun_fire"):             LinkToServerData("GunsCanFire")
		Base:AddCheckBox("#acf.menu.settings.weapons.gun_smoke"):            LinkToServerData("GunsCanSmoke")
		Base:AddCheckBox("#acf.menu.settings.weapons.rack_fire"):            LinkToServerData("RacksCanFire")
		Base:AddCheckBox("#acf.menu.settings.weapons.baseplate_damage"):     LinkToServerData("AllowBaseplateDamage")
		Base:AddSlider("#acf.menu.settings.weapons.squishy_mult"):           LinkToServerData("SquishyDamageMult")
	end)

	ACF.AddServerSettings(76, "Kill Feed & Log", function(Base)
		Base:AddCheckBox("Kill Feed Cost Display"):LinkToServerData("EnableKillFeedCost")
			Base:AddHelp("Shows each player's contraption point cost next to their name in the kill feed.")

		Base:AddSlider("Kill Log Disk-Write Interval (Seconds)"):LinkToServerData("KillLogFlushInterval")
			Base:AddHelp("How often pending kills are flushed to disk.")

		Base:AddSlider("Kill Log Max Sessions"):LinkToServerData("KillLogMaxSessions")
			Base:AddHelp("How many past sessions the kill log keeps before deleting the oldest.")

		Base:AddSlider("Kill Log Query Cooldown (Seconds)"):LinkToServerData("KillLogQueryCooldown")
			Base:AddHelp("How long a player must wait between kill log queries.")
	end)

	ACF.AddServerSettings(101, "#acf.menu.settings.entity_pushing", function(Base)
		Base:AddCheckBox("#acf.menu.settings.entity_pushing.he_push"):       LinkToServerData("HEPush")
		Base:AddCheckBox("#acf.menu.settings.entity_pushing.ke_push"):       LinkToServerData("KEPush")
		Base:AddCheckBox("#acf.menu.settings.entity_pushing.recoil_push"):   LinkToServerData("RecoilPush")
	end)

	ACF.AddServerSettings(301, "#acf.menu.settings.fun_menu", function(Base)
		Base:AddCheckBox("#acf.menu.settings.fun_menu.allow_fun"):LinkToServerData("AllowFunEnts")
			Base:AddHelp("#acf.menu.settings.fun_menu.allow_fun_desc")

		Base:AddCheckBox("#acf.menu.settings.fun_menu.show_fun"):LinkToServerData("ShowFunMenu")
			Base:AddHelp("#acf.menu.settings.fun_menu.show_fun_desc")
	end)

	ACF.AddServerSettings(401, "#acf.menu.settings.workshop", function(Base)
		Base:AddCheckBox("#acf.menu.settings.workshop.enable"):        LinkToServerData("WorkshopContent")

		Base:AddCheckBox("#acf.menu.settings.workshop.enable_extra"):  LinkToServerData("WorkshopExtras")
			Base:AddHelp("#acf.menu.settings.workshop.enable_desc")
	end)

	ACF.AddServerSettings(501, "#acf.menu.settings.debris", function(Base)
		Base:AddCheckBox("#acf.menu.settings.debris.network"):         LinkToServerData("CreateDebris")

		Base:AddCheckBox("#acf.menu.settings.debris.fireball"):        LinkToServerData("CreateFireballs")
			Base:AddHelp("#acf.menu.settings.debris.fireball_desc")

		Base:AddSlider("#acf.menu.settings.debris.fireball_mult"):     LinkToServerData("FireballMult")
			Base:AddHelp("#acf.menu.settings.debris.fireball_mult_desc")
	end)

	ACF.AddServerSettings(601, "#acf.menu.settings.entity_limits", function(Base)
		for Limit, LimitData in SortedPairs(ACF.Classes.SboxLimits) do
			local LimitName = string.TrimLeft(Limit, "_")
			local LimitSlider = Base:AddSlider(LimitName, LimitData.Min or 0, LimitData.Max or 64)
			LimitSlider:SetConVar("sbox_max" .. Limit)

			if LimitData.Text and LimitData.Text ~= "" then
				LimitSlider:SetTooltip(LimitData.Text)
			end
		end
	end)
end