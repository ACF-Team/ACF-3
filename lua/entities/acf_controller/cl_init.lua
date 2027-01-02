DEFINE_BASECLASS("acf_base_simple")

include("shared.lua")

-- Boilerplate
function ENT:Initialize(...)
	BaseClass.Initialize(self, ...)
end

function ENT:Draw(...)
	BaseClass.Draw(self, ...)
end

-- Note: Since this file is sent to each client, locals are unique to each player...
-- This is similar to doing entity.value or self.value, but for the client itself.
local State = {
	MyController = nil,
	MyFilter = nil,
}

local ActivationCallbacks = {}
local function RegisterClientModule(OnActivated)
	if OnActivated then ActivationCallbacks[#ActivationCallbacks + 1] = OnActivated end
end

RegisterClientModule(include("modules_cl/overlay.lua")(State))
RegisterClientModule(include("modules_cl/camera.lua")(State))
RegisterClientModule(include("modules_cl/hud.lua")(State))
RegisterClientModule(include("modules_cl/flight_hud.lua")(State))
RegisterClientModule(include("modules_cl/weapons_hud.lua")(State))
RegisterClientModule(include("modules_cl/ccip_hud.lua")(State))
RegisterClientModule(include("modules_cl/diagnostics.lua")(State))
RegisterClientModule(include("modules_sh/binds_sh.lua")(State))

-- Maintain a record of links to the entity from the server
net.Receive("ACF_Controller_Links", function()
	local EntIndex1 = net.ReadUInt(MAX_EDICT_BITS)
	local EntIndex2 = net.ReadUInt(MAX_EDICT_BITS)
	local Linked = net.ReadBool()

	local Ent = Entity(EntIndex1)
	Ent.Targets = Ent.Targets or {}

	if Ent.Targets == nil then return end
	if Linked then Ent.Targets[EntIndex2] = true else Ent.Targets[EntIndex2] = nil end
end)

-- Keep a record of the controller we are currently in, from the server
local function SetActive(EntIndex, Activated, Tries)
	local Ent = Entity(EntIndex)

	-- The controller can reach us a moment after we're put in its seat
	if not IsValid(Ent) then
		if not Activated then
			State.MyController = nil
		elseif Tries > 0 then
			timer.Create("ACF_Controller_Activate", 0.1, 1, function() SetActive(EntIndex, Activated, Tries - 1) end)
		end

		return
	end

	State.MyController = Activated and Ent or nil
	if Activated then
		for _, OnActivated in ipairs(ActivationCallbacks) do OnActivated(LocalPlayer()) end
	end
end

net.Receive("ACF_Controller_Active", function()
	local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
	local Activated = net.ReadBool()

	timer.Remove("ACF_Controller_Activate")
	SetActive(EntIndex, Activated, 30)
end)
