local Storyboard = Ponder.API.NewStoryboard("acf", "carbasics", "car_drivetrain")
Storyboard:WithName("acf.ponder.carbasics.car_drivetrain.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/engines/linear_s.mdl")
Storyboard:WithDescription("acf.ponder.carbasics.car_drivetrain.desc")
Storyboard:WithIndexOrder(100)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.disclaimer"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.01"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.02"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1400}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x4.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50)},
        {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 30, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "Engine", IdentifyAs = "#acf.ponder.identify.engine", Model = "models/engines/v8s.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, -36, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FuelTank", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(30, 20, 12), ComeFrom = Vector(0, 0, 50), Scale = Vector(3, 1.5, 1.5), Material = "models/props_canal/metalcrate001d", ParentTo = "Base"},
    }
}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.03"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.main_gearbox"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.gearboxes"}):DelayByLength()
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.gearboxes.gearbox_info"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Automatic"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Inline"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.04"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.05"}))
Chapter:AddInstruction("PlaceModel", {Name = "MainGearbox", IdentifyAs = "#acf.ponder.identify.main_gearbox", Model = "models/engines/linear_s.mdl", Position = Vector(96, 0, 0), Angles = Angle(0, 0, 0)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.06"}))
Chapter:AddInstruction("TransformModel", {Target = "MainGearbox", Position = Vector(0, 0, 3), Rotation = Angle(0, 0, 0), Length = 1}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.transfer_cases"))
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Transfer Case"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Transaxial"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.07"}))
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.gearboxes.final_drive"}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = string.format(language.GetPhrase("#acf.menu.gearboxes.gear_number"), 1), Value = 1}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = string.format(language.GetPhrase("#acf.menu.gearboxes.gear_number"), 2), Value = -1}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.08"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.09"}))
Chapter:AddInstruction("PlaceModel", {Name = "FrontTransfer", IdentifyAs = "#acf.ponder.identify.transfer_case_front", Model = "models/engines/transaxial_s.mdl", Position = Vector(96, 0, 0), Angles = Angle(0, 0, 0)}):DelayByLength()
Chapter:AddInstruction("PlaceModel", {Name = "RearTransfer", IdentifyAs = "#acf.ponder.identify.transfer_case_rear", Model = "models/engines/transaxial_s.mdl", Position = Vector(96, 40, 0), Angles = Angle(0, 0, 0)}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "FrontTransfer", Position = Vector(0, 72, 3), Rotation = Angle(0, -90, 0), Length = 1}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "RearTransfer", Position = Vector(0, -72, 3), Rotation = Angle(0, 90, 0), Length = 1}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 0.5}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.wheels"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.10"}))
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 2,
    Models = {
        {Name = "FLWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, 72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FRWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, 72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "RLWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, -72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "RRWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, -72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
    }
}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.parenting"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.multi_parent.listname")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.11"}))
Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"MainGearbox", "FrontTransfer", "RearTransfer"}, Parent = "Base", Easing = math.ease.InOutQuad, Length = 3}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.linking"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.12"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"FuelTank"}, Target = "Engine", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Engine"}, Target = "MainGearbox", Easing = math.ease.InOutQuad, Length = 2}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.13"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"MainGearbox"}, Target = "FrontTransfer", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"MainGearbox"}, Target = "RearTransfer", Easing = math.ease.InOutQuad, Length = 2}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.14"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"FLWheel", "FRWheel"}, Target = "FrontTransfer", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"RLWheel", "RRWheel"}, Target = "RearTransfer", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.15"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_drivetrain.chapter.aio_controller"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.16"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"MainGearbox"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_drivetrain.17"}))
Chapter:RecommendStoryboard("acf.carbasics.car_steering")
