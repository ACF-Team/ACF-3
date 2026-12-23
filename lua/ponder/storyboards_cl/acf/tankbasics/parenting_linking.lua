local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "parenting_linking")
Storyboard:WithName("acf.ponder.tankbasics.parenting_linking.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/weapons/w_toolgun.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.parenting_linking.desc")
Storyboard:WithIndexOrder(99.5)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -225, Distance = 1600}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.01"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.aio_controller"))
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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.controllers"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.02"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.03"}))
Chapter:AddInstruction("MoveToolgunTo", {Target = "Base", Easing = math.ease.InOutQuad}):DelayByLength()
Chapter:AddInstruction("ClickToolgun", {Target = "Base"}):DelayByLength()
Chapter:AddInstruction("PlaceModel", {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 100, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 0.5}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.parenting"))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.multi_parent.listname")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.04"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.05"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.06"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.parenting_menu"))

function ParentCPanel( panel )
    panel:AddControl( "Slider", {Label = "#acf.ponder.panel.auto_select_radius", Type = "integer", Min = "64", Max = "1024", Command = ""} )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.removeconstraints", Command = "", Help = true} )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.nocollide", Command = "", Help = true } )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.weld", Command = "", Help = true} )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.disablecollisions", Command = "", Help = true} )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.weight", Command = "", Help = true} )
    panel:AddControl( "Checkbox", {Label = "#tool.multi_parent.disableshadow", Command = "", Help = true} )
end

-- Create parenting menu
Chapter:AddInstruction("PlacePanel", {
    Name = "MultiParentMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 450}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()
Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "MultiParentMenuCPanel", Label = "#acf.ponder.panel.parenting_menu"}):DelayByLength()
Chapter:AddInstruction("ACF.InitializeCustomMenu", {Name = "MultiParentMenuCPanel", BuildCPanel = ParentCPanel}):DelayByLength()

Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MultiParentMenuCPanel", SliderName = "#acf.ponder.panel.auto_select_radius", Value = 512}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.removeconstraints", Value = true}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.nocollide", Value = false}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.weld", Value = false}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.disablecollisions", Value = true}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.weight", Value = false}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelCheckBox", {Name = "MultiParentMenuCPanel", CheckBoxName = "#tool.multi_parent.disableshadow", Value = false}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.07"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.08"}))

Chapter:AddDelay(1)

Chapter:AddInstruction("RemovePanel", {Name = "MultiParentMenuCPanel"}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.parenting_usage"))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.09"}))

Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {
    Children = {"AIO"},
    Parent = "Base",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.10"}))

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.parenting_demonstration"))
Chapter:AddInstruction("TransformModel", {
    Target = "Base",
    Position = Vector(0, 0, 100),
    Rotation = Angle(0, 360, 0),
    Length = 2,
}):DelayByLength()

Chapter:AddInstruction("TransformModel", {
    Target = "Base",
    Position = Vector(0, 0, 0),
    Rotation = Angle(0, 0, 0),
    Length = 2,
}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.linking"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.11"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.12"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Base"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.13"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.14"}))

Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.parenting_linking.chapter.aio_settings"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.15"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.ShowAIOMenu", {Target = "AIO"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "Cam1Offset"}):DelayByLength()
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "Cam1Orbit"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.16"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SpeedUnit"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.17"}))
Chapter:AddInstruction("RemovePanel", {Name = "AIOMenu", Length = 0.5}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.parenting_linking.18"}))
Chapter:RecommendStoryboard("acf.tankbasics.drivetrain")
