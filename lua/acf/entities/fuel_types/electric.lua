ACF.Classes.DefineClass("ACF.FuelTypes.Electric", "ACF.FuelTypes.FuelType", function(CLASS)
    CLASS.ID         = "Electric"
    CLASS.Name       = "Lit-Ion Battery"
    CLASS.Label      = "#acf.names.fuel_type.electric"
    CLASS.Density    = 2.6 -- kg/L, a Model 3 pack's 416 Wh/L at its 160 Wh/kg
    CLASS.ArmorType  = "LiIon"
    CLASS.IsElectric = true
    CLASS.FixedMass  = true -- A pack weighs the same charged or flat

    function CLASS.ConsumptionText(PeakkW, _, Efficiency)
        local Text = "acf.menu.components.electric_consumption"
        local Rate = ACF.FuelRate * PeakkW / Efficiency

        return language.GetPhrase(Text):format(math.Round(Rate, 2), math.Round(Rate * 0.06, 2))
    end

    function CLASS.FuelTankText(Capacity, Mass)
        local Text = "acf.menu.components.electric_tank"
        local kWh = math.Round(Capacity * ACF.LiIonED, 2)
        local MJ = math.Round(Capacity * ACF.LiIonED * 3.6, 2)

        return language.GetPhrase(Text):format(kWh, MJ, ACF.FormatMass(Mass))
    end

    function CLASS.FuelTankOverlay(Fuel, State)
        local KiloWatt = math.Round(Fuel, 2)
        local Joules = math.Round(Fuel * 3.6, 2)
        State:AddKeyValue("Charge Level", ("%s kWh / %s mJ"):format(KiloWatt, Joules))
    end
end)
