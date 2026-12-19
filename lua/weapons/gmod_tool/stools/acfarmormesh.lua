local ACF = ACF
local IsValid = IsValid
local Classes = ACF.Classes

local CubicInchToM3 = ACF.InchToMCu
local GCmToKgIn      = ACF.gCmToKgIn

-- Units the thickness setting can be entered in, MmPer is how many millimetres make up one of that unit
local ThicknessUnits = {
	mm     = { Name = "Millimetres", MmPer = 1,    Decimals = 0 },
	cm     = { Name = "Centimetres", MmPer = 10,   Decimals = 1 },
	["in"] = { Name = "Inches",      MmPer = 25.4, Decimals = 2 },
}

local function GetThicknessMmPer(Tool)
	local Info = ThicknessUnits[Tool:GetClientInfo("thickness_units")]

	return Info and Info.MmPer or 1
end

local function GetArmorType(ID) return Classes.GetSubtypeByName("ACF.ArmorTypes.BaseArmorType", "ACF.ArmorTypes." .. tostring(ID)) end

TOOL.Category   = (ACF and ACF.CustomToolCategory and ACF.CustomToolCategory:GetBool()) and "ACF" or "Construction"
TOOL.Name       = "#tool.acfarmormesh.name"
TOOL.Command    = nil
TOOL.ConfigName = ""
TOOL.Information = {
	{ name = "left0", stage = 0 },
	{ name = "right0", stage = 0 },
	{ name = "reload0", stage = 0 },
}

TOOL.ClientConVar["material"] = "RHA"

AddCSLuaFile("armormeshmodules/armor_trace.lua")
AddCSLuaFile("armormeshmodules/recursive_trace.lua")
AddCSLuaFile("armormeshmodules/grid_scan.lua")
AddCSLuaFile("armormeshmodules/contraption_readout.lua")
AddCSLuaFile("armormeshmodules/armor_comparison.lua")
AddCSLuaFile("armormeshmodules/stats_graph.lua")

include("armormeshmodules/contraption_readout.lua")

-- Reload is driven from Think rather than TOOL:Reload, which the toolgun gates behind the CanTool hook.
-- Prop protection denies that on entities the player doesn't own, and reading a contraption changes nothing.
-- Think runs every frame client side while KeyPressed stays set for the whole usercmd, so a plain KeyPressed
-- check fires once per frame there. The press is edge latched instead, to run the trace and scan once each.
TOOL.ReloadHeld = false

function TOOL:CheckForReload()
	local FirstTime = IsFirstTimePredicted()
	if not FirstTime then return end

	local Player  = self:GetOwner()
	local Held    = Player:KeyDown(IN_RELOAD)
	local WasHeld = self.ReloadHeld

	self.ReloadHeld = Held

	if not Held or WasHeld then return end

	local Trace = Player:GetEyeTrace()
	if not self:HandleReload(Trace) then return end

	self.Weapon:DoShootEffect(Trace.HitPos, Trace.HitNormal, Trace.Entity, Trace.PhysicsBone, FirstTime)
end

if CLIENT then
	language.Add("tool.acfarmormesh.name", "ACF Armor Mesh")
	language.Add("tool.acfarmormesh.desc", "Applies armor materials to individual convexes of an ACF volumetric mesh")
	language.Add("tool.acfarmormesh.left0", "Apply the selected material to the convex under your crosshair (Shift: apply to all convexes)")
	language.Add("tool.acfarmormesh.right0", "Copy the material of the convex under your crosshair")
	language.Add("tool.acfarmormesh.reload0", "Show contraption readout (Shift: cost breakdown, Ctrl: recursive armor trace, Ctrl+Shift: orthographic armor scan)")

	local ThicknessMin, ThicknessMax           = 0, 1000 -- In millimetres, scaled to the selected unit
	local SphereRadiusMin, SphereRadiusMax     = 0, 2000
	local AlphaMin, AlphaMax                   = 0, 255
	local ScanResolutionMin, ScanResolutionMax = 4, 64
	local ScanSizeMin, ScanSizeMax             = 10, 10000
	local NudgeExponentMin, NudgeExponentMax   = 0, 1

	local SphereRadius      = CreateClientConVar("acfarmormesh_sphere_radius", 0, true, true, "", SphereRadiusMin, SphereRadiusMax)
	CreateClientConVar("acfarmormesh_apply_material", 1, true, true, "", 0, 1)
	CreateClientConVar("acfarmormesh_apply_thickness", 0, true, true, "", 0, 1)
	CreateClientConVar("acfarmormesh_thickness", 0, true, true, "", ThicknessMin, ThicknessMax)
	CreateClientConVar("acfarmormesh_thickness_units", "mm", true, true)
	local AlphaConVar       = CreateClientConVar("acfarmormesh_alpha", 50, true, true, "", AlphaMin, AlphaMax)
	local ClassFilter       = CreateClientConVar("acfarmormesh_class_filter", "", true, true)
	local NudgeExponent     = CreateClientConVar("acfarmormesh_nudge_exponent", 0, true, true, "", NudgeExponentMin, NudgeExponentMax)
	CreateClientConVar("acfarmormesh_ignore_elevation", 0, true, true, "", 0, 1)
	CreateClientConVar("acfarmormesh_color_entity", 0, true, true, "", 0, 1)

	local function GetClassFilter()
		local Filter = {}
		for Class in ClassFilter:GetString():gmatch("[^,]+") do
			Filter[Class] = true
		end
		return Filter
	end

	local function SetClassFilter(Class, Enabled)
		local Filter = GetClassFilter()
		Filter[Class] = Enabled or nil
		local Parts = {}
		for K in pairs(Filter) do
			Parts[#Parts + 1] = K
		end
		RunConsoleCommand("acfarmormesh_class_filter", table.concat(Parts, ","))
	end

	local ArmorTrace            = include("armormeshmodules/armor_trace.lua")
	local DoRecursiveArmorTrace = include("armormeshmodules/recursive_trace.lua")(ArmorTrace, GetClassFilter)
	local DoArmorScan           = include("armormeshmodules/grid_scan.lua")(ArmorTrace, GetClassFilter, ScanResolutionMin, ScanResolutionMax, ScanSizeMin, ScanSizeMax)
	local BuildArmorComparison  = include("armormeshmodules/armor_comparison.lua")
	local BuildStatsGraph       = include("armormeshmodules/stats_graph.lua")

	function TOOL:LeftClick(_) return true end
	function TOOL:RightClick(_) return true end
	function TOOL:HandleReload(Trace)
		local Owner       = self:GetOwner()
		local Ctrl, Shift = Owner:KeyDown(IN_DUCK), Owner:KeyDown(IN_SPEED)
		-- Runs the trace/scan directly client side to avoid a server round-trip.
		if Ctrl and Shift then return DoArmorScan(self, Trace) end
		if Ctrl then return DoRecursiveArmorTrace(self, Trace) end
		if Shift then return self:GetContraptionReadout(Trace, true) end
		return self:GetContraptionReadout(Trace, false)
	end

	function TOOL:Think()
		-- Prediction never runs this realm in singleplayer, so the server nets the trace/scan over instead.
		if game.SinglePlayer() then return end
		self:CheckForReload()
	end

	-- Singleplayer fallback for the client side trace/scan, driven by the server's HandleReload.
	net.Receive("ACF_ArmorMesh_Reload", function()
		local Shift = net.ReadBool()
		local Tool  = LocalPlayer():GetTool("acfarmormesh")
		if not Tool then return end
		local Trace = LocalPlayer():GetEyeTrace()
		if Shift then return DoArmorScan(Tool, Trace) end
		return DoRecursiveArmorTrace(Tool, Trace)
	end)

	local function CreateArmorMeshMenu(Panel)
		local ArmorTypeList = Classes.GetSubtypesAsList("ACF.ArmorTypes.BaseArmorType")
		local Menu = ACF.InitMenuBase(Panel, "ArmorMeshMenu", "acf_reload_armor_mesh_menu")

		local Tree = Menu:AddPanel("DTree")
		Tree:SetName("ArmorMeshMaterials")

		local CategoryHelp = Menu:AddHelp("")

		local Base = Menu:AddCollapsible("Material Info", true)
		local MatName     = Base:AddTitle()
		local MatDesc     = Base:AddLabel()
		local MatDensity  = Base:AddLabel()
		local MatHealth   = Base:AddLabel()
		local MatKinetic  = Base:AddLabel()
		local MatChemical = Base:AddLabel()
		local MatSpall    = Base:AddLabel()
		local MatCost     = Base:AddLabel()

		local StatsGraphBase = Menu:AddCollapsible("Stats Graph", false)
		BuildStatsGraph(StatsGraphBase, ArmorTypeList)

		local CostBase = Menu:AddCollapsible("Armor Comparison", false)
		BuildArmorComparison(CostBase, ArmorTypeList)

		local MaterialNodes = {}

		local function SelectMaterial(Node, SkipCommand)
			if Tree.Selected == Node then return end

			Tree.Selected = Node

			local Data = Node.ArmorData

			CategoryHelp:SetText(Node.CategoryDescription or "")

			MatName:SetText(Data.Name)
			MatDesc:SetText(Data.Description)
			MatDensity:SetText(string.format("Density: %g g/cm^3", Data.Density))
			MatHealth:SetText(string.format("Health Multiplier: %gx", Data.HealthMul))
			MatKinetic:SetText(string.format("Kinetic Multiplier: %gx", Data.KineticMul))
			MatChemical:SetText(string.format("Chemical Multiplier: %gx", Data.ChemicalMul))
			MatSpall:SetText(string.format("Spall Multiplier: %gx", Data.SpallMul))
			MatCost:SetText(string.format("Cost: %g points/m^3", Data.CostMul))

			if not SkipCommand then RunConsoleCommand("acfarmormesh_material", Data.ID) end
		end

		-- Tally of tree rows, used to size the tree panel to its contents.
		local Rows = 0.5

		local function AddMaterialNode(Parent, Data, CategoryDescription)
			local Node = Parent:AddNode(Data.Name, "icon16/brick.png")
			Node.ArmorData           = Data
			Node.CategoryDescription = CategoryDescription
			MaterialNodes[Data.ID]  = Node
			Rows = Rows + 1
			return Node
		end

		for _, Category in ipairs(Classes.GetSubtypesAsList("ACF.ArmorCategories.BaseArmorCategory")) do
			local CategoryNode = Tree:AddNode(Category.Name, "icon16/bricks.png")
			CategoryNode:SetExpanded(true)
			Rows = Rows + 1

			for _, TypeFQN in ipairs(Category.Types) do
				local Data = Classes.GetTypeByName(TypeFQN)
				if Data then AddMaterialNode(CategoryNode, Data, Category.Description) end
			end
		end

		Tree:SetHeight(Tree:GetLineHeight() * Rows)

		local InitialNode = MaterialNodes[GetConVar("acfarmormesh_material"):GetString()] or MaterialNodes.RHA
		if InitialNode then
			Tree:SetSelectedItem(InitialNode)
			SelectMaterial(InitialNode, true)
		end

		-- Category nodes have no ArmorData; selecting one toggles its expansion instead of double clicking.
		function Tree:OnNodeSelected(Node)
			if not Node.ArmorData then
				Node:SetExpanded(not Node:GetExpanded())
				return
			end

			SelectMaterial(Node)
		end

		-- Keeps the tree and info panel in sync when the material is sampled via right-click.
		cvars.AddChangeCallback("acfarmormesh_material", function(_, _, New)
			local Node = MaterialNodes[New]
			if not Node then return end

			Tree:SetSelectedItem(Node)
			SelectMaterial(Node, true)
		end, "ACF_ArmorMeshMenu")

		Menu:AddCheckBox("Apply material", "acfarmormesh_apply_material")
		Menu:AddCheckBox("Apply thickness", "acfarmormesh_apply_thickness")

		local ThicknessUnitBox = Menu:AddComboBox()
		local ThicknessSlider  = Menu:AddSlider("Thickness", ThicknessMin, ThicknessMax, 0)
		ThicknessSlider:SetConVar("acfarmormesh_thickness")

		local ThicknessUnitConVar = GetConVar("acfarmormesh_thickness_units")
		local ThicknessConVar     = GetConVar("acfarmormesh_thickness")
		local LastUnit            = ThicknessUnitConVar:GetString()
		if not ThicknessUnits[LastUnit] then LastUnit = "mm" end

		local function ApplyThicknessUnit(Unit)
			local Info = ThicknessUnits[Unit]
			ThicknessSlider:SetMinMax(ThicknessMin, ThicknessMax / Info.MmPer)
			ThicknessSlider:SetDecimals(Info.Decimals)
		end

		local UnitOrder, UnitIDs = { "mm", "cm", "in" }, {}
		for _, Unit in ipairs(UnitOrder) do
			UnitIDs[Unit] = ThicknessUnitBox:AddChoice(ThicknessUnits[Unit].Name, Unit)
		end

		ThicknessUnitBox:ChooseOptionID(UnitIDs[LastUnit]) -- OnSelect isn't overridden yet, so this only sets the text
		ApplyThicknessUnit(LastUnit)

		function ThicknessUnitBox:OnSelect(_, _, Unit)
			if Unit == LastUnit then return end

			-- Keep the physical thickness the same when switching units
			local Mm = ThicknessConVar:GetFloat() * ThicknessUnits[LastUnit].MmPer
			LastUnit = Unit

			RunConsoleCommand("acfarmormesh_thickness_units", Unit)
			ApplyThicknessUnit(Unit)
			RunConsoleCommand("acfarmormesh_thickness", math.Round(Mm / ThicknessUnits[Unit].MmPer, ThicknessUnits[Unit].Decimals))
		end

		Menu:AddHelp("Left/right click will set/get the thickness of the primitive entity you are looking at, and the material of the convex under your crosshair, for each of the checked options.")

		local SphereRadiusSlider = Menu:AddSlider("#tool.acfarmormesh.sphere_search_radius", SphereRadiusMin, SphereRadiusMax, 0)
		SphereRadiusSlider:SetConVar("acfarmormesh_sphere_radius")
		Menu:AddHelp("#tool.acfarmormesh.sphere_search_radius_desc")

		Menu:AddCheckBox("Color entity by material", "acfarmormesh_color_entity")
		Menu:AddHelp("When enabled, color codes the entity based on its material.")

		Menu:AddCheckBox("Ignore camera elevation", "acfarmormesh_ignore_elevation")
		Menu:AddHelp("When enabled, the recursive armor trace fires horizontally toward the hit point, as if the camera had no pitch angle.")

		local AppearanceSection = Menu:AddCollapsible("Appearance", false)

		local AlphaSlider = AppearanceSection:AddSlider("Overlay Alpha", AlphaMin, AlphaMax, 0)
		AlphaSlider:SetConVar("acfarmormesh_alpha")
		AppearanceSection:AddHelp("Overlay transparency.")

		local NudgeSlider = AppearanceSection:AddSlider("Overlay Nudge", NudgeExponentMin, NudgeExponentMax, 2)
		NudgeSlider:SetConVar("acfarmormesh_nudge_exponent")
		AppearanceSection:AddHelp("Pushes the overlay outward to prevent z-fighting.")

		local ScanSection = Menu:AddCollapsible("Orthographic Armor Scan", false)

		local ScanResolutionSlider = ScanSection:AddSlider("Scan Resolution", ScanResolutionMin, ScanResolutionMax, 0)
		ScanResolutionSlider:SetConVar("acfarmormesh_scan_resolution")
		ScanSection:AddHelp("Number of cells per side in the orthographic scan grid.")

		local ScanSizeSlider = ScanSection:AddSlider("Scan Area Size (in)", ScanSizeMin, ScanSizeMax, 0)
		ScanSizeSlider:SetConVar("acfarmormesh_scan_size")
		ScanSection:AddHelp("Total side length of the scan area in world inches.")

		local FilterSection = Menu:AddCollapsible("Recursive Armor Class Filter", false)
		FilterSection:AddHelp("When enabled, entities of the selected classes will not stop the recursive armor trace.")

		local function AddFilterCheckBox(Class)
			local Check = FilterSection:AddCheckBox(Class)
			Check:SetValue(GetClassFilter()[Class] or false)
			function Check:OnChange(Val) SetClassFilter(Class, Val) end
		end

		AddFilterCheckBox("acf_gearbox")
		AddFilterCheckBox("acf_engine")
		AddFilterCheckBox("acf_fueltank")
		AddFilterCheckBox("acf_gun")
		AddFilterCheckBox("acf_missile")
		AddFilterCheckBox("acf_rack")
		AddFilterCheckBox("acf_turret")
		AddFilterCheckBox("acf_turret_motor")
	end

	ACF.CreateArmorMeshMenu = CreateArmorMeshMenu
	TOOL.BuildCPanel = CreateArmorMeshMenu

	-- "torchfont" is created by the cutting torch's clientside file; it always loads alongside this tool, and
	-- DrawToolScreen only runs at render time, well after every file has loaded, so the font is guaranteed to exist.
	local ScreenText = Color(224, 224, 255)
	local ScreenBG   = Color(200, 200, 200)
	local ScreenRed  = Color(200, 50, 50)
	local ScreenBlack = Color(0, 0, 0)
	local Center      = TEXT_ALIGN_CENTER

	-- Draws the targeted entity's total health bar on the toolgun screen. Per-convex armor and health stats are
	-- shown on the world tip instead, so only the total health bar is drawn here.
	function TOOL:DrawToolScreen()
		local Weapon    = self.Weapon
		local Health    = math.Round(Weapon:GetNWFloat("EntHealth", 0), 1)
		local MaxHealth = math.Round(Weapon:GetNWFloat("EntMaxHealth", 0), 1)

		cam.Start2D()
			render.Clear(0, 0, 0, 0)

			surface.SetDrawColor(ScreenBlack)
			surface.DrawRect(0, 0, 256, 256)

			draw.SimpleTextOutlined("ACF Stats", "torchfont", 128, 48, ScreenText, Center, Center, 4, ScreenBlack)

			if MaxHealth > 0 then
				draw.SimpleTextOutlined("#acf.menu.health", "torchfont", 128, 120, ScreenText, Center, Center, 4, ScreenBlack)
				draw.RoundedBox(6, 10, 145, 236, 64, ScreenBG)
				draw.RoundedBox(6, 15, 150, math.Clamp(Health / MaxHealth, 0, 1) * 226, 54, ScreenRed)
				draw.SimpleTextOutlined(Health .. " / " .. MaxHealth, "torchfont", 128, 177, ScreenText, Center, Center, 4, ScreenBlack)
			else
				draw.SimpleTextOutlined("#acf.torch.no_target", "torchfont", 128, 140, ScreenText, Center, Center, 4, ScreenBlack)
			end
		cam.End2D()
	end

	-- 0 -> 1.001, 1 -> 1.1, interpolating smoothly in between since x is a float.
	local function GetNudgeFactor(x)
		return 1 + 10 ^ (2 * x - 3)
	end

	local Nudge = GetNudgeFactor(NudgeExponent:GetFloat())
	local White = Color(255, 255, 255, 50)

	-- Recomputes the overlay's nudge factor whenever the exponent slider changes.
	cvars.AddChangeCallback("acfarmormesh_nudge_exponent", function(_, _, New)
		Nudge = GetNudgeFactor(tonumber(New))
	end, "ACF_ArmorMesh_Nudge")

	local EdgeColor = Color(255, 255, 255, 255)

	-- Draws every convex of the mesh as a translucent quad: white normally, colored if highlighted.
	-- The highlighted convex also gets its triangle edges outlined, to make its shape easier to read.
	-- Runs every frame instead of using debugoverlay so the visualization doesn't flicker.
	local function DrawConvexes(Entity, HighlightID)
		local MeshData = Entity.ACF_Volumetric_Mesh
		if not MeshData then return end

		White.a = AlphaConVar:GetInt()

		render.SetColorMaterial()

		for Index, Convex in ipairs(MeshData.Convexes) do
			local IsHighlighted = Index == HighlightID
			local Col

			if IsHighlighted then
				local Base = ACF.GetIndexColor(Index)
				Col = Color(Base.r, Base.g, Base.b, AlphaConVar:GetInt())
			else
				Col = White
			end

			for _, Tri in ipairs(Convex.Tris) do
				local A = Entity:LocalToWorld(Tri[1] * Nudge)
				local B = Entity:LocalToWorld(Tri[2] * Nudge)
				local C = Entity:LocalToWorld(Tri[3] * Nudge)

				render.DrawQuad(A, B, C, C, Col)

				if IsHighlighted then
					render.DrawLine(A, B, EdgeColor, true)
					render.DrawLine(B, C, EdgeColor, true)
					render.DrawLine(C, A, EdgeColor, true)
					render.SetColorMaterial() -- DrawLine binds its own material, which would leave the next quads unfilled
				end
			end
		end
	end

	-- Returns the entity under the crosshair if the armor mesh tool is active and it has a volumetric mesh.
	local function GetMeshTraceTarget()
		local Player = LocalPlayer()
		local Weapon = Player:GetActiveWeapon()
		if not IsValid(Weapon) or Weapon:GetClass() ~= "gmod_tool" then return end

		local Tool = Player:GetTool()
		if not Tool or Tool ~= Player:GetTool("acfarmormesh") then return end

		local Trace  = Player:GetEyeTrace()
		local Entity = Trace.Entity
		if not IsValid(Entity) or not Entity.ACF_Volumetric_Mesh then return end

		return Player, Weapon, Trace, Entity
	end

	-- The targeted prop is hidden while its convexes are being drawn, so it doesn't occlude or z-fight with the overlay.
	-- SetNoDraw only takes effect on the following frame's opaque pass, so the prop is unhidden again as soon as it
	-- stops being the target.
	local HiddenEntity

	hook.Add("PostDrawTranslucentRenderables", "ACF_ArmorMesh_Visualizer", function(bDrawingDepth, bDrawingSkybox, _)
		if bDrawingDepth or bDrawingSkybox then return end

		local _, Weapon, Trace, Entity = GetMeshTraceTarget()

		if IsValid(HiddenEntity) and HiddenEntity ~= Entity then
			HiddenEntity:SetNoDraw(false)
			HiddenEntity = nil
		end

		if not Entity then return end

		Entity:SetNoDraw(true)
		HiddenEntity = Entity

		local Dir         = LocalPlayer():GetAimVector()
		local ConvexHit   = ACF.GetConvexHit(Entity, Trace.HitPos, Dir, true)
		local HighlightID = ConvexHit and ConvexHit.ConvexID

		DrawConvexes(Entity, HighlightID)

		if HighlightID and Weapon:GetNWInt("ConvexID", -1) == HighlightID then
			local Material  = Weapon:GetNWString("ConvexMaterial", "")
			local Health    = Weapon:GetNWFloat("ConvexHealth", 0)
			local MaxHealth = Weapon:GetNWFloat("ConvexMaxHealth", 0)
			local Volume    = Entity.ACF_Volumetric_Mesh.Convexes[HighlightID].Volume

			local ArmorType  = GetArmorType(Material) or GetArmorType("Default")
			local Mass       = Volume * ArmorType.Density * GCmToKgIn -- Volume is in^3, Density is g/cm^3
			local Cost       = Volume * CubicInchToM3 * ArmorType.CostMul -- CostMul is points per m^3
			local NominalHit = ACF.GetConvexHit(Entity, Trace.HitPos, -Trace.HitNormal, true)
			local Nominal    = NominalHit and NominalHit.GeoThick or 0

			local EffKE = ConvexHit.GeoThick * ArmorType.KineticMul
			local EffCE = ConvexHit.GeoThick * ArmorType.ChemicalMul

			local Text = string.format("Mat: %s\nNominal (mm): %.2f\nEff (mm): %.2f (KE) %.2f (CE)\nHP: %.2f / %.2f\nVolume (in^3): %.2f\nMass (kg): %.2f\nCost (points): %.2f", ArmorType.Name, Nominal, EffKE, EffCE, Health, MaxHealth, Volume, Mass, Cost)
			AddWorldTip(Entity, Text, nil, Trace.HitPos)
		end
	end)

	-- Draws the contraption readout's sphere search area, when enabled.
	local GreenSphere = Color(0, 200, 0, 50)
	local GreenFrame  = Color(0, 200, 0, 100)

	hook.Add("PostDrawOpaqueRenderables", "ACF_ArmorMesh_SearchSphere", function(bDrawingDepth, _, bDrawingSkybox)
		if bDrawingDepth or bDrawingSkybox then return end

		local Player = LocalPlayer()
		local Weapon = Player:GetActiveWeapon()
		if not IsValid(Weapon) or Weapon:GetClass() ~= "gmod_tool" then return end

		local Tool = Player:GetTool()
		if not Tool or Tool ~= Player:GetTool("acfarmormesh") then return end
		local Radius = SphereRadius:GetFloat()
		if Radius <= 0 then return end

		local Pos = Player:GetEyeTrace().HitPos

		render.SetColorMaterial()
		render.DrawSphere(Pos, Radius, 20, 20, GreenSphere)
		render.DrawWireframeSphere(Pos, Radius, 20, 20, GreenFrame, true)
	end)
elseif SERVER then
	local Notify = ACF.Utilities.Notify
	local PrimitiveThickness = include("armormeshmodules/primitive_thickness.lua")()

	util.AddNetworkString("ACF_ArmorMesh_Reload")

	-- ProcessConvexes reads Entity.ACF_Volumetric_Materials whenever it (re)computes the mesh, so attaching it
	-- here is enough to survive any future rebuilds (e.g. primitives reinitializing their physics). Convexes
	-- that already exist at restore time still need their materials applied directly.
	duplicator.RegisterEntityModifier("ACF_ArmorMesh", function(_, Entity, Data)
		if not istable(Data) or not istable(Data.Materials) then return end
		if Entity.ACF_PreventArmoring then return end

		Entity.ACF_Volumetric_Materials = Data.Materials

		-- Restored before the mesh is built, so armor never captures the already armored mass as the original
		Entity.ACF_OriginalMass = Data.OriginalMass

		local MeshData = Entity.ACF_Volumetric_Mesh
		if not MeshData then return end

		local Materials = {}
		for ConvexID in ipairs(MeshData.Convexes) do
			local Material = Data.Materials[ConvexID]
			if Material then Materials[ConvexID] = Material end
		end
		ACF.SetConvexMaterials(Entity, Materials)
	end)

	-- Backwards compatibility: entities duplicated with the old armor system's "ACF_Armor" entity modifier
	-- were always uniformly RHA. Set ACF_Volumetric_Material_Override so ProcessConvexes applies RHA to all
	-- convexes regardless of count (hollow cube primitives reinitialize from 1 convex to 6, so per-convex
	-- data set at this point would be incomplete). The override is runtime-only; if the entity is re-duplicated
	-- it goes through the normal pipeline with whatever ACF_Volumetric_Materials is set at that time.
	duplicator.RegisterEntityModifier("ACF_Armor", function(_, Entity, Data)
		if not istable(Data) then return end

		duplicator.ClearEntityModifier(Entity, "ACF_Armor")

		if Entity.ACF_PreventArmoring then return end

		Entity.ACF_Volumetric_Material_Override = "RHA"

		Entity.ACF_Armor_Legacy_Thickness = Data.Thickness

		if not Entity.ACF_Volumetric_Mesh then return end
		local Materials = {}
		for ConvexID in ipairs(Entity.ACF_Volumetric_Mesh.Convexes) do
			Materials[ConvexID] = "RHA"
		end
		ACF.SetConvexMaterials(Entity, Materials)
	end)

	-- Keeps the toolgun's NW vars in sync with the convex under the player's crosshair, for client-side display.
	function TOOL:Think()
		self:CheckForReload()

		local Player = self:GetOwner()
		local Trace  = Player:GetEyeTrace()
		local Entity = Trace.Entity
		local Weapon = self.Weapon

		if IsValid(Entity) then ACF.Check(Entity) end

		local EntHealth, EntMaxHealth = 0, 0
		local ConvexHit
		if IsValid(Entity) and Entity.ACF_Volumetric_Mesh then
			EntHealth, EntMaxHealth = ACF.GetEntityHealth(Entity)

			local Dir = Player:GetAimVector()
			ConvexHit = ACF.GetConvexHit(Entity, Trace.HitPos, Dir, true)
		end

		Weapon:SetNWFloat("EntHealth", EntHealth)
		Weapon:SetNWFloat("EntMaxHealth", EntMaxHealth)

		if not ConvexHit then
			Weapon:SetNWInt("ConvexID", -1)
			return
		end

		local Convex = Entity.ACF_Volumetric_Mesh.Convexes[ConvexHit.ConvexID]

		Weapon:SetNWInt("ConvexID", ConvexHit.ConvexID)
		Weapon:SetNWString("ConvexMaterial", Convex.Material)
		Weapon:SetNWFloat("ConvexHealth", Convex.Health)
		Weapon:SetNWFloat("ConvexMaxHealth", Convex.MaxHealth)
	end

	-- Quiet is set when the material is applied too, so a non primitive target doesn't warn on every click.
	local function ApplyThickness(Tool, Trace, Quiet)
		local Entity    = Trace.Entity
		local Player    = Tool:GetOwner()
		local Thickness = tonumber(Tool:GetClientInfo("thickness")) or 0

		if Entity:GetClass() ~= "primitive_shape" then
			if not Quiet then Notify.WarningToPlayer(Player, "Cannot set thickness", "Thickness can only be set on a primitive entity.") end
			return false
		end

		local Apply = PrimitiveThickness.GetThicknessApply(Entity:GetPrimTYPE())
		if not Apply then
			if not Quiet then Notify.WarningToPlayer(Player, "Cannot set thickness", "This primitive shape does not support a thickness.") end
			return false
		end

		Apply(Entity, Thickness * GetThicknessMmPer(Tool) / 25.4, Trace.HitNormal, Player) -- Inches

		return true
	end

	local function ApplyMaterial(self, Trace)
		local Entity = Trace.Entity

		if not ACF.Check(Entity) then return false end
		if not Entity.ACF_Volumetric_Mesh then return false end

		if Entity.ACF_PreventArmoring then
			ACF.Utilities.Messages.SendChat(self:GetOwner(), "Error", "This entity's armor material cannot be changed.")
			return false
		end

		local Material = self:GetClientInfo("material")

		local Player = self:GetOwner()
		if Player:KeyDown(IN_SPEED) then
			local Materials = {}
			for ConvexID in ipairs(Entity.ACF_Volumetric_Mesh.Convexes) do
				Materials[ConvexID] = Material
			end
			ACF.SetConvexMaterials(Entity, Materials, Player)
		else
			local Dir       = Player:GetAimVector()
			local ConvexHit = ACF.GetConvexHit(Entity, Trace.HitPos, Dir, true)
			if not ConvexHit then return false end

			if ACF.SetConvexMaterial(Entity, ConvexHit.ConvexID, Material, Player) == false then return false end
		end

		if tobool(self:GetClientInfo("color_entity")) then
			local ArmorType = GetArmorType(Material)
			if ArmorType then
				local Base  = ArmorType.Color or color_white
				local Color = Color(Base.r, Base.g, Base.b, Base.a) -- I LOVE AD2

				Entity:SetColor(Color)
				Entity:SetRenderMode(RENDERMODE_NORMAL)
				duplicator.StoreEntityModifier(Entity, "colour", { Color = Color, RenderMode = RENDERMODE_NORMAL })
			end
		end

		return true
	end

	function TOOL:LeftClick(Trace)
		if not IsValid(Trace.Entity) then return false end

		local DoMaterial  = tobool(self:GetClientInfo("apply_material"))
		local DoThickness = tobool(self:GetClientInfo("apply_thickness"))
		local Done        = false

		if DoThickness and ApplyThickness(self, Trace, DoMaterial) then Done = true end
		if DoMaterial and ApplyMaterial(self, Trace) then Done = true end

		return Done
	end

	local function SampleThickness(Tool, Trace)
		local Entity = Trace.Entity
		if Entity:GetClass() ~= "primitive_shape" then return false end

		local Value = PrimitiveThickness.GetThickness(Entity, Trace.HitNormal)
		if not Value then return false end

		local Info = ThicknessUnits[Tool:GetClientInfo("thickness_units")] or ThicknessUnits.mm

		Tool:GetOwner():ConCommand("acfarmormesh_thickness " .. math.Round(Value * 25.4 / Info.MmPer, Info.Decimals + 1))

		return true
	end

	local function SampleMaterial(self, Trace)
		local Entity = Trace.Entity

		if not Entity.ACF_Volumetric_Mesh then return false end

		local Dir       = self:GetOwner():GetAimVector()
		local ConvexHit = ACF.GetConvexHit(Entity, Trace.HitPos, Dir, true)
		if not ConvexHit then return false end

		local Convex = Entity.ACF_Volumetric_Mesh.Convexes[ConvexHit.ConvexID]

		self:GetOwner():ConCommand("acfarmormesh_material " .. Convex.Material)

		return true
	end

	-- Eyedropper: copies the thickness and/or material under the crosshair into the tool's settings.
	function TOOL:RightClick(Trace)
		if not IsValid(Trace.Entity) then return false end

		local Done = false

		if tobool(self:GetClientInfo("apply_thickness")) and SampleThickness(self, Trace) then Done = true end
		if tobool(self:GetClientInfo("apply_material")) and SampleMaterial(self, Trace) then Done = true end

		return Done
	end

	function TOOL:HandleReload(Trace)
		local Owner = self:GetOwner()
		local Ctrl, Shift = Owner:KeyDown(IN_DUCK), Owner:KeyDown(IN_SPEED)
		-- The armor trace and scan are drawn client side, which the client drives itself in multiplayer.
		if Ctrl then
			if game.SinglePlayer() then
				net.Start("ACF_ArmorMesh_Reload")
					net.WriteBool(Shift)
				net.Send(Owner)
			end
			return false
		end
		return self:GetContraptionReadout(Trace, Shift)
	end
end

