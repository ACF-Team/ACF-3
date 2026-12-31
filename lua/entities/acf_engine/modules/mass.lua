local ACF         = ACF
local ENTITY      = FindMetaTable("Entity")
local Contraption = ACF.Contraption
local Round       = math.Round

hook.Add("cfw.contraption.entityAdded", "ACF_Engine_ContraptionChecks", function(Contraption, Ent)
	if Ent:GetClass() == "acf_engine" then
		if Contraption.Engines then
			Contraption.Engines[Ent] = true
		else
			Contraption.Engines = {[Ent] = true}
		end

		Contraption.HasEngines   = true
		Contraption.TotalEngines = (Contraption.TotalEngines or 0) + 1
	end
end)

hook.Add("cfw.contraption.entityRemoved", "ACF_Engine_ContraptionChecks", function(Contraption, Ent)
	if Ent:GetClass() == "acf_engine" then
		if Contraption.Engines then
			Contraption.Engines[Ent] = nil
		end

		if IsValid(Ent) then ACF.Hints.Set(Ent, "engine_weak", false) end -- The baseplate it leaves sets it

		Contraption.HasEngines   = next(Contraption.Engines) and true or nil
		Contraption.TotalEngines = Contraption.HasEngines and 0 or table.Count(Contraption.Engines)
	end
end)

--- Stores its contraption's mass count, which every engine on it shares.
--- @param PhysMass number # kg the vehicle moves itself
--- @param TotalMass number # kg
--- @param Ratio number? # Overrides PhysMass / TotalMass
function ENT:SetMassRatio(PhysMass, TotalMass, Ratio)
	local SelfTbl = ENTITY.GetTable(self)

	SelfTbl.MassRatio = Ratio or PhysMass / TotalMass

	TotalMass = Round(TotalMass, 2)
	PhysMass  = Round(PhysMass, 2)

	if SelfTbl.LastTotalMass ~= TotalMass then
		SelfTbl.LastTotalMass = TotalMass
		WireLib.TriggerOutput(self, "Mass", TotalMass)
	end
	if SelfTbl.LastPhysMass ~= PhysMass then
		SelfTbl.LastPhysMass = PhysMass
		WireLib.TriggerOutput(self, "Physical Mass", PhysMass)
	end
end

--- Counts its contraption's mass now, for every engine on it.
function ENT:CalcMassRatio()
	Contraption.CalcMassRatio(self)
end
