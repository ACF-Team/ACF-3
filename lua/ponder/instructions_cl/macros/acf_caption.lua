-- Ponder times a caption by the words in its Text, which for a "#key" has to be the translated sentence
local Caption = Ponder.API.NewInstructionMacro("ACF.Caption")

function Caption:Run(chapter, parameters)
    local Text  = language.GetPhrase(parameters.Text)
    local Words = #string.Explode(" ", Text)
    local _, CJK = Text:gsub("[\228-\233]", "") -- Chinese has no spaces, count two characters as a word

    parameters.TextLength = parameters.TextLength or math.max(Words, CJK / 2) / (parameters.WPM or 200) * 60

    return chapter:AddInstruction("Caption", parameters)
end
