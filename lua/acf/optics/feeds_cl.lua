-- Feeds of the acf_optic an acf_optic_controller uses, rendered into render targets for client chips
-- A feed is only rendered while something keeps asking for it, and the server is told so it sends what the optic sees
local ACF    = ACF
local Optics = ACF.Optics
local Heat   = ACF.Heat

local Rate     = CreateClientConVar("acf_optic_feed_fps", "30", true, false, "Most frames per second each optic feed is rendered at.", 1, 120)
local Width    = 512 -- Width and height of every feed in pixels
local Limit    = 4 -- Most feeds rendered at once

local Feeds    = {} -- Controller -> feed
local Slots    = {} -- Slot number -> the controller using it, so render targets are reused
local KeepTime = 0.5 -- Seconds a feed lasts after it was last asked for

local function Release(Controller)
	Slots[Feeds[Controller].Slot] = nil
	Feeds[Controller]             = nil
end

local function Create(Controller)
	for Slot = 1, Limit do
		if Slots[Slot] then continue end

		local Name   = "acf_optic_feed_" .. Slot
		local Target = GetRenderTargetEx(Name, Width, Width, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_SEPARATE, 2 + 256 + 32768, 0, IMAGE_FORMAT_RGB888)
		Slots[Slot]       = Controller
		Feeds[Controller] = { Slot = Slot, Name = Name, Target = Target, NextRender = 0, NextWatch = 0 }

		return Feeds[Controller]
	end
end

--- Asks for the feed of the controller's optic, which lasts while this keeps being called
--- @return table|nil # The feed, with its render target's Name, nil while the controller is off or every feed is in use
function Optics.GetFeed(Controller)
	if not Controller:GetNW2Bool("ACF_OpticOn") or not IsValid(Controller:GetOptic()) then return end

	local Feed = Feeds[Controller] or Create(Controller)

	if Feed then Feed.Expires = RealTime() + KeepTime end

	return Feed
end

local function Render(Feed, Controller, Optic)
	local Modes = Optics.Modes -- Defined by optics_sh.lua, which loads after this file
	local Dir = Optic:LocalToWorldDir(Optic:GetNW2Vector("ACF_OpticDir", Vector(1, 0, 0)))
	local FOV = Controller:GetNW2Float("ACF_OpticViewFOV", 75)

	local Mode = Controller:GetNW2Int("ACF_OpticMode", Modes.Off)
	local Sensor, Shows

	if Mode ~= Modes.Off then Sensor, Shows = Optics.GetSensor(Optic, Mode) end

	-- A newly shown sensor powers on from black
	if Feed.Shows ~= Shows then Feed.Shows, Feed.Gain = Shows, Optics.NewGain() end

	local ViewData = {
		origin        = Optic:GetLensPos(Dir),
		angles        = Dir:Angle(),
		fov           = FOV,
		znear         = ACF.Camera.GetZNear(FOV),
		x             = 0,
		y             = 0,
		w             = Width,
		h             = Width,
		aspectratio   = 1,
		drawviewer    = true,
		drawviewmodel = false,
		drawhud       = false,
		drawmonitors  = false,
	}

	Optics.RenderingFeed = true
	Optics.FeedMode      = Shows or Modes.Off
	Optics.SetLampLights(Shows == Modes.NightVision)
	render.PushRenderTarget(Feed.Target)

	cam.Start2D()
		if Shows == Modes.Thermal then Heat.RenderFeed(Feed, ViewData) else render.RenderView(ViewData) end
		if Sensor then Optics.DrawSensor(Sensor, Feed.Gain) end
	cam.End2D()

	render.PopRenderTarget()
	Optics.RenderingFeed = false
	Optics.FeedMode      = nil
	Optics.SetLampLights(Optics.ViewMode == Modes.NightVision)
end

-- One feed per frame at most, the one waiting longest
hook.Add("PreRender", "ACF Optic Feeds", function()
	local Modes = Optics.Modes -- Defined by optics_sh.lua, which loads after this file
	local Now = RealTime()
	local Due, DueController
	local Thermal = false
	local Night   = false

	for Controller, Feed in pairs(Feeds) do
		if not IsValid(Controller) or Now > Feed.Expires then Release(Controller) continue end

		-- Told well within the second and a half the server remembers it
		if Now >= Feed.NextWatch then
			Feed.NextWatch = Now + 0.5
			net.Start("ACF_Optic_Watch", true)
			net.WriteUInt(Controller:EntIndex(), MAX_EDICT_BITS)
			net.SendToServer()
		end

		if Controller:GetNW2Int("ACF_OpticMode", Modes.Off) == Modes.Thermal then Thermal = true end
		if Feed.Shows == Modes.NightVision then Night = true end

		if Now >= Feed.NextRender and (not Due or Feed.NextRender < Due.NextRender) then
			Due, DueController = Feed, Controller
		end
	end

	Optics.FeedNightVision = Night -- Read by the IR lamps
	Heat.SetFeeding(Thermal)

	if not Due then return end

	local Optic = DueController:GetOptic()

	if not IsValid(Optic) then return end

	Due.NextRender = Now + 1 / Rate:GetInt()
	Render(Due, DueController, Optic)
end)

hook.Add("ShouldDrawHalos", "ACF Optic Feeds", function()
	if Optics.RenderingFeed then return false end
end)
