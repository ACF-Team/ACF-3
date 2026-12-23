if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "missilesbasics", "receivers")
Storyboard:WithName("acf.ponder.missilesbasics.receivers.name")
Storyboard:WithModelIcon("models/bluemetaknight/laser_detector.mdl")
Storyboard:WithDescription("acf.ponder.missilesbasics.receivers.desc")
Storyboard:WithIndexOrder(97)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.missilesbasics.receivers.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
