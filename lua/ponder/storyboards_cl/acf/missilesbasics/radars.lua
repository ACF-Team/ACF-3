if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "missilesbasics", "radars")
Storyboard:WithName("acf.ponder.missilesbasics.radars.name")
Storyboard:WithModelIcon("models/radar/radar_sp_sml.mdl")
Storyboard:WithDescription("acf.ponder.missilesbasics.radars.desc")
Storyboard:WithIndexOrder(98)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.missilesbasics.radars.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
