local DefaultDescription = [[
!Some vehicles may not have everything listed below!

Look at baseplate or wheels with physgun and press R to unfreeze. Then press ALT + E anywhere on the vehicle to enter.

W/A/S/D/Space for movement and brakes
R to toggle turret lock
Mouse3 for ballistic computer lase
F for radar lock

Mouse1 for primary weapon
Mouse2 for secondary weapon
Left Alt for tertiary weapon
Shift for smokes

Number 1/2/3/... to select the next ammo type to load, double press to force a reload
]]

-- Returns the information header and the remaining dupe string of an ad2 file without deserializing the dupe
local function GetInfo(str)
	local last = str:find("\2")
	if not last then
		error("Attempt to read AD2 file with malformed info block!")
	end
	local info = {}
	local ss = str:sub(1, last - 1)
	for k, v in ss:gmatch("(.-)\1(.-)\1") do
		info[k] = v
	end

	if info.check ~= "\r\n\t\n" then
		if info.check == "\10\9\10" then
			error("Detected AD2 file corrupted in file transfer (newlines homogenized)(when using FTP, transfer AD2 files in image/binary mode, not ASCII/text mode)!")
		elseif info.check ~= nil then
			error("Detected AD2 file corrupted by newline replacements (copy/pasting the data in various editors can cause this!)")
		else
			error("Attempt to read AD2 file with malformed info block!")
		end
	end
	return info, str:sub(last + 2)
end

-- Adds one row to a table, escaping every value since packs are written by the community
local function InsertRow(name, columns, ...)
	local values = {...}
	for i = 1, select("#", ...) do values[i] = sql.SQLStr(tostring(values[i] or "")) end
	sql.Query("INSERT INTO " .. name .. " (" .. columns .. ") VALUES (" .. table.concat(values, ", ") .. ")")
end

-- The point costs shown when hovering a tile, as bars filled by their share of the dupe's cost
local CostBars = {
	{ Label = "Firepower", Column = "firepowercost", Color = Color(230, 90, 70) },
	{ Label = "Mobility", Column = "mobilitycost", Color = Color(80, 160, 235) },
	{ Label = "Armor", Column = "armorcost", Color = Color(150, 200, 90) },
}

-- The preview, cut at a word to fit a number of lines
local function ParsePreview(Text, Width, Lines)
	local function Parse(String) return markup.Parse("<font=ACF_Dupe_Label><colour=255,255,255>" .. markup.Escape(String) .. "</colour></font>", Width) end

	surface.SetFont("ACF_Dupe_Label")
	local _, LineH = surface.GetTextSize("A")
	local Parsed = Parse(Text)

	while Parsed:GetHeight() > LineH * Lines + 1 and Text:find(" ") do
		Text = Text:match("^(.*) ")
		Parsed = Parse(Text .. "...")
	end

	return Parsed
end

local CrewIcon    = Material("icon16/user.png")
local IconBacking = Color(225, 225, 225)

-- What a tile lists about its vehicle when hovered, as text and icons that flow left to right.
-- One with Break starts a row if there is room, one with Fixed always does
local function ListFeatures(Features)
	local Items = {}
	local function Add(Item) Items[#Items + 1] = Item end
	local function Label(Entry) return (Entry.count > 1 and Entry.count .. "x " or "") .. Entry.name end

	for _, Weapon in ipairs(Features.weapons or {}) do
		Add({ Text = Label(Weapon), Break = true, Shells = #Weapon.ammo })

		for _, Round in ipairs(Weapon.ammo) do
			local Type = ACF.Classes.GetTypeByName("ACF.Ammunition." .. Round.name)
			local Tip = { Weapon.name .. " " .. Round.name, "Rounds: " .. Round.count }

			if Round.pen then Tip[#Tip + 1] = (Round.name == "HE" and "Fragment penetration: " or "Penetration: ") .. Round.pen .. " mm" end
			if Round.blast then Tip[#Tip + 1] = "Blast radius: " .. Round.blast .. " m" end
			if Round.velocity then Tip[#Tip + 1] = "Muzzle velocity: " .. Round.velocity .. " m/s" end

			Add({ Icon = Material(Type and Type.SpawnIcon or "icon16/help.png", "smooth"), Shell = true, Tip = Tip })
		end
	end

	for i, Part in ipairs(Features.parts or {}) do Add({ Model = Part.model, Tip = { Label(Part) }, Fixed = i == 1 }) end

	local Crew = {}
	for i, Role in ipairs(Features.crew or {}) do Crew[i] = Role.count .. "x " .. Role.name end

	if Crew[1] then Add({ Icon = CrewIcon, Tip = Crew, Fixed = #Features.parts == 0 }) end

	return Items
end

-- A box of details beside the cursor, kept inside the tile
local function DrawTip(Lines, X, Y, TileW, TileH)
	surface.SetFont("ACF_Dupe_Small")

	local Width, LineH = 0, select(2, surface.GetTextSize("A"))
	for _, Line in ipairs(Lines) do Width = math.max(surface.GetTextSize(Line), Width) end

	local W, H = Width + 10, #Lines * LineH + 8
	X = math.Clamp(X + 10, 0, math.max(TileW - W, 0))
	Y = Y + H + 14 > TileH and Y - H - 4 or Y + 14

	draw.RoundedBox(4, X, Y, W, H, color_black)
	for i, Line in ipairs(Lines) do draw.SimpleText(Line, "ACF_Dupe_Small", X + 5, Y + 4 + (i - 1) * LineH, color_white) end
end

-- Places the items and returns functions that draw them and find the one at a position, or nothing if there are none.
-- Weapons are run together if the list is taller than Room. GetTop is given its height and returns where it starts
local function LayoutFeatures(Features, Parent, Left, Width, Room, GetTop)
	local Items = ListFeatures(Features)
	if not Items[1] then return end

	surface.SetFont("ACF_Dupe_Small")
	local Size = select(2, surface.GetTextSize("A")) + 6

	local function Place(Compact)
		local X, Y = 0, 0

		for _, Item in ipairs(Items) do
			local W = Item.Text and surface.GetTextSize(Item.Text) or Size
			local Tail = Item.Shells and 6 + Item.Shells * (Size + 1) or 0 -- A weapon wraps along with its shells

			if X > 0 and (Item.Fixed or (Item.Break and not Compact) or X + W + Tail > Width) then X, Y = 0, Y + Size + 1 end

			Item.X, Item.Y = Left + X, Y
			X = X + W + (Item.Shell and 1 or 6)
		end

		return Y + Size
	end

	local ListH = Place()
	if ListH > Room then ListH = Place(true) end

	local Top = GetTop(ListH)
	for _, Item in ipairs(Items) do
		Item.Y = Item.Y + Top

		if Item.Model then
			Item.Image = vgui.Create("ModelImage", Parent)
			Item.Image:SetPos(Item.X, Item.Y)
			Item.Image:SetSize(Size, Size)
			Item.Image:SetModel(Item.Model)
			Item.Image:SetMouseInputEnabled(false)
			Item.Image:SetPaintedManually(true)
		end
	end

	return function(Fade)
		local Alpha = 255 * Fade

		for _, Item in ipairs(Items) do
			if Item.Shell or Item.Image then draw.RoundedBox(3, Item.X, Item.Y, Size, Size, ColorAlpha(IconBacking, Alpha)) end

			if Item.Text then
				draw.SimpleText(Item.Text, "ACF_Dupe_Small", Item.X, Item.Y + 3, ColorAlpha(CostBars[1].Color, Alpha))
			elseif Item.Icon then
				surface.SetMaterial(Item.Icon)
				surface.SetDrawColor(255, 255, 255, Alpha)
				surface.DrawTexturedRect(Item.X, Item.Y, Size, Size)
			else
				surface.SetAlphaMultiplier(Fade)
				Item.Image:PaintManual()
				surface.SetAlphaMultiplier(1)
			end
		end
	end, function(X, Y)
		for _, Item in ipairs(Items) do
			if Item.Tip and X >= Item.X and X < Item.X + Size and Y >= Item.Y and Y < Item.Y + Size then return Item.Tip end
		end
	end
end

local function LoadDupe(name, path)
	local read = file.Read(path, "GAME")
	local success, dupe, info, moreinfo = AdvDupe2.Decode(read)

	if success then
		AdvDupe2.SendFile(name, read)
		AdvDupe2.Notify("Dupe Loaded: " .. name, NOTIFY_GENERIC)

		-- Yes, this sucks, but there doesn't seem to be a way to detect when ActivateTool is correct otherwise,
		-- the other hooks are predicted which would introduce headache in singleplayer, etc. So this is the best solution I have for now...
		-- If you have a better way please god suggest it I hate this so much - March
		-- (and no PlayerSwitchWeapon is not enough, it says not to use it to detect weapon switching, and again its predicted)
		local Start = SysTime()
		hook.Add("Think", "ACF_WaitForToolGun", function()
			local Player = LocalPlayer()
			local InvalidConditions = (SysTime() - Start > 5) or not IsValid(Player)
			local Weapon = Player:GetActiveWeapon()
			local IsToolGun = IsValid(Weapon) and Weapon:GetClass() == "gmod_tool"
			local ValidConditions = IsToolGun and Weapon:GetMode() == "advdupe2" and AdvDupe2.Info ~= nil and IsValid(AdvDupe2.Info.File) -- Its labels are stale after a spawn menu reload

			if InvalidConditions or ValidConditions then
				hook.Remove("Think", "ACF_WaitForToolGun") -- First, so an error can't repeat every frame
				if ValidConditions then
					AdvDupe2.LoadGhosts(dupe, info, moreinfo, name)
				end
			end
		end)
		spawnmenu.ActivateTool("advdupe2")
	else
		AdvDupe2.Notify("File could not be decoded. (" .. dupe .. ") Upload Canceled.", NOTIFY_ERROR)
	end
end

local function BuildBrowser()
	local DupePath = "data_static/acf_public_dupes"
	local ImagePath = "materials/acf_public_dupes"

	-- SQL Initialization
	sql.Query("DROP TABLE IF EXISTS DupeData")
	sql.Query("DROP TABLE IF EXISTS PackData")

	local Schema = file.Read(DupePath .. "/schema.txt", "GAME")
	if Schema then sql.Query(Schema) end

	local _, DupePacks = file.Find(DupePath .. "/*", "GAME")
	for _, DupePack in ipairs(DupePacks) do
		local Pack = util.JSONToTable(file.Read(DupePath .. "/" .. DupePack .. "/pack.json", "GAME") or "")
		if not Pack then continue end

		InsertRow("PackData", "packid, packname, author, contact", DupePack, Pack.name, Pack.author, Pack.contact)
		for _, Dupe in ipairs(Pack.dupes) do
			local Measured = Dupe.measured
			InsertRow("DupeData", "path, name, cost, weight, firepowercost, mobilitycost, armorcost, features, type, mobility, packid, description, preview", Dupe.path, Dupe.name, Measured.cost, Measured.weight, Measured.firepower, Measured.mobility, Measured.armor, util.TableToJSON(Measured.features or {}), Dupe.type, Dupe.mobility, DupePack, Dupe.description, Dupe.preview)
		end
	end

	local SW, SH = ScrW(), ScrH()
	-- The spawn menu takes up about this much of the screen, so the side column and icons are sized from it
	local RefWinW = math.max(560, math.Round(SW * 0.58))
	local FontScale = math.Clamp(math.min(SW / 1920, SH / 1080), 0.75, 1)
	local SideW = math.max(150, math.Round(RefWinW * 0.22))
	local IconSz = math.max(60, math.floor((RefWinW - SideW - 40) / 4))

	surface.CreateFont("ACF_Dupe_Title", { font = "Roboto", size = math.max(10, math.Round(18 * FontScale)), weight = 850, antialias = true })
	surface.CreateFont("ACF_Dupe_Label", { font = "Roboto", size = math.max(10, math.Round(14 * FontScale)), weight = 650, antialias = true })
	surface.CreateFont("ACF_Dupe_Small", { font = "Roboto", size = math.max(10, math.Round(16 * FontScale)), weight = 600, antialias = true })
	surface.CreateFont("ACF_Dupe_Control", { font = "Roboto", size = math.max(10, math.Round(14 * FontScale)), weight = 550, antialias = true })

	local ElemH = math.max(18, math.Round(22 * FontScale))
	local CollH = math.max(18, math.Round(24 * FontScale))
	local SliderH = math.max(36, math.Round(43 * FontScale))

	-- A DPanel gives ACF_Panel's dark text a light background
	local Browser = vgui.Create("DPanel")
	Browser:DockPadding(5, 5, 5, 5)

	-- Left Column: Filters above the dupe information, scrolling if they don't both fit
	local SideColumn = vgui.Create("Panel", Browser)
	SideColumn:Dock(LEFT)
	SideColumn:SetWide(SideW)

	-- Packs are only read while building, so refreshing builds a new browser in place of this one
	local Refresh = vgui.Create("DButton", SideColumn)
	Refresh:Dock(BOTTOM)
	Refresh:SetText("Refresh Listings")
	Refresh:SetFont("ACF_Dupe_Control")
	Refresh:SetTall(ElemH)

	function Refresh:DoClick()
		local New = BuildBrowser()
		New:SetParent(Browser:GetParent())
		New:Dock(FILL)
		Browser:Remove()
	end

	-- As on the AIO controller's menu page
	local Rebind = vgui.Create("DButton", SideColumn)
	Rebind:Dock(BOTTOM)
	Rebind:DockMargin(0, 0, 0, 5)
	Rebind:SetText("Rebind Keys")
	Rebind:SetFont("ACF_Dupe_Control")
	Rebind:SetTall(ElemH)

	function Rebind:DoClick() ACF.OpenControllerBindsMenu() end

	local SideScroll = vgui.Create("DScrollPanel", SideColumn)
	SideScroll:Dock(FILL)

	local FilterPanel = SideScroll:Add("ACF_Panel")
	FilterPanel:Dock(TOP)

	local InfoPanel = SideScroll:Add("ACF_Panel")
	InfoPanel:Dock(TOP)

	-- What the tiles don't show
	local InfoContent, InfoCat = InfoPanel:AddCollapsible("Extra Information", true)
	InfoCat.Header:SetFont("ACF_Dupe_Title")
	InfoCat.Header:SetTall(CollH)
	local Labels = {}
	for _, name in ipairs({"Author", "Weight", "Date", "Time", "Size", "Controls"}) do
		Labels[name] = InfoContent:AddLabel(name .. ": ")
		Labels[name]:SetFont("ACF_Dupe_Label")
	end

	-- Center Panel: Selection
	local SelectPanel = vgui.Create("DPanel", Browser)
	SelectPanel:Dock(FILL)

	local DupeSheet = vgui.Create("DPropertySheet", SelectPanel)
	DupeSheet:Dock(FILL)

	local function GetDupeFile(dupe)
		return DupePath .. "/" .. dupe.packid .. "/" .. dupe.path .. ".txt"
	end

	local function ShowInfo(dupe)
		local FilePath = GetDupeFile(dupe)
		local readFile = file.Open(FilePath, "rb", "GAME")
		if not readFile then return end

		local readData = readFile:Read(readFile:Size())
		readFile:Close()

		local success, info = pcall(GetInfo, readData:sub(7))

		if success then
			Labels.Date:SetText("Date: " .. (info.date or "Unknown"))
			Labels.Time:SetText("Time: " .. (info.time or "Unknown"))
			Labels.Size:SetText("Size: " .. string.NiceSize(tonumber(info.size or 0)))

			for _, name in ipairs({"Author", "Weight"}) do
				Labels[name]:SetText(name .. ": " .. (dupe[string.lower(name)] or "Unknown"))
			end

			local Description = dupe.description ~= "" and dupe.description or DefaultDescription
			Labels.Controls:SetText("Controls:\n" .. Description)
		end
	end

	local function OnDupeClicked(_, _, New)
		if not New or not New.Data then return end

		LoadDupe(New.Data.name, GetDupeFile(New.Data)) -- While the menu is open, so the tool's panel can build
		g_SpawnMenu:SetHangOpen(false) -- Otherwise Close only releases the hold from having used a text entry
		g_SpawnMenu:Close()
	end

	local ListContainer = vgui.Create("DPanel")
	DupeSheet:AddSheet("All Dupes", ListContainer, "icon16/shape_square.png")

	local DupeList = vgui.Create("DPanelSelect", ListContainer)
	DupeList:Dock(FILL)
	DupeList.OnActivePanelChanged = OnDupeClicked

	local PackLists = {}
	local Packs = sql.Query("SELECT packid, packname FROM PackData")
	if Packs then
		for _, pack in ipairs(Packs) do
			local PackContainer = vgui.Create("DPanel")
			DupeSheet:AddSheet(pack.packname, PackContainer, "icon16/shape_square.png")

			local PackList = vgui.Create("DPanelSelect", PackContainer)
			PackList:Dock(FILL)
			PackList.OnActivePanelChanged = OnDupeClicked

			PackLists[pack.packid] = PackList
		end
	end

	-- Filters
	local FilterContent, FilterCat = FilterPanel:AddCollapsible("Dupe Filters", true)
	FilterCat.Header:SetFont("ACF_Dupe_Title")
	FilterCat.Header:SetTall(CollH)

	local FilterPack = FilterContent:AddComboBox("Pack")
	FilterPack:SetFont("ACF_Dupe_Control")
	FilterPack:SetTall(ElemH)
	FilterPack:AddChoice("Any Pack", nil)
	FilterPack:ChooseOptionID(1)
	if Packs then
		for _, pack in ipairs(Packs) do FilterPack:AddChoice(pack.packname, pack.packid) end
	end

	local FilterType = FilterContent:AddComboBox("Type")
	FilterType:SetFont("ACF_Dupe_Control")
	FilterType:SetTall(ElemH)
	FilterType:AddChoice("Any Type", nil)
	FilterType:ChooseOptionID(1)
	local Types = sql.Query("SELECT DISTINCT type FROM DupeData")
	if Types then
		for _, type in ipairs(Types) do FilterType:AddChoice(type.type, type.type) end
	end

	local FilterMobility = FilterContent:AddComboBox("Mobility")
	FilterMobility:SetFont("ACF_Dupe_Control")
	FilterMobility:SetTall(ElemH)
	FilterMobility:AddChoice("Any Mobility", nil)
	FilterMobility:ChooseOptionID(1)
	local MobilityOptions = sql.Query("SELECT DISTINCT mobility FROM DupeData")
	if MobilityOptions then
		for _, option in ipairs(MobilityOptions) do FilterMobility:AddChoice(option.mobility, option.mobility) end
	end

	local CostData = sql.QueryRow("SELECT min(cost) AS Min, max(cost) AS Max FROM DupeData")
	local CMin, CMax = CostData.Min, CostData.Max
	local FilterCostMin = FilterContent:AddSlider("Min Cost", CMin, CMax)
	FilterCostMin.Label:SetFont("ACF_Dupe_Control")
	FilterCostMin:SetTall(SliderH)
	local FilterCostMax = FilterContent:AddSlider("Max Cost", CMin, CMax)
	FilterCostMax.Label:SetFont("ACF_Dupe_Control")
	FilterCostMax:SetTall(SliderH)
	FilterCostMax:SetValue(CMax)

	local SortLabel = FilterContent:AddLabel("Sort By")
	SortLabel:SetFont("ACF_Dupe_Control")

	local SortBy = FilterContent:AddComboBox("Sort By")
	SortBy:SetFont("ACF_Dupe_Control")
	SortBy:SetTall(ElemH)
	SortBy:AddChoice("None", nil)
	SortBy:AddChoice("Cost", "cost")
	SortBy:AddChoice("Weight", "weight")
	SortBy:ChooseOptionID(1)

	local function CreateDupeIcon(dupe, sz)
		local FilePath = ImagePath .. "/" .. dupe.packid .. "/" .. dupe.path
		local Icon = vgui.Create("DImageButton")
		Icon:SetSize(sz, sz)
		Icon:SetMaterial(Material(FilePath .. ".jpg"))
		Icon:SetTooltip("Click to spawn dupe")
		Icon:SetTooltipDelay(0)
		Icon.Data = dupe
		Icon.OnCursorEntered = function(Panel)
			Panel:InvalidateLayout(true) -- What DImageButton does by default
			ShowInfo(dupe)
		end
		local Cost = math.Round(tonumber(dupe.cost)) .. "p"

		-- Shorten names that would run into the cost
		surface.SetFont("ACF_Dupe_Label")
		local CostW, TextH = surface.GetTextSize(Cost)
		local Room = sz - CostW - 15
		local StripH = TextH + 6
		local Name = dupe.name
		if surface.GetTextSize(Name) > Room then
			while #Name > 0 and surface.GetTextSize(Name .. "...") > Room do Name = Name:sub(1, -2) end
			Name = Name .. "..."
		end

		local Preview = dupe.preview ~= "" and ParsePreview(dupe.preview, sz - 10, 2)
		local Fade = 0

		local Bars, LabelW, ValueW = {}, 0, 0
		for _, Bar in ipairs(CostBars) do
			local Points = tonumber(dupe[Bar.Column])
			if not Points then continue end -- Not measured yet

			local Value = "$" .. math.Round(Points)
			local Share = math.Clamp(Points / math.max(tonumber(dupe.cost), 1), 0, 1)
			Bars[#Bars + 1] = { Label = Bar.Label, Color = Bar.Color, Value = Value, Share = Share }
			LabelW = math.max(surface.GetTextSize(Bar.Label), LabelW)
			ValueW = math.max(surface.GetTextSize(Value), ValueW)
		end

		-- Between the preview and the bars. The preview gives up lines when the list needs the room
		local Bottom = sz - StripH - #Bars * TextH - 3
		local function Below() return StripH + 4 + (Preview and Preview:GetHeight() + 4 or 0) end

		local List, FindTip = LayoutFeatures(util.JSONToTable(dupe.features) or {}, Icon.m_Image, 5, sz - 10, Bottom - Below(), function(ListH)
			local Room = Bottom - ListH

			if Preview and Below() > Room then Preview = ParsePreview(dupe.preview, sz - 10, 1) end
			if Below() > Room then Preview = false end

			return Below()
		end)

		local Tipped = false
		Icon.m_Image.PaintOver = function(Image, w, h) -- On the image, as selecting replaces the button's PaintOver
			Fade = math.Approach(Fade, Icon:IsHovered() and 1 or 0, RealFrameTime() * 5) -- Takes 0.2 s each way
			if (Preview or List or Bars[1]) and Fade > 0 then
				surface.SetDrawColor(0, 0, 0, 215 * Fade)
				surface.DrawRect(0, StripH, w, h - StripH * 2)
				if Preview then Preview:Draw(5, StripH + 4, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 255 * Fade) end
				if List then List(Fade) end

				-- Stacked against the bottom strip
				local Alpha = 255 * Fade
				local BarX, BarW = LabelW + 10, w - LabelW - ValueW - 20
				for i, Bar in ipairs(Bars) do
					local Y = h - StripH - (#Bars - i + 1) * TextH - 3
					local Fill = Bar.Color

					draw.SimpleText(Bar.Label, "ACF_Dupe_Label", 5, Y, ColorAlpha(color_white, Alpha))
					draw.SimpleText(Bar.Value, "ACF_Dupe_Label", w - 5, Y, ColorAlpha(color_white, Alpha), TEXT_ALIGN_RIGHT)

					surface.SetDrawColor(255, 255, 255, 40 * Fade)
					surface.DrawRect(BarX, Y + TextH * 0.3, BarW, TextH * 0.4)
					surface.SetDrawColor(Fill.r, Fill.g, Fill.b, Alpha)
					surface.DrawRect(BarX, Y + TextH * 0.3, BarW * Bar.Share, TextH * 0.4)
				end
			end

			-- Shade the top and bottom strips so the text reads over bright images
			surface.SetDrawColor(0, 0, 0, 140)
			surface.DrawRect(0, 0, w, StripH)
			surface.DrawRect(0, h - StripH, w, StripH)

			draw.SimpleTextOutlined(Name, "ACF_Dupe_Label", 5, 3, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 1, color_black)
			draw.SimpleTextOutlined(Cost, "ACF_Dupe_Label", w - 5, 3, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, 1, color_black)
			draw.SimpleTextOutlined(dupe.type, "ACF_Dupe_Label", 5, h - 3, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM, 1, color_black)
			draw.SimpleTextOutlined(dupe.packname, "ACF_Dupe_Label", w - 5, h - 3, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM, 1, color_black)

			local X, Y = Image:CursorPos()
			local Tip = FindTip and Icon:IsHovered() and FindTip(X, Y)

			if Tip then DrawTip(Tip, X, Y, w, h) end

			-- The tile's own tooltip would cover the popup
			if Tipped ~= (Tip ~= nil) then
				Tipped = Tip ~= nil
				if Tipped then EndTooltip(Icon) else ChangeTooltip(Icon) end
			end
		end
		return Icon
	end

	local function ApplyFilter()
		local _, pack = FilterPack:GetSelected()
		local _, type = FilterType:GetSelected()
		local _, mobility = FilterMobility:GetSelected()
		local _, sort = SortBy:GetSelected()
		local cmin, cmax = FilterCostMin:GetValue(), FilterCostMax:GetValue()

		local query = "SELECT * FROM DupeData NATURAL JOIN PackData WHERE cost BETWEEN " .. cmin .. " AND " .. cmax
		if pack then query = query .. " AND packid = " .. sql.SQLStr(pack) end
		if type then query = query .. " AND type = " .. sql.SQLStr(type) end
		if mobility then query = query .. " AND mobility = " .. sql.SQLStr(mobility) end
		if sort then query = query .. " ORDER BY " .. sort end

		local sz = IconSz

		local dupes = sql.Query(query) or {}
		DupeList:Clear()
		for _, PackList in pairs(PackLists) do PackList:Clear() end

		for _, dupe in ipairs(dupes) do
			DupeList:AddPanel(CreateDupeIcon(dupe, sz))

			local PackList = PackLists[dupe.packid]
			if PackList then PackList:AddPanel(CreateDupeIcon(dupe, sz)) end
		end
	end

	-- Each change restarts the timer, so a slider drag runs one query with the latest values
	local function QueueFilter()
		timer.Create("ACF_DupeFilter", 0.25, 1, function()
			if IsValid(Browser) then ApplyFilter() end
		end)
	end

	FilterPack.OnSelect = QueueFilter
	FilterType.OnSelect = QueueFilter
	FilterMobility.OnSelect = QueueFilter
	FilterCostMin.OnValueChanged = QueueFilter
	FilterCostMax.OnValueChanged = QueueFilter
	SortBy.OnSelect = QueueFilter

	ApplyFilter() -- Load initial list with default filters

	return Browser
end

local TabName = "ACF Public Dupes"

spawnmenu.AddCreationTab(TabName, BuildBrowser, "icon16/shield.png", 201) -- After Dupes and Saves, which are both 200

local function CreateMenu(Menu)
	-- Using Wrapper methods for the sidebar entries
	Menu:AddTitle("#acf.menu.dupe.desc1")
	Menu:AddLabel("#acf.menu.dupe.desc2")

	local OpenBrowser = Menu:AddButton("Open Dupe Browser")

	function OpenBrowser:DoClick()
		g_SpawnMenu:OpenCreationMenuTab(TabName)
	end
end

ACF.Menu.RegisterPage({
	ID       = "acf_dupes",
	Name     = "#acf.menu.dupe",
	Icon     = "arrow_down",
	Order    = 2,
	Build    = CreateMenu,
})