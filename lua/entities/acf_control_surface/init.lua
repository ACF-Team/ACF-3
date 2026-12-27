AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF = ACF

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.control_surface)
end

function ENT:ACF_PostUpdateEntityData()
	ACF.DressAircraftPart(self, ACF.AircraftModels.control_surface)
	self:SetSize(Vector(self:ACF_GetUserVar("Chord"), self:ACF_GetUserVar("Span"), self:ACF_GetUserVar("Thickness")))
	self:SetNW2Float("ACF_DeflectionRate", self:ACF_GetUserVar("Rate"))
	self:SetNW2Float("ACF_Hinge", self:ACF_GetUserVar("Hinge"))
	self:SetTargetDeflection(self.ACF_WantedDeflection or 0)
end

--- Moves toward Degrees, held inside the surface's limits
function ENT:SetTargetDeflection(Degrees)
	self.ACF_WantedDeflection = Degrees

	-- Finish the step toward the old target first
	self:GetDeflection()
	self:SetNW2Float("ACF_TargetDeflection", math.Clamp(Degrees, -self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")))
end

ACF.AddInputAction("acf_control_surface", "Deflection", function(Entity, Value)
	Entity:SetTargetDeflection(Value)
end)

function ENT:Think()
	local Deflection = self:GetDeflection()

	if Deflection ~= self.ACF_OutputDeflection then
		self.ACF_OutputDeflection = Deflection

		WireLib.TriggerOutput(self, "Deflection", Deflection)
		self:UpdateOverlay()
	end

	self:NextThink(CurTime() + 0.1)

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Deflection", math.Round(self:GetDeflection(), 1), " deg")
	State:AddKeyValue("Limits", ("%s up, %s down"):format(self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")))
	State:AddNumber("Rate", self:ACF_GetUserVar("Rate"), " deg/s")
end
