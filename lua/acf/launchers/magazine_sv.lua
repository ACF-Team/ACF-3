local Launchers = ACF.Launchers

-- Rounds a weapon holds in firing order, the next one to fire first. Once in here they no longer need the crate they came from.
-- Each round is a table shared by all of its kind:
--   BulletData -> The weapon's own copy, fired and drawn from the weapon
--   Source     -> The crate's data it was copied from, what goes back into a crate
--   Ammo       -> The ammo type instance it was made from, which fires it

local Magazine = {}
Magazine.__index = Magazine

function Launchers.CreateMagazine()
	return setmetatable({ Rounds = {} }, Magazine)
end

function Magazine:Count()
	return #self.Rounds
end

function Magazine:Add(Round)
	self.Rounds[#self.Rounds + 1] = Round
end

--- The round that will be fired next, nil if there are none left
function Magazine:Peek()
	return self.Rounds[1]
end

--- Removes the round that will be fired next and returns it
function Magazine:Take()
	return table.remove(self.Rounds, 1)
end

--- Whether any round of this kind is left
function Magazine:Holds(Round)
	return table.HasValue(self.Rounds, Round)
end

--- Removes every round, returned as a list of { Round, Count } per kind in firing order
function Magazine:Clear()
	local Groups  = {}
	local ByRound = {}

	for _, Round in ipairs(self.Rounds) do
		local Group = ByRound[Round]

		if not Group then
			Group = { Round = Round, Count = 0 }

			ByRound[Round]      = Group
			Groups[#Groups + 1] = Group
		end

		Group.Count = Group.Count + 1
	end

	self.Rounds = {}

	return Groups
end
