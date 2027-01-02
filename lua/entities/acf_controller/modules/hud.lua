
local RecacheBindNW = ENT.RecacheBindNW
local CountedFuels  = {} -- Reused to dedupe tanks shared between engines
-- Hud related
do
	local BallCompStatusToCode = {
		-- Busy
		["Calculating..."] = 1,
		["Processing..."] = 1,
		["Tracking"] = 1,
		["Adjusting..."] = 1,
		-- Success
		["Ready"] = 2,
		["Super elevation calculated!"] = 2,
		["Firing solution found!"] = 2,
		-- Error
		["Target unable to be reached!"] = 3,
		["Gun unlinked!"] = 3,
		["Took too long!"] = 3,
		["Disabled"] = 3,
	}

	function ENT:ProcessHUDs(SelfTbl)
		-- Network various statistics
		local Radar = SelfTbl.ACF_LiveData.Radar
		local RadarStatus = ""
		if IsValid(Radar) and not Radar.Scanning then RadarStatus = Radar.Active and "RADAR STARTING" or "RADAR OFF" end
		RecacheBindNW(self, SelfTbl, "AHS_Radar", RadarStatus, self.SetNWString)

		local Primary = self:GetWeapon(1)
		if IsValid(Primary) then
			RecacheBindNW(self, SelfTbl, "AHS_Primary_SL", Primary.TotalAmmo or 0, self.SetNWInt)
			RecacheBindNW(self, SelfTbl, "AHS_Primary_AT", ACF.GetLegacyStyleClassName(Primary.BulletData.AmmoType), self.SetNWString)
			RecacheBindNW(self, SelfTbl, "AHS_Primary_NF", Primary.NextFire or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Primary_RT", Primary.ReloadTime or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Primary_RD", Primary.State == "Loaded", self.SetNWBool)
			RecacheBindNW(self, SelfTbl, "AHS_Primary", Primary, self.SetNWEntity)
			RecacheBindNW(self, SelfTbl, "AHS_Primary_MV", Primary.BulletData.MuzzleVel or 0, self.SetNWFloat)
		end

		local Secondary = self:GetWeapon(2)
		if IsValid(Secondary) then
			RecacheBindNW(self, SelfTbl, "AHS_Secondary_SL", Secondary.TotalAmmo or 0, self.SetNWInt)
			RecacheBindNW(self, SelfTbl, "AHS_Secondary_AT", ACF.GetLegacyStyleClassName(Secondary.BulletData.AmmoType), self.SetNWString)
			RecacheBindNW(self, SelfTbl, "AHS_Secondary_NF", Secondary.NextFire or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Secondary_RT", Secondary.ReloadTime or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Secondary_RD", Secondary.State == "Loaded", self.SetNWBool)
			RecacheBindNW(self, SelfTbl, "AHS_Secondary", Secondary, self.SetNWEntity)
		end

		local Tertiary = self:GetWeapon(3)
		if IsValid(Tertiary) then
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary_SL", Tertiary.TotalAmmo or 0, self.SetNWInt)
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary_AT", ACF.GetLegacyStyleClassName(Tertiary.BulletData.AmmoType), self.SetNWString)
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary_NF", Tertiary.NextFire or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary_RT", Tertiary.ReloadTime or 0, self.SetNWFloat)
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary_RD", Tertiary.State == "Loaded", self.SetNWBool)
			RecacheBindNW(self, SelfTbl, "AHS_Tertiary", Tertiary, self.SetNWEntity)
		end

		if IsValid(SelfTbl.Smoke) then
			RecacheBindNW(self, SelfTbl, "AHS_Smoke_SL", SelfTbl.Smoke.TotalAmmo or 0, self.SetNWInt)
			RecacheBindNW(self, SelfTbl, "AHS_Smoke_RD", SelfTbl.Smoke.State == "Loaded" or false, self.SetNWBool)
		end

		if IsValid(SelfTbl.ACF_LiveData.TurretComputer) then
			local Status = SelfTbl.ACF_LiveData.TurretComputer.Status
			local Code = BallCompStatusToCode[Status] or 0
			RecacheBindNW(self, SelfTbl, "AHS_TurretComp_Status", Code, self.SetNWInt)
		end

		-- The compass needs the hull's heading, and user vars are server side only
		RecacheBindNW(self, SelfTbl, "AHS_Baseplate", self:ACF_GetUserVar("Baseplate"), self.SetNWEntity)
		RecacheBindNW(self, SelfTbl, "AHS_Speed", math.Round((SelfTbl.Speed or 0) * self:GetMapScale()), self.SetNWInt)
		if IsValid(SelfTbl.ACF_LiveData.Gearbox) then RecacheBindNW(self, SelfTbl, "AHS_Gear", SelfTbl.ACF_LiveData.Gearbox.Gear, self.SetNWInt) end

		-- Read live: fuel links can change after the drivetrain was analyzed
		-- Aircraft engines aren't on the drivetrain, the flight module finds them
		local Engines = SelfTbl.Flying and SelfTbl.FlightEngines or SelfTbl.Engines
		local FuelLevel, FuelCapacity = 0, 0
		local Conv = self:GetFuelUnit() == 0 and 1 or 0.264172 -- Liters / Gallons
		for Engine in pairs(Engines) do
			if IsValid(Engine) then
				-- Jets draw straight from the tanks on their parent
				local Tanks = Engine.ACF_LiveData.FuelTanks or ACF.Mobility.Fuel.GetParentTanks(Engine:GetParent())

				for Fuel in pairs(Tanks) do
					if not CountedFuels[Fuel] then
						CountedFuels[Fuel] = true
						FuelLevel    = FuelLevel + Fuel.Amount
						FuelCapacity = FuelCapacity + Fuel.Capacity
					end
				end
			end
		end
		table.Empty(CountedFuels)
		RecacheBindNW(self, SelfTbl, "AHS_Fuel", math.Round(FuelLevel * Conv), self.SetNWInt)
		RecacheBindNW(self, SelfTbl, "AHS_FuelCap", math.Round(FuelCapacity * Conv), self.SetNWInt)

		local RPM = 0
		local EngineCount = 0
		for Engine in pairs(Engines) do
			if IsValid(Engine) then
				RPM = RPM + (Engine.FlyRPM or 0)
				EngineCount = EngineCount + 1
			end
		end
		local AvgRPM = EngineCount > 0 and RPM / EngineCount or 0
		RecacheBindNW(self, SelfTbl, "AHS_RPM", math.Round(AvgRPM / 100) * 100, self.SetNWInt)

		local AliveCrew = 0
		local TotalCrew = 0
		local Contraption = self:CFW_GetContraption()
		local Crew = Contraption and Contraption.Crews or {}
		for CrewMember, _ in pairs(Crew) do
			if CrewMember.IsAlive then AliveCrew = AliveCrew + 1 end
			TotalCrew = TotalCrew + 1
		end
		RecacheBindNW(self, SelfTbl, "AHS_Crew", AliveCrew, self.SetNWInt)
		RecacheBindNW(self, SelfTbl, "AHS_CrewCap", TotalCrew, self.SetNWInt) -- Should only run once effectively
	end
end