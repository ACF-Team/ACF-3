DEFINE_BASECLASS("base_wire_entity") -- Required to get the local BaseClass

include("shared.lua")

local Standby = {}

local function RequestEntityScaleInfo(Entity)
	if Standby[Entity] then return end
	Standby[Entity] = true

	net.Start("ACF_Scalable_Entity")
	net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
	net.SendToServer()

	Entity:CallOnRemove("ACF_Scalable_Entity", function()
		Standby[Entity] = nil
	end)
end

function ENT:Initialize()
	BaseClass.Initialize(self)

	self.Initialized = true
end

function ENT:CalcAbsolutePosition() -- Faking sync
	local PhysObj  = self:GetPhysicsObject()
	local Position = self:GetPos()
	local Angles   = self:GetAngles()

	if IsValid(PhysObj) then
		PhysObj:Sleep()
	end

	return Position, Angles
end

function ENT:Think(...)
	if not self.Initialized then
		self:Initialize()
	end

	return BaseClass.Think(self, ...)
end

function ENT:GetOriginalSize()
	local Data = self.ScaleData
	local Size = Data.GetSize and Data:GetSize()

	if not Size then
		if not (Data.Type or Standby[self]) then
			RequestEntityScaleInfo(self)
		end

		return
	end

	return Size
end

do -- Size and scale setter methods
	local function ApplyScale(Entity, Scale)
		local Mesh = Entity:GetScaledMesh(Scale)

		Entity.Matrix = Matrix()
		Entity.Matrix:SetScale(Scale)

		Entity:EnableMatrix("RenderMultiply", Entity.Matrix)
		Entity:PhysicsInitMultiConvex(Mesh, nil, Entity.ACF_MassCenterOverride or nil)
		Entity:EnableCustomCollisions(true)
		Entity:SetRenderBounds(Entity:GetCollisionBounds())
		Entity:DrawShadow(false)

		local PhysObj = Entity:GetPhysicsObject()

		if IsValid(PhysObj) then
			PhysObj:EnableMotion(false)
			PhysObj:Sleep()
		end

		return PhysObj
	end

	local function ResizeEntity(Entity, Scale)
		local Data = Entity.ScaleData

		if not Scale then
			return false
		end

		local PhysObj = ApplyScale(Entity, Scale)
		local Size    = Data:GetSize(Scale)

		Entity.Size  = Size
		Entity.Scale = Scale

		if IsValid(PhysObj) then
			if Entity.OnResized then Entity:OnResized(Size, Scale) end

			hook.Run("ACF_OnResizeEntity", Entity, PhysObj, Size, Scale)
		end

		return true
	end

	function ENT:SetSize(Size)
		if not isvector(Size) then return false end

		local Base  = self:GetOriginalSize()
		local Scale = Base and Vector(1 / Base.x, 1 / Base.y, 1 / Base.z) * Size

		return ResizeEntity(self, Scale)
	end

	function ENT:SetScale(Scale)
		if isnumber(Scale) then
			Scale = Vector(Scale, Scale, Scale)
		elseif not isvector(Scale) then
			return false
		end

		local Base = self:GetOriginalSize()

		return ResizeEntity(self, Base and Scale)
	end

	-- For when GetScaledMesh changes without the scale doing so
	function ENT:RebuildScaledPhysics()
		if not self.Scale then return end

		ApplyScale(self, self.Scale)
	end
end

local function WaitForEntity(EntIndex, Then)
	local Entity = ents.GetByIndex(EntIndex)
	if IsValid(Entity) then Then(Entity) return end

	hook.Add("NetworkEntityCreated", "ACF_WaitingForEntity" .. EntIndex, function(Ent)
		if Ent:EntIndex() ~= EntIndex then return end

		hook.Remove("OnEntityCreated", "ACF_WaitingForEntity" .. EntIndex)
		Then(Ent)
	end)
end

net.Receive("ACF_Scalable_Entity", function()
	local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
	local Scale = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
	local MassCenterOverride = net.ReadBool() and Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
	local Type  = net.ReadString()
	local Path  = net.ReadString()

	WaitForEntity(EntIndex, function(Entity)
		hook.Add("RenderScene", "ACF_RunThisASAP" .. EntIndex, function()
			hook.Remove("RenderScene", "ACF_RunThisASAP" .. EntIndex)
			if not IsValid(Entity) then return end
			if not Entity.IsScalable then return end

			Entity.ACF_MassCenterOverride = MassCenterOverride
			Entity:SetScaleData(Type, Path)
			if not Entity:SetScale(Scale) then
				Entity.SavedScale = Scale
			end
		end)
	end)
end)

do -- Dealing with visual clip's bullshit
	local EntMeta = FindMetaTable("Entity")

	function ENT:EnableMatrix(Type, Value, ...)
		if Type == "RenderMultiply" and self.Matrix then
			local Current = self.Matrix:GetScale()
			local Scale   = Value:GetScale()

			-- Visual clip provides a scale of 0, 0, 0
			-- So we just update it with our actual scale
			if Current ~= Scale then
				Value:SetScale(Current)
			end
		end

		return EntMeta.EnableMatrix(self, Type, Value, ...)
	end

	function ENT:DisableMatrix(Type, ...)
		if Type == "RenderMultiply" and self.Matrix then
			-- Visual clip will attempt to disable the matrix
			-- We don't want that to happen with scalable entities
			self:EnableMatrix(Type, self.Matrix)

			return
		end

		return EntMeta.DisableMatrix(self, Type, ...)
	end
end

do -- Scalable entity related hooks
	-- NOTE: Someone reported this could maybe be causing crashes. Please confirm.
	hook.Add("PhysgunPickup", "Scalable Entity Physgun", function(_, Entity)
		if Entity.IsScalable then return false end
	end)

	hook.Add("NetworkEntityCreated", "Scalable Entity Full Update", function(Entity)
		if not Entity.IsScalable then return end

		-- Instantly requesting ScaleData and Scale
		if not Standby[Entity] then
			RequestEntityScaleInfo(Entity)
		end

		if Entity.OnFullUpdate then Entity:OnFullUpdate() end
	end)
end
