-- These are new class names -> pre-autoregister + class rework names.
-- They exist for some parts of user-land (mostly Starfall/E2 bindings, but also some AIO HUD elements)

local ACF = ACF

local LegacyClassNames = {
    -- Ammunition (ammo types)
    ["ACF.Ammunition.AP"]     = "AP",
    ["ACF.Ammunition.APCR"]   = "APCR",
    ["ACF.Ammunition.APDS"]   = "APDS",
    ["ACF.Ammunition.APFSDS"] = "APFSDS",
    ["ACF.Ammunition.APHE"]   = "APHE",
    ["ACF.Ammunition.FL"]     = "FL",
    ["ACF.Ammunition.FLR"]    = "FLR",
    ["ACF.Ammunition.GLATGM"] = "GLATGM",
    ["ACF.Ammunition.HE"]     = "HE",
    ["ACF.Ammunition.HEAT"]   = "HEAT",
    ["ACF.Ammunition.HEATFS"] = "HEATFS",
    ["ACF.Ammunition.HP"]     = "HP",
    ["ACF.Ammunition.SM"]     = "SM",

    -- Guns (weapons)
    ["ACF.Guns.40mmFlareLauncher"]    = "40mmFGL",
    ["ACF.Guns.Autocannon"]           = "AC",
    ["ACF.Guns.Cannon"]               = "C",
    ["ACF.Guns.FlareLauncher"]        = "FGL",
    ["ACF.Guns.GrenadeLauncher"]      = "GL",
    ["ACF.Guns.Howitzer"]             = "HW",
    ["ACF.Guns.LightAutocannon"]      = "LAC",
    ["ACF.Guns.Machinegun"]           = "MG",
    ["ACF.Guns.Mortar"]               = "MO",
    ["ACF.Guns.RotaryAutocannon"]     = "RAC",
    ["ACF.Guns.SemiautomaticCannon"]  = "SA",
    ["ACF.Guns.ShortBarrelledCannon"] = "SC",
    ["ACF.Guns.SmokeLauncher"]        = "SL",

    -- Engines
    ["ACF.Engines.0.25-I1"]                     = "0.25-I1",
    ["ACF.Engines.0.5-I1"]                      = "0.5-I1",
    ["ACF.Engines.0.6-V2"]                      = "0.6-V2",
    ["ACF.Engines.0.8L-I2"]                     = "0.8L-I2",
    ["ACF.Engines.0.9L-I2"]                     = "0.9L-I2",
    ["ACF.Engines.1.0L-I4"]                     = "1.0L-I4",
    ["ACF.Engines.1.1-I3"]                      = "1.1-I3",
    ["ACF.Engines.1.2-I3"]                      = "1.2-I3",
    ["ACF.Engines.1.2-V2"]                      = "1.2-V2",
    ["ACF.Engines.1.3-I1"]                      = "1.3-I1",
    ["ACF.Engines.1.3L-R"]                      = "1.3L-R",
    ["ACF.Engines.1.4-B4"]                      = "1.4-B4",
    ["ACF.Engines.1.5-I4"]                      = "1.5-I4",
    ["ACF.Engines.1.6-I4"]                      = "1.6-I4",
    ["ACF.Engines.1.8L-V4"]                     = "1.8L-V4",
    ["ACF.Engines.1.9L-I4"]                     = "1.9L-I4",
    ["ACF.Engines.1.9L-V4"]                     = "1.9L-V4",
    ["ACF.Engines.10.0-I2"]                     = "10.0-I2",
    ["ACF.Engines.11.0-I3"]                     = "11.0-I3",
    ["ACF.Engines.11.0-R7"]                     = "11.0-R7",
    ["ACF.Engines.12.0-V6"]                     = "12.0-V6",
    ["ACF.Engines.13.0-V12"]                    = "13.0-V12",
    ["ACF.Engines.13.5-I3"]                     = "13.5-I3",
    ["ACF.Engines.14.5-B6"]                     = "14.5-B6",
    ["ACF.Engines.15.0-I4"]                     = "15.0-I4",
    ["ACF.Engines.15.0-V6"]                     = "15.0-V6",
    ["ACF.Engines.15.8-B6"]                     = "15.8-B6",
    ["ACF.Engines.16.0-I4"]                     = "16.0-I4",
    ["ACF.Engines.17.2-I6"]                     = "17.2-I6",
    ["ACF.Engines.18.0-V8"]                     = "18.0-V8",
    ["ACF.Engines.19.0-V8"]                     = "19.0-V8",
    ["ACF.Engines.2.0L-R"]                      = "2.0L-R",
    ["ACF.Engines.2.1-B4"]                      = "2.1-B4",
    ["ACF.Engines.2.2-I6"]                      = "2.2-I6",
    ["ACF.Engines.2.3-I5"]                      = "2.3-I5",
    ["ACF.Engines.2.4-B4"]                      = "2.4-B4",
    ["ACF.Engines.2.4-V2"]                      = "2.4-V2",
    ["ACF.Engines.2.4L-V6"]                     = "2.4L-V6",
    ["ACF.Engines.2.6L-Wankel"]                 = "2.6L-Wankel",
    ["ACF.Engines.2.8-B6"]                      = "2.8-B6",
    ["ACF.Engines.2.8-I3"]                      = "2.8-I3",
    ["ACF.Engines.2.9-I5"]                      = "2.9-I5",
    ["ACF.Engines.2.9-V8"]                      = "2.9-V8",
    ["ACF.Engines.20.0-I6"]                     = "20.0-I6",
    ["ACF.Engines.21.0-V12"]                    = "21.0-V12",
    ["ACF.Engines.22.0-V10"]                    = "22.0-V10",
    ["ACF.Engines.23.0-V12"]                    = "23.0-V12",
    ["ACF.Engines.24.0-R7"]                     = "24.0-R7",
    ["ACF.Engines.3.0-I6"]                      = "3.0-I6",
    ["ACF.Engines.3.0-V12"]                     = "3.0-V12",
    ["ACF.Engines.3.1-I4"]                      = "3.1-I4",
    ["ACF.Engines.3.2-B4"]                      = "3.2-B4",
    ["ACF.Engines.3.3L-V4"]                     = "3.3L-V4",
    ["ACF.Engines.3.4-I3"]                      = "3.4-I3",
    ["ACF.Engines.3.6-V6"]                      = "3.6-V6",
    ["ACF.Engines.3.7-I4"]                      = "3.7-I4",
    ["ACF.Engines.3.8-I6"]                      = "3.8-I6",
    ["ACF.Engines.3.8-R7"]                      = "3.8-R7",
    ["ACF.Engines.3.9-I5"]                      = "3.9-I5",
    ["ACF.Engines.4.0-V12"]                     = "4.0-V12",
    ["ACF.Engines.4.1-I5"]                      = "4.1-I5",
    ["ACF.Engines.4.3-V10"]                     = "4.3-V10",
    ["ACF.Engines.4.5-V8"]                      = "4.5-V8",
    ["ACF.Engines.4.6-V12"]                     = "4.6-V12",
    ["ACF.Engines.4.8-I6"]                      = "4.8-I6",
    ["ACF.Engines.5.0-B6"]                      = "5.0-B6",
    ["ACF.Engines.5.2-V6"]                      = "5.2-V6",
    ["ACF.Engines.5.3-V10"]                     = "5.3-V10",
    ["ACF.Engines.5.7-V8"]                      = "5.7-V8",
    ["ACF.Engines.6.2-V6"]                      = "6.2-V6",
    ["ACF.Engines.6.5-I6"]                      = "6.5-I6",
    ["ACF.Engines.7.0-V12"]                     = "7.0-V12",
    ["ACF.Engines.7.2-V8"]                      = "7.2-V8",
    ["ACF.Engines.7.8-V8"]                      = "7.8-V8",
    ["ACF.Engines.8.0-R7"]                      = "8.0-R7",
    ["ACF.Engines.8.0-V10"]                     = "8.0-V10",
    ["ACF.Engines.8.3-B6"]                      = "8.3-B6",
    ["ACF.Engines.9.0-V8"]                      = "9.0-V8",
    ["ACF.Engines.9.2-V12"]                     = "9.2-V12",
    ["ACF.Engines.900cc-R"]                     = "900cc-R",
    ["ACF.Engines.B4"]                          = "B4",
    ["ACF.Engines.B6"]                          = "B6",
    ["ACF.Engines.EL"]                          = "EL",
    ["ACF.Engines.EL-S"]                        = "EL-S",
    ["ACF.Engines.Electric-Large"]              = "Electric-Large",
    ["ACF.Engines.Electric-Large-NoBatt"]       = "Electric-Large-NoBatt",
    ["ACF.Engines.Electric-Medium"]             = "Electric-Medium",
    ["ACF.Engines.Electric-Medium-NoBatt"]      = "Electric-Medium-NoBatt",
    ["ACF.Engines.Electric-Small"]              = "Electric-Small",
    ["ACF.Engines.Electric-Small-NoBatt"]       = "Electric-Small-NoBatt",
    ["ACF.Engines.Electric-Tiny-NoBatt"]        = "Electric-Tiny-NoBatt",
    ["ACF.Engines.GGT"]                         = "GGT",
    ["ACF.Engines.GT"]                          = "GT",
    ["ACF.Engines.I1"]                          = "I1",
    ["ACF.Engines.I2"]                          = "I2",
    ["ACF.Engines.I3"]                          = "I3",
    ["ACF.Engines.I4"]                          = "I4",
    ["ACF.Engines.I5"]                          = "I5",
    ["ACF.Engines.I6"]                          = "I6",
    ["ACF.Engines.R"]                           = "R",
    ["ACF.Engines.R7"]                          = "R7",
    ["ACF.Engines.SP"]                          = "SP",
    ["ACF.Engines.Turbine-Ground-Large"]        = "Turbine-Ground-Large",
    ["ACF.Engines.Turbine-Ground-Medium"]       = "Turbine-Ground-Medium",
    ["ACF.Engines.Turbine-Ground-Small"]        = "Turbine-Ground-Small",
    ["ACF.Engines.Turbine-Large"]               = "Turbine-Large",
    ["ACF.Engines.Turbine-Large-Ground-Trans"]  = "Turbine-Large-Ground-Trans",
    ["ACF.Engines.Turbine-Large-Trans"]         = "Turbine-Large-Trans",
    ["ACF.Engines.Turbine-Medium"]              = "Turbine-Medium",
    ["ACF.Engines.Turbine-Medium-Ground-Trans"] = "Turbine-Medium-Ground-Trans",
    ["ACF.Engines.Turbine-Medium-Trans"]        = "Turbine-Medium-Trans",
    ["ACF.Engines.Turbine-Small"]               = "Turbine-Small",
    ["ACF.Engines.Turbine-Small-Ground-Trans"]  = "Turbine-Small-Ground-Trans",
    ["ACF.Engines.Turbine-Small-Trans"]         = "Turbine-Small-Trans",
    ["ACF.Engines.V10"]                         = "V10",
    ["ACF.Engines.V12"]                         = "V12",
    ["ACF.Engines.V2"]                          = "V2",
    ["ACF.Engines.V4"]                          = "V4",
    ["ACF.Engines.V6"]                          = "V6",
    ["ACF.Engines.V8"]                          = "V8",

    -- Engine types
    ["ACF.EngineTypes.Electric"]      = "Electric",
    ["ACF.EngineTypes.GenericDiesel"] = "GenericDiesel",
    ["ACF.EngineTypes.GenericPetrol"] = "GenericPetrol",
    ["ACF.EngineTypes.Radial"]        = "Radial",
    ["ACF.EngineTypes.Turbine"]       = "Turbine",
    ["ACF.EngineTypes.Wankel"]        = "Wankel",

    -- Fuel types
    ["ACF.FuelTypes.Diesel"]   = "Diesel",
    ["ACF.FuelTypes.Electric"] = "Electric",
    ["ACF.FuelTypes.Petrol"]   = "Petrol",

    -- Gearboxes
    ["ACF.Gearboxes.1Gear-L"]      = "1Gear-L",
    ["ACF.Gearboxes.1Gear-T"]      = "1Gear-T",
    ["ACF.Gearboxes.2Gear-L"]      = "2Gear-L",
    ["ACF.Gearboxes.2Gear-T"]      = "2Gear-T",
    ["ACF.Gearboxes.Auto"]         = "Auto",
    ["ACF.Gearboxes.Auto-L"]       = "Auto-L",
    ["ACF.Gearboxes.Auto-ST"]      = "Auto-ST",
    ["ACF.Gearboxes.Auto-T"]       = "Auto-T",
    ["ACF.Gearboxes.Clutch"]       = "Clutch",
    ["ACF.Gearboxes.Clutch-S"]     = "Clutch-S",
    ["ACF.Gearboxes.CVT"]          = "CVT",
    ["ACF.Gearboxes.CVT-L"]        = "CVT-L",
    ["ACF.Gearboxes.CVT-ST"]       = "CVT-ST",
    ["ACF.Gearboxes.CVT-T"]        = "CVT-T",
    ["ACF.Gearboxes.Differential"] = "Differential",
    ["ACF.Gearboxes.DoubleDiff"]   = "DoubleDiff",
    ["ACF.Gearboxes.DoubleDiff-T"] = "DoubleDiff-T",
    ["ACF.Gearboxes.Manual"]       = "Manual",
    ["ACF.Gearboxes.Manual-L"]     = "Manual-L",
    ["ACF.Gearboxes.Manual-ST"]    = "Manual-ST",
    ["ACF.Gearboxes.Manual-T"]     = "Manual-T",
    ["ACF.Gearboxes.Transfer"]     = "Transfer",

    -- Fuel/ammo container shapes
    ["ACF.ContainerShapes.Box"]      = "Box",
    ["ACF.ContainerShapes.Cylinder"] = "Cylinder",
    ["ACF.ContainerShapes.Sphere"]   = "Sphere",

    -- Baseplates
    ["ACF.Baseplates.Aircraft"]      = "Aircraft",
    ["ACF.Baseplates.GroundVehicle"] = "GroundVehicle",
    ["ACF.Baseplates.Recreational"]  = "Recreational",

    -- Components
    ["ACF.Components.Autoloader"]              = "AL",
    ["ACF.Components.GPSTransmitter"]          = "CPR-GPS",
    ["ACF.Components.GroundLoader"]            = "GND-LDR",
    ["ACF.Components.GuidanceComputer"]        = "GD-CPR",
    ["ACF.Components.Joystick"]                = "CPR-Joystick",
    ["ACF.Components.LaserGuidanceComputer"]   = "CPR-LSR",
    ["ACF.Components.OpticalGuidanceComputer"] = "CPR-OPT",
    ["ACF.Components.SupplyCrate"]             = "SP-RFL",
    ["ACF.Components.Waterjet"]                = "WTJ",

    -- Crew types
    ["ACF.CrewTypes.Commander"] = "Commander",
    ["ACF.CrewTypes.Driver"]    = "Driver",
    ["ACF.CrewTypes.Gunner"]    = "Gunner",
    ["ACF.CrewTypes.Loader"]    = "Loader",
    ["ACF.CrewTypes.Pilot"]     = "Pilot",

    -- Crew models
    ["ACF.CrewModels.Sitting"]        = "Sitting",
    ["ACF.CrewModels.SittingLarge"]   = "Sitting_Large",
    ["ACF.CrewModels.SittingMedium"]  = "Sitting_Medium",
    ["ACF.CrewModels.SittingSmall"]   = "Sitting_Small",
    ["ACF.CrewModels.Standing"]       = "Standing",
    ["ACF.CrewModels.StandingLarge"]  = "Standing_Large",
    ["ACF.CrewModels.StandingMedium"] = "Standing_Medium",
    ["ACF.CrewModels.StandingSmall"]  = "Standing_Small",

    -- Crew poses
    ["ACF.CrewPoses.SitCamera"]        = "sit_camera",
    ["ACF.CrewPoses.SitRollercoaster"] = "sit_rollercoaster",
    ["ACF.CrewPoses.WalkAll"]          = "walk_all",
    ["ACF.CrewPoses.WalkCamera"]       = "walk_camera",
    ["ACF.CrewPoses.WalkDual"]         = "walk_dual",

    -- Turrets
    ["ACF.Turrets.Computer"]          = "4-Computer",
    ["ACF.Turrets.Computer.Direct"]   = "DIR-BalComp",
    ["ACF.Turrets.Computer.Indirect"] = "IND-BalComp",
    ["ACF.Turrets.Drive"]             = "1-Turret",
    ["ACF.Turrets.Drive.Horizontal"]  = "Turret-H",
    ["ACF.Turrets.Drive.Vertical"]    = "Turret-V",
    ["ACF.Turrets.Gyro"]              = "3-Gyro",
    ["ACF.Turrets.Gyro.Dual"]         = "2-Gyro",
    ["ACF.Turrets.Gyro.Single"]       = "1-Gyro",
    ["ACF.Turrets.Motor"]             = "2-Motor",
    ["ACF.Turrets.Motor.Electric"]    = "Motor-ELC",
    ["ACF.Turrets.Motor.Hydraulic"]   = "Motor-HYD",

    -- Sensors
    -- Missile and targeting radars are one class set now, so each merged class reports its merged ID
    ["ACF.Sensors.Radar.Standard"]                   = "Radar",
    ["ACF.Sensors.Radar.Standard.LargeDirectional"]  = "LargeDIR",
    ["ACF.Sensors.Radar.Standard.LargeSpherical"]    = "LargeOMNI",
    ["ACF.Sensors.Radar.Standard.MediumDirectional"] = "MediumDIR",
    ["ACF.Sensors.Radar.Standard.MediumSpherical"]   = "MediumOMNI",
    ["ACF.Sensors.Radar.Standard.SmallDirectional"]  = "SmallDIR",
    ["ACF.Sensors.Radar.Standard.SmallSpherical"]    = "SmallOMNI",
    ["ACF.Sensors.Receiver.Warning"]                  = "WARN-Receiver",
    ["ACF.Sensors.Receiver.Warning.Laser"]            = "LAS-Receiver",
    ["ACF.Sensors.Receiver.Warning.Radar"]            = "RAD-Receiver",

    -- Countermeasures
    ["ACF.Countermeasures.Flare"] = "Flare",

    -- Piledrivers
    ["ACF.Piledrivers.Piledriver"] = "PD",

    -- Missiles - guidance types
    ["ACF.Missiles.Guidance.ActiveRadar"]     = "Active Radar",
    ["ACF.Missiles.Guidance.AntiMissile"]     = "Anti-missile",
    ["ACF.Missiles.Guidance.AntiRadiation"]   = "Anti-radiation",
    ["ACF.Missiles.Guidance.Dumb"]            = "Dumb",
    ["ACF.Missiles.Guidance.GPSGuided"]       = "GPS Guided",
    ["ACF.Missiles.Guidance.Infrared"]        = "Infrared",
    ["ACF.Missiles.Guidance.Laser"]           = "Laser",
    ["ACF.Missiles.Guidance.RadioMCLOS"]      = "Radio (MCLOS)",
    ["ACF.Missiles.Guidance.RadioSACLOS"]     = "Radio (SACLOS)",
    ["ACF.Missiles.Guidance.SemiActiveRadar"] = "Semi-Active Radar",
    ["ACF.Missiles.Guidance.WireMCLOS"]       = "Wire (MCLOS)",
    ["ACF.Missiles.Guidance.WireSACLOS"]      = "Wire (SACLOS)",

    -- Missiles - fuze types
    ["ACF.Missiles.Fuze.Altitude"] = "Altitude",
    ["ACF.Missiles.Fuze.Contact"]  = "Contact",
    ["ACF.Missiles.Fuze.Optical"]  = "Optical",
    ["ACF.Missiles.Fuze.Radio"]    = "Radio",
    ["ACF.Missiles.Fuze.Timed"]    = "Timed",
}

-- This will return one of the following:
-- 1. If the FQN was previously available as a different type in legacy, then the previous name is given.
-- 2. If the FQN is new before the class rework, it passes it to FullyQualifiedNameToUnqualifiedName, which
--    will return a legacy-style class name.
-- This should only be used in places like API functions for user code (starfall, E2) where we don't want
-- to break really old E2's. It can also be used (conservatively) in some HUD functions like AIO.
function ACF.GetLegacyStyleClassName(FQN)
    return LegacyClassNames[FQN] or ACF.Classes.FullyQualifiedNameToUnqualifiedName(FQN) or ""
end

function ACF.GetSubtypeByLegacyStyleName(BaseFQN, Name)
    local Classes = ACF.Classes
    local Class   = Classes.GetSubtypeByName(BaseFQN, Name)
    if Class then return Class end

    for _, FQN in ipairs(Classes.GetSubtypeFQNs(BaseFQN)) do
        if ACF.GetLegacyStyleClassName(FQN) == Name then
            return Classes.GetTypeByName(FQN)
        end
    end
end
