local RecacheBindOutput = ENT.RecacheBindOutput
local ConsumeBindState = ENT.ConsumeBindState

local NUM_WEAPONS = ENT.NUM_WEAPONS

local function Init(Entity)
	Entity.Weapons          = {}    -- All guns and racks together
	Entity.FireGroups       = {}    -- [1]/[2]/[3]: guns/racks sharing Gun1's/Gun2's/Gun3's ShortName
	Entity.WeaponGroups     = {}    -- ShortName -> Set of every linked gun/rack of that type
	Entity.GunsSmoke        = {}    -- Smoke and flare launchers
	Entity.FireState        = {}    -- [1]/[2]/[3]/Smoke: round robin index per fire group
	Entity.TurretLocked     = false -- Whether the turret is locked or not
	Entity.Smoke            = nil   -- Reference smoke launcher, for HUD purposes
	Entity.Drop             = 0
	Entity.TravelTime       = 0
	Entity.LaseDist         = 0
	Entity.LasePitch        = 0

	for i = 1, NUM_WEAPONS do
		Entity.FireGroups[i] = {}
		Entity.FireState[i]  = {Index = 1}
	end

	Entity.FireState.Smoke = {Index = 1}
end

-- Turret related
do
	-- Groups are keyed by weapon name, never by raw caliber alone,
	-- since a gun and a rack's missile can share the same caliber number but aren't the same weapon
	local function RefreshFireGroups(self)
		-- The user's LockWeaponSlots checkbox decides auto-detection, instead of us guessing
		-- intent from whether Gun1/2/3 happen to be set (e.g. from a dupe restore)
		if not self:GetLockWeaponSlots() then
			local Reps = {}
			for _, Group in pairs(self.WeaponGroups) do Reps[#Reps + 1] = next(Group) end
			-- Equal calibers across types are expected, so break ties by key to keep slots stable
			table.sort(Reps, function(A, B)
				local CaliberA, CaliberB = A.Caliber or 0, B.Caliber or 0
				if CaliberA == CaliberB then return A.Name < B.Name end
				return CaliberA > CaliberB
			end)

			for i = 1, NUM_WEAPONS do self["SetGun" .. i](self, Reps[i] or NULL) end
		end

		-- Either way, each slot's group is everything sharing that slot's weapon identity
		for i = 1, NUM_WEAPONS do
			local Gun = self:GetWeapon(i)
			self.FireGroups[i] = IsValid(Gun) and self.WeaponGroups[Gun.Name] or {}
		end
	end

	local function AnalyzeWeapon(self, Weapon)
		local Key = Weapon.Name
		local Set = self.WeaponGroups[Key] or {}
		self.WeaponGroups[Key] = Set
		Set[Weapon] = true

		RefreshFireGroups(self)
	end

	function ENT:ForgetWeapon(Weapon)
		self.Weapons[Weapon]   = nil
		self.GunsSmoke[Weapon] = nil

		if self.Smoke == Weapon then self.Smoke = next(self.GunsSmoke) end

		local Twins

		for Key, Group in pairs(self.WeaponGroups) do
			if Group[Weapon] then
				Group[Weapon] = nil
				Twins = next(Group)
			end

			if not next(Group) then self.WeaponGroups[Key] = nil end
		end

		-- Locked slots keep firing the rest of the group
		for i = 1, NUM_WEAPONS do
			if self["GetGun" .. i](self) == Weapon then self["SetGun" .. i](self, Twins or NULL) end
		end

		RefreshFireGroups(self)
	end

	local function IsSmoke(Gun)
		return Gun.Weapon == "ACF.Guns.SmokeLauncher" or Gun.Weapon == "ACF.Guns.40mmFlareLauncher"
	end

	function ENT:AnalyzeGuns(Gun)
		self:ACF_GetUserVar("Guns")[Gun] = true
		self.Weapons[Gun] = true

		if IsSmoke(Gun) then
			self.GunsSmoke[Gun] = true
			if not IsValid(self.Smoke) then self.Smoke = Gun end
			local Fuse = self:GetSmokeFuse() or 0
			if Fuse > 0 then Gun:TriggerInput("Fuze", Fuse) end
			return
		end

		AnalyzeWeapon(self, Gun)
	end

	function ENT:AnalyzeRacks(Rack)
		self:ACF_GetUserVar("Racks")[Rack] = true
		self.Weapons[Rack] = true

		AnalyzeWeapon(self, Rack)
	end

	--- Moves weapons that were changed after linking (an update to another weapon) into their new group
	function ENT:RegroupWeapons()
		local Moved

		for Key, Group in pairs(self.WeaponGroups) do
			for Weapon in pairs(Group) do
				if IsValid(Weapon) and (Weapon.Name ~= Key or self:ACF_GetUserVar("Guns")[Weapon] and IsSmoke(Weapon)) then
					Group[Weapon] = nil
					Moved = Moved or {}
					Moved[#Moved + 1] = Weapon
				end
			end

			if not next(Group) then self.WeaponGroups[Key] = nil end
		end

		for Gun in pairs(self.GunsSmoke) do
			if IsValid(Gun) and not IsSmoke(Gun) then
				self.GunsSmoke[Gun] = nil
				Moved = Moved or {}
				Moved[#Moved + 1] = Gun

				if self.Smoke == Gun then self.Smoke = next(self.GunsSmoke) end
			end
		end

		if not Moved then return end

		for _, Weapon in ipairs(Moved) do
			if self:ACF_GetUserVar("Guns")[Weapon] then self:AnalyzeGuns(Weapon) else self:AnalyzeRacks(Weapon) end
		end

		RefreshFireGroups(self)
	end

	-- Fire guns one at a time, round robin, resuming from the last index on the next Fire press
	local function HandleFire(Entity, State, Fire, Guns, OverrideDelay)
		local TimerName = "ACF Fire Control " .. Entity:EntIndex() .. " " .. tostring(State)

		if not Fire then
			timer.Remove(TimerName)

			return
		end

		if timer.Exists(TimerName) then return end

		local function FireNext()
			-- Think stops calling ProcessGuns once the driver leaves or the controller is removed,
			-- so the timer has to stop itself rather than wait for a Fire release that never comes
			if not IsValid(Entity) or not Entity.Active or Entity:GetDisableFiring() then return end

			local Order = {}
			for Gun in pairs(Guns) do Order[#Order + 1] = Gun end

			local Count = #Order
			if Count == 0 then return end

			if State.Index > Count then State.Index = 1 end

			local CurrentGun = Order[State.Index]
			State.Index = State.Index + 1

			local Delay = 0 -- Nothing fired yet, so check the next gun on the next tick

			if IsValid(CurrentGun) then
				CurrentGun.Firing = true
				local GunCanFire = CurrentGun.CanFire and CurrentGun:CanFire()
				local RackCanFire = CurrentGun.CanShoot and CurrentGun:CanShoot()
				if (GunCanFire or RackCanFire) then
					CurrentGun:Shoot()
					Delay = OverrideDelay or (CurrentGun.FireDelay or CurrentGun.ReloadTime or 0) / Count
				end
				CurrentGun.Firing = false
			end

			timer.Create(TimerName, Delay, 1, FireNext)
		end

		FireNext()
	end

	function ENT:ProcessGuns(SelfTbl)
		-- Consumed even with firing disabled, or old presses would fire once it's enabled
		local Fires = {ConsumeBindState(SelfTbl, "Fire1"), ConsumeBindState(SelfTbl, "Fire2"), ConsumeBindState(SelfTbl, "Fire3")}
		local FireSmoke = ConsumeBindState(SelfTbl, "FireSmoke")

		if SelfTbl:GetDisableFiring() then return end

		local Delays = {SelfTbl:GetFire1Delay(), SelfTbl:GetFire2Delay(), SelfTbl:GetFire3Delay()}

		for i = 1, NUM_WEAPONS do
			local Delay = Delays[i]
			HandleFire(self, SelfTbl.FireState[i], Fires[i], SelfTbl.FireGroups[i], Delay > 0 and Delay or nil)
		end

		local SmokeDelay = SelfTbl:GetSmokeDelay()
		HandleFire(self, SelfTbl.FireState.Smoke, FireSmoke, SelfTbl.GunsSmoke, SmokeDelay > 0 and SmokeDelay or nil)
	end

	function ENT:ToggleTurretLock(SelfTbl)
		if self:GetDisableTurretLock() then return end

		local Turrets = SelfTbl.ACF_LiveData.Turrets
		SelfTbl.TurretLocked = not SelfTbl.TurretLocked
		RecacheBindOutput(self, SelfTbl, "IsTurretLocked", SelfTbl.TurretLocked and 1 or 0)
		for Turret, _ in pairs(Turrets) do
			if IsValid(Turret) then Turret:TriggerInput("Active", not SelfTbl.TurretLocked) end
		end
	end
	ENT.AddBindHandler("ToggleTurretLock", ENT.ToggleTurretLock)

	-- Records range and pitch to the lased point, which ProcessTurrets corrects drop and drift against
	function ENT:LaseTarget(SelfTbl)
		local TurretComputer = SelfTbl.ACF_LiveData.TurretComputer
		if not IsValid(TurretComputer) or not SelfTbl.HitPos then return end

		TurretComputer.Inputs.Position.Value = SelfTbl.HitPos
		TurretComputer:TriggerInput("Calculate Superelevation", 1)

		local Gun = self:GetWeapon(1)
		if not IsValid(Gun) then return end

		local Diff = Gun:GetPos() - SelfTbl.HitPos
		SelfTbl.LasePitch = math.deg(math.asin(Diff.z / Diff:Length()))
		SelfTbl.LaseDist = Diff:Length()
	end
	ENT.AddBindHandler("Lase", ENT.LaseTarget)

	-- Clears the lase, dropping ProcessTurrets back to uncorrected aim
	function ENT:ResetLase(SelfTbl)
		SelfTbl.LaseDist   = 0
		SelfTbl.LasePitch  = 0
		SelfTbl.Drop       = 0
		SelfTbl.TravelTime = 0

		-- Left calculating, it would ignore the next lase and solve for the old point
		local TurretComputer = SelfTbl.ACF_LiveData.TurretComputer
		if IsValid(TurretComputer) and TurretComputer.Computer == "IND-BalComp" then
			TurretComputer:TriggerInput("Calculate Superelevation", 0)
		end
	end
	ENT.AddBindHandler("LaseReset", ENT.ResetLase)

	-- Aim turrets
	function ENT:ProcessTurrets(SelfTbl, HitPos)
		local Turrets = SelfTbl.ACF_LiveData.Turrets
		if not IsValid(SelfTbl.ACF_LiveData.Baseplate) then return end -- Needed for velocity
		if SelfTbl.TurretLocked then return end
		if self:GetDisableAIOCam() then return end -- I guess bro

		local Primary = self:GetWeapon(1)
		local BreechReference = IsValid(Primary) and Primary.BreechReference
		local ReloadAngle = self:GetReloadAngle()
		local ReloadAngleHorizontal = self:GetReloadAngleHorizontal()
		local PrimaryInAir = IsValid(Primary) and Primary.Outputs["In Air"] and Primary.Outputs["In Air"].Value > 0
		-- Mag-fed guns chamber a fresh round between shots too, only level for the actual magazine reload
		-- A missile still guiding isn't actually reloading yet, so don't level the turret out from under it
		local ShouldLevel = ReloadAngle ~= 0 and IsValid(Primary) and not PrimaryInAir and Primary.State ~= "Loaded" and (not Primary.MagSize or Primary.MagazineReloading)

		local AntiDrop, AntiDrift = vector_origin, vector_origin
		local LobAngle
		local TurretComputer = SelfTbl.ACF_LiveData.TurretComputer
		if TurretComputer then
			-- Liddul... if you can hear me...
			local SuperElevation = nil
			if TurretComputer.Computer == "DIR-BalComp" then SuperElevation = TurretComputer.Outputs.Elevation.Value
			elseif SelfTbl.LaseDist ~= 0 and TurretComputer.Status == "Firing solution found!" then LobAngle = TurretComputer.Outputs.Angle.Value end

			if SuperElevation ~= nil and SuperElevation ~= SelfTbl.LastSuperElevation then
				local TrueSuperElevation = SuperElevation - (SelfTbl.LasePitch or 0) -- Compute pitch offset to account for drop
				SelfTbl.Drop = (SelfTbl.LaseDist or 0) * math.tan(math.rad(-TrueSuperElevation)) -- Compute vector offset to account for drop
				SelfTbl.TravelTime = SelfTbl.LaseDist ~= 0 and TurretComputer.Outputs["Flight Time"].Value or 0
			end
			AntiDrop = Vector(0, 0, SelfTbl.Drop or 0)
			AntiDrift = -SelfTbl.ACF_LiveData.Baseplate:GetVelocity() * (SelfTbl.TravelTime or 0)
		elseif self:GetEnableFCS() and not SelfTbl.SelectedTargetID then
			local MuzzleVel = IsValid(Primary) and Primary.BulletData.MuzzleVel or 0
			local Time = MuzzleVel > 0 and (SelfTbl.ACF_LiveData.Baseplate:GetPos():Distance(HitPos) / 39.37 / MuzzleVel) or 0
			AntiDrop = Vector(0, 0, 300 * Time * Time)
			AntiDrift = -SelfTbl.ACF_LiveData.Baseplate:GetVelocity() * Time
		end

		if self:GetEnableTimeFuse() and IsValid(Primary) then
			local MuzzleVel = Primary.BulletData.MuzzleVel or 0
			local FuzePos = SelfTbl.SelectedTargetID and SelfTbl.SelectedTargetPos or HitPos
			local FuzeTime = MuzzleVel > 0 and (SelfTbl.ACF_LiveData.Baseplate:GetPos():Distance(FuzePos) / 39.37 / MuzzleVel) or 0
			for Weapon in pairs(SelfTbl.FireGroups[1]) do
				if IsValid(Weapon) then Weapon:TriggerInput("Fuze", FuzeTime) end
			end
		end

		local PrimaryLoaded = IsValid(Primary) and (Primary.State == "Loaded" or PrimaryInAir)

		-- Don't aim until the actuators/servos are done extending, since the weapon isn't in position yet
		local ActuatorsExtended = true
		for Turret in pairs(Turrets) do
			if IsValid(Turret) and PrimaryLoaded then
				if Turret.IsActuator and math.abs(Turret.CurrentAngle - Turret.Stroke) > 1 then ActuatorsExtended = false
				elseif Turret.IsServo and math.abs(Turret.CurrentAngle + Turret.OnAngle) > 1 then ActuatorsExtended = false end
			end
		end

		local AimPos = HitPos + AntiDrop
		AimPos:Add(AntiDrift)

		-- A lob's drop depends too much on range to follow the camera, so hold the angle to the lased point instead
		if LobAngle then AimPos = LobAngle end

		for Turret, _ in pairs(Turrets) do
			if IsValid(Turret) then
				if Turret.IsActuator then Turret:InputExtension(PrimaryLoaded and 1 or 0)
				elseif Turret.IsServo then Turret:InputState(PrimaryLoaded)
				elseif Turret == BreechReference and ShouldLevel then Turret:InputDirection(ReloadAngle)
				elseif BreechReference and Turret == BreechReference:GetParent() and ShouldLevel and ReloadAngleHorizontal ~= 0 then Turret:InputDirection(ReloadAngleHorizontal)
				elseif ActuatorsExtended then Turret:InputDirection(AimPos) end
			end
		end
	end

	-- Guidance related
	do
		function ENT:ProcessGuidance(SelfTbl)
			local GuideComp = SelfTbl.ACF_LiveData.GuidanceComputer
			if not IsValid(GuideComp) then return end

			-- We just want to know if there are any in air we should be lasing for...
			local FoundInAir = false

			for Weapon in pairs(SelfTbl.Weapons) do
				if Weapon.Outputs["In Air"].Value > 0 then
					FoundInAir = true
					break
				end
			end

			GuideComp:TriggerInput("Lase", FoundInAir and 1 or 0)

			-- Update with whatever input format the computer takes
			GuideComp:TriggerInput("HitPos", SelfTbl.HitPos)
			GuideComp:TriggerInput("Coordinates", SelfTbl.HitPos)
		end
	end
end

ACF.RegisterControllerLink("acf_turret", {
	Field = "Turrets",
	Single = false,
})

local function OnWeaponLinked(Controller, Target, Analyze)
	if not IsValid(Controller) or not Controller.Weapons then return end

	if not IsValid(Target) then -- removed before this tick
		Controller:ACF_GetUserVar("Guns")[Target], Controller:ACF_GetUserVar("Racks")[Target] = nil, nil
		return
	end

	if not (Controller:ACF_GetUserVar("Guns")[Target] or Controller:ACF_GetUserVar("Racks")[Target]) then return end -- unlinked before this tick

	Analyze(Controller, Target)

	Target:CallOnRemove("ACF_Controller_" .. Controller:EntIndex(), function(Removed)
		if IsValid(Controller) then Controller:Unlink(Removed) end
	end)
end

local function OnWeaponUnlinked(Controller, Target)
	Target:RemoveCallOnRemove("ACF_Controller_" .. Controller:EntIndex())
	Controller:ForgetWeapon(Target)
end

ACF.RegisterControllerLink("acf_gun", {
	Field = "Guns",
	Single = false,
	OnLinked = function(Controller, Target)
		OnWeaponLinked(Controller, Target, Controller.AnalyzeGuns)
	end,
	OnUnlinked = OnWeaponUnlinked,
})

ACF.RegisterControllerLink("acf_turret_computer", {
	Field = "TurretComputer",
	Single = true,
})

ACF.RegisterControllerLink("acf_computer", {
	Field = "GuidanceComputer",
	Single = true,
	PreLink = function(_, Target)
		if Target.InputHitPos == nil and Target.InputCoords == nil then
			return false, "This guidance computer has no vector input to aim."
		end
		return true
	end,
})

ACF.RegisterControllerLink("acf_rack", {
	Field = "Racks",
	Single = false,
	OnLinked = function(Controller, Target)
		OnWeaponLinked(Controller, Target, Controller.AnalyzeRacks)
	end,
	OnUnlinked = OnWeaponUnlinked,
})

return Init