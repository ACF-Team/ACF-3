local SQUARE_METER = 0.0254 * 0.0254

--- Boxes are { X, Y, Z, half X, half Y, half Z, piece }, sized in multiples of the 4 u cells.
local function Measure( PieceCount, Boxes )
    local Pieces, List = {}, {}

    for I = 1, PieceCount do
        Pieces[I] = {}
    end

    for _, Box in ipairs( Boxes ) do
        table.Add( List, Box )
    end

    ACF.Contraption.MeasureDragPieces( Pieces, List, #Boxes )

    return Pieces
end

--- Whether an area in m^2 is that of a rectangle in units
local function IsArea( Area, Width, Height )
    return math.abs( Area - Width * Height * SQUARE_METER ) < 0.001
end

local HULL   = { 0, 0, 0, 80, 40, 20, 1 }
local TURRET = { 0, 0, 40, 32, 24, 20, 2 }

--- A piece at rest on the baseplate, 2 m^2 from the front and 5 from the side
local function MakePiece( State, Angles )
    local Frame = ents.Create( "info_target" )

    Frame:SetPos( Vector( 100, 200, 300 ) )
    Frame:SetAngles( Angles )

    State.Ents[#State.Ents + 1] = Frame

    return {
        Frame = Frame,
        AxisX = Vector( 1, 0, 0 ), AxisY = Vector( 0, 1, 0 ), AxisZ = Vector( 0, 0, 1 ),
        AreaX = 2, AreaY = 5, AreaZ = 9
    }
end

local function GetArea( Pieces )
    return math.Round( ACF.Contraption.GetDragArea( Pieces, Vector( 500, 0, 0 ), 500 ), 2 )
end

local function MakePart( State, Constraints )
    local Ent = ents.Create( "info_target" )

    Ent.Constraints = {}

    for I, Constraint in ipairs( Constraints ) do
        Constraint.IsValid = function() return true end
        Ent.Constraints[I] = Constraint
    end

    State.Ents[#State.Ents + 1] = Ent

    return Ent
end

return {
    groupName = "ACF air drag",

    beforeEach = function( State )
        State.Ents = {}
    end,

    afterEach = function( State )
        for _, Ent in ipairs( State.Ents ) do
            if IsValid( Ent ) then Ent:Remove() end
        end
    end,

    cases = {
        {
            name = "Hull and turret each get their own front, side and top",
            func = function()
                local Pieces = Measure( 2, { HULL, TURRET } )

                expect( IsArea( Pieces[1].AreaX, 80, 40 ) ).to.beTrue()
                expect( IsArea( Pieces[1].AreaY, 160, 40 ) ).to.beTrue()
                expect( IsArea( Pieces[2].AreaX, 48, 40 ) ).to.beTrue()
                expect( IsArea( Pieces[2].AreaY, 64, 40 ) ).to.beTrue()
                expect( IsArea( Pieces[2].AreaZ, 64, 48 ) ).to.beTrue()
            end
        },

        {
            name = "What the turret covers from above isn't counted for the hull too",
            func = function()
                local Pieces = Measure( 2, { HULL, TURRET } )

                expect( IsArea( Pieces[1].AreaZ + Pieces[2].AreaZ, 160, 80 ) ).to.beTrue()
            end
        },

        {
            name = "A turret basket inside the hull adds nothing, whichever is read first",
            func = function()
                local Basket = { 0, 0, 0, 20, 20, 16, 2 }

                for _, Boxes in ipairs( { { HULL, Basket }, { Basket, HULL } } ) do
                    local Pieces = Measure( 2, Boxes )

                    expect( IsArea( Pieces[1].AreaX, 80, 40 ) ).to.beTrue()
                    expect( IsArea( Pieces[2].AreaX, 0, 0 ) ).to.beTrue()
                    expect( IsArea( Pieces[2].AreaY, 0, 0 ) ).to.beTrue()
                    expect( IsArea( Pieces[2].AreaZ, 0, 0 ) ).to.beTrue()
                end
            end
        },

        {
            name = "Overlapping parts of one piece count once",
            func = function()
                local Pieces = Measure( 1, { HULL, HULL, { 0, 0, 0, 40, 20, 20, 1 } } )

                expect( IsArea( Pieces[1].AreaX, 80, 40 ) ).to.beTrue()
            end
        },

        {
            name = "A contraption with nothing solid has no area",
            func = function()
                local Pieces = Measure( 1, {} )

                expect( Pieces[1].AreaX ).to.equal( 0 )
                expect( Pieces[1].AreaZ ).to.equal( 0 )
            end
        },

        {
            name = "A turret turned sideways shows its side to the front",
            func = function( State )
                local Hull   = MakePiece( State, Angle() )
                local Turret = MakePiece( State, Angle( 0, 90, 0 ) )

                expect( GetArea( { Hull } ) ).to.equal( 2 )
                expect( GetArea( { Hull, Turret } ) ).to.equal( 7 )
            end
        },

        {
            name = "A turret mounted sideways is measured along the baseplate's axes",
            func = function( State )
                local Turret = MakePiece( State, Angle( 0, 90, 0 ) )

                -- The baseplate's axes from a frame mounted a quarter turn to the left
                Turret.AxisX, Turret.AxisY = Vector( 0, -1, 0 ), Vector( 1, 0, 0 )

                expect( GetArea( { Turret } ) ).to.equal( 2 )
            end
        },

        {
            name = "A steering anchor and what is parented to it are left out",
            func = function( State )
                local Anchor = MakePart( State, { { Type = "AdvBallsocket", onlyrotation = 1 }, { Type = "NoCollide" } } )
                local Child  = MakePart( State, {} )

                Child:SetParent( Anchor )

                expect( ACF.Contraption.IsCarried( Anchor ) ).to.beFalse()
                expect( ACF.Contraption.IsCarried( Child ) ).to.beFalse()
            end
        },

        {
            name = "Wheels, ballsocketed parts and a bare baseplate are kept",
            func = function( State )
                local Wheel  = MakePart( State, { { Type = "AdvBallsocket", onlyrotation = 1 }, { Type = "Rope" } } )
                local Socket = MakePart( State, { { Type = "AdvBallsocket", onlyrotation = 0 } } )
                local Bare   = MakePart( State, {} )

                expect( ACF.Contraption.IsCarried( Wheel ) ).to.beTrue()
                expect( ACF.Contraption.IsCarried( Socket ) ).to.beTrue()
                expect( ACF.Contraption.IsCarried( Bare ) ).to.beTrue()
            end
        },

        {
            name = "A piece whose turret is gone is skipped",
            func = function( State )
                local Hull = MakePiece( State, Angle() )
                local Gone = MakePiece( State, Angle() )

                Gone.Frame = NULL

                expect( GetArea( { Hull, Gone } ) ).to.equal( 2 )
            end
        }
    }
}
