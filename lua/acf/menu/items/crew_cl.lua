local ACF     = ACF
local Classes = ACF.Classes
local GetType = Classes.GetTypeByName

local CREWTYPE_BASE  = "ACF.CrewTypes.BaseCrewType"
local CREWMODEL_BASE = "ACF.CrewModels.BaseCrewModel"
local CREWPOSE_BASE  = "ACF.CrewPoses.BaseCrewPose"

-- Crew classes are addressed by their short id (the FQN suffix); the entity stores those ids.
local function ShortID(Class)
	return Classes.GetTypeName(Class):match("[^.]+$")
end

-- Selects the combobox option whose class short-id matches Want (restores the persisted choice and
-- fires OnSelect so labels/preview populate). Returns true if a match was chosen.
local function SelectByShortID(Combo, Want)
	if not (Combo.ListData and Want and Want ~= "") then return false end

	for I, Data in ipairs(Combo.ListData.Choices) do
		if ShortID(Data) == Want then
			Combo:ChooseOptionID(I)
			return true
		end
	end

	return false
end

local table_empty = {}

-- Standard playermodel selector popup (self-contained UI; drives the passed panels, which are bound
-- to the context). Ported verbatim from the old crew menu.
local function OpenPmSelector(PlayerModelTxtbox, PlayerModelBodygroups, PlayerModelSkin)
	local Selector = vgui.Create("DFrame")
	Selector:SetSize(ScrW() / 2.25, ScrH() / 1.5)
	Selector:MakePopup()
	Selector:Center()
	local StartTime = SysTime()
	function Selector:Paint(w, h)
		Derma_DrawBackgroundBlur(self, StartTime)
		DFrame.Paint(self, w, h)
	end
	Selector:SetIcon("icon16/user_suit.png")
	Selector:SetTitle("#acf.menu.crew.pm_selector")

	local Sheet = Selector:Add("DPropertySheet")
	Sheet:Dock(FILL)

	do
		local PlayermodelsPanel = Sheet:Add("DPanel")
		Sheet:AddSheet("#acf.menu.crew.pm_standard", PlayermodelsPanel, "icon16/user.png")

		local ModelView = PlayermodelsPanel:Add("DModelPanel")
		ModelView:Dock(LEFT)
		ModelView:SetSize(400, 0)
		ModelView:SetFOV(36)
		ModelView:SetCamPos(Vector(-25, -50, 0))
		ModelView:SetDirectionalLight(BOX_RIGHT, Color(255, 160, 80, 255))
		ModelView:SetDirectionalLight(BOX_LEFT, Color(80, 160, 255, 255))
		ModelView:SetAmbientLight(Vector(-64, -64, -64))
		ModelView:SetAnimated(true)
		ModelView.Angles = angle_zero
		ModelView:SetLookAt(Vector(-100, 0, -22))

		local ModelListPnl = PlayermodelsPanel:Add("DPanel")
		ModelListPnl:Dock(FILL)
		ModelListPnl:DockPadding(8, 8, 8, 8)

		local SearchBar = ModelListPnl:Add("DTextEntry")
		SearchBar:Dock(TOP)
		SearchBar:DockMargin(0, 0, 0, 8)
		SearchBar:SetUpdateOnType(true)
		SearchBar:SetPlaceholderText("#spawnmenu.quick_filter")

		local ModelInfoPanel = ModelListPnl:Add("DPanel")
		ModelInfoPanel.Paint = function() end
		ModelInfoPanel:Dock(FILL)

		local PanelSelect = ModelInfoPanel:Add("DPanelSelect")
		PanelSelect:Dock(FILL)

		local ExtraModelInfo = ModelInfoPanel:Add("DScrollPanel")
		ExtraModelInfo:Dock(BOTTOM)
		ExtraModelInfo:SetSize(0, 150)

		for name, model in SortedPairs(player_manager.AllValidModels()) do
			local Icon = vgui.Create("SpawnIcon")
			Icon:SetModel(model)
			Icon:SetSize(64, 64)
			Icon:SetTooltip(name)
			Icon.playermodel = name
			Icon.model_path = model
			PanelSelect:AddPanel(Icon)
		end

		local SetModel, SetModelBodygroups, SetModelSkin

		function SetModel(Model)
			util.PrecacheModel(Model)
			ModelView:SetModel(Model)
			PlayerModelTxtbox:SetValue(Model)
			ModelView.Entity:SetPos(Vector(-100, 0, -61))

			ExtraModelInfo:Clear()
			local SkinSlider = ExtraModelInfo:Add("DNumSlider")
			SkinSlider:Dock(TOP)
			SkinSlider:SetText("#acf.menu.components.skin")
			SkinSlider:SetDark(true)
			SkinSlider:SetTall(48)
			SkinSlider:SetDecimals(0)
			SkinSlider:SetMax(ModelView.Entity:SkinCount() - 1)
			SkinSlider:SetValue(PlayerModelSkin:GetValue())
			SkinSlider.OnValueChanged = function()
				SetModelSkin(SkinSlider:GetValue())
			end

			local function UpdateBodyGroups(k, val)
				ModelView.Entity:SetBodygroup(k, math.Round(val))

				local str = string.Explode("", PlayerModelBodygroups:GetText())
				if #str < k + 1 then for i = 1, k + 1 do str[i] = str[i] or 0 end end
				str[k + 1] = math.Round(val)
				PlayerModelBodygroups:SetValue(table.concat(str, ""))
			end

			local Groups = string.Explode("", PlayerModelBodygroups:GetText())
			for k = 0, ModelView.Entity:GetNumBodyGroups() - 1 do
				if ModelView.Entity:GetBodygroupCount(k) <= 1 then continue end

				local BodyGroup = ExtraModelInfo:Add("DNumSlider")
				BodyGroup:Dock(TOP)
				BodyGroup:SetText(string.NiceName(ModelView.Entity:GetBodygroupName(k)))
				BodyGroup:SetDark(true)
				BodyGroup:SetTall(32)
				BodyGroup:SetDecimals(0)
				BodyGroup:SetMax(ModelView.Entity:GetBodygroupCount(k) - 1)
				BodyGroup:SetValue(Groups[k + 1] or 0)
				BodyGroup.OnValueChanged = function(_, value) UpdateBodyGroups(k, value) end

				ModelView.Entity:SetBodygroup(k, Groups[k + 1] or 0)
			end
		end

		function SetModelBodygroups(Bodygroups)
			ModelView.Entity:SetBodyGroups(Bodygroups or "")
			PlayerModelBodygroups:SetValue(Bodygroups)
		end

		function SetModelSkin(Skin)
			Skin = math.Round(Skin or 0)
			ModelView.Entity:SetSkin(Skin)
			PlayerModelSkin:SetValue(Skin)
		end

		function PanelSelect:OnActivePanelChanged(_, New)
			SetModel(New.model_path)
		end

		function ModelView:DragMousePress()
			self.PressX, self.PressY = input.GetCursorPos()
			self.Pressed = true
		end

		function ModelView:DragMouseRelease() self.Pressed = false end

		function ModelView:LayoutEntity(ent)
			if self.bAnimated then self:RunAnimation() end

			if self.Pressed then
				local mx = input.GetCursorPos()
				self.Angles = self.Angles - Angle(0, ((self.PressX or mx) - mx) / 2, 0)

				self.PressX = mx
			end

			ent:SetAngles(self.Angles)
		end

		SetModel(PlayerModelTxtbox:GetText())
		SetModelBodygroups(PlayerModelBodygroups:GetText())
		SetModelSkin(PlayerModelSkin:GetValue())
	end
end

local function Build(Menu, Contexts)
	local Crew = Contexts.Crew

	Menu:AddTitle("#acf.menu.crew.settings")
	Menu:AddPonderAddonCategory("acf", "tankbasics")
	Menu:AddPresets(Crew)

	local CrewJob      = Menu:AddComboBox()
	local CrewJobDesc  = Menu:AddLabel()
	local CrewModel    = Menu:AddComboBox()
	local CrewModelDesc = Menu:AddLabel()

	local Base        = Menu:AddCollapsible("#acf.menu.crew.crew_info", nil, "icon16/group_edit.png")
	local CrewName    = Base:AddTitle()
	local CrewPreview = Base:AddModelPreview(nil, true, "Primary")

	Base:AddField(Crew, "ReplaceOthers", { Title = "#acf.menu.crew.replace_others" })
	Base:AddField(Crew, "ReplaceSelf",   { Title = "#acf.menu.crew.replace_self" })
	Base:AddField(Crew, "UseAnimation",  { Title = "#acf.menu.crew.use_animation" })

	-- Playermodel text entry + selector button.
	local _, _, PlayerModel = Base:AddTextEntry("Model")
	PlayerModel:SetValue(Crew:Get("CrewPlayerModel") or "models/player/dod_german.mdl")
	function PlayerModel:OnValueChange(Value) Crew:Set("CrewPlayerModel", Value) end
	PlayerModel.OnLoseFocus = function(self)
		DTextEntry.OnLoseFocus(self)
		self:OnValueChange(self:GetText())
	end

	local SelectBtn = PlayerModel:GetParent():Add("DImageButton")
	SelectBtn:Dock(RIGHT)
	SelectBtn:DockMargin(2, 0, 0, 1)
	SelectBtn:SetText("")
	SelectBtn:SetTooltip("#acf.menu.components.playermodel_selector")
	SelectBtn:SetImage("icon16/user_suit.png")
	SelectBtn:SetSize(17, 32)
	PlayerModel:MoveToFront()

	-- Pose selector.
	local PoseBase = Base:AddPanel("ACF_Panel")
	local PoseLabel = PoseBase:AddLabel("#acf.menu.components.pose")
	PoseLabel:Dock(LEFT)
	PoseLabel:DockMargin(5, 5, 0, 5)

	local PlayerPose = PoseBase:AddComboBox()
	function PlayerPose:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data
		Crew:Set("CrewPoseID", ShortID(Data))
	end

	local _, _, PlayerModelBodygroups = Base:AddTextEntry("Bodygroups")
	PlayerModelBodygroups:SetValue(Crew:Get("CrewPlayerModelBodygroups") or "")
	function PlayerModelBodygroups:OnValueChange(Value) Crew:Set("CrewPlayerModelBodygroups", Value) end
	PlayerModelBodygroups.OnLoseFocus = function(self)
		DTextEntry.OnLoseFocus(self)
		self:OnValueChange(self:GetText())
	end

	local PlayerModelSkin = Base:AddField(Crew, "CrewPlayerModelSkin", { Title = "#acf.menu.components.skin", wang = true })

	SelectBtn.DoClick = function() OpenPmSelector(PlayerModel, PlayerModelBodygroups, PlayerModelSkin) end

	Base:AddField(Crew, "CrewPriority",      { Title = "#acf.menu.crew.priority", wang = true })
	Base:AddField(Crew, "ReplacedOnlyLower", { Title = "#acf.menu.crew.replaced_only_lower" })

	local Limits        = Base:AddLabel()
	local Whitelist     = Base:AddLabel()
	local Pose          = Base:AddLabel()
	local Mass          = Base:AddLabel()
	local Cost          = Base:AddLabel()
	local Leans         = Base:AddLabel()
	local GEfficiencies = Base:AddLabel()
	local GDamages      = Base:AddLabel()
	local ExtraNotes    = Base:AddLabel()

	local Instructions = Menu:AddCollapsible("#acf.menu.crew.instructions", false, "icon16/user_comment.png")
	for I = 1, 4 do
		Instructions:AddLabel(language.GetPhrase("acf.menu.crew.instructions.desc" .. I))
	end

	local EffFocusInfo = Menu:AddCollapsible("#acf.menu.crew.efficiency", false, "icon16/user_comment.png")
	for I = 1, 6 do
		EffFocusInfo:AddLabel(language.GetPhrase("acf.menu.crew.efficiency.desc" .. I))
	end

	local EffTypesInfo = Menu:AddCollapsible("#acf.menu.crew.types", false, "icon16/user_comment.png")
	for I = 1, 5 do
		EffTypesInfo:AddLabel(language.GetPhrase("acf.menu.crew.types.desc" .. I))
	end

	local function UpdatePose()
		if CrewModel.Selected and CrewJob.Selected then
			Pose:SetText(language.GetPhrase("acf.menu.crew.model_efficiency"):format(CrewModel.Selected.BaseErgoScores[ShortID(CrewJob.Selected)] or 1))
		end
	end

	function CrewJob:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data

		CrewName:SetText(Data.Label or Data.Name)
		CrewJobDesc:SetText(Data.Description or "#acf.menu.no_description_provided")

		Limits:SetText(language.GetPhrase("acf.menu.crew.max_per_contraption"):format(Data.LimitConVar.Amount))

		local wl = {}
		for K in pairs(Data.LinkHandlers or table_empty) do wl[#wl + 1] = K end
		Whitelist:SetText(language.GetPhrase("acf.menu.crew.links_to"):format(table.concat(wl, ", ")))

		Mass:SetText(language.GetPhrase("acf.menu.crew.mass_text"):format(Data.Mass))
		Cost:SetText(language.GetPhrase("acf.menu.crew.cost_text"):format(ACF.FormatCost(Data.Cost or 1)))

		if not Data.LeanInfo then Leans:SetText("#acf.menu.crew.lean_no_info")
		else Leans:SetText(language.GetPhrase("acf.menu.crew.lean_stats"):format(Data.LeanInfo.Min, Data.LeanInfo.Max)) end

		if not Data.GForceInfo.Efficiencies then GEfficiencies:SetText("#acf.menu.crew.gforce_no_info")
		else GEfficiencies:SetText(language.GetPhrase("acf.menu.crew.gforce_stats"):format(Data.GForceInfo.Efficiencies.Min, Data.GForceInfo.Efficiencies.Max)) end

		if not Data.GForceInfo.Damages then GDamages:SetText("#acf.menu.crew.damage_no_info")
		else GDamages:SetText(language.GetPhrase("acf.menu.crew.damage_stats"):format(Data.GForceInfo.Damages.Min, Data.GForceInfo.Damages.Max)) end

		ExtraNotes:SetText(Data.ExtraNotes or "#acf.menu.crew.no_extra_notes")

		UpdatePose()

		Crew:Set("CrewTypeID", ShortID(Data))
	end

	function CrewModel:OnSelect(Index, _, Data)
		if self.Selected == Data then return end
		self.ListData.Index = Index
		self.Selected = Data

		CrewModelDesc:SetText(Data.Description or "#acf.menu.no_description_provided")

		CrewPreview:UpdateModel(Data.Model)
		CrewPreview:UpdateSettings(Data.Preview)

		UpdatePose()

		Crew:Set("CrewModelID", ShortID(Data))
	end

	ACF.LoadSortedList(PlayerPose, Classes.GetChildren(GetType(CREWPOSE_BASE)), "Name", nil, "Label")
	ACF.LoadSortedList(CrewJob, Classes.GetChildren(GetType(CREWTYPE_BASE)), "Name", "Icon", "Label")
	ACF.LoadSortedList(CrewModel, Classes.GetChildren(GetType(CREWMODEL_BASE)), "Name", nil, "Label")

	-- Restore persisted selections (fires OnSelect to populate labels/preview).
	SelectByShortID(PlayerPose, Crew:Get("CrewPoseID"))
	if not SelectByShortID(CrewJob, Crew:Get("CrewTypeID")) then CrewJob:ChooseOptionID(1) end
	if not SelectByShortID(CrewModel, Crew:Get("CrewModelID")) then CrewModel:ChooseOptionID(1) end
end

ACF.Menu.RegisterPage({
	ID       = "acf_crew",
	Category = "#acf.menu.entities",
	Name     = "#acf.menu.crew",
	Icon     = "user_female",
	Order    = 61,

	Contexts = { Crew = "acf_crew" },

	Actions = {
		{ Bind = "left",  Context = "Crew", Preview = true, Desc = "#acf.menu.action.crew_spawn" },
		{ Bind = "right", Commit = "link", Desc = "#acf.menu.action.crew_link" },
	},

	Build = Build,
})
