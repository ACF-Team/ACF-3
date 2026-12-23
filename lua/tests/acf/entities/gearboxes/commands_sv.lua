local Classes = ACF.Classes

-- Stands in for a gearbox entity. Runs the entity's own commands and notes each input they set
local function Gearbox( ClassName, DualClutch, Gears )
    local Object = { DualClutch = DualClutch, Gears = Gears or { 1, -1 }, Inputs = {}, Sent = 0 }

    Object.GearCount = #Object.Gears
    Object.ClassData = Classes.GetTypeByName( ClassName )

    function Object:TriggerInput( Name, Value )
        self.Inputs[Name] = Value
        self.Sent = self.Sent + 1
    end

    return setmetatable( Object, { __index = scripted_ents.GetStored( "acf_gearbox" ).t } )
end

local TRANSFER = "ACF.Gearboxes.Transfer"
local DOUBLE   = "ACF.Gearboxes.DoubleDiff"

local NONE, LEFT, RIGHT, BOTH = {}, { [0] = true }, { [1] = true }, { [0] = true, [1] = true }

return {
    groupName = "ACF.Gearboxes commands",

    cases = {
        {
            name = "Steers by braking and declutching the inner output",
            func = function()
                local Box = Gearbox( TRANSFER, true )

                Box:Steer( LEFT, 500 )

                expect( Box.Inputs["Left Brake"] ).to.equal( 500 )
                expect( Box.Inputs["Left Clutch"] ).to.equal( 1 )
                expect( Box.Inputs["Right Brake"] ).to.equal( 0 )
                expect( Box.Inputs["Right Clutch"] ).to.equal( 0 )
            end
        },
        {
            name = "Steers with its single inputs without dual clutch",
            func = function()
                local Box = Gearbox( TRANSFER, false )

                Box:Steer( RIGHT, 500 )

                expect( Box.Inputs.Brake ).to.equal( 500 )
                expect( Box.Inputs.Clutch ).to.equal( 1 )
                expect( Box.Inputs["Right Brake"] ).to.beNil()
            end
        },
        {
            name = "Drives every output again once none is on the inside",
            func = function()
                local Box = Gearbox( TRANSFER, false )

                Box:Brake( 500, BOTH )
                Box:Steer( NONE, 500 )

                expect( Box.Inputs.Brake ).to.equal( 0 )
                expect( Box.Inputs.Clutch ).to.equal( 0 )
            end
        },
        {
            name = "Brakes both sides and declutches only the outputs given",
            func = function()
                local Box = Gearbox( TRANSFER, true )

                Box:Brake( 500, RIGHT )

                expect( Box.Inputs["Left Brake"] ).to.equal( 500 )
                expect( Box.Inputs["Right Brake"] ).to.equal( 500 )
                expect( Box.Inputs["Left Clutch"] ).to.equal( 0 )
                expect( Box.Inputs["Right Clutch"] ).to.equal( 1 )
            end
        },
        {
            name = "A double differential given a rate steers with it instead of its brakes",
            func = function()
                local Box = Gearbox( DOUBLE, true )

                Box:Steer( LEFT, 500, 0.5 )

                expect( Box.Inputs["Steer Rate"] ).to.equal( -0.5 )
                expect( Box.Inputs["Left Brake"] ).to.equal( 0 )
                expect( Box.Inputs["Left Clutch"] ).to.equal( 0 )

                Box:Steer( RIGHT, 500, 0.5 )

                expect( Box.Inputs["Steer Rate"] ).to.equal( 0.5 )
            end
        },
        {
            name = "A double differential steers with its brakes without a rate",
            func = function()
                local Box = Gearbox( DOUBLE, true )

                Box:Steer( LEFT, 500 )

                expect( Box.Inputs["Steer Rate"] ).to.equal( 0 )
                expect( Box.Inputs["Left Brake"] ).to.equal( 500 )
            end
        },
        {
            name = "A double differential stops steering as it brakes",
            func = function()
                local Box = Gearbox( DOUBLE, true )

                Box:Steer( LEFT, 500, 1 )
                Box:Brake( 500, BOTH )

                expect( Box.Inputs["Steer Rate"] ).to.equal( 0 )
            end
        },
        {
            name = "Goes backward in its reverse gear, whichever that is",
            func = function()
                local Box = Gearbox( TRANSFER, false, { 1, 0.5, -1 } )

                Box:SetDirection( -1 )
                expect( Box.Inputs.Gear ).to.equal( 3 )

                Box:SetDirection( 0 )
                expect( Box.Inputs.Gear ).to.equal( 0 )

                Box:SetDirection( 1 )
                expect( Box.Inputs.Gear ).to.equal( 1 )
            end
        },
        {
            name = "Goes forward when told to reverse without a reverse gear",
            func = function()
                local Box = Gearbox( TRANSFER, false, { 1, 0.5 } )

                Box:SetDirection( -1 )

                expect( Box.Inputs.Gear ).to.equal( 1 )
            end
        },
        {
            name = "Repeats a command only once forgotten",
            func = function()
                local Box = Gearbox( TRANSFER, true )

                Box:SetDirection( 1 )
                Box:SetDirection( 1 )
                expect( Box.Sent ).to.equal( 1 )

                Box:ForgetCommands()
                Box:SetDirection( 1 )
                expect( Box.Sent ).to.equal( 2 )
            end
        },
    }
}
