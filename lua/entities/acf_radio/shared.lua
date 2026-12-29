DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 4

ENT.CalloutLife = 15 -- Seconds a callout lasts

ACF.Entities.AutoRegister(2026122701, function()
	MENU_FIELD("ACF.Components.Radio", "Radio", {
		Title                     = "Radio",
		InstantiateTypeForDefault = "ACF.Components.Radio.Gen0",
		OnlyAllowSubtypes         = true,
	})
	LINKED_ENTITY_FIELD("Seat", {AcceptableClasses = {prop_vehicle_prisoner_pod = true}})
	LINKED_ENTITY_ARRAY_FIELD("Sensors", {AcceptableClasses = {acf_radar = true, acf_irst = true, acf_sensorsync = true}})
end, "Radio", "Radios")

ENT.ACF_StaticWireInputs = {
	"Active (If set to a non-zero value, the radio sends and receives.)",
	"SendCallout (Turning it on sends a callout to whoever the radio shares with.)",
	"CalloutPos (Position to call out, what the owner aims at while zero.) [VECTOR]",
}

ENT.ACF_StaticWireOutputs = {
	"TargetCount (Returns the number of entries received.)",
	"NearestTarget (Position of the closest entry that isn't a friendly radio.) [VECTOR]",
	"IDs (Returns a list of IDs of the entries, closest first, negative for callouts.) [ARRAY]",
	"Types (Returns a list of Friendly, Callout or the sensor target type.) [ARRAY]",
	"Positions (Returns a list of position vectors.) [ARRAY]",
	"Velocities (Returns a list of velocity vectors, zero below generation 2.) [ARRAY]",
	"Senders (Returns a list of the owner names of the radios that sent each entry.) [ARRAY]",
	"Ages (Returns a list of seconds since each entry was true.) [ARRAY]",
	"Entity (The radio itself.) [ENTITY]",
}
