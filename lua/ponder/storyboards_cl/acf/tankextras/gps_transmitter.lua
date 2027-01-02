local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "gpstransmitter")
Storyboard:WithName("acf.ponder.tankextras.gps_transmitter.name")
Storyboard:WithModelIcon("models/props_lab/reciever01a.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.gps_transmitter.desc")
Storyboard:WithIndexOrder(0)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.gps_transmitter.chapter.setup"))
Chapter:AddInstruction("MoveCameraLookAt", {Length = 1,  Angle = -225, Distance = 2000}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Length = 0.5,
    Models = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },
        {Name = "GPS Transmitter", IdentifyAs = "#acf.ponder.identify.gps_transmitter", Model = "models/props_lab/reciever01a.mdl", Angles = Angle(0, -90, 0), Position = Vector(0, 0, 10), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        { Name = "Rack" , IdentifyAs = "#acf.ponder.identify.missile_rack" , Model = "models/missiles/rkx1.mdl" , Angles = Angle(-45, 90, 0) , Position = Vector(0, 60, 40), ComeFrom = Vector(0, 0, 50) , ParentTo = "Base" , Scale = Vector(1, 1, 1) , },
        { Name = "AIO" , IdentifyAs = "#acf.ponder.identify.aio" , Model = "models/hunter/plates/plate025x025.mdl" , Angles = Angle(0, 0, 0) , Position = Vector(15, 35, 5), ComeFrom = Vector(0, 0, 50) , ParentTo = "Base" , Scale = Vector(1, 1, 1) , },
    }
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.gps_transmitter.chapter.selecting_the_right_ammo_settings_for_gps_targeting"))

Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()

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
Chapter:AddInstruction("ACF.SelectMenuTreeNode", {Name = "MainMenuCPanel", Select = "#acf.menu.missiles"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.01"}))
Chapter:AddDelay(1)
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Artillery Rockets"}):DelayByLength()
Chapter:AddDelay(1)

Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "SAKR-10 Rocket"}):DelayByLength()
Chapter:AddInstruction("ACF.ScrollToMenuPanel", {Name = "MainMenuCPanel", Scroll = "#acf.menu.ammo.stage"}):DelayByLength()


Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.02"}))
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "GPS Guided"}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.03"}))
Chapter:AddInstruction("ACF.SetPanelComboBox", {Name = "MainMenuCPanel", Choice = "Contact"}):DelayByLength()

Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.ammo.total_length", Value = 150.00}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.ammo.propellant_ratio", Value = 0.3333}):DelayByLength()
Chapter:AddInstruction("ACF.SetPanelSlider", {Name = "MainMenuCPanel", SliderName = "#acf.menu.ammo.filler_ratio", Value = 1}):DelayByLength()



local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.gps_transmitter.chapter.ammo_placement"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.04"}))
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Models = {
        {Name = "AmmoCrate1", IdentifyAs = "#acf.ponder.identify.sakr_10_he", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(24, -72, 24), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 4, 2), Material = "phoenix_storms/future_vents", ParentTo = "Base", },
    }
}))
Chapter:AddDelay(Chapter:AddInstruction("PlaceModels", {
    Models = {
        {Name = "Rocketmodel", IdentifyAs = "#acf.ponder.identify.sakr_10_he", Model = "models/missiles/hvar_folded.mdl", Angles = Angle(-45, 90, 0), Position = Vector(0, 60, 40), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1, 1), ParentTo = "Base", },
    }
}))

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.gps_transmitter.chapter.wiring_the_gps_transmitter"))

Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.05"}))

Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddInstruction("ShowToolgun", {Tool = "Wiring Tool"}):DelayByLength()

Chapter:AddDelay(Chapter:AddInstruction("Tools.MultiParent", {Children = {"GPS Transmitter"}, Parent = "AIO", Easing = math.ease.InOutQuad, Length = 1}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()


Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.06"}))


Chapter:AddDelay(1)

-------------------------------------------------------------------------------------------------
local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.gps_transmitter.chapter.aio_controller"))
Chapter:AddInstruction("RemovePanel", {Name = "MainMenuCPanel", Length = 0.5}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.07"}))
Chapter:AddInstruction("ShowToolgun", {Tool = language.GetPhrase("tool.acf_menu.menu_name")}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF Menu", {Children = {"GPS Transmitter", "Rack"}, Target = "AIO", Easing = math.ease.InOutQuad, Length = 2}))
Chapter:AddInstruction("HideToolgun", {}):DelayByLength()
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {Text = "#acf.storyboards.tankextras.gps_transmitter.08"}))
