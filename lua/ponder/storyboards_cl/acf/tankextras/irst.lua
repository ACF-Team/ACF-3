local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "irst")
Storyboard:WithName("acf.ponder.tankextras.irst.name")
Storyboard:WithModelIcon("models/props_lab/monitor01b.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.irst.desc")
Storyboard:WithIndexOrder(2)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.irst.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1, Angle = -225, Distance = 1600}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "IRST", IdentifyAs = "#acf.ponder.identify.irst", Model = "models/props_lab/monitor01b.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 0, 15), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
    }
}))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.01"}))

-- A narrow wedge flashing across the gimbal's steer range, standing in for the view cone sweeping.
local function Beam(name, yaw)
    local origin = Vector(0, 0, 15)
    local p2 = origin + Angle(0, yaw - 1.25, 0):Forward() * 70
    local p3 = origin + Angle(0, yaw + 1.25, 0):Forward() * 70
    Chapter:AddInstruction("DebugTriangle", {Name = name, P1 = origin, P2 = p2, P3 = p3, Color = Color(255, 210, 100, 150), Lifetime = 0.3})
end

Beam("IrstBeam1", -105)
Chapter:AddDelay(0.5)
Beam("IrstBeam2", -90)
Chapter:AddDelay(0.5)
Beam("IrstBeam3", -75)
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.02"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.03"}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.irst.chapter.wiring"))

Chapter:AddInstruction("ShowToolgun", {Tool = "Wiring Tool"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.04"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.05"}))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.06"}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddInstruction("PlaceModel", {Name = "AIO", IdentifyAs = "#acf.ponder.identify.aio_controller", Model = "models/hunter/plates/plate025x025.mdl", Position = Vector(-30, 60, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.07"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"IRST"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.irst.08"}))
