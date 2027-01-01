local ACF           = ACF
local Mobility      = ACF.Mobility
local MobilityObj   = Mobility.Objects
local Drivetrain    = Mobility.Drivetrain
local MaxDistance   = ACF.MobilityLinkDistance * ACF.MobilityLinkDistance
local IsEntityValid = ACF.Optimizations.IsEntityValid
local Utilities     = ACF.Utilities
local BrokenLinks   = Mobility.BrokenLinks
local Notify        = Utilities.Notify
local Round         = math.Round

do -- MARK: Linking
	local function TooFar(Engine, Target)
		if Engine:GetPos():DistToSqr(Target:GetPos()) <= MaxDistance then return false end

		Mobility.LinkFailure.Distance(Engine, Target)

		return true
	end

	-- Plane is where the shaft meets the target, nil for a wheel's hub
	local function IsBent(Engine, Target, Plane)
		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Plane, Engine, Engine.Out)

		if not Excessive then return false end

		Mobility.LinkFailure.Angle(Engine, Engine.Out, Target, Plane, Angle)

		return true, "Cannot link due to excessive driveshaft angle! (" .. math.Round(Angle) .. " deg)"
	end

	local function NewLink(Engine, Target, TargetPos)
		local Link = MobilityObj.Link(Engine, Target)

		Link:SetOrigin(Engine.Out.Pos)
		Link:SetTargetPos(TargetPos)

		Link.RopeLen = Engine:LocalToWorld(Engine.Out.Pos):Distance(Target:LocalToWorld(TargetPos))

		return Link
	end

	local function Refresh(Engine, Target)
		Drivetrain.Invalidate(Engine, Target)

		Engine:UpdateLinkHints()
		Engine:UpdateOverlay()
		Engine:InvalidateClientInfo()

		if Target.IsACFEntity then
			Target:UpdateLinkHints()
			Target:UpdateOverlay()
			Target:InvalidateClientInfo()
		end
	end

	-- Always into its input, whichever was picked first
	local function LinkGearbox(Engine, Gearbox)
		local Gearboxes = Engine:ACF_GetUserVar("Gearboxes")

		if Gearboxes[Gearbox] then return false, "This engine is already linked to this gearbox." end
		if TooFar(Engine, Gearbox) then return false, "This gearbox is too far away from this engine!" end

		local Bent, Message = IsBent(Engine, Gearbox, Gearbox.In)

		if Bent then return false, Message end

		Gearboxes[Gearbox]      = NewLink(Engine, Gearbox, Gearbox.In.Pos)
		Gearbox.Engines[Engine] = true

		Mobility.BrokenLinks.Clear(Engine, Gearbox)
		Refresh(Engine, Gearbox)

		return Drivetrain.ConfirmLink(Engine, Gearbox, "Engine linked successfully!")
	end

	-- Two cranks joined end to end turn as one shaft, without a gearbox between them
	local function LinkCrank(Engine, Other)
		local Cranks = Engine:ACF_GetUserVar("Cranks")

		if Cranks[Other] then return false, "These engines are already linked to each other." end
		if TooFar(Engine, Other) then return false, "These engines are too far away from each other!" end

		local Bent, Message = IsBent(Engine, Other, Other.Out)

		if Bent then return false, Message end

		local Link = NewLink(Engine, Other, Other.Out.Pos)

		Cranks[Other] = Link
		Other:ACF_GetUserVar("Cranks")[Engine] = Link

		Mobility.BrokenLinks.Clear(Engine, Other)
		Mobility.BrokenLinks.Clear(Other, Engine) -- Either engine's check may have broken it before
		Refresh(Engine, Other)

		return Drivetrain.ConfirmLink(Engine, Other, "Engines linked, their cranks turn as one.")
	end

	-- A wheel on its crank turns with it, as a hub motor's does
	local function LinkWheel(Engine, Wheel)
		local Wheels = Engine:ACF_GetUserVar("Wheels")

		if Wheels[Wheel] then return false, "This wheel is already linked to this engine!" end
		if TooFar(Engine, Wheel) then return false, "This wheel is too far away from this engine!" end

		local Bent, Message = IsBent(Engine, Wheel)

		if Bent then return false, Message end

		local Link = NewLink(Engine, Wheel, Vector())

		Link.Side = 0

		Wheels[Wheel] = Link

		if not Wheel.ACF_Engines then Wheel.ACF_Engines = {} end
		Wheel.ACF_Engines[Engine] = Link

		Wheel:CallOnRemove("ACF_EngineUnlink" .. Engine:EntIndex(), function()
			if IsEntityValid(Engine) then Engine:Unlink(Wheel) end
		end)

		Mobility.BrokenLinks.Clear(Engine, Wheel)
		ACF.UpdateWheelAxes(Wheel)
		Refresh(Engine, Wheel)

		return Drivetrain.ConfirmLink(Engine, Wheel, "Wheel linked successfully!")
	end

	-- A fuel link carries no torque, so only the fuel and the distance between them matter
	local function LinkFuelTank(Engine, Tank)
		local Tanks = Engine:ACF_GetUserVar("FuelTanks")

		if Tanks[Tank] then return false, "This engine is already linked to this fuel tank!" end
		if not Engine.FuelTypes[Tank.FuelType] then
			return false, "Cannot link because fuel type is incompatible."
		end
		if TooFar(Engine, Tank) then return false, "This fuel tank is too far away from this engine!" end

		Tanks[Tank]          = true
		Tank.Engines[Engine] = true

		Mobility.BrokenLinks.Clear(Engine, Tank)
		Mobility.Fuel.Refresh(Engine)
		Mobility.Fuel.Notify(Tank)

		Engine:UpdateOverlay()
		Engine:InvalidateClientInfo()
		Tank:UpdateOverlay()
		Tank:InvalidateClientInfo()

		return true, "Engine linked successfully!"
	end

	ACF.RegisterClassLink("acf_engine", "acf_gearbox", LinkGearbox)
	ACF.RegisterClassLink("acf_engine", "acf_fueltank", LinkFuelTank)

	ACF.RegisterClassLink("acf_engine", "acf_engine", LinkCrank)
	ACF.RegisterClassLink("acf_engine", "prop_physics", LinkWheel)
	ACF.RegisterClassLink("acf_engine", "tire", LinkWheel)

	ACF.RegisterClassUnlink("acf_engine", "acf_gearbox", function(Engine, Gearbox)
		local Gearboxes = Engine:ACF_GetUserVar("Gearboxes")
		local Link      = Gearboxes[Gearbox]

		if not Link then return false, "This engine is not linked to this gearbox." end

		Gearboxes[Gearbox]      = nil
		Gearbox.Engines[Engine] = nil

		Refresh(Engine, Gearbox)

		return true, "Engine unlinked successfully!"
	end)

	ACF.RegisterClassUnlink("acf_engine", "acf_fueltank", function(Engine, Tank)
		local Tanks = Engine:ACF_GetUserVar("FuelTanks")

		if not Tanks[Tank] then return false, "This engine is not linked to this fuel tank." end

		Tanks[Tank]          = nil
		Tank.Engines[Engine] = nil

		if Engine.FuelTank == Tank then Engine.FuelTank = nil end

		Mobility.Fuel.Refresh(Engine)

		Engine:UpdateOverlay()
		Engine:InvalidateClientInfo()
		Tank:UpdateOverlay()
		Tank:InvalidateClientInfo()

		return true, "Engine unlinked successfully!"
	end)

	ACF.RegisterClassUnlink("acf_engine", "acf_engine", function(Engine, Other)
		local Cranks = Engine:ACF_GetUserVar("Cranks")
		local Link   = Cranks[Other]

		if not Link then return false, "These engines are not linked to each other." end

		Cranks[Other] = nil
		Other:ACF_GetUserVar("Cranks")[Engine] = nil

		Refresh(Engine, Other)

		return true, "Engines unlinked successfully!"
	end)

	local function UnlinkWheel(Engine, Wheel)
		local Wheels = Engine:ACF_GetUserVar("Wheels")
		local Link   = Wheels[Wheel]

		if Wheel.ACF_Engines then Wheel.ACF_Engines[Engine] = nil end
		if not Link then return false, "This wheel is not linked to this engine!" end

		Wheels[Wheel] = nil

		Wheel:RemoveCallOnRemove("ACF_EngineUnlink" .. Engine:EntIndex())

		ACF.UpdateWheelAxes(Wheel)
		Refresh(Engine, Wheel)

		return true, "Wheel unlinked successfully!"
	end

	ACF.RegisterClassUnlink("acf_engine", "prop_physics", UnlinkWheel)
	ACF.RegisterClassUnlink("acf_engine", "tire", UnlinkWheel)
end

local function BreakLink(Engine, Target, Reason, TargetPos)
	Engine:Unlink(Target)
	BrokenLinks.Add(Engine, Target, Reason, Engine.Out.Pos, TargetPos)
	Notify.EntityWarning(Engine, "Engine connection broken", Reason .. ".",
		ACF.Diagnostics.Get("link_broken").Ponder)
end

-- Plane is where the shaft meets the target, nil for a wheel's hub. TargetPos is local to the target.
local function CheckLink(Engine, Target, Link, Plane, TargetPos)
	local OutPos = Engine:LocalToWorld(Engine.Out.Pos)
	local InPos  = Target:LocalToWorld(TargetPos)

	if OutPos:Distance(InPos) > Link.RopeLen * 1.5 then
		return BreakLink(Engine, Target, "Excessive distance", TargetPos)
	end

	local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Plane, Engine, Engine.Out)

	if Excessive then
		local Reason = "Excessive driveshaft angle (" .. Round(Angle) .. " of " .. ACF.MaxDriveshaftAngle .. " deg)"

		BreakLink(Engine, Target, Reason, TargetPos)
	end
end

--- Breaks the links that have moved out of reach or bent too far.
function ENT:CheckLinks()
	local Live = self.ACF_LiveData

	for Ent, Link in pairs(Live.Gearboxes) do CheckLink(self, Ent, Link, Ent.In, Link:GetTargetPos()) end
	-- Both engines share the link, which points at one crank only
	for Ent, Link in pairs(Live.Cranks) do CheckLink(self, Ent, Link, Ent.Out, Ent.Out.Pos) end
	for Ent, Link in pairs(Live.Wheels) do CheckLink(self, Ent, Link, nil, Link:GetTargetPos()) end

	local EnginePos = self:GetPos()

	for Tank in pairs(Live.FuelTanks) do
		if EnginePos:DistToSqr(Tank:GetPos()) > MaxDistance then
			self:Unlink(Tank)
			BrokenLinks.Add(self, Tank, "Excessive distance", Vector(), Vector())
			Notify.EntityWarning(self, "Fuel link broken", "Excessive distance.",
				ACF.Diagnostics.Get("link_broken").Ponder)
		end
	end
end

--- Whether anything takes its torque, through a gearbox or not.
function ENT:HasDrive(SelfTbl)
	SelfTbl = SelfTbl or self:GetTable()

	local Live = SelfTbl.ACF_LiveData

	return next(Live.Gearboxes) or next(Live.Cranks) or next(Live.Wheels) or false
end

--- Every engine and gearbox linked to it, whichever way the drive runs. A gearbox answers the same.
--- @return table ... # Sets keyed by entity
function ENT:GetDrivetrainLinks()
	local Live = self.ACF_LiveData

	return Live.Gearboxes, Live.Cranks
end

--- @return table # The gearboxes it drives, each to its link
function ENT:GetDrivenGearboxes()
	return self.ACF_LiveData.Gearboxes
end

--- @return table # The wheels its crank turns itself, each to its link
function ENT:GetDrivenWheels()
	return self.ACF_LiveData.Wheels
end

--- Its rated torque is what its crank gives, so as a link in a path it loses nothing.
function ENT:GetRatedEfficiency()
	return 1
end

--- Whether it slips under a load that would stall it.
--- @return boolean
function ENT:HasLaunchClutch()
	return self.TypeData.CanStall and self:ACF_GetUserVar("LaunchClutch")
end

--- What its positive torque turns a wheel about: its crank.
--- @return vector
function ENT:GetDriveDir()
	local _, Dir = self.Out:ApplyTo(self)

	return Dir
end

function ENT:UpdateLinkHints()
	ACF.Hints.Set(self, "engine_no_gearbox", not self:HasDrive())
end

do	-- NET SURFER 2.0
	util.AddNetworkString("ACF_RequestEngineInfo")
	util.AddNetworkString("ACF_InvalidateEngineInfo")

	function ENT:InvalidateClientInfo()
		net.Start("ACF_InvalidateEngineInfo")
			ACF.WriteEntity(self)
		net.Broadcast()
	end

	net.Receive("ACF_RequestEngineInfo", function(_, Ply)
		local Entity = ACF.ReadEntity()

		if IsEntityValid(Entity) and Entity:GetClass() == "acf_engine" then
			local Outputs    = {} -- Each as its index and where the shaft meets it, local to it
			local FuelTanks  = {}
			local Driveshaft = Entity.Out.Pos

			local Live = Entity.ACF_LiveData

			for _, Links in ipairs({ Live.Gearboxes, Live.Wheels }) do
				for E, Link in pairs(Links) do
					Outputs[#Outputs + 1] = { E:EntIndex(), Link:GetTargetPos() }
				end
			end

			-- A shared link points at one end only
			for E in pairs(Live.Cranks) do Outputs[#Outputs + 1] = { E:EntIndex(), E.Out.Pos } end

			for E in pairs(Live.FuelTanks) do FuelTanks[#FuelTanks + 1] = E:EntIndex() end

			net.Start("ACF_RequestEngineInfo")
				ACF.WriteEntity(Entity)
				net.WriteVector(Driveshaft)
				net.WriteUInt(#Outputs, 8) -- Wheels and cranks count as outputs too
				net.WriteUInt(#FuelTanks, 6)

				for _, Output in ipairs(Outputs) do
					net.WriteUInt(Output[1], MAX_EDICT_BITS)
					net.WriteVector(Output[2])
				end

				if next(FuelTanks) then
					for _, E in ipairs(FuelTanks) do
						net.WriteUInt(E, MAX_EDICT_BITS)
					end
				end
			net.Send(Ply)
		end
	end)
end
