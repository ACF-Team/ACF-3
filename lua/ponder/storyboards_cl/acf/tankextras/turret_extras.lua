if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "turret_extras")
Storyboard:WithName("acf.ponder.tankextras.turret_extras.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/acf/core/t_drive_e.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.turret_extras.desc")
Storyboard:WithIndexOrder(98)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.turret_extras.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
