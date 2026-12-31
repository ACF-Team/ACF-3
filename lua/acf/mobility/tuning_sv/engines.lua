local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

-- Grows engines where they are, to the largest size that doesn't clip into anything

local Classes = ACF.Classes

local GetObstacles, GetBlocker

do -- MARK: Clipping
	local INSET   = 0.1 -- Units an engine may be inside of something, as parts that touch aren't clipping
	local SKIPPED = { acf_controller = true }

	local function ToVector(Scale) return isvector(Scale) and Scale or Vector(Scale, Scale, Scale) end

	-- How much larger an engine would be on each axis
	local function GetRatio(Engine, Size)
		local Old, New = ToVector(Engine:GetEngine():GetStats().Scale), ToVector(Engine:GetEngine():GetScale(Size))

		return Vector(New.x / Old.x, New.y / Old.y, New.z / Old.z)
	end

	-- Adds an entity's convexes in the space of the baseplate, as edges and planes
	local function AddParts(Parts, Baseplate, Entity, Ratio, Inset, Filter)
		for _, Convex in ipairs(Entity.ACF_Volumetric_Mesh.Convexes) do
			if Filter and not Filter(Convex) then continue end

			local Center = (Convex.Mins + Convex.Maxs) / 2
			local Size   = (Convex.Maxs - Convex.Mins) * Ratio
			local Shrink = Vector(1, 1, 1)
			local Part   = { Entity = Entity, Mins = Vector(math.huge, math.huge, math.huge), Maxs = -Vector(math.huge, math.huge, math.huge), Edges = {}, Planes = {} }

			for Axis = 1, 3 do Shrink[Axis] = math.max(1 - 2 * Inset / math.max(Size[Axis], 0.01), 0.5) end

			local function Place(Pos)
				Pos = Baseplate:WorldToLocal(Entity:LocalToWorld((Center + (Pos - Center) * Shrink) * Ratio))

				for Axis = 1, 3 do
					Part.Mins[Axis] = math.min(Part.Mins[Axis], Pos[Axis])
					Part.Maxs[Axis] = math.max(Part.Maxs[Axis], Pos[Axis])
				end

				return Pos
			end

			for _, Tri in ipairs(Convex.Tris) do
				local A, B, C = Place(Tri[1]), Place(Tri[2]), Place(Tri[3])
				local Normal  = (C - A):Cross(B - A)

				table.Add(Part.Edges, { { A, B }, { B, C }, { C, A } })

				Part.Planes[#Part.Planes + 1] = { Normal, Normal:Dot(A) }
			end

			Parts[#Parts + 1] = Part
		end
	end

	-- Whether an edge of one convex goes through the other
	local function Pierces(Part, Other)
		for _, Edge in ipairs(Part.Edges) do
			local From, To = 0, 1

			for _, Plane in ipairs(Other.Planes) do
				local A, B = Plane[1]:Dot(Edge[1]) - Plane[2], Plane[1]:Dot(Edge[2]) - Plane[2]

				if A >= 0 and B >= 0 then From = 1 break end -- All of it is in front

				if A > 0 then From = math.max(From, A / (A - B)) elseif B > 0 then To = math.min(To, A / (A - B)) end
			end

			if From < To then return true end
		end

		return false
	end

	local function Clips(Part, Other)
		for Axis = 1, 3 do
			if Part.Mins[Axis] >= Other.Maxs[Axis] or Part.Maxs[Axis] <= Other.Mins[Axis] then return false end
		end

		return Pierces(Part, Other) or Pierces(Other, Part)
	end

	-- Everything on the vehicle that these engines could clip into at up to a size
	function GetObstacles(Baseplate, Engines, Most)
		local Parts = {}
		local Reach = ((Engines[1]:OBBMaxs() - Engines[1]:OBBMins()) * GetRatio(Engines[1], Most)):Length()

		local function IsNear(Convex)
			local Center = Convex.Entity:LocalToWorld((Convex.Mins + Convex.Maxs) / 2)
			local Radius = Reach + Convex.Mins:Distance(Convex.Maxs) / 2

			for _, Engine in ipairs(Engines) do
				if Engine:GetPos():Distance(Center) < Radius then return true end
			end

			return false
		end

		for Entity in pairs(Baseplate:CFW_GetContraption().ents) do
			if Entity.ACF_Volumetric_Mesh and not SKIPPED[Entity:GetClass()] and not Entity:IsVehicle() and not table.HasValue(Engines, Entity) then
				AddParts(Parts, Baseplate, Entity, Vector(1, 1, 1), 0, IsNear)
			end
		end

		return Parts
	end

	-- What keeps engines from all having a size, nil if nothing does. A gearbox if its driveshaft would bend too far
	function GetBlocker(Baseplate, Engines, Size, Obstacles)
		local Others = table.Add({}, Obstacles)

		for _, Engine in ipairs(Engines) do
			local Ratio, Parts = GetRatio(Engine, Size), {}
			local Out          = ACF.LocalPlane(Engine.Out.Pos * Ratio, Engine.Out.Dir)

			for Gearbox in pairs(Engine:GetDrivenGearboxes()) do
				if ACF.IsDriveshaftAngleExcessive(Gearbox, Gearbox.In, Engine, Out) then return Gearbox, true end
			end

			AddParts(Parts, Baseplate, Engine, Ratio, INSET)

			for _, Part in ipairs(Parts) do
				for _, Other in ipairs(Others) do
					if Clips(Part, Other) then return Other.Entity end
				end
			end

			table.Add(Others, Parts) -- They can't grow into each other either
		end
	end
end

do -- MARK: Growing
	-- Those of a kind grow as one, so a pair stays a pair
	local function GetGroups(Vehicle)
		local Groups, ByKind = {}, {}

		for _, Train in ipairs(Vehicle.Trains) do
			for _, Engine in ipairs(Train.Engines) do
				local Kind = Engine:GetEngine():GetStats().Layout .. Engine:GetEngine():GetStatsKey()

				if not ByKind[Kind] then
					ByKind[Kind]        = {}
					Groups[#Groups + 1] = ByKind[Kind]
				end

				table.insert(ByKind[Kind], Engine)
			end
		end

		return Groups
	end

	-- Halves the sizes left until only the largest that fits is, in the steps of the menu's slider
	local function FindSize(Baseplate, Engines)
		local Layout    = Engines[1]:GetEngine()
		local Options   = Classes.GetTypeFieldByName(Layout:GetType(), Layout:GetSizeField()).Options
		local Steps     = 10 ^ Options.Decimals
		local Obstacles = GetObstacles(Baseplate, Engines, Options.Max)
		local Low, High = math.Round(Layout:GetSize() * Steps), math.floor(Options.Max * Steps)
		local Blocker, Bends

		while Low < High do
			local Middle        = math.ceil((Low + High) / 2)
			local Found, IsBent = GetBlocker(Baseplate, Engines, Middle / Steps, Obstacles)

			if Found then
				High, Blocker, Bends = Middle - 1, Found, IsBent
			else
				Low = Middle
			end
		end

		return Low / Steps, Blocker, Bends
	end

	local function GetReason(Blocker, Bends)
		if Bends then return "its driveshaft would bend too far" end

		return ("your %s is in the way"):format(Blocker.IsACFEntity and (Blocker.Name or Blocker.PrintName) or "armor")
	end

	local function GetData(Engine, Size)
		local Data = Tuning.GetMenuData(Engine)

		Data.Engine.Data[Engine:GetEngine():GetSizeField()] = Size

		return Data
	end

	--- Gives every engine that drives wheels the largest size that has room where it is.
	--- @param Vehicle table # From GetVehicle, outdated after this
	--- @param Done table # Gets a line for those that grew
	--- @param Todo table # And for those that couldn't
	--- @return table # Sizes before, by engine that grew
	function Tuning.GrowEngines(Vehicle, Done, Todo)
		local Before = {}

		for _, Engines in ipairs(GetGroups(Vehicle)) do
			local Old                  = Engines[1]:GetEngine():GetSize()
			local Size, Blocker, Bends = FindSize(Vehicle.Baseplate, Engines)
			local Label                = #Engines == 1 and "engine" or #Engines .. " engines"

			if Size > Old then
				local Changes = {}

				for _, Engine in ipairs(Engines) do Changes[Engine] = GetData(Engine, Size) end

				local Forbidden = Tuning.GetForbidden(Changes)

				if Forbidden then
					Todo[#Todo + 1] = ("Can't upgrade your %s: %s"):format(Label, Forbidden)
				else
					for Engine, Data in pairs(Changes) do
						ACF.Entities.Update(Engine, Data)

						Before[Engine] = Old
					end

					Done[#Done + 1] = ("Upgraded your %s to the biggest that fits, %s."):format(Label, Engines[1].Name)
				end
			elseif Blocker then
				Todo[#Todo + 1] = ("Your %s can't get any bigger, %s."):format(Label, GetReason(Blocker, Bends))
			end
		end

		return Before
	end

	--- @param Sizes table # From GrowEngines
	function Tuning.RestoreEngines(Sizes)
		for Engine, Size in pairs(Sizes) do ACF.Entities.Update(Engine, GetData(Engine, Size)) end
	end
end
