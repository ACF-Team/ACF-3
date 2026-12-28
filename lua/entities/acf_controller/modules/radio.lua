-- Radio related
net.Receive("ACF_Controller_Radio", function(_, ply)
	local Controller = Entity(net.ReadUInt(MAX_EDICT_BITS))
	if not IsValid(Controller) or Controller.Driver ~= ply then return end
	local Radio = Controller:ACF_GetUserVar("Radio")
	if not IsValid(Radio) then return end
	if net.ReadBool() then Radio:TriggerInput("Active", Radio.Active and 0 or 1) return end
	-- The AIO camera's aim, which the driver's own eye trace doesn't follow
	Radio:SendCallout(not Controller:GetDisableAIOCam() and Controller.HitPos or ply:GetEyeTrace().HitPos)
end)

ACF.RegisterControllerLink("acf_radio", {
	Field = "Radio",
	Single = true,
})
