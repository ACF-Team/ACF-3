include("shared.lua")

local Controllers = ACF.Optics.Controllers or {} -- Controller -> true, for every optic controller on the client

ACF.Optics.Controllers = Controllers

function ENT:Initialize()
	Controllers[self] = true
end

function ENT:OnRemove()
	Controllers[self] = nil
end
