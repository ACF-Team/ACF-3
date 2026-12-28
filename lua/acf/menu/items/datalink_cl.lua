-- Who receives what the local player's datalink radios know, kept on the player's computer and sent to each server joined
local ACF  = ACF
local Path = "acf/datalink_friends.txt"

-- Bots have no SteamID64 on the client
local function GetKey(Player)
	return Player:IsBot() and "BOT " .. Player:Nick() or Player:SteamID64()
end

local Friends = util.JSONToTable(file.Read(Path, "DATA") or "", false, true) or {} -- Key -> true

local function Send()
	local Keys = table.GetKeys(Friends)
	local Count = math.min(#Keys, 255)

	net.Start("ACF_Datalink_Friends")
	net.WriteUInt(Count, 8)

	for I = 1, Count do net.WriteString(Keys[I]) end

	net.SendToServer()
end

hook.Add("InitPostEntity", "ACF Datalink Friends", Send)

if IsValid(LocalPlayer()) then Send() end -- Reloaded in game

local function CreateMenu(Menu)
	Menu:AddTitle("#acf.menu.permissions.datalink_title")
	Menu:AddLabel("#acf.menu.permissions.datalink_desc")

	if GetGlobalBool("ACF_DatalinkOverridden") then
		Menu:AddLabel("#acf.menu.permissions.datalink_overridden"):SetTextColor(Color(200, 100, 0))
	end

	local Checks = {}

	for _, Target in player.Iterator() do
		if Target ~= LocalPlayer() then
			local Key = GetKey(Target)
			local Check = Menu:AddCheckBox(Target:Nick())

			Check:SetChecked(Friends[Key] or false)
			Checks[Key] = Check
		end
	end

	if not next(Checks) then
		Menu:AddLabel("#acf.menu.permissions.datalink_alone")
		return
	end

	local Apply = Menu:AddButton("#acf.menu.permissions.datalink_apply")

	function Apply:DoClickInternal()
		-- Players who aren't online keep their place on the list
		for Key, Check in pairs(Checks) do
			if IsValid(Check) then Friends[Key] = Check:GetChecked() or nil end
		end

		file.CreateDir("acf")
		file.Write(Path, util.TableToJSON(Friends))
		Send()
	end
end

ACF.Menu.RegisterPage({
	Category = "#acf.menu.permissions",
	Name     = "#acf.menu.permissions.datalink",
	Icon     = "transmit",
	Order    = 3,
	Build    = CreateMenu,
})
