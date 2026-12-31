local Launchers = ACF.Launchers

-- How rounds get from a weapon's crates to its breech. Every feed has:
--   TakeNext(Weapon)     -> BulletData  The next round to load, nil if there is none left
--   GetShotsLeft(Weapon) -> number      Rounds the weapon can fire before it has to stop and reload
--   Return(Weapon)                      Puts the rounds the weapon holds back into its crates
-- A weapon has to have:
--   Magazine                            What it holds, see magazine_sv.lua
--   FindSupplyCrate()      -> Crate     Crate to take the next round from, nil if there is none
--   FindReturnCrate(Round) -> Crate     Crate to put a round back in, nil if there is none

local Magazine = {}
local Belt     = {}

--- @param IsBelted boolean? Whether rounds come straight from the crates one by one, instead of a magazine at a time
function Launchers.GetFeed(IsBelted)
	return IsBelted and Belt or Magazine
end

do -- MARK: Magazine
	-- Without a magazine size the weapon holds a single round
	local function Fill(Weapon)
		local Rounds = Weapon.Magazine

		for _ = Rounds:Count() + 1, Weapon.MagSize or 1 do
			local Crate = Weapon:FindSupplyCrate()

			if not Crate then break end

			Rounds:Add(Launchers.OwnRound(Weapon, Crate, Crate:TakeRound(Weapon.MagSize ~= nil)))
		end
	end

	function Magazine.TakeNext(Weapon)
		if not Weapon.Magazine:Peek() then Fill(Weapon) end

		local Round = Weapon.Magazine:Peek()

		return Round and Round.BulletData
	end

	function Magazine.GetShotsLeft(Weapon)
		return Weapon.Magazine:Count()
	end

	-- The ones that don't fit are lost
	function Magazine.Return(Weapon)
		local Groups = Weapon.Magazine:Clear()

		for Index = #Groups, 1, -1 do -- The next round to fire goes last, as crates give out the last one returned first
			local Source = Groups[Index].Round.Source
			local Count  = Groups[Index].Count

			while Count > 0 do
				local Crate = Weapon:FindReturnCrate(Source)

				if not Crate then break end

				Count = Count - Crate:ReturnRounds(Source, Count)
			end
		end
	end
end

do -- MARK: Belt
	function Belt.TakeNext(Weapon)
		local Crate = Weapon:FindSupplyCrate()

		return Crate and (Crate:TakeRound(true)) or nil
	end

	function Belt.GetShotsLeft(Weapon)
		return Weapon.TotalAmmo
	end

	function Belt.Return() end
end
