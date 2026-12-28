DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit = 8

ACF.Entities.AutoRegister(2026112208, function()
	MENU_FIELD("Number", "Power", {Title = "#acf.menu.fields.acf_burner.power", Min = 100, Max = 8000, Default = 3000, Decimals = 0})
end, "Burner")

-- Balloon burners: about 3 MW in a coil the size of a bucket
function ACF.AircraftLooks.acf_burner(Get)
	return ACF.AircraftModels.burner, Vector(10, 10, 14) * math.Clamp((Get("Power") / 3000) ^ 0.3, 0.6, 2)
end

ENT.ACF_StaticWireInputs = {
	"Burn (0 to 1, how hard it burns.)",
	"Vent (0 to 1, opens the top of the envelope to let the heat out.)",
}

ENT.ACF_StaticWireOutputs = {
	"Temperature (Air inside the envelope, in degrees C.)",
	"Fuel Use (Liters per minute.)",
	"Entity (The burner itself.) [ENTITY]",
}
