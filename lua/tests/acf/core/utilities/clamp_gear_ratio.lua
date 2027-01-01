return {
    groupName = "ACF.ClampGearRatio",

    cases = {
        {
            name = "Keeps a ratio that the gearbox can have",
            func = function()
                expect( ACF.ClampGearRatio( 0.25, { Min = 1, Max = 6 } ) ).to.equal( 0.25 )
            end
        },

        {
            name = "Limits how much it reduces and overdrives, by turns of the input for each of the output",
            func = function()
                expect( ACF.ClampGearRatio( 0.01, { Min = 1, Max = 5 } ) ).to.equal( 0.2 )
                expect( ACF.ClampGearRatio( 10, { Min = 0.5, Max = 5 } ) ).to.equal( 2 )
            end
        },

        {
            name = "Keeps reverse gears and neutral",
            func = function()
                expect( ACF.ClampGearRatio( -0.01, { Min = 1, Max = 5 } ) ).to.equal( -0.2 )
                expect( ACF.ClampGearRatio( 0, { Min = 1, Max = 5 } ) ).to.equal( 0 )
            end
        },

        {
            name = "Changes nothing the second time, so a saved gearbox stays as it is",
            func = function()
                local Limits = { Min = 0.85, Max = 4.5 }
                local Once   = ACF.ClampGearRatio( 0.01, Limits )

                expect( ACF.ClampGearRatio( Once, Limits ) ).to.equal( Once )
            end
        },
    }
}
