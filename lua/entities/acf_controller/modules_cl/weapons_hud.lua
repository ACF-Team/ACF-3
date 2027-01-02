local Classes  = ACF.Classes
local DrawText = draw.DrawText
local max      = math.max

return function(State)
	local Modes     = { "SINGLE", "PAIR", "RIPPLE" }
	local WarnColor = Color(200, 0, 0)
	local White     = Color(255, 255, 255)
	local Dimmed    = Color(150, 150, 150)
	local Shade     = Color(0, 0, 0, 200)
	local Empty     = Color(255, 0, 0, 100)
	local Icons     = {}

	local function GetIcon(Ammo)
		if not Icons[Ammo] then
			local Class = Classes.GetSubtypeByName("ACF.Ammunition.BaseAmmo", Ammo)

			Icons[Ammo] = Material(Class and Class.SpawnIcon or "acf/icons/shell_ap.png")
		end

		return Icons[Ammo]
	end

	-- Enough of the name to tell them apart under a tile
	local function ShortName(Name)
		return Name:match("GBU%-%d+") or Name:match("%S+"):upper():sub(1, 8)
	end

	net.Receive("ACF_Controller_Weapons", function()
		local Entity  = net.ReadEntity()
		local Enabled = net.ReadBool()
		local List    = { Picked = net.ReadUInt(4) }

		for I = 1, net.ReadUInt(4) do
			local Name = net.ReadString()

			List[I] = {
				Name       = Name,
				Short      = ShortName(Name),
				Label      = Name:gsub(" Free Falling", ""):upper(),
				Icon       = GetIcon(net.ReadString()),
				Round      = net.ReadString(),
				Mode       = net.ReadUInt(2),
				Loaded     = net.ReadUInt(16),
				Total      = net.ReadUInt(16),
				Ready      = net.ReadBool(),
				NextFire   = net.ReadFloat(),
				ReloadTime = net.ReadFloat(),
			}
		end

		if IsValid(Entity) then Entity.FlightWeapons = Enabled and List or nil end
	end)

	--- The weapons to pick from, nil when the controller isn't flying or something else does the firing
	function State.GetFlightWeapons(Controller)
		return Controller.FlightWeapons and State.FlightAircraft(Controller) and Controller.FlightWeapons or nil
	end

	local function Send(Key)
		local Controller = State.MyController
		if not IsValid(Controller) or not State.GetFlightWeapons(Controller) then return end

		net.Start("ACF_Controller_Weapons")
		net.WriteUInt(Controller:EntIndex(), MAX_EDICT_BITS)
		net.WriteUInt(Key, 4)
		net.SendToServer()
	end

	--- Number keys pick a weapon. Returns whether they're ours
	function State.OnWeaponKey(Button)
		if not State.GetFlightWeapons(State.MyController) then return false end

		if Button >= KEY_1 and Button <= KEY_9 then Send(Button - KEY_1 + 1) end

		return true
	end

	hook.Add("ACF_ControllerBindChanged", "ACFControllerWeapons", function(ActionID, Down)
		if not Down then return end

		if ActionID == "NextWeapon" then
			Send(10)
		elseif ActionID == "WeaponMode" then
			Send(11)
		end
	end)

	--- A tile for each weapon where the ammo goes on a tank, and what's picked under the landing gear
	function State.DrawFlightWeapons(Controller, DrawTile, Col, Font, Scale)
		local List = State.GetFlightWeapons(Controller)
		if not List then return end

		local x, y = ScrW() / 2, ScrH() / 2
		local Top  = y - 246 * Scale

		for I, Weapon in ipairs(List) do
			local Left   = x + (I * 50 - 450) * Scale
			local Picked = I == List.Picked

			if Picked then
				surface.SetDrawColor(Col)
				surface.DrawOutlinedRect(Left - 2 * Scale, Top - 2 * Scale, 44 * Scale, 44 * Scale)
			end

			DrawTile(Weapon.Icon, Weapon.Loaded, Font, Left, Top, Scale, Picked and White or Dimmed, Col, Weapon.Loaded > 0 and Shade or Empty, I)
			DrawText(Weapon.Short, Font, Left + 20 * Scale, Top + 42 * Scale, Col, TEXT_ALIGN_CENTER)
		end

		local Right  = x + 260 * Scale
		local Line   = y + 156 * Scale -- the airbrakes go under it
		local Weapon = List[List.Picked]

		if not Weapon then
			DrawText(List[1] and "SAFE" or "NO WEAPONS", Font, Right, Line, Col, TEXT_ALIGN_LEFT)

			return
		end

		local Reserve = Weapon.Total > Weapon.Loaded and " / " .. Weapon.Total or ""

		local Name    = Weapon.Label .. "  " .. Weapon.Loaded .. Reserve

		DrawText(Name, Font, Right, Line, Col, TEXT_ALIGN_LEFT)

		local Mode = Modes[Weapon.Mode]

		surface.SetFont(Font)
		Right = Right + surface.GetTextSize(Name) + 12 * Scale

		-- Guns only say which ammo they're kept to
		if not Mode then
			if Weapon.Round ~= "" then DrawText(Weapon.Round, Font, Right, Line, Col, TEXT_ALIGN_LEFT) end

			return
		end

		local Status = "RDY"

		if not Weapon.Ready then
			local Left = max(Weapon.NextFire - CurTime(), 0)

			Status = Weapon.ReloadTime > 0 and Left > 0 and ("LOAD %d%%"):format(100 - math.min(Left / Weapon.ReloadTime, 1) * 100) or "EMPTY"
		end

		DrawText(Mode .. "  " .. Status, Font, Right, Line, Weapon.Ready and Col or WarnColor, TEXT_ALIGN_LEFT)
	end
end
