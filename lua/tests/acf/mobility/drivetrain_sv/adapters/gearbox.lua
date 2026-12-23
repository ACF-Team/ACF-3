local Drivetrain = ACF.Mobility.Drivetrain

local RPM_TO_RADS = ACF.RPMToRadS

-- A link to an output turning at Speed rad/s on the gearbox's side of its ratio. Engaged unless Engaged is false
local function Link( Speed, Slipping, Engaged )
    local Input  = Drivetrain.Body.New( 1 )
    local Output = Drivetrain.Body.New( 1 )
    local Clutch = Drivetrain.Clutch.New( Input, Output, 2, 1, 1e9 )

    Output.Omega      = Speed * 2
    Clutch.MaxImpulse = Engaged == false and 0 or 1
    Clutch.Saturated  = Slipping or false

    return { Clutch = Clutch, Target = { HoldsSpeed = function() return true end } }
end

-- The same link to a gearbox driving the given links of its own
local function BoxLink( Speed, Slipping, ... )
    local Record = Link( Speed, Slipping )

    Record.Target = setmetatable( { Links = { ... } }, Drivetrain.Adapters.Gearbox )

    return Record
end

local function LockedRPM( ... )
    return Drivetrain.Adapters.Gearbox.GetLockedRPM( { Links = { ... } } )
end

return {
    groupName = "ACF.Mobility.Drivetrain Gearbox",

    cases = {
        {
            name = "With one output locked and another slipping, a CVT's ratio follows the locked one, which pins its shaft",
            func = function()
                expect( LockedRPM( Link( 50 ), Link( 30, true ) ) ).to.aboutEqual( 50 / RPM_TO_RADS, 1e-6 )
            end
        },

        {
            name = "With every output slipping, it follows their average, so an overloaded one brings the ratio down",
            func = function()
                expect( LockedRPM( Link( 50, true ), Link( 30, true ) ) ).to.aboutEqual( 40 / RPM_TO_RADS, 1e-6 )
            end
        },

        {
            name = "A disengaged output sets nothing, and with none engaged there is no speed to follow",
            func = function()
                expect( LockedRPM( Link( 50 ), Link( 30, false, false ) ) ).to.aboutEqual( 50 / RPM_TO_RADS, 1e-6 )
                expect( LockedRPM( Link( 50, false, false ) ) ).to.equal( nil )
            end
        },

        {
            name = "A gearbox declutched from its wheels spins freely, so the one still driving sets the speed",
            func = function()
                local Free    = BoxLink( 300, false, Link( 0, false, false ) )
                local Driving = BoxLink( 30, true, Link( 30 ) )

                expect( LockedRPM( Free, Driving ) ).to.aboutEqual( 30 / RPM_TO_RADS, 1e-6 )
                expect( LockedRPM( Free, Free ) ).to.equal( nil )
            end
        },

        {
            name = "A gearbox reaching a wheel through another sets a speed only while both are engaged",
            func = function()
                expect( LockedRPM( BoxLink( 50, false, BoxLink( 50, false, Link( 50 ) ) ) ) ).to.aboutEqual( 50 / RPM_TO_RADS, 1e-6 )
                expect( LockedRPM( BoxLink( 50, false, BoxLink( 50, false, Link( 0, false, false ) ) ) ) ).to.equal( nil )
            end
        },
    }
}
