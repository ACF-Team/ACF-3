local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "autoloaders")
Storyboard:WithName("acf.ponder.tankextras.autoloaders.name")
Storyboard:WithModelIcon("models/acf/autoloader_tractorbeam.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.autoloaders.desc")
Storyboard:WithIndexOrder(99.5)

-- Turret ring sits at world height 36, so the breech of the gun below is at world (0, -4, 54)
local BreechPos = Vector(0, -4, 54)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -135, Distance = 1600}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "TurretH", IdentifyAs = "#acf.ponder.identify.turret_ring", Model = "models/acf/core/t_ring.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 36), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "TurretV", IdentifyAs = "#acf.ponder.identify.turret_trun", Model = "models/acf/core/t_trun.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 48, 18), ComeFrom = Vector(0, 0, 50), ParentTo = "TurretH", },
        {Name = "Gun", IdentifyAs = "#acf.ponder.identify.125mm_cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(125 / 100, 125 / 100, 125 / 100), ParentTo = "TurretV", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.01"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.ammo"))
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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.guns"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Cannon"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.caliber", Value = 125}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.02"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.components.container_settings"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Carousel"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.03"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.ammo.ammo_info"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Armor Piercing"}):DelayByLength()
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.ammo.total_length"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.ammo.total_length", Value = 90}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.ammo.case_scale", Value = 0}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.04"}))
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MainMenuCPanel", CheckBoxName = "#acf.menu.ammo.two_piece", Value = true}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Carousel", IdentifyAs = "#acf.ponder.identify.ammo_carousel_125mmc_ap", Model = "models/acf/core/s_ammo_cyl.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, -27), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 6, 1), ParentTo = "TurretH", },
    }
}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.05"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.mixing_rounds"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.06"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.ammo.ammo_info"}):DelayByLength()
Chapter:AddInstruction("ACF.AddMenuRound", {Name = "MainMenuCPanel"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "High Explosive"}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.07"})
Chapter:AddInstruction("ACF.DragRoundDivider", {Name = "MainMenuCPanel", Count = 40}):DelayByLength()
Chapter:AddDelay(1.5)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.08"}))
Chapter:AddInstruction("MoveToolgunTo", {Target = "Carousel", Easing = math.ease.InOutQuad}):DelayByLength()
local Shift = Chapter:AddInstruction("KeyPress", {Name = "ShiftKey", Key = "Shift", Position = Vector(0.5, 0.8, 0), Hold = 0.8})
Chapter:AddDelay(Shift.PressedAt)
Chapter:AddInstruction("ClickToolgun", {Target = "Carousel"}):DelayByLength()
Chapter:AddDelay(0.8)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.fitting_the_autoloader"))
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.components.autoloaders"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.09"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.components.max_caliber"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.components.max_caliber", Value = 125}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.components.length_cm", Value = 45}):DelayByLength()

Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -90, Distance = 1200}):DelayByLength()
Chapter:AddInstruction("DebugLine", {Name = "BreechLine", Start = BreechPos, End = BreechPos - Vector(0, 64, 0), Color = Color(100, 255, 100, 255), IgnoreZ = true}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Autoloader", IdentifyAs = "#acf.ponder.identify.autoloader", Model = "models/acf/autoloader_tractorbeam.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -28, 18), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.41, 0.68, 0.68), ParentTo = "TurretH", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.10"}))
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "BreechLine"})
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 0.5}):DelayByLength()
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -135, Distance = 1600}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.parenting_and_linking"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.11"}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.multi_parent.listname")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"Autoloader", "Carousel"}, Parent = "TurretH", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.12"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Carousel"}, Target = "Gun", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Autoloader"}, Target = "Gun", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Autoloader"}, Target = "Carousel", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.reloading"))
Chapter:AddInstruction("PlaceModel", {
    Name = "Blocker",
    IdentifyAs = "#acf.ponder.identify.armor_plate",
    Model = "models/hunter/plates/plate025x025.mdl",
    Angles = Angle(90, 90, 0),
    Position = Vector(0, -12, 18),
    Scale = Vector(1.5, 1.5, 1),
    ComeFrom = Vector(0, 0, 50),
    ParentTo = "TurretH",
}):DelayByLength()
Chapter:AddInstruction("MaterialModel", {Target = "Blocker", Material = "models/debug/debugwhite"})
Chapter:AddInstruction("ColorModel", {Target = "Blocker", Color = Color(255, 0, 0, 200)})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.13"}))
Chapter:AddInstruction("RemoveModel", {Name = "Blocker"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.14"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.elevation"))
Chapter:AddInstruction("ShowText", {Name = "State", Text = "#acf.storyboards.tankextras.autoloaders.15", ParentTo = "Autoloader"})
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Rotation = Angle(-20, 90, 0), Length = 2}):DelayByLength()
Chapter:AddInstruction("ChangeText", {Name = "State", Text = "#acf.storyboards.tankextras.autoloaders.16"})
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.17"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.autoloaders.chapter.aio_controller"))
Chapter:AddInstruction("PlaceModel", {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 100, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.18"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Gun", "TurretH", "TurretV"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 3}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.ShowAIOMenu", {Target = "AIO"}))
Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.autoloaders.19"})
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "ReloadAngle", Value = 0.01}):DelayByLength()
Chapter:AddDelay(1.5)
Chapter:AddInstruction("TransformModel", {Target = "TurretV", Rotation = Angle(0, 90, 0), Length = 2}):DelayByLength()
Chapter:AddInstruction("ChangeText", {Name = "State", Text = "#acf.storyboards.tankextras.autoloaders.15"})
Chapter:AddDelay(4)
Chapter:AddInstruction("RemovePanel", {Name = "AIOMenu", Length = 0.5}):DelayByLength()
Chapter:AddInstruction("HideText", {Name = "State"})
