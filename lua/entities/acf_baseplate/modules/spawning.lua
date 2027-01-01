local ACF      		= ACF
local Notify        = ACF.Utilities.Notify
local Con = ACF.Contraption

function ENT:ACF_PostUpdateEntityData()
	self.BaseplateSize = Vector(self:ACF_GetUserVar("Length"), self:ACF_GetUserVar("Width"), self:ACF_GetUserVar("Thickness"))

	-- Resizing makes a new physics object, which would lose the weight set by the player
	local Mass = self:GetPhysicsObject():GetMass()
	self:SetSize(self.BaseplateSize)
	self:GetPhysicsObject():SetMass(Mass)
	Con.ClearEntityDamping(self) -- The new physics object starts with damping and drag

	local BPTypeInst = self:ACF_GetUserVar("BaseplateType")
	if BPTypeInst and BPTypeInst.OnInitialize then
		BPTypeInst:OnInitialize(self)
	end
end

function ENT:ACF_PreSpawn()
	self:SetScaledModel("models/holograms/cube.mdl")
	self:SetMaterial("hunter/myplastic")
end

function ENT:ACF_PostSpawn(Owner, _, _, ClientData)
	local EntMods = ACF.DupeTable(ClientData.EntityMods)
	if EntMods.mass then
		ACF.Contraption.SetMass(self, self.ACF.Mass or 1)
	else
		ACF.Contraption.SetMass(self, 1000)
		duplicator.StoreEntityModifier(self, "mass", { Mass = 1000 })
	end

	-- Add seat support for baseplates
	if not self:ACF_GetUserVar "AlreadyHasSeat" then
		local Pod = ACF.GenerateLuaSeat(self, Owner, self:GetPos(), self:GetAngles(), self:GetModel(), true)
		if IsValid(Pod) then
			self:ConfigureLuaSeat(Pod, Owner)
		end
	end

	hook.Add("PhysgunPickup", "ACFBaseplatePickup" .. self:EntIndex(), function( _, ent )
		local Contraption = ent:CFW_GetContraption()
		if Contraption ~= nil then
			Contraption.IsPickedUp = true
		end
	end)

	hook.Add("PhysgunDrop", "ACFBaseplateDrop" .. self:EntIndex(), function( _, ent )
		local Contraption = ent:CFW_GetContraption()
		if Contraption ~= nil then
			Contraption.IsPickedUp = false
		end
	end)

	local Baseplate = self
	timer.Create("ACFPhysicalChecks" .. self:EntIndex(), 3, 0, function()
		-- Only some baseplate types react to collisions, and sorting the contraption's parts for the rest
		-- finds nothing to do
		local BPTypeInst = IsValid(Baseplate) and Baseplate:ACF_GetUserVar("BaseplateType")
		if not BPTypeInst or not BPTypeInst.PhysicsCollide then return end

		-- Only the baseplate and its linked wheels count for crashes, not props welded near them
		local Physical, _, _ = Con.GetEnts(Baseplate, true)
		for Ent in pairs(Physical) do
			if not IsValid(Ent) then continue end
			if Ent.ACF_ReplacedPhysicsCollide then continue end
			Ent.PhysicsCollide = function(_, Data)
				local Current = IsValid(Baseplate) and Baseplate:ACF_GetUserVar("BaseplateType")
				if Current and Current.PhysicsCollide then
					Current:PhysicsCollide(Ent, Data)
				end
			end
			Ent.ACF_ReplacedPhysicsCollide = true
		end
	end)

	timer.Create("ACF Baseplate Estimate " .. self:EntIndex(), 3, 0, function()
		if IsValid(Baseplate) then Baseplate:UpdateVehicleEstimate() end
	end)

	self:CallOnRemove("ACF_RemovePickupHooks", function()
		hook.Remove("PhysgunPickup", "ACFBaseplatePickup" .. self:EntIndex())
		hook.Remove("PhysgunDrop", "ACFBaseplateDrop" .. self:EntIndex())
		timer.Remove("ACFPhysicalChecks" .. self:EntIndex())
		timer.Remove("ACF Baseplate Estimate " .. self:EntIndex())
	end)

	ACF.AugmentedTimer(function(cfg) self:UpdateDriverMod(cfg) end, function() return IsValid(self) end, nil, {MinTime = 0.1, MaxTime = 0.25})
	ACF.AugmentedTimer(function(cfg) self:EnforceLooped(cfg) end, function() return IsValid(self) end, nil, {MinTime = 0.1, MaxTime = 0.25})
	ACF.ActiveBaseplatesTable[self] = true
	table.insert(ACF.ActiveBaseplatesArray, self)

	self:SetLagCompensated(ACF.BaseplateLagCompensation) -- See ACF.SetBaseplateLagCompensation

	self:CallOnRemove("ACF_RemoveBaseplateTableIndex", function(ent)
		ACF.ActiveBaseplatesTable[ent] = nil
		table.RemoveByValue(ACF.ActiveBaseplatesArray, ent)
	end)

	-- Deferred a tick so the seat/etc have joined the contraption first. Not kept up to date after.
	timer.Simple(0, function()
		if not IsValid(self) then return end

		local Contraption = self:CFW_GetContraption()
		if Contraption then
			Contraption.ACF_Cost = ACF.Contraption.CostSystem.CalcCostsFromContraption(Contraption)
		end
	end)
end

function ENT:PostEntityPaste(_, _, CreatedEntities)
	Con.ClearPastedDamping(CreatedEntities)

	if not self:ACF_GetUserVar("AlreadyHasSeat") then return end

	local Owner = self:CPPIGetOwner()
	local Pod   = self:ACF_GetUserVar("Seat")

	if not IsValid(Pod) then
		Notify.EntityWarning(self, "The baseplate pod did not get duplicated correctly", "You may have to relink pod controllers, etc.")
		Pod = ACF.GenerateLuaSeat(self, Owner, self:GetPos(), self:GetAngles(), self:GetModel(), true)
		if not IsValid(Pod) then return end
	end

	self:ConfigureLuaSeat(Pod, Owner)
end

function ENT:ACF_PostMenuSpawn()
	ACF.DropToFloor(self)
	self:SetAngles(self:GetAngles() + Angle(0, -90, 0))
end