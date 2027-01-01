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

-- A gearbox with its reverse in the gear given, if any
local function Gearbox( Reverse, ShiftsItself )
    local Class = { ShiftsItself = ShiftsItself or false }

    function Class:GetReverseGear() return Reverse end

    return Entity( "acf_gearbox", { ClassData = Class } )
end

-- Links each to the next, and the last to a wheel
local function Chain( ... )
    local List = { ... }

    for I = 1, #List - 1 do List[I].Boxes[List[I + 1]] = {} end

    List[#List].Wheels[Entity( "prop_physics" )] = {}
end

local function Reversers( Engine, Main )
    return setmetatable( { Engines = { Engine } }, Drivetrain.Layout ):GetReversers( Main )
end

return {
    groupName = "ACF.Mobility.Drivetrain.Reversers",

    cases = {
        {
            name = "Reverses with any gear, not only the second",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox()
                local Reverser = Gearbox( 4 )

                Chain( Engine, Main, Reverser )

                expect( Reversers( Engine, Main )[Reverser] ).to.equal( 4 )
            end
        },
        {
            name = "Reverses with a gearbox above the main one",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox()
                local Reverser = Gearbox( 2 )

                Chain( Engine, Reverser, Main )

                expect( Reversers( Engine, Main )[Reverser] ).to.equal( 2 )
            end
        },
        {
            name = "Reverses only the first of two in a row",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox()
                local First, Second = Gearbox( 2 ), Gearbox( 3 )

                Chain( Engine, Main, First, Second )

                local Found = Reversers( Engine, Main )

                expect( Found[First] ).to.equal( 2 )
                expect( Found[Second] == nil ).to.beTrue()
            end
        },
        {
            name = "Falls back to the main gearbox when a wheel would keep going forward",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox( 5 )
                local Reverser     = Gearbox( 2 )

                Chain( Engine, Main, Reverser )
                Chain( Main, Gearbox() )

                local Found = Reversers( Engine, Main )

                expect( Found[Main] ).to.equal( 5 )
                expect( Found[Reverser] == nil ).to.beTrue()
            end
        },
        {
            name = "Prefers a set gearbox to an automatic or CVT",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox()
                local Shifter, Reverser = Gearbox( 2, true ), Gearbox( 3 )

                Chain( Engine, Main, Shifter, Reverser )

                local Found = Reversers( Engine, Main )

                expect( Found[Reverser] ).to.equal( 3 )
                expect( Found[Shifter] == nil ).to.beTrue()
            end
        },
        {
            name = "Prefers the main gearbox's own reverse to an automatic or CVT below it",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox( 3 )
                local Plain, Shifter = Gearbox(), Gearbox( 2, true )

                Chain( Engine, Main, Shifter )
                expect( Reversers( Engine, Main )[Main] ).to.equal( 3 )

                Chain( Engine, Plain, Shifter )
                expect( Reversers( Engine, Plain )[Shifter] ).to.equal( 2 )
            end
        },
        {
            name = "Finds nothing when nothing reverses",
            func = function()
                local Engine, Main = Entity( "acf_engine" ), Gearbox()
                Chain( Engine, Main, Gearbox() )

                expect( next( Reversers( Engine, Main ) ) == nil ).to.beTrue()
            end
        },
    }
}
