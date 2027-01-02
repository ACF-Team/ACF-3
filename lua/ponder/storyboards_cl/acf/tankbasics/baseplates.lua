local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "baseplates")
Storyboard:WithName("acf.ponder.tankbasics.baseplates.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/hunter/plates/plate1x2.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.baseplates.desc")
Storyboard:WithIndexOrder(100)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.selecting"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.01",
    Length = 3
})

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

-- ACF menu initialization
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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.baseplates"}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.options"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.02",
    TextLength = 3,
})

Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.baseplates.plate_thickness"}):DelayByLength()

Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.baseplates.plate_length", Value = 240}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.baseplates.plate_width", Value = 96}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.baseplates.plate_thickness", Value = 1.5}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.03",
    TextLength = 3,
})

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.spawning"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.04",
    TextLength = 3,
})

Chapter:AddInstruction("ClickToolgun", {}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {
    Name = "Baseplate1",
    IdentifyAs = "acf_baseplate",
    Model = "models/hunter/plates/plate2x5.mdl",
    Scale = Vector(1, 1.25, 1),
    Position = Vector(0, 0, 0),
    ComeFrom = Vector(0, 0, 0)
}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 1}):DelayByLength()

Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.orientation"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.baseplates.05"}))

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.06",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0, -100, 0),
    ParentTo = "Baseplate1",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.07",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0, 100, 0),
    ParentTo = "Baseplate1",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.08",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(-100, 0, 0),
    ParentTo = "Baseplate1",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.baseplates.09",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(100, 0, 0),
    ParentTo = "Baseplate1",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 0, Height = 2000}):DelayByLength()
Chapter:AddDelay(2)
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 55, Distance = 1300, Height = 600}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.info"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.baseplates.10"}))

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.baseplate_seats"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.baseplates.11"}))

local AltKey = Chapter:AddInstruction("KeyPress", {Name = "AltKey", Key = "Alt", Position = Vector(0.45, 0.85, 0), Hold = 1})
Chapter:AddInstruction("KeyPress", {Name = "EKey", Key = "E", Position = Vector(0.55, 0.85, 0), Hold = 1})
AltKey:DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.baseplate_seats_wiremod"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.baseplates.12"})

-- Spawn in pod controller
Chapter:AddInstruction("PlaceModel", {
    Name = "Pod1",
    IdentifyAs = "#acf.ponder.identify.pod_controller",
    Model = "models/jaanus/wiretool/wiretool_range.mdl",
    Position = Vector(-80, 0, 0),
    ComeFrom = Vector(0, 0, 30)
})
Chapter:AddInstruction("ColorModel", {Target = "Pod1", Color = Color(255, 0, 0)})

-- Link pod to baseplate
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.wire_adv.name")}):DelayByLength()
Chapter:AddDelay(1)
Chapter:AddInstruction("MoveToolgunTo", {Target = "Pod1", Easing = math.ease.InOutQuad}):DelayByLength()
Chapter:AddInstruction("ClickToolgun", {Target = "Pod1"}):DelayByLength()
Chapter:AddInstruction("MoveToolgunTo", {Target = "Baseplate1", Easing = math.ease.InOutQuad}):DelayByLength()
Chapter:AddInstruction("ClickToolgun", {Target = "Baseplate1"}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddInstruction("RemoveModel", {Name = "Pod1"}):DelayByLength()

Chapter:AddDelay(1)
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.baseplates.chapter.baseplate_collisions"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.baseplates.13"})

Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 45, Distance = 3000}):DelayByLength()

-- Animate Collision
Chapter:AddInstruction("PlaceModel", {
    Name = "Baseplate2",
    IdentifyAs = "acf_baseplate",
    Model = "models/hunter/plates/plate2x5.mdl",
    Position = Vector(0, 300, 0),
    ComeFrom = Vector(0, 0, 32)
}):DelayByLength()

Chapter:AddInstruction("TransformModel", {
    Target = "Baseplate2",
    Position = Vector(0, 190, 0),
    Rotation = Angle(0, 0, 0),
    Length = 0.5,
}):DelayByLength()

Chapter:AddInstruction("TransformModel", {
    Target = "Baseplate2",
    Position = Vector(0, 286, 0),
    Rotation = Angle(0, 0, 0),
    Length = 0.75,
})

Chapter:AddInstruction("TransformModel", {
    Target = "Baseplate1",
    Position = Vector(0, -96, 0),
    Rotation = Angle(0, 0, 0),
    Length = 0.75,
}):DelayByLength()

Chapter:RecommendStoryboard("acf.tankbasics.parenting_linking")

