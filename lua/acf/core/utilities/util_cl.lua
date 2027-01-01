local ACF = ACF

do -- Custom fonts
	surface.CreateFont("ACF_Title", {
		font = "Roboto",
		size = 18,
		weight = 850,
		antialias = true,
	})

	surface.CreateFont("ACF_Label", {
		font = "Roboto",
		size = 14,
		weight = 650,
		antialias = true,
	})

	surface.CreateFont("ACF_Control", {
		font = "Roboto",
		size = 14,
		weight = 550,
		antialias = true,
	})
end

-- Wiki renderer
do
	function ACF.OpenWikiArticle(Article)
		local URL = "https://acf-team.github.io/Wiki/" .. Article
		local Panel = vgui.Create("DPanel")
		local startTime = SysTime()

		Panel:SetSize(ScrW() * 0.85, ScrH() * 0.85)
		Panel:Center()
		Panel:MakePopup()

		local BackColor = color_white:Copy()
		BackColor.a = 0
		local Back = Panel:Add("DButton")
		Back:Dock(TOP)
		Back:SetPaintBackground(false)
		Back:SetColor(BackColor)
		Back:SetText("Exit")
		Back:SetFont("ACF_Title")
		function Back:DoClick()
			Panel:Remove()
		end

		local HTML = Panel:Add("DHTML")
		HTML:Dock(FILL)
		HTML:OpenURL(URL)
		HTML:DockMargin(16, 16, 16, 16)

		local DHTML_Paint = HTML.Paint
		function HTML:Paint(W, H)
			DHTML_Paint(self, W, H)
		end

		function Panel:Paint(W, H)
			Derma_DrawBackgroundBlur(self, startTime)
			BackColor.a = math.ease.InCubic(math.Clamp(SysTime() - startTime - 0.6, 0, 1)) * 255
			Back:SetColor(BackColor)

			local Size = ScrH() * 0.05
			local CenterX, CenterY = W / 2, H / 2
			local Radius = Size / 2
			local Spokes = 12
			local Time = SysTime()
			for I = 0, Spokes - 1 do
				local Angle = math.rad((I / Spokes) * 360 - 90)
				local Frac = 1 - (((I / Spokes) + Time * 1.5) % 1)
				local Alpha = Frac * 100
				local Thick = Size * 0.02
				local InnerRadius = Radius * 0.4
				local OuterRadius = Radius * 0.85
				local X1 = CenterX + math.cos(Angle) * InnerRadius
				local Y1 = CenterY + math.sin(Angle) * InnerRadius
				local X2 = CenterX + math.cos(Angle) * OuterRadius
				local Y2 = CenterY + math.sin(Angle) * OuterRadius
				surface.SetDrawColor(255, 255, 255, Alpha)
				surface.DrawLine(X1, Y1, X2, Y2)
				for T = -Thick / 2, Thick / 2 do
					local Offset = math.abs(Angle) < math.rad(45) or math.abs(Angle - math.pi) < math.rad(45)
					if Offset then
						surface.DrawLine(X1, Y1 + T, X2, Y2 + T)
					else
						surface.DrawLine(X1 + T, Y1, X2 + T, Y2)
					end
				end
			end
		end
	end
end

do -- Panel helpers
	local Sorted = {}

	function ACF.LoadSortedList(Panel, List, Member, IconMember, LabelMember)
		local Data = Sorted[List]

		if not Data then
			local Choices = {}
			local Count = 0

			for _, Value in pairs(List) do
				if Value.SuppressLoad then continue end

				Count = Count + 1

				Choices[Count] = Value
			end

			table.SortByMember(Choices, Member, true)

			Data = {
				Choices = Choices,
				Index = 1,
			}

			Sorted[List] = Data
		end

		local Current = Data.Index

		Panel.ListData = Data

		Panel:Clear()

		for Index, Value in ipairs(Data.Choices) do
			Panel:AddChoice(Value[LabelMember or "Name"], Value, Index == Current,
				IconMember and Value[IconMember] or nil)
		end
	end

	--- Initializes the base menu panel for an ACF tool menu.
	--- @param Panel panel The base panel to build the menu off of.
	--- @param GlobalID? string The identifier in the ACF global table where a reference to the menu panel should be stored. If not provided, will simply not be a singleton instance
	--- @param ReloadCommand? string A concommand string to automatically add a button and concommand to refresh this menu.
	function ACF.InitMenuBase(Panel, GlobalID, ReloadCommand)
		if not IsValid(Panel) then return end

		local Menu
		if GlobalID then
			Menu = ACF[GlobalID]

			-- MARCH: Adjusted this to remove the old panel and recreate it, rather than calling ClearAll
			-- Because otherwise auto-refresh doesn't work.
			-- If that breaks something else sorry, but we need something that allows auto-refresh to work so don't just revert this
			if IsValid(Menu) then
				Menu:Remove()
				Menu = nil
			end
		end

		Menu = vgui.Create("ACF_Panel")
		Menu.Panel = Panel

		Panel:AddItem(Menu)

		if GlobalID then
			ACF[GlobalID] = Menu

			if ReloadCommand then
				concommand.Add(ReloadCommand, function()
					if not IsValid(ACF[GlobalID]) then return end

					local CreateMenuFunc = ACF["Create" .. GlobalID]
					CreateMenuFunc(ACF[GlobalID].Panel)
				end)
			end

			if ReloadCommand then
				Menu:AddMenuReload(ReloadCommand)
			end
		end

		return Menu
	end
end

do -- Default gearbox menus
	local Classes  = ACF.Classes
	local Values   = {}
	local Scalars  = { "FinalDrive", "Reverse", "MinRPM", "MaxRPM" }
	local UnitMult = 10.936 -- Unit of the shift speeds in Values, km/h is set by default

	--- Starts the gear sliders from the context's settings instead of the last ones used for its gearbox group
	function ACF.LoadGearboxValues(Ctx)
		local Gearbox = Ctx:Get("Gearbox")
		if not Gearbox then return end

		local GroupID = Classes.GetTypeName(Classes.GetBaseClass(Gearbox:GetType()))
		local Gears, Shifts = Ctx:Get("Gears"), Ctx:Get("ShiftPoints")
		local Data = Values[GroupID] or {}

		Values[GroupID] = Data

		-- Both are the number 0 on a context that was never saved
		for I, Ratio in ipairs(istable(Gears) and Gears or {}) do Data["Gear" .. I] = Ratio end
		for I, Point in ipairs(istable(Shifts) and Shifts or {}) do Data["Shift" .. I] = Point / UnitMult end
		for _, Name in ipairs(Scalars) do Data[Name] = Ctx:Get(Name) end
	end

	local function AddRatioHelp(GearBase, UseRealisticRatios)
		GearBase:AddHelp(UseRealisticRatios and "#acf.menu.gearboxes.ratio_help_realistic" or "#acf.menu.gearboxes.ratio_help_legacy")
	end

	-- To the digits that tell ratios apart, small ones included
	local function NiceRatio(Ratio)
		if Ratio >= 10 then return math.Round(Ratio, 1) end
		if Ratio >= 1 then return math.Round(Ratio, 2) end

		return math.Round(Ratio, 2 - math.floor(math.log10(Ratio)))
	end

	-- What gearing does to torque, in the format the menu shows ratios in. Low and High are stored (legacy) ratios
	-- with the final drive: the same for a gear, the ends of its range for a CVT.
	local function TorqueText(Low, High, UseRealisticRatios)
		if Low == 0 then return language.GetPhrase("acf.menu.gearboxes.torque_none") end

		local Mode = UseRealisticRatios and "realistic" or "legacy"
		local LowShown, HighShown = ACF.ConvertGearRatio(math.abs(Low), UseRealisticRatios, ACF.GearRatioDecimals),
			ACF.ConvertGearRatio(math.abs(High), UseRealisticRatios, ACF.GearRatioDecimals)
		local Text

		if Low ~= High then
			LowShown, HighShown = NiceRatio(LowShown), NiceRatio(HighShown)
			Text = language.GetPhrase("acf.menu.gearboxes.torque_range_" .. Mode):format(LowShown, HighShown, LowShown, HighShown)
		else
			Text = language.GetPhrase("acf.menu.gearboxes.torque_" .. Mode):format(NiceRatio(LowShown), NiceRatio(LowShown))
		end

		return Low < 0 and language.GetPhrase("acf.menu.gearboxes.torque_backwards"):format(Text) or Text
	end

	-- What a slider's value is stored as, and the value to show for it
	local function ReadRatio(Value, UseRealisticRatios, Limits)
		local Ratio = ACF.ClampGearRatio(ACF.ConvertGearRatio(math.Round(Value, 2), UseRealisticRatios, ACF.GearRatioDecimals), Limits)

		return Ratio, math.Round(ACF.ConvertGearRatio(Ratio, UseRealisticRatios), 2)
	end

	--- Sets the line under each gear's slider to what the gear does to torque with the final drive, so nobody has
	--- to multiply them. Labels are keyed like their gears in Values, which holds stored (legacy) ratios.
	local function UpdateTorqueLabels(Labels, Values, UseRealisticRatios)
		local FinalDrive = Values.FinalDrive or 1

		for Variable, Label in pairs(Labels) do
			local Ratio = Values[Variable] * FinalDrive

			Label:SetText(TorqueText(Ratio, Ratio, UseRealisticRatios))
		end
	end

	do -- Manual Gearbox Menu
		function ACF.ManualGearboxMenu(Class, _, Menu, Ctx, UseRealisticRatios)
			local MinGear, MaxGear   = ACF.GetGearRatioLimits(Class.GearRatios, UseRealisticRatios)
			local MinFinal, MaxFinal = ACF.GetGearRatioLimits(Class.FinalRatios, UseRealisticRatios)

			local Gears = Class.CanSetGears and (Ctx:Get("GearAmount") or 3) or Class.Gears.Max
			local GearBase = Menu:AddCollapsible("#acf.menu.gearboxes.gear_settings", nil, "icon16/cog_edit.png")
			AddRatioHelp(GearBase, UseRealisticRatios)

			local ClassID = Classes.GetTypeName(Class:GetType())
			Values[ClassID] = Values[ClassID] or {}

			local ValuesData = Values[ClassID]

			-- ValuesData holds stored (legacy) ratios so toggling the realistic display keeps their meaning
			local GearValues = {}
			local Labels     = {}
			local function PushGears()
				local Arr = {}
				for I = 1, Gears do Arr[I] = GearValues[I] or 0 end
				Ctx:Set("Gears", Arr)
			end

			for I = 1, Gears do
				local Variable = "Gear" .. I
				local Default  = Class.CanSetGears and I * 0.1 or I == 1 and 1 or -1 -- One that doesn't shift only reverses

				ValuesData[Variable] = ACF.ClampGearRatio(ValuesData[Variable] or Default, Class.GearRatios)

				GearValues[I] = ValuesData[Variable]

				local SliderName = language.GetPhrase("acf.menu.gearboxes.gear_number"):format(I)
				local Control = GearBase:AddSlider(SliderName, MinGear, MaxGear, 2)
				Control:SetValue(ACF.ConvertGearRatio(ValuesData[Variable], UseRealisticRatios))
				Labels[Variable] = GearBase:AddLabel()

				function Control:OnValueChanged(Value)
					local Ratio, Shown = ReadRatio(Value, UseRealisticRatios, Class.GearRatios)

					self:SetValue(Shown)
					ValuesData[Variable] = Ratio
					GearValues[I] = Ratio
					PushGears()
					UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
				end
			end

			ValuesData.FinalDrive = ACF.ClampGearRatio(ValuesData.FinalDrive or 1, Class.FinalRatios)

			local FinalDrive = GearBase:AddSlider("#acf.menu.gearboxes.final_drive", MinFinal, MaxFinal, 2)
			FinalDrive:SetValue(ACF.ConvertGearRatio(ValuesData.FinalDrive, UseRealisticRatios))

			function FinalDrive:OnValueChanged(Value)
				local Ratio, Shown = ReadRatio(Value, UseRealisticRatios, Class.FinalRatios)

				self:SetValue(Shown)
				ValuesData.FinalDrive = Ratio
				Ctx:Set("FinalDrive", ValuesData.FinalDrive)
				UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
			end

			PushGears()
			Ctx:Set("FinalDrive", ValuesData.FinalDrive)
			UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
		end
	end

	do -- Differential Gearbox Menu
		function ACF.DifferentialGearboxMenu(Class, Data, Menu, Ctx, UseRealisticRatios)
			ACF.ManualGearboxMenu(Class, Data, Menu, Ctx, UseRealisticRatios)

			local DiffSlip = Menu:AddSlider("#acf.menu.gearboxes.diff_slip", 0, 1, 2)

			function DiffSlip:OnValueChanged(Value)
				Ctx:Set("DiffSlip", math.Round(Value, 2))
			end

			Menu:AddHelp("#acf.menu.gearboxes.diff_slip_desc")
			DiffSlip:SetValue(Ctx:Get("DiffSlip") or 1)
		end
	end

	do -- CVT Gearbox Menu
		local CVTData = {
			{
				Name = "#acf.menu.gearboxes.reverse_gear", -- Gear 1 is the CVT's own ratio, set as it drives
				Variable = "Gear2",
				Decimals = 2,
				Default = -1,
			},
			{
				Name = "#acf.menu.gearboxes.min_target_rpm",
				Variable = "MinRPM",
				Min = 1,
				Max = 9900,
				Decimals = 0,
				Default = 3000,
			},
			{
				Name = "#acf.menu.gearboxes.max_target_rpm",
				Variable = "MaxRPM",
				Min = 101,
				Max = 10000,
				Decimals = 0,
				Default = 5000,
			},
			{
				Name = "#acf.menu.gearboxes.final_drive",
				Variable = "FinalDrive",
				Decimals = 2,
				Default = 1,
			},
		}

		function ACF.CVTGearboxMenu(Class, _, Menu, Ctx, UseRealisticRatios)
			local MinGear, MaxGear   = ACF.GetGearRatioLimits(Class.GearRatios, UseRealisticRatios)
			local MinFinal, MaxFinal = ACF.GetGearRatioLimits(Class.FinalRatios, UseRealisticRatios)

			local GearBase = Menu:AddCollapsible("#acf.menu.gearboxes.gear_settings", nil, "icon16/cog_edit.png")
			AddRatioHelp(GearBase, UseRealisticRatios)

			local ClassID = Classes.GetTypeName(Class:GetType())
			Values[ClassID] = Values[ClassID] or {}

			local ValuesData = Values[ClassID]

			-- CVT gear 1 is always 1:1; gear 2 is the user-set ratio. Ratio entries in ValuesData are stored
			-- (legacy) ratios, converted only for display.
			local function PushGears()
				Ctx:Set("Gears", { 1, ValuesData.Gear2 or -1 })
			end

			local Labels     = {}
			local DriveLabel = GearBase:AddLabel() -- The range it picks from itself

			local function UpdateTorque()
				local FinalDrive = ValuesData.FinalDrive or 1
				local Low, High  = Class.LowestRatio * FinalDrive, ACF.MaxCVTRatioLegacy * FinalDrive

				DriveLabel:SetText(TorqueText(Low, High, UseRealisticRatios))
				UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
			end

			for _, GearData in ipairs(CVTData) do
				local Variable = GearData.Variable
				local IsRatio  = not GearData.Min -- MinRPM / MaxRPM are RPM fields, not ratios
				local IsFinal  = Variable == "FinalDrive"
				local Limits   = IsFinal and Class.FinalRatios or Class.GearRatios

				if not ValuesData[Variable] then
					ValuesData[Variable] = GearData.Default
				end

				if IsRatio then ValuesData[Variable] = ACF.ClampGearRatio(ValuesData[Variable], Limits) end

				local Control = GearBase:AddSlider(GearData.Name, GearData.Min or IsFinal and MinFinal or MinGear,
					GearData.Max or IsFinal and MaxFinal or MaxGear, GearData.Decimals)
				Control:SetValue(IsRatio and ACF.ConvertGearRatio(ValuesData[Variable], UseRealisticRatios) or ValuesData[Variable])

				if Variable == "Gear2" then Labels[Variable] = GearBase:AddLabel() end

				function Control:OnValueChanged(Value)
					local Stored, Shown = math.Round(Value, GearData.Decimals)

					if IsRatio then Stored, Shown = ReadRatio(Value, UseRealisticRatios, Limits) end

					self:SetValue(Shown or Stored)
					ValuesData[Variable] = Stored

					if Variable == "Gear2" then
						PushGears()
					else
						Ctx:Set(Variable, ValuesData[Variable])
					end

					if IsRatio then UpdateTorque() end
				end
			end

			PushGears()
			Ctx:Set("MinRPM", ValuesData.MinRPM)
			Ctx:Set("MaxRPM", ValuesData.MaxRPM)
			Ctx:Set("FinalDrive", ValuesData.FinalDrive)
			UpdateTorque()
		end
	end

	do -- Automatic Gearbox Menu
		local AutoData = {
			{
				Name = "#acf.menu.gearboxes.reverse_gear",
				Variable = "Reverse",
				Decimals = 2,
				Default = -1,
			},
			{
				Name = "#acf.menu.gearboxes.final_drive",
				Variable = "FinalDrive",
				Decimals = 2,
				Default = 1,
			},
		}

		local GenData = {
			{
				Name = "#acf.menu.gearboxes.upshift_rpm",
				Variable = "UpshiftRPM",
				Tooltip = "#acf.menu.gearboxes.upshift_rpm_desc",
				Min = 0,
				Max = 10000,
				Decimals = 0,
				Default = 5000,
			},
			{
				Name = "#acf.menu.gearboxes.total_ratio",
				Variable = "TotalRatio",
				Tooltip = "#acf.menu.gearboxes.total_ratio_desc",
				Decimals = 2,
				Default = 0.1,
			},
			{
				Name = "#acf.menu.gearboxes.wheel_diameter",
				Variable = "WheelDiameter",
				Tooltip = "#acf.menu.gearboxes.wheel_diameter_desc",
				Min = 0,
				Max = 1000,
				Decimals = 2,
				Default = 30,
			},
		}

		function ACF.AutomaticGearboxMenu(Class, _, Menu, Ctx, UseRealisticRatios)
			local MinGear, MaxGear   = ACF.GetGearRatioLimits(Class.GearRatios, UseRealisticRatios)
			local MinFinal, MaxFinal = ACF.GetGearRatioLimits(Class.FinalRatios, UseRealisticRatios)

			local Gears = Class.CanSetGears and (Ctx:Get("GearAmount") or 3) or Class.Gears.Max
			local GearBase = Menu:AddCollapsible("#acf.menu.gearboxes.gear_settings", nil, "icon16/cog_edit.png")
			AddRatioHelp(GearBase, UseRealisticRatios)

			local ClassID = Classes.GetTypeName(Class:GetType())
			Values[ClassID] = Values[ClassID] or {}

			local ValuesData = Values[ClassID]

			local GearValues  = {}
			local ShiftValues = {}
			local ShiftWangs  = {}
			local Labels      = {}

			-- Ratio entries in ValuesData are stored (legacy) ratios, converted only for display
			local function PushGears()
				local Arr = {}
				for I = 1, Gears do Arr[I] = GearValues[I] or 0 end
				Ctx:Set("Gears", Arr)
			end

			local function PushShifts()
				local Arr = {}
				for I = 1, Gears do Arr[I] = (ShiftValues[I] or (I * 10)) * UnitMult end
				Ctx:Set("ShiftPoints", Arr)
			end

			GearBase:AddLabel("#acf.menu.gearboxes.upshift_speed_unit")

			local Unit = GearBase:AddComboBox()
			Unit:AddChoice("#acf.menu.gearboxes.kph", 10.936)
			Unit:AddChoice("#acf.menu.gearboxes.mph", 17.6)
			Unit:AddChoice("#acf.menu.gearboxes.gmu", 1)

			function Unit:OnSelect(_, _, Mult)
				if UnitMult == Mult then return end

				local Delta = UnitMult / Mult

				for I = 1, Gears do
					local New = (ShiftValues[I] or (I * 10)) * Delta
					ShiftValues[I] = New
					if IsValid(ShiftWangs[I]) then ShiftWangs[I]:SetValue(New) end
				end

				UnitMult = Mult
				PushShifts()
			end

			for I = 1, Gears do
				local GearVar = "Gear" .. I

				ValuesData[GearVar] = ACF.ClampGearRatio(ValuesData[GearVar] or I * 0.1, Class.GearRatios)

				GearValues[I] = ValuesData[GearVar]

				local GearName = language.GetPhrase("acf.menu.gearboxes.gear_number"):format(I)
				local Gear = GearBase:AddSlider(GearName, MinGear, MaxGear, 2)
				Gear:SetValue(ACF.ConvertGearRatio(ValuesData[GearVar], UseRealisticRatios))
				Labels[GearVar] = GearBase:AddLabel()

				function Gear:OnValueChanged(Value)
					local Ratio, Shown = ReadRatio(Value, UseRealisticRatios, Class.GearRatios)

					self:SetValue(Shown)
					ValuesData[GearVar] = Ratio
					GearValues[I] = Ratio
					PushGears()
					UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
				end

				local ShiftVar = "Shift" .. I

				if not ValuesData[ShiftVar] then
					ValuesData[ShiftVar] = I * 10
				end

				ShiftValues[I] = ValuesData[ShiftVar]

				local ShiftName = language.GetPhrase("acf.menu.gearboxes.gear_upshift_speed"):format(I)
				local Shift = GearBase:AddNumberWang(ShiftName, 0, 9999, 2)
				Shift:HideWang()
				Shift:SetValue(ValuesData[ShiftVar])
				ShiftWangs[I] = Shift

				function Shift:OnValueChanged(Value)
					ValuesData[ShiftVar] = math.Round(Value, 2)
					ShiftValues[I] = ValuesData[ShiftVar]
					PushShifts()
				end
			end

			for _, GearData in ipairs(AutoData) do
				local Variable = GearData.Variable -- Reverse / FinalDrive (entity fields)
				local IsFinal  = Variable == "FinalDrive"
				local Limits   = IsFinal and Class.FinalRatios or Class.GearRatios

				ValuesData[Variable] = ACF.ClampGearRatio(ValuesData[Variable] or GearData.Default, Limits)

				local Control = GearBase:AddSlider(GearData.Name, IsFinal and MinFinal or MinGear, IsFinal and MaxFinal or MaxGear, GearData.Decimals)
				Control:SetValue(ACF.ConvertGearRatio(ValuesData[Variable], UseRealisticRatios))

				if Variable == "Reverse" then Labels[Variable] = GearBase:AddLabel() end

				function Control:OnValueChanged(Value)
					local Ratio, Shown = ReadRatio(Value, UseRealisticRatios, Limits)

					self:SetValue(Shown)
					ValuesData[Variable] = Ratio
					Ctx:Set(Variable, Ratio)
					UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
				end
			end

			UpdateTorqueLabels(Labels, ValuesData, UseRealisticRatios)
			Unit:ChooseOptionID(1)

			-----------------------------------

			local GenBase = Menu:AddCollapsible("#acf.menu.gearboxes.shift_point_generator", nil, "icon16/chart_curve_edit.png")

			for _, PanelData in ipairs(GenData) do
				local Variable = PanelData.Variable

				if not ValuesData[Variable] then
					ValuesData[Variable] = PanelData.Default
				end

				local IsRatio = Variable == "TotalRatio"
				local Panel = GenBase:AddNumberWang(PanelData.Name, PanelData.Min, PanelData.Max, PanelData.Decimals)
				Panel:HideWang()
				Panel:SetValue(IsRatio and ACF.ConvertGearRatio(ValuesData[Variable], UseRealisticRatios) or ValuesData[Variable])

				function Panel:OnValueChanged(Value)
					Value = math.Round(Value, PanelData.Decimals)
					ValuesData[Variable] = IsRatio and ACF.ConvertGearRatio(Value, UseRealisticRatios, ACF.GearRatioDecimals) or Value
				end

				if PanelData.Tooltip then
					Panel:SetTooltip(PanelData.Tooltip)
				end
			end

			local Button = GenBase:AddButton("#acf.menu.gearboxes.calculate")

			function Button:DoClickInternal()
				local UpshiftRPM = ValuesData.UpshiftRPM
				local TotalRatio = ValuesData.TotalRatio
				local FinalDrive = ValuesData.FinalDrive
				local WheelDiameter = ValuesData.WheelDiameter
				local Multiplier = math.pi * UpshiftRPM * WheelDiameter / (60 * UnitMult) * TotalRatio * FinalDrive

				for I = 1, Gears do
					local Gear  = ValuesData["Gear" .. I]
					local Speed = Multiplier * Gear

					ValuesData["Shift" .. I] = Speed
					ShiftValues[I] = Speed
					if IsValid(ShiftWangs[I]) then ShiftWangs[I]:SetValue(Speed) end
				end

				PushShifts()
			end

			PushGears()
			PushShifts()
			Ctx:Set("Reverse", ValuesData.Reverse or -1)
			Ctx:Set("FinalDrive", ValuesData.FinalDrive or 1)
		end
	end
end

do -- Default turret menus
	local Classes	= ACF.Classes
	local GraphBlue	= Color(65, 65, 200)
	local GraphRed	= Color(200, 65, 65)

	-- SetValue skips OnValueChanged on an unchanged value, which would leave the context holding a stale one
	local function RestoreSlider(Slider, Value)
		local Old = Slider:GetValue()

		Slider:SetValue(Value)

		if Slider:GetValue() == Old then Slider:OnValueChanged(Old) end
	end

	do	-- Turret ring
		local Orange	= Color(255, 127, 0)
		local Red		= Color(255, 0, 0)
		local Green		= Color(0, 255, 0)

		function ACF.CreateTurretMenu(Data, Menu, Ctx)
			local TurretClass	= Classes.GetTypeByName("ACF.Turrets.Drive")
			Ctx:Set("Turret", { Type = Classes.GetTypeName(Data), Data = {} })

			-- Ring diameter / arc / max speed live on one shared acf_turret context, but should be
			-- remembered per drive type (horizontal vs vertical). Persist them in page UI state keyed by
			-- the turret type id; the sliders restore from here (and still write the active value to the
			-- context for spawning).
			local function SaveSetting(Field, Value)
				ACF.Menu.SetUIState("acf_turret", Data.ID .. "." .. Field, Value)
			end
			local function LoadSetting(Field, Default)
				local V = ACF.Menu.GetUIState("acf_turret", Data.ID .. "." .. Field)
				if V == nil then return Default end
				return V
			end

			local TurretData	= {
				Ready		= false,
				TurretClass	= Data.ID,
				Teeth		= TurretClass.GetTeethCount(Data, Data.Size.Base),
				TotalMass	= 0,
				MaxMass		= 0,
				RingSize	= Data.Size.Base,
				RingHeight	= TurretClass.GetRingHeight({Type = "Turret-H", Ratio = Data.Size.Ratio}, Data.Size.Base),
				LocalCoM	= Vector(),
				Tilt		= 1
			}

			local RingSize	= Menu:AddSlider("#acf.menu.turrets.ring_diameter", Data.Size.Min, Data.Size.Max, 2)

			local MaxSpeed	= Menu:AddSlider("#acf.menu.turrets.max_speed", 0, 120, 2)

			Menu:AddLabel("#acf.menu.turrets.max_speed_desc")

			local TurretText	= language.GetPhrase("acf.menu.turrets.turret_text")
			local MassText		= language.GetPhrase("acf.menu.turrets.mass_text")
			local RingStats		= Menu:AddLabel(TurretText:format(0, 0))
			local MassLbl		= Menu:AddLabel(MassText:format(0, 0))
			local CostText		= language.GetPhrase("acf.menu.turrets.cost_text")
			local CostLbl		= Menu:AddLabel(CostText:format(0))

			local ArcSettings	= Menu:AddCollapsible("#acf.menu.turrets.arc_settings", nil, "icon16/chart_pie_edit.png")

			ArcSettings:AddLabel("#acf.menu.turrets.arc_settings_desc")

			local CircleColor	= Color(65, 65, 65)
			local MinDegText	= language.GetPhrase("acf.menu.turrets.arc_min")
			local MaxDegText	= language.GetPhrase("acf.menu.turrets.arc_max")
			local TotalArcText	= language.GetPhrase("acf.menu.turrets.arc_total")
			local ArcLimit		= Data.ID == "Turret-V" and 90 or 180 -- SetMin/SetMax would fire OnValueChanged, so size the sliders up front
			local MinDeg		= ArcSettings:AddSlider("#acf.menu.turrets.min_degrees", -ArcLimit, 0, 1)
			local MaxDeg		= ArcSettings:AddSlider("#acf.menu.turrets.max_degrees", 0, ArcLimit, 1)

			local ArcDraw = vgui.Create("Panel", ArcSettings)
			ArcDraw:SetSize(64, 64)
			ArcDraw:DockMargin(0, 0, 0, 10)
			ArcDraw:Dock(TOP)
			ArcDraw:InvalidateParent()
			ArcDraw:InvalidateLayout()
			ArcDraw.Paint = function(_, _, h)
				surface.DrawRect(0, 0, h, h)

				local Radius = (h / 2) - 2
				surface.DrawCircle(h / 2, h / 2, Radius, CircleColor)

				local Min, Max = MinDeg:GetValue(), MaxDeg:GetValue()

				if Data.ID == "Turret-H" then
					surface.SetDrawColor(Orange)
					surface.DrawLine(h / 2, h / 2, h / 2, 1)

					surface.SetDrawColor(Red)
					local MinDegR = math.rad(Min - 90)
					local MinDegX, MinDegY = math.cos(MinDegR) * Radius, math.sin(MinDegR) * Radius
					surface.DrawLine(h / 2, h / 2, (h / 2) + MinDegX, (h / 2) + MinDegY)

					surface.SetDrawColor(Green)
					local MaxDegR = math.rad(Max - 90)
					local MaxDegX, MaxDegY = math.cos(MaxDegR) * Radius, math.sin(MaxDegR) * Radius
					surface.DrawLine(h / 2, h / 2, (h / 2) + MaxDegX, (h / 2) + MaxDegY)
				else -- Vertical turret drives
					surface.SetDrawColor(Orange)
					surface.DrawLine(h / 2, h / 2, h, h / 2)

					surface.SetDrawColor(Red)
					local MinDegR = math.rad(-Min)
					local MinDegX, MinDegY = math.cos(MinDegR) * Radius, math.sin(MinDegR) * Radius
					surface.DrawLine(h / 2, h / 2, (h / 2) + MinDegX, (h / 2) + MinDegY)

					surface.SetDrawColor(Green)
					local MaxDegR = math.rad(-Max)
					local MaxDegX, MaxDegY = math.cos(MaxDegR) * Radius, math.sin(MaxDegR) * Radius
					surface.DrawLine(h / 2, h / 2, (h / 2) + MaxDegX, (h / 2) + MaxDegY)
				end

				draw.SimpleTextOutlined("#acf.menu.turrets.zero", "ACF_Control", h + 4, 0, Orange, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
				if (Max - Min) ~= 360 then
					draw.SimpleTextOutlined(MinDegText:format(Min), "ACF_Control", h + 4, 16, Red, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
					draw.SimpleTextOutlined(MaxDegText:format(Max), "ACF_Control", h + 4, 32, Green, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
					draw.SimpleTextOutlined(TotalArcText:format(Max - Min), "ACF_Control", h + 4, 48, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
				else
					draw.SimpleTextOutlined("#acf.menu.turrets.no_arc_limit", "ACF_Control", h + 4, 16, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
				end
			end

			-- Saved under new keys since the old ones hold a Turret-V MaxDeg of 0 written by the SetMax bug
			function MinDeg:OnValueChanged(Value)
				local N = math.Clamp(math.Round(Value, 1), -ArcLimit, 0)
				self:SetValue(N)
				Ctx:Set("MinDeg", N)
				SaveSetting("ArcMin", N)
			end

			function MaxDeg:OnValueChanged(Value)
				local N = math.Clamp(math.Round(Value, 1), 0, ArcLimit)
				self:SetValue(N)
				Ctx:Set("MaxDeg", N)
				SaveSetting("ArcMax", N)
			end

			RestoreSlider(MinDeg, LoadSetting("ArcMin", -ArcLimit))
			RestoreSlider(MaxDeg, LoadSetting("ArcMax", ArcLimit))

			local EstMass	= Menu:AddSlider("#acf.menu.turrets.estimated_mass", 0, 100000, 0)
			local EstDist	= Menu:AddSlider("#acf.menu.turrets.mass_center_distance", 0, 2, 2)

			Menu:AddLabel("#acf.menu.turrets.handcrank_desc")
			local HandCrankText	= language.GetPhrase("acf.menu.turrets.handcrank_text")
			local HandCrankLbl	= Menu:AddLabel(HandCrankText:format(0, 0))

			local Graph		= Menu:AddGraph()
			local GraphSize	= Menu:GetParent():GetParent():GetWide()
			Graph:SetSize(GraphSize, GraphSize / 2)
			Graph:SetXLabel("#acf.menu.turrets.estimated_mass")
			Graph:SetYLabel("#acf.menu.turrets.degrees_per_second")
			Graph:SetXRange(0, 100000)
			Graph:SetXSpacing(10000)
			Graph:SetYSpacing(5)

			HandCrankLbl.UpdateSim = function(Panel)
				if TurretData.Ready == false then return end

				local Info = TurretClass.CalcSpeed(TurretData, TurretClass.HandGear)

				Panel:SetText(HandCrankText:format(math.Round(Info.MaxSlewRate, 2), math.Round(Info.SlewAccel, 4)))

				local SimTurretData = {
					LocalCoM	= TurretData.LocalCoM,
					RingSize	= TurretData.RingSize,
					RingHeight	= TurretData.RingHeight,
					Teeth		= TurretData.Teeth,
					Tilt		= 1,
					TurretClass	= TurretData.TurretClass,
					TotalMass	= 0,
					MaxMass		= TurretData.MaxMass,
				}

				local Points	= {}

				for I = 1, 101 do
					local Mass = 1000 * (I - 1)
					SimTurretData.TotalMass = Mass

					Points[I] = {x = Mass, y = TurretClass.CalcSpeed(SimTurretData, TurretClass.HandGear).MaxSlewRate}
				end

				Graph:SetYRange(0, Points[1].y * 1.1)

				Graph:Clear()
				Graph:PlotTable(language.GetPhrase("acf.menu.turrets.slew_rate"), Points, GraphBlue)

				Graph:PlotPoint(language.GetPhrase("acf.menu.turrets.estimate"), TurretData.TotalMass, Info.MaxSlewRate, GraphBlue)
			end

			function RingSize:OnValueChanged(Value)
				local N = Value

				self:SetValue(N)

				local Teeth = TurretClass.GetTeethCount(Data, N)
				RingStats:SetText(TurretText:format(Teeth))
				local MaxMass = TurretClass.GetMaxMass(Data, N)
				local TurretMassText = language.GetPhrase("acf.menu.turrets.turret_mass_text")
				MassLbl:SetText(TurretMassText:format(TurretClass.GetMass(Data, N), MaxMass))
				CostLbl:SetText(CostText:format(ACF.FormatCost((Data.ID == "Turret-H" and 0.1 or 0.2) * N)))

				TurretData.Teeth		= Teeth
				TurretData.RingSize		= N
				TurretData.RingHeight	= TurretClass.GetRingHeight({Type = Data.ID, Ratio = Data.Size.Ratio}, N)
				TurretData.MaxMass		= MaxMass

				-- :( this addon is a prison
				if Menu.ComponentPreview then
					local RingHeight = TurretData.RingHeight

					if Data.ID == "Turret-H" then
						Menu.ComponentPreview:SetModelScale(Vector(N, N, RingHeight))
					else
						Menu.ComponentPreview:SetModelScale(N / 20, true)
					end
				end

				EstDist:SetMinMax(0, math.max(N * 2, 24))
				MaxSpeed:SetValue(0)

				HandCrankLbl:UpdateSim()

				Ctx:Set("RingSize", N)
				SaveSetting("RingSize", N)
			end

			function MaxSpeed:OnValueChanged(Value)
				self:SetValue(Value)
				Ctx:Set("MaxSpeed", Value)
				SaveSetting("MaxSpeed", Value)
			end

			EstMass.OnValueChanged = function(_, Value)
				TurretData.TotalMass = Value

				HandCrankLbl:UpdateSim()
			end

			EstDist.OnValueChanged = function(_, Value)
				TurretData.LocalCoM = Vector(Value, 0, Value)

				HandCrankLbl:UpdateSim()
			end

			-- Capture the saved speed before setting the ring size (changing the ring zeroes MaxSpeed),
			-- then restore both. First-time defaults match the old behavior (ring = base, speed = 0).
			local SavedRing  = math.Clamp(LoadSetting("RingSize", Data.Size.Base), Data.Size.Min, Data.Size.Max)
			local SavedSpeed = LoadSetting("MaxSpeed", 0)

			RestoreSlider(RingSize, SavedRing)
			EstMass:SetValue(0)
			EstDist:SetValue(0)
			RestoreSlider(MaxSpeed, SavedSpeed)

			TurretData.Ready	= true
			HandCrankLbl:UpdateSim()
		end

		-- The servo and actuator groups inherit from Drive but are listed as their own categories
		function ACF.GetTurretDrives()
			local Items = {}

			for ID, Class in pairs(Classes.GetChildren(Classes.GetTypeByName("ACF.Turrets.Drive"))) do
				if not Class.IsPassthroughGroup then Items[ID] = Class end
			end

			return Items
		end

		function ACF.CreateTurretServoMenu(Data, Menu, Ctx)
			local TurretClass	= Classes.GetTypeByName("ACF.Turrets.Drive")
			Ctx:Set("Turret", { Type = Classes.GetTypeName(Data), Data = {} })

			local function SaveSetting(Field, Value)
				ACF.Menu.SetUIState("acf_turret", Data.ID .. "." .. Field, Value)
			end
			local function LoadSetting(Field, Default)
				local V = ACF.Menu.GetUIState("acf_turret", Data.ID .. "." .. Field)
				if V == nil then return Default end
				return V
			end

			local TurretData	= {
				Ready		= false,
				TurretClass	= Data.ID,
				Teeth		= TurretClass.GetTeethCount(Data, Data.Size.Base),
				TotalMass	= 0,
				MaxMass		= 0,
				RingSize	= Data.Size.Base,
				RingHeight	= TurretClass.GetRingHeight({Type = Data.ID, Ratio = Data.Size.Ratio}, Data.Size.Base),
				LocalCoM	= Vector(),
				Tilt		= 1
			}

			local RingSize	= Menu:AddSlider("#acf.menu.turrets.ring_diameter", Data.Size.Min, Data.Size.Max, 2)
			local MaxSpeed	= Menu:AddSlider("#acf.menu.turrets.max_speed", 0, 120, 2)

			Menu:AddLabel("#acf.menu.turrets.max_speed_desc")

			local TurretText	= language.GetPhrase("acf.menu.turrets.turret_text")
			local MassText		= language.GetPhrase("acf.menu.turrets.mass_text")
			local RingStats		= Menu:AddLabel(TurretText:format(0))
			local MassLbl		= Menu:AddLabel(MassText:format(0))
			local CostText		= language.GetPhrase("acf.menu.turrets.cost_text")
			local CostLbl		= Menu:AddLabel(CostText:format(0))

			local Angles	= Menu:AddCollapsible("#acf.menu.turrets.servo_angles", nil, "icon16/chart_pie_edit.png")

			Angles:AddLabel("#acf.menu.turrets.servo_angles_desc")

			local OnAngle	= Angles:AddSlider("#acf.menu.turrets.on_angle", -180, 180, 1)

			function OnAngle:OnValueChanged(Value)
				local N = math.Clamp(math.Round(Value, 1), -180, 180)
				self:SetValue(N)
				Ctx:Set("OnAngle", N)
				SaveSetting("OnAngle", N)
			end

			RestoreSlider(OnAngle, LoadSetting("OnAngle", 15))

			local EstMass	= Menu:AddSlider("#acf.menu.turrets.estimated_mass", 0, 20000, 0)
			local EstDist	= Menu:AddSlider("#acf.menu.turrets.mass_center_distance", 0, 2, 2)

			local ServoText	= language.GetPhrase("acf.menu.turrets.servo_text")
			local ServoLbl	= Menu:AddLabel(ServoText:format(0, 0))

			ServoLbl.UpdateSim = function(Panel)
				if TurretData.Ready == false then return end

				local Info = TurretClass.CalcSpeed(TurretData, Data.Power)

				Panel:SetText(ServoText:format(math.Round(Info.MaxSlewRate, 2), math.Round(Info.SlewAccel, 4)))
			end

			function RingSize:OnValueChanged(Value)
				local N = Value

				self:SetValue(N)

				local Teeth		= TurretClass.GetTeethCount(Data, N)
				local MaxMass	= TurretClass.GetMaxMass(Data, N)

				RingStats:SetText(TurretText:format(Teeth))
				MassLbl:SetText(language.GetPhrase("acf.menu.turrets.turret_mass_text"):format(TurretClass.GetMass(Data, N), MaxMass))
				CostLbl:SetText(CostText:format(ACF.FormatCost(0.15 * N)))

				TurretData.Teeth		= Teeth
				TurretData.RingSize		= N
				TurretData.RingHeight	= TurretClass.GetRingHeight({Type = Data.ID, Ratio = Data.Size.Ratio}, N)
				TurretData.MaxMass		= MaxMass

				if Menu.ComponentPreview then
					Menu.ComponentPreview:SetModelScale(Vector(N, N, TurretData.RingHeight))
				end

				EstDist:SetMinMax(0, math.max(N * 2, 24))
				MaxSpeed:SetValue(0)

				ServoLbl:UpdateSim()

				Ctx:Set("RingSize", N)
				SaveSetting("RingSize", N)
			end

			function MaxSpeed:OnValueChanged(Value)
				self:SetValue(Value)
				Ctx:Set("MaxSpeed", Value)
				SaveSetting("MaxSpeed", Value)
			end

			EstMass.OnValueChanged = function(_, Value)
				TurretData.TotalMass = Value

				ServoLbl:UpdateSim()
			end

			EstDist.OnValueChanged = function(_, Value)
				TurretData.LocalCoM = Vector(Value, 0, Value)

				ServoLbl:UpdateSim()
			end

			-- Capture the saved speed before setting the ring size (changing the ring zeroes MaxSpeed)
			local SavedRing  = math.Clamp(LoadSetting("RingSize", Data.Size.Base), Data.Size.Min, Data.Size.Max)
			local SavedSpeed = LoadSetting("MaxSpeed", 0)

			RestoreSlider(RingSize, SavedRing)
			EstMass:SetValue(0)
			EstDist:SetValue(0)
			RestoreSlider(MaxSpeed, SavedSpeed)

			TurretData.Ready	= true
			ServoLbl:UpdateSim()
		end

		function ACF.CreateTurretActuatorMenu(Data, Menu, Ctx)
			local Group	= Classes.GetTypeByName("ACF.Turrets.Actuator")
			local Ready	= false
			Ctx:Set("Turret", { Type = Classes.GetTypeName(Data), Data = {} })

			local function SaveSetting(Field, Value)
				ACF.Menu.SetUIState("acf_turret", Data.ID .. "." .. Field, Value)
			end
			local function LoadSetting(Field, Default)
				local V = ACF.Menu.GetUIState("acf_turret", Data.ID .. "." .. Field)
				if V == nil then return Default end
				return V
			end

			local Bore		= Menu:AddSlider("#acf.menu.turrets.actuator_bore", Data.Size.Min, Data.Size.Max, 2)
			local Stroke	= Menu:AddSlider("#acf.menu.turrets.actuator_stroke", Data.Stroke.Min, Data.Stroke.Max, 1)

			Menu:AddLabel("#acf.menu.turrets.actuator_size_desc")

			local MaxSpeed	= Menu:AddSlider("#acf.menu.turrets.actuator_max_speed", 0, 36, 2)

			Menu:AddLabel("#acf.menu.turrets.max_speed_desc")

			local MassLbl	= Menu:AddLabel("")
			local CostText	= language.GetPhrase("acf.menu.turrets.cost_text")
			local CostLbl	= Menu:AddLabel(CostText:format(0))

			local EstMass	= Menu:AddSlider("#acf.menu.turrets.estimated_mass", 0, 4000, 0)
			local SimText	= language.GetPhrase("acf.menu.turrets.actuator_text")
			local SimLbl	= Menu:AddLabel(SimText:format(0, 0))

			local function UpdateStats()
				if not Ready then return end

				local B, S		= Bore:GetValue(), Stroke:GetValue()
				local MaxLoad	= Group.GetMaxLoad(B, S)
				local Info		= Group.CalcSpeed({RingSize = B, TotalMass = EstMass:GetValue(), MaxMass = MaxLoad})
				local Text		= SimText:format(math.Round(Info.MaxSlewRate, 2), math.Round(Info.SlewAccel, 2))

				if Info.Overloaded then Text = Text .. "\n" .. language.GetPhrase("acf.menu.turrets.actuator_overloaded") end

				MassLbl:SetText(language.GetPhrase("acf.menu.turrets.turret_mass_text"):format(Group.GetActuatorMass(B, S), MaxLoad))
				CostLbl:SetText(CostText:format(ACF.FormatCost(Group.GetActuatorCost(B, S))))
				SimLbl:SetText(Text)

				if Menu.ComponentPreview then
					Menu.ComponentPreview:SetModelScale(Vector(B, B, S + B))
				end
			end

			function Bore:OnValueChanged(Value)
				self:SetValue(Value)
				Ctx:Set("RingSize", Value)
				SaveSetting("RingSize", Value)
				UpdateStats()
			end

			function Stroke:OnValueChanged(Value)
				self:SetValue(Value)
				Ctx:Set("Stroke", Value)
				SaveSetting("Stroke", Value)
				UpdateStats()
			end

			function MaxSpeed:OnValueChanged(Value)
				self:SetValue(Value)
				Ctx:Set("MaxSpeed", Value)
				SaveSetting("MaxSpeed", Value)
			end

			EstMass.OnValueChanged = function() UpdateStats() end

			RestoreSlider(Bore, math.Clamp(LoadSetting("RingSize", Data.Size.Base), Data.Size.Min, Data.Size.Max))
			RestoreSlider(Stroke, math.Clamp(LoadSetting("Stroke", Data.Stroke.Base), Data.Stroke.Min, Data.Stroke.Max))
			RestoreSlider(MaxSpeed, LoadSetting("MaxSpeed", 0))
			EstMass:SetValue(0)

			Ready = true
			UpdateStats()
		end
	end

	do	-- Turret Motors
		local TurretData = {
			Ready		= false,
			Mass		= 0,
			TurretType	= "Turret-H",
			TurretTeeth	= 0,
			MotorTeeth	= 0,
			Torque		= 0,
			Distance	= 0,
			HandSim		= 0,
			MotorSim	= 0
		}

		function ACF.CreateTurretMotorMenu(Data, Menu, Ctx)
			local MotorClass	= Classes.GetTypeByName("ACF.Turrets.Motor")
			local TurretClass	= Classes.GetTypeByName("ACF.Turrets.Drive")

			Ctx:Set("Motor", { Type = Classes.GetTypeName(Data), Data = {} })

			-- Scale/teeth persist per motor type (see the Drive turret builder for the rationale).
			local function SaveSetting(Field, Value)
				ACF.Menu.SetUIState("acf_turret_motor", Data.ID .. "." .. Field, Value)
			end
			local function LoadSetting(Field, Default)
				local V = ACF.Menu.GetUIState("acf_turret_motor", Data.ID .. "." .. Field)
				if V == nil then return Default end
				return V
			end

			Menu:AddLabel(language.GetPhrase("acf.menu.turrets.motors.speed"):format(Data.Speed))

			local ScaleText	= language.GetPhrase("acf.menu.turrets.motors.scale")
			local CompSize	= Menu:AddSlider(ScaleText:format(Data.ScaleLimit.Min, Data.ScaleLimit.Max), Data.ScaleLimit.Min, Data.ScaleLimit.Max, 1)

			local TeethText	= language.GetPhrase("acf.menu.turrets.motors.teeth")
			local TeethAmt	= Menu:AddSlider(TeethText:format(Data.Teeth.Min, Data.Teeth.Max), Data.Teeth.Min, Data.Teeth.Max, 0)
			Menu:AddLabel("#acf.menu.turrets.motors.teeth_desc")

			local TurretMassText	= language.GetPhrase("acf.menu.turrets.turret_mass_text")
			local TorqText			= language.GetPhrase("acf.menu.turrets.motors.torque_text")
			local MassLbl			= Menu:AddLabel(TurretMassText:format(0, 0))
			local TorqLbl			= Menu:AddLabel(TorqText:format(0))
			local CostText			= language.GetPhrase("acf.menu.turrets.cost_text")
			local CostLbl			= Menu:AddLabel(CostText:format(0))

			-- Simulation

			local TurretSim = Menu:AddCollapsible("#acf.menu.turrets.motors.simulation")
			TurretSim:AddLabel("#acf.menu.turrets.motors.simulation_desc")

			local TurretType = TurretSim:AddComboBox()
			local TurretSize = TurretSim:AddSlider("#acf.menu.turrets.motors.turret_size", 0, 1, 2)
			local EstMass = TurretSim:AddSlider("#acf.menu.turrets.estimated_mass", 0, 100000, 1)
			local EstDist = TurretSim:AddSlider("#acf.menu.turrets.mass_center_distance", 0, 2, 2)
			local MaxMassText	= language.GetPhrase("acf.menu.turrets.motors.max_mass")
			local MaxMassLbl	= TurretSim:AddLabel(MaxMassText:format(0))

			local Graph		= Menu:AddGraph()
			local GraphSize	= Menu:GetParent():GetParent():GetWide()
			Graph:SetSize(GraphSize, GraphSize / 2)
			Graph:SetXLabel("#acf.menu.turrets.estimated_mass")
			Graph:SetYLabel("#acf.menu.turrets.degrees_per_second")
			Graph:SetXRange(0, 100000)
			Graph:SetXSpacing(10000)
			Graph:SetYSpacing(5)

			Graph.Replot = function(self)
				self:Clear()

				local SimTurretData = {
					LocalCoM	= Vector(TurretData.Distance, 0, TurretData.Distance),
					RingSize	= TurretData.Size,
					RingHeight	= TurretData.RingHeight,
					Teeth		= TurretData.TurretTeeth,
					Tilt		= 1,
					TurretClass	= TurretData.Type,
					TotalMass	= 0,
					MaxMass		= TurretData.MaxMass,
				}

				local SimMotorData = {
					Teeth	= TurretData.MotorTeeth,
					Speed	= Data.Speed,
					Torque	= TurretData.Torque,
					Efficiency	= Data.Efficiency,
					Accel	= Data.Accel
				}

				local HandCrankPoints	= {}
				local MotorPoints		= {}

				for I = 1, 101 do
					local Mass = 1000 * (I - 1)
					SimTurretData.TotalMass = Mass

					HandCrankPoints[I] = {x = Mass, y = TurretClass.CalcSpeed(SimTurretData, TurretClass.HandGear).MaxSlewRate}
					MotorPoints[I] = {x = Mass, y = TurretClass.CalcSpeed(SimTurretData, SimMotorData).MaxSlewRate}
				end

				self:SetYRange(0, math.max(MotorPoints[1].y, HandCrankPoints[1].y) * 1.1)

				self:PlotTable(language.GetPhrase("acf.menu.turrets.motors.hand_rate"), HandCrankPoints, GraphBlue)
				self:PlotPoint(language.GetPhrase("acf.menu.turrets.motors.hand_estimate"), TurretData.Mass, TurretData.HandSim, GraphBlue)

				self:PlotTable(language.GetPhrase("acf.menu.turrets.motors.motor_rate"), MotorPoints, GraphRed)
				self:PlotPoint(language.GetPhrase("acf.menu.turrets.motors.motor_estimate"), TurretData.Mass, TurretData.MotorSim, GraphRed)
			end

			local HandcrankText	= language.GetPhrase("acf.menu.turrets.handcrank_text")
			local MotorText		= language.GetPhrase("acf.menu.turrets.motors.motor_text")
			local MassText = language.GetPhrase("acf.menu.turrets.mass_text")

			local HandcrankInfo	= TurretSim:AddLabel(HandcrankText:format(0, 0))
			HandcrankInfo.UpdateSim = function(Panel)
				if TurretData.Ready == false then return end

				local Info = TurretClass.CalcSpeed({Tilt = 1, TotalMass = TurretData.Mass, MaxMass = TurretData.MaxMass, RingSize = TurretData.Size, Teeth = TurretData.TurretTeeth, TurretClass = TurretData.Type, LocalCoM = Vector(TurretData.Distance, 0, TurretData.Distance), RingHeight = TurretData.RingHeight},
				TurretClass.HandGear)

				Panel:SetText(HandcrankText:format(math.Round(Info.MaxSlewRate, 2), math.Round(Info.SlewAccel, 4)))

				TurretData.HandSim = Info.MaxSlewRate
				Graph:Replot()
			end

			local MotorInfo	= TurretSim:AddLabel(MotorText:format(0, 0))
			MotorInfo.UpdateSim = function(Panel)
				if TurretData.Ready == false then return end

				local Info = TurretClass.CalcSpeed({Tilt = 1, TotalMass = TurretData.Mass, MaxMass = TurretData.MaxMass, RingSize = TurretData.Size, Teeth = TurretData.TurretTeeth, TurretClass = TurretData.Type, LocalCoM = Vector(TurretData.Distance, 0, TurretData.Distance), RingHeight = TurretData.RingHeight},
				{Teeth = TurretData.MotorTeeth, Speed = Data.Speed, Torque = TurretData.Torque, Efficiency = Data.Efficiency, Accel	= Data.Accel})

				Panel:SetText(MotorText:format(math.Round(Info.MaxSlewRate, 2), math.Round(Info.SlewAccel, 4)))

				TurretData.MotorSim = Info.MaxSlewRate
				Graph:Replot()
			end

			-- Updating functions

			function CompSize:OnValueChanged(Value)
				local N = math.Clamp(math.Round(Value, 1), Data.ScaleLimit.Min, Data.ScaleLimit.Max)

				self:SetValue(N)

				local SizePerc = N ^ 2
				MassLbl:SetText(MassText:format(math.Round(math.max(Data.Mass * SizePerc, 5), 1)))
				CostLbl:SetText(CostText:format(ACF.FormatCost(N * 2)))

				TurretData.Torque	= MotorClass.GetTorque(Data, N)
				TorqLbl:SetText(TorqText:format(TurretData.Torque))

				MotorInfo:UpdateSim()

				if Menu.ComponentPreview then
					Menu.ComponentPreview:SetModelScale(N, true)
				end

				Ctx:Set("CompSize", N)
				SaveSetting("CompSize", N)
			end
			RestoreSlider(CompSize, LoadSetting("CompSize", 1))

			function TeethAmt:OnValueChanged(Value)
				local N = math.Clamp(math.Round(Value), Data.Teeth.Min, Data.Teeth.Max)

				self:SetValue(N)

				TurretData.MotorTeeth = N

				MotorInfo:UpdateSim()

				Ctx:Set("Teeth", N)
				SaveSetting("Teeth", N)
			end
			RestoreSlider(TeethAmt, LoadSetting("Teeth", Data.Teeth.Base))

			TurretSize.OnValueChanged = function(_, Value)
				TurretData.Size			= Value
				TurretData.RingHeight	= TurretClass.GetRingHeight({Type = TurretData.Turret, Ratio = TurretData.Turret.Size.Ratio}, Value)
				TurretData.TurretTeeth	= TurretClass.GetTeethCount(TurretData.Turret, Value)
				TurretData.MaxMass		= TurretClass.GetMaxMass(TurretData.Turret, Value)

				EstDist:SetMinMax(0, math.max(Value * 2, 24))
				MaxMassLbl:SetText(MaxMassText:format(math.Round(TurretData.MaxMass, 1)))

				MotorInfo:UpdateSim()
				HandcrankInfo:UpdateSim()
			end

			EstMass.OnValueChanged = function(_, Value)
				TurretData.Mass = Value

				MotorInfo:UpdateSim()
				HandcrankInfo:UpdateSim()
			end

			EstDist.OnValueChanged = function(_, Value)
				TurretData.Distance = Value

				MotorInfo:UpdateSim()
				HandcrankInfo:UpdateSim()
			end

			function TurretType:OnSelect(_, _, Turret)
				if self.Selected == Data then return end

				TurretData.Ready		= false

				TurretData.Type			= Turret.ID
				TurretData.Turret		= Turret
				TurretData.MotorTeeth	= TeethAmt:GetValue()

				EstMass:SetValue(0)
				EstDist:SetValue(0)

				TurretSize:SetMinMax(Turret.Size.Min, Turret.Size.Max)
				TurretSize:SetValue(Turret.Size.Base)

				TurretData.Ready		= true

				HandcrankInfo:UpdateSim()
				MotorInfo:UpdateSim()
			end

			ACF.LoadSortedList(TurretType, ACF.GetTurretDrives(), "ID")
		end
	end

	do	-- Turret Gyroscopes
		function ACF.CreateTurretGyroMenu(Data, Menu, Ctx)
			Ctx:Set("Gyro", { Type = Classes.GetTypeName(Data), Data = {} })

			local MassText = language.GetPhrase("acf.menu.turrets.mass_text")
			Menu:AddLabel(MassText:format(Data.Mass))
			Menu:AddLabel(language.GetPhrase("acf.menu.turrets.cost_text"):format(ACF.FormatCost(Data.IsDual and 8 or 4)))

			if Data.IsDual then
				Menu:AddLabel("#acf.menu.gyros.dual_desc")
			end

			if Menu.ComponentPreview then
				Menu.ComponentPreview:SetModelScale(1, true)
			end
		end
	end

	do	-- Turret Controllers
		function ACF.CreateTurretControllerMenu(Data, Menu, Ctx)
			Ctx:Set("Controller", { Type = Classes.GetTypeName(Data), Data = {} })

			local MassText = language.GetPhrase("acf.menu.turrets.mass_text")
			Menu:AddLabel(MassText:format(Data.Mass))
			if Data.IsRemote then
				Menu:AddLabel(language.GetPhrase("acf.menu.turrets.remote_cost_text"))
			else
				Menu:AddLabel(language.GetPhrase("acf.menu.turrets.cost_text"):format(ACF.FormatCost(5)))
			end

			if Menu.ComponentPreview then
				Menu.ComponentPreview:SetModelScale(1, true)
			end
		end
	end

	do	-- Turret Computers
		function ACF.CreateTurretComputerMenu(Data, Menu, Ctx)
			Ctx:Set("Computer", { Type = Classes.GetTypeName(Data), Data = {} })

			local MassText = language.GetPhrase("acf.menu.turrets.mass_text")
			Menu:AddLabel(MassText:format(Data.Mass))
			Menu:AddLabel(language.GetPhrase("acf.menu.turrets.cost_text"):format(ACF.FormatCost(5)))

			if Menu.ComponentPreview then
				Menu.ComponentPreview:SetModelScale(1, true)
			end
		end
	end

	do
		-- Draws an outlined beam between var-length pairs of XY1 -> XY2 line segments.
		-- Is not the best thing in the world, only really used in gizmos to make it easier 
		-- to see during building
		function ACF.DrawOutlineBeam(width, color, ...)
			local args = {...}
			local Add = 0.4
			for i = 1, #args, 2 do
				local DirAdd = (args[i + 1] - args[i]):GetNormalized() * (Add / 2)

				render.DrawBeam(args[i] - DirAdd, args[i + 1] + DirAdd, width + Add, 0, 1, color_black)
			end
			for i = 1, #args, 2 do
				render.DrawBeam(args[i], args[i + 1], width, 0, 1, color)
			end
		end

		local ConeSegments = 8

		--- Draws a cone's outline from Origin along Direction, used by sensor overlays.
		--- Degrees is its half-angle and Length its slant length. FillColor also draws its faces.
		function ACF.DrawCone(Origin, Direction, Degrees, Length, LineColor, FillColor)
			local Ang     = Direction:Angle()
			local Forward = Ang:Forward() * (math.cos(math.rad(Degrees)) * Length)
			local Spread  = math.sin(math.rad(Degrees)) * Length
			local Right   = Ang:Right()
			local Up      = Ang:Up()
			local Last

			for I = 0, ConeSegments do
				local Roll  = math.rad(I * 360 / ConeSegments)
				local Point = Origin + Forward + (Right * math.cos(Roll) + Up * math.sin(Roll)) * Spread

				if Last then
					if FillColor then render.DrawQuad(Origin, Last, Point, Last, FillColor) end

					render.DrawLine(Last, Point, LineColor, true)
					render.DrawLine(Origin, Point, LineColor, true)
				end

				Last = Point
			end
		end
	end
end