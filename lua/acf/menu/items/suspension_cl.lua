local ACF = ACF

function ACF.CreateSuspensionToolMenu(Panel)
    local Menu = ACF.InitMenuBase(Panel, "SuspensionToolMenu", "acf_reload_suspension_menu")

    -- Handles recreating the menu, useful if you change elements.
    if not IsValid(Menu) then
        Menu = vgui.Create("ACF_Panel")
        Menu.Panel = Panel

        Panel:AddItem(Menu)

        ACF.ArmorMenu = Menu
    else
        Menu:ClearAll()
    end

    local Reload = Menu:AddButton("#acf.menu.suspension.reload_menu")
    Reload:SetTooltip("#acf.menu.suspension.you_can_also_type_acf")
    function Reload:DoClickInternal()
        RunConsoleCommand("acf_reload_suspension_menu")
    end

    ACF.CreateSuspensionToolMenuHeadless(Menu)
end

--- Creates/recreates the menu for this tool
function ACF.CreateSuspensionToolMenuHeadless(Menu)
    Menu:AddTitle("#acf.menu.suspension.acf_suspension_tool")
    Menu:AddLabel("#acf.menu.suspension.this_tool_helps_create_constraints")
    Menu:AddLabel("#acf.menu.suspension.you_can_hover_over_any")
    Menu:AddLabel("#acf.menu.suspension.this_tool_is_mostly_stable")

    local GeneralSettings = Menu:AddCollapsible("#acf.menu.suspension.general_settings", true)

    local MakeSpherical = GeneralSettings:AddCheckBox("#acf.menu.suspension.make_spherical", "acf_sus_tool_makespherical")
    MakeSpherical:SetTooltip("#acf.menu.suspension.if_checked_makespherical_is_applied")

    local DisableCollisions = GeneralSettings:AddCheckBox("#acf.menu.suspension.disable_collisions", "acf_sus_tool_disablecollisions")
    DisableCollisions:SetTooltip("#acf.menu.suspension.if_checked_the_wheels_will")

    local DoubleSocket = GeneralSettings:AddCheckBox("#acf.menu.suspension.double_socket", "acf_sus_tool_doublesocket")
    DoubleSocket:SetTooltip("#acf.menu.suspension.if_checked_adds_an_additional")

    -- Spring related
    local SpringType = GeneralSettings:AddComboBox()
    SpringType:SetName("Spring Type")
    SpringType:AddChoice(language.GetPhrase("acf.menu.suspension.spring_type_rigid_none"), 1)
    SpringType:AddChoice(language.GetPhrase("acf.menu.suspension.spring_type_hydraulic"), 2)
    SpringType:AddChoice(language.GetPhrase("acf.menu.suspension.spring_type_elastic"), 3)

    local SpringGeneral = GeneralSettings:AddCollapsible("#acf.menu.suspension.general_spring_settings", true)

    -- Generate spring specific settings
    function SpringType:OnSelect(_, _, Data)
        GetConVar("acf_sus_tool_springtype"):SetInt(Data)
        SpringGeneral:ClearAll()
        if Data ~= 1 then
            local SpringSpecific = SpringGeneral:AddCollapsible("#acf.menu.suspension.specific_spring_settings", true)
            if Data == 2 then
                -- Hydraulic Specific
                local InOutSpeedMul = SpringSpecific:AddSlider("#acf.menu.suspension.in_out_speed_multiplier", 4, 120)
                InOutSpeedMul:SetConVar("acf_sus_tool_inoutspeedmul")
                InOutSpeedMul:SetTooltip("#acf.menu.suspension.how_fast_it_changes_the")
            elseif Data == 3 then
                -- Elastic Specific
                local Elasticity = SpringSpecific:AddSlider("#acf.menu.suspension.elasticity", 0, 4000)
                Elasticity:SetConVar("acf_sus_tool_elasticity")
                Elasticity:SetTooltip("#acf.menu.suspension.stiffness_of_the_elastic_the")

                local Dampening = SpringSpecific:AddSlider("#acf.menu.suspension.damping", 0, 50)
                Dampening:SetConVar("acf_sus_tool_damping")
                Dampening:SetTooltip("#acf.menu.suspension.how_much_energy_the_elastic")

                local RelativeDampening = SpringSpecific:AddSlider("#acf.menu.suspension.relative_damping", 0, 1, 2)
                RelativeDampening:SetConVar("acf_sus_tool_relativedamping")
                RelativeDampening:SetTooltip("#acf.menu.suspension.the_amount_of_energy_the")
            end

            local SpringX = SpringGeneral:AddSlider("#acf.menu.suspension.spring_x", -100, 100, 2)
            SpringX:SetConVar("acf_sus_tool_springx")

            local SpringY = SpringGeneral:AddSlider("#acf.menu.suspension.spring_y", -100, 100, 2)
            SpringY:SetConVar("acf_sus_tool_springy")

            local SpringZ = SpringGeneral:AddSlider("#acf.menu.suspension.spring_z", -100, 100, 2)
            SpringZ:SetConVar("acf_sus_tool_springz")

            -- Arm related
            local ArmType = SpringGeneral:AddComboBox()
            ArmType:AddChoice(language.GetPhrase("acf.menu.suspension.arm_type_forward_lever"), 1)
            ArmType:AddChoice(language.GetPhrase("acf.menu.suspension.arm_type_sideways_lever"), 2)
            ArmType:AddChoice(language.GetPhrase("acf.menu.suspension.arm_type_fork"), 3)

            function ArmType:OnSelect(_, _, Data)
                GetConVar("acf_sus_tool_armtype"):SetInt(Data)
            end

            ArmType:ChooseOptionID(GetConVar("acf_sus_tool_armtype"):GetInt())

            local ArmX = SpringGeneral:AddSlider("#acf.menu.suspension.arm_x", -100, 100, 2)
            ArmX:SetConVar("acf_sus_tool_armx")

            local ArmY = SpringGeneral:AddSlider("#acf.menu.suspension.arm_y", -100, 100, 2)
            ArmY:SetConVar("acf_sus_tool_army")

            local ArmZ = SpringGeneral:AddSlider("#acf.menu.suspension.arm_z", -100, 100, 2)
            ArmZ:SetConVar("acf_sus_tool_armz")

            local LimiterLength = SpringGeneral:AddSlider("#acf.menu.suspension.limiter_length", 0, 100, 2)
            LimiterLength:SetConVar("acf_sus_tool_limiterlength")
            LimiterLength:SetTooltip("#acf.menu.suspension.limits_the_distance_the_wheel")
        end
    end

    SpringType:ChooseOptionID(GetConVar("acf_sus_tool_springtype"):GetInt())

    local Create = Menu:AddButton("#acf.menu.suspension.create_drivetrain")
    Create:SetTooltip("#acf.menu.suspension.creates_a_new_drivetrain_with")

    function Create:DoClickInternal()
        net.Start("ACF_Sus_Tool")
        net.WriteString("Create")
        net.SendToServer()
    end

    local Clear = Menu:AddButton("#acf.menu.suspension.clear_drivetrain")
    Clear:SetTooltip("#acf.menu.suspension.clears_all_constraints_on_selected")

    function Clear:DoClickInternal()
        net.Start("ACF_Sus_Tool")
        net.WriteString("Clear")
        net.SendToServer()
    end

    local SettingsVisual = Menu:AddCollapsible("#acf.menu.suspension.visual_settings", true)
    SettingsVisual:AddCheckBox("#acf.menu.suspension.show_wheel_info", "acf_sus_tool_showwheelinfo")
    SettingsVisual:AddCheckBox("#acf.menu.suspension.show_arms_info", "acf_sus_tool_showarminfo")
    SettingsVisual:AddCheckBox("#acf.menu.suspension.show_springs_info", "acf_sus_tool_showspringinfo")

    local InstructionsGeneral = Menu:AddCollapsible("#acf.menu.suspension.instructions", true)
    InstructionsGeneral:AddLabel("#acf.menu.suspension.1_select_the_baseplate_with")
    InstructionsGeneral:AddLabel("#acf.menu.suspension.2_select_all_the_wheels")
    InstructionsGeneral:AddLabel("#acf.menu.suspension.3_optional_selecting_a_new")
    InstructionsGeneral:AddLabel("#acf.menu.suspension.4_optional_for_hydraulic_suspension")
    InstructionsGeneral:AddLabel("#acf.menu.suspension.optional_if_applicable_press_the")
    InstructionsGeneral:AddLabel("#acf.menu.suspension.optional_if_applicable_press_the_more")
end