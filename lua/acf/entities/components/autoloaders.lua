local ACF        = ACF
local Classes    = ACF.Classes

-- Converts shell scale to model scale
local RefSize = Vector(43.233333587646, 7.2349619865417, 7.2349619865417)

function ACF.CreateAutoloaderMenu(_, Menu, Ctx)
    local MassLabel = Menu:AddLabel("")
    local CostLabel = Menu:AddLabel("")
    local AutoloaderSize = Vector(0, 0, 0)
    local Caliber = 0

    local function UpdateAutoloaderStats()
        -- Mass is proportional to volume of the shell, cost is based on caliber alone
        local R, H = AutoloaderSize.y, AutoloaderSize.x
        local Volume = math.pi * R * R * H

        MassLabel:SetText(language.GetPhrase("acf.menu.components.formatted_mass"):format(ACF.FormatMass(Volume * 250)))
        CostLabel:SetText(language.GetPhrase("acf.menu.turrets.cost_text"):format(ACF.FormatCost(Caliber * 0.16)))

        if Menu.ComponentPreview then
            Menu.ComponentPreview:SetModelScale(AutoloaderSize, true)
        end
    end

    local CaliberSlider = Menu:AddSlider("#acf.menu.components.max_caliber", ACF.MinAutoloaderCaliber, ACF.MaxAutoloaderCaliber, 2)
    function CaliberSlider:OnValueChanged(Value)
        local Size = math.Round(Value, 2)

        self:SetValue(Size)

        AutoloaderSize.y = Size / RefSize.y / ACF.InchToMm
        AutoloaderSize.z = Size / RefSize.z / ACF.InchToMm
        Caliber = Size

        UpdateAutoloaderStats()

        Ctx:Set("AutoloaderCaliber", Size)
    end
    CaliberSlider:SetValue(Ctx:Get("AutoloaderCaliber") or ACF.MinAutoloaderCaliber)

    local LengthSlider = Menu:AddSlider("#acf.menu.components.length_cm", ACF.MinAutoloaderLength, ACF.MaxAutoloaderLength, 2)
    function LengthSlider:OnValueChanged(Value)
        local Length = math.Round(Value, 2)

        self:SetValue(Length)

        AutoloaderSize.x = (Length / RefSize.x * 10) / ACF.InchToMm

        UpdateAutoloaderStats()

        Ctx:Set("AutoloaderLength", Length)
    end
    LengthSlider:SetValue(Ctx:Get("AutoloaderLength") or ACF.MinAutoloaderLength)

    -- Helper text
    Menu:AddLabel("#acf.menu.components.autoloader_1")
    Menu:AddLabel("#acf.menu.components.autoloader_2")
    Menu:AddLabel("#acf.menu.components.autoloader_3")
    Menu:AddLabel("#acf.menu.components.autoloader_4")
    Menu:AddLabel("#acf.menu.components.autoloader_5")
end

Classes.DefineClass("ACF.Components.Autoloader", "ACF.Components.BaseComponent", function(CLASS)
    CLASS.Name        = "Autoloader"
    CLASS.Label        = "#acf.names.component.autoloader"
    CLASS.Description  = "#acf.descs.components.autoloader"
    CLASS.Icon         = "icon16/arrow_refresh.png"
    CLASS.Model        = "models/acf/autoloader_tractorbeam.mdl"
    CLASS.Entity       = "acf_autoloader"
    CLASS.TutorialURL  = "docs/acf_tutorials/autoloaders.html"
    CLASS.WikiName     = "#acf.menu.wiki.autoloader"
    CLASS.CreateMenu   = ACF.CreateAutoloaderMenu
end)
