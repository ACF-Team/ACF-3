local ACF           = ACF
local Mobility      = ACF.Mobility
local MobilityObj   = Mobility.Objects
local MaxDistance   = ACF.MobilityLinkDistance * ACF.MobilityLinkDistance
local IsEntityValid = ACF.Optimizations.IsEntityValid
local Utilities     = ACF.Utilities
local BrokenLinks   = Mobility.BrokenLinks
local Notify        = Utilities.Notify
local Round         = math.Round

--===============================================================================================--
-- Engine class setup
--===============================================================================================--
do
	local function TooFar(Engine, Target)
		if Engine:GetPos():DistToSqr(Target:GetPos()) <= MaxDistance then return false end

		Mobility.LinkFailure.Distance(Engine, Target)

		return true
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

	ACF.RegisterClassLink("acf_engine", "acf_fueltank", LinkFuelTank)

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

	ACF.RegisterClassLink("acf_engine", "acf_gearbox", function(Engine, Target)
		if Engine:ACF_GetUserVar("Gearboxes")[Target] then return false, "This engine is already linked to this gearbox." end
		if Engine:GetPos():DistToSqr(Target:GetPos()) > MaxDistance then
			Mobility.LinkFailure.Distance(Engine, Target)

			return false, "This gearbox is too far away from this engine!"
		end

		-- make sure the angle is not excessive
		local InPos = Target:LocalToWorld(Target.In.Pos)
		local OutPos = Engine:LocalToWorld(Engine.Out.Pos)
		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Target.In, Engine, Engine.Out)

		if Excessive then
			Mobility.LinkFailure.Angle(Engine, Engine.Out, Target, Target.In, Angle)

			return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(Angle) .. " deg)"
		end

		local Link = MobilityObj.Link(Engine, Target)

		Link:SetOrigin(Engine.Out)
		Link:SetTargetPos(Target.In)

		Link.RopeLen = (OutPos - InPos):Length()

		Engine:ACF_GetUserVar("Gearboxes")[Target] = Link
		Target.Engines[Engine]   = true

		Mobility.BrokenLinks.Clear(Engine, Target)

		Engine:UpdateLinkHints()
		Target:UpdateLinkHints()
		Engine:UpdateOverlay()
		Target:UpdateOverlay()

		Engine:InvalidateClientInfo()

		return true, "Engine linked successfully!"
	end)

	ACF.RegisterClassUnlink("acf_engine", "acf_gearbox", function(Engine, Target)
		if not Engine:ACF_GetUserVar("Gearboxes")[Target] then
			return false, "This engine is not linked to this gearbox."
		end

		local Rope = Engine:ACF_GetUserVar("Gearboxes")[Target].Rope

		if IsValid(Rope) then Rope:Remove() end

		Engine:ACF_GetUserVar("Gearboxes")[Target] = nil
		Target.Engines[Engine]	 = nil

		Engine:UpdateLinkHints()
		Target:UpdateLinkHints()
		Engine:UpdateOverlay()
		Target:UpdateOverlay()

		Engine:InvalidateClientInfo()

		return true, "Engine unlinked successfully!"
	end)
end

local function BreakLink(Engine, Gearbox, Reason)
	Engine:Unlink(Gearbox)
	BrokenLinks.Add(Engine, Gearbox, Reason, Engine.Out.Pos, Gearbox.In.Pos)
	Notify.EntityWarning(Engine, "Engine to Gearbox connection broken", Reason .. "!", ACF.Diagnostics.Get("link_broken").Ponder)
end

function ENT.CheckLinks(Engine)
	for Ent, Link in pairs(Engine:ACF_GetUserVar("Gearboxes")) do
		local OutPos = Engine:LocalToWorld(Engine.Out.Pos)
		local InPos = Ent:LocalToWorld(Ent.In.Pos)

		-- make sure it is not stretched too far
		if OutPos:Distance(InPos) > Link.RopeLen * 1.5 then
			BreakLink(Engine, Ent, "Excessive distance")
			continue
		end

		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Engine, Engine.Out)

		if Excessive then
			BreakLink(Engine, Ent, "Excessive driveshaft angle (" .. Round(Angle) .. " of " .. ACF.MaxDriveshaftAngle .. " deg)")
		end
	end

	local EnginePos = Engine:GetPos()

	for Tank in pairs(Engine.ACF_LiveData.FuelTanks) do
		if EnginePos:DistToSqr(Tank:GetPos()) > MaxDistance then
			Engine:Unlink(Tank)
			BrokenLinks.Add(Engine, Tank, "Excessive distance", Vector(), Vector())
			Notify.EntityWarning(Engine, "Fuel link broken", "Excessive distance.",
				ACF.Diagnostics.Get("link_broken").Ponder)
		end
	end
end

function ENT:UpdateLinkHints()
	ACF.Hints.Set(self, "engine_no_gearbox", not next(self:ACF_GetUserVar("Gearboxes")))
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
			local Outputs    = {}
			local FuelTanks  = {}
			local Driveshaft = Entity.Out.Pos

			if next(Entity:ACF_GetUserVar("Gearboxes")) then
				for E in pairs(Entity:ACF_GetUserVar("Gearboxes")) do
					Outputs[#Outputs + 1] = E:EntIndex()
				end
			end

			for E in pairs(Entity.ACF_LiveData.FuelTanks) do FuelTanks[#FuelTanks + 1] = E:EntIndex() end

			net.Start("ACF_RequestEngineInfo")
				ACF.WriteEntity(Entity)
				net.WriteVector(Driveshaft)
				net.WriteUInt(#Outputs, 6)
				net.WriteUInt(#FuelTanks, 6)

				if next(Outputs) then
					for _, E in ipairs(Outputs) do
						net.WriteUInt(E, MAX_EDICT_BITS)
					end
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
