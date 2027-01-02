local Classes = ACF.Classes

return {
    groupName = "ACF cost",

    cases = {
        {
            name = "A gearbox's rating split over two costs more than one gearbox carrying it",
            func = function()
                for _, Class in pairs( Classes.GetChildren( Classes.GetTypeByName( "ACF.Gearboxes.BaseGearbox" ) ) ) do
                    if Class.Cost then
                        for _, Rating in ipairs( { 1000, 10000, 100000 } ) do
                            local Whole = ACF.GetGearboxCost( Class, Rating, 3 )
                            local Split = 2 * ACF.GetGearboxCost( Class, Rating / 2, 3 )

                            expect( Split ).to.beGreaterThan( Whole )
                        end
                    end
                end
            end
        },

        {
            name = "A gearbox with no rating or gears costs its base",
            func = function()
                for _, Class in pairs( Classes.GetChildren( Classes.GetTypeByName( "ACF.Gearboxes.BaseGearbox" ) ) ) do
                    if Class.Cost then expect( ACF.GetGearboxCost( Class, 0, 0 ) ).to.equal( Class.Cost.Base ) end
                end
            end
        },
    }
}
