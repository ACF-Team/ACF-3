-- How far and how fast a jet or rocket nozzle can turn its thrust, shared by both
-- Pitch swings the thrust towards the engine's front side, yaw towards its left. Degrees and degrees per second
local Nozzles = {
	Fixed       = { PitchMin = 0, PitchMax = 0, Yaw = 0, Rate = 0 },
	Gimbal      = { PitchMin = -6, PitchMax = 6, Yaw = 6, Rate = 30 },     -- rocket engines, Apollo LM about 6
	Vectoring   = { PitchMin = -20, PitchMax = 20, Yaw = 20, Rate = 60 },  -- F-22, Su-35
	Swivel      = { PitchMin = 0, PitchMax = 95, Yaw = 0, Rate = 30 },     -- F-35B three bearing swivel, Yak-141
	MultiNozzle = { PitchMin = 0, PitchMax = 98, Yaw = 0, Rate = 90 },     -- Harrier, all four together
}

ACF.Nozzles = Nozzles

ACF.NozzleChoices = {
	{ Value = "Fixed", Label = "#acf.menu.nozzles.fixed" },
	{ Value = "Gimbal", Label = "#acf.menu.nozzles.gimbal" },
	{ Value = "Vectoring", Label = "#acf.menu.nozzles.vectoring" },
	{ Value = "Swivel", Label = "#acf.menu.nozzles.swivel" },
	{ Value = "MultiNozzle", Label = "#acf.menu.nozzles.multi" },
}

--- Moves a nozzle towards where it's asked to point, inside its limits, and returns the thrust direction in the engine's frame (x front, y left, z thrust)
function ACF.StepNozzle(Kind, State, WantPitch, WantYaw, Dt)
	local N = Nozzles[Kind] or Nozzles.Fixed
	local Step = N.Rate * Dt
	local Pitch = State.NozzlePitch or 0
	local Yaw   = State.NozzleYaw or 0

	WantPitch = math.Clamp(WantPitch or 0, N.PitchMin, N.PitchMax)
	WantYaw   = math.Clamp(WantYaw or 0, -N.Yaw, N.Yaw)

	Pitch = Pitch + math.Clamp(WantPitch - Pitch, -Step, Step)
	Yaw   = Yaw + math.Clamp(WantYaw - Yaw, -Step, Step)

	State.NozzlePitch, State.NozzleYaw = Pitch, Yaw

	local P, Y = math.rad(Pitch), math.rad(Yaw)

	return math.sin(P) * math.cos(Y), math.sin(Y), math.cos(P) * math.cos(Y)
end
