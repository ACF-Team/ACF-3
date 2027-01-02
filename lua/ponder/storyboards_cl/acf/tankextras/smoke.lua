local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "smoke")
Storyboard:WithName("acf.ponder.tankextras.smoke.name")
Storyboard:WithModelIcon("models/bluemetaknight/laser_detector.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.smoke.desc")
Storyboard:WithIndexOrder(5)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.smoke.chapter.laser_warning_receiver"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1800}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Receiver", IdentifyAs = "#acf.ponder.identify.laser_warning_receiver", Model = "models/bluemetaknight/laser_detector.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 200, 15), ComeFrom = Vector(0, 0, 50), },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.01"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.smoke.chapter.triggering_the_receiver"))

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "LaserComputer", IdentifyAs = "#acf.ponder.identify.laser_guidance_computer", Model = "models/props_lab/monitor01b.mdl", Angles = Angle(0, 90, 0), Position = Vector(-40, -200, 15), ComeFrom = Vector(0, 0, 50), },
        {Name = "OpticalComputer", IdentifyAs = "#acf.ponder.identify.optical_guidance_computer", Model = "models/props_lab/monitor01b.mdl", Angles = Angle(0, 90, 0), Position = Vector(40, -200, 15), ComeFrom = Vector(0, 0, 50), },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.02"}))
Chapter:AddInstruction("DebugLine", {Name = "LaserTrace", Start = Vector(-40, -200, 15), End = Vector(0, 200, 15), Color = Color(255, 170, 60, 255)}):DelayByLength()
Chapter:AddInstruction("AddHalo", {Target = "Receiver", Color = Color(255, 220, 100, 255)})
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.03"}))
Chapter:AddInstruction("RemoveHalo", {Target = "Receiver"})
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "LaserTrace"})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.04"}))
Chapter:AddInstruction("DebugLine", {Name = "OpticalTrace", Start = Vector(40, -200, 15), End = Vector(0, 200, 15), Color = Color(150, 150, 150, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.05"}))
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "OpticalTrace"})

Chapter:AddInstruction("RemoveModel", {Name = "OpticalComputer"}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.smoke.chapter.smoke_blocks_the_warning_receiver"))

Chapter:AddInstruction("RemoveModel", {Name = "LaserComputer"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "LaserComputer", IdentifyAs = "#acf.ponder.identify.laser_guidance_computer", Model = "models/props_lab/monitor01b.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -200, 15), ComeFrom = Vector(0, 0, 50), },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.06"}))

Chapter:AddInstruction("DebugLine", {Name = "Trace", Start = Vector(0, -200, 15), End = Vector(0, 200, 15), Color = Color(100, 255, 100, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.07"}))
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "Trace"})

Chapter:AddInstruction("DebugSphere", {Name = "Cloud", Position = Vector(0, 0, 20), Radius = 55, Color = Color(200, 200, 200, 120)}):DelayByLength()
Chapter:AddInstruction("DebugLine", {Name = "Trace", Start = Vector(0, -200, 15), End = Vector(0, -55, 17), Color = Color(255, 170, 60, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.08"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.09"}))
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "Trace"})

Chapter:AddInstruction("RemoveModel", {Name = "LaserComputer"}):DelayByLength()
Chapter:AddInstruction("RemoveModel", {Name = "Receiver"}):DelayByLength()

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.smoke.chapter.irst"))

Chapter:AddInstruction("RemoveDebugOverlay", {Name = "Cloud"})

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "IRST", IdentifyAs = "#acf.ponder.identify.irst", Model = "models/props_lab/monitor01b.mdl", Angles = Angle(0, 90, 0), Position = Vector(-70, -200, 15), ComeFrom = Vector(0, 0, 50), },
        {Name = "Radar", IdentifyAs = "#acf.ponder.identify.radar", Model = "models/radar/radar_sml.mdl", Angles = Angle(0, 90, 0), Position = Vector(70, -200, 15), ComeFrom = Vector(0, 0, 50), },
        {Name = "TargetBase", IdentifyAs = "", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 200, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.4, 0.4, 1), },
        {Name = "TargetCrate", IdentifyAs = "#acf.ponder.identify.ammo_crate", Model = "models/acf/core/s_ammo.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 200, 16), ComeFrom = Vector(0, 0, 50), Scale = Vector(1.5, 1.5, 1), },
        {Name = "TargetCannon", IdentifyAs = "#acf.ponder.identify.cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 200, 40), ComeFrom = Vector(0, 0, 50), },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.10"}))
Chapter:AddInstruction("DebugLine", {Name = "IRSTTrace", Start = Vector(-70, -200, 15), End = Vector(0, 200, 16), Color = Color(100, 255, 100, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.11"}))
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "IRSTTrace"})

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.12"}))
Chapter:AddInstruction("DebugSphere", {Name = "Cloud", Position = Vector(0, 0, 20), Radius = 55, Color = Color(200, 200, 200, 120)}):DelayByLength()
Chapter:AddInstruction("DebugLine", {Name = "IRSTTrace", Start = Vector(-70, -200, 15), End = Vector(-41, -36, 15), Color = Color(255, 80, 80, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.13"}))

Chapter:AddInstruction("DebugLine", {Name = "RadarTrace", Start = Vector(70, -200, 15), End = Vector(0, 200, 16), Color = Color(100, 255, 100, 255)}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.14"}))

Chapter:AddInstruction("RemoveDebugOverlay", {Name = "IRSTTrace"})
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "RadarTrace"})
Chapter:AddInstruction("RemoveDebugOverlay", {Name = "Cloud"})

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.smoke.chapter.aio_controller"))
Chapter:AddDelay(Chapter:AddInstruction("RemoveModels", {Models = {{Name = "IRST"}, {Name = "Radar"}, {Name = "TargetBase"}, {Name = "TargetCrate"}, {Name = "TargetCannon"}}}))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 800}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 3), ComeFrom = Vector(0, 0, 50), },
        {Name = "Receiver", IdentifyAs = "#acf.ponder.identify.laser_warning_receiver", Model = "models/bluemetaknight/laser_detector.mdl", Angles = Angle(0, -90, 0), Position = Vector(-40, 0, 15), ComeFrom = Vector(0, 0, 50), },
        {Name = "Launcher", IdentifyAs = "#acf.ponder.identify.smoke_launcher", Model = "models/launcher/40mmsl.mdl", Angles = Angle(-30, 90, 0), Position = Vector(40, 0, 15), ComeFrom = Vector(0, 0, 50), },
    }
}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.15"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Receiver", "Launcher"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.ShowAIOMenu", {Target = "AIO"}))
Chapter:AddInstruction("ACF.SetAIOSetting", {Name = "AIOMenu", Setting = "SmokeFuse"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.smoke.16"}))
Chapter:AddInstruction("RemovePanel", {Name = "AIOMenu", Length = 0.5}):DelayByLength()
