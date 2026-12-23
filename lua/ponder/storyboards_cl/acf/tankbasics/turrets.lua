local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "turrets")
Storyboard:WithName("acf.ponder.tankbasics.turrets.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/acf/core/t_trun.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.turrets.desc")
Storyboard:WithIndexOrder(96)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -225, Distance = 2000}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "Engine", IdentifyAs = "#acf.ponder.identify.engine", Model = "models/engines/v12l.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -84, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Gearbox", IdentifyAs = "#acf.ponder.identify.gearbox", Model = "models/engines/transaxial_s.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -144, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", Scale = Vector(2, 2, 2)},
        {Name = "FuelTank1", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(36, -84, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "FuelTank2", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(-36, -84, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 100, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
    }
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.turret_menu"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddInstruction("PlacePanel", {
    Name = "MainMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 700}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()

Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "MainMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
Chapter:AddInstruction("ACF.InitializeMainMenu", {Name = "MainMenuCPanel"}):DelayByLength()
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.turrets.rings"}):DelayByLength()
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.turrets.components"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Horizontal Turret"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.01"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.turrets.ring_diameter", Value = 96}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.horizontal_turret_spawn"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.02"}))
Chapter:AddInstruction("PlaceModel", {Name = "TurretH", IdentifyAs = "#acf.ponder.identify.turret_ring", Model = "models/acf/core/t_ring.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 36), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.vertical_turret_spawn"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.03"}))
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Vertical Turret"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.turrets.ring_diameter", Value = 18}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.04"}))
Chapter:AddInstruction("PlaceModel", {Name = "TurretV", IdentifyAs = "#acf.ponder.identify.turret_trun", Model = "models/acf/core/t_trun.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 48, 18), ComeFrom = Vector(0, 0, 50), ParentTo = "TurretH"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.alignment"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -180, Distance = 2000}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.05"}))
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(12, 48, 18), Rotation = Angle(0, 90, 0), Length = 1}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(-12, 48, 18), Rotation = Angle(0, 90, 0), Length = 1}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(0, 48, 18), Rotation = Angle(0, 90, 0), Length = 1}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.06"}))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 90, Height = 0}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 0, Height = 0}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -225, Distance = 2000}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.arc_limits"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.07"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.turrets.arc_settings"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.08"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.turrets.min_degrees", Value = -10}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.turrets.max_degrees", Value = 45}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.09"}))
Chapter:AddInstruction("MoveToolgunTo", {Target = "TurretV", Easing = math.ease.InOutQuad}):DelayByLength()
Chapter:AddInstruction("ClickToolgun", {Target = "TurretV"}):DelayByLength()
Chapter:AddInstruction("MoveToolgunTo", {Easing = math.ease.InOutQuad}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 1}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.arc_limit_demonstration"))
Chapter:AddInstruction("PlaceModel", {Name = "Gun", IdentifyAs = "#acf.ponder.identify.125mm_cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(125 / 100, 125 / 100, 125 / 100), ParentTo = "TurretV", }):DelayByLength()
Chapter:AddInstruction("AddHalo", {Target = "Gun", Color = Color(255, 210, 90), Length = 0.3}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.10"}))
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(0, 48, 18), Rotation = Angle(-45, 90, 0), Length = 1}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(0, 48, 18), Rotation = Angle(10, 90, 0), Length = 1}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Position = Vector(0, 48, 18), Rotation = Angle(0, 90, 0), Length = 1}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.11"}))
Chapter:AddInstruction("RemoveHalo", {Target = "Gun", Length = 0.3}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Gun"}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.parenting_turrets"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.12"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.multi_parent.listname")}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"TurretV"}, Parent = "TurretH", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"TurretH"}, Parent = "Base", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.turrets.chapter.aio_controller"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.13"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"TurretH", "TurretV"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.ShowAIOMenu", {Target = "AIO"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "DisableTurretLock"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.turrets.14"}))
Chapter:AddInstruction("RemovePanel", {Name = "AIOMenu", Length = 0.5}):DelayByLength()
Chapter:RecommendStoryboard("acf.tankbasics.weapons")