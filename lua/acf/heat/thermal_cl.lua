-- Thermal view for whoever looks through an acf_optic in thermal, based on Wiremod's FLIR
local ACF  = ACF
local Heat = ACF.Heat

Heat.BodyHeat  = 0.6 -- Players, NPCs and ragdolls
Heat.ColdLevel = 0.55 -- Brightness of things at ambient temperature
Heat.HotLevel  = 3 -- Brightness of things at full heat

local Stack    = {} -- Entity -> true, drawn by our own pass instead of the engine
local Levels   = {} -- Entity -> brightness of its heat, refreshed a few times a second
local Seen     = {} -- Entity -> last frame the engine asked to draw it, so we skip what it culled
local Frame    = 0
local Hidden   = false
local Paused   = false -- Inside another render view, such as a Starfall or Wire camera, which draws without thermal
local Lighting = 0 -- Lighting mode the view last set, put back after another render view
local Surface  = CreateMaterial("acf_thermal_surface", "UnlitGeneric", { ["$basetexture"] = "phoenix_storms/concrete0", ["$color"] = "[0.605 0.605 0.605]", ["$model"] = 1 }) -- Unlit, so lamps add no light
local Classes  = { prop_physics = true, gmod_wire_hologram = true, starfall_hologram = true, sent_prop2mesh = true, base_anim = true }
local World    = { ["$pp_colour_brightness"] = 0.35, ["$pp_colour_contrast"] = 0.22, ["$pp_colour_colour"] = 0 } -- Squeezed so the palest map texture stays darker than a cold prop
local Sky      = { ["$pp_colour_brightness"] = -0.04, ["$pp_colour_contrast"] = 0.2, ["$pp_colour_colour"] = 0 }
local Viewed   = {} -- Thermal table of the viewed optic's class, its sensor's settings

if Heat.StopView then Heat.StopView() end -- Turns off a view started by the previous copy of this file

Heat.Viewing = false

-- GetColor4Part, as GetColor makes a new table every call
local function GetAlpha(Ent) return select(4, Ent:GetColor4Part()) end

local function GetHeat(Ent)
	if Ent:IsOnFire() then return 1 end
	if Ent:IsPlayer() or Ent:IsNPC() or Ent:IsRagdoll() then return Heat.BodyHeat end

	return Ent:GetNW2Float("ACF_Heat", 0)
end

local function Render(Ent, Flags)
	if Hidden and not Paused then Seen[Ent] = Frame return end

	if Ent.ACF_ThermalOverride then
		Ent:ACF_ThermalOverride(Flags)
	else
		Ent:DrawModel(Flags)
	end
end

local function Remove(Ent)
	Stack[Ent] = nil
	Seen[Ent]  = nil

	if not IsValid(Ent) then return end

	Ent.RenderOverride      = Ent.ACF_ThermalOverride
	Ent.ACF_ThermalOverride = nil
end

-- Reapplied every frame, since some addons (prop2mesh) reset RenderOverride on their own
local function Hook(Ent)
	if Ent.RenderOverride == Render then return end

	Ent.ACF_ThermalOverride = Ent.RenderOverride
	Ent.RenderOverride      = Render
end

local function Add(Ent)
	if not IsValid(Ent) or Stack[Ent] then return end
	if not (Classes[Ent:GetClass()] or Ent:GetMoveType() == MOVETYPE_VPHYSICS or Ent:IsPlayer() or Ent:IsNPC() or Ent:IsRagdoll()) then return end

	Stack[Ent] = true
	Hook(Ent)
end

local function DrawStack()
	local Cold   = Heat.ColdLevel
	local Recent = Frame - 1 -- Translucent entities are asked for after this pass, so last frame's request counts

	render.MaterialOverride(Surface)
	render.SuppressEngineLighting(true)
	Hidden = false

	for Ent in pairs(Stack) do
		if not IsValid(Ent) then
			Remove(Ent)
		else
			Hook(Ent)

			if (Seen[Ent] or -1) >= Recent and GetAlpha(Ent) > 0 then
				local Level = Levels[Ent] or Cold

				render.SetColorModulation(Level, Level, Level)
				Render(Ent, STUDIO_RENDER)
			end
		end
	end

	Hidden = true
	render.SetColorModulation(1, 1, 1)
	render.SuppressEngineLighting(false)
	render.MaterialOverride(nil)
end

-- Refreshes every entity's heat brightness, which changes far slower than the frame rate
local function UpdateLevels()
	local Cold  = Heat.ColdLevel
	local Range = Heat.HotLevel - Cold

	Levels = {}

	for Ent in pairs(Stack) do
		if IsValid(Ent) and not Ent:IsDormant() then Levels[Ent] = Cold + Range * GetHeat(Ent) end
	end
end

-- Other render views draw without thermal, so a camera screen can't show it free of the sensor's noise
local RenderView

local function RenderPausedView(...)
	local WasPaused = Paused

	Paused = true
	render.SetLightingMode(0)
	ACF.SetSmokeInfrared(false)

	local Ok, Error = pcall(RenderView, ...)

	ACF.SetSmokeInfrared(true)
	render.SetLightingMode(Lighting)
	Paused = WasPaused

	if not Ok then error(Error, 2) end
end

-- Added as "ACF Thermal" while the view is on
local Hooks = {
	PreRender = function()
		Lighting = 2
		render.SetLightingMode(2)

		Frame  = Frame + 1
		Hidden = true
	end,
	PostDraw2DSkyBox = function() if not Paused then DrawColorModify(Sky) end end,
	PostDrawOpaqueRenderables = function(_, _, Skybox)
		if Skybox or Paused then return end

		DrawColorModify(World)
		DrawStack()
	end,
	RenderScreenspaceEffects = function()
		ACF.Optics.DrawSensor(Viewed)
		Lighting = 0
		render.SetLightingMode(0)
	end,
	OnEntityCreated = function(Ent) timer.Simple(0, function() Add(Ent) end) end, -- Movetype isn't set up yet
	CreateClientsideRagdoll = function(_, Ragdoll) Add(Ragdoll) end,
}

local function Start(Sensor)
	if Heat.Viewing then return end

	Heat.Viewing = true
	Viewed       = Sensor

	ACF.Optics.PowerOn()
	ACF.SetSmokeInfrared(true)

	for _, Ent in ents.Iterator() do Add(Ent) end
	for Name, Func in pairs(Hooks) do hook.Add(Name, "ACF Thermal", Func) end

	RenderView = ACF.Detours.New("render.RenderView", RenderPausedView)

	timer.Create("ACF Thermal Levels", 0.1, 0, UpdateLevels)
	UpdateLevels()
end

local function Stop()
	if not Heat.Viewing then return end

	Heat.Viewing = false
	Lighting = 0
	render.SetLightingMode(0)
	ACF.Detours.New("render.RenderView")
	ACF.SetSmokeInfrared(false)

	for Name in pairs(Hooks) do hook.Remove(Name, "ACF Thermal") end

	timer.Remove("ACF Thermal Levels")

	for Ent in pairs(Stack) do Remove(Ent) end

	Levels = {}
	Seen   = {}
end

Heat.StartView = Start -- Both called by lua/acf/optics/optics_sh.lua
Heat.StopView  = Stop
