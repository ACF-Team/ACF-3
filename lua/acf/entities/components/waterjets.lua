local ACF        = ACF
local Classes    = ACF.Classes

function ACF.CreateWaterjetMenu(_, Menu, Ctx)
    local SizeX = Menu:AddSlider("#acf.menu.components.size", 0.5, 1, 2)
    function SizeX:OnValueChanged(Value)
        local X = math.Round(Value, 2)

        self:SetValue(X)

        if Menu.ComponentPreview then
            Menu.ComponentPreview:SetModelScale(X, true)
        end

        Ctx:Set("WaterjetSize", X)
    end
    SizeX:SetValue(Ctx:Get("WaterjetSize") or 1)
end

Classes.DefineClass("ACF.Components.Waterjet", "ACF.Components.BaseComponent", function(CLASS)
    CLASS.Name        = "Water Jet"
    CLASS.Label        = "#acf.names.component.water_jet"
    CLASS.Description  = "#acf.descs.components.waterjet"
    CLASS.Icon         = "icon16/water.png"
    CLASS.Model        = "models/maxofs2d/hover_propeller.mdl"
    CLASS.Entity       = "acf_waterjet"
    CLASS.TutorialURL  = "docs/acf_tutorials/waterjets.html"
    CLASS.WikiName     = "#acf.menu.wiki.water_jet"
    CLASS.CreateMenu   = ACF.CreateWaterjetMenu
end)
