local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "waterjets")
Storyboard:WithName("acf.ponder.tankextras.waterjets.name")
Storyboard:WithModelIcon("models/maxofs2d/thruster_propeller.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.waterjets.desc")
Storyboard:WithIndexOrder(0)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.waterjets.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -225, Distance = 2000}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "Engine", IdentifyAs = "#acf.ponder.identify.engine", Model = "models/engines/v12l.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 100, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Gearbox", IdentifyAs = "#acf.ponder.identify.gearbox", Model = "models/engines/t5small.mdl", Angles = Angle(0, -180, 0), Position = Vector(0, -50, 5), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", Scale = Vector(2, 2, 2)},
        {Name = "FuelTank1", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(36, 100, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "FuelTank2", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(-36, 100, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
    }
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.waterjets.chapter.water_jet_placement"))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.waterjets.01"}))
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = { {Name = "Water Jet", IdentifyAs = "#acf.ponder.identify.water_jet", Model = "models/maxofs2d/thruster_propeller.mdl", Angles = Angle(90, -90, 0), Position = Vector(0, -140, -15), ComeFrom = Vector(0, 0, 50), Scale = Vector(1.5, 1.5, 1.5), Material = "models/maxofs2d/thruster_propeller.mdl", ParentTo = "Base", },
    }
}))

Chapter:AddDelay(1)

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.waterjets.chapter.linking_components"))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.waterjets.02"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Engine"},
    Target = "Gearbox",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.waterjets.03"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.waterjets.04"}))

Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Gearbox"},
    Target = "Water Jet",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.waterjets.chapter.yaw_control"))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.waterjets.05"}))

Chapter:AddInstruction("HideToolgun", {}):DelayByLength()