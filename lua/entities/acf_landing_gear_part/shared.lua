DEFINE_BASECLASS("base_anim")

ENT.Type           = "anim"
ENT.PrintName      = "ACF Landing Gear Part"
ENT.WireDebugName  = "ACF Landing Gear Part"
ENT.Spawnable      = false
ENT.DoNotDuplicate = true -- its gear makes it again once it's down
ENT.ACF_IsNotLegalityChecked = true
ENT.ACF_FlightIgnore = true

-- Tools would pull it off its gear
hook.Add("CanTool", "ACF Landing Gear Part", function(_, Trace)
	local Entity = Trace.Entity

	if IsValid(Entity) and Entity:GetClass() == "acf_landing_gear_part" then return false end
end)

hook.Add("PhysgunPickup", "ACF Landing Gear Part", function(_, Entity)
	if IsValid(Entity) and Entity:GetClass() == "acf_landing_gear_part" then return false end
end)
