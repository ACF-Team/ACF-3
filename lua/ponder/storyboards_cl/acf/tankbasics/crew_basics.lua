local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "crew_basics")
Storyboard:WithName("acf.ponder.tankbasics.crew_basics.name")
Storyboard:WithModelIcon("models/chairs_playerstart/sitpose.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.crew_basics.desc")
Storyboard:WithIndexOrder(94)
local Tank = ACF.PonderModelCaches.TankSkeleton

local TorsoOffsets = {
    Standing = Vector(0, -8, 56-6),
    Sitting = Vector(0, -22, 38-6),
}

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.disclaimer"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.crew_basics.01"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.crew_menu"))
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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.crew"}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.spawning"))

-- Place crews
Chapter:AddInstruction("PlaceModel", {
    Name = "Crew1",
    IdentifyAs = "#acf.ponder.identify.acf_crew_sitting",
    Model = "models/chairs_playerstart/sitpose.mdl",
    Position = Vector(0, -20, 0),
    ComeFrom = Vector(0, 0, 32)
}):DelayByLength()
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddInstruction("PlaceModel", {
    Name = "Crew2",
    IdentifyAs = "#acf.ponder.identify.acf_crew_standing",
    Model = "models/chairs_playerstart/standingpose.mdl",
    Angles = Angle(0, -90, 0),
    Position = Vector(-20, 0, 0),
    ComeFrom = Vector(0, 0, 32),
}):DelayByLength()
Chapter:AddInstruction("MaterialModel", {Target = "Crew2", Material = "sprops/trans/lights/light_plastic"})

-- Spawn instructions
Chapter:AddDelay(1)

Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankbasics.crew_basics.02",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.5, 0)
})
Chapter:AddDelay(4)
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel"}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.models"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.03",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = TorsoOffsets.Sitting,
    ParentTo = "Crew1",
    TextLength = 3,
    UseEntity = true,
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.04",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = TorsoOffsets.Standing,
    ParentTo = "Crew2",
    TextLength = 3,
    UseEntity = true,
}))

-- Remove standing and move sitting into the center
Chapter:AddInstruction("RemoveModel", {Name = "Crew2"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Crew1"}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.tank_example"))
Chapter:AddDelay(1)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 2,  Angle = -45, Distance = 2000}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {Length = 2, Models = Tank}))

Chapter:AddInstruction("TransformModel", {Target = "Base", Rotation = Angle(0, 360, 0), Length = 2}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretH", Rotation = Angle(0, 360, 0), Length = 2}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "TurretH2", Rotation = Angle(0, 360, 0), Length = 2}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.05",
    Position = Vector(0.5, 0.15, 0)
}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.crew_types"))
Chapter:AddDelay(1)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 2,  Angle = -30, Distance = 2000}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.06",
    Position = Vector(0.5, 0.15, 0),
    Horizontal = TEXT_ALIGN_CENTER,
}))


Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.07",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = TorsoOffsets.Sitting,
    ParentTo = "Driver",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.08",
    Position = TorsoOffsets.Sitting,
    ParentTo = "Gunner",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.09",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = TorsoOffsets.Standing,
    ParentTo = "Loader",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.10",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = TorsoOffsets.Sitting,
    ParentTo = "Commander",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.11",
    Position = TorsoOffsets.Standing,
    ParentTo = "Loader2",
    TextLength = 3,
    UseEntity = true,
})

Chapter:AddDelay(3)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 2,  Angle = -45, Distance = 2000}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.drivers"))
Chapter:AddDelay(1)

local _, Name = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.12",
    Position = Vector(0.5, 0.15, 0),
    KeepText = true,
})

Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Driver", "Base"}}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Driver", "Base"}}))
Chapter:AddInstruction("HideText", {Name = Name}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.gunners"))
Chapter:AddDelay(1)

local _, Name = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.13",
    Position = Vector(0.5, 0.15, 0),
    KeepText = true,
})

Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Gunner", "TurretH"}}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Gunner"}, Target = "TurretH", Length = 2, Easing = math.ease.InOutQuad}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("HideText", {Name = Name}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.loaders"))
Chapter:AddDelay(1)

local _, Name = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.14",
    Position = Vector(0.5, 0.15, 0),
    KeepText = true,
})

Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Loader", "Loader2", "Gun"}}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Loader", "Loader2"}, Target = "Gun", Length = 4, Easing = math.ease.InOutQuad}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("HideText", {Name = Name}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.crew_basics.chapter.commanders"))
Chapter:AddDelay(1)

local _, Name = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.15",
    Position = Vector(0.5, 0.15, 0),
    KeepText = true,
})

Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Commander"}}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Gunner", "Loader", "Driver", "Loader2"}}))
Chapter:AddInstruction("HideText", {Name = Name}):DelayByLength()

Chapter:AddDelay(1)

local _, Name = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.crew_basics.16",
    Position = Vector(0.5, 0.15, 0),
    KeepText = true,
})

Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"Commander"}}))
Chapter:AddDelay(Chapter:AddInstruction("FlashModel", {Reps = 2, Models = {"TurretH2", "Gun2"}}))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")})
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Gun2", "TurretH2"}, Target = "Commander", Length = 4, Easing = math.ease.InOutQuad}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("HideText", {Name = Name}):DelayByLength()
Chapter:AddInstruction("RemoveModels", {Models = Tank})