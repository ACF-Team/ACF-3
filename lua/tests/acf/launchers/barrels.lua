local function GetCannon() return ACF.Classes.GetTypeByName( "ACF.Guns.Cannon" ) end

local GUNS = {
    "ACF.Guns.Cannon", "ACF.Guns.ShortBarrelledCannon", "ACF.Guns.Howitzer",
    "ACF.Guns.Autocannon", "ACF.Guns.SemiautomaticCannon", "ACF.Guns.RotaryAutocannon",
    "ACF.Guns.Machinegun", "ACF.Guns.LightAutocannon",
    "ACF.Guns.GrenadeLauncher", "ACF.Guns.SmokeLauncher", "ACF.Guns.Mortar", "ACF.Guns.40mmFlareLauncher",
}

return {
    groupName = "ACF.Launchers.Barrels",

    cases = {
        {
            name = "Leaves weapons alone at the length of their model",
            func = function()
                for _, Name in ipairs( GUNS ) do
                    local Gun     = ACF.Classes.GetTypeByName( Name )
                    local Default = Gun()

                    expect( Default.BarrelLength ).to.equal( Gun.Barrel.Length )
                    expect( Default.BreechLength ).to.equal( 1 )
                    expect( ACF.Launchers.GetBreechCut( Gun, Default.BreechLength ) ).to.equal( 0 )

                    for _, Length in ipairs( { Gun.Barrel.Length, false } ) do
                        expect( ACF.Launchers.GetBarrelExtra( Gun, Length ) ).to.equal( 0 )
                        expect( ACF.Launchers.GetBarrelEfficiency( Gun, Length ) ).to.equal( 1 )
                        expect( ACF.Launchers.GetBarrelSpread( Gun, Length ) ).to.equal( Gun.Spread )
                        expect( ACF.Launchers.GetMass( Gun, Gun.CaliberLimits.Base, Length, Default.BreechLength ) ).to.equal( math.Round( Gun.Mass ) )
                    end
                end
            end
        },

        {
            name = "Longer barrels are faster and more accurate, but heavier and more expensive",
            func = function()
                local Launchers = ACF.Launchers
                local Cannon    = GetCannon()

                expect( Launchers.GetBarrelEfficiency( Cannon, 70 ) > Launchers.GetBarrelEfficiency( Cannon, 30 ) ).to.beTrue()
                expect( Launchers.GetBarrelSpread( Cannon, 70 ) < Launchers.GetBarrelSpread( Cannon, 30 ) ).to.beTrue()
                expect( Launchers.GetMass( Cannon, 100, 70 ) > Launchers.GetMass( Cannon, 100, 30 ) ).to.beTrue()
                expect( Launchers.GetCost( Cannon, 100, 70 ) > Launchers.GetCost( Cannon, 100, 30 ) ).to.beTrue()
            end
        },

        {
            name = "Only the barrel's hitbox changes, and it stays attached to the breech",
            func = function()
                local Cannon = GetCannon()
                local Stock  = ACF.Launchers.GetBarrelHitboxes( Cannon, 46, 1, 1 )
                local Long   = ACF.Launchers.GetBarrelHitboxes( Cannon, 70, 1, 1 )
                local Extra  = ACF.Launchers.GetBarrelExtra( Cannon, 70 )

                expect( Long.Breech.Scale ).to.equal( Stock.Breech.Scale )
                expect( math.Round( Long.Barrel.Scale.x - Stock.Barrel.Scale.x - Extra, 2 ) ).to.equal( 0 )
                expect( math.Round( ( Long.Barrel.Pos.x - Long.Barrel.Scale.x / 2 ) - ( Stock.Barrel.Pos.x - Stock.Barrel.Scale.x / 2 ), 2 ) ).to.equal( 0 )
            end
        },

        {
            name = "Breeches are as long as the round they're made for, within what the class allows",
            func = function()
                local Launchers = ACF.Launchers
                local Cannon    = GetCannon()
                local Longest   = Cannon.Round.MaxLength

                expect( Launchers.GetBreechLength( Cannon, 100, Longest ) ).to.equal( 1 )
                expect( Launchers.GetBreechLength( Cannon, 100, 1 ) ).to.equal( 0.7 )
                expect( Launchers.GetMaxRoundLength( Cannon, 100, Launchers.GetBreechLength( Cannon, 100, 80.3 ) ) >= 80.3 ).to.beTrue()
                expect( Launchers.GetMass( Cannon, 100, 46, 0.8 ) < Cannon.Mass ).to.beTrue()
            end
        },

        {
            name = "Only rounds that fit the breech are accepted, a full one takes them all",
            func = function()
                local Launchers = ACF.Launchers
                local Cannon    = ACF.Classes.GetTypeByName( "ACF.Guns.Cannon" )()

                Cannon.Caliber      = 100
                Cannon.BreechLength = 1
                expect( ( Launchers.FitsBreech( Cannon, 1000 ) ) ).to.beTrue()

                Cannon.BreechLength = 0.8
                expect( ( Launchers.FitsBreech( Cannon, 76 ) ) ).to.beTrue()
                expect( ( Launchers.FitsBreech( Cannon, 77 ) ) ).to.beFalse()
            end
        },

        {
            name = "A shorter breech only moves the rear",
            func = function()
                local Launchers = ACF.Launchers
                local Cannon    = GetCannon()
                local Stock     = Launchers.GetBarrelHitboxes( Cannon, 46, 1, 1 )
                local Short     = Launchers.GetBarrelHitboxes( Cannon, 46, 0.8, 1 )
                local Cut       = Launchers.GetBreechCut( Cannon, 0.8 )

                expect( Short.Barrel.Pos ).to.equal( Stock.Barrel.Pos )
                expect( math.Round( Stock.Breech.Scale.x - Short.Breech.Scale.x - Cut, 2 ) ).to.equal( 0 )
            end
        },
    }
}
