local ACF         = ACF
local Classes     = ACF.Classes

Classes.DefineClass("ACF.Gearboxes.BaseGearbox", function(CLASS)
    CLASS.Sound         = "buttons/lever7.wav"
    CLASS.Efficiency    = 1 -- Share of the input torque left after internal losses
    CLASS.ShiftsItself  = false -- Whether its gearing changes without a gear input
    CLASS.CanLock       = false -- Whether its sides can be locked together
    CLASS.CanSteerSides = false -- Whether a Steer Rate input slows one side against the other
    CLASS.GearRatios    = { Min = 0.1, Max = 100 } -- What each gear can be, in turns of the input for each of the output
    CLASS.FinalRatios   = { Min = 0.1, Max = 100 } -- The same for its final drive

    --- The first gear that turns its outputs against gear 1, which is its forward. Nil without one.
    function CLASS:GetReverseGear(Gearbox)
        local Gears = Gearbox.Gears

        for Index = 2, Gearbox.GearCount do
            if (Gears[Index] or 0) * Gears[1] < 0 then return Index end
        end
    end

    function CLASS.__inherited(NewClass)
        if not NewClass.LimitConVar then
            NewClass.LimitConVar = {
                Name   = "_acf_gearbox",
                Amount = 24,
                Text   = "Maximum amount of ACF gearboxes a player can create."
            }
        end

        Classes.AddSboxLimit(NewClass.LimitConVar)
    end

    if SERVER then -- MARK: Drivetrain
        -- What a kind of gearbox does in its drivetrain. Adapter is what one build of the drivetrain holds for
        -- a gearbox: its input body, its links and anything OnBuilt adds.

        local abs = math.abs

        --- Called once per build, for a kind that needs more than its input body.
        function CLASS:OnBuilt() end

        --- In a plain gearbox both sides (0 left, 1 right) hang off its input.
        function CLASS:GetSideBody(Adapter)
            return Adapter.Input
        end

        --- A plain gearbox's gearing only changes by itself while a shift is in progress.
        function CLASS:UpdateGearing(_, Entity, EntTbl)
            if EntTbl.InGear then return end

            EntTbl.UpdateShift(Entity, EntTbl)
        end

        --- @param EntTbl table
        --- @return number # Ratio from its input to the outputs of the side asked for, 0 left or 1 right
        function CLASS:GetSideRatio(EntTbl)
            return EntTbl.GearRatio
        end

        --- All its outputs turn together, so estimates share its torque evenly between them.
        --- @param Gearbox entity
        --- @param Side number # 0 left, 1 right. One that drives something
        --- @return number # Share of its output torque that each thing it drives on that side gets
        function CLASS:GetOutputShare(Gearbox)
            return 1 / Gearbox:CountOutputs()
        end

        --- @param EntTbl table
        --- @param Index number
        --- @return number # Lowest ratio the gear may take
        --- @return number # Highest. They only differ where a gear varies by itself
        function CLASS:GetGearBounds(EntTbl, Index)
            local Gear = abs(EntTbl.Gears[Index] or 0)

            return Gear, Gear
        end

        function CLASS:SetLink(Adapter, Record, Operational, Rating, Efficiency)
            local EntTbl     = Adapter.EntTbl
            local Clutch     = Record.Clutch
            local Side       = Record.Link.Side
            local Engagement = Side == 0 and EntTbl.LClutch or EntTbl.RClutch

            Clutch.Ratio      = (Side == 0 and Adapter.LeftRatio or Adapter.RightRatio) * Record.Sign
            Clutch.Efficiency = Efficiency
            Clutch.Capacity   = Operational and Engagement * Rating or 0
        end

        --- Called every tick, once its links are set.
        function CLASS:PreStep() end

        --- @param Adapter table
        --- @param Reached table # Bodies a running engine reaches
        function CLASS:IsReached(Adapter, Reached)
            return Reached[Adapter.Input] == true
        end

        --- Impulse drawn from the input this tick, in the input's frame.
        function CLASS:GetDraw(Adapter)
            local Draw = 0

            for _, Record in ipairs(Adapter.Links) do Draw = Draw + Record.Clutch:GetDraw() end

            return Draw
        end

        function CLASS:PostStep() end

        do -- MARK: Commands
            local max      = math.max
            local BRAKES   = { Both = "Brake", Left = "Left Brake", Right = "Right Brake" }
            local CLUTCHES = { Both = "Clutch", Left = "Left Clutch", Right = "Right Clutch" }

            -- Without dual clutch it only has one input for both sides
            local function CommandSides(Gearbox, Inputs, Left, Right)
                if not Gearbox.DualClutch then return Gearbox:Command(Inputs.Both, max(Left, Right)) end

                Gearbox:Command(Inputs.Left, Left)
                Gearbox:Command(Inputs.Right, Right)
            end

            function CLASS:SetDirection(Gearbox, Direction)
                Gearbox:Command("Gear", Direction < 0 and self:GetReverseGear(Gearbox) or abs(Direction))
            end

            --- It steers by braking and declutching the inner outputs.
            function CLASS:Steer(Gearbox, Inner, Torque)
                CommandSides(Gearbox, BRAKES, Inner[0] and Torque or 0, Inner[1] and Torque or 0)
                CommandSides(Gearbox, CLUTCHES, Inner[0] and 1 or 0, Inner[1] and 1 or 0)
            end

            function CLASS:Brake(Gearbox, Torque, Declutched)
                CommandSides(Gearbox, BRAKES, Torque, Torque)
                CommandSides(Gearbox, CLUTCHES, Declutched[0] and 1 or 0, Declutched[1] and 1 or 0)
            end
        end

        --- Lines on the overlay for state only this kind has.
        function CLASS:WriteStateOverlay() end
    end
end)