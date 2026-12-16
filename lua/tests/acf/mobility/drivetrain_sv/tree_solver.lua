local Drivetrain = ACF.Mobility.Drivetrain

local DT     = 1 / 66
local IMMOVABLE = 1e12 -- An output too heavy to move, such as a prop set to a huge inertia

-- Checks a stepped system's impulses against what makes them right, clutch by clutch. One within its capacity
-- is left with no slip but what its compliance gives. One at its capacity resists the slip it is left with.
-- An open one passes nothing, and one a limit holds is left out. expect only exists inside a case, so the
-- case hands it over.
local function IsSolved( expect, System )
    for _, Clutch in ipairs( System.Clutches ) do
        local Max     = Clutch.MaxImpulse
        local Impulse = Clutch.Impulse
        local Slip    = Clutch.Bias - Clutch.Softness * Impulse
        -- Slip is judged against the speeds involved, and against 1 rad/s for a system near rest
        local Scale   = math.abs( Clutch.Bias ) + math.abs( Clutch.Softness * Impulse ) + 1

        for Terminal = 1, Clutch.Terminals do
            local Part = Clutch:GetSense( Terminal ) * Clutch:GetBody( Terminal ).Omega

            Slip  = Slip + Part
            Scale = Scale + math.abs( Part )
        end

        if Max == 0 then
            expect( Impulse ).to.equal( 0 )
        elseif Clutch.Saturated and not Clutch.Fixed then
            expect( math.abs( Impulse ) ).to.aboutEqual( Max, Max * 1e-9 )
            expect( ( Impulse > 0 and Slip or -Slip ) / Scale ).to.beGreaterThan( -1e-6 )
        elseif not Clutch.Fixed then
            expect( math.abs( Impulse ) <= Max * ( 1 + 1e-9 ) ).to.beTrue()
            expect( math.abs( Slip ) / Scale ).to.beLessThan( 1e-6 )
        end
    end
end

-- Steps a system tick after tick, checking each one
local function StaysSolved( expect, Build, Ticks )
    local System = Build()

    for _ = 1, Ticks do
        expect( System:Step( DT ) ).to.beTrue()

        IsSolved( expect, System )
    end
end

-- An engine shaft through a light gearbox and two light side boxes to a heavy wheel each, plus an effector
-- chain to an immovable prop
local function Vehicle( FeedRating )
    local System = Drivetrain.System.New()
    local Shaft  = System:AddBody( Drivetrain.Body.New( 1.4 ) )
    local Box    = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Left   = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Right  = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local A      = System:AddBody( Drivetrain.Output.New( 15 ) )
    local B      = System:AddBody( Drivetrain.Output.New( 15 ) )
    local Feed   = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Prop   = System:AddBody( Drivetrain.Output.New( IMMOVABLE ) )

    Shaft:AddSource( { GetTorque = function() return 3000 end } )

    local ToBox  = System:AddClutch( Drivetrain.Clutch.New( Shaft, Box, 0.2, 1, FeedRating or 6000 ) )
    System:AddClutch( Drivetrain.Clutch.New( Box, Left, 0.5, 1, 1e9 ) )
    System:AddClutch( Drivetrain.Clutch.New( Box, Right, 0.5, 1, 1e9 ) )
    System:AddClutch( Drivetrain.Clutch.New( Left, A, 0.1, 0.8, 20000 ) )
    System:AddClutch( Drivetrain.Clutch.New( Right, B, 0.1, 0.8, 20000 ) )
    local ToFeed = System:AddClutch( Drivetrain.Clutch.New( Shaft, Feed, 0.01, 1, 4920 ) )
    System:AddClutch( Drivetrain.Clutch.New( Feed, Prop, 0.01, 0.09, 500 ) )
    System:AddLimit( Drivetrain.Limits.LaunchClutch.New( Shaft, { ToBox, ToFeed }, 70 ) )

    Shaft.Omega = 300
    Box.Omega   = 60
    Left.Omega  = 30
    Right.Omega = 30
    A.Omega     = 1
    B.Omega     = 4

    System:Finalize()

    return System, { A = A, B = B, Prop = Prop }
end

-- An engine shaft through a gearbox into a differential with its locker, a wheel per side shaft. Options:
-- Locker capacity (0 open, huge locked), Heavy for an immovable prop on each side, Soft for compliant wheels,
-- Load to hold the left wheel back
local function Axle( Options )
    local System  = Drivetrain.System.New()
    local Shaft   = System:AddBody( Drivetrain.Body.New( 7.1 ) )
    local Box     = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Left    = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Right   = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local A       = System:AddBody( Drivetrain.Output.New( Options.Heavy and IMMOVABLE or 2000 ) )
    local B       = System:AddBody( Drivetrain.Output.New( Options.Heavy and IMMOVABLE or 1500 ) )

    Shaft:AddSource( { GetTorque = function() return 3000 end } )

    System:AddClutch( Drivetrain.Clutch.New( Shaft, Box, 0.5, 1, 6000 ) )
    System:AddClutch( Drivetrain.Differential.New( Box, Left, Right, 0.25, math.huge ) )
    System:AddClutch( Drivetrain.Clutch.New( Left, Right, 1, 1, Options.Locker ) )

    local WheelA = System:AddClutch( Drivetrain.Clutch.New( Left, A, 1, 0.3, Options.Heavy and 2000 or 1e9 ) )
    local WheelB = System:AddClutch( Drivetrain.Clutch.New( Right, B, -1, 0.3, Options.Heavy and 500 or 1e9 ) )

    if Options.Soft then
        WheelA:SetCompliance( 2 * math.pi * 4, 1 )
        WheelB:SetCompliance( 2 * math.pi * 4, 1 )
    end

    Shaft.Omega = 200
    Box.Omega   = 100
    Left.Omega  = 25
    Right.Omega = -25
    A.Omega     = 20
    B.Omega     = -30
    A.Load      = Options.Load or 0

    System:Finalize()

    return System
end

-- An engine shaft through a light gearbox to a wheel, braked from a block that never turns. The brake is the
-- block's clutch to the wheel, so the block hangs below the wheel as that clutch's input. Options: Brake (Nm),
-- Load on the wheel, Soft for a compliant wheel
local function Braked( Options )
    local System = Drivetrain.System.New()
    local Shaft  = System:AddBody( Drivetrain.Body.New( 1.4 ) )
    local Box    = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Wheel  = System:AddBody( Drivetrain.Output.New( 20 ) )
    local Block  = System:AddBody( Drivetrain.Body.New( 1e15 ) )

    Shaft:AddSource( { GetTorque = function() return 300 end } )

    System:AddClutch( Drivetrain.Clutch.New( Shaft, Box, 0.5, 1, 6000 ) )

    local Drive = System:AddClutch( Drivetrain.Clutch.New( Box, Wheel, 0.2, 1, 1e9 ) )
    local Brake = System:AddClutch( Drivetrain.Brake.New( Block, Wheel ) )

    if Options.Soft then Drive:SetCompliance( 2 * math.pi * 4, 1 ) end

    Brake.Capacity = Options.Brake or 0
    Shaft.Omega    = 100
    Box.Omega      = 50
    Wheel.Omega    = 10
    Wheel.Load     = Options.Load or 0

    System:Finalize()

    return System, Brake, Wheel
end

-- The wheel comes first, so it is the tree's root and the box and shaft hang below it as their clutches' inputs
local function Upside( Soft )
    local System = Drivetrain.System.New()
    local Wheel  = System:AddBody( Drivetrain.Output.New( 20 ) )
    local Box    = System:AddBody( Drivetrain.Body.New( 0.05 ) )
    local Shaft  = System:AddBody( Drivetrain.Body.New( 1.4 ) )

    Shaft:AddSource( { GetTorque = function() return 300 end } )

    System:AddClutch( Drivetrain.Clutch.New( Shaft, Box, 0.5, 1, 6000 ) )

    local Drive = System:AddClutch( Drivetrain.Clutch.New( Box, Wheel, -0.2, 0.8, 1e9 ) )

    if Soft then Drive:SetCompliance( 2 * math.pi * 4, 1 ) end

    Shaft.Omega = 100
    Box.Omega   = 50
    Wheel.Omega = -5
    Wheel.Load  = -400

    System:Finalize()

    return System
end

-- An engine shaft through a gearbox into a differential, with a second engine on a gearbox behind its right
-- side. Options: Locker capacity, BehindFirst to list the second engine's shaft before the first
local function TwoEngines( Options )
    local System = Drivetrain.System.New()
    local Behind = Drivetrain.Body.New( 0.9 )

    if Options.BehindFirst then System:AddBody( Behind ) end

    local Shaft = System:AddBody( Drivetrain.Body.New( 1.4 ) )

    if not Options.BehindFirst then System:AddBody( Behind ) end

    local Box   = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Left  = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Right = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local Rear  = System:AddBody( Drivetrain.Body.New( 1e-4 ) )
    local A     = System:AddBody( Drivetrain.Output.New( 20 ) )
    local B     = System:AddBody( Drivetrain.Output.New( 15 ) )

    Shaft:AddSource( { GetTorque = function() return 300 end } )
    Behind:AddSource( { GetTorque = function() return 150 end } )

    System:AddClutch( Drivetrain.Clutch.New( Shaft, Box, 0.5, 1, 6000 ) )
    System:AddClutch( Drivetrain.Differential.New( Box, Left, Right, 0.25, math.huge ) )
    System:AddClutch( Drivetrain.Clutch.New( Left, Right, 1, 1, Options.Locker ) )
    System:AddClutch( Drivetrain.Clutch.New( Left, A, 1, 0.3, 1e9 ) )
    System:AddClutch( Drivetrain.Clutch.New( Right, Rear, 1, 1, 6000 ) )
    System:AddClutch( Drivetrain.Clutch.New( Rear, B, -0.5, 0.3, 1e9 ) )
    System:AddClutch( Drivetrain.Clutch.New( Behind, Rear, 0.4, 1, 4000 ) )

    Shaft.Omega  = 200
    Behind.Omega = 80
    Box.Omega    = 100
    Left.Omega   = 25
    Right.Omega  = 25
    Rear.Omega   = 25
    A.Omega      = 20
    B.Omega      = -10

    System:Finalize()

    return System
end

return {
    groupName = "ACF.Mobility.Drivetrain tree solver",

    cases = {
        {
            name = "A drivetrain without loops is a tree",
            func = function()
                expect( Vehicle().Solver ~= nil ).to.beTrue()
            end
        },

        {
            name = "Two paths to one wheel, or a differential without its locker, are no tree",
            func = function()
                local Bodies = {
                    Drivetrain.Body.New( 1 ),
                    Drivetrain.Body.New( 1e-4 ),
                    Drivetrain.Body.New( 1e-4 ),
                    Drivetrain.Output.New( 20 ),
                }

                local Loop = {
                    Drivetrain.Clutch.New( Bodies[1], Bodies[2], 1, 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[1], Bodies[3], 1, 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[2], Bodies[4], 1, 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[3], Bodies[4], 1, 1, 100 ),
                }

                expect( Drivetrain.TreeSolver.New( Bodies, Loop ) ).to.equal( nil )

                local Carrier = { Drivetrain.Differential.New( Bodies[1], Bodies[2], Bodies[3], 1, 100 ) }

                expect( Drivetrain.TreeSolver.New( Bodies, Carrier ) ).to.equal( nil )
            end
        },

        {
            name = "A differential with its locker is a tree",
            func = function()
                expect( Axle( { Locker = 0 } ).Solver ~= nil ).to.beTrue()
            end
        },

        {
            name = "It solves an engine behind a differential's side, whichever engine comes first",
            func = function()
                for _, Locker in ipairs( { 0, 300, math.huge } ) do
                    for _, BehindFirst in ipairs( { false, true } ) do
                        StaysSolved( expect, function()
                            return TwoEngines( { Locker = Locker, BehindFirst = BehindFirst } )
                        end, 30 )
                    end
                end
            end
        },

        {
            name = "Two differentials joined side to side are no tree",
            func = function()
                local Bodies = {}

                for I = 1, 7 do Bodies[I] = Drivetrain.Body.New( 1 ) end

                local Joined = {
                    Drivetrain.Differential.New( Bodies[1], Bodies[2], Bodies[3], 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[2], Bodies[3], 1, 1, 0 ),
                    Drivetrain.Differential.New( Bodies[4], Bodies[5], Bodies[6], 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[5], Bodies[6], 1, 1, 0 ),
                    Drivetrain.Clutch.New( Bodies[3], Bodies[7], 1, 1, 100 ),
                    Drivetrain.Clutch.New( Bodies[6], Bodies[7], 1, 1, 100 ),
                }

                expect( Drivetrain.TreeSolver.New( Bodies, Joined ) ).to.equal( nil )
            end
        },

        {
            name = "It solves a differential open, limited, locked, immovable or compliant",
            func = function()
                local Cases = {
                    { Locker = 0 }, { Locker = 300 }, { Locker = math.huge },
                    { Locker = 0, Load = -20000 }, { Locker = 300, Load = -20000 }, { Locker = math.huge, Load = -20000 },
                    { Locker = 0, Heavy = true }, { Locker = 300, Heavy = true }, { Locker = math.huge, Heavy = true },
                    { Locker = 300, Soft = true }, { Locker = math.huge, Soft = true, Load = -20000 },
                }

                for _, Options in ipairs( Cases ) do
                    StaysSolved( expect, function() return Axle( Options ) end, 30 )
                end
            end
        },

        {
            name = "A differential with nothing to divide by leaves the step unsolved",
            func = function()
                local System = Axle( { Locker = math.huge } )

                -- A locker that turns the sides against each other, where the carrier turns them together
                System.Clutches[3].Ratio = -1

                expect( System:Solve( DT ) ).to.beFalse()
                expect( System:Step( DT ) ).to.beFalse()
            end
        },

        {
            name = "It solves a vehicle, immovable prop and launch clutch included",
            func = function()
                -- Free, held at its rating, and held by the idle floor
                for _, Rating in ipairs( { 6000, 50, 1e9 } ) do
                    StaysSolved( expect, function() return Vehicle( Rating ) end, 1 )
                end
            end
        },

        {
            name = "An immovable prop behind light gearboxes slips at its capacity",
            func = function()
                local System = Vehicle()

                System:Step( DT )

                local Clutch = System.Clutches[7]

                expect( Clutch.Saturated ).to.beTrue()
                expect( math.abs( Clutch.Impulse ) ).to.aboutEqual( Clutch.MaxImpulse, Clutch.MaxImpulse * 1e-9 )
            end
        },

        {
            name = "It solves compliant wheels tick after tick",
            func = function()
                for _, Rating in ipairs( { 6000, 50, 1e9 } ) do
                    local function Build()
                        local System = Vehicle( Rating )

                        System.Clutches[4]:SetCompliance( 2 * math.pi * 4, 1 )
                        System.Clutches[5]:SetCompliance( 2 * math.pi * 4, 1 )

                        return System
                    end

                    StaysSolved( expect, Build, 30 ) -- Long enough for the windup to build and bias each lock
                end
            end
        },

        {
            name = "It solves a brake released, slipping or holding, loaded or compliant",
            func = function()
                local Cases = {
                    { Brake = 0 }, { Brake = 50 }, { Brake = 1e6 },
                    { Brake = 50, Load = -2000 }, { Brake = 1e6, Load = -2000 }, { Brake = 1e6, Soft = true },
                }

                for _, Options in ipairs( Cases ) do
                    StaysSolved( expect, function() return Braked( Options ) end, 30 )
                end
            end
        },

        {
            name = "A brake short of what the drivetrain pushes slips at its capacity, a strong one stops the wheel",
            func = function()
                local Weak, WeakBrake = Braked( { Brake = 50 } )

                Weak:Step( DT )

                expect( WeakBrake.Saturated ).to.beTrue()
                expect( math.abs( WeakBrake.Impulse ) ).to.aboutEqual( WeakBrake.MaxImpulse, WeakBrake.MaxImpulse * 1e-9 )

                local Strong, StrongBrake, Wheel = Braked( { Brake = 1e6 } )

                Strong:Step( DT )

                expect( StrongBrake.Saturated ).to.beFalse()
                expect( Wheel.Omega ).to.aboutEqual( 0, 1e-6 )
            end
        },

        {
            name = "It solves clutches reached from their output, with a reversing ratio, losses and compliance",
            func = function()
                for _, Soft in ipairs( { false, true } ) do
                    StaysSolved( expect, function() return Upside( Soft ) end, 30 )
                end
            end
        },
    }
}
