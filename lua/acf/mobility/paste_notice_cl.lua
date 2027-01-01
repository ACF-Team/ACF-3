-- Lets a player turn off the notice about vehicles from the old drivetrain, which is sent by the server.
local Notify = ACF.Utilities.Notify
local CVAR   = CreateClientConVar("acf_notify_old_drivetrain", 1, true, true, "Whether to tell you when a vehicle you paste was built for the old drivetrain.", 0, 1)

local Hide = Notify.RegisterAction("HidePasteNotice")

function Hide.DoClickCL(Context)
	CVAR:SetBool(false)

	Notify.Actions.Dismiss.DoClickCL(Context)
end
