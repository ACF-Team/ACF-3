local ACF   = ACF
local PITCH = 1.2 -- Distance between missiles in calibers, leaves room for their folded fins

-- Sizes in cm that both the shape and the mounts depend on
local function GetLayout(Caliber, Count)
	local Diameter = Caliber * 0.1
	local Columns  = math.ceil(math.sqrt(Count))
	local Layout   = {
		Pitch     = Diameter * PITCH,
		RailWidth = math.max(Diameter * 0.15, 2),
		RailDepth = math.max(Diameter * 0.12, 1.5),
		BarDepth  = math.max(Diameter * 0.15, 2),
		WebWidth  = Diameter * 0.08,
		Rows      = {}, -- Missiles in each
	}

	Layout.RowPitch = Layout.BarDepth + Layout.RailDepth + Diameter * 1.1

	while Count > 0 do
		Layout.Rows[#Layout.Rows + 1] = math.min(Count, Columns)

		Count = Count - Columns
	end

	return Layout
end

-- Rows of missiles hanging from crossbars, each on a rail of its own. Standing ones are the same upside down
ACF.Classes.DefineClass("ACF.Racks.Rail", "ACF.Racks.BaseRack", function(CLASS, BASE)
	CLASS.Name           = "Rail Rack"
	CLASS.Description    = "#acf.descs.racks.rail"
	CLASS.Limit          = 9
	CLASS.MassScale      = 4e-4
	CLASS.CanDropMissile = true

	MENU_FIELD("Boolean", "Standing", { Title = "#acf.menu.racks.standing", Default = false })

	function CLASS:CanHoldCaliber(Caliber)
		if Caliber <= self.Caliber then return true end

		return false, ("Missiles can't be wider than %s mm to be loaded into this rack"):format(self.Caliber)
	end

	function CLASS:GetSizes()
		local Caliber, Length, Count = BASE.GetSizes(self)

		return Caliber, Length, Count, self.Standing and 1 or 0
	end

	function CLASS:GetMounts(Caliber, _, Count, Standing)
		local Mounts = {}
		local Layout = GetLayout(Caliber, Count)
		local Down   = Standing == 1 and 1 or -1

		for Row, Missiles in ipairs(Layout.Rows) do
			local Depth = (Row - 1) * Layout.RowPitch + Layout.BarDepth * 0.5 + Layout.RailDepth

			for Column = 1, Missiles do
				Mounts[#Mounts + 1] = {
					Position  = Vector(0, (Column - (Missiles + 1) * 0.5) * Layout.Pitch, Depth * Down) / ACF.InchToCm,
					Direction = Vector(0, 0, Down),
				}
			end
		end

		return Mounts
	end

	function CLASS:BuildRack(Caliber, Length, Count, Standing)
		local Rack    = ACF.GeoPrim.New("Group")
		local Layout  = GetLayout(Caliber, Count)
		local Down    = Standing == 1 and 1 or -1
		local RailLen = Length * 0.45
		local BarLen  = Length * 0.25
		local WebHalf = 0 -- How far from the middle the webs that hold up the row are

		local function AddBox(Look, SizeX, SizeY, SizeZ, Y, Depth)
			ACF.Projectiles.AddPiece(Rack, (RailLen - SizeX) * 0.5, Look, "Box", { SizeX = SizeX, SizeY = SizeY, SizeZ = SizeZ }):SetPlace(Y, Depth * Down)
		end

		for Row, Missiles in ipairs(Layout.Rows) do
			local Depth = (Row - 1) * Layout.RowPitch
			local Half  = math.max((Missiles - 1) * 0.5 * Layout.Pitch, WebHalf)

			AddBox("Grey", BarLen, Half * 2 + Layout.RailWidth, Layout.BarDepth, 0, Depth)

			for Column = 1, Missiles do
				AddBox("Steel", RailLen, Layout.RailWidth, Layout.RailDepth, (Column - (Missiles + 1) * 0.5) * Layout.Pitch, Depth + (Layout.BarDepth + Layout.RailDepth) * 0.5)
			end

			if not Layout.Rows[Row + 1] then break end

			-- Webs go through the gaps between missiles
			WebHalf = Missiles % 2 == 0 and 0 or Layout.Pitch * 0.5

			for _, Y in ipairs(WebHalf > 0 and { -WebHalf, WebHalf } or { 0 }) do
				AddBox("Grey", BarLen, Layout.WebWidth, Layout.RowPitch - Layout.BarDepth, Y, Depth + Layout.RowPitch * 0.5)
			end
		end

		return Rack
	end
end)
