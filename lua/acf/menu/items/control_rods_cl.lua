local ACF = ACF

local function Phrase(Name, ...)
	return language.GetPhrase("acf.menu.control_rods." .. Name):format(...)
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
		local Both = Get("PitchTravel") + Get("RollTravel")

		if Both > math.min(MaxUp, MaxDown) then Notes[#Notes + 1] = Phrase("shared", Both, math.min(MaxUp, MaxDown)) end
	end

	if Get("Flaps") then
		local Steering = ACF.ControlRodSteering(Get)

		for _, Name in ipairs({ "Takeoff", "Landing" }) do
			local Angle = Get(Name .. "Angle")
			local Real  = ACF.ControlRodFlap(Angle, Steering, MaxUp, MaxDown)

			if Real ~= Angle then Notes[#Notes + 1] = Phrase("flap_short", Name, Real, math.abs(Angle) + Steering) end
		end
	end

	return Notes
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

		-- Panels that only show up when something they belong to is ticked
		local Parts = {}

		local function Only(When, ...)
			for _, Panel in ipairs({ ... }) do Parts[#Parts + 1] = { Panel = Panel, When = When } end
		end

		local function Steers() return not Get("Airbrake") and not Get("Sweep") end
		local function Turns() return not Get("Sweep") end

		Menu:AddTitle("#acf.menu.control_rods.settings")
		Menu:AddLabel("#acf.menu.control_rods.desc")
		Menu:AddPresets(Rod)
		ACF.GhostAircraftPart(Rod)

		Menu:AddTitle("#acf.menu.control_rods.axes")
		Menu:AddLabel("#acf.menu.control_rods.axes_desc")

		for _, Axis in ipairs({ "Pitch", "Roll", "Yaw" }) do
			Only(Steers, Menu:AddField(Rod, Axis))
			Only(function() return Steers() and Get(Axis) end, Menu:AddField(Rod, Axis .. "Travel"))
		end

		Only(function() return Steers() and ACF.ControlRodSteering(Get) > 0 end, Menu:AddLabel("#acf.menu.control_rods.travel_desc"))

		Only(Steers, Menu:AddField(Rod, "Flaps"))
		Only(function() return Steers() and Get("Flaps") end, Menu:AddField(Rod, "TakeoffAngle"), Menu:AddField(Rod, "LandingAngle"), Menu:AddLabel("#acf.menu.control_rods.flaps_desc"))

		Only(Turns, Menu:AddField(Rod, "Airbrake"))
		Only(function() return Turns() and Get("Airbrake") end, Menu:AddLabel("#acf.menu.control_rods.airbrake_desc"))

		Menu:AddField(Rod, "Sweep")
		Only(function() return Get("Sweep") end, Menu:AddLabel("#acf.menu.control_rods.sweep_desc"), Menu:AddField(Rod, "SweepSteps"), Menu:AddField(Rod, "Sweep1"))

		for I = 2, 4 do
			Only(function() return Get("Sweep") and Get("SweepSteps") >= I end, Menu:AddField(Rod, "Speed" .. I), Menu:AddField(Rod, "Sweep" .. I))
		end

		Menu:AddTitle("#acf.menu.control_rods.limits")
		Only(Turns, Menu:AddField(Rod, "MaxDown"), Menu:AddField(Rod, "MaxUp"))
		Menu:AddField(Rod, "Rate")

		local Notes = Menu:AddLabel()

		Only(Steers, Notes)

		Menu:AddTitle("#acf.menu.control_rods.strength")
		Menu:AddField(Rod, "Diameter")
		Menu:AddField(Rod, "Length")

		local Stats = Menu:AddLabel()

		Menu:AddLabel("#acf.menu.control_rods.strength_desc")

		local Info = Menu:AddCollapsible("#acf.menu.control_rods.info", nil, "icon16/shape_rotate_clockwise.png")

		Info:AddLabel("#acf.menu.control_rods.info_desc")

		local function Update()
			if IsValid(Stats) then
				local Mass, Bend, Twist = ACF.ControlRodSpecs(Get("Diameter"), Get("Length"))

				Stats:SetText(Phrase("stats", ACF.FormatMass(Mass), math.Round(Bend / 1000, 1), math.Round(Twist / 1000, 1)))
			end

			if IsValid(Notes) then
				local List = GetNotes(Get)

				Notes:SetText(List[1] and table.concat(List, "\n\n") or Phrase("fits"))
			end

			for _, Part in ipairs(Parts) do
				if IsValid(Part.Panel) then Part.Panel:SetVisible(Part.When() and true or false) end
			end

			Menu:InvalidateLayout()
		end

		Rod:OnChange("ControlRodStats", nil, Update)
		Update()
	end,
})
