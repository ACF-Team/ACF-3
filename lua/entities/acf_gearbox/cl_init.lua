local ACF		= ACF
local Queued	= {}

include("shared.lua")

function ENT:Update()
	self.HitBoxes = ACF.GetHitboxes(self:GetModel(), self:GetScale())
end

function ENT:OnResized()
	self.HitBoxes = ACF.GetHitboxes(self:GetModel(), self:GetScale())
end

do	-- NET SURFER 2.0
	net.Receive("ACF_InvalidateGearboxInfo", function()
		local Gearbox	= ACF.ReadEntity()

		if not Gearbox then return end

		Gearbox.HasData	= false
	end)

	net.Receive("ACF_RequestGearboxInfo", function()
		local Gearbox	= ACF.ReadEntity()

		if not Gearbox then return end

		local OutLPos	= net.ReadVector()
		local OutRPos	= net.ReadVector()
		local OutL		= {}
		local OutR		= {}
		local OutLLen	= net.ReadUInt(6)
		local OutRLen	= net.ReadUInt(6)

		if OutLLen > 0 then
			for I = 1, OutLLen do
				OutL[I] = net.ReadUInt(MAX_EDICT_BITS)
			end
		end

		if OutRLen > 0 then
			for I = 1, OutRLen do
				OutR[I] = net.ReadUInt(MAX_EDICT_BITS)
			end
		end

		local OutLEnts	= {}
		local OutREnts	= {}

		for _, E in ipairs(OutL) do
			local Ent = Entity(E)

			if IsValid(Ent) then
				local Pos = Vector()

				if Ent:GetClass() == "acf_gearbox" then
					Pos = Ent:WorldToLocal(Ent:GetAttachment(Ent:LookupAttachment("input")).Pos)
				end

				OutLEnts[#OutLEnts + 1] = {Ent = Ent, Pos = Pos}
			end
		end

		for _, E in ipairs(OutR) do
			local Ent = Entity(E)

			if IsValid(Ent) then
				local Pos = Vector()

				if Ent:GetClass() == "acf_gearbox" then
					Pos = Ent:WorldToLocal(Ent:GetAttachment(Ent:LookupAttachment("input")).Pos)
				end

				OutREnts[#OutREnts + 1] = {Ent = Ent, Pos = Pos}
			end
		end

		Gearbox.OutputsL	= OutLEnts
		Gearbox.OutputsR	= OutREnts

		Gearbox.OutL	= OutLPos
		Gearbox.OutR	= OutRPos

		Gearbox.HasData	= true

		Queued[Gearbox]	= nil
	end)

	function ENT:RequestGearboxInfo()
		if Queued[self] then return end

		Queued[self]	= true

		timer.Simple(5, function() Queued[self] = nil end)

		net.Start("ACF_RequestGearboxInfo")
			ACF.WriteEntity(self)
		net.SendToServer()
	end
end

do	-- Overlay
	--- @return table<entity, boolean>? # What the info bubble should stay beside
	function ENT:DrawOverlay()
		ACF.Mobility.Visualizer.Show(self)

		return ACF.Mobility.Visualizer.GetParts(self)
	end
end

do -- Rendering mobility links
	local RopesCvar = GetConVar("acf_mobilityropelinks")
	local RopeMat = Material("cable/cable2")
	local RopeColor = Color(127, 127, 127)

	-- A hidden entity isn't networked, so where it was last seen is all that is known of it
	local function IsVisible(Entity)
		return IsValid(Entity) and not Entity:IsDormant() and not Entity:GetNoDraw()
	end

	function ENT:Draw()
		self.BaseClass.Draw(self)

		if RopesCvar:GetBool() then
			self:DrawRopes({self = true}, true)
		end
	end

	function ENT:DrawRopes(Rendered)
		if Rendered[self] then return end

		local SelfTbl = self:GetTable()

		render.SetMaterial(RopeMat)
		Rendered[self] = true

		if not SelfTbl.HasData then
			self:RequestGearboxInfo()
			return
		end

		local LeftPos	= self:LocalToWorld(SelfTbl.OutL)
		local RightPos	= self:LocalToWorld(SelfTbl.OutR)

		for _, T in ipairs(SelfTbl.OutputsL) do
			local E = T.Ent

			if IsVisible(E) then
				local Pos = E:LocalToWorld(T.Pos)
				render.DrawBeam(LeftPos, Pos, 1.5, 0, 0, RopeColor)
			end
		end

		for _, T in ipairs(SelfTbl.OutputsR) do
			local E = T.Ent

			if IsVisible(E) then
				local Pos = E:LocalToWorld(T.Pos)
				render.DrawBeam(RightPos, Pos, 1.5, 0, 0, RopeColor)
			end
		end
	end
end