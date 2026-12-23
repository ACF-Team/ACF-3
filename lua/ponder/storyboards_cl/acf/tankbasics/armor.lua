local Storyboard = Ponder.API.NewStoryboard("acf", "tankbasics", "armor")
Storyboard:WithName("acf.ponder.tankbasics.armor.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/props_c17/streetsign004f.mdl")
Storyboard:WithDescription("acf.ponder.tankbasics.armor.desc")
Storyboard:WithIndexOrder(93)

--------------------------------------------------------------------------------------------------

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.armor.chapter.armor_intro"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 0, Angle = 45, Distance = 2000}):DelayByLength()

-- Setup fail test
Chapter:AddInstruction("PlaceModel", {Name = "Gun1", IdentifyAs = "#acf.ponder.identify.cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 180, 0), Position = Vector(200, 0, 0), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("PlaceModel", {Name = "Ammo1", IdentifyAs = "#acf.ponder.identify.ammo", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 180, 0), Position = Vector(200, 0, -24), Scale = Vector(2, 2, 2), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("MaterialModel", {Target = "Ammo1", Material = "phoenix_storms/future_vents"})
Chapter:AddInstruction("PlaceModel", {Name = "Crew1", IdentifyAs = "#acf.ponder.identify.crew", Model = "models/chairs_playerstart/standingpose.mdl", Angles = Angle(0, -90, 0), Position = Vector(-200, 0, -48), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddInstruction("PlaceModel", {Name = "Shell1", IdentifyAs = "#acf.ponder.identify.cannon", Model = "models/munitions/round_100mm.mdl", Angles = Angle(-90, 0, 0), Position = Vector(200, 0, 0), ComeFrom = Vector(0, 0, 0)})

-- Setup success test
Chapter:AddInstruction("PlaceModel", {Name = "Gun2", IdentifyAs = "#acf.ponder.identify.cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 180, 0), Position = Vector(200, -100, 0), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("PlaceModel", {Name = "Ammo2", IdentifyAs = "#acf.ponder.identify.ammo", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 180, 0), Position = Vector(200, -100, -24), Scale = Vector(2, 2, 2), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("MaterialModel", {Target = "Ammo2", Material = "phoenix_storms/future_vents"})
Chapter:AddInstruction("PlaceModel", {Name = "Crew2", IdentifyAs = "#acf.ponder.identify.crew", Model = "models/chairs_playerstart/standingpose.mdl", Angles = Angle(0, -90, 0), Position = Vector(-200, -100, -48), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("MaterialModel", {Target = "Crew2", Material = "sprops/trans/lights/light_plastic"})
Chapter:AddInstruction("PlaceModel", {Name = "ArmorPlate1", IdentifyAs = "#acf.ponder.identify.armor_plate", Model = "models/hunter/plates/plate1x2.mdl", Angles = Angle(0, 90, 90), Position = Vector(-180, -100, 0), ComeFrom = Vector(0, 50, 0)})

-- 

Chapter:AddDelay(2)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.01"}))
Chapter:AddDelay(2)

Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun1", Sequence = "shoot"})
Chapter:AddInstruction("TransformModel", {Target = "Shell1", Position = Vector(-3800, 0, 0), Length = 1})

Chapter:AddDelay(0.1)
Chapter:AddInstruction("PlaySound", {Sound = "npc/zombie/zombie_voice_idle6.wav"})
Chapter:AddInstruction("MaterialModel", {Target = "Crew1", Material = "models/flesh"})

Chapter:AddInstruction("DebugLine", {Name = "PenetratingRound", Start = Vector(200, 0, 0), End = Vector(-600, 0, -48), Color = Color(0, 255, 0), Lifetime = 2, IgnoreZ = true})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.02"}))

Chapter:AddDelay(2)

Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun2", Sequence = "shoot"})
Chapter:AddInstruction("DebugLine", {Name = "StoppedRound", Start = Vector(200, -100, 0), End = Vector(-180, -100, 0), Color = Color(0, 255, 0), Lifetime = 2, IgnoreZ = true})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.03"}))

-- Remove all models
Chapter:AddDelay(1)
Chapter:AddInstruction("RemoveModel", {Name = "Gun1"})
Chapter:AddInstruction("RemoveModel", {Name = "Ammo1"})
Chapter:AddInstruction("RemoveModel", {Name = "Crew1"})
Chapter:AddInstruction("RemoveModel", {Name = "Gun2"})
Chapter:AddInstruction("RemoveModel", {Name = "Ammo2"})
Chapter:AddInstruction("RemoveModel", {Name = "Crew2"})
Chapter:AddInstruction("RemoveModel", {Name = "ArmorPlate1"})
Chapter:AddDelay(1)

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.armor.chapter.armor_mesh_tool"))
Chapter:AddInstruction("PlaceModel", {Name = "ArmorPlate2", IdentifyAs = "#acf.ponder.identify.armor_plate", Model = "models/hunter/blocks/cube1x1x1.mdl", Angles = Angle(0, 0, 90), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 50, 0)})

Chapter:AddInstruction("PlacePanel", {
    Name = "ArmorMenuCPanel",
    Type = "DPanel",
    Calls = {
        {Method = "SetSize", Args = {300, 700}},
        {Method = "SetPos", Args = {1500, 0}},
        {Method = "CenterVertical", Args = {}},
    },
    Length = 0.25,
}):DelayByLength()
Chapter:AddInstruction("ACF.CreateMenuCPanel", {Name = "ArmorMenuCPanel", Label = "#acf.ponder.panel.acf_menu"}):DelayByLength()
Chapter:AddInstruction("ACF.InitializeCustomMenu", {Name = "ArmorMenuCPanel", BuildCPanel = function(Panel) return ACF.CreateArmorMeshMenu(Panel) end}):DelayByLength()

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acfarmormesh.name")}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.04"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.05"}))

Chapter:AddInstruction("ACF.SetPanelTreeNode", {Name = "ArmorMenuCPanel", TreeName = "ArmorMeshMaterials", Select = "#acf.names.armor_type.rha"}):DelayByLength() -- RHA
Chapter:AddInstruction("AddHalo", {Target = "ArmorPlate2", Color = Color(255, 210, 90), Length = 0.3}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.armor.06",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0, 0, 0),
    ParentTo = "ArmorPlate2",
    TextLength = 4,
    UseEntity = true,
})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.07"}))
Chapter:AddInstruction("ACF.SetPanelTreeNode", {Name = "ArmorMenuCPanel", TreeName = "ArmorMeshMaterials", Select = "#acf.names.armor_type.hhrha"}):DelayByLength() -- Maraging Steel
Chapter:AddInstruction("ClickToolgun", {Tool = language.GetPhrase("tool.acfarmormesh.name"), Target = "ArmorPlate2"}):DelayByLength()
Chapter:AddInstruction("AddHalo", {Target = "ArmorPlate2", Color = Color(140, 180, 255), Length = 0.3}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.armor.08",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0, 0, 0),
    ParentTo = "ArmorPlate2",
    TextLength = 4,
    UseEntity = true,
})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.09"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.10"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "ArmorMenuCPanel", SliderName = "#acf.menu.armormesh.thickness", Value = 100}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.11"}))
Chapter:AddInstruction("ClickToolgun", {Tool = language.GetPhrase("tool.acfarmormesh.name"), Target = "ArmorPlate2"}):DelayByLength()
Chapter:AddInstruction("TransformModel", {Target = "ArmorPlate2", Scale = Vector(1, 1, 2.5), Length = 0.5}):DelayByLength()

Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.tankbasics.armor.12",
    Horizontal = TEXT_ALIGN_RIGHT,
    Position = Vector(0, 0, 0),
    ParentTo = "ArmorPlate2",
    TextLength = 4,
    UseEntity = true,
})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.13"}))
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "ArmorMenuCPanel", SliderName = "#acf.menu.armormesh.thickness", Value = 0}):DelayByLength()

Chapter:AddDelay(1)
Chapter:AddInstruction("RemoveHalo", {Target = "ArmorPlate2", Length = 0.3}):DelayByLength()
Chapter:AddInstruction("RemovePanel", {Name = "ArmorMenuCPanel", Length = 1}):DelayByLength()
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "ArmorPlate2"})

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankbasics.armor.chapter.spalling"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = 45, Distance = 2000}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {Name = "Gun3", IdentifyAs = "#acf.ponder.identify.cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 180, 0), Position = Vector(200, 100, 0), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("PlaceModel", {Name = "ArmorPlate3", IdentifyAs = "#acf.ponder.identify.armor_plate", Model = "models/hunter/plates/plate1x2.mdl", Angles = Angle(0, 90, 90), Position = Vector(-180, 100, 0), ComeFrom = Vector(0, 50, 0)})
Chapter:AddInstruction("PlaceModel", {Name = "Crew3", IdentifyAs = "#acf.ponder.identify.crew", Model = "models/chairs_playerstart/standingpose.mdl", Angles = Angle(0, -90, 0), Position = Vector(-260, 100, -48), ComeFrom = Vector(0, 0, 0)})
Chapter:AddInstruction("MaterialModel", {Target = "Crew3", Material = "sprops/trans/lights/light_plastic"})

Chapter:AddDelay(2)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.14"}))
Chapter:AddDelay(2)

Chapter:AddInstruction("PlaySound", {Sound = "acf_base/weapons/cannon_new.mp3"})
Chapter:AddInstruction("SetSequence", {Name = "Gun3", Sequence = "shoot"})
Chapter:AddInstruction("DebugLine", {Name = "StoppedRound2", Start = Vector(200, 100, 0), End = Vector(-180, 100, 0), Color = Color(0, 255, 0), Lifetime = 2, IgnoreZ = true})

Chapter:AddDelay(0.1)

Chapter:AddInstruction("DebugLine", {Name = "Spall1", Start = Vector(-180, 100, 0), End = Vector(-240, 140, -20), Color = Color(255, 140, 40), Lifetime = 2, IgnoreZ = true})
Chapter:AddInstruction("DebugLine", {Name = "Spall2", Start = Vector(-180, 100, 0), End = Vector(-220, 60, -10), Color = Color(255, 90, 20), Lifetime = 2, IgnoreZ = true})
Chapter:AddInstruction("DebugLine", {Name = "Spall3", Start = Vector(-180, 100, 0), End = Vector(-300, 110, -60), Color = Color(255, 180, 60), Lifetime = 2, IgnoreZ = true})
Chapter:AddInstruction("DebugLine", {Name = "Spall4", Start = Vector(-180, 100, 0), End = Vector(-210, 100, 30), Color = Color(255, 60, 10), Lifetime = 2, IgnoreZ = true})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.15"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankbasics.armor.16"}))

Chapter:AddDelay(2)
Chapter:AddInstruction("RemoveModel", {Name = "Gun3"})
Chapter:AddInstruction("RemoveModel", {Name = "ArmorPlate3"})
Chapter:AddInstruction("RemoveModel", {Name = "Crew3"})
Chapter:AddDelay(1)