local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "radar_synchronizer")
Storyboard:WithName("acf.ponder.tankextras.radar_synchronizer.name")
Storyboard:WithModelIcon("models/props_lab/reciever01d.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.radar_synchronizer.desc")
Storyboard:WithIndexOrder(3)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.radar_synchronizer.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1800}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "Radar1", IdentifyAs = "#acf.ponder.identify.radar", Model = "models/radar/radar_sml.mdl", Angles = Angle(0, 0, 0), Position = Vector(60, -60, 15), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Radar2", IdentifyAs = "#acf.ponder.identify.radar", Model = "models/radar/radar_sml.mdl", Angles = Angle(0, 180, 0), Position = Vector(-60, -60, 15), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Sync", IdentifyAs = "#acf.ponder.identify.radar_synchronizer", Model = "models/props_lab/reciever01d.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 60, 15), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.01"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.radar_synchronizer.chapter.linking"))

-- A short flat wedge flashing outward from a sensor, standing in for one scan tick.
local function Ping(name, origin, yaw, color)
    local p2 = origin + Angle(0, yaw - 20, 0):Forward() * 45
    local p3 = origin + Angle(0, yaw + 20, 0):Forward() * 45
    Chapter:AddInstruction("DebugTriangle", {Name = name, P1 = origin, P2 = p2, P3 = p3, Color = color, Lifetime = 0.3})
end

local Radar1Pos, Radar1Yaw = Vector(60, -60, 15), 0
local Radar2Pos, Radar2Yaw = Vector(-60, -60, 15), 180
local Cyan, Orange, Green  = Color(80, 200, 255, 150), Color(255, 160, 60, 150), Color(100, 255, 100, 160)

Ping("RadarPing1", Radar1Pos, Radar1Yaw, Cyan)
Chapter:AddDelay(0.5)
Ping("RadarPing2", Radar2Pos, Radar2Yaw, Orange)
Chapter:AddDelay(0.4)
Ping("RadarPing3", Radar1Pos, Radar1Yaw, Cyan)
Chapter:AddDelay(0.6)
Ping("RadarPing4", Radar2Pos, Radar2Yaw, Orange)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.02"}))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.03"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {
    Children = {"Radar1", "Radar2"},
    Target = "Sync",
    Easing = math.ease.InOutQuad,
    Length = 2,
}))

Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

-- Same color, same tick, to show both radars now scan in step with each other.
Ping("RadarPing5", Radar1Pos, Radar1Yaw, Green)
Ping("RadarPing6", Radar2Pos, Radar2Yaw, Green)
Chapter:AddDelay(0.6)
Ping("RadarPing7", Radar1Pos, Radar1Yaw, Green)
Ping("RadarPing8", Radar2Pos, Radar2Yaw, Green)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.04"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.05"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.06"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.07"}))

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.radar_synchronizer.chapter.aio_controller"))
Chapter:AddInstruction("PlaceModel", {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 60, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.radar_synchronizer.08"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"Radar1"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
