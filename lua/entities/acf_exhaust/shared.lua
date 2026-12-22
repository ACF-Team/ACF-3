DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 8

ACF.Entities.AutoRegister(2026091001, function()
	LINKED_ENTITY_ARRAY_FIELD("Engines", {AcceptableClasses = {acf_engine = true}})
end, "Exhaust", "Exhausts")

ENT.ACF_StaticWireInputs = {
	"ESS (If set to a non-zero value, sprays fuel into the exhaust to lay a smoke screen while a linked engine runs.)",
}

ENT.ACF_StaticWireOutputs = {
	"Smoking (Returns 1 while the exhaust lays smoke.)",
	"Entity (The exhaust itself.) [ENTITY]",
}
