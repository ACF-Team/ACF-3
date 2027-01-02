DEFINE_BASECLASS("acf_base_simple")

ENT.Author    = "ACF Team"
ENT.ACF_Limit = 4

ACF.Entities.AutoRegister(2026121901, nil, "IR Lamp", "IR Lamps")

ENT.ACF_StaticWireInputs = {
	"Active (If set to a non-zero value, turns the lamp on.)",
}

ENT.ACF_StaticWireOutputs = {
	"Lit (Returns 1 while the lamp shines.)",
	"Entity (The lamp itself.) [ENTITY]",
}

--- @return vector # The middle of the lamp's front, which its X axis points out of
function ENT:GetLens()
	local Center = self:OBBCenter()

	return self:LocalToWorld(Vector(self:OBBMaxs().x, Center.y, Center.z))
end
