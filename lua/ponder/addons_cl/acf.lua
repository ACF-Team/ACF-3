Ponder.API.RegisterAddon("acf", {
    Name = "acf.storyboards.addon",
    ModelIcon = "models/engines/inline5s.mdl",
    Description = "acf.storyboards.addon.desc"
})

-- NOTE TO CRAFT/anyone wondering why we define these here:
--     Ponder can load categories at this point; the categories_cl folder is meant to just make it more extendable (say, ACF missiles adds its own things)

Ponder.API.RegisterAddonCategory("acf", "tankbasics", {
    Name = "acf.ponder.category.tankbasics.name",
    Order = 100,
    ModelIcon = "models/hunter/plates/plate025x025.mdl",
    Description = "acf.ponder.category.tankbasics.desc"
})

Ponder.API.RegisterAddonCategory("acf", "tankextras", {
    Name = "acf.ponder.category.tankextras.name",
    Order = 99,
    ModelIcon = "models/hunter/plates/plate025x025.mdl",
    Description = "acf.ponder.category.tankextras.desc"
})

Ponder.API.RegisterAddonCategory("acf", "carbasics", {
    Name = "acf.ponder.category.carbasics.name",
    Order = 98,
    ModelIcon = "models/xeon133/offroad/off-road-40.mdl",
    Description = "acf.ponder.category.carbasics.desc"
})

-- Ponder.API.RegisterAddonCategory("acf", "missilesbasics", {
--     Name = "Missiles Basics",
--     Order = 97,
--     ModelIcon = "models/missiles/at3.mdl",
--     Description = "Learn about the missiles addon."
-- })

ACF.PonderModelCaches = {
    -- Import tank skeleton
    -- (Baseplate: 2x5, Engine: V12L, Gearbox: Transaxial L, Main Gun: 125mmC, RWS Gun: 20mmMG)
    TankSkeleton = {
        {Name = "Base", IdentifyAs = "#acf.ponder.identify.base", Model = "models/hunter/plates/plate2x5.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1.25, 1), },

        -- Engine area
        {Name = "Engine", IdentifyAs = "#acf.ponder.identify.engine", Model = "models/engines/v12l.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -84, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "Gearbox", IdentifyAs = "#acf.ponder.identify.gearbox", Model = "models/engines/transaxial_s.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, -144, 3), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", Scale = Vector(2, 2, 2)},
        {Name = "FuelTank1", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(36, -84, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "FuelTank2", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(-36, -84, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(6, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },

        -- Driver area
        {Name = "FuelTank3", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(36, 120, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(4, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "FuelTank4", IdentifyAs = "#acf.ponder.identify.fuel_tank", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, -90, 0), Position = Vector(-36, 120, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(4, 2, 2), Material = "models/props_canal/metalcrate001d", ParentTo = "Base", },
        {Name = "Driver", IdentifyAs = "#acf.ponder.identify.driver", Model = "models/chairs_playerstart/sitpose.mdl", Angles = Angle(0, 0, 30), Position = Vector(0, 144, 3), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "Base", },
        {Name = "AmmoCrate3", IdentifyAs = "#acf.ponder.identify.ammo_crate_125mmc_ap", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(24, 72, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(3, 3.5, 2), Material = "phoenix_storms/future_vents", ParentTo = "Base", },
        {Name = "AmmoCrate4", IdentifyAs = "#acf.ponder.identify.ammo_crate_125mmc_he", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(-24, 72, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(3, 3.5, 2), Material = "phoenix_storms/future_vents", ParentTo = "Base", },

        -- Wheels
        {Name = "LWheel1", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, -144, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "LWheel2", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, -48, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "LWheel3", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, 48, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "LWheel4", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(72, 144, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "RWheel1", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, -144, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "RWheel2", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, -48, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "RWheel3", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, 48, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "RWheel4", IdentifyAs = "#acf.ponder.identify.wheel", Model = "models/xeon133/offroad/off-road-40.mdl", Angles = Angle(0, 0, 0), Position = Vector(-72, 144, 0), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },

        -- Turret
        {Name = "TurretH", IdentifyAs = "#acf.ponder.identify.turret_ring", Model = "models/acf/core/t_ring.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 36), ComeFrom = Vector(0, 0, 50), ParentTo = "Base", },
        {Name = "TurretV", IdentifyAs = "#acf.ponder.identify.turret_trun", Model = "models/acf/core/t_trun.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 48, 18), ComeFrom = Vector(0, 0, 50), ParentTo = "TurretH", },
        {Name = "AmmoCrate1", IdentifyAs = "#acf.ponder.identify.ammo_crate_125mmc_ap", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(24, -72, 24), ComeFrom = Vector(0, 0, 50), Scale = Vector(4, 4, 2), Material = "phoenix_storms/future_vents", ParentTo = "TurretH", },
        {Name = "AmmoCrate2", IdentifyAs = "#acf.ponder.identify.ammo_crate_125mmc_he", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(-24, -72, 24), ComeFrom = Vector(0, 0, 50), Scale = Vector(4, 4, 2), Material = "phoenix_storms/future_vents", ParentTo = "TurretH", },

        -- Turret Electronics
        {Name = "BallComp", IdentifyAs = "#acf.ponder.identify.ballistic_computer", Model = "models/acf/core/t_computer.mdl", Angles = Angle(0, 0, 0), Position = Vector(-36, 36, 12), ComeFrom = Vector(0, 0, 50), ParentTo = "TurretH", },
        {Name = "Gyro", IdentifyAs = "#acf.ponder.identify.two_axis_gyro", Model = "models/acf/core/t_gyro.mdl", Angles = Angle(0, 0, 0), Position = Vector(-24, 42, 9), ComeFrom = Vector(0, 0, 50), ParentTo = "TurretH", },
        {Name = "MotorH", IdentifyAs = "#acf.ponder.identify.turret_ring_motor", Model = "models/acf/core/t_drive_e.mdl", Angles = Angle(0, 0, 0), Position = Vector(-36, -36, 15), ComeFrom = Vector(0, 0, 50), Scale = Vector(1.5, 1.5, 1.5), ParentTo = "TurretH", },
        {Name = "MotorV", IdentifyAs = "#acf.ponder.identify.turret_trun_motor", Model = "models/acf/core/t_drive_e.mdl", Angles = Angle(90, 0, 0), Position = Vector(36, 48, 18), ComeFrom = Vector(0, 0, 50), Scale = Vector(1.5, 1.5, 1.5), ParentTo = "TurretH", },

        -- Turret crew
        {Name = "Gun", IdentifyAs = "#acf.ponder.identify.125mm_cannon", Model = "models/tankgun_new/tankgun_100mm.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 50), Scale = Vector(125 / 100, 125 / 100, 125 / 100), ParentTo = "TurretV", },
        {Name = "Gunner", IdentifyAs = "#acf.ponder.identify.gunner", Model = "models/chairs_playerstart/sitpose.mdl", Angles = Angle(0, 0, 0), Position = Vector(-24, 18, -33), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "TurretH", },
        {Name = "Commander", IdentifyAs = "#acf.ponder.identify.gunner", Model = "models/chairs_playerstart/sitpose.mdl", Angles = Angle(0, 0, 0), Position = Vector(24, 18, -33), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "TurretH", },
        {Name = "Loader", IdentifyAs = "#acf.ponder.identify.loader", Model = "models/chairs_playerstart/standingpose.mdl", Angles = Angle(0, 45, 0), Position = Vector(20, -20, -33), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "TurretH", },
        {Name = "Loader2", IdentifyAs = "#acf.ponder.identify.loader_extra", Model = "models/chairs_playerstart/standingpose.mdl", Angles = Angle(0, -45, 0), Position = Vector(-20, -20, -33), ComeFrom = Vector(0, 0, 50), Material = "sprops/sprops_grid_12x12", ParentTo = "TurretH", },

        -- RWS
        {Name = "TurretH2", IdentifyAs = "#acf.ponder.identify.turret_ring_rws", Model = "models/holograms/cylinder.mdl", Angles = Angle(0, 0, 0), Position = Vector(30, 30, 36), ComeFrom = Vector(0, 0, 50), Scale = Vector(3 / 12, 3 / 12, 1), ParentTo = "TurretH", },
        {Name = "TurretV2", IdentifyAs = "#acf.ponder.identify.turret_trun_rws", Model = "models/acf/core/t_trun.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 0, 12), ComeFrom = Vector(0, 0, 50), Scale = Vector(0.15, 0.15, 0.15), ParentTo = "TurretH2", },
        {Name = "Gun2", IdentifyAs = "#acf.ponder.identify.12_7mm_machineg_gun", Model = "models/machinegun/machinegun_20mm.mdl", Angles = Angle(0, 0, 0), Position = Vector(0, 0, 0), ComeFrom = Vector(0, 0, 0), Scale = Vector(12.7 / 20, 12.7 / 20, 12.7 / 20), ParentTo = "TurretV2", },
        {Name = "AmmoCrate5", IdentifyAs = "#acf.ponder.identify.ammo_crate_12_7mmmg", Model = "models/holograms/hq_rcube.mdl", Angles = Angle(0, 90, 0), Position = Vector(0, 0, -12), ComeFrom = Vector(0, 0, 50), Scale = Vector(1, 1, 1), Material = "phoenix_storms/future_vents", ParentTo = "TurretH2", },
    }
}

-- Storyboards load after this file, so their translations are marked once everything is in
timer.Simple(0, function()
    for UUID, Storyboard in pairs(Ponder.API.RegisteredStoryboards) do
        if UUID:StartsWith("acf.") then
            for _, Lang in ipairs({"de", "es-ES", "fr", "ru", "uk", "zh-CN"}) do Storyboard:MarkLanguageAsSupported(Lang) end
        end
    end
end)
