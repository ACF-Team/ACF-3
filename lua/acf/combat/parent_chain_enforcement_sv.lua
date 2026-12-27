-- Weapons and crew must be parented to a baseplate, optionally through turrets

local ParentChainObj = {acf_turret = true, acf_turret_rotator = true}

-- Walks the chain when asked instead of tracking it through CFW, which would mean checking it again for every part of a vehicle being parented
function ACF.IsParentChainStateOK(Entity)
    return IsValid(Entity:GetParent()) and ACF.CheckParentChain(Entity, ParentChainObj, "acf_baseplate")
end

-- Purpose: Hook into all lethals pre-fire, check valid parent state
hook.Add("ACF_PreFireWeapon", "ACF_PreventBadParentChain", function(Ent)
    if not ACF.LegalChecks or ACF.AllowArbitraryParents or ACF.IsParentChainStateOK(Ent) then return end

    ACF.Legality.Report(Ent, "parent_chain")

    return false
end)
