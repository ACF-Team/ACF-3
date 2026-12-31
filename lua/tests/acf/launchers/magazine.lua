local A, B = { Name = "A" }, { Name = "B" }

local function Filled( ... )
    local Magazine = ACF.Launchers.CreateMagazine()

    for _, Round in ipairs( { ... } ) do Magazine:Add( Round ) end

    return Magazine
end

return {
    groupName = "ACF.Launchers.Magazine",

    cases = {
        {
            name = "Gives out rounds in the order they were added",
            func = function()
                local Magazine = Filled( A, B )

                expect( Magazine:Peek() ).to.equal( A )
                expect( Magazine:Take() ).to.equal( A )
                expect( Magazine:Take() ).to.equal( B )
                expect( Magazine:Count() ).to.equal( 0 )
            end
        },

        {
            name = "Has nothing to give out when empty",
            func = function()
                local Magazine = Filled()

                expect( Magazine:Peek() ).to.beNil()
                expect( Magazine:Take() ).to.beNil()
            end
        },

        {
            name = "Knows which kinds of rounds are left",
            func = function()
                local Magazine = Filled( A, B )

                Magazine:Take()

                expect( Magazine:Holds( A ) ).to.beFalse()
                expect( Magazine:Holds( B ) ).to.beTrue()
            end
        },

        {
            name = "Clears into one group per kind, the next to fire first",
            func = function()
                local Magazine = Filled( B, A, B )
                local Groups   = Magazine:Clear()

                expect( Magazine:Count() ).to.equal( 0 )
                expect( #Groups ).to.equal( 2 )
                expect( Groups[1].Round ).to.equal( B )
                expect( Groups[1].Count ).to.equal( 2 )
                expect( Groups[2].Round ).to.equal( A )
                expect( Groups[2].Count ).to.equal( 1 )
            end
        },
    }
}
