local ACF         	 = ACF
local Mobility    	 = ACF.Mobility
local Utilities   	 = ACF.Utilities
local Notify      	 = Utilities.Notify
local ANGLE_MARGIN   = 0.8 -- Share of the driveshaft angle limit past which a link is about to break

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid

do -- Link and load checks --------------------------------
	local function CheckRopes(Entity, Target)
		local NiceName = Target == "Wheels" and "Prop" or "Gearbox"
		local Ropes = Entity:ACF_GetUserVar(Target)

		if not next(Ropes) then return end

		local Contraption = Entity:CFW_GetContraption()
		local IsAircraft  = Contraption and Contraption:ACF_IsAircraft()

		local function BreakLink(Ent, Link, Reason, Extra)
			Entity:Unlink(Ent)
			Mobility.BrokenLinks.Add(Entity, Ent, Reason, Link:GetOrigin(), Ent.In and Ent.In.Pos or Vector())
			Notify.EntityWarning(Ent, "Gearbox to " .. NiceName .. " connection broken", Reason .. "!" .. (Extra or ""),
				ACF.Diagnostics.Get("link_broken").Ponder)
		end

		for Ent, Link in pairs(Ropes) do
			local OutPos = Entity:LocalToWorld(Link:GetOrigin())
			local InPos = Ent.In and Ent:LocalToWorld(Ent.In.Pos) or Ent:GetPos()

			-- make sure it is not stretched too far
			if OutPos:Distance(InPos) > Link.RopeLen * 1.5 then
				BreakLink(Ent, Link, "Excessive distance")
				continue
			end

			local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

			if Excessive then
				BreakLink(Ent, Link, "Excessive driveshaft angle (" .. math.Round(Angle) .. " of " .. ACF.MaxDriveshaftAngle .. " deg)")
				continue
			end

			if IsAircraft then
				local WheelPhys = Ent:GetPhysicsObject()
				-- We check the physical stress of the BoxPhys.
				-- If the stress is greater than half the mass of the BoxPhys,
				-- we break the link connection and return.
				-- This prevents aircraft baseplates from being used on grounded
				-- vehicles.
				local Stress = math.max(WheelPhys:GetStress())
				if Stress > 15 then
					BreakLink(Ent, Link, "Excess stress on linked props", "\n(aircraft baseplates cannot have wheel-like gearbox connections)")
					continue
				end
			end
		end
	end

	-- Torque and brakes skip parented wheels and frozen ones, frozen wheels only count while the vehicle itself moves,
	-- since whole vehicles are usually frozen while they are built
	local function CheckWheels(Entity)
		local Unusable

		if next(Entity:ACF_GetUserVar("Wheels")) then
			local BoxPhys = Entity:GetAncestor():GetPhysicsObject()
			local Moving  = IsPhysObjValid(BoxPhys) and BoxPhys:IsMotionEnabled()

			for Wheel in pairs(Entity:ACF_GetUserVar("Wheels")) do
				local Reason

				if IsValid(Wheel:GetParent()) then
					Reason = "Parented"
				elseif Moving then
					local Phys = Wheel:GetPhysicsObject()

					if IsPhysObjValid(Phys) and not Phys:IsMotionEnabled() then Reason = "Frozen" end
				end

				if Reason then
					Unusable = Unusable or {}
					Unusable[#Unusable + 1] = { Wheel = Wheel, Reason = Reason }
				end
			end
		end

		Entity:SetRequirement("gearbox_wheels_free", not Unusable, Unusable and { Wheels = Unusable })
	end

	local function AddBentShaft(Bent, Angle, From, FromPos, To, ToPos)
		Bent[#Bent + 1] = { Angle = math.Round(Angle), From = From, FromPos = FromPos, To = To, ToPos = ToPos }
	end

	-- Covers the engines linked into this gearbox too, since engines only check their links while running
	local function CheckAngles(Entity)
		local Warn = ACF.MaxDriveshaftAngle * ANGLE_MARGIN
		local Bent

		for Engine in pairs(Entity.Engines) do
			if IsEntityValid(Engine) then
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Entity, Entity.In, Engine, Engine.Out)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Engine, Engine.Out.Pos, Entity, Entity.In.Pos)
				end
			end
		end

		for _, Links in ipairs({ Entity:ACF_GetUserVar("GearboxOut"), Entity:ACF_GetUserVar("Wheels") }) do
			for Ent, Link in pairs(Links) do
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Entity, Link:GetOrigin(), Ent, Ent.In and Ent.In.Pos or Vector())
				end
			end
		end

		Entity:SetRequirement("driveshaft_angle", not Bent, Bent and { Links = Bent, Limit = ACF.MaxDriveshaftAngle })
	end

	local LOAD_MIN_TICKS = 30 -- Driven ticks needed since the last check before the load can be judged
	local LOAD_CAPPED    = 0.5 -- Share of those ticks spent at the torque rating that counts as overloaded

	-- Only judged after enough driving, so the hint stays up while the vehicle sits still and the owner reads it
	local function CheckLoad(Entity)
		local Ticks, Capped = Entity.LoadTicks or 0, Entity.CappedTicks or 0

		Entity.LoadTicks, Entity.CappedTicks = 0, 0

		if Ticks < LOAD_MIN_TICKS then return end

		local Share = Capped / Ticks

		ACF.Hints.Set(Entity, "gearbox_overloaded", Share >= LOAD_CAPPED, {
			Percent = math.floor(Share * 10) * 10,
			Rating  = math.Round(Entity.MaxTorque * ACF.TorqueMult),
		})
	end

	function ENT:ACF_PostSpawn()
		timer.Create("ACF Gearbox Clock " .. self:EntIndex(), 3, 0, function()
			if IsEntityValid(self) then
				CheckRopes(self, "GearboxOut")
				CheckRopes(self, "Wheels")
				CheckWheels(self)
				CheckAngles(self)
				CheckLoad(self)
				self:UpdateLinkHints()
			else
				timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
			end
		end)
	end

	function ENT:UpdateLinkHints()
		ACF.Hints.Set(self, "gearbox_no_input", not (next(self.Engines) or next(self.GearboxIn)))
		ACF.Hints.Set(self, "gearbox_no_output", not (next(self:ACF_GetUserVar("Wheels")) or next(self:ACF_GetUserVar("GearboxOut")) or next(self:ACF_GetUserVar("Effectors"))))
	end
end ----------------------------------------------------
