if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "missilesbasics", "missiles")
Storyboard:WithName("acf.ponder.missilesbasics.missiles.name")
Storyboard:WithModelIcon("models/missiles/at3.mdl")
Storyboard:WithDescription("acf.ponder.missilesbasics.missiles.desc")
Storyboard:WithIndexOrder(100)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.missilesbasics.missiles.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
