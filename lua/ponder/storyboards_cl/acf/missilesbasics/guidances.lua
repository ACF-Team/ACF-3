if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "missilesbasics", "guidances")
Storyboard:WithName("acf.ponder.missilesbasics.guidances.name")
Storyboard:WithModelIcon("models/props_lab/monitor01b.mdl")
Storyboard:WithDescription("acf.ponder.missilesbasics.guidances.desc")
Storyboard:WithIndexOrder(99)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.missilesbasics.guidances.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
