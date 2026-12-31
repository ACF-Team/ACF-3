local Left  = { Position = Vector( 10, 2, 0 ), Angle = Angle( 0, 5, 0 ) }
local Right = { Position = Vector( 10, -4, 0 ) }

return {
    groupName = "ACF.Launchers.Tubes",

    cases = {
        {
            name = "Goes through the tubes in order and starts over after the last one",
            func = function()
                local Tubes = ACF.Launchers.CreateTubes( { Left, Right } )

                expect( Tubes:Count() ).to.equal( 2 )
                expect( Tubes:Next().Position ).to.equal( Left.Position )
                expect( Tubes:Next().Position ).to.equal( Right.Position )
                expect( Tubes:Next().Position ).to.equal( Left.Position )
            end
        },

        {
            name = "Starts from the first tube again after a reset",
            func = function()
                local Tubes = ACF.Launchers.CreateTubes( { Left, Right } )

                Tubes:Next()
                Tubes:Reset()

                expect( Tubes:Next().Index ).to.equal( 1 )
            end
        },

        {
            name = "Scales positions and leaves the tubes it was given alone",
            func = function()
                local Tubes = ACF.Launchers.CreateTubes( { Left, Right }, 2 )

                expect( Tubes:GetCenter() ).to.equal( Vector( 20, -2, 0 ) )
                expect( Left.Position ).to.equal( Vector( 10, 2, 0 ) )
            end
        },

        {
            name = "Points straight ahead without an angle",
            func = function()
                local Tubes = ACF.Launchers.CreateTubes( { Right } )

                expect( Tubes:Next().Angle ).to.equal( Angle() )
            end
        },
    }
}
