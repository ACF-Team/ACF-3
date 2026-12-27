DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 4

ENT.ACF_InvisibleToBallistics = true -- Like the AIO controller, shells and explosions pass through it

ACF.Entities.AutoRegister(2026121901, function()
	LINKED_ENTITY_ARRAY_FIELD("Optics", {AcceptableClasses = {acf_optic = true}})
	LINKED_ENTITY_FIELD("Seat", {AcceptableClasses = {prop_vehicle_prisoner_pod = true}})
end, "Optic Controller", "Optic Controllers")

ENT.ACF_StaticWireInputs = {
	"Active (Turning it on moves the view of whoever sits in the linked seat, or of the owner if no seat is linked, to the working optic with the lowest priority. An AIO controller linked to it switching its camera onto or off its optics also activates or deactivates it, the most recent of the two wins.)",
	"Remote (If set to a non-zero value, Active doesn't move anyone's view to the optic, which is then watched on optic screens or from Starfall chips.)",
	"Cycle (Turning it on switches to the next working optic in priority order.)",
	"PointTrack (If set to a non-zero value, the viewer's camera holds the point it aims at once the mouse rests, instead of only slewing.)",
	"FLIR (If set to a non-zero value, shows the thermal view to whoever looks through the optic.)",
	"NVG (If set to a non-zero value, shows night vision to whoever looks through the optic. FLIR takes precedence.)",
	"Angle (World angle to aim along while nobody looking through the optic aims it. A zero angle looks straight ahead.) [ANGLE]",
	"HitPos (World position to aim at, overrides the viewer and Angle while non-zero.) [VECTOR]",
	"FOV (If set to a non-zero value, sets the field of view in degrees, overriding the viewer's zoom.)",
	"Filter (Entities the optic's traces pass through, instead of its contraption while empty. An AIO controller looking through it uses its own.) [ARRAY]",
}

ENT.ACF_StaticWireOutputs = {
	"Mode (Returns 0 while off, 1 in night vision and 2 in thermal.)",
	"Viewing (Returns 1 while someone looks through the optic.)",
	"HitPos (World position the optic looks at.) [VECTOR]",
	"FOV (Field of view the optic shows, in degrees.)",
	"PointTracking (Returns 1 while the viewer's camera holds a point.)",
	"Optic (The optic in use.) [ENTITY]",
	"Entity (The optic controller itself.) [ENTITY]",
}

--- @return entity # The optic the controller looks through, NULL while it has no working optic
function ENT:GetOptic()
	return self:GetNW2Entity("ACF_OpticCurrent")
end
