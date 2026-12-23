local ACF         = ACF
local Contraption = ACF.Contraption

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid
local ENTITY         = FindMetaTable("Entity")
local PHYSOBJ        = FindMetaTable("PhysObj")
local VECTOR         = FindMetaTable("Vector")
local abs, max, min  = math.abs, math.max, math.min

local AIR_DENSITY  = 1.225 -- kg/m^3 at sea level, so published drag coefficients apply
local MIN_SPEED    = 40    -- u/s, below which drag is a few newtons at most
local SQUARE_METER = ACF.InchToMeter * ACF.InchToMeter

do -- MARK: Areas of each piece
	local GlobalFilter = ACF.GlobalFilter
	local ceil, floor  = math.ceil, math.floor
	local CELL         = 4   -- u, about 10 cm
	local MAX_CELLS    = 256 -- Cells a side, so a huge contraption costs no more to measure than a big one
	local STRIDE       = 7   -- Numbers a box: centre, half extents, index of its piece
	local Boxes        = {}
	local Grid         = {}  -- Cell index to the stamp of the last view that covered it, so it is never cleared
	local Nearest      = {}  -- Cell index to how near its nearest box is
	local Owners       = {}  -- Cell index to the piece of its nearest box
	local Stamp        = 0

	--- Where the boxes start along an axis, and how far they reach.
	local function GetSpan(List, Count, Axis)
		local Low, High = math.huge, -math.huge

		for Base = 0, (Count - 1) * STRIDE, STRIDE do
			local Center, Extent = List[Base + Axis], List[Base + Axis + 3]

			Low, High = min(Low, Center - Extent), max(High, Center + Extent)
		end

		return Low, High - Low
	end

	--- Counts covered cells, so a gun turned sideways adds its barrel and not the whole width it reaches across.
	--- @param Key string # Field of the pieces that gets their area in this view
	--- @param Axis number # Axis it looks along: 1, 2 or 3
	--- @param U number # Axis that runs across the view
	--- @param V number
	local function MeasureView(Pieces, List, Count, Key, Axis, U, V)
		local MinU, SpanU = GetSpan(List, Count, U)
		local MinV, SpanV = GetSpan(List, Count, V)
		local Cell        = max(CELL, SpanU / MAX_CELLS, SpanV / MAX_CELLS)
		local CellArea    = Cell * Cell * SQUARE_METER
		local Width       = floor(SpanU / Cell) + 1

		Stamp = Stamp + 1

		for Base = 0, (Count - 1) * STRIDE, STRIDE do
			local CU, EU = List[Base + U], List[Base + U + 3]
			local CV, EV = List[Base + V], List[Base + V + 3]
			local Near   = List[Base + Axis] + List[Base + Axis + 3]
			local Owner  = List[Base + STRIDE]
			local Gained = 0

			-- Cells whose centres it covers, so a part thinner than a cell counts about its own width
			for J = ceil((CV - EV - MinV) / Cell - 0.5), floor((CV + EV - MinV) / Cell - 0.5) do
				local Row = J * Width

				for K = ceil((CU - EU - MinU) / Cell - 0.5), floor((CU + EU - MinU) / Cell - 0.5) do
					local Index = Row + K
					local Empty = Grid[Index] ~= Stamp

					if Empty or Near > Nearest[Index] then
						if not Empty then
							local Hidden = Pieces[Owners[Index]]

							Hidden[Key] = Hidden[Key] - CellArea
						end

						Grid[Index]    = Stamp
						Nearest[Index] = Near
						Owners[Index]  = Owner
						Gained         = Gained + 1
					end
				end
			end

			local Piece = Pieces[Owner]

			Piece[Key] = Piece[Key] + Gained * CellArea
		end
	end

	--- Splits the front, side and top views between the pieces. What several cover goes to the nearest, so a
	--- turret basket inside the hull adds nothing.
	--- @param Pieces table
	--- @param List number[] # Centre, half extents and index of its piece for each box, in the baseplate's axes
	--- @param Count number
	function Contraption.MeasureDragPieces(Pieces, List, Count)
		for I = 1, #Pieces do
			local Piece = Pieces[I]

			Piece.AreaX, Piece.AreaY, Piece.AreaZ = 0, 0, 0
		end

		if Count == 0 then return end

		MeasureView(Pieces, List, Count, "AreaX", 1, 2, 3)
		MeasureView(Pieces, List, Count, "AreaY", 2, 1, 3)
		MeasureView(Pieces, List, Count, "AreaZ", 3, 1, 2)
	end

	--- @param Frame entity # What the piece's parts move with
	--- @param Pos vector # Where Frame is from the baseplate with every turret at rest
	--- @param Ang angle
	local function AddPiece(Pieces, Frame, Pos, Ang)
		local Index = #Pieces + 1

		Pieces[Index] = {
			Frame = Frame,
			Pos   = Pos,
			Ang   = Ang,
			-- The baseplate's axes as Frame sees them at rest, which are the ones its areas are measured along
			AxisX = WorldToLocal(Vector(1, 0, 0), angle_zero, vector_origin, Ang),
			AxisY = WorldToLocal(Vector(0, 1, 0), angle_zero, vector_origin, Ang),
			AxisZ = WorldToLocal(Vector(0, 0, 1), angle_zero, vector_origin, Ang),
		}

		return Index
	end

	--- A point and angle on a piece, from the baseplate with every turret at rest.
	local function GetRestPose(Piece, Pos, Ang)
		local Frame = Piece.Frame

		return LocalToWorld(ENTITY.WorldToLocal(Frame, Pos), ENTITY.WorldToLocalAngles(Frame, Ang), Piece.Pos, Piece.Ang)
	end

	--- Index of the piece a part moves with: its nearest turret's, or the hull's.
	--- @param Known table<entity, number> # Turrets that already have a piece
	local function GetPieceIndex(Pieces, Known, Ent)
		local Turret = Ent:GetParent()

		while IsEntityValid(Turret) and ENTITY.GetClass(Turret) ~= "acf_turret" do
			Turret = Turret:GetParent()
		end

		if not IsEntityValid(Turret) or not IsEntityValid(Turret.Rotator) then return 1 end
		if Known[Turret] then return Known[Turret] end

		-- At rest a rotator sits exactly on its turret, which moves with whatever it is mounted on
		local Mount    = Pieces[GetPieceIndex(Pieces, Known, Turret)]
		local Pos, Ang = GetRestPose(Mount, ENTITY.GetPos(Turret), ENTITY.GetAngles(Turret))
		local Index    = AddPiece(Pieces, Turret.Rotator, Pos, Ang)

		Known[Turret] = Index

		return Index
	end

	--- Whether a part travels with the vehicle. An anchor that only steers a wheel through a ballsocket stays
	--- behind, and would stretch the views all the way back to it.
	--- @param Ent entity
	--- @return boolean
	function Contraption.IsCarried(Ent)
		local Root   = Ent
		local Parent = Ent:GetParent()

		while IsEntityValid(Parent) do
			Root, Parent = Parent, Parent:GetParent()
		end

		local IsAnchor = false

		for _, Constraint in pairs(Root.Constraints or {}) do
			if IsValid(Constraint) and Constraint.Type ~= "NoCollide" then
				if (Constraint.onlyrotation or 0) == 0 then return true end

				IsAnchor = true
			end
		end

		return not IsAnchor
	end

	--- Only what shells hit, as visual meshes and holograms are often larger than what they dress, or stowed
	--- off to one side.
	--- @param Con table
	--- @param Baseplate entity
	--- @return table
	local function Measure(Con, Baseplate)
		local Pieces, Known = {}, {}
		local Count = 0

		AddPiece(Pieces, Baseplate, Vector(), Angle())

		for Ent in pairs(Con.ents) do
			if IsEntityValid(Ent) and ENTITY.IsSolid(Ent) and not GlobalFilter[ENTITY.GetClass(Ent)]
				and Contraption.IsCarried(Ent) then

				local Index    = GetPieceIndex(Pieces, Known, Ent)
				local Lo, Hi   = ENTITY.GetCollisionBounds(Ent)
				local Center   = ENTITY.LocalToWorld(Ent, (Lo + Hi) * 0.5)
				local Pos, Ang = GetRestPose(Pieces[Index], Center, ENTITY.GetAngles(Ent))
				local Fwd, Right, Up = Ang:Forward(), Ang:Right(), Ang:Up()
				local HX, HY, HZ = (Hi.x - Lo.x) * 0.5, (Hi.y - Lo.y) * 0.5, (Hi.z - Lo.z) * 0.5
				local Base = Count * STRIDE

				Boxes[Base + 1], Boxes[Base + 2], Boxes[Base + 3] = Pos.x, Pos.y, Pos.z

				-- Half extents of the rotated box along the baseplate's axes
				Boxes[Base + 4] = abs(Fwd.x) * HX + abs(Right.x) * HY + abs(Up.x) * HZ
				Boxes[Base + 5] = abs(Fwd.y) * HX + abs(Right.y) * HY + abs(Up.y) * HZ
				Boxes[Base + 6] = abs(Fwd.z) * HX + abs(Right.z) * HY + abs(Up.z) * HZ
				Boxes[Base + 7] = Index

				Count = Count + 1
			end
		end

		Contraption.MeasureDragPieces(Pieces, Boxes, Count)

		return Pieces
	end

	--- The hull and each turret with their own areas, measured once until the contraption changes. Aircraft
	--- builders set their own drag, so theirs is left to physics.
	--- @param Con table
	--- @param Baseplate entity
	--- @return table
	function Contraption.GetDragPieces(Con, Baseplate)
		local Pieces = Con.ACF_DragPieces

		if not Pieces then
			Pieces = Con:ACF_IsAircraft() and {} or Measure(Con, Baseplate)

			Con.ACF_DragPieces = Pieces
		end

		return Pieces
	end

	local function Stale(Con)
		if Con then Con.ACF_DragPieces = nil end
	end

	local function EntityChanged(_, Ent)
		if IsValid(Ent) then Stale(Ent:CFW_GetContraption()) end
	end

	hook.Add("cfw.contraption.entityAdded", "ACF Air Drag", Stale)
	hook.Add("cfw.contraption.entityRemoved", "ACF Air Drag", Stale)
	hook.Add("cfw.contraption.merged", "ACF Air Drag", function(_, Into) Stale(Into) end)
	hook.Add("cfw.contraption.split", "ACF Air Drag", function(Parent, Child) Stale(Parent) Stale(Child) end)
	hook.Add("cfw.family.added", "ACF Air Drag", EntityChanged)
	hook.Add("cfw.family.subbed", "ACF Air Drag", EntityChanged)
	hook.Add("ACF_OnUpdateEntity", "ACF Air Drag", EntityChanged) -- Its baseplate type or a part's size may have changed
end

do -- MARK: Drag
	local MeterToInch = ACF.MeterToInch
	local InchToMeter = ACF.InchToMeter

	--- m^2 facing the air. Each piece meets it at the angle its turret is turned to now, so a turning turret
	--- needs no new measurement.
	--- @param Pieces table
	--- @param Velocity vector
	--- @param Speed number # Length of Velocity
	--- @return number
	function Contraption.GetDragArea(Pieces, Velocity, Speed)
		local Flow = 0

		for I = 1, #Pieces do
			local Piece = Pieces[I]
			local Frame = Piece.Frame

			if IsEntityValid(Frame) then
				local Ahead = ENTITY.GetPos(Frame)

				VECTOR.Add(Ahead, Velocity)

				local Local = ENTITY.WorldToLocal(Frame, Ahead)

				Flow = Flow + abs(VECTOR.Dot(Local, Piece.AxisX)) * Piece.AreaX
					+ abs(VECTOR.Dot(Local, Piece.AxisY)) * Piece.AreaY
					+ abs(VECTOR.Dot(Local, Piece.AxisZ)) * Piece.AreaZ
			end
		end

		return Flow / Speed
	end

	--- N of drag when driving at Speed with every turret at rest, through the smaller horizontal view, as
	--- vehicles are longer than they are wide.
	--- @param Con table
	--- @param Baseplate entity
	--- @param Speed number m/s
	--- @return number
	function Contraption.GetDrivingDrag(Con, Baseplate, Speed)
		local Pieces      = Contraption.GetDragPieces(Con, Baseplate)
		local Front, Side = 0, 0

		for I = 1, #Pieces do
			Front = Front + Pieces[I].AreaX
			Side  = Side + Pieces[I].AreaY
		end

		return 0.5 * AIR_DENSITY * ACF.DragCoefficient * min(Front, Side) * Speed * Speed
	end

	--- Grows with the square of speed and not with mass, so it is what holds back a light vehicle with a lot of
	--- power, where rolling resistance holds back a heavy one.
	--- @param Baseplate entity
	--- @param Coefficient number
	--- @param DeltaTime number
	local function ApplyDrag(Baseplate, Coefficient, DeltaTime)
		if not IsEntityValid(Baseplate) then return end

		local Phys = ENTITY.GetPhysicsObject(Baseplate)

		if not IsPhysObjValid(Phys) or PHYSOBJ.IsAsleep(Phys) or not PHYSOBJ.IsMotionEnabled(Phys) then return end

		local Velocity = PHYSOBJ.GetVelocity(Phys)
		local Speed    = VECTOR.Length(Velocity)

		if Speed < MIN_SPEED then return end

		local Con = ENTITY.CFW_GetContraption(Baseplate)

		if not Con then return end

		local Area = Contraption.GetDragArea(Contraption.GetDragPieces(Con, Baseplate), Velocity, Speed)

		if Area <= 0 then return end

		local Count  = Contraption.UpdateMassRatio(Baseplate)
		local Meters = Speed * InchToMeter
		local Force  = 0.5 * AIR_DENSITY * Coefficient * Area * Meters * Meters

		-- Scaled by the mass ratio like the drivetrain's push, so parented mass slows down as if it were physical.
		-- Capped at what stops the vehicle.
		local Impulse = min(Force * DeltaTime * MeterToInch * (Count.ACF_MassRatio or 1), Count.ACF_PhysicalMass * Speed)

		VECTOR.Mul(Velocity, -Impulse / Speed)
		PHYSOBJ.ApplyForceCenter(Phys, Velocity)
	end

	hook.Add("ACF_OnTick", "ACF Air Drag", function(_, DeltaTime)
		local Coefficient = ACF.DragCoefficient

		if Coefficient <= 0 then return end

		local Baseplates = ACF.ActiveBaseplatesArray

		for I = 1, #Baseplates do
			ApplyDrag(Baseplates[I], Coefficient, DeltaTime)
		end
	end)
end
