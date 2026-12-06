DEFINE_BASECLASS("acf_container")

ENT.ACF_Limit = 32

ACF.Entities.AutoRegister(2026091001, function()
	MENU_FIELD("ACF.FuelTypes.FuelType", "FuelType",  {Title = "#acf.menu.fields.acf_fueltank.fuel_type", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.FuelTypes.Petrol"})
	MENU_FIELD("Number",                 "FuelSizeX", {Title = "#acf.menu.fields.acf_fueltank.fuel_size_x", Min = ACF.ContainerMinSize or 6, Max = ACF.ContainerMaxSize or 96, Default = 24, Decimals = 0})
	MENU_FIELD("Number",                 "FuelSizeY", {Title = "#acf.menu.fields.acf_fueltank.fuel_size_y", Min = ACF.ContainerMinSize or 6, Max = ACF.ContainerMaxSize or 96, Default = 24, Decimals = 0})
	MENU_FIELD("Number",                 "FuelSizeZ", {Title = "#acf.menu.fields.acf_fueltank.fuel_size_z", Min = ACF.ContainerMinSize or 6, Max = ACF.ContainerMaxSize or 96, Default = 24, Decimals = 0})
	MENU_FIELD("Number",                 "FuelPriority", {Title = "#acf.menu.fields.acf_fueltank.fuel_priority", Min = ACF.FuelPriorityMin, Max = ACF.FuelPriorityMax, Default = 1, Decimals = 0})
	-- Shape is inherited from acf_container.
end, "Fuel Tank")

ENT.ACF_StaticWireInputs = {
	"Active (If set to a non-zero value, it'll allow engines to consume fuel from this fuel tank.)",
}

ENT.ACF_StaticWireOutputs = {
	"Activated (Whether or not this fuel tank is able to be used by an engine.)",
	"Fuel (Amount of fuel currently in the tank, in liters or kWh)",
	"Capacity (Total amount of fuel the tank can hold, in liters or kWh)",
	"Leaking (Returns 1 if the fuel tank is currently losing fuel.)",
	"Entity (The fuel tank itself.) [ENTITY]",
}

do -- MARK: Clipping
	local Clipping = ACF.Clipping

	-- Every tank shape is a single convex, so each cut has a convex seal
	ENT.ACF_Clippable                = true
	ENT.ImprovedClippingExternalMesh = true
	ENT.ImprovedClippingAllowSeal    = true

	local function GetClips(Entity)
		local State = Entity.ImprovedClipping

		return State and State.Clips[1] and State.Clips
	end

	function ENT:GetScaledMesh(Scale)
		local Mesh  = BaseClass.GetScaledMesh(self, Scale)
		local Clips = GetClips(self)
		if not Clips then return Mesh end

		local Clipped = Clipping.ClipMesh(Mesh, Clips)
		if Clipped then return Clipped end

		-- Shrunk until its clips leave nothing: drop them rather than keep an invisible tank
		if SERVER then
			timer.Simple(0, function()
				if IsValid(self) then ImprovedClipping.Reset(self) end
			end)
		end

		return Mesh
	end

	--- Returns the share of the tank's hull its clips leave.
	function ENT:GetClippedRatio()
		local Clips = GetClips(self)
		if not (Clips and self.Scale) then return 1 end

		return Clipping.GetVolumeRatio(BaseClass.GetScaledMesh(self, self.Scale), Clips)
	end

	function ENT:ACF_CanClip(Clips)
		if not self.Scale then return end

		return Clipping.ClipMesh(BaseClass.GetScaledMesh(self, self.Scale), Clips) ~= nil
	end

	function ENT:ACF_OnClipsChanged()
		self:RebuildScaledPhysics()

		if SERVER then
			self:UpdateCapacity()
			self:UpdateOverlay()
		end
	end
end
