local ACF         	 = ACF
local Mobility    	 = ACF.Mobility
local MobilityObj 	 = Mobility.Objects
local Drivetrain  	 = Mobility.Drivetrain
local Ports       	 = Mobility.Ports
local MaxDistance 	 = ACF.MobilityLinkDistance * ACF.MobilityLinkDistance
local ANGLE_MARGIN   = 0.8 -- Share of the driveshaft angle limit past which a link is about to break

local IsEntityValid  = ACF.Optimizations.IsEntityValid

do -- Linking ------------------------------------------
	local function GenerateLinkTable(Entity, Target)
		local InPos = Target.In and Target.In.Pos or Vector()
		local InPosWorld = Target:LocalToWorld(InPos)
		local Side, Plane = Ports.GetSide(Entity, InPosWorld)
		local OutPos = Plane.Pos

		local OutPosWorld = Entity:LocalToWorld(OutPos)
		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Target.In, Entity, Plane)
		if Excessive then
			Mobility.LinkFailure.Angle(Entity, Plane, Target, Target.In, Angle)

			return nil, Angle
		end

		local Link	= MobilityObj.Link(Entity, Target)

		Link:SetOrigin(OutPos)
		Link:SetTargetPos(InPos)
		Link.OutDirection = Plane.Dir
		Link.Side = Side
		Link.RopeLen = (OutPosWorld - InPosWorld):Length()

		return Link, Angle
	end

	local function LinkWheel(Gearbox, Wheel)
		if Gearbox:ACF_GetUserVar("Wheels")[Wheel] then return false, "This wheel is already linked to this gearbox!" end
		if Gearbox:GetPos():DistToSqr(Wheel:GetPos()) > MaxDistance then
			Mobility.LinkFailure.Distance(Gearbox, Wheel)

			return false, "This wheel is too far away from this gearbox!"
		end

		local Link, DriveshaftAngle = GenerateLinkTable(Gearbox, Wheel)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(DriveshaftAngle) .. " deg)" end

		Gearbox:ACF_GetUserVar("Wheels")[Wheel] = Link
		if not Wheel.ACF_Gearboxes then Wheel.ACF_Gearboxes = {} end
		Wheel.ACF_Gearboxes[Gearbox] = Link

		Wheel:CallOnRemove("ACF_GearboxUnlink" .. Gearbox:EntIndex(), function()
			if IsEntityValid(Gearbox) then
				Gearbox:Unlink(Wheel)
			end
		end)

		Mobility.BrokenLinks.Clear(Gearbox, Wheel)

		ACF.UpdateWheelAxes(Wheel)
		Drivetrain.Invalidate(Gearbox)

		Gearbox:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return Drivetrain.ConfirmLink(Gearbox, Wheel, "Wheel linked successfully!")
	end

	-- The gearbox picked first drives the other, from its output into the other's input
	local function LinkGearbox(Gearbox, Target)
		if Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target:ACF_GetUserVar("GearboxOut")[Gearbox] then
			return false, "These gearboxes are already linked to each other!"
		end
		if Gearbox:GetPos():DistToSqr(Target:GetPos()) > MaxDistance then
			Mobility.LinkFailure.Distance(Gearbox, Target)

			return false, "These gearboxes are too far away from each other!"
		end

		local Link, DriveshaftAngle = GenerateLinkTable(Gearbox, Target)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(DriveshaftAngle) .. " deg)" end

		Gearbox:ACF_GetUserVar("GearboxOut")[Target] = Link
		Target.GearboxIn[Gearbox]  = true

		Mobility.BrokenLinks.Clear(Gearbox, Target)
		Drivetrain.Invalidate(Gearbox, Target)

		Gearbox:UpdateLinkHints()
		Target:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return Drivetrain.ConfirmLink(Gearbox, Target,
			("Gearbox linked, the %s drives the %s."):format(Gearbox.Name, Target.Name))
	end

	ACF.RegisterClassLink("acf_gearbox", "prop_physics", LinkWheel)
	ACF.RegisterClassLink("acf_gearbox", "acf_gearbox", LinkGearbox)
	ACF.RegisterClassLink("acf_gearbox", "tire", LinkWheel)
end ----------------------------------------------------

do -- Unlinking ----------------------------------------
	local function UnlinkWheel(Gearbox, Wheel)
		if Gearbox:ACF_GetUserVar("Wheels")[Wheel] then
			local Link = Gearbox:ACF_GetUserVar("Wheels")[Wheel]

			if IsValid(Link.Rope) then
				Link.Rope:Remove()
			end

			Gearbox:ACF_GetUserVar("Wheels")[Wheel] = nil

			-- The axis is derived from this table
			if Wheel.ACF_Gearboxes then Wheel.ACF_Gearboxes[Gearbox] = nil end

			Wheel:RemoveCallOnRemove("ACF_GearboxUnlink" .. Gearbox:EntIndex())

			ACF.UpdateWheelAxes(Wheel)
			Drivetrain.Invalidate(Gearbox)

			Gearbox:UpdateLinkHints()
			Gearbox:InvalidateClientInfo()

			return true, "Wheel unlinked successfully!"
		end

		if Wheel.ACF_Gearboxes and Wheel.ACF_Gearboxes[Gearbox] then
			Wheel.ACF_Gearboxes[Gearbox] = nil
		end

		return false, "This wheel is not linked to this gearbox!"
	end

	local function UnlinkGearbox(Gearbox, Target)
		local GearboxToTarget = Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target.GearboxIn[Gearbox]
		local TargetToGearbox = Target:ACF_GetUserVar("GearboxOut")[Gearbox] or Gearbox.GearboxIn[Target]

		if GearboxToTarget or TargetToGearbox then
			local Link = Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target:ACF_GetUserVar("GearboxOut")[Gearbox]

			if IsValid(Link.Rope) then
				Link.Rope:Remove()
			end

			Gearbox.GearboxIn[Target]  = nil
			Gearbox:ACF_GetUserVar("GearboxOut")[Target] = nil
			Target.GearboxIn[Gearbox]  = nil
			Target:ACF_GetUserVar("GearboxOut")[Gearbox] = nil

			Drivetrain.Invalidate(Gearbox, Target)

			Gearbox:UpdateLinkHints()
			Target:UpdateLinkHints()
			Gearbox:InvalidateClientInfo()

			return true, "Gearbox unlinked successfully!"
		end

		return false, "These gearboxes are not linked to each other!"
	end

	ACF.RegisterClassUnlink("acf_gearbox", "prop_physics", UnlinkWheel)
	ACF.RegisterClassUnlink("acf_gearbox", "acf_gearbox", UnlinkGearbox)
	ACF.RegisterClassUnlink("acf_gearbox", "tire", UnlinkWheel)
end ----------------------------------------------------

do	-- NET SURFER 2.0
	util.AddNetworkString("ACF_RequestGearboxInfo")
	util.AddNetworkString("ACF_InvalidateGearboxInfo")

	function ENT:InvalidateClientInfo()
		net.Start("ACF_InvalidateGearboxInfo")
			ACF.WriteEntity(self)
		net.Broadcast()
	end

	net.Receive("ACF_RequestGearboxInfo", function(_, Ply)
		local Entity = ACF.ReadEntity()

		if IsEntityValid(Entity) and Entity:GetClass() == "acf_gearbox" then
			local Inputs = {}
			local OutputL = {}
			local OutputR = {}
			local In = Entity.In.Pos
			local OutL = Entity.OutL.Pos
			local OutR = Entity.OutR.Pos

			local SingleTargets, CoupleTargets =
				{ Entity.GearboxIn, Entity.Engines },
				{ Entity:ACF_GetUserVar("GearboxOut"), Entity:ACF_GetUserVar("Wheels"), Entity:ACF_GetUserVar("Effectors") }

			for _, Singles in ipairs(SingleTargets) do
				if next(Singles) then
					for E in pairs(Singles) do
						Inputs[#Inputs + 1] = E:EntIndex()
					end
				end
			end

			-- Each output also says whether its shaft is close to the angle limit, so the client can color it
			local Warn = ACF.MaxDriveshaftAngle * ANGLE_MARGIN

			for _, Couples in ipairs(CoupleTargets) do
				if next(Couples) then
					for E, L in pairs(Couples) do
						local _, Angle = ACF.IsDriveshaftAngleExcessive(E, E.In, L)
						local Output   = { Index = E:EntIndex(), Bent = Angle > Warn }

						if L.Side == 0 then
							OutputL[#OutputL + 1] = Output
						else
							OutputR[#OutputR + 1] = Output
						end
					end
				end
			end

			net.Start("ACF_RequestGearboxInfo")
				ACF.WriteEntity(Entity)

				net.WriteVector(In)
				net.WriteVector(OutL)
				net.WriteVector(OutR)

				net.WriteUInt(#Inputs, 6)
				net.WriteUInt(#OutputL, 6)
				net.WriteUInt(#OutputR, 6)

				if next(Inputs) then
					for _, E in ipairs(Inputs) do
						net.WriteUInt(E, MAX_EDICT_BITS)
					end
				end

				if next(OutputL) then
					for _, Output in ipairs(OutputL) do
						net.WriteUInt(Output.Index, MAX_EDICT_BITS)
						net.WriteBool(Output.Bent)
					end
				end

				if next(OutputR) then
					for _, Output in ipairs(OutputR) do
						net.WriteUInt(Output.Index, MAX_EDICT_BITS)
						net.WriteBool(Output.Bent)
					end
				end

				local Hints = Entity.ACF_Hints

				local Sizing = Hints and (Hints.gearbox_undersized or Hints.gearbox_undersized_max)

				net.WriteBool(Sizing ~= nil)
			net.Send(Ply)
		end
	end)
end

do -- Link interface -------------------------------------
	--- Every engine and gearbox linked to it, whichever way the drive runs. An engine answers the same.
	--- @return table ... # Sets keyed by entity
	function ENT:GetDrivetrainLinks()
		return self.Engines, self.GearboxIn, self.ACF_LiveData.GearboxOut
	end

	--- @return table # The gearboxes it drives, each to its link
	function ENT:GetDrivenGearboxes()
		return self.ACF_LiveData.GearboxOut
	end

	--- @return table # The wheels it drives, each to its link
	function ENT:GetDrivenWheels()
		return self.ACF_LiveData.Wheels
	end

	--- @return table # The effectors it drives, each to its link
	function ENT:GetDrivenEffectors()
		return self.ACF_LiveData.Effectors
	end

	local function CountSide(Links, Side)
		local Count = 0

		for _, Link in pairs(Links) do
			if not Side or Link.Side == Side then Count = Count + 1 end
		end

		return Count
	end

	--- @param Side number? # 0 left or 1 right, both without it
	--- @return number # How many wheels, gearboxes and effectors it drives there
	function ENT:CountOutputs(Side)
		return CountSide(self:GetDrivenWheels(), Side) + CountSide(self:GetDrivenGearboxes(), Side)
			+ CountSide(self:GetDrivenEffectors(), Side)
	end

	--- What its positive torque turns a wheel about, which all its wheels share.
	--- @return vector
	function ENT:GetDriveDir()
		return self:GetRight()
	end

	ACF.RegisterLinkSource("acf_gearbox", "GearboxIn")
	ACF.RegisterLinkSource("acf_gearbox", "GearboxOut", nil, true)
	ACF.RegisterLinkSource("acf_gearbox", "Engines")
	ACF.RegisterLinkSource("acf_gearbox", "Wheels", nil, true)
end ----------------------------------------------------
