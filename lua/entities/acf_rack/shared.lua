DEFINE_BASECLASS("acf_base_scalable")

ENT.Author      = "Bubbus"
ENT.IsACFWeapon = true
ENT.ShapeModel  = "models/hunter/blocks/cube025x025x025.mdl" -- Under the rack's own mesh

ACF.Entities.AutoRegister(2026091001, function(CLASS)
	-- The rack/launcher type this entity represents (ACF.Racks.*). The missiles it loads come from
	-- linked crates, not from a field here.
	MENU_FIELD("ACF.Racks.BaseRack", "Rack", {Title = "#acf.menu.fields.acf_rack.rack", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.Racks.Rail"})
	MENU_FIELD("Number", "BreechIndex", {Title = "#acf.menu.fields.acf_rack.breech_index", Min = 1, Default = 1, Decimals = 0})
	LINKED_ENTITY_FIELD("Radar", {AcceptableClasses = {acf_radar = true}})
	LINKED_ENTITY_FIELD("Computer", {AcceptableClasses = {acf_computer = true}})
	LINKED_ENTITY_ARRAY_FIELD("Crates", {AcceptableClasses = {acf_ammo = true}})

	function CLASS:VerifyData()
		self.Rack:VerifyData()
	end
end, "Rack", "Racks")

do -- The rack's shape, see ACF.Launchers.GetRackPath
	local Launchers = ACF.Launchers

	function ENT.GetRackMesh(Data, Scale)
		return Launchers.GetRackMesh(Data.Path, Scale)
	end

	function ENT.GetRackSize(Data, Scale)
		return ACF.Projectiles.GetSize(Launchers.ReadRackPath(Data.Path)) * (Scale or 1)
	end
end

-- Returns the rack/launcher instance backing this entity.
function ENT:GetRack()
	return self:ACF_GetUserVar("Rack")
end
