local Storyboard = Ponder.API.NewStoryboard("acf", "carbasics", "car_steering")
Storyboard:WithName("acf.ponder.carbasics.car_steering.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/xeon133/offroad/off-road-40.mdl")
Storyboard:WithDescription("acf.ponder.carbasics.car_steering.desc")
Storyboard:WithIndexOrder(99)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_steering.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1400}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x4.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50)},
        {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 30, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "Engine", IdentifyAs = "#acf.ponder.identify.engine", Model = "models/engines/v8s.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, -36, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FuelTank", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(30, 20, 12), ComeFrom = Vector(0, 0, 50), Scale = Vector(3, 1.5, 1.5), Material = "models/props_canal/metalcrate001d", ParentTo = "Base"},
        {Name = "MainGearbox", IdentifyAs = "#acf.ponder.identify.main_gearbox", Model = "models/engines/linear_s.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FrontTransfer", IdentifyAs = "#acf.ponder.identify.transfer_case_front", Model = "models/engines/transaxial_s.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 72, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "RearTransfer", IdentifyAs = "#acf.ponder.identify.transfer_case_rear", Model = "models/engines/transaxial_s.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -72, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FLWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, 72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "FRWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, 72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "RLWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, -72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
        {Name = "RRWheel", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, -72, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"},
    }
}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.01"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_steering.chapter.steer_plates"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.02"}))
Chapter:AddInstruction("PlaceModel", {Name = "SteerPlate", IdentifyAs = "#acf.ponder.identify.steer_plate", Model = "models/hunter/plates/plate05x05.mdl", Position = Vector(-120, -130, 0), ComeFrom = Vector(0, 0, 50)}):DelayByLength()
Chapter:AddInstruction("ColorModel", {Target = "SteerPlate", Color = Color(100, 220, 255)})
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.03"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_steering.chapter.suspension_tool"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("ACF Suspension Tool")}):DelayByLength()
Chapter:AddInstruction("PlacePanel", {
    Name = "SuspensionMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 700}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()
Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "SuspensionMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
Chapter:AddInstruction("ACF.InitializeCustomACFMenu", {Name = "SuspensionMenuCPanel", CreateMenu = ACF.CreateSuspensionToolMenuHeadless}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "SuspensionMenuCPanel", Choice = "#acf.menu.suspension.spring_type_rigid_none"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.04"}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Base"}}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"RLWheel", "RRWheel"}}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.05"}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"SteerPlate"}}))
Chapter:AddInstruction("ColorModel", {Target = "SteerPlate", Color = Color(100, 220, 255)})
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"FLWheel", "FRWheel"}}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.06"}))
Chapter:AddInstruction("RemovePanel", {Name = "SuspensionMenuCPanel", Length = 0.5}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_steering.chapter.linking"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.07"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"SteerPlate"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.carbasics.car_steering.chapter.steering_settings"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.08"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.ShowAIOMenu", {Target = "AIO"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SteerPercent1", Value = 1}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.09"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SteerRate", Value = 2}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.10"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SteerLow", Value = 30}):DelayByLength()
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SteerTop", Value = 10}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.11"}))
Chapter:AddInstruction("RemovePanel", {Name = "AIOMenu", Length = 0.5}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.carbasics.car_steering.12"}))
