local ACF         = ACF
local Classes     = ACF.Classes

Classes.DefineClass("ACF.Gearboxes.BaseGearbox", function(CLASS)
    CLASS.Sound = "buttons/lever7.wav"
    CLASS.DrivetrainAdapter = "Gearbox" -- Its entry in ACF.Mobility.Drivetrain.Adapters
    CLASS.Efficiency = 1 -- Share of the input torque left after internal losses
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
end)