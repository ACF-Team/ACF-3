local Classes = ACF.Classes

Classes.DefineClass("ACF.FuelTypes.FuelType", function(CLASS)
    CLASS.ID          = "FuelType"
    CLASS.Name        = "Fuel Type"
    CLASS.Density     = 0.832 -- kg per liter, of fuel or of a battery pack
    CLASS.IsExplosive = true
    CLASS.IsElectric  = false
    CLASS.FixedMass   = false -- Whether a tank of it weighs the same full or empty

    -- Optional display hooks (overridden by subtypes, e.g. Electric):
    --   CLASS.ConsumptionText(PeakkW, _, Efficiency) -> string
    --   CLASS.FuelTankText(Capacity, Mass[, EmptyMass]) -> string
    --   CLASS.FuelTankOverlay(Fuel, State)
end)