local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "turret_controllers")
Storyboard:WithName("acf.ponder.tankextras.turret_controllers.name")
Storyboard:WithModelIcon("models/props_c17/tv_monitor01.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.turret_controllers.desc")
Storyboard:WithIndexOrder(4)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.turret_controllers.chapter.remote_turret_controller"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1800}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "Gunner", IdentifyAs = "#acf.ponder.identify.gunner", Model = "models/chairs_playerstart/sitpose.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, -40, 10), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "Base", },
        {Name = "Controller", IdentifyAs = "#acf.ponder.identify.remote_turret_controller", Model = "models/props_c17/tv_monitor01.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, -5, 45), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Turret", IdentifyAs = "#acf.ponder.identify.turret", Model = "models/acf/core/t_ring.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 60, 10), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.01"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.02"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.03"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.04"}))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Controller"},
    Target = "Gunner",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.05"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Gunner"},
    Target = "Turret",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.06"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.turret_controllers.chapter.lightweight_turret_controller"))

Chapter:AddInstruction("RemoveModel", {Name = "Gunner"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Controller"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Controller", IdentifyAs = "#acf.ponder.identify.lightweight_turret_controller", Model = "models/props_lab/powerbox02c.mdl", Angles = Angle(0, 180, 0), Position = Vector(0, 45, 15), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.07"}))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.08"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Controller"},
    Target = "Turret",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.turret_controllers.09"}))
