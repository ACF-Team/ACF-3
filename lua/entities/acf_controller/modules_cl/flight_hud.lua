return function(State)
	-- Sitting in faces the camera the way the nose points, mouse aim would yank it round otherwise
	hook.Add("Think", "ACFAddonControllerFlightAlign", function()
		if State.FlightAligned then return end

		local Controller = State.MyController
		if not IsValid(Controller) or not Controller:GetNWBool("AHS_Flight", false) then return end

		local Pod  = LocalPlayer():GetVehicle()
		local Base = IsValid(Pod) and Pod:GetParent()
		if not IsValid(Base) then return end

		local Angles = Base:GetAngles()

		State.FlightAligned = true
		State.CamAng = Angle(Angles.p, Angles.y, 0)
	end)

	return function()
		State.FlightAligned = nil
	end
end
