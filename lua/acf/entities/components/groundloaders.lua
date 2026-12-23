local ACF        = ACF
local Classes   = ACF.Classes

local GroundLoaderText = "acf.menu.components.groundloader_stats"

function ACF.CreateGroundLoaderMenu(Data, Menu)
    Menu:AddLabel(language.GetPhrase(GroundLoaderText):format(Data.Mass))

    if Menu.ComponentPreview then
        local Settings = {
            GhostAngOffset = Angle(0, -90, 0)
        }

        Menu.ComponentPreview:UpdateSettings(Settings)
        Menu.ComponentPreview:SetModelScale(1, true)
    end
end

Classes.DefineClass("ACF.Components.GroundLoader", "ACF.Components.BaseComponent", function(CLASS)
    CLASS.Name        = "Ground Loader"
    CLASS.Label        = "#acf.names.component.ground_loader"
    CLASS.Description = "#acf.descs.components.groundloader"
    CLASS.Icon        = "icon16/lorry.png"
    CLASS.Model       = "models/props_vehicles/generatortrailer01.mdl"
    CLASS.Mass        = 200
    CLASS.Entity      = "acf_groundloader"
    CLASS.CreateMenu  = ACF.CreateGroundLoaderMenu
end)