-- The back trace looks for the far side of the map entity, but can run into the world instead
return {
    groupName = "ACF.Ballistics.PenetrateMapEntity",

    beforeEach = function( State )
        State.Bullet = {
            Flight         = Vector( 1000, 0, 0 ),
            GetPenetration = function() return 100 end,
        }

        State.Trace = {
            HitPos       = Vector( 0, 0, 0 ),
            SurfaceProps = 0, -- "default"
            Entity       = {},
        }

        State.Back = {
            Hit         = true,
            HitPos      = Vector( 5, 0, 0 ),
            HitWorld    = true,
            HitNonWorld = false,
            StartSolid  = false,
            Entity      = game.GetWorld(),
        }

        local Calls = 0

        stub( util, "TraceLine" ).with( function()
            Calls = Calls + 1

            if Calls == 1 then return { HitPos = Vector( 10, 0, 0 ) } end
            if Calls > 2 then error( "The same back trace was repeated" ) end -- Fails instead of hanging

            return State.Back
        end )
    end,

    cases = {
        {
            name = "Stops the bullet when the back trace hits the world",
            func = function( State )
                expect( ACF.Ballistics.PenetrateMapEntity( State.Bullet, State.Trace ) ).to.beFalse()
            end
        },

        {
            name = "Still ricochets when the back trace starts inside the world",
            func = function( State )
                State.Back.StartSolid = true
                stub( ACF.Ballistics, "DoRicochet" ).returns( "Ricochet" )

                expect( ACF.Ballistics.PenetrateMapEntity( State.Bullet, State.Trace ) ).to.equal( "Ricochet" )
            end
        },
    }
}
