local Classes = ACF.Classes

Classes.DefineClass("ACF.Missiles.BaseMissile", "ACF.Weapons.BaseWeapon", function(CLASS, BASE)
    CLASS.IsScalable 	= false

    MENU_FIELD("ACF.Missiles.Guidance", "Guidance",     {Title = "#acf.menu.fields.missiles.guidance", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.Missiles.Guidance.Dumb"})
    MENU_FIELD("ACF.Missiles.Fuze",     "Fuze",         {Title = "#acf.menu.fields.missiles.fuze", OnlyAllowSubtypes = true, InstantiateTypeForDefault = "ACF.Missiles.Fuze.Contact"})

    function CLASS.__inherited(NewClass)
        if not NewClass.Entity then
            NewClass.Entity = "acf_rack"
        end

        if NewClass.LimitConVar then
            Classes.AddSboxLimit(NewClass.LimitConVar)
        end
    end

    --- Whether a rack can hold it, with a message if it can't
    function CLASS:FitsRack(Rack)
        if self.Racks and self.Racks[Classes.GetTypeName(Rack:GetType())] then return true end

        return false, (self.ID or "These") .. " rounds are not compatible with " .. Rack.Name .. "!"
    end

    --- Length and width of the whole missile in inches
    function CLASS:GetBodySize()
        return self.Round.ActualLength, self.Round.ActualWidth
    end

    --- Runs each time the round changes, for missiles that depend on it
    --- @param Data table The bullet data
    function CLASS:UpdateStats() end

    function CLASS:WeaponEquals(Other)
        if not BASE.WeaponEquals(self, Other) then return false end
        -- We may need these later?
        -- Racks are kind abnormal compared to guns so i think this will be checked differently
        -- if not self.Guidance:GuidanceEquals(Other.Guidance) then return false end
        -- if not self.Fuze:FuzeEquals(Other.Guidance) then return false end
        return true;
    end
end)
