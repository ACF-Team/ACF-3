DEFINE_BASECLASS("base_wire_entity")

ENT.PrintName      = "Base Scalable Entity"
ENT.WireDebugName  = "Base Scalable Entity"
ENT.Contact        = "Don't"
ENT.IsScalable     = true
ENT.ACF_IsBaseClass = true
ENT.ScaleData      = { Type = false, Path = false }
ENT.IsACFEntity    = true
ENT.ACF_PreventArmoring = true

function ENT:SetScaleData(Type, Path)
	local Data = self.ScaleData

	Data.Type    = Type
	Data.Path    = Path
	Data.GetMesh = self["Get" .. Type .. "Mesh"]
	Data.GetSize = self["Get" .. Type .. "Size"]
end

function ENT:GetSize()
	local Size = self.Size

	if Size then
		return Vector(Size)
	end
end

function ENT:GetScale()
	local Scale = self.Scale

	if Scale then
		return Vector(Scale)
	end
end

function ENT:Restore()
	self:SetScale(self:GetScale())
end

-- The physics mesh at Scale, which subtypes may alter (e.g. clip)
function ENT:GetScaledMesh(Scale)
	local Data = self.ScaleData

	return Data:GetMesh(Scale)
end

do -- Model-based scalable entity methods
	local ModelData = ACF.ModelData

	function ENT.GetModelMesh(Data, Scale)
		return ModelData.GetModelMesh(Data.Path, Scale)
	end

	function ENT.GetModelSize(Data, Scale)
		return ModelData.GetModelSize(Data.Path, Scale)
	end
end

-- Dirty, dirty hacking to prevent other addons initializing physics the wrong way
-- Required for stuff like Proper Clipping resetting the physics object when clearing out physclips
do
	local EntMeta = FindMetaTable("Entity")

	function ENT:PhysicsInit(Solid, MassCenter, Bypass, ...)
		if Bypass then
			return EntMeta.PhysicsInit(self, Solid, MassCenter, Bypass, ...)
		end

		local Init = self.FirstInit

		if not Init then
			self.FirstInit = true
		end

		if Init or CLIENT then
			self:Restore()

			return true
		end
	end
end
