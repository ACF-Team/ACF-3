-- View modes of an acf_optic_controller, and on the client what the local player sees through the acf_optic it uses
local ACF    = ACF
local Optics = ACF.Optics

-- Networked to its viewer as the NW2Int ACF_OpticMode
Optics.Modes = {
	Off         = 0,
	NightVision = 1,
	Thermal     = 2,
}

if SERVER then return end

do -- MARK: Sensor image
	-- The image an acf_optic's sensor makes, drawn by shaders/src/acf_optic_ps20b.fxc from a sensor table of its class (Thermal or NightVision)
	Optics.NightBrightness  = 0.7 -- Automatic gain is set so the average of the image reaches this much of the display's range
	Optics.NightMinGain     = 1 -- Least an image intensifier amplifies light, in bright surroundings
	Optics.NightGainSpeed   = 4 -- How quickly the automatic gain follows the image's brightness, per second
	Optics.NightMeterDelay  = 0.1 -- Seconds between measurements of the image's brightness
	Optics.ThermalRampSpeed = 4 -- How quickly a thermal imager's image comes up from black when it powers on, per second

	local Display = CreateMaterial("acf_optic_sensor", "screenspace_general", {
		["$pixshader"]       = "acf_optic_ps20b",
		["$basetexture"]     = "_rt_FullFrameFB",
		["$vertextransform"] = 1,
		["$ignorez"]         = 1,
	})

	local Meter     = GetRenderTarget("acf_nightvision_meter", 16, 16) -- The image shrunk down to be averaged
	local White     = Vector(1, 1, 1)
	local Main      = { Gain = 1, Target = 1, NextMeter = 0 } -- Gain of the player's own view, feeds keep their own
	local Viewed

	if Optics.StopNightVision then Optics.StopNightVision() end -- Turns off a view started by the previous copy of this file

	-- Average brightness of the image the sensor receives, read back from a tiny copy of the screen
	local function MeasureImage()
		local Sum = 0

		render.PushRenderTarget(Meter)
		render.DrawTextureToScreen(render.GetScreenEffectTexture())
		render.CapturePixels()

		for X = 0, 15 do
			for Y = 0, 15 do
				local Red, Green, Blue = render.ReadPixel(X, Y)

				Sum = Sum + Red * 0.299 + Green * 0.587 + Blue * 0.114
			end
		end

		render.PopRenderTarget()

		return Sum / (256 * 255)
	end

	-- Automatic brightness control: the gain is set so the image's average lands at NightBrightness on the display
	local function UpdateGain(Sensor, State)
		local Now = RealTime()

		if Now >= State.NextMeter then
			State.NextMeter = Now + Optics.NightMeterDelay
			State.Target    = math.Clamp(-math.log(1 - Optics.NightBrightness) / math.max(MeasureImage(), 0.001), Optics.NightMinGain, Sensor.MaxGain)
		end

		State.Gain = State.Gain + (State.Target - State.Gain) * math.min(FrameTime() * Optics.NightGainSpeed, 1)
	end

	--- @class OpticSensor
	--- @field MaxGain number|nil # Most an image intensifier amplifies light, which also turns on its automatic gain; unset for a thermal imager
	--- @field Rows number|nil # Rows of sensor cells, the screen's own when unset
	--- @field Blur number|nil # How far each point spreads, in sensor cells
	--- @field Grain number|nil # Strength of the noise that changes every frame
	--- @field Sparkle number|nil # Bright dots on the screen each frame at the most gain, fewer as the gain drops
	--- @field Smudge number|nil # Darkness of the faint smudges fixed on the screen, from flaws in an image intensifier's tube
	--- @field Banding number|nil # Strength of the fixed stripes between detector rows
	--- @field Distortion number|nil # How far the edges of the image are pulled in
	--- @field Color Vector|nil # Display color, white when unset
	--- @field Bloom table|nil # DrawBloom's darken, multiply, width, height and passes, for halos around bright spots

	--- @return table # The gain of a sensor's image just powered on, for DrawSensor
	function Optics.NewGain()
		return { Gain = 0, Target = 1, NextMeter = 0 }
	end

	--- Replaces the screen or render target with what the sensor makes of it
	--- @param Sensor OpticSensor # The Thermal or NightVision table of an optic class
	--- @param State table|nil # A feed's own gain from NewGain, the player's view's when unset
	function Optics.DrawSensor(Sensor, State)
		State = State or Main

		local Color  = Sensor.Color or White
		local Bloom  = Sensor.Bloom
		local Rows   = Sensor.Rows or ScrH()
		local Across = Rows * ScrW() / ScrH() -- Cells are square, so a wider screen has more of them across
		local Blur   = Sensor.Blur or 0

		-- A feed is copied explicitly, as UpdateScreenEffectTexture leaves it uncopied inside a render target
		if State == Main then render.UpdateScreenEffectTexture() else render.CopyRenderTargetToTexture(render.GetScreenEffectTexture()) end

		if Sensor.MaxGain then
			UpdateGain(Sensor, State) -- After the copy above, which bloom overwrites with the finished image every frame
		else
			State.Gain = State.Gain + (1 - State.Gain) * math.min(FrameTime() * Optics.ThermalRampSpeed, 1)
		end

		local Gain = State.Gain

		Display:SetFloat("$c0_x", math.random() * 100)
		Display:SetFloat("$c0_y", Gain)
		Display:SetFloat("$c0_z", Sensor.Grain or 0)
		Display:SetFloat("$c0_w", Sensor.MaxGain and 1 or 0)
		Display:SetFloat("$c1_x", Across)
		Display:SetFloat("$c1_y", Rows)
		Display:SetFloat("$c1_z", Sensor.Distortion or 0)
		Display:SetFloat("$c1_w", math.min((Sensor.Sparkle or 0) * Gain / (Sensor.MaxGain or 1) / (400 * ScrW() / ScrH()), 1)) -- The dots shared out over the shader's sparkle blocks, 20 rows of them
		Display:SetFloat("$c2_x", Color.x)
		Display:SetFloat("$c2_y", Color.y)
		Display:SetFloat("$c2_z", Color.z)
		Display:SetFloat("$c2_w", Sensor.Banding or 0)
		Display:SetFloat("$c3_x", Sensor.Smudge or 0)
		Display:SetFloat("$c3_z", Blur / Across)
		Display:SetFloat("$c3_w", Blur / Rows)
		render.SetMaterial(Display)
		render.DrawScreenQuad()

		if Bloom then DrawBloom(Bloom[1], Bloom[2], Bloom[3], Bloom[4], Bloom[5], 1, 1, 1, 1) end -- Halos around bright spots
	end

	local function Draw()
		if Optics.ViewMatched then Optics.DrawSensor(Viewed) end
	end

	--- Starts a sensor's image from black, brightening to its gain as the sensor powers on
	function Optics.PowerOn()
		Main.Gain      = 0
		Main.NextMeter = 0 -- Measures the image on the first frame, so the gain rises toward this scene's level rather than the last one's
	end

	--- @param Sensor OpticSensor # The NightVision table of the viewed optic's class
	function Optics.StartNightVision(Sensor)
		Viewed = Sensor
		Optics.PowerOn()
		hook.Add("RenderScreenspaceEffects", "ACF Night Vision", Draw)
	end

	function Optics.StopNightVision()
		hook.Remove("RenderScreenspaceEffects", "ACF Night Vision")
	end
end

do -- MARK: View switching
	-- Shows the view of the acf_optic the local player looks through: thermal or night vision
	local Classes     = ACF.Classes
	local Heat        = ACF.Heat
	local Modes       = Optics.Modes
	local IsValid     = IsValid
	local LocalPlayer = LocalPlayer

	local Current = Modes.Off
	local Shown -- Sensor table of the current view

	if Heat.StopView then Heat.StopView() end -- Turns off a thermal view started by the previous copy of this file

	local function SetView(Mode, Sensor)
		if Current == Mode and Shown == Sensor then return end

		if Current == Modes.Thermal then Heat.StopView() elseif Current == Modes.NightVision then Optics.StopNightVision() end

		Current = Mode
		Shown   = Sensor

		Optics.ViewMode = Mode -- Read by lua/entities/acf_ir_lamp/cl_init.lua

		if Mode == Modes.Thermal then Heat.StartView(Sensor) elseif Mode == Modes.NightVision then Optics.StartNightVision(Sensor) end
	end

	-- Another CalcView, such as a chip's, can take the view while an optic is in use, which then draws without its sensor
	hook.Add("PreRender", "ACF Optic View", function()
		Optics.ViewMatched = false
	end)

	-- The first hook to know the final view, before any of it is drawn
	hook.Add("RenderScene", "ACF Optic View", function(Origin, Angles, FOV)
		if Current == Modes.Off then return end

		local Matched = Optics.IsOpticView(Origin, Angles, FOV)

		Optics.ViewMatched = Matched

		if Current == Modes.Thermal then Heat.SetViewMatched(Matched) end
		if Optics.SetLampLights then Optics.SetLampLights(Matched and Current == Modes.NightVision) end
	end)

	--- @return table|nil # The Thermal or NightVision table of the optic's class for that mode, nil until its class has arrived
	--- @return number|nil # The mode it shows, night vision for an optic without a thermal imager
	function Optics.GetSensor(Optic, Mode)
		local Class = Classes.GetTypeByName(Optic:GetNW2String("ACF_OpticType"))

		if not Class then return end

		if Mode == Modes.Thermal and Class.Thermal then return Class.Thermal, Modes.Thermal end

		return Class.NightVision, Modes.NightVision
	end

	timer.Create("ACF Optic View", 0.1, 0, function()
		if not IsValid(LocalPlayer()) then return end

		local View   = Optics.GetCameraView()
		local Optic  = View and View:GetOptic()
		local Mode   = Optic and View.Controller:GetNW2Int("ACF_OpticMode", Modes.Off) or Modes.Off
		local Sensor, Shows = nil, Modes.Off

		if Mode ~= Modes.Off then Sensor, Shows = Optics.GetSensor(Optic, Mode) end

		SetView(Sensor and Shows or Modes.Off, Sensor)
	end)
end

do -- MARK: Wiremod FLIR restriction
	-- Blocks Wiremod's FLIR view, which highlights every prop, unless the server allows it; thermal vision comes from acf_optic
	local function IsAllowed() return ACF.GetServerBool("AllowWireFLIR", false) end

	-- Covers the wire camera controller, the AIO's FLIR input and the flir_toggle command, which all go through FLIR.start
	local function Detour()
		if not FLIR or not FLIR.start then return end

		local Start Start = ACF.Detours.New("FLIR.start", function(...)
			if not IsAllowed() then return end

			return Start(...)
		end)
	end

	Detour()
	hook.Add("Initialize", "ACF Wire FLIR Restriction", Detour)

	-- Turns off a FLIR view that was already running when the server disallows it
	hook.Add("ACF_OnUpdateServerData", "ACF Wire FLIR Restriction", function(_, Key, Value)
		if Key ~= "AllowWireFLIR" or tobool(Value) then return end
		if FLIR and FLIR.enabled then FLIR.stop() end
	end)
end
