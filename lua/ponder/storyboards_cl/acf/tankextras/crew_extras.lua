local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "crew_extras")
Storyboard:WithName("acf.ponder.tankextras.crew_extras.name")
Storyboard:WithModelIcon("models/chairs_playerstart/sitpose.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.crew_extras.desc")
Storyboard:WithIndexOrder(99)

local Tank = ACF.PonderModelCaches.TankSkeleton

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.efficiencies"))
Chapter:AddDelay(1)

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.01",
    Position = Vector(0.5, 0.15, 0),
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.02",
    Position = Vector(0.5, 0.15, 0),
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.03",
    Position = Vector(0.5, 0.15, 0),
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.model_efficiency"))
Chapter:AddDelay(1)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 45, Distance = 2000}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.04",
    Position = Vector(0.5, 0.15, 0),
})

Chapter:AddInstruction("PlaceModel", {
    Name = "Crew1",
    IdentifyAs = "#acf.ponder.identify.acf_crew_sitting",
    Model = "models/chairs_playerstart/sitpose.mdl",
    Position = Vector(0, -20, 0),
    ComeFrom = Vector(0, 0, 32)
})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "sprops/trans/lights/light_plastic"}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {
    Name = "Crew2",
    IdentifyAs = "#acf.ponder.identify.acf_crew_standing",
    Model = "models/chairs_playerstart/standingpose.mdl",
    Angles = Angle(0, -90, 0),
    Position = Vector(-20, 0, 0),
    ComeFrom = Vector(0, 0, 32),
})
Chapter:AddInstruction("MaterialModel", {Target = "Crew2", Material = "sprops/trans/lights/light_plastic"}):DelayByLength()

local _, Name1 = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.05",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0.7, 0.15, 0),
    ParentTo = "Crew1",
    TextLength = 2,
    UseEntity = true,
})

local _, Name2 = Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.06",
    Horizontal = TEXT_ALIGN_LEFT,
    Position = Vector(0.7, 0.15, 0),
    ParentTo = "Crew2",
    TextLength = 2,
    UseEntity = true,
})

Chapter:AddDelay(3)

Chapter:AddInstruction("HideText", {Name = Name1}):DelayByLength()
Chapter:AddInstruction("HideText", {Name = Name2}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Crew2"}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Position = Vector(0, 0, 0), Length = 1}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.lean_efficiency"))
Chapter:AddDelay(1)

Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -90, Distance = 1500}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Position = Vector(0, 0, 24), Length = 1}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankextras.crew_extras.07",
    TextLength = 3,
    Position = Vector(0.5, 0.15, 0),
})

Chapter:AddDelay(1)

Chapter:AddInstruction("StateText", {
    ParentTo = "Crew1",
    Position = Vector(0.7, 0.15, 0),
    Length = 6,
    TextFunction = function(progress)
        return "Lean Eff: " .. math.floor((1 - progress) * 100) .. "%"
    end
})

Chapter:AddInstruction("TransformModel", {Target = "Crew1", Rotation = Angle(0, 0, 45), Length = 6}):DelayByLength()

Chapter:AddDelay(1)

Chapter:AddInstruction("TransformModel", {Target = "Crew1", Rotation = Angle(0, 0, 0), Length = 0.5}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Position = Vector(0, 0, 0), Length = 0.5}):DelayByLength()
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = 45, Distance = 2000}):DelayByLength()

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.health_efficiency"))
Chapter:AddDelay(1)

Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.08",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.09",
    ParentTo = "Crew1"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("PlaceModel", {
    Name = "Gun",
    IdentifyAs = "",
    Model = "models/tankgun_new/tankgun_100mm.mdl",
    Angles = Angle(0, -90, 0),
    Position = Vector(0, 192, 36),
    ComeFrom = Vector(0, 0, 32),
})
Chapter:AddDelay(2)
Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun", Sequence = "shoot"})
Chapter:AddInstruction("Delay", {Length = 0.5})
Chapter:AddInstruction("PlaySound", {Sound = "npc/zombie/zombie_voice_idle6.wav"})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "models/flesh"})
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.10",
})
Chapter:AddDelay(2)
Chapter:AddInstruction("RemoveModel", {Name = "Gun"})
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("HideText", {Name = "Explain2"})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddDelay(2)

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.acceleration_efficiency"))
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.11",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddInstruction("ShowText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.12",
    ParentTo = "Crew1"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Rotation = Angle(0, 360 * 10, 0), Length = 2})
Chapter:AddDelay(1)
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.13",
})
Chapter:AddDelay(1)
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Rotation = Angle(0, 360 * 20, 0), Length = 2})
Chapter:AddDelay(1)
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.14",
})
Chapter:AddDelay(1)
Chapter:AddInstruction("TransformModel", {Target = "Crew1", Rotation = Angle(0, 360 * 100, 0), Length = 2})
Chapter:AddDelay(1)
Chapter:AddInstruction("PlaySound", {Sound = "npc/zombie/zombie_voice_idle6.wav"})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "models/flesh"})
Chapter:AddDelay(2)
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("HideText", {Name = "Explain2"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.space_efficiency"))
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.15",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddInstruction("PlaceModel", {
    Name = "Box",
    IdentifyAs = "",
    Model = "models/hunter/blocks/cube025x025x025.mdl",
    Angles = Angle(0, 0, 0),
    Position = Vector(24, 0, 36),
    Scale = Vector(6, 6, 6),
    ComeFrom = Vector(0, 0, 0),
})
Chapter:AddInstruction("MaterialModel", {Target = "Box", Material = "models/debug/debugwhite"})
Chapter:AddInstruction("ColorModel", {Target = "Box", Color = Color(255, 0, 0, 150)})
Chapter:AddInstruction("ShowText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.16",
    ParentTo = "Crew1"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("TransformModel", {Target = "Box", Scale = Vector(4, 4, 4), Length = 4})
Chapter:AddDelay(2)
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.17",
})
Chapter:AddDelay(2)
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.18",
})
Chapter:AddDelay(2)
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("HideText", {Name = "Explain2"})
Chapter:AddInstruction("RemoveModel", {Name = "Box"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.commander_efficiency"))
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.19",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddInstruction("ShowText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.20",
    Horizontal = TEXT_ALIGN_RIGHT,
    ParentTo = "Crew1"
})
Chapter:AddInstruction("PlaceModel", {
    Name = "Commander",
    IdentifyAs = "",
    Model = "models/chairs_playerstart/sitpose.mdl",
    Angles = Angle(0, 0, 0),
    Position = Vector(0, 36, 0),
    ComeFrom = Vector(0, 0, 32),
})
Chapter:AddInstruction("MaterialModel", {Target = "Commander", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddInstruction("ShowText", {
    Name = "Explain3",
    Text = "#acf.storyboards.tankextras.crew_extras.21",
    ParentTo = "Commander"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("RemoveModel", {Name = "Commander"})
Chapter:AddInstruction("ChangeText", {
    Name = "Explain3",
    Text = "#acf.storyboards.tankextras.crew_extras.22",
})
Chapter:AddInstruction("HideText", {Name = "Explain3"})
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.23",
})
Chapter:AddDelay(2)
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("HideText", {Name = "Explain2"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.focus"))
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.24",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddInstruction("PlaceModel", {
    Name = "Gun",
    IdentifyAs = "",
    Model = "models/tankgun_new/tankgun_100mm.mdl",
    Angles = Angle(0, 90, 0),
    Position = Vector(24, 0, 36),
    ComeFrom = Vector(0, 0, 32),
})
Chapter:AddInstruction("PlaceModel", {
    Name = "Gun2",
    IdentifyAs = "",
    Model = "models/tankgun_new/tankgun_100mm.mdl",
    Angles = Angle(0, 90, 0),
    Position = Vector(-24, 0, 36),
    ComeFrom = Vector(0, 0, 32),
})
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")})
local LT1 = Chapter:AddInstruction("ACF Menu", {
    Children = {"Crew1"},
    Target = "Gun",
    Length = 2,
    Easing = math.ease.InOutQuad
})
Chapter:AddInstruction("HideToolgun", {Time = LT1})
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.25",
    ParentTo = "Crew1"
})
Chapter:AddInstruction("ShowText", {
    Name = "Explain3",
    Text = "#acf.storyboards.tankextras.crew_extras.26",
    Horizontal = TEXT_ALIGN_RIGHT,
    ParentTo = "Gun"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")})
local LT1 = Chapter:AddInstruction("ACF Menu", {
    Children = {"Crew1"},
    Target = "Gun2",
    Length = 2,
    Easing = math.ease.InOutQuad
})
Chapter:AddInstruction("HideToolgun", {Time = LT1})
Chapter:AddDelay(2)
Chapter:AddInstruction("ChangeText", {
    Name = "Explain2",
    Text = "#acf.storyboards.tankextras.crew_extras.27",
})
Chapter:AddInstruction("ChangeText", {
    Name = "Explain3",
    Text = "#acf.storyboards.tankextras.crew_extras.28",
})
Chapter:AddInstruction("ShowText", {
    Name = "Explain4",
    Text = "#acf.storyboards.tankextras.crew_extras.28",
    ParentTo = "Gun2"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddInstruction("HideText", {Name = "Explain2"})
Chapter:AddInstruction("HideText", {Name = "Explain3"})
Chapter:AddInstruction("HideText", {Name = "Explain4"})
Chapter:AddInstruction("RemoveModel", {Name = "Gun"})
Chapter:AddInstruction("RemoveModel", {Name = "Gun2"})
Chapter:AddInstruction("RemoveModel", {Name = "Crew1"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.crew_extras.chapter.crew_replacement"))
Chapter:AddDelay(2)
local T1 = Chapter:AddInstruction("PlaceModels", {
    Length = 2,
    Models = Tank
})
Chapter:AddDelay(T1 + 1)

Chapter:AddDelay(2)
Chapter:AddInstruction("ShowText", {
    Name = "Explain",
    Dimension = "2D",
    Text = "#acf.storyboards.tankextras.crew_extras.29",
    Horizontal = TEXT_ALIGN_CENTER,
    PositionRelativeToScreen = true,
    Position = Vector(0.5, 0.15, 0)
})
Chapter:AddDelay(2)
Chapter:AddInstruction("PlaceModel", {
    Name = "Gun3",
    IdentifyAs = "",
    Model = "models/tankgun_new/tankgun_100mm.mdl",
    Angles = Angle(90, 0, 0),
    Scale = Vector(0.5, 0.5, 0.5),
    Position = Vector(0, 0, 144),
    ComeFrom = Vector(0, 0, 32),
    ParentTo = "Gunner"
})
Chapter:AddDelay(2)
Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun3", Sequence = "shoot"})
Chapter:AddInstruction("PlaySound", {Sound = "npc/zombie/zombie_voice_idle6.wav"})
Chapter:AddInstruction("MaterialModel", {Target = "Gunner", Material = "models/flesh"})
Chapter:AddDelay(2)
Chapter:AddInstruction("MaterialModel", {Target = "Commander", Material = "models/flesh"})
Chapter:AddInstruction("MaterialModel", {Target = "Gunner", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddDelay(2)
Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun3", Sequence = "shoot"})
Chapter:AddInstruction("PlaySound", {Sound = "npc/zombie/zombie_voice_idle6.wav"})
Chapter:AddInstruction("MaterialModel", {Target = "Gunner", Material = "models/flesh"})
Chapter:AddDelay(2)
Chapter:AddInstruction("MaterialModel", {Target = "Loader", Material = "models/flesh"})
Chapter:AddInstruction("MaterialModel", {Target = "Gunner", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddDelay(2)
Chapter:AddInstruction("RemoveModels", {Models = Tank})
Chapter:AddInstruction("RemoveModel", {Name = "Gun3"})
Chapter:AddInstruction("HideText", {Name = "Explain"})
Chapter:AddDelay(2)