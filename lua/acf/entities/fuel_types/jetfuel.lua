ACF.Classes.DefineClass("ACF.FuelTypes.JetFuel", "ACF.FuelTypes.FuelType", function(CLASS)
    CLASS.ID          = "JetFuel"
    CLASS.Name        = "Jet Fuel"
    CLASS.Density     = 0.8
    CLASS.ArmorType   = "Diesel"
    CLASS.IsExplosive = false -- kerosene lights well above room temperature, unlike petrol
end)
