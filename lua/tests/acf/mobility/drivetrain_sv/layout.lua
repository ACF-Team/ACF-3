local Drivetrain = ACF.Mobility.Drivetrain

local Count = 0

-- Stands in for an engine, a gearbox or a wheel
local function Entity( Class, Extra )
    Count = Count + 1

    local Index  = Count
    local Object = { Boxes = {}, Wheels = {}, Sources = {} }

    function Object:IsValid() return true end
    function Object:EntIndex() return Index end
    function Object:GetClass() return Class end
    function Object:GetDrivenGearboxes() return self.Boxes end
    function Object:GetDrivenWheels() return self.Wheels end
    function Object:GetDrivetrainLinks() return self.Sources, self.Boxes end

    for Key, Value in pairs( Extra or {} ) do Object[Key] = Value end

    return Object
end

local function Link( Source, Target, Side )
    Source.Boxes[Target]   = { Side = Side }
    Target.Sources[Source] = true
end

local function LinkWheel( Source, Wheel, Side )
    Source.Wheels[Wheel]    = { Side = Side }
    Wheel.ACF_Gearboxes         = Wheel.ACF_Gearboxes or {}
    Wheel.ACF_Gearboxes[Source] = true
end

local function Gearbox() return Entity( "acf_gearbox", { Gears = {} } ) end

-- An engine through a main gearbox to one gearbox on each side, each with a wheel
local function Vehicle()
    local V = { Engine = Entity( "acf_engine" ), Main = Gearbox(), Left = Gearbox(), Right = Gearbox() }

    V.LeftWheel, V.RightWheel = Entity( "prop_physics" ), Entity( "tire" )

    Link( V.Engine, V.Main )
    Link( V.Main, V.Left, 0 )
    Link( V.Main, V.Right, 1 )
    LinkWheel( V.Left, V.LeftWheel, 0 )
    LinkWheel( V.Right, V.RightWheel, 1 )

    return V
end

local function Same( A, B )
    for Key in pairs( A ) do if not B[Key] then return false end end
    for Key in pairs( B ) do if not A[Key] then return false end end

    return true
end

return {
    groupName = "ACF.Mobility.Drivetrain.Layout",

    cases = {
        {
            name = "Finds the whole drivetrain from any part of it",
            func = function()
                local V = Vehicle()

                for _, Root in ipairs( { V.Engine, V.Main, V.Right } ) do
                    local Layout = Drivetrain.Layout.New( Root )

                    expect( #Layout.Engines ).to.equal( 1 )
                    expect( #Layout.Gearboxes ).to.equal( 3 )
                    expect( Layout.Gearboxes[1] ).to.equal( V.Main )
                    expect( Layout.Wheels[V.LeftWheel] ).to.beTrue()
                    expect( Layout.Wheels[V.RightWheel] ).to.beTrue()
                end
            end
        },
        {
            name = "Joins drivetrains that turn the same wheel",
            func = function()
                local V, Other = Vehicle(), Gearbox()

                LinkWheel( Other, V.LeftWheel, 0 )

                expect( #Drivetrain.Layout.New( V.Main ).Gearboxes ).to.equal( 4 )
            end
        },
        {
            name = "Has the same parts until something is relinked or reconfigured",
            func = function()
                local V      = Vehicle()
                local Before = Drivetrain.Layout.New( V.Main ):GetParts()

                expect( Same( Before, Drivetrain.Layout.New( V.Main ):GetParts() ) ).to.beTrue()

                V.Left.Gears = {}
                expect( Same( Before, Drivetrain.Layout.New( V.Main ):GetParts() ) ).to.beFalse()

                Before = Drivetrain.Layout.New( V.Main ):GetParts()
                Link( V.Main, V.Left, 0 )
                expect( Same( Before, Drivetrain.Layout.New( V.Main ):GetParts() ) ).to.beFalse()
            end
        },
        {
            name = "Knows which side of a gearbox drives each wheel",
            func = function()
                local V     = Vehicle()
                local Sides = Drivetrain.Layout.GetWheelSides( V.Main )

                expect( Sides[V.LeftWheel] ).to.equal( 0 )
                expect( Sides[V.RightWheel] ).to.equal( 1 )
            end
        },
    }
}
