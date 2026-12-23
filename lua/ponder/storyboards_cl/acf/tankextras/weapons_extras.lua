if true then return end

local Storyboard = Ponder.API.NewStoryboard("acf", "tankextras", "weapon_extras")
Storyboard:WithName("acf.ponder.tankextras.weapons_extras.name")
Storyboard:WithBaseEntity(nil)
Storyboard:WithModelIcon("models/munitions/round_100mm_ap.mdl")
Storyboard:WithDescription("acf.ponder.tankextras.weapons_extras.desc")
Storyboard:WithIndexOrder(97)

-------------------------------------------------------------------------------------------------

local Chapter = Storyboard:Chapter(language.GetPhrase("acf.ponder.tankextras.weapons_extras.chapter.wip"))
Chapter:AddDelay(Chapter:AddInstruction("ACF.Caption", {
    Text = "#acf.storyboards.unfinished",
    Position = Vector(0.5, 0.5, 0),
}))
