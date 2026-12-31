local ACF     = ACF
local Classes = ACF.Classes

-- A rack made from its caliber, length and how many missiles it holds. Each type has:
--   Limit                        -> The most missiles it can hold
--   MassScale                    -> Its mass in kg per mm of caliber and cm of length, for each missile
--   CanHoldCaliber(Caliber)      -> Whether it takes missiles of a caliber in mm, with a message if it doesn't
--   GetSizes()                   -> Everything its shape depends on, as numbers
--   GetMounts(Sizes...)          -> List of { Position, Direction? } in inches, no direction means the missile is centered on it
--   BuildRack(Sizes...)          -> What it looks like, see ACF.Projectiles
Classes.DefineClass("ACF.Racks.BaseRack", function(CLASS)
	CLASS.EntType     = "Rack"
	CLASS.Year        = 1915
	CLASS.LimitConVar = {
		Name   = "_acf_rack",
		Amount = 12,
		Text   = "Maximum amount of ACF Racks a player can create."
	}
	CLASS.BreechConfigs = {
		Locations = {
			{ Name = "Rear", LPos = Vector(-1, 0, 0), LAng = Angle(0, 0, 0), Direction = 1 },
			{ Name = "Front", LPos = Vector(1, 0, 0), LAng = Angle(180, 0, 0), Direction = -1 },
		}
	}

	Classes.AddSboxLimit(CLASS.LimitConVar)

	MENU_FIELD("Number", "Caliber", { Title = "#acf.menu.caliber", Default = 100, Min = 40, Max = 500, Decimals = 2 }) -- in mm
	MENU_FIELD("Number", "Length", { Title = "#acf.menu.racks.length", Default = 150, Min = 6, Max = 434, Decimals = 1 }) -- in cm
	MENU_FIELD("Number", "Count", { Title = "#acf.menu.racks.count", Default = 1, Min = 1, Max = 32, Decimals = 0 })

	-- How far it is from the entity's origin. Only for old racks, whose origin could be anywhere on their model
	FIELD("Vector", "Offset", { Default = 0, DefaultFactory = function() return Vector() end, Min = -60, Max = 60, Decimals = 2 })

	function CLASS:VerifyData()
		self.Count = math.Clamp(self.Count, 1, self.Limit)

		self:UpdateStats()
	end

	--- Works out what follows from its fields
	function CLASS:UpdateStats()
		local Caliber, Length, Count = self.Caliber, self.Length, self.Count

		self.Name        = ("%sx %smm %s"):format(Count, Caliber, self:GetType().Name)
		self.MagSize     = Count
		self.Mass        = math.max(1, math.Round(self.MassScale * Caliber * Length * Count))
		self.Cost        = Count * math.Clamp(Caliber * Length / 12000, 0.6, 1.8) -- Small rockets come in numbers
		self.Spread      = math.min(1, (60 / Caliber) ^ 3) -- Heavy rockets are harder to knock off course
		self.MountPoints = ACF.Launchers.GetRackMounts(ACF.Launchers.GetRackPath(self))
	end

	--- Whether it can hold a missile, with a message if it can't
	function CLASS:CanHold(Weapon)
		local Length = Weapon:GetBodySize() * ACF.InchToCm

		if Length > self.Length + 0.05 then
			return false, ("Missiles can't be longer than %s cm to be loaded into this rack, these are %s cm"):format(self.Length, math.Round(Length, 1))
		end

		return self:CanHoldCaliber(Weapon.Caliber)
	end

	function CLASS:GetSizes()
		return self.Caliber, self.Length, self.Count
	end

	--- Key of what it looks like, see ACF.Projectiles
	function CLASS:GetShapeKey()
		return ACF.Projectiles.GetKey(self, "Rack", self:GetSizes())
	end
end)
