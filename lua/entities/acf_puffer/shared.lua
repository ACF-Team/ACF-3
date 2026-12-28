DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 16

ACF.Entities.AutoRegister(2026112207, function()
	MENU_FIELD("Number",  "Share",    {Title = "#acf.menu.fields.acf_puffer.share", Min = 0.5, Max = 5, Default = 2, Decimals = 1})
	MENU_FIELD("Boolean", "TwoWay",   {Title = "#acf.menu.fields.acf_puffer.two_way", Default = true})
	LINKED_ENTITY_ARRAY_FIELD("Engines", {AcceptableClasses = {acf_jet = true}})
end, "Puffer")

function ACF.AircraftLooks.acf_puffer(Get)
	return ACF.AircraftModels.puffer, Vector(4, 4, 6), nil, { ports = Get("TwoWay") and 0 or 1 }
end

ENT.ACF_StaticWireInputs = {
	"Thrust (0 to 1 blows out the bottom and pushes up, -1 to 0 the other way if it has both ports.)",
}

ENT.ACF_StaticWireOutputs = {
	"Thrust (Thrust in newtons.)",
	"Entity (The puffer itself.) [ENTITY]",
}
