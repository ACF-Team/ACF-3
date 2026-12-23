local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "servos_actuators")
Storyboard:WithName("acf.ponder.tankextras.servos_actuators.name")
Storyboard:WithModelIcon("models/holograms/cylinder.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.servos_actuators.desc")
Storyboard:WithIndexOrder(1)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.servos_actuators.chapter.servo_menu"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddInstruction("PlacePanel", {
    Name = "ServoMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 700}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()

Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "ServoMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
-- Builds the servo's real menu, the same one the toolgun opens for it in game.
Chapter:AddInstruction("ACF.InitializeCustomMenu", {Name = "ServoMenuCPanel", BuildCPanel = function(Panel)
    local Menu = ACF.InitMenuBase(Panel)
    local Data = ACF.Classes.GetTypeByName("ACF.Turrets.Servo.Standard")
    ACF.CreateTurretServoMenu(Data, Menu, {Set = function() end})
    return Menu
end}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.01"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "ServoMenuCPanel", SliderName = "#acf.menu.turrets.on_angle", Value = 30}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.02"}))
Chapter:AddInstruction("RemovePanel", {Name = "ServoMenuCPanel", Length = 1}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.servos_actuators.chapter.servos"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1600}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base1", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "HDrive", IdentifyAs = "#acf.ponder.identify.horizontal_drive", Model = "models/acf/core/t_drive_e.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 10), ComeFrom = Vector(0, 0, 50), ParentTo = "Base1", },
        {Name = "Servo", IdentifyAs = "#acf.ponder.identify.servo", Model = "models/holograms/cylinder.mdl", Angles = Angle(0, 0, 90), Position = Vector(0, 40, 10), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.5, 0.5, 0.5), ParentTo = "HDrive", },
        {Name = "Rack", IdentifyAs = "#acf.ponder.identify.missile_rack", Model = "models/missiles/rkx1.mdl", Angles = Angle(0, 0, -90), Position = Vector(40, 0, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Servo", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.03"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.04"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.05"}))

Chapter:AddInstruction("TransformModel", {Target = "Servo", Rotation = Angle(-30, 0, 90), Length = 1}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.06"}))
Chapter:AddInstruction("TransformModel", {Target = "Servo", Rotation = Angle(0, 0, 90), Length = 1}):DelayByLength()

Chapter:AddInstruction("RemoveModel", {Name = "Base1"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "HDrive"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Servo"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Rack"}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.servos_actuators.chapter.actuator_menu"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddInstruction("PlacePanel", {
    Name = "ActuatorMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 700}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()

Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "ActuatorMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
-- Builds the actuator's real menu, the same one the toolgun opens for it in game.
Chapter:AddInstruction("ACF.InitializeCustomMenu", {Name = "ActuatorMenuCPanel", BuildCPanel = function(Panel)
    local Menu = ACF.InitMenuBase(Panel)
    local Data = ACF.Classes.GetTypeByName("ACF.Turrets.Actuator.Hydraulic")
    ACF.CreateTurretActuatorMenu(Data, Menu, {Set = function() end})
    return Menu
end}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.07"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "ActuatorMenuCPanel", SliderName = "#acf.menu.turrets.actuator_bore", Value = 4}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "ActuatorMenuCPanel", SliderName = "#acf.menu.turrets.actuator_stroke", Value = 40}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.08"}))
Chapter:AddInstruction("RemovePanel", {Name = "ActuatorMenuCPanel", Length = 1}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.servos_actuators.chapter.linear_actuators"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1600}):DelayByLength()

-- The body stays fixed; the rod is its own part that telescopes out of it, same as the real entity.
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base2", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "ActuatorBody", IdentifyAs = "#acf.ponder.identify.linear_actuator", Model = "models/holograms/cylinder.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.7, 0.7, 2.5), ParentTo = "Base2", },
        {Name = "ActuatorRod", IdentifyAs = "#acf.ponder.identify.actuator_rod", Model = "models/holograms/cylinder.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 3), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.35, 0.35, 3), ParentTo = "ActuatorBody", },
        {Name = "Rack", IdentifyAs = "#acf.ponder.identify.missile_rack", Model = "models/missiles/rkx1.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 12), ComeFrom = Vector(0, 0, 50), ParentTo = "ActuatorRod", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.09"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.10"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.11"}))

Chapter:AddInstruction("TransformModel", {Target = "ActuatorRod", Position = Vector(0, 0, 25), Length = 1}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.12"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.13"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.servos_actuators.14"}))
Chapter:AddInstruction("TransformModel", {Target = "ActuatorRod", Position = Vector(0, 0, 3), Length = 1}):DelayByLength()
