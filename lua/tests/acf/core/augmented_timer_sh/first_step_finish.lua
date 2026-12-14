local Ent = { IsValid = function() return true end }

-- Queues timer.Simple calls instead of scheduling them; stubs only last for the case that creates them
local function QueueTimers( State )
    State.Queue = {}
    State.Delays = {}

    stub( timer, "Simple" ).with( function( Delay, Callback )
        State.Queue[#State.Queue + 1] = Callback
        State.Delays[#State.Delays + 1] = Delay
    end )

    State.RunQueue = function()
        local Queue = State.Queue
        State.Queue = {}

        for _, Callback in ipairs( Queue ) do Callback() end
    end
end

return {
    groupName = "ACF.AugmentedTimer first step",

    cases = {
        {
            name = "A timer due within a tick does not finish inside its own creation",
            func = function( State )
                QueueTimers( State )

                local Finishes = 0

                ACF.ProgressTimer( Ent, function() return 1 end, function() Finishes = Finishes + 1 end,
                    { MinTime = 1, MaxTime = 3, Progress = 0, Goal = 0.001 } )

                expect( Finishes ).to.equal( 0 )

                State.RunQueue()

                expect( Finishes ).to.equal( 1 )
            end
        },

        {
            name = "A finish that starts the next timer runs once per step instead of recursing",
            func = function( State )
                QueueTimers( State )

                local Finishes = 0
                local Start

                Start = function()
                    ACF.ProgressTimer( Ent, function() return 1 end, function()
                        Finishes = Finishes + 1
                        Start()
                    end, { MinTime = 1, MaxTime = 3, Progress = 0, Goal = 0.001 } )
                end

                Start()

                for Step = 1, 5 do
                    State.RunQueue()

                    expect( Finishes ).to.equal( Step )
                end
            end
        },

        {
            name = "A timer longer than a tick still waits for its time",
            func = function( State )
                QueueTimers( State )

                local Finishes = 0

                ACF.ProgressTimer( Ent, function() return 1 end, function() Finishes = Finishes + 1 end,
                    { MinTime = 1, MaxTime = 3, Progress = 0, Goal = 2 } )

                expect( Finishes ).to.equal( 0 )
                expect( #State.Delays ).to.equal( 1 )
                expect( State.Delays[1] >= 1 ).to.beTrue()
            end
        },
    }
}
