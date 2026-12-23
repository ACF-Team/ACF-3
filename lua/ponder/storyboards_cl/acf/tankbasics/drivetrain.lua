local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "drivetrain")
Storyboard:WithName("acf.ponder.tankbasics.drivetrain.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/engines/v12m.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.drivetrain.desc")
Storyboard:WithIndexOrder(99)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -45, Distance = 2000}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {
    Name = "Baseplate1",
    IdentifyAs = "acf_baseplate",
    Model = "models/hunter/plates/plate2x5.mdl",
    Position = Vector(0, 0, 0),
    Angles = Angle(0, 0, 0),
    Scale = Vector(1, 1.25, 1),
    ComeFrom = Vector(0, 0, 50)
}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 100, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Baseplate1"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.01"}))

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.engines_intro"))
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.02"})

Chapter:AddInstruction("PlacePanel", {
    Name = "MainMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 600}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()

Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "MainMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
Chapter:AddInstruction("ACF.InitializeMainMenu", {Name = "MainMenuCPanel"}):DelayByLength()
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.engines"}):DelayByLength()
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.engines.engine_info"}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "V Engine"}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "V12"}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Generic Diesel Engine"}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.engines.displacement", Value = 21}):DelayByLength()
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.03"}))

Chapter:AddInstruction("PlaceModel", {
    Name = "Engine1",
    Model = "models/engines/v12m.mdl", -- The V12 layout's model
    Position = Vector(96, 0, 0),
    Angles = Angle(0, 0, 0),
}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.04"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.engines_placement"))
Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.drivetrain.05",
    Horizontal = TEXT_ALIGN_CENTER,
    Position = Vector(-35, 0, 9),
    ParentTo = "Engine1",
    UseEntity = true,
    TextLength = 3,
})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.06"}))

Chapter:AddInstruction("TransformModel", {
    Target = "Engine1",
    Position = Vector(0, -84, 3),
    Rotation = Angle(0, 90, 0),
    Length = 1,
}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 0.5,  Angle = -135, Distance = 2000}):DelayByLength()
Chapter:AddInstruction("MoveCameraLookAt", {Length = 0.5,  Angle = -225, Distance = 2000}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.fuel_intro"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.07"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.08"}))

Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.fuel.tank_info"}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.fuel.tank_length", Value = 72}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.fuel.tank_width", Value = 24}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.fuel.tank_height", Value = 24}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.09"}))

Chapter:AddInstruction("PlaceModel", {
    Name = "FuelTank1",
    Model = "models/acf/core/s_fuel.mdl",
    Position = Vector(96, 0, 0),
    Scale = Vector(6, 2, 2),
    Angles = Angle(0, 0, 0),
}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {
    Name = "FuelTank2",
    Model = "models/acf/core/s_fuel.mdl",
    Position = Vector(96, 48, 0),
    Scale = Vector(6, 2, 2),
    Angles = Angle(0, 0, 0),
}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.10"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.fuel_placement"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.11"}))

Chapter:AddInstruction("TransformModel", {
    Target = "FuelTank1",
    Position = Vector(36, -84, 15),
    Rotation = Angle(0, 90, 0),
    Length = 1,
}):DelayByLength()

Chapter:AddInstruction("TransformModel", {
    Target = "FuelTank2",
    Position = Vector(-36, -84, 15),
    Rotation = Angle(0, 90, 0),
    Length = 1,
}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.gearbox_intro"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.12"}))

Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.gearboxes"}):DelayByLength()

Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.gearboxes.gearbox_info"}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.drivetrain.13",
    Horizontal = TEXT_ALIGN_CENTER,
    Position = Vector(0.5, 0.15, 0),
})

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.14"}))
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MainMenuCPanel", CheckBoxName = "#acf.menu.gearboxes.inverted", Value = false}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "CVT"}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Transaxial"}):DelayByLength()
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.gearboxes.scale"}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.drivetrain.15",
    Horizontal = TEXT_ALIGN_CENTER,
    Position = Vector(0.5, 0.15, 0),
}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.gearboxes.scale", Value = 2}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.16"}))
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MainMenuCPanel", CheckBoxName = "#acf.menu.gearboxes.dual_clutch", Value = true}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.17"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.18"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.gearboxes.reverse_gear", Value = -0.5}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.19"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.gearboxes.final_drive", Value = 1}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.20"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.gearboxes.min_target_rpm", Value = 1250}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.gearboxes.max_target_rpm", Value = 1880}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.21"}))

Chapter:AddInstruction("PlaceModel", {
    Name = "Gearbox1",
    Model = "models/engines/transaxial_s.mdl",
    Position = Vector(96, 0, 0),
    Angles = Angle(0, 0, 0),
    Scale = Vector(2, 2, 2),
}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.gearbox_placement"))
Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.drivetrain.22",
    Horizontal = TEXT_ALIGN_CENTER,
    Position = Vector(12, 0, 9),
    ParentTo = "Gearbox1",
    UseEntity = true,
    TextLength = 3,
})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.23"}))

Chapter:AddInstruction("TransformModel", {
    Target = "Gearbox1",
    Position = Vector(0, -144, 3),
    Rotation = Angle(0, 90, 0),
    Length = 1,
}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 1}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.parenting"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.multi_parent.listname")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.24"}))
Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"Engine1", "FuelTank1", "FuelTank2", "Gearbox1"}, Parent = "Baseplate1", Easing = math.ease.InOutQuad, Length = 4}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.drivetrain.chapter.linking"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.25"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Engine1"}, Target = "Gearbox1", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.26"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.27"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"FuelTank1", "FuelTank2"}, Target = "Engine1", Easing = math.ease.InOutQuad, Length = 3}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.28"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.29"}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.drivetrain.30"}))
Chapter:RecommendStoryboard("acf.tankbasics.suspension")