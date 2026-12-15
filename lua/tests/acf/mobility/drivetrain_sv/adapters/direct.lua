local Drivetrain = ACF.Mobility.Drivetrain

-- A wheel that keeps what its driver hands it
local function Wheel()
    return {
        AdjustClutch = function( self, Clutch, _, CrewMod, Brake )
            self.Capacity, self.Multiplier, self.CrewMod, self.Brake = Clutch.Capacity, Clutch.Multiplier, CrewMod, Brake
        end,
        AdjustBrake = function( self, Brake ) self.Brake = Brake end,
        AddReaction = function( self ) self.Reacted = true end,
    }
end

-- An engine's crank on a shaft body, or on none for an engine that doesn't work
local function Crank( EntTbl, Shaft )
    local Train  = { ReactOnChassis = function( self, Entity ) self.ReactedAt = Entity end }
    local Entity = { GetTable = function() return EntTbl end }

    return Drivetrain.Adapters.Direct.New( Entity, Shaft, Train ), Train, Entity
end

local function Couple( Direct, Shaft, Target, Sign )
    local Clutch = Drivetrain.Clutch.New( Shaft, Drivetrain.Body.New( 1 ), 0, 1, 0 )

    Direct:AddLink( Clutch, { Side = 0 }, Target, Sign )

    return Clutch
end

return {
    groupName = "ACF.Mobility.Drivetrain Direct",

    cases = {
        {
            name = "A crank turns its wheel one to one, the way the link counts it, with nothing between to slip",
            func = function()
                local Shaft  = Drivetrain.Body.New( 1 )
                local Direct = Crank( { DriverCrewMod = 0.8, Brake = 0 }, Shaft )
                local Target = Wheel()
                local Clutch = Couple( Direct, Shaft, Target, -1 )

                Clutch.Multiplier = 0.5 -- As its wheel left it last tick

                Direct:PreStep()

                expect( Direct:GetSideBody( 0 ) ).to.equal( Shaft )
                expect( Clutch.Ratio ).to.equal( -1 )
                expect( Target.Capacity ).to.equal( math.huge )
                expect( Target.Multiplier ).to.equal( 1 )
                expect( Target.CrewMod ).to.equal( 0.8 )
            end
        },

        {
            name = "Its brake reaches the wheels it turns and those it only brakes, unless it is disabled",
            func = function()
                local Shaft  = Drivetrain.Body.New( 1 )
                local EntTbl = { DriverCrewMod = 1, Brake = 50 }
                local Direct = Crank( EntTbl, Shaft )
                local Driven = Wheel()
                local Braked = Wheel()

                Couple( Direct, Shaft, Driven, 1 )
                Direct:AddBrake( Braked )
                Direct:PreStep()

                expect( Driven.Brake ).to.equal( 50 )
                expect( Braked.Brake ).to.equal( 50 )

                EntTbl.Disabled = true

                Direct:PreStep()

                expect( Driven.Brake ).to.equal( 0 )
                expect( Braked.Brake ).to.equal( 0 )
            end
        },

        {
            name = "An engine that doesn't work has no shaft to turn its wheels with",
            func = function()
                expect( Crank( { DriverCrewMod = 1, Brake = 0 } ):GetSideBody( 0 ) ).to.equal( nil )
            end
        },

        {
            name = "What its wheels took goes on the chassis where the engine sits",
            func = function()
                local Shaft                 = Drivetrain.Body.New( 1 )
                local Direct, Train, Entity = Crank( { DriverCrewMod = 1, Brake = 0 }, Shaft )
                local Target                = Wheel()

                Couple( Direct, Shaft, Target, 1 )
                Direct:PostStep()

                expect( Target.Reacted ).to.equal( true )
                expect( Train.ReactedAt ).to.equal( Entity )
            end
        },
    }
}
