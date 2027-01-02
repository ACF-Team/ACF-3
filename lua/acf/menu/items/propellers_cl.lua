local ACF = ACF

local NToLbf      = 0.224809
local HpToW       = 745.7
local KnotsToMs   = 0.514444
local InchToMeter = 0.0254
local SoundSpeed  = 343
local AirDensity  = 1.225

local ThrustColor = Color(65, 65, 255)
local PowerColor  = Color(255, 65, 65)
local EngineColor = Color(127, 127, 127)
local GoodColor   = Color(70, 160, 80)
local BadColor    = Color(215, 130, 30)

-- What the propeller is tried out with. Nothing about these is spawned
local TryPower = CreateClientConVar("acf_menu_propeller_power", "180", true, false, "Engine power the ACF menu works propellers out with, in horsepower.", 5, 5000)
local TryRPM   = CreateClientConVar("acf_menu_propeller_rpm", "2400", true, false, "Speed the ACF menu works propellers out with, in RPM.", 200, 6000)

local function Phrase(Name) return language.GetPhrase("acf.menu.propellers." .. Name) end

local function FormatThrust(Newtons)
	return Phrase("thrust"):format(string.Comma(math.Round(Newtons * NToLbf)), Newtons / 1000)
end

-- Blade angles it can have, finest and coarsest
local function GetAngles(Prop)
	if Prop:Get("PitchMode") ~= "Variable" and Prop:Get("PitchMode") ~= "ConstantSpeed" then
		return Prop:Get("Pitch"), Prop:Get("Pitch")
	end

	local A, B = Prop:Get("PitchMin"), Prop:Get("PitchMax")

	return math.min(A, B), math.max(A, B)
end

-- What's wrong with it, if anything: a header and what to do about it. Standing is what it does before it moves, Best the most power it ever takes
local function GetVerdict(TipMach, Power, RPM, Standing, Best, Fixed)
	local Headers, Found = {}, {}

	local function Add(Name, ...)
		Headers[#Headers + 1] = Phrase("verdict_" .. Name):format(...)
		Found[#Found + 1]     = Phrase("verdict_" .. Name .. "_desc" .. (Fixed and Name ~= "tips" and "_fixed" or ""))
	end

	if TipMach > 0.95 then Add("tips", TipMach) end

	if Standing.RPM < RPM * 0.8 then
		Add("heavy", Standing.RPM)
	elseif Best < Power * 0.75 then
		Add("light", Best / Power * 100)
	end

	if not Found[1] then return GoodColor, Phrase("verdict_good"), Phrase("verdict_good_desc") end

	return BadColor, table.concat(Headers, "\n"), table.concat(Found, "\n\n")
end

ACF.Menu.RegisterPage({
	ID       = "acf_propeller",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.propellers",
	Icon     = "arrow_rotate_clockwise",
	Order    = 2,

	Contexts = { Prop = "acf_propeller" },

	Actions = {
		{ Bind = "left",  Context = "Prop", Preview = true, Desc = "Spawn a new propeller, or update the one you're aiming at." },
		{ Bind = "right", Commit = "link", Desc = "Select a propeller, then a gearbox, to link them (hold R to unlink)." },
	},

	Build = function(Menu, Contexts)
		local Flight = ACF.Flight
		local Prop   = Contexts.Prop

		local Width = Menu:GetWide() - 24 -- what the cards leave

		local Intro = Menu:AddCard("#acf.menu.propellers.settings", "#acf.menu.propellers.desc")
		Intro:AddPresets(Prop)
		ACF.GhostAircraftPart(Prop)

		local Shape   = Menu:AddCard("#acf.menu.propellers.shape")
		local Drawing = Shape:AddVisualizer()
		local Shown   = 0 -- blade angle in the drawing

		Drawing:SetTall(Width * 0.55)
		Drawing:SetDrawFunc(function(Panel, W, H)
			local Low, High = GetAngles(Prop)

			ACF.DrawPropeller(Panel, W, H, math.Round(Prop:Get("Blades")), Prop:Get("BladeWidth"), Low, High, Shown, Prop:Get("Ducted"))
		end)

		Shape:AddField(Prop, "Diameter")
		Shape:AddField(Prop, "Blades")
		Shape:AddField(Prop, "BladeWidth")
		Shape:AddNote("#acf.menu.propellers.width_desc")
		Shape:AddField(Prop, "Reverse")
		ACF.Menu.AddTitledField(Shape, Prop, "Design")

		local Angles = Menu:AddCard("#acf.menu.propellers.angles")
		ACF.Menu.AddTitledField(Angles, Prop, "PitchMode")

		local ModeDesc = Angles:AddNote()
		local Pitch    = Angles:AddField(Prop, "Pitch")
		local Moving   = { Angles:AddField(Prop, "PitchMin"), Angles:AddField(Prop, "PitchMax"), Angles:AddField(Prop, "PitchRate") }
		local Governor = Angles:AddField(Prop, "GovernorRPM")

		local Try     = Menu:AddCard("#acf.menu.propellers.try", "#acf.menu.propellers.try_desc")
		local Power   = Try:AddSlider("#acf.menu.propellers.try_power", 5, 3000)
		local RPM     = Try:AddSlider("#acf.menu.propellers.try_rpm", 200, 4000)
		local Verdict = Try:AddCallout()

		local Pull = Try:AddRow(Phrase("stats_static"))
		local Tips = Try:AddRow(Phrase("stats_tips"))
		local Size = Try:AddRow(Phrase("stats_pitch"))
		local Mass = Try:AddRow(Phrase("stats_mass"))

		local Speed = Menu:AddCard("#acf.menu.propellers.graph", "#acf.menu.propellers.graph_desc")
		local Graph = Speed:AddPaddedGraph(Width * 0.58)

		Menu:AddCard("#acf.menu.propellers.info", "#acf.menu.propellers.info_desc")

		local Wanted -- blade count and width the table is still being worked out for

		local function Plot(Tab, Fixed, Governed)
			local D         = Prop:Get("Diameter") * InchToMeter
			local Low, High = GetAngles(Prop)
			local Most      = TryPower:GetFloat()
			local Turning   = Governed and Prop:Get("GovernorRPM") or TryRPM:GetFloat()
			local TipMach   = math.pi * D * Turning / 60 / SoundSpeed
			local Thrusts, Powers = {}, {}
			local Standing, Best, Peak = nil, 0, 1
			local Unit = ACF.GetAirspeedUnit()

			for Knots = 0, 600, 5 do
				local Thrust, Took, Speed, Beta = Flight.MatchPropeller(Tab, D, Low, High, Most * HpToW, Turning, Knots * KnotsToMs, AirDensity)

				Thrust, Took = Thrust * NToLbf, Took / HpToW
				Standing = Standing or { Thrust = Thrust, Power = Took, RPM = Speed, Beta = Beta }

				if Thrust <= 0 then break end -- As fast as it can push

				Thrusts[#Thrusts + 1] = { x = Knots * Unit.Scale, y = Thrust }
				Powers[#Powers + 1]   = { x = Knots * Unit.Scale, y = Took }
				Best = math.max(Best, Took)
				Peak = math.max(Peak, Thrust, Took)
			end

			Shown = Standing.Beta

			Graph:Clear()
			Graph:SetXLabel(Phrase("airspeed"):format(Unit.Name))
			Graph:SetXSpacing(Unit.Grid)
			Graph:SetXRange(0, math.max(#Thrusts * 5, 50) * Unit.Scale)
			Graph:SetYRange(0, math.max(Peak, Most) * 1.15)
			Graph:SetYSpacing(10 ^ math.floor(math.log10(math.max(Peak, Most) * 0.7)))
			Graph:PlotLimitLine("Engine", true, Most, EngineColor)
			Graph:PlotTable(Phrase("graph_thrust"), Thrusts, ThrustColor)
			Graph:PlotTable(Phrase("graph_power"), Powers, PowerColor)

			-- One value on each line, or there's no telling which is which
			local function PlotMark(Name, Line, Share, Tint)
				local Mark = Line[math.max(math.Round(#Line * Share), 1)]

				if Mark then Graph:PlotPoint(Phrase(Name):format(string.Comma(math.Round(Mark.y)), math.Round(Mark.x), Unit.Name), Mark.x, Mark.y, Tint) end
			end

			PlotMark("mark_thrust", Thrusts, 0.25, ThrustColor)
			PlotMark("mark_power", Powers, 0.7, PowerColor)

			local Inches = Prop:Get("Diameter")
			local Travel = 0.75 * math.pi * Inches * math.tan(math.rad(Prop:Get("Pitch")))
			local Weight = Flight.PropellerMass(D, math.Round(Prop:Get("Blades")), Prop:Get("BladeWidth"), Fixed, Prop:Get("Ducted"))

			Pull:SetValue(FormatThrust(Standing.Thrust / NToLbf), Phrase("note_static"):format(Standing.RPM, Standing.Power))
			Tips:SetValue(Phrase("tip_speed"):format(TipMach), Phrase("note_tips"):format(Turning))
			Mass:SetValue(Phrase("mass"):format(string.Comma(math.Round(Weight * 2.20462)), ACF.FormatMass(Weight)))
			Size:SetValue(Phrase("size"):format(math.Round(Inches), math.Round(Travel)), Phrase("note_pitch"))
			Size:SetVisible(Fixed)

			Verdict:SetMessage(GetVerdict(TipMach, Most, Turning, Standing, Best, Fixed))
		end

		local function Update()
			if not IsValid(Graph) then return end

			local Mode     = Prop:Get("PitchMode")
			local Governed = Mode == "ConstantSpeed"
			local Fixed    = not Governed and Mode ~= "Variable"

			-- Only what does something for this kind of propeller
			Pitch:SetVisible(Fixed)
			Governor:SetVisible(Governed)
			RPM:SetVisible(not Governed) -- It holds its own

			for _, Panel in ipairs(Moving) do Panel:SetVisible(not Fixed) end

			ModeDesc:SetText(Phrase("modes." .. (Governed and "constant_speed" or Fixed and "fixed" or "variable")))

			local Blades, Wide = math.Round(Prop:Get("Blades")), Prop:Get("BladeWidth")
			local Tab = Flight.GetPropTable(Blades, Wide)

			Wanted = not Tab and { Blades, Wide } or nil

			if Tab then
				Plot(Tab, Fixed, Governed)
			else
				Graph:Clear()
				Shown = GetAngles(Prop)
				Verdict:SetMessage(EngineColor, Phrase("working"), Phrase("working_desc"))
			end

			Menu:InvalidateLayout()
		end

		-- Blades nobody tried before take a few seconds to work out
		function Graph:Think()
			if Wanted and Flight.GetPropTable(Wanted[1], Wanted[2]) then Update() end
		end

		Power:SetValue(TryPower:GetFloat())
		RPM:SetValue(TryRPM:GetFloat())

		function Power:OnValueChanged(Value) TryPower:SetFloat(math.Round(Value)) Update() end
		function RPM:OnValueChanged(Value) TryRPM:SetFloat(math.Round(Value)) Update() end

		cvars.AddChangeCallback("acf_airspeed_unit", Update, "ACF_PropellerStats")
		Prop:OnChange("PropellerStats", nil, Update)
		Update()
	end,
})
