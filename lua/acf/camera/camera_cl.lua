-- One set of mouse, zoom and view hooks for ACF cameras, handed to the camera that is active
local ACF         = ACF
local Camera      = ACF.Camera
local LocalPlayer = LocalPlayer
local Sources     = {}

--- Source fields: IsActive() and the optional callbacks
--- OnMouse(X, Y) on mouse movement, OnZoom(Delta) on scroll, GetView() returning a CalcView table or nil, Transmit() every 0.05 seconds
--- GetShown() returning a value naming the camera GetView shows, or nil, so switching cameras can ease
function Camera.Register(Name, Source)
	Source.Picked = 0
	Sources[Name] = Source
end

--- Marks the source as picked by the most recent input, taking the view from the others while it is active
function Camera.Pick(Name)
	local Source = Sources[Name]

	if Source then Source.Picked = RealTime() end
end

--- @return table|nil # The active source picked most recently
function Camera.GetActive()
	local Found

	for _, Source in pairs(Sources) do
		if Source.IsActive() and (not Found or Source.Picked > Found.Picked) then Found = Source end
	end

	return Found
end

--- @return number # Degrees turned per unit of mouse movement, from SlewMin fully zoomed in to SlewMax fully zoomed out
function Camera.GetSlew(FOV, ZoomMin, ZoomMax, SlewMin, SlewMax)
	local ZoomFrac = ZoomMax > ZoomMin and (FOV - ZoomMin) / (ZoomMax - ZoomMin) or 1
	local Slew     = SlewMin + ZoomFrac * (SlewMax - SlewMin)

	return Slew / 60 -- Previously used frametime, to keep average sensitivity the same, use 1/60 for 60 FPS
end

--- @return angle # Ang turned at once by mouse movement X and Y at Slew degrees per unit, never past straight up or down
function Camera.SlewAngle(Ang, X, Y, Slew)
	return Angle(math.Clamp(Ang.pitch + Y * Slew, -90, 90), Ang.yaw - X * Slew, 0)
end

--- @return number # Near clip plane, the Wire camera controller's at every FOV
function Camera.GetZNear()
	return 3
end

hook.Add("InputMouseApply", "ACF Camera", function(_, X, Y)
	if X == 0 and Y == 0 then return end

	local Source = Camera.GetActive()

	if Source and Source.OnMouse then Source.OnMouse(X, Y) end
end)

hook.Add("PlayerBindPress", "ACF Camera", function(Player, Bind)
	local Delta = Bind == "invnext" and 1 or Bind == "invprev" and -1 or nil

	if not Delta then return end
	if Player ~= LocalPlayer() then return end

	local Source = Camera.GetActive()

	if not Source or not Source.OnZoom then return end

	Source.OnZoom(Delta)

	return true
end)

do -- MARK: Switch transition
	local Smooth = 0.1 -- Time constant in seconds the view closes in on a camera switched to, eased like an optic's zoom
	local Shown, Offset, LastOrigin

	hook.Add("CalcView", "ACF Camera", function(Player)
		if Player ~= LocalPlayer() then return end

		local Source = Camera.GetActive()
		local View   = Source and Source.GetView and Source.GetView()
		local Now    = View and Source.GetShown and Source.GetShown() or nil

		-- Held as an offset from the new camera, so it keeps up with a moving vehicle
		if Now ~= Shown then
			Offset = Shown ~= nil and Now ~= nil and LastOrigin - View.origin or nil
			Shown  = Now
		elseif Offset then
			Offset = Offset * math.exp(-FrameTime() / Smooth)
		end

		if not View then return end

		if Offset then View.origin = View.origin + Offset end

		LastOrigin = View.origin

		return View
	end)
end

-- Sent even when nothing changed, any of these can get dropped
timer.Create("ACF Camera Transmit", 0.05, 0, function()
	local Source = Camera.GetActive()

	if Source and Source.Transmit then Source.Transmit() end
end)
