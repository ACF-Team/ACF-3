local function Create( Type, Data )
    local Rack = ACF.Classes.GetTypeByName( "ACF.Racks." .. Type )()

    for Key, Value in pairs( Data ) do Rack[Key] = Value end

    Rack:VerifyData()

    return Rack
end

return {
    groupName = "Procedural racks",

    cases = {
        {
            name = "Tubes never overlap and are packed as tight as they can be",
            func = function()
                for Count = 1, 32 do
                    local Spots = ACF.Launchers.PackTubes( Count )

                    expect( #Spots ).to.equal( Count )

                    for I = 1, Count do
                        for J = I + 1, Count do
                            local Distance = math.sqrt( ( Spots[I].X - Spots[J].X ) ^ 2 + ( Spots[I].Y - Spots[J].Y ) ^ 2 )

                            expect( Distance > 0.999 ).to.beTrue()
                        end
                    end
                end

                expect( select( 2, ACF.Launchers.PackTubes( 7 ) ) ).to.equal( 1 )
                expect( select( 2, ACF.Launchers.PackTubes( 19 ) ) ).to.equal( 2 )
            end
        },

        {
            name = "Each missile gets its own mount and the count follows the type's limit",
            func = function()
                expect( #Create( "Pod", { Count = 19 } ).MountPoints ).to.equal( 19 )
                expect( #Create( "Rail", { Count = 5 } ).MountPoints ).to.equal( 5 )
                expect( Create( "Rail", { Count = 32 } ).MagSize ).to.equal( ACF.Classes.GetTypeByName( "ACF.Racks.Rail" ).Limit )
            end
        },

        {
            name = "Standing rails hold missiles above them",
            func = function()
                expect( Create( "Rail", { Standing = true } ).MountPoints[1].Position.z > 0 ).to.beTrue()
                expect( Create( "Rail", { Standing = false } ).MountPoints[1].Position.z < 0 ).to.beTrue()
            end
        },

        {
            name = "Old racks keep their missiles where they were",
            func = function()
                for ID, Design in pairs( ACF.Launchers.RackDesigns ) do
                    local Entry = { Class = "acf_rack", ACF_UserData = { Rack = { Type = "ACF.Racks." .. ID, Data = {} } } }

                    ACF.Entities.RunCompatPatches( "acf_rack", Entry )

                    local Data   = Entry.ACF_UserData.Rack
                    local Rack   = Create( Design.Type, Data.Data )
                    local Middle = Vector()

                    for _, Mount in ipairs( Rack.MountPoints ) do Middle:Add( Mount.Position / Design.Count ) end

                    expect( Data.Type ).to.equal( "ACF.Racks." .. Design.Type )
                    expect( Middle:IsEqualTol( Design.Middle, 0.02 ) ).to.beTrue()
                end
            end
        },
    }
}
