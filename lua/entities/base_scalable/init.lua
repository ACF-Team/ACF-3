DEFINE_BASECLASS("base_wire_entity") -- Required to get the local BaseClass

AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

util.AddNetworkString "ACF_Scalable_Entity"

local ACF     = ACF
local Contraption	= ACF.Contraption

function ENT:GetOriginalSize()
	local Data = self.ScaleData

	return Data:GetSize()
end

local function TransmitScaleInfo(Entity, To)
	local Data  = Entity.ScaleData
	local Scale = Entity:GetScale()

	net.Start("ACF_Scalable_Entity")
	net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
	net.WriteFloat(Scale[1])
	net.WriteFloat(Scale[2])
	net.WriteFloat(Scale[3])
	if Entity.ACF_MassCenterOverride then
		net.WriteBool(true)
		net.WriteFloat(Entity.ACF_MassCenterOverride[1])
		net.WriteFloat(Entity.ACF_MassCenterOverride[2])
		net.WriteFloat(Entity.ACF_MassCenterOverride[3])
	else
		net.WriteBool(false)
	end

	net.WriteString(Data.Type)
	net.WriteString(Data.Path)

	if To then net.Send(To) else net.Broadcast() end
end

function ENT:TransmitScaleInfo(To)
	TransmitScaleInfo(self, To)
end

net.Receive("ACF_Scalable_Entity", function(_, Player)
	local Entity = ents.GetByIndex(net.ReadUInt(MAX_EDICT_BITS))

	if IsValid(Entity) and Entity.IsScalable then
		TransmitScaleInfo(Entity, Player)
	end
end)

do -- Size and scale setter methods
	local function ApplyScale(Entity, Scale)
		local Mesh = Entity:GetScaledMesh(Scale)

		local Constraints = table.Copy(constraint.GetTable(Entity))

		Entity:PhysicsInitMultiConvex(Mesh, nil, Entity.ACF_MassCenterOverride or nil)
		Entity:SetMoveType(MOVETYPE_VPHYSICS)
		Entity:SetSolid(SOLID_VPHYSICS)
		Entity:EnableCustomCollisions(true)
		Entity:DrawShadow(false)

		local PhysObj = Entity:GetPhysicsObject()

		if IsValid(PhysObj) then
			PhysObj:EnableMotion(false)
		end

		for _, Con in ipairs(Constraints) do
			local Factory = duplicator.ConstraintType[Con.Type]
			if not Factory then continue end

			if IsValid(Con.Constraint) then
				Con.Constraint:Remove()
			end

			-- MARCH: This kinda sucks, but its the only way I can think of to preserve constraints across changes to scale.
			-- The timer.simple here will probably make things unhappy if they're unfrozen...
			-- but without it, this doesnt even work. Very hacky, not happy with it, but whatever
			local Args = {}
			for i, Key in ipairs(Factory.Args) do Args[i] = Con[Key] end
			Factory.Func(unpack(Args, 1, #Factory.Args))
			timer.Simple(0, function() Factory.Func(unpack(Args, 1, #Factory.Args)) end)
		end

		return PhysObj
	end

	local function ResizeEntity(Entity, Scale)
		if Entity.Scale == Scale then return end
		local Data     = Entity.ScaleData
		local PhysObj  = ApplyScale(Entity, Scale)
		local Size     = Data:GetSize(Scale)

		Entity.Size  = Size
		Entity.Scale = Scale

		TransmitScaleInfo(Entity)

		if IsValid(PhysObj) then
			if Entity.OnResized then Entity:OnResized(Size, Scale) end

			hook.Run("ACF_OnResizeEntity", Entity, PhysObj, Size, Scale)
		end

		return true
	end

	function ENT:SetSize(Size)
		if not isvector(Size) then return false end

		local Base  = self:GetOriginalSize()
		local Scale = Vector(1 / Base.x, 1 / Base.y, 1 / Base.z) * Size

		return ResizeEntity(self, Scale)
	end

	function ENT:SetScale(Scale)
		if isnumber(Scale) then
			Scale = Vector(Scale, Scale, Scale)
		elseif not isvector(Scale) then
			return false
		end

		return ResizeEntity(self, Scale)
	end

	-- For when GetScaledMesh changes without the scale doing so
	function ENT:RebuildScaledPhysics()
		if not self.Scale then return end

		local Old     = self:GetPhysicsObject()
		local Moving  = IsValid(Old) and Old:IsMotionEnabled()
		local PhysObj = ApplyScale(self, self.Scale)

		-- Unlike a resize from the menu, nobody asked for this one, so don't leave it frozen
		if Moving and IsValid(PhysObj) then
			PhysObj:EnableMotion(true)
			PhysObj:Wake()
		end
	end
end

function ENT:SetScaledModel(Model)
	if not self.ACF then self.ACF = {} end
	Contraption.SetModel(self, Model)

	local Data = self.ScaleData
	if Model and (Data.Type ~= "Model" or Data.Path ~= Model) then
		self:SetScaleData("Model", Model)
		self:Restore()
	end
end

do -- AdvDupe2 duped parented ammo workaround
	-- Duped parented scalable entities were uncapable of spawning on the correct position
	-- That's why they're parented AFTER the dupe is done pasting
	-- Only applies for Advanced Duplicator 2

	function ENT:OnDuplicated(EntTable)
		local DupeInfo = EntTable.BuildDupeInfo

		if DupeInfo and DupeInfo.DupeParentID then
			self.ParentIndex = DupeInfo.DupeParentID

			DupeInfo.DupeParentID = nil
		end

		BaseClass.OnDuplicated(self, EntTable)
	end

	function ENT:PostEntityPaste(Player, Ent, CreatedEntities)
		if self.ParentIndex then
			self.ParentEnt = CreatedEntities[self.ParentIndex]
			self.ParentIndex = nil
		end

		BaseClass.PostEntityPaste(self, Player, Ent, CreatedEntities)
	end

	hook.Add("AdvDupe_FinishPasting", "ACF Parented Scalable Ent Fix", function(DupeInfo)
		local Dupe      = unpack(DupeInfo, 1, 1)
		local Player    = Dupe.Player
		local CanParent = not IsValid(Player) or tobool(Player:GetInfo("advdupe2_paste_parents"))

		if not CanParent then return end

		for _, Entity in pairs(Dupe.CreatedEntities) do
			if not Entity.IsScalable then continue end
			if not Entity.ParentEnt then continue end

			Entity:SetParent(Entity.ParentEnt)

			Entity.ParentEnt = nil
		end
	end)
end
