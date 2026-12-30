local Drivetrain   = ACF.Mobility.Drivetrain
local Differential = ACF.Classes.GetTypeByName( "ACF.Gearboxes.Differential" )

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

-- A differential in its drivetrain. Sides and Gearboxes list what is linked, 0 left and 1 right
local function NewDifferential( Slip, Sides, Gearboxes, Locked )
    local Count = { [0] = 0, 0 }

    for _, List in ipairs( { Sides or {}, Gearboxes or {} } ) do
        for _, Side in ipairs( List ) do Count[Side] = Count[Side] + 1 end
    end

    local System  = Drivetrain.System.New()
    local Adapter = {
        EntTbl  = { DiffSlip = Slip, DiffLocked = Locked or false, GearRatio = 0.25 },
        Entity  = { CountOutputs = function( _, Side ) return Count[Side] end },
        Input   = System:AddBody( Drivetrain.Body.New( 1e-4 ) ),
        Operational = true,
    }

    Differential:OnBuilt( Adapter, System )

    return Adapter
end

-- What the clutch between its sides holds, open or locked by its links
local function LockerCapacity( ... )
    local Adapter = NewDifferential( ... )

    Differential:PreStep( Adapter, true, 1 / 66 )

    return Adapter.Locker.Capacity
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
            name = "It only counts as held while an output is locked, which has a CVT go by its input",
            func = function()
                expect( select( 2, LockedRPM( Link( 50 ), Link( 30, true ) ) ) ).to.beTrue()
                expect( select( 2, LockedRPM( Link( 50, true ) ) ) ).to.beFalse()
            end
        },

        {
            name = "Its engines push its input forward, a motor's negative throttle or a reversing gearbox before it backward",
            func = function()
                local Gearbox = Drivetrain.Adapters.Gearbox

                local function Fed( Throttle, Ratio )
                    local First = setmetatable( { Engines = { { Throttle = Throttle } }, EntTbl = { GearRatio = Ratio } }, Gearbox )

                    return setmetatable( { Source = First }, Gearbox ):GetDriveSign()
                end

                expect( Fed( 1, 0.5 ) ).to.equal( 1 )
                expect( Fed( 1, -1 ) ).to.equal( -1 )
                expect( Fed( -0.5, -1 ) ).to.equal( 1 )
                expect( Fed( 0, 1 ) ).to.equal( 0 )
                expect( Fed( 1, 0 ) ).to.equal( 0 )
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

        {
            name = "A differential that can't slip, as it is set to or has only one side linked, drives everything from its input",
            func = function()
                for _, Linked in ipairs( { { 1, { 0 } }, { 1, { 1, 1 } }, { 0.5, {}, { 1 } }, { 0, { 0, 1 } } } ) do
                    local Adapter = NewDifferential( unpack( Linked ) )

                    expect( Adapter.Locker ).to.equal( nil )
                    expect( Adapter.Class:GetSideBody( Adapter, 0 ) ).to.equal( Adapter.Input )
                    expect( Adapter.Class:GetSideBody( Adapter, 1 ) ).to.equal( Adapter.Input )
                end
            end
        },

        {
            name = "With both sides linked, to wheels or gearboxes, one that can slip keeps its sides",
            func = function()
                expect( LockerCapacity( 1, { 0, 1 } ) ).to.equal( 0 )
                expect( LockerCapacity( 1, { 0 }, { 1 } ) ).to.equal( 0 )
                expect( LockerCapacity( 0.5, { 0, 1 }, nil, true ) ).to.equal( math.huge ) -- By its Lock input, which may let go
            end
        },
    }
}
