if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "drivetrain_extras")
Storyboard:WithName("acf.ponder.tankextras.drivetrain_extras.name")
Storyboard:WithModelIcon("models/engines/transaxial_s.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.drivetrain_extras.desc")
Storyboard:WithIndexOrder(100)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.drivetrain_extras.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
