local PANEL     = {}
local ACF       = ACF
local ModelData = ACF.ModelData

DEFINE_BASECLASS("Panel")

function PANEL:Init()
	self.Items = {}
	self.TemporalChildren = {}
end

function PANEL:ClearAll()
	for Item in pairs(self.Items) do
		Item:Remove()
	end

	self:Clear()
end

function PANEL:ClearTemporal(Panel)
	local Target = IsValid(Panel) and Panel or self

	if not Target.TemporalChildren then return end

	for K in pairs(Target.TemporalChildren) do
		if IsValid(K) then
			K:Remove()
		end
	end

	Target.TemporalChildren = {}
end

function PANEL:StartTemporal(Panel)
	local Target = IsValid(Panel) and Panel or self

	if not Target.TemporalChildren then
		Target.TemporalChildren = {}
	end

	Target.InTemporal = true
end

function PANEL:EndTemporal(Panel)
	local Target = IsValid(Panel) and Panel or self
	Target.InTemporal = false
end

function PANEL:AddPanel(Name)
	if not Name then return end

	local Panel = vgui.Create(Name, self)

	if not IsValid(Panel) then return end

	Panel:Dock(TOP)
	Panel:DockMargin(0, 0, 0, 10)
	Panel:InvalidateParent()
	Panel:InvalidateLayout()

	self:InvalidateLayout()
	self.Items[Panel] = true

	if self.InTemporal then
		self.TemporalChildren[Panel] = true
	end

	return Panel
end

function PANEL:AddButton(Text, Command, ...)
	local Panel = self:AddPanel("DButton")
	Panel:SetText(Text or "Button")
	Panel:SetFont("ACF_Control")

	if Command then
		if isfunction(Command) then
			Panel.DoClick = Command
		else
			Panel:SetConsoleCommand(Command, ...)
		end
	end

	return Panel
end

--- Builds and binds a control for a field of an ACF.Menu EntityContext, dispatched from the field's
--- class metadata (see lua/acf/menu/framework/fields_cl.lua). Delegates to the framework function so
--- the logic lives with the rest of the menu framework.
function PANEL:AddField(Context, FieldName, Overrides)
	if not (ACF.Menu and ACF.Menu.AddField) then return end

	return ACF.Menu.AddField(self, Context, FieldName, Overrides)
end

--- Adds a row to load, save and delete presets of an EntityContext's entity (see lua/acf/menu/framework/presets_cl.lua)
function PANEL:AddPresets(Context, Options)
	return ACF.Menu.AddPresets(self, Context, Options)
end

function PANEL:AddCheckBox(Text, ConVar)
	local Panel = self:AddPanel("DCheckBoxLabel")
	Panel:SetText(Text or "Checkbox")
	Panel:SetFont("ACF_Control")
	Panel:SetDark(true)

	if ConVar then
		Panel:SetConVar(ConVar)
	end

	--- Updates the value of the checkbox to match the data var
	--- And defines a setter function to react to OnChanged
	--- If you want special logic for your DefineSetter, you can override after this call.
	function Panel:LinkToServerData(Key)
		local Value = ACF.GetSetting(Key)
		self:SetValue(Value)
		self:SetServerData(Key, "OnChange")
		self:DefineSetter(function(Panel, _, _, Value)
			Panel:SetValue(Value)
			return Value
		end)
	end

	return Panel
end

function PANEL:AddTextEntry(Text)
	local Panel = self:AddPanel("ACF_Panel")

	local Label = Panel:AddLabel(Text)
	local Entry = Panel:AddPanel("DTextEntry") -- Why this works? I don't know, but it does :)

	Label:Dock(LEFT)
	Label:DockMargin(5, 5, 0, 5)
	return Panel, Label, Entry
end

function PANEL:AddTitle(Text)
	local Panel = self:AddPanel("DLabel")
	Panel:SetAutoStretchVertical(true)
	Panel:SetText(Text or "Text")
	Panel:SetFont("ACF_Title")
	Panel:SetWrap(true)
	Panel:SetDark(true)

	return Panel
end

function PANEL:AddLabel(Text)
	local Panel = self:AddTitle(Text)
	Panel:SetFont("ACF_Label")

	return Panel
end

function PANEL:AddHelp(Text)
	local TextColor = self:GetSkin().Colours.Tree.Hover
	local Panel = self:AddLabel(Text)
	Panel:DockMargin(10, 0, 10, 10)
	Panel:SetTextColor(TextColor)
	Panel:InvalidateLayout()

	return Panel
end

-- Small and out of the way, for what not everyone needs to read
function PANEL:AddNote(Text)
	local Panel = self:AddLabel(Text)
	Panel:SetFont("ACF_Note")
	Panel:SetAlpha(230)

	return Panel
end

local function GetCardColor(Skin)
	local Ink = Skin.Colours.Label.Dark

	-- Dark skins have light text
	return Ink.r + Ink.g + Ink.b < 384 and Color(255, 255, 255, 150) or Color(0, 0, 0, 60)
end

--- A padded box for things that belong together
-- @param Title, Note What's in it, bold and then small under it. Both can be left out.
function PANEL:AddCard(Title, Note)
	local Card = self:AddPanel("ACF_Panel")
	Card:DockPadding(12, 10, 12, 0)
	Card:DockMargin(0, 0, 0, 12)

	function Card:Paint(W, H)
		self.Back = self.Back or GetCardColor(self:GetSkin())

		draw.RoundedBox(6, 0, 0, W, H, self.Back)
	end

	function Card:PerformLayout()
		local _, H = self:ChildrenSize()

		self:SetTall(H + 12)
	end

	if Title then Card:AddTitle(Title):DockMargin(0, 0, 0, Note and 3 or 10) end
	if Note then Card:AddNote(Note) end

	return Card
end

--- A name on the left and its value in bold on the right, with room for a note under them
function PANEL:AddRow(Name)
	local Row  = self:AddPanel("ACF_Panel")
	local Line = Row:AddPanel("Panel")
	Row:DockMargin(0, 0, 0, 6)
	Line:DockMargin(0, 0, 0, 1)
	Line:SetTall(18)

	local Value = Line:Add("DLabel")
	Value:Dock(FILL)
	Value:SetFont("ACF_Bold")
	Value:SetContentAlignment(6)
	Value:SetDark(true)
	Value:SetText("-")

	local Label = Line:Add("DLabel")
	Label:SetPos(0, 1)
	Label:SetFont("ACF_Control")
	Label:SetDark(true)
	Label:SetText(Name or "")
	Label:SizeToContents()

	local Note = Row:AddNote("")
	Note:DockMargin(0, 0, 0, 0)
	Note:SetVisible(false)

	function Row:PerformLayout()
		local _, H = self:ChildrenSize()

		self:SetTall(H)
	end

	function Row:SetValue(Text, Small)
		Value:SetText(Text)
		Note:SetText(Small or "")
		Note:SetVisible(Small ~= nil)
		self:InvalidateLayout()
	end

	return Row
end

--- A box with a coloured edge, for something the player should notice
function PANEL:AddCallout()
	local Box = self:AddPanel("ACF_Panel")
	Box:DockPadding(16, 8, 10, 0)
	Box.Tint = Color(127, 127, 127)

	local Title = Box:AddLabel("")
	Title:SetFont("ACF_Bold")
	Title:DockMargin(0, 0, 0, 3)

	local Text = Box:AddNote("")
	Text:DockMargin(0, 0, 0, 0)

	function Box:Paint(W, H)
		local Tint = self.Tint

		surface.SetDrawColor(Tint.r, Tint.g, Tint.b, 40)
		surface.DrawRect(0, 0, W, H)
		surface.SetDrawColor(Tint)
		surface.DrawRect(0, 0, 5, H)
	end

	function Box:PerformLayout()
		local _, H = self:ChildrenSize()

		self:SetTall(H + 9)
	end

	function Box:SetMessage(Tint, Header, Body)
		self.Tint = Tint

		Title:SetText(Header)
		Text:SetText(Body)
		self:InvalidateLayout()
	end

	return Box
end

--- A graph with some room around it
function PANEL:AddPaddedGraph(Tall)
	local Frame = self:AddPanel("Panel")
	Frame:DockPadding(12, 12, 12, 12)
	Frame:SetTall(Tall)

	local Graph = self:AddGraph()
	Graph:SetParent(Frame)
	Graph:Dock(FILL)
	Graph:DockMargin(0, 0, 0, 0)

	function Frame:Paint(W, H) draw.RoundedBox(6, 0, 0, W, H, Graph:GetBGColor()) end

	return Graph
end

function PANEL:InjectMenuFuncs(Menu)
	Menu:SetAlpha(0)

	local OldRemove     = Menu.Remove
	local OldSetVisible = Menu.SetVisible

	function Menu:Remove()
		self:AlphaTo(0, 0.08, 0, function()
			if IsValid(self) then OldRemove(self) end
		end)
	end
	function Menu:SetVisible(visible)
		if visible then
			OldSetVisible(self, visible)
		end
		self:AlphaTo(visible and 255 or 0, 0.08, 0, function() OldSetVisible(self, visible) end)
	end
	hook.Add("Think", Menu, function()
		if Menu:IsVisible() then
			Menu:AnimationThinkInternal()
		end
	end)
end

function PANEL:AddComboBox()
	local ACFPanel = self
	local Panel = self:AddPanel("DComboBox")
	Panel:SetFont("ACF_Control")
	Panel:SetSortItems(false)
	Panel:SetDark(true)
	Panel:SetWrap(true)

	local function ReloadIconMaterial(self, Icon)
		if Icon == self.LastIcon then return end
		self.LastIcon = Icon

		if IsValid(self.IconPanel) then
			self.IconPanel:Remove()
		end

		if Icon == nil then
			self:SetTextInset(8, 0)
			return
		end
		self.IconPadding = 0

		local Tall = self:GetTall()
		local Ratio = Tall / 22

		if string.GetExtensionFromFilename(Icon) == "mdl" then
			self.IconPanel = self:Add("ModelImage")
			local Size = 48
			local ModelInfo = util.GetModelInfo(Icon)
			-- Determine by bounding box how much we need to zoom in
			-- The bounding box being more regular means zoom in less
			-- This is only present in very recent gmod - the check should stay until
			-- at least a new gmod update
			if ModelInfo.HullMax ~= nil then
				local CalculatedSize = ModelInfo.HullMax - ModelInfo.HullMin
				local Abnormality = math.abs(CalculatedSize[3] - CalculatedSize[2] - CalculatedSize[1])

				if Abnormality < 178 then
					Size = math.Remap(Abnormality, 10, 160, 18, 64)
				else
					Size = math.Remap(Abnormality, 160, 300, 42, 64)
				end
			end
			Size = Size * Ratio
			self.IconPanel:SetSize(Size, Size)
			self.IconPanel:SetModel(Icon)
			self.IconPadding = 30
		else
			self.IconPanel = self:Add("DImage")
			self.IconPanel:SetSize(16 * Ratio, 16 * Ratio)
			self.IconPanel:SetKeepAspect(true)
			self.IconPanel:SetMaterial(Material(Icon, "smooth"))
			self.IconPadding = 26
		end
		self.IconPanel:SetMouseInputEnabled(false)

		if not self.OldLayout then
			self.OldLayout = self.PerformLayout
			function self:PerformLayout(w, h)
				if self.OldLayout then self:OldLayout(w, h) end

				if IsValid(self.IconPanel) then
					local center = h / 2
					center = center - (self.IconPanel:GetTall() / 2)
					self.IconPanel:SetPos(center + (self.IconOffset or 4), center)
					self:SetTextInset(self.IconPadding, 0)
				end
			end
		end
	end

	local OldThink = Panel.Think

	function Panel:Think()
		OldThink(self)
		local Icon = self.ChoiceIcons[self:GetSelectedID()]

		ReloadIconMaterial(Panel, Icon)
	end

	local function SetupOptionIcon(Combo, _, Option, Icon)
		if Combo:GetSelected() == Option:GetText() then
			Option.Highlight = true
		end
		Option:SetTall(28)
		function Option:PerformLayout( w, h )
			self:SizeToContents()
			self:SetWide(self:GetWide() + 30)

			local w = math.max(self:GetParent():GetWide(), self:GetWide())

			self:SetSize(w, 28)

			if IsValid(self.SubMenuArrow) then
				self.SubMenuArrow:SetSize( 15, 15 )
				self.SubMenuArrow:CenterVertical()
				self.SubMenuArrow:AlignRight( 4 )
			end

			DButton.PerformLayout( self, w, h )
		end
		ReloadIconMaterial(Option, Icon)
		Option.IconPadding = 38
	end

	function Panel:OpenMenu(pControlOpener)
		if pControlOpener and pControlOpener == self.TextEntry then
			return
		end

		-- Don't do anything if there aren't any options..
		if #self.Choices == 0 then return end

		-- If the menu still exists and hasn't been deleted
		-- then just close it and don't open a new one.
		if IsValid(self.Menu) then
			self.Menu:Remove()
			self.Menu = nil
		end

		self.Menu = DermaMenu( false, self )
		ACFPanel:InjectMenuFuncs(self.Menu)
		if self:GetSortItems() then
			local sorted = {}
			for k, v in pairs(self.Choices) do
				local val = tostring(v)
				if string.len(val) > 1 and not tonumber(val) and val:StartWith("#") then
					val = language.GetPhrase(val:sub(2))
				end

				table.insert(sorted, { id = k, data = v, label = val })
			end

			for _, v in SortedPairsByMemberValue(sorted, "label") do
				local option = self.Menu:AddOption(v.data, function() self:ChooseOption(v.data, v.id) end)

				SetupOptionIcon(self, self.Menu, option, self.ChoiceIcons[v.id])

				if self.Spacers[v.id] then
					self.Menu:AddSpacer()
				end
			end
		else
			for k, v in pairs(self.Choices) do
				local option = self.Menu:AddOption(v, function() self:ChooseOption(v, k) end)

				SetupOptionIcon(self, self.Menu, option, self.ChoiceIcons[k])

				if self.Spacers[k] then
					self.Menu:AddSpacer()
				end
			end
		end

		local x, y = self:LocalToScreen(0, self:GetTall())

		self.Menu:SetMinimumWidth(self:GetWide())
		self.Menu:Open(x, y, false, self)
	end

	return Panel
end

function PANEL:AddSlider(Title, Min, Max, Decimals)
	local Panel = self:AddPanel("DNumSlider")
	Panel:DockMargin(0, 0, 0, 5)
	Panel:SetDecimals(Decimals or 0)
	Panel:SetText(Title or "")
	if Min and Max then
		Panel:SetMinMax(Min, Max)
	end
	Panel:SetValue(Min)
	Panel:SetDark(true)

	Panel.Label:SetFont("ACF_Control")

	--- Updates the value of the slider to match the data var
	--- And defines a setter function to react to OnValueChanged
	--- If you want special logic for your DefineSetter, you can override after this call.
	function Panel:LinkToServerData(Key)
		local Value, SettingData = ACF.GetSetting(Key)
		Panel:SetDecimals(SettingData.Decimals or 0)
		Panel:SetMinMax(SettingData.Min, SettingData.Max)
		Panel:SetValue(Value)
		self:SetServerData(Key, "OnValueChanged")
		self:DefineSetter(function(Panel, _, _, Value)
			Panel:SetValue(Value)
			return Value
		end)
	end

	return Panel
end

function PANEL:AddListView()
	local Panel = self:AddPanel("DListView")
	Panel:SetMultiSelect(false)
	Panel:SetWidth(30)
	Panel:SetDataHeight(20)

	local AddColumn = Panel.AddColumn
	local AddLine = Panel.AddLine

	function Panel:AddColumn(...)
		local Column = AddColumn(self, ...)
		Column.Header:SetFont("ACF_Control")

		return Column
	end

	function Panel:AddLine(...)
		local Line = AddLine(self, ...)

		for ColumnID in ipairs(Line.Columns) do
			local Column = Line.Columns[ColumnID]

			if IsValid(Column) then
				Column:SetFont("ACF_Control")
			end
		end

		self:SetHeight(self:GetHeaderHeight() + (self:GetDataHeight() * #self.Lines))

		return Line
	end

	return Panel
end

function PANEL:AddNumberWang(Label, Min, Max, Decimals)
	local Base = self:AddPanel("ACF_Panel")

	local Wang = Base:Add("DNumberWang")
	Wang:SetDecimals(Decimals or 0)
	Wang:SetMinMax(Min, Max)
	Wang:SetTall(20)
	Wang:Dock(RIGHT)
	-- Focusing the wang moves it after the label, which would dock the label first and squash the wang
	Wang:SetZPos(-1)

	local Text = Base:Add("DLabel")
	Text:SetText(Label or "Text")
	Text:SetFont("ACF_Control")
	Text:SetDark(true)
	Text:Dock(TOP)

	return Wang, Text
end

function PANEL:AddCollapsible(Text, State, Icon)
	if State == nil then State = true end

	local Base = vgui.Create("ACF_Panel")
	Base:DockMargin(5, 5, 5, 10)

	local Category = self:AddPanel("DCollapsibleCategory")
	Category:SetLabel(Text or "Title")
	Category.Header:SetFont("ACF_Title")
	Category.Header:SetSize(0, 24)
	Category.Image = Category.Header:Add("DImage")
	Category.Image:SetPos(4, 4)
	Category.Image:SetSize(24 - 8, 24 - 8)

	function Category:SetIcon(iconStr)
		if iconStr == nil then
			Category.Header:SetTextInset(0, 0)
			self.Image:Hide()
			return
		end

		Category.Header:SetTextInset(26, 0)
		self.Image:Show()
		self.Image:SetImage(iconStr)
	end

	if Icon ~= nil then
		Category:SetIcon(Icon)
	end

	Category:DoExpansion(State)
	Category:SetContents(Base)

	function Category:Paint(w, h)
		local Skin = self:GetSkin()
		local OldHeight = self:GetHeaderHeight()
		self:SetHeaderHeight(OldHeight + 1)
		Skin:PaintCollapsibleCategory(self, w, h)
		self:SetHeaderHeight(OldHeight)
	end

	function Category:AnimSlide(_, Delta, Data)
		self:InvalidateLayout()
		self:InvalidateParent()

		local _, CH = self.Contents:ChildrenSize()

		if self:GetExpanded() then
			Data.From = self.Header:GetTall()
			Data.To = CH
		else
			Data.From = CH
			Data.To = self.Header:GetTall()
		end

		if IsValid(self.Contents) then self.Contents:SetVisible(true) end
		self:SetTall(Lerp(Delta, Data.From, Data.To))
	end

	Category:SetAnimTime(0.2)
	Category.animSlide = Derma_Anim("Anim", Category, Category.AnimSlide)

	return Base, Category
end

function PANEL:AddMenuReload(Command)
	local Reload = self:AddButton("#acf.menu.reload")
	local ReloadDesc = language.GetPhrase("acf.menu.reload_desc"):format(Command)
	Reload:SetTooltip(ReloadDesc)

	function Reload:DoClickInternal()
		RunConsoleCommand(Command)
	end
end

function PANEL:AddPonderAddonCategory(AddonID, CategoryID)
	local HasPonder = Ponder ~= nil
	local PonderText = language.GetPhrase("acf.menu.ponder_button")

	if not HasPonder then
		local Button = self:AddButton(HasPonder and PonderText:format(StoryboardName) or "#acf.menu.ponder_not_installed")

		function Button:DoClick() gui.OpenURL("https://steamcommunity.com/sharedfiles/filedetails/?id=3404950276") end

		return Button
	end

	local Name = language.GetPhrase(Ponder.API.RegisteredAddonCategories[AddonID][CategoryID].Name)
	local Button = self:AddButton(HasPonder and PonderText:format(Name))

	function Button:DoClick()
		if not IsValid(Ponder.UIWindow) then
			Ponder.UIWindow = vgui.Create("Ponder.UI")
		else
			Ponder.UIWindow:PonderShow()
		end

		local UI = Ponder.UIWindow
		UI:LoadAddonCategoriesIndex(AddonID, CategoryID)
	end

	return Button
end

function PANEL:AddWikiLink(Name, RelativeURL)
	local Text = language.GetPhrase("See Wiki Page For %s")

	local Button = self:AddButton(Text:format(Name))

	function Button:DoClick()
		ACF.OpenWikiArticle(RelativeURL)
	end

	return Button
end

function PANEL:AddGraph()
	local Base = self:AddPanel("Panel")
	Base:DockMargin(0, 5, 0, 5)
	Base:SetMouseInputEnabled(true)

	-- Color of the back pane of the graph
	AccessorFunc(Base, "BGColor", "BGColor", FORCE_COLOR)
	AccessorFunc(Base, "FGColor", "FGColor", FORCE_COLOR)
	AccessorFunc(Base, "GridColor", "GridColor", FORCE_COLOR)

	Base:SetBGColor(Color(255, 255, 255))	-- Back panel
	Base:SetFGColor(Color(25, 25, 25))		-- Border lines, text
	Base:SetGridColor(Color(175, 175, 175))	-- Grid lines

	-- Number of pixels per sample for function-based plotting
	-- Lower = more resolution (more lines), Higher = less resolution (less lines)
	Base.SetFidelity = function(self, Value) self.Fidelity = math.max(1, math.floor(Value)) end
	Base.GetFidelity = function(self) return self.Fidelity end
	Base:SetFidelity(32)

	-- Multiplies resulting grid spacing by this amount, grid spacing is dependent on the range of each axis
	Base.SetGridFidelity = function(self, Value) self.GridFidelity = math.max(0.1, math.floor(Value)) end
	Base.GetGridFidelity = function(self) return self.GridFidelity end
	Base:SetGridFidelity(2)

	Base.SetXRange = function(self, Min, Max)
		self.MinX = math.min(Min, Max)
		self.MaxX = math.max(Min, Max)

		self.XRange = self.MaxX - self.MinX
	end
	Base.GetXRange = function(self) return self.XRange end
	Base:SetXRange(0, 100)

	Base.SetXSpacing = function(self, Spacing) self.XSpacing = math.abs(Spacing) end
	Base.GetXSpacing = function(self) return self.XSpacing end
	Base:SetXSpacing(100)

	Base.SetYRange = function(self, Min, Max)
		self.MinY = math.min(Min, Max)
		self.MaxY = math.max(Min, Max)

		self.YRange = self.MaxY - self.MinY
	end
	Base.GetYRange = function(self) return self.YRange end
	Base:SetYRange(0, 100)

	Base.SetYSpacing = function(self, Spacing) self.YSpacing = math.abs(Spacing) end
	Base.GetYSpacing = function(self) return self.YSpacing end
	Base:SetYSpacing(100)

	Base.SetXLabel = function(self, Name) self.XLabel = Name end
	Base.GetXLabel = function(self) return self.XLabel end
	Base:SetXLabel("")

	Base.SetYLabel = function(self, Name) self.YLabel = Name end
	Base.GetYLabel = function(self) return self.YLabel end
	Base:SetYLabel("")

	Base.Functions	= {}
	Base.LimitFunctions = {}
	Base.Points		= {}
	Base.Lines		= {}
	Base.Tables		= {}

	-- Any functions passed here will be provided X as an argument, using the X range of the graph, and is expected to return a value for Y
	Base.PlotFunction = function(self, Label, Col, Func)
		self.Functions[Label] = {func = Func, col = Col or Color(255, 0, 255)}
	end

	-- Same as above, but with limits built in
	Base.PlotLimitFunction = function(self, Label, Min, Max, Col, Func)
		local NMin = math.min(Min, Max)
		local NMax = math.max(Min, Max)
		local Range = NMax - NMin
		self.LimitFunctions[Label] = {func = Func, min = NMin, max = NMax, range = Range, col = Col or Color(255, 0, 255)}
	end

	-- Directly plot a point
	Base.PlotPoint = function(self, Label, X, Y, Col)
		self.Points[Label] = {x = X, y = Y, col = Col or Color(255, 0, 255)}
	end

	-- Places a line that is either vertical or horizontal, to represent a limit
	Base.PlotLimitLine = function(self, Label, Vertical, Value, Col)
		self.Lines[Label] = {isvert = Vertical, val = Value, col = Col or Color(255, 0, 255)}
	end

	-- Directly plot a specific line on the table
	-- Should be numerically and sequentially indexed from 1 to max
	-- Table should be populated with table(x = X, y = Y)
	Base.PlotTable = function(self, Label, Table, Col)
		self.Tables[Label] = {tbl = Table, col = Col or Color(255, 0, 255)}
	end

	Base.ClearFunctions = function(self) self.Functions = {} end
	Base.ClearLimitFunctions = function(self) self.LimitFunctions = {} end
	Base.ClearLimitLines = function(self) self.Lines = {} end
	Base.ClearPoints = function(self) self.Points = {} end
	Base.ClearTables = function(self) self.Tables = {} end

	Base.Clear = function(self)
		self:ClearFunctions()
		self:ClearLimitFunctions()
		self:ClearLimitLines()
		self:ClearPoints()
		self:ClearTables()
	end

	Base.Paint = function(self, w, h)
		surface.SetDrawColor(self.BGColor)
		surface.DrawRect(0, 0, w, h)

		local GridX		= self.XRange / self.XSpacing
		local GridY		= self.YRange / self.YSpacing

		local Hovering	= self:IsHovered()
		local LocalMouseX, LocalMouseY		= 0, 0
		local ScaledMouseX, ScaledMouseY	= 0, 0
		if Hovering then
			local PanelPosX, PanelPosY	= Base:LocalToScreen(0, 0)
			local MouseX, MouseY	= input.GetCursorPos()
			LocalMouseX		= math.Clamp(MouseX - PanelPosX, 0, w)
			LocalMouseY		= h - math.Clamp(MouseY - PanelPosY, 0, h)

			ScaledMouseX	= (LocalMouseX / w) * self.XRange
			ScaledMouseY	= (LocalMouseY / h) * self.YRange
		end

		surface.SetDrawColor(self.GridColor)
		for I = 1, math.floor(GridX) do
			local xpos	= I * (w / GridX)
			surface.DrawLine(xpos, 0, xpos, h)
		end

		for I = 1, math.floor(GridY) do
			local ypos	= h - (I * (h / GridY))
			surface.DrawLine(0, ypos, w, ypos)
		end

		-- Limit lines, e.g. idle/minimum RPM for engines
		for _, v in pairs(self.Lines) do
			surface.SetDrawColor(v.col)

			if v.isvert then
				local pos	= h - ((v.val / self.YRange) * h)
				surface.DrawLine(0, pos, w, pos)
			else
				local pos	= (v.val / self.XRange) * w
				surface.DrawLine(pos, 0, pos, h)
			end
		end

		-- Border
		surface.SetDrawColor(self.FGColor)
		surface.DrawRect(0, h - 2, w, 2)
		surface.DrawRect(0, 2, 2, h - 2)

		draw.SimpleText(self.XLabel, "ACF_Label", w, h - 2, self.FGColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		draw.SimpleText(self.YLabel, "ACF_Label", 2, 0, self.FGColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

		local PosText = "(" .. math.Round(ScaledMouseX, self.XRange < 10 and 2 or 0) .. "," .. math.floor(ScaledMouseY) ..  ")"
		if Hovering then
			if LocalMouseY < (h / 2) then
				draw.SimpleText(PosText, "ACF_Label", w, 0, self.FGColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			else
				draw.SimpleText(PosText, "ACF_Label", 2, h - 2, self.FGColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			end
		end

		-- Points directly plotted
		for k, v in pairs(self.Points) do
			surface.SetDrawColor(v.col)

			local xp	= (w * (v.x / self.XRange))
			local yp	= (h - (h * (v.y / self.YRange)))

			surface.DrawRect(xp - 2, yp - 2, 4, 4)
			draw.SimpleText(k, "ACF_Label", xp, yp + 6, v.col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		-- Lines directly plotted -- HERE
		for k, v in pairs(self.Tables) do

			surface.SetDrawColor(v.col)
			for I = 2, #v.tbl do
				local P1	= v.tbl[I - 1]
				local P2	= v.tbl[I]

				local xp1	= w * (P1.x / self.XRange)
				local yp1	= h - (h * (P1.y / self.YRange))

				local xp2	= w * (P2.x / self.XRange)
				local yp2	= h - (h * (P2.y / self.YRange))

				surface.DrawLine(xp1, yp1, xp2, yp2)

				if (ScaledMouseX >= P1.x) and (ScaledMouseX <= P2.x) and Hovering then
					local Range	= P2.x - P1.x
					local Scale	= (ScaledMouseX - P1.x) / Range

					local Val	= Lerp(Scale, P1.y, P2.y)
					local yp	= h - (h * (Val / self.YRange))

					surface.DrawRect(LocalMouseX - 2, yp - 2, 4, 4)
					draw.SimpleText(k .. ": " .. math.Round(Val, 1), "ACF_Label", LocalMouseX, yp - 2, v.col, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
		end

		-- Limitless functions
		local Points = self.XRange / self.Fidelity
		local Spacing = self.XRange / Points
		for k, v in pairs(self.Functions) do
			surface.SetDrawColor(v.col)

			for I = 1, Points do
				local In	= v.func((I - 1) * Spacing)
				local In2	= v.func(I * Spacing)

				local xp1	= (((I - 1) * self.Fidelity) / self.XRange) * w
				local yp1	= h - (h * (In / self.YRange))

				local xp2	= ((I * self.Fidelity) / self.XRange) * w
				local yp2	= h - (h * (In2 / self.YRange))

				surface.DrawLine(xp1, yp1, xp2, yp2)
			end

			if Hovering then
				local In	= v.func(ScaledMouseX)
				local Check	= h * (In / self.YRange)
				local yp	= (h - (h * (In / self.YRange)))

				if LocalMouseY >= (Check - 16) and LocalMouseY <= (Check + 16) then
					surface.DrawRect(LocalMouseX - 2, yp - 2, 4, 4)
					draw.SimpleText(k .. ": " .. math.Round(In, 1), "ACF_Label", LocalMouseX, yp - 2, v.col, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
		end

		-- Limited functions
		for k, v in pairs(self.LimitFunctions) do
			local GridRange		= (w * (v.range / self.XRange))
			local LinePoints	= GridRange / self.Fidelity
			local LineSpacing	= v.range / LinePoints

			local LineStart		= w * (v.min / self.XRange)

			surface.SetDrawColor(v.col)
			for I = 1, LinePoints do
				local In	= v.func(v.min + ((I - 1) * LineSpacing))
				local In2	= v.func(math.min(v.max, v.min + (I * LineSpacing)))

				local xp1	= LineStart + ((I - 1) * self.Fidelity)
				local yp1	= (h - (h * (In / self.YRange)))

				local xp2	= LineStart + (I * self.Fidelity)
				local yp2	= (h - (h * (In2 / self.YRange)))

				surface.DrawLine(xp1, yp1, xp2, yp2)
			end

			if (ScaledMouseX >= v.min) and (ScaledMouseX <= v.max) then
				local In	= v.func(ScaledMouseX)
				local Check	= h * (In / self.YRange)
				local yp	= (h - (h * (In / self.YRange)))

				if LocalMouseY >= (Check - 16) and LocalMouseY <= (Check + 16) then
					surface.DrawRect(LocalMouseX - 2, yp - 2, 4, 4)
					draw.SimpleText(k .. ": " .. math.Round(In, 1), "ACF_Label", LocalMouseX, yp - 2, v.col, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
		end
	end

	return Base
end

-- A blank canvas panel used to draw a schematic of an object (e.g. a bullet's side profile).
-- Unlike AddGraph, there's no grid/axes -- the draw callback just gets the full canvas size and draws whatever it wants.
function PANEL:AddVisualizer()
	local Base = self:AddPanel("Panel")
	Base:DockMargin(0, 5, 0, 5)
	Base:SetMouseInputEnabled(true)

	AccessorFunc(Base, "BGColor", "BGColor", FORCE_COLOR)
	Base:SetBGColor(Color(30, 30, 30))

	Base.DrawFunc = nil
	Base.Regions  = {}

	-- Sets the function called every Paint with (self, w, h) to draw the visual
	Base.SetDrawFunc = function(self, Func) self.DrawFunc = Func end
	Base.Clear = function(self) self.DrawFunc = nil end

	-- Registers a hoverable rectangle of the canvas with a label shown in a tooltip (e.g. a material name).
	-- Regions are checked most-recently-added first, so draw the base shape's region before any detail
	-- drawn on top of it (e.g. a liner cavity or tracer tip) so the detail's label wins when hovered.
	Base.AddRegion = function(self, x, y, w, h, Label)
		local Regions = self.Regions
		Regions[#Regions + 1] = { x = x, y = y, w = w, h = h, label = Label }
	end

	Base.Paint = function(self, w, h)
		surface.SetDrawColor(self.BGColor)
		surface.DrawRect(0, 0, w, h)

		self.Regions = {}

		if self.DrawFunc then
			self.DrawFunc(self, w, h)
		end

		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawOutlinedRect(0, 0, w, h)

		if self:IsHovered() then
			local PanelPosX, PanelPosY = self:LocalToScreen(0, 0)
			local MouseX, MouseY       = input.GetCursorPos()
			local LocalMouseX          = MouseX - PanelPosX
			local LocalMouseY          = MouseY - PanelPosY
			local Regions              = self.Regions
			local Label

			for I = #Regions, 1, -1 do
				local Region = Regions[I]

				if LocalMouseX >= Region.x and LocalMouseX <= Region.x + Region.w and LocalMouseY >= Region.y and LocalMouseY <= Region.y + Region.h then
					surface.SetDrawColor(255, 255, 255, 20 + ((math.sin(SysTime() * 7) + 1) * 20))
					surface.DrawRect(Region.x, Region.y, Region.w, Region.h)

					Label = Region.label

					break
				end
			end

			if Label then
				surface.SetFont("ACF_Label")

				-- Labels may span multiple lines (e.g. a material name with its dimensions on the
				-- line below), so the box is sized to the widest line and the full stack's height.
				local Lines = string.Explode("\n", Label)
				local TextW, LineH = 0, select(2, surface.GetTextSize(""))

				for _, Line in ipairs(Lines) do
					TextW = math.max(TextW, surface.GetTextSize(Line))
				end

				local TextH = LineH * #Lines
				local PadX, PadY = 6, 4
				local BoxX = math.Clamp(LocalMouseX + 12, 0, math.max(w - TextW - PadX * 2, 0))
				local BoxY = math.Clamp(LocalMouseY + 12, 0, math.max(h - TextH - PadY * 2, 0))

				surface.SetDrawColor(20, 20, 20, 230)
				surface.DrawRect(BoxX, BoxY, TextW + PadX * 2, TextH + PadY * 2)
				surface.SetDrawColor(255, 255, 255, 255)
				surface.DrawOutlinedRect(BoxX, BoxY, TextW + PadX * 2, TextH + PadY * 2)

				for I, Line in ipairs(Lines) do
					draw.SimpleText(Line, "ACF_Label", BoxX + PadX, BoxY + PadY + (I - 1) * LineH, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				end
			end
		end
	end

	return Base
end

-- Lerps linearly between two matrices
-- This is in no way correct, but works fine for this purpose
-- Matrices need to be affine, shear is not preserved
local function LerpMatrix(A, B, t)
	if not A:IsRotationMatrix() or not B:IsRotationMatrix() then
		return B
	end

	t = math.Clamp(t, 0, 1)

	local Pos = A:GetTranslation() * (1 - t) + B:GetTranslation() * t

	-- rotate A angle towards B angle
	local Ang = A:GetAngles()
	local A_Dir = A:GetForward()
	local B_Dir = B:GetForward()

	local Dot = A_Dir:Dot(B_Dir)
	if Dot < 0.999999 then
		local RotAxis = A_Dir:Cross(B_Dir)
		RotAxis:Normalize()

		local RotAngle = 180 / math.pi * math.acos(Dot)
		Ang:RotateAroundAxis(RotAxis, RotAngle * t)
	end

	local Scale = A:GetScale() * (1 - t) + B:GetScale() * t

	local C = Matrix()
	C:SetTranslation(Pos)
	C:SetAngles(Ang)
	C:SetScale(Scale)

	return C
end

-- Rotates the matrix roll towards zero
local function RotateMatrixRollToZero(A, t)
	local Angles = A:GetAngles()
	Angles:RotateAroundAxis(A:GetForward(), -t * Angles.r)

	local B = Matrix(A)
	B:SetAngles(Angles)

	return B
end

-- Returns the distance from P to the closest point on a box
-- From https://iquilezles.org/articles/distfunctions/
local function BoxSDF(P, Box)
	local Q = Vector(math.abs(P.x), math.abs(P.y), math.abs(P.z)) - Box

	local D1 = Vector(math.max(0, Q.x), math.max(0, Q.y), math.max(0, Q.z)):Length()
	local D2 = math.min(math.max(Q.x, math.max(Q.y, Q.z)), 0)

	return D1 + D2
end

function PANEL:AddModelPreview(Model, Rotate, GhostEntClass)
	local Settings = {
		Height   = 120,				-- Default height of the panel

		Pitch    = 15,				-- Default pitch angle, camera will kinda bob up and down with nonzero setting
		Rotation = Angle(0, -35, 0) -- Default rotation rate
	}

	local Panel    = self:AddPanel("DModelPanel")
	Panel.Rotate   = tobool(Rotate)
	Panel.Settings = Settings -- Storing the default settings

	Panel.IsMouseDown = false
	Panel.InitialMouseOffset = Vector(0, 0)
	Panel.LastMouseOffset = Vector(0, 0)

	Panel.RotationDirection = 1
	Panel.ModelScale = Vector(1, 1, 1)
	Panel.ScaleMatrix = Matrix()

	function Panel:SetRotateModel(Bool)
		self.Rotate = tobool(Bool)
	end

	function Panel:SetModelScale(Scale, AbsoluteScale)
		if not Scale then return end

		if isnumber(Scale) then
			Scale = Vector(Scale, Scale, Scale)
		end

		self.ModelScale    = Scale
		self.AbsoluteScale = AbsoluteScale or false

		local BoxSize = self.BoxSize
		local BaseCamDistance = 1.2 * math.max(BoxSize.x, math.max(BoxSize.y, BoxSize.z))
		self.CamDistance = BaseCamDistance + math.max(Scale.x, math.max(Scale.y, Scale.z))

		local Entity = self:GetEntity()
		Scale = AbsoluteScale and Scale or Scale / BoxSize
		self.ScaleMatrix = Matrix()
		self.ScaleMatrix:Scale(Scale)
		Entity:EnableMatrix("RenderMultiply", self.ScaleMatrix)

		if GhostEntClass == "Primary" or GhostEntClass == "Secondary" then
			local GhostData = {
				[GhostEntClass] = {Scale = self.ModelScale, AbsoluteScale = self.AbsoluteScale, PosOffset = self.GhostPosOffset, AngOffset = self.GhostAngOffset}
			}

			ACF.UpdateGhostEntity(GhostData)
		end
	end

	function Panel:DrawEntity(Bool)
		local Entity = self:GetEntity()

		if IsValid(Entity) then
			Entity:SetNoDraw(not Bool)
		end

		self.NotDrawn = not Bool
	end

	function Panel:UpdateModel(Path, Material)
		if not isstring(Path) then
			return self:DrawEntity(false)
		end

		local Center = ModelData.GetModelCenter(Path)

		if not Center then
			return self:DrawEntity(false)
		end

		local Size = ModelData.GetModelSize(Path)
		local StartMatrix = Matrix()

		-- looks a bit nicer with this
		if string.find(Path, "engines") ~= nil then
			StartMatrix:Rotate(Angle(self.Settings.Pitch, 0, 0))
		elseif string.find(Path, "reciever") ~= nil then
			StartMatrix:Rotate(Angle(self.Settings.Pitch, 180, 0))
		else
			StartMatrix:Rotate(Angle(self.Settings.Pitch, -90, 0))
		end

		self.RotMatrix = Matrix(StartMatrix)
		self.TargetRotMatrix = Matrix(StartMatrix)

		self.CamCenter = Center
		self.CamDistance = 1.2 * math.max(Size.x, math.max(Size.y, Size.z))

		self.BoxSize = Vector(Size) -- Used for zooming

		self.CamDistanceMul = 1
		self.CamDistanceMulTarget = 1

		self:DrawEntity(true)
		self:SetModel(Path)
		self:SetCamPos(Center + Vector(-self.CamDistance, 0, 0))

		local ModelInfo = util.GetModelInfo(Path)
		local Dimensions = (ModelInfo.HullMax - ModelInfo.HullMin)
		local Size = Dimensions:Length()
		local FOV = math.deg(math.atan(Size / self.CamDistance))
		local ClampedFOV = math.min(2 * FOV, 150) -- Probably won't need more than 150 FOV
		self.DefaultFOV = ClampedFOV
		self:SetFOV(ClampedFOV)

		if Material then
			local Entity = self:GetEntity()
			Entity:SetMaterial(Material)
		end

		if GhostEntClass == "Primary" or GhostEntClass == "Secondary" then
			local GhostData = {
				[GhostEntClass] = {Model = Path, Material = Material or "", Scale = self.ModelScale or Vector(1, 1, 1), AbsoluteScale = self.AbsoluteScale, PosOffset = self.GhostPosOffset, AngOffset = self.GhostAngOffset}
			}

			ACF.UpdateGhostEntity(GhostData)
		end
	end

	function Panel:UpdateSettings(Data)
		if not istable(Data) then Data = nil end

		self:SetHeight(Data and Data.Height or Settings.Height)
		self:SetFOV(Data and Data.FOV or self.DefaultFOV)
		self.GhostPosOffset = Data and Data.PosOffset
		self.GhostAngOffset = Data and Data.AngOffset

		-- Apply bodygroup if specified (group 0 for all munition models)
		if Data and Data.Bodygroup ~= nil then
			local Entity = self:GetEntity()
			if IsValid(Entity) then
				Entity:SetBodygroup(0, Data.Bodygroup)
			end
		end
	end

	function Panel:OnMousePressed(Button)
		if Button ~= MOUSE_LEFT then return end

		local MouseOffset = Vector(self:ScreenToLocal(input.GetCursorPos()))

		if MouseOffset:WithinAABox(Vector(0, 0, -1), Vector(self:GetWide(), self:GetTall(), 1)) then
			self.IsMouseDown = true
			self.InitialMouseOffset = MouseOffset
			self.LastMouseOffset = MouseOffset
		end
	end

	function Panel:OnMouseReleased_impl(Button)
		if Button ~= MOUSE_LEFT then return end

		self.IsMouseDown = false

		-- Reset target angles
		self.TargetRotMatrix:SetAngles(Angle(self.Settings.Pitch, self.TargetRotMatrix:GetAngles().y, 0))

		-- Find what direction user was rotating, and keep rotating in the same direction
		local YawDiff = self.TargetRotMatrix:GetAngles().y - self.RotMatrix:GetAngles().y
		self.RotationDirection = (YawDiff <= 0) and 1 or -1
	end

	function Panel:OnMouseReleased(Button)
		self:OnMouseReleased_impl(Button)
	end

	function Panel:LayoutEntity()
		if self.NotDrawn then return end

		if self.bAnimated then
			self:RunAnimation()
		end

		if not self.Rotate then return end
		if not self.RotMatrix then return end

		-- Handle mouse movement
		if self.IsMouseDown then
			local MouseOffset = Vector(self:ScreenToLocal(input.GetCursorPos()))
			local Delta = MouseOffset - self.LastMouseOffset

			-- Rotate towards mouse movement
			local Rotation = Angle(Delta.y * 0.7, -Delta.x, 0) * FrameTime() * 48

			Rotation.p = math.Clamp(Rotation.p, -5, 5)
			Rotation.y = math.Clamp(Rotation.y, -15, 15)

			self.TargetRotMatrix:Rotate(Rotation)

			self.LastMouseOffset = MouseOffset
		else
			-- Spin around like normal when not panning
			self.TargetRotMatrix:Rotate(self.Settings.Rotation * FrameTime() * self.RotationDirection)
		end

		-- Lerp rotation towards target
		local LerpT = math.Clamp(FrameTime() * 4, 0.05, 0.3)
		self.RotMatrix = LerpMatrix(self.RotMatrix, self.TargetRotMatrix, LerpT)

		-- Rotate roll towards zero when not panning
		if not self.IsMouseDown then
			self.RotMatrix = RotateMatrixRollToZero(self.RotMatrix, LerpT * 0.25)
		end

		-- Compute zoom distance
		if self.IsMouseDown and input.IsMouseDown(MOUSE_RIGHT) then
			local DistToBox = BoxSDF(self.RotMatrix * Vector(-self.CamDistance, 0, 0), self.BoxSize)
			local Fraction = math.pow(1 - DistToBox / self.CamDistance, 0.5)

			self.CamDistanceMulTarget = Fraction
		else
			self.CamDistanceMulTarget = 1
		end

		-- Lerp distance towards target
		self.CamDistanceMul = self.CamDistanceMul + (self.CamDistanceMulTarget - self.CamDistanceMul) * LerpT * 0.5

		local CamTransform = Matrix()
		CamTransform:Translate(self.CamCenter)
		CamTransform:Rotate(self.RotMatrix:GetAngles())
		CamTransform:Translate(Vector(-self.CamDistance * self.CamDistanceMul, 0, 0))

		self:SetLookAng(CamTransform:GetAngles())
		self:SetCamPos(CamTransform:GetTranslation())

		-- Mousedown state gets "stuck" if cursor is outside the panel when releasing, so, adding this
		if self.IsMouseDown and not input.IsMouseDown(MOUSE_LEFT) then
			self:OnMouseReleased_impl(MOUSE_LEFT)
		end
	end

	Panel:UpdateModel(Model)
	Panel:UpdateSettings()

	return Panel
end

function PANEL:PerformLayout()
	self:SizeToChildren(true, true)
end

function PANEL:GenerateExample()
end

-- Instantiates a table of a given width and height and returns the DIconLayout object.
function PANEL:AddTable(Width, Height, BorderColor, BorderWidth)
	Width = math.max(Width, 1)
	Height = math.max(Height, 1)
	BorderWidth = BorderWidth or 2
	BorderColor = BorderColor or NamedColor("Slider.TextColor")

	local Base = self:AddPanel("Panel")
	Base:DockMargin(0, 0, 0, 5)

	local TablePanel = Base:Add("DIconLayout")
	TablePanel.TableIndex = {}
	TablePanel.TableWidth = Width
	TablePanel.TableHeight = Height
	TablePanel:Dock(LEFT)
	TablePanel:DockMargin(BorderWidth * 2, BorderWidth * 2, BorderWidth * 2, BorderWidth * 2)
	TablePanel:Layout()

	-- Make sure the table has valid indices before trying to access them.
	for _ = 1, Height do
		table.insert(TablePanel.TableIndex, {})
	end

	-- Populate the table with empty cells ready for assignment.
	for h = 1, Height do
		for w = 1, Width do
			local ListLabel = TablePanel:Add("DLabel")
			ListLabel:SetDark(true)
			ListLabel:SetText("")
			ListLabel:SetSize(60, 20)
			ListLabel:DockPadding(BorderWidth, BorderWidth, BorderWidth, BorderWidth)
			TablePanel.TableIndex[h][w] = ListLabel
		end
	end

	-- Border of the table with dark mode support
	function Base:PaintOver(Width, Height)
		surface.SetDrawColor(BorderColor)
		surface.DrawOutlinedRect(0, 0, Width, Height, BorderWidth)
	end

	-- Set up setters for cell values
	TablePanel.SetCellValue = function(X, Y, Value, Font, Width, Height)
		Font = Font or "ACF_Label"
		TablePanel.TableIndex[Y][X]:SetText(Value)
		TablePanel.TableIndex[Y][X]:SetFont(Font)
		if Width and Height then
			TablePanel.TableIndex[Y][X]:SetSize(Width, Height)
		end
		TablePanel:PerformLayout()
	end

	-- Set the size of all cells in the table to be this.
	TablePanel.SetCellsSize = function(Width, Height)
		for y = 1, #TablePanel.TableIndex do
			for x = 1, #TablePanel.TableIndex[1] do
				TablePanel.TableIndex[y][x]:SetSize(Width, Height)
			end
		end
		TablePanel:SetMinimumSize(Width * #TablePanel.TableIndex[1], Height * #TablePanel.TableIndex)
		Base:SetSize(Width * #TablePanel.TableIndex[1] + 2 * BorderWidth, Height * #TablePanel.TableIndex + 2 * BorderWidth)
		TablePanel:PerformLayout()
	end

	return TablePanel
end

derma.DefineControl("ACF_Panel", "", PANEL, "Panel")