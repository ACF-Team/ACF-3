AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Damage = ACF.Damage

local InchToMeter = 0.0254
local Swallowed   = 0.3 -- share of the damage an intake takes that goes on into its engines

function ENT:ACF_PreSpawn(_, _, _, Data)
	local Shape = ACF.IntakeShapes[Data and Data.Shape or "Round"] or ACF.IntakeShapes.Round

	self:SetScaledModel(Shape.Model)
	self:SetMaterial("phoenix_storms/metalset_1-2")
end

function ENT:ACF_PostUpdateEntityData()
	local Name  = self:ACF_GetUserVar("Shape")
	local Shape = ACF.IntakeShapes[Name] or ACF.IntakeShapes.Round
	local W, H, T = self:ACF_GetUserVar("Width"), self:ACF_GetUserVar("Height"), self:ACF_GetUserVar("Thickness")

	if self:GetModel() ~= Shape.Model then self:SetScaledModel(Shape.Model) end

	-- The opening faces up
	self:SetSize(Vector(W, H, T))

	self.IntakeArea = Shape.Area * W * H * InchToMeter * InchToMeter

	-- The jets it feeds live in the user data, so a dupe links them again
	if not self:ACF_GetUserVar("Engines") then self:ACF_SetUserVar("Engines", {}) end
	self.Engines = self:ACF_GetUserVar("Engines")
end

--- How much is left of it, 0 to 1. A bent lip loses some of the air
function ENT:HealthShare()
	local EntACF = self.ACF
	if not EntACF or not EntACF.MaxHealth or EntACF.MaxHealth <= 0 then return 1 end

	return math.max(EntACF.Health / EntACF.MaxHealth, 0)
end

-- Fragments that go in the front go on into the engine
function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	local Before = self.ACF and self.ACF.Health or 0
	local HitRes = Damage.doPropDamage(self, DmgResult, DmgInfo)
	local Taken  = math.max(Before - (self.ACF and self.ACF.Health or 0), 0)

	if Taken > 0 then
		for Engine in pairs(self.Engines) do
			if IsValid(Engine) and Engine.IngestDamage then Engine:IngestDamage(Taken * Swallowed) end
		end
	end

	WireLib.TriggerOutput(self, "Health", self:HealthShare())
	self:UpdateOverlay()

	return HitRes
end

ACF.RegisterClassLink("acf_intake", "acf_jet", function(Intake, Jet)
	if Intake.Engines[Jet] then return false, "This intake already feeds this engine!" end

	Intake.Engines[Jet] = true
	Jet.Intakes = Jet.Intakes or {}
	Jet.Intakes[Intake] = true

	Intake:UpdateOverlay()
	Jet:UpdateOverlay()

	return true, "Intake linked successfully."
end)

ACF.RegisterClassUnlink("acf_intake", "acf_jet", function(Intake, Jet)
	if not Intake.Engines[Jet] then return false, "This intake doesn't feed this engine!" end

	Intake.Engines[Jet] = nil
	if Jet.Intakes then Jet.Intakes[Intake] = nil end

	Intake:UpdateOverlay()
	Jet:UpdateOverlay()

	return true, "Intake unlinked successfully."
end)

function ENT:OnRemove(IsFullUpdate)
	if IsFullUpdate then return end

	for Engine in pairs(self.Engines or {}) do
		if IsValid(Engine) and Engine.Intakes then Engine.Intakes[self] = nil end
	end
end

function ENT:GetCost()
	return 1
end

function ENT:ACF_UpdateOverlayState(State)
	local Feeds = table.Count(self.Engines or {})

	State:AddNumber("Opening", math.Round((self.IntakeArea or 0) * 10000), " cm2")
	State:AddKeyValue("Feeds", Feeds == 1 and "1 engine" or Feeds .. " engines")

	if Feeds == 0 then State:AddWarning("Not linked to an engine") end
end
