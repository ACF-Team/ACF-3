local Classes = ACF.Classes

Classes.DefineClass("ACF.ArmorCategories.BaseArmorCategory", function() end)

-- Name       : display name for the category node
-- Description: short blurb shown before each contained type's own description
-- Types      : FQNs (under ACF.ArmorTypes) of the armor types grouped under this category

Classes.DefineClass("ACF.ArmorCategories.Base", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.base"
    CLASS.Description = "#acf.descs.armor_category.base"
    CLASS.Types       = { "ACF.ArmorTypes.Default", "ACF.ArmorTypes.RHA", "ACF.ArmorTypes.Aluminum", "ACF.ArmorTypes.Wing" }
end)

Classes.DefineClass("ACF.ArmorCategories.KEAffinity", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.keaffinity"
    CLASS.Description = "#acf.descs.armor_category.keaffinity"
    CLASS.Types       = { "ACF.ArmorTypes.HHRHA", "ACF.ArmorTypes.DU", "ACF.ArmorTypes.SiliconCarbide" }
end)

Classes.DefineClass("ACF.ArmorCategories.CEAffinity", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.ceaffinity"
    CLASS.Description = "#acf.descs.armor_category.ceaffinity"
    CLASS.Types       = { "ACF.ArmorTypes.Textolite", "ACF.ArmorTypes.NERA" }
end)

Classes.DefineClass("ACF.ArmorCategories.Reactive", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.reactive"
    CLASS.Description = "#acf.descs.armor_category.reactive"
    CLASS.Types       = { "ACF.ArmorTypes.LightERA", "ACF.ArmorTypes.HeavyERA" }
end)

Classes.DefineClass("ACF.ArmorCategories.Special", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.special"
    CLASS.Description = "#acf.descs.armor_category.special"
    CLASS.Types       = { "ACF.ArmorTypes.ReinforcedConcrete", "ACF.ArmorTypes.Aramid" }
end)

Classes.DefineClass("ACF.ArmorCategories.Other", "ACF.ArmorCategories.BaseArmorCategory", function(CLASS)
    CLASS.Name        = "#acf.names.armor_category.other"
    CLASS.Description = "#acf.descs.armor_category.other"
    CLASS.Types       = { "ACF.ArmorTypes.Flesh", "ACF.ArmorTypes.Wood", "ACF.ArmorTypes.Rubber" }
end)
