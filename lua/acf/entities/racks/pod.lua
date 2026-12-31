local ACF   = ACF
local PITCH = 1.12 -- Distance between tubes in calibers
local POKE  = 0.5 -- How far noses stick out of the front in calibers

ACF.Classes.DefineClass("ACF.Racks.Pod", "ACF.Racks.BaseRack", function(CLASS)
	CLASS.Name           = "Pod"
	CLASS.Description    = "#acf.descs.racks.pod"
	CLASS.EntType        = "Pod"
	CLASS.Limit          = 32
	CLASS.MassScale      = 6e-4
	CLASS.ProtectMissile = true
	CLASS.HideMissile    = true -- Clients draw what's in the tubes

	function CLASS:CanHoldCaliber(Caliber)
		if Caliber == self.Caliber then return true end

		return false, ("Only %smm missiles fit the tubes of this pod"):format(self.Caliber)
	end

	function CLASS:GetMounts(Caliber, _, Count)
		local Mounts = {}
		local Pitch  = Caliber * PITCH * ACF.MmToInch
		local Front  = Caliber * POKE * ACF.MmToInch

		for Index, Spot in ipairs(ACF.Launchers.PackTubes(Count)) do
			Mounts[Index] = { Position = Vector(Front, Spot.X * Pitch, Spot.Y * Pitch) }
		end

		return Mounts
	end

	function CLASS:BuildRack(Caliber, Length, Count)
		local Add           = ACF.Projectiles.AddPiece
		local Pod           = ACF.GeoPrim.New("Group")
		local Diameter      = Caliber * 0.1
		local Pitch         = Diameter * PITCH
		local Spots, Radius = ACF.Launchers.PackTubes(Count)
		local Outer         = (Radius + 0.5) * Pitch + Diameter * 0.04
		local Band          = math.min(Diameter * 0.4, Length * 0.06)

		Add(Pod, 0, "Olive", "Cylinder", { Radius = Outer, Height = Length })

		for _, Offset in ipairs({ Length * 0.02, Length * 0.98 - Band }) do
			Add(Pod, Offset, "Grey", "Cylinder", { Radius = Outer * 1.015, Height = Band }):SetNoHull()
		end

		-- The mouths of the tubes, on top of both ends
		for _, Spot in ipairs(Spots) do
			for _, Offset in ipairs({ -0.1, Length }) do
				Add(Pod, Offset, "Dark", "Cylinder", { Radius = Diameter * 0.5, Height = 0.1 }):SetPlace(Spot.X * Pitch, Spot.Y * Pitch):SetNoHull()
			end
		end

		return Pod
	end
end)
