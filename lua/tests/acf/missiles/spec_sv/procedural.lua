local MISSILE = "ACF.Missiles.Procedural.Missile"

local function Create( Data, Guidance, Ammo )
    return ACF.Missiles.CreateSpec( {
        Missile     = MISSILE,
        MissileData = Data,
        AmmoType    = "ACF.Ammunition.HE",
        Guidance    = { Type = "ACF.Missiles.Guidance." .. Guidance },
        Ammo        = Ammo,
    } )
end

local function GetBurnTime( Spec )
    local Round = Spec.Weapon.Round

    return Spec.BulletData.PropMass / ( Round.FuelConsumption * 0.001 * Round.Thrust )
end

return {
    groupName = "ACF.Missiles.Procedural",

    cases = {
        {
            name = "Guidance, warhead and motor add up to the length",
            func = function()
                local Data = Create( { Caliber = 127 }, "Infrared", { RoundLength = 200, PropellantScale = 0.5 } ).BulletData

                expect( Data.GuidanceLength + Data.ProjLength + Data.PropLength ).to.aboutEqual( 200, 0.05 )
            end
        },

        {
            name = "Guidance takes up less length in a wider missile",
            func = function()
                local Narrow = Create( { Caliber = 100 }, "Laser", { RoundLength = 200 } ).BulletData
                local Wide   = Create( { Caliber = 200 }, "Laser", { RoundLength = 200 } ).BulletData

                expect( Narrow.GuidanceLength ).to.aboutEqual( Wide.GuidanceLength * 4, 0.05 )
            end
        },

        {
            name = "Guidance that doesn't fit falls back to none",
            func = function()
                local Spec = Create( { Caliber = 60 }, "ActiveRadar", { RoundLength = 100 } )

                expect( ACF.Classes.GetTypeName( Spec.Guidance:GetType() ) ).to.equal( "ACF.Missiles.Guidance.Dumb" )
                expect( Spec.BulletData.GuidanceLength ).to.equal( 0 )
            end
        },

        {
            name = "Burn time trades thrust and leaves the speed alone",
            func = function()
                local Ammo  = { RoundLength = 200, PropellantScale = 0.5 }
                local Short = Create( { BurnTime = 1 }, "Dumb", Ammo )
                local Long  = Create( { BurnTime = 4 }, "Dumb", Ammo )

                expect( GetBurnTime( Short ) ).to.aboutEqual( 1, 0.001 )
                expect( GetBurnTime( Long ) ).to.aboutEqual( 4, 0.001 )
                expect( Short.BulletData.MuzzleVel ).to.aboutEqual( Long.BulletData.MuzzleVel, 0.001 )
            end
        },

        {
            name = "A missile without propellant has no speed of its own",
            func = function()
                local Spec = Create( {}, "Dumb", { RoundLength = 10, PropellantScale = 0 } )

                expect( Spec.BulletData.MuzzleVel ).to.equal( 0 )
            end
        },

        {
            name = "Fits racks by size",
            func = function()
                local Small = ACF.Classes.GetTypeByName( "ACF.Racks.Rail" )()
                local Pod   = ACF.Classes.GetTypeByName( "ACF.Racks.Pod" )()

                Small.Caliber, Small.Length = 125, 86
                Pod.Caliber, Pod.Length     = 70, 106

                expect( ACF.CanLinkRack( Small, Create( { Caliber = 100 }, "Dumb", { RoundLength = 80 } ).Weapon ) ).to.beTrue()
                expect( ACF.CanLinkRack( Small, Create( { Caliber = 100 }, "Dumb", { RoundLength = 200 } ).Weapon ) ).to.beFalse()
                expect( ACF.CanLinkRack( Pod, Create( { Caliber = 70 }, "Dumb", { RoundLength = 100 } ).Weapon ) ).to.beTrue()
                expect( ACF.CanLinkRack( Pod, Create( { Caliber = 60 }, "Dumb", { RoundLength = 100 } ).Weapon ) ).to.beFalse()
            end
        },

        {
            name = "Every design fits a rack and keeps its guidance",
            func = function()
                local Rack = ACF.Classes.GetTypeByName( "ACF.Racks.Rail" )()

                Rack.Caliber, Rack.Length = 500, 434

                for ID, Design in pairs( ACF.Missiles.Designs ) do
                    local Spec = ACF.Missiles.CreateSpec( { Missile = ID, AmmoType = Design.AmmoType, Guidance = Design.Guidance and { Type = Design.Guidance } } )

                    expect( ACF.CanLinkRack( Rack, Spec.Weapon ) ).to.beTrue()
                    expect( ACF.Classes.GetTypeName( Spec.Guidance:GetType() ) ).to.equal( Design.Guidance or "ACF.Missiles.Guidance.Dumb" )
                    expect( Spec.BulletData.MuzzleVel > 0 ).to.equal( Design.Propellant > 0 )
                end
            end
        },

        {
            name = "Crates of a named missile become custom missiles that keep their guidance and ammo type",
            func = function()
                local Entry = { Class = "acf_ammo", ACF_Version = 2026122901, ACF_UserData = {
                    Weapon   = { Type = "ACF.Missiles.AirToAir.AIM-9", Data = { Guidance = { Type = "ACF.Missiles.Guidance.SemiActiveRadar", Data = {} } } },
                    AmmoType = { Type = "ACF.Ammunition.HE", Data = { RoundLength = 100, PropRatio = 0.5, FillerRatio = 0.3 } },
                    Rounds   = { { Type = "ACF.Ammunition.HE", Data = { RoundLength = 100 } } },
                } }

                ACF.Entities.RunCompatPatches( "acf_ammo", Entry )

                local Data = Entry.ACF_UserData

                expect( Data.Weapon.Type ).to.equal( MISSILE )
                expect( Data.Weapon.Data.Caliber ).to.equal( 127 )
                expect( Data.Weapon.Data.Guidance.Type ).to.equal( "ACF.Missiles.Guidance.SemiActiveRadar" )
                expect( Data.AmmoType.Data.RoundLength ).to.equal( 289 )
                expect( Data.Rounds[1].Data.RoundLength ).to.equal( 289 )
                expect( Data.AmmoType.Data.FillerRatio ).to.equal( 0.3 )
            end
        },
    }
}
