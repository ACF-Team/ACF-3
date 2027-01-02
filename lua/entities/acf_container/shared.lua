DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_IsBaseClass = true
ENT.ACF_NoLift      = true -- a flat tank showing through a thin wing isn't part of it, and would be a joint that holds nothing

ACF.Entities.AutoRegister(2026091001, function()
	-- Shape is shared by all containers. Size is NOT stored here: each child declares its own size
	-- fields (ammo = projectile counts, supply/fuel = absolute dimensions).
	MENU_FIELD("ACF.ContainerShapes.BaseContainerShape", "Shape", {Title = "#acf.menu.fields.acf_container.shape", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.ContainerShapes.Box"})
end, "Container")
