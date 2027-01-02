local ACF = ACF

local function Phrase(Name, ...)
	local Text = language.GetPhrase("acf.menu.control_rods." .. Name)

	return select("#", ...) > 0 and Text:format(...) or Text
end

-- Where the settings get in each other's way, and what the rod does about it
local function GetNotes(Get)
	local Notes = {}
	local MaxUp, MaxDown = Get("MaxUp"), Get("MaxDown")
	local Most = math.max(MaxUp, MaxDown)

	for _, Axis in ipairs({ "Pitch", "Roll", "Yaw" }) do
		local Travel = Get(Axis .. "Travel")

		if Get(Axis) and Travel > Most then Notes[#Notes + 1] = Phrase("travel_short", Axis, Travel, Most) end
	end

	if Get("Pitch") and Get("Roll") then
		local Both, Least = Get("PitchTravel") + Get("RollTravel"), math.min(MaxUp, MaxDown)

		if Both > Least then Notes[#Notes + 1] = Phrase("shared", Both, Least) end
	end

	if Get("Flaps") then
		local Steering = ACF.ControlRodSteering(Get)

		for I, Step in ipairs(ACF.ReadRodSteps(Get("FlapSteps"), ACF.RodFlapSteps)) do
			local Real = ACF.ControlRodFlap(Step.Angle, Steering, MaxUp, MaxDown)

			if Real ~= Step.Angle then Notes[#Notes + 1] = Phrase("flap_short", I, Real, math.abs(Step.Angle) + Steering) end
		end
	end

	return Notes
end

local function AddWang(Line, Value, Min, Max, Decimals, OnSet)
	local Wang = Line:Add("DNumberWang")

	Wang:SetWide(56)
	Wang:SetDecimals(Decimals)
	Wang:SetMinMax(Min, Max)
	Wang:SetValue(Value)
	Wang:Dock(LEFT)

	-- Only once it's typed in, or every digit of it would count
	local function Done()
		local New = math.Clamp(math.Round(tonumber(Wang:GetValue()) or Value, Decimals), Min, Max)

		if New ~= Value then OnSet(New) end
	end

	Wang.OnEnter     = Done
	Wang.OnLoseFocus = Done
	Wang.Up.OnReleased, Wang.Down.OnReleased = Done, Done

	return Wang
end

local function AddText(Line, Text, Width)
	local Label = Line:Add("DLabel")

	Label:SetFont("ACF_Control")
	Label:SetDark(true)
	Label:SetText(Text)
	Label:SetWide(Width)
	Label:DockMargin(6, 0, 0, 0)
	Label:Dock(LEFT)
end

-- A row for every step of a list kept in a text field, with a button to add more and one on each to take it out
local function AddSteps(Card, Rod, Field, Limits, GetName)
	local Box = Card:AddPanel("ACF_Panel")

	local function Save(Steps) Rod:Set(Field, ACF.WriteRodSteps(Steps)) end

	local function Build()
		local Steps = ACF.ReadRodSteps(Rod:Get(Field), Limits)
		local Unit  = ACF.GetAirspeedUnit()

		Box:ClearAll()

		for I, Step in ipairs(Steps) do
			local Line = Box:AddPanel("Panel")

			Line:SetTall(22)
			Line:DockMargin(0, 0, 0, 4)

			AddText(Line, GetName(I, Steps), 58)
			AddWang(Line, Step.Angle, Limits.Min, Limits.Max, 1, function(Value) Step.Angle = Value Save(Steps) end)
			AddText(Line, Phrase("deg"), 26)

			if Limits.Speed and I > 1 then
				AddText(Line, Phrase("from"), 30)
				AddWang(Line, math.Round(Step.Speed * Unit.Scale), 1, math.floor(Limits.Speed * Unit.Scale), 0, function(Value)
					-- Close enough to come back as the same number
					Step.Speed = math.Round(Value / Unit.Scale, 1)
					Save(Steps)
				end)
				AddText(Line, Unit.Name, 30)
			end

			if #Steps > 1 and not (Limits.Speed and I == 1) then
				local Remove = Line:Add("DImageButton")

				Remove:SetImage("icon16/delete.png")
				Remove:SetStretchToFit(false)
				Remove:SetWide(22)
				Remove:Dock(RIGHT)

				function Remove:DoClick()
					table.remove(Steps, I)
					Save(Steps)
				end
			end
		end

		if #Steps < Limits.Most then
			Box:AddButton(Phrase("add_step"), function()
				local Last = Steps[#Steps]

				-- Carries on from the last one
				local Speed = Limits.Speed and math.min(Last.Speed + math.Round(Unit.Step / Unit.Scale, 1), Limits.Speed) or nil

				Steps[#Steps + 1] = { Angle = math.min(Last.Angle + 10, Limits.Max), Speed = Speed }
				Save(Steps)
			end)
		end

		Box:InvalidateLayout()
	end

	-- Next frame, the rows that are changing would go away under their own feet
	local function Rebuild()
		timer.Create("ACF_RodSteps" .. Field, 0, 1, function()
			if IsValid(Box) then Build() end
		end)
	end

	Rod:OnChange(Box, Field, Rebuild)

	if Limits.Speed then cvars.AddChangeCallback("acf_airspeed_unit", Rebuild, "ACF_RodSteps") end

	Build()
end

ACF.Menu.RegisterPage({
	ID       = "acf_control_rod",
	Category = "#acf.menu.aviation",
	Name     = "#acf.menu.control_rods",
	Icon     = "shape_rotate_clockwise",
	Order    = 1,

	Contexts = { Rod = "acf_control_rod" },

	Actions = {
		{ Bind = "left", Context = "Rod", Preview = true, Desc = "Spawn a new control rod, or update the one you're aiming at." },
	},

	Build = function(Menu, Contexts)
		local Rod = Contexts.Rod

		local function Get(Name) return Rod:Get(Name) end

		-- Panels that only show up when what they belong to is picked
		local Parts = {}

		local function Only(When, Panel)
			Parts[#Parts + 1] = { Panel = Panel, When = When }

			return Panel
		end

		local function IsKind(Kind) return function() return Get("Kind") == Kind end end

		local Intro = Menu:AddCard("#acf.menu.control_rods.settings", "#acf.menu.control_rods.desc")
		Intro:AddPresets(Rod)
		ACF.GhostAircraftPart(Rod)

		local Type = Menu:AddCard("#acf.menu.control_rods.type")
		Type:AddField(Rod, "Kind")

		local TypeNote = Type:AddNote("")

		-- Steering
		local Axes = Only(IsKind("Steering"), Menu:AddCard("#acf.menu.control_rods.axes", "#acf.menu.control_rods.axes_desc"))

		for _, Axis in ipairs({ "Pitch", "Roll", "Yaw" }) do
			Axes:AddField(Rod, Axis)
			Only(function() return Get(Axis) end, Axes:AddField(Rod, Axis .. "Travel"))
		end

		Axes:AddField(Rod, "Flaps")
		Axes:AddNote("#acf.menu.control_rods.travel_desc")

		local Flaps = Only(function() return Get("Kind") == "Steering" and Get("Flaps") end, Menu:AddCard("#acf.menu.control_rods.flap_steps", "#acf.menu.control_rods.flap_steps_desc"))

		AddSteps(Flaps, Rod, "FlapSteps", ACF.RodFlapSteps, function(I, Steps)
			return #Steps == 2 and Phrase(I == 1 and "takeoff" or "landing") or Phrase("step", I)
		end)

		-- Swing wing
		local Sweep = Only(IsKind("Sweep"), Menu:AddCard("#acf.menu.control_rods.sweep_steps", "#acf.menu.control_rods.sweep_steps_desc"))

		AddSteps(Sweep, Rod, "SweepSteps", ACF.RodSweepSteps, function(I) return I == 1 and Phrase("slow") or Phrase("step", I) end)

		-- All of them
		local Limits = Menu:AddCard("#acf.menu.control_rods.limits")

		local function Turns() return Get("Kind") ~= "Sweep" end

		Only(Turns, Limits:AddField(Rod, "MaxDown"))
		Only(Turns, Limits:AddField(Rod, "MaxUp"))
		Limits:AddField(Rod, "Rate")

		local Notes = Only(IsKind("Steering"), Limits:AddCallout())

		local Strength = Menu:AddCard("#acf.menu.control_rods.strength", "#acf.menu.control_rods.strength_desc")
		Strength:AddField(Rod, "Diameter")
		Strength:AddField(Rod, "Length")

		local Mass, Bend, Twist = Strength:AddRow(Phrase("weight")), Strength:AddRow(Phrase("bending")), Strength:AddRow(Phrase("twisting"))

		Menu:AddCard("#acf.menu.control_rods.info", "#acf.menu.control_rods.info_desc")

		local function Update()
			if not IsValid(Notes) then return end

			local Kind = Get("Kind")
			local Kg, MaxBend, MaxTwist = ACF.ControlRodSpecs(Get("Diameter"), Get("Length"))
			local List = GetNotes(Get)

			TypeNote:SetText(Phrase(Kind == "Sweep" and "sweep_desc" or Kind == "Airbrake" and "airbrake_desc" or "steering_desc"))

			Mass:SetValue(ACF.FormatMass(Kg))
			Bend:SetValue(("%s ft-lb"):format(string.Comma(math.Round(MaxBend * 0.737562, -1))))
			Twist:SetValue(("%s ft-lb"):format(string.Comma(math.Round(MaxTwist * 0.737562, -1))))

			if List[1] then
				Notes:SetMessage(Color(230, 160, 60), Phrase("clash"), table.concat(List, "\n\n"))
			else
				Notes:SetMessage(Color(90, 180, 110), Phrase("fits"), Phrase("fits_desc"))
			end

			for _, Part in ipairs(Parts) do
				if IsValid(Part.Panel) then Part.Panel:SetVisible(Part.When() and true or false) end
			end

			Menu:InvalidateLayout()
			Menu:InvalidateChildren(true)
		end

		Rod:OnChange("ControlRodPage", nil, Update)
		Update()
	end,
})
