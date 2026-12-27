-- Thermal view for whoever looks through an acf_optic in thermal, based on Wiremod's FLIR
local ACF  = ACF
local Heat = ACF.Heat

Heat.BodyHeat  = 0.6 -- Players, NPCs, ragdolls and crew
Heat.ColdLevel = 0.55 -- Brightness of things at ambient temperature
Heat.HotLevel  = 3 -- Brightness of things at full heat

Heat.GlowPower   = 0.5 -- Brightness a source at full heat adds to the surfaces right next to it
Heat.GlowRadius  = 300 -- Units a source's glow reaches
Heat.GlowMinimum = 0.05 -- Heat below which an entity doesn't glow
Heat.GlowLimit   = 32 -- Most sources drawn at once, of those whose glow reaches the screen

local Stack    = {} -- Entity -> true, drawn by our own pass instead of the engine
local Sources  = {} -- Glowing entities, refreshed a few times a second
local Lit      = {} -- Entity -> what the glow draws it with, for every entity a source reaches
local Levels   = {} -- Entity -> brightness of its heat, refreshed with the glow sources
local Seen     = {} -- Entity -> last frame the engine asked to draw it, so we skip what it culled
local Frame    = 0
local Hidden   = false
local Paused   = false -- Inside another render view, such as a Starfall or Wire camera, which draws without thermal
local Lighting = 0 -- Lighting mode the view last set, put back after another render view
local Feeding  = false -- Whether an optic feed shows thermal
local Enabled  = false -- Whether entities are set up for thermal, for the player's view or a feed
local Passing  = false -- Lets our own feed's render view through the pause
local Smoke    = false -- Whether smoke is currently seen through in infrared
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
	if Ent:IsPlayer() or Ent:IsNPC() or Ent:IsRagdoll() or Ent:GetClass() == "acf_crew" then return Heat.BodyHeat end

	return Ent:GetNW2Float("ACF_Heat", 0)
end

local Drawing -- Entity whose own override is running

local function Render(Ent, Flags)
	if Hidden and not Paused then Seen[Ent] = Frame return end

	-- An override set over ours while the view is on (Improved Clipping) calls ours back as the one it replaced, which would never end
	if Ent.ACF_ThermalOverride and Drawing ~= Ent then
		Drawing = Ent
		Ent:ACF_ThermalOverride(Flags)
		Drawing = nil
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

	-- Pixels where a lit entity is visible are marked 1, tested against the screen's own depth, so the glow skips whatever covers them
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
	Hidden = false

	for Ent in pairs(Stack) do
		if not IsValid(Ent) then
			Remove(Ent)
		else
			Hook(Ent)

			if (Seen[Ent] or -1) >= Recent and GetAlpha(Ent) > 0 then
				local Level = Levels[Ent] or Cold

				render.SetColorModulation(Level, Level, Level)
				render.SetStencilReferenceValue(Lit[Ent] and 1 or 0)
				Render(Ent, STUDIO_RENDER)
			end
		end
	end

	Hidden = true
	render.SetStencilEnable(false)
	render.SetColorModulation(1, 1, 1)
	render.SuppressEngineLighting(false)
	render.MaterialOverride(nil)
end

local UpdateSources, DrawGlow

do -- Glow of hot entities on the surfaces around them, drawn with the shaders in shaders/src
	-- Its own depth buffer, as a render target can't share the screen's while antialiasing is on; the stencil from DrawStack stands in for the scene's depth
	local Positions = GetRenderTargetEx("acf_thermal_positions", ScrW(), ScrH(), RT_SIZE_FULL_FRAME_BUFFER, MATERIAL_RT_DEPTH_SEPARATE, 1 + 256 + 512, 0, IMAGE_FORMAT_RGBA16161616F)
	local Scale     = 1 / 64 -- Positions are stored scaled down by acf_thermal_position_vs30, so sources and radii are too

	local SurfacePass = CreateMaterial("acf_thermal_surface_pass", "screenspace_general", {
		["$pixshader"]       = "acf_thermal_position_ps30",
		["$vertexshader"]    = "acf_thermal_position_vs30",
		["$vertextransform"] = 1,
		["$ignorez"]         = 0,
	})

	-- DrawScreenQuad only lands on the whole screen, with texture coordinates, with $vertextransform
	local GlowPass = CreateMaterial("acf_thermal_glow_pass", "screenspace_general", {
		["$pixshader"]       = "acf_thermal_spread_ps20b",
		["$basetexture"]     = Positions:GetName(),
		["$vertextransform"] = 1,
		["$ignorez"]         = 1,
	})

	GlowPass:SetTexture("$basetexture", Positions)

	-- Studio models use compressed vertices, which screenspace_general can't draw, so only render meshes (prop2mesh parts and primitives) receive glow
	local function GetShape(Ent)
		local RenderMesh = Ent.GetRenderMesh and Ent:GetRenderMesh()

		return RenderMesh and RenderMesh.Mesh and RenderMesh or false
	end

	local function DrawSurface(Ent, Shape)
		local Transform = Ent:GetBoneMatrix(0) or Ent:GetWorldTransformMatrix() -- The engine draws render meshes on the root bone, which a baseplate's cube model turns 90 degrees

		if isvector(Ent.scale) then Transform:SetScale(Ent.scale) end

		cam.PushModelMatrix(Transform)
		Shape.Mesh:Draw()
		cam.PopModelMatrix()
	end

	-- Whether a source's glow reaches the screen: its center projected, widened by its radius projected beside it
	local function InView(Center, Eye, Forward, Right, Radius)
		local Depth = Forward:Dot(Center - Eye)

		if Depth <= Radius then return Depth > -Radius end -- Its glow touches the camera plane, so only one wholly behind is skipped

		local Screen = Center:ToScreen()
		local Reach  = math.abs((Center + Right * Radius):ToScreen().x - Screen.x)

		return Screen.x > -Reach and Screen.x < ScrW() + Reach and Screen.y > -Reach and Screen.y < ScrH() + Reach
	end

	-- Hot entities glow, and only the entities within their reach are drawn for it
	-- Also refreshes the heat brightness of everything warmer than ambient, which changes far slower than the frame rate
	function UpdateSources()
		local Found   = {}
		local Minimum = Heat.GlowMinimum
		local Cold    = Heat.ColdLevel
		local Range   = Heat.HotLevel - Cold

		Levels = {}

		for Ent in pairs(Stack) do
			if IsValid(Ent) and not Ent:IsDormant() then
				local Value = GetHeat(Ent)

				if Value > 0 then Levels[Ent] = Cold + Range * Value end -- Anything missing is drawn at ambient

				if Ent:GetNW2Float("ACF_Heat", 0) >= Minimum then
					Found[#Found + 1] = { Ent = Ent, Center = Ent:WorldSpaceCenter() }
				end
			end
		end

		Sources = Found
		Lit     = {}

		if not Found[1] then return end

		local Radius = Heat.GlowRadius

		for Ent in pairs(Stack) do
			local Shape = IsValid(Ent) and not Ent:IsDormant() and GetShape(Ent) -- Only render meshes can receive glow, so nothing else needs its bounds

			if Shape and Ent:GetRenderMode() ~= RENDERMODE_NONE then -- Invisible helpers (acf_turret_rotator) would hide what's behind them
				local Mins, Maxs = Ent:GetRenderBounds() -- BoundingRadius is tiny on prop2mesh parts
				local Center     = Ent:LocalToWorld((Mins + Maxs) * 0.5)
				local Reach      = (Radius + (Maxs - Mins):Length() * 0.5) ^ 2

				for _, Source in ipairs(Found) do
					if Center:DistToSqr(Source.Center) < Reach then
						Lit[Ent] = Shape

						break
					end
				end
			end
		end
	end

	-- Runs after translucents, drawn any earlier it doesn't show; the stencil marks from DrawStack are still intact here
	-- First stores the position of every lit surface, nearest in front, then adds each source's glow to the stored surfaces the stencil shows
	function DrawGlow()
		if not Sources[1] then return end

		local Recent  = Frame - 1
		local Eye     = EyePos()
		local Forward = EyeVector()
		local Right   = EyeAngles():Right()
		local Power   = Heat.GlowPower
		local Radius  = Heat.GlowRadius
		local Left    = Heat.GlowLimit

		render.PushRenderTarget(Positions)
		render.Clear(0, 0, 0, 0, true, true)
		render.OverrideDepthEnable(true, true)
		render.OverrideAlphaWriteEnable(true, true)
		render.SetMaterial(SurfacePass)

		for Ent, Shape in pairs(Lit) do
			if (Seen[Ent] or -1) >= Recent and IsValid(Ent) and GetAlpha(Ent) > 0 then DrawSurface(Ent, Shape) end
		end

		render.OverrideAlphaWriteEnable(false)
		render.OverrideDepthEnable(false)
		render.PopRenderTarget()
		GlowPass:SetFloat("$c1_x", 1 / (Radius * Scale))
		render.OverrideBlend(true, BLEND_ONE, BLEND_ONE, BLENDFUNC_ADD)
		render.SetStencilEnable(true)
		render.SetStencilTestMask(255)
		render.SetStencilReferenceValue(1)
		render.SetStencilCompareFunction(STENCIL_EQUAL)
		render.SetStencilPassOperation(STENCIL_KEEP)
		render.SetStencilFailOperation(STENCIL_KEEP)
		render.SetStencilZFailOperation(STENCIL_KEEP)

		for _, Source in ipairs(Sources) do
			local Ent    = Source.Ent
			local Center = IsValid(Ent) and Ent:WorldSpaceCenter()

			if Center and InView(Center, Eye, Forward, Right, Radius) then
				GlowPass:SetFloat("$c0_x", (Center.x - Eye.x) * Scale)
				GlowPass:SetFloat("$c0_y", (Center.y - Eye.y) * Scale)
				GlowPass:SetFloat("$c0_z", (Center.z - Eye.z) * Scale)
				GlowPass:SetFloat("$c0_w", Power * Ent:GetNW2Float("ACF_Heat", 0))
				render.SetMaterial(GlowPass) -- Rebound so the new source reaches the shader
				render.DrawScreenQuad()

				Left = Left - 1

				if Left == 0 then break end
			end
		end

		render.SetStencilEnable(false)
		render.OverrideBlend(false)
	end
end

local function SetSmoke(Infrared)
	Smoke = Infrared
	ACF.SetSmokeInfrared(Infrared)
end

-- Other render views draw without thermal, so a camera screen can't show it free of the sensor's noise
local RenderView

local function RenderPausedView(...)
	if Passing then
		Passing = false

		return RenderView(...)
	end

	local WasPaused, WasSmoke = Paused, Smoke

	Paused = true
	render.SetLightingMode(0)
	SetSmoke(false)

	local Ok, Error = pcall(RenderView, ...)

	SetSmoke(WasSmoke)
	render.SetLightingMode(Lighting)
	Paused = WasPaused

	if not Ok then error(Error, 2) end
end

-- Added as "ACF Thermal" while the player's view is thermal
local ViewHooks = {
	PreRender = function()
		Lighting = 0
		render.SetLightingMode(0)

		Frame  = Frame + 1
		Hidden = false -- Until SetViewMatched finds the view is the optic's
		SetSmoke(false)
	end,
	RenderScreenspaceEffects = function()
		if ACF.Optics.ViewMatched then ACF.Optics.DrawSensor(Viewed) end

		Lighting = 0
		render.SetLightingMode(0)
	end,
}

-- Added as "ACF Thermal Scene" while the player's view or a feed is thermal, Hidden only being set inside a thermal render
local SceneHooks = {
	PostDraw2DSkyBox = function() if Hidden and not Paused then DrawColorModify(Sky) end end,
	PostDrawOpaqueRenderables = function(_, _, Skybox)
		if Skybox or Paused or not Hidden then return end

		DrawColorModify(World)
		DrawStack()
		DrawGlow() -- Before translucent things such as smoke, so they cover the glow too
	end,
	OnEntityCreated = function(Ent) timer.Simple(0, function() Add(Ent) end) end, -- Movetype isn't set up yet
	CreateClientsideRagdoll = function(_, Ragdoll) Add(Ragdoll) end,
}

-- Sets up or restores the entities as the first thermal view starts or the last one stops
local function Update()
	local Wanted = Heat.Viewing or Feeding

	if Wanted == Enabled then return end

	Enabled = Wanted

	if Wanted then
		for _, Ent in ents.Iterator() do Add(Ent) end
		for Name, Func in pairs(SceneHooks) do hook.Add(Name, "ACF Thermal Scene", Func) end

		RenderView = ACF.Detours.New("render.RenderView", RenderPausedView)

		timer.Create("ACF Thermal Sources", 0.1, 0, UpdateSources)
		UpdateSources()

		return
	end

	ACF.Detours.New("render.RenderView")

	for Name in pairs(SceneHooks) do hook.Remove(Name, "ACF Thermal Scene") end

	timer.Remove("ACF Thermal Sources")

	for Ent in pairs(Stack) do Remove(Ent) end

	Sources = {}
	Lit     = {}
	Levels  = {}
	Seen    = {}
end

local function Start(Sensor)
	if Heat.Viewing then return end

	Heat.Viewing = true
	Viewed       = Sensor

	ACF.Optics.PowerOn()

	for Name, Func in pairs(ViewHooks) do hook.Add(Name, "ACF Thermal", Func) end

	Update()
end

local function Stop()
	if not Heat.Viewing then return end

	Heat.Viewing = false
	Hidden   = false -- An override set over ours may still call it
	Lighting = 0
	render.SetLightingMode(0)
	SetSmoke(false)

	for Name in pairs(ViewHooks) do hook.Remove(Name, "ACF Thermal") end

	Update()
end

--- Turns thermal on for this frame's main view if it is the optic's, called before it is drawn
function Heat.SetViewMatched(Matched)
	if not Matched then return end

	Hidden, Lighting = true, 2
	render.SetLightingMode(2)
	SetSmoke(true)
end

--- Keeps thermal set up while an optic feed shows it
function Heat.SetFeeding(Wanted)
	Feeding = Wanted
	Update()
end

--- Renders a feed's view in thermal into the current render target, after SetFeeding(true)
--- @param Feed table # Keeps the entities its own view asked to draw between its renders
--- @param ViewData table # The view for render.RenderView
function Heat.RenderFeed(Feed, ViewData)
	local OldHidden, OldLighting, OldFrame, OldSeen, OldSmoke = Hidden, Lighting, Frame, Seen, Smoke

	Feed.Frame = (Feed.Frame or 0) + 1
	Feed.Seen  = Feed.Seen or {}
	Frame, Seen = Feed.Frame, Feed.Seen
	Hidden, Lighting, Passing = true, 2, true
	render.SetLightingMode(2)
	SetSmoke(true)

	local Ok, Error = pcall(render.RenderView, ViewData)

	Hidden, Lighting, Frame, Seen, Passing = OldHidden, OldLighting, OldFrame, OldSeen, false
	render.SetLightingMode(OldLighting)
	SetSmoke(OldSmoke)

	if not Ok then ErrorNoHaltWithStack(Error) end
end

Heat.StartView = Start -- Both called by lua/acf/optics/optics_sh.lua
Heat.StopView  = Stop
