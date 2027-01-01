local ACF      = ACF
local Mobility = ACF.Mobility
local Tuning   = Mobility.Tuning or {}

Mobility.Tuning = Tuning

-- What the buttons under each problem do. Each solution has:
-- Label: string, or function(Targets). "Fix This Problem" without one
-- Find(Vehicle, Player, Request): what it would change, nil if it can't help
-- Apply(Targets, Player, Vehicle, Request, Reverts): returns a line for what was done, or nil and why it failed

local Solutions = {}
local Estimates = Mobility.Estimates
local WheelProp = Mobility.Drivetrain.WheelProp
local GENERIC   = "Fix This Problem"
local GRIPPY    = "jalopytire"
local LIMIT     = "You've hit the constraint limit."

local function Owns(Player, Entity) return IsValid(Entity) and Entity:CPPIGetOwner() == Player end
local function CountWheels(Count) return Count == 1 and "1 wheel" or Count .. " wheels" end

-- nil if it's empty
local function NotEmpty(List) return List[1] and List or nil end

local function CanReach(Entity, Target) return Entity:GetPos():DistToSqr(Target:GetPos()) <= ACF.MobilityLinkDistance ^ 2 end

local function Invalidate(Vehicle)
	for Gearbox in pairs(Vehicle.Settings) do
		if IsValid(Gearbox) then Mobility.Drivetrain.Invalidate(Gearbox) end
	end
end

do -- MARK: Gearing
	Solutions.Resize = {
		Find  = function(Vehicle) return Tuning.GetTooSmall(Vehicle.Settings) > 0 or nil end,
		Apply = function(_, _, _, Request) Request.Resizes = true end,
	}

	Solutions.RaiseSpeed = {
		Label = function(Speed) return ("Raise Top Speed to %s km/h"):format(Speed) end,
		Find  = function(Vehicle, _, Request) return Tuning.GetSlowestSpeed(Vehicle, Request.Speed, Request.Resizes) end,
		Apply = function(Speed, _, _, Request) Request.Speed = Speed end,
	}
end

do -- MARK: Wheels
	-- Leaves out round props that aren't wheels
	local function FindWheels(Vehicle, Player, Kind, Filter)
		local Bad   = Tuning.GetBadWheels(Vehicle)
		local Found = {}

		for _, Wheel in ipairs(Bad[Kind]) do
			local IsUsed = Bad.Turned[Wheel] or Estimates.IsOnGround(Wheel, Bad.Up, Bad.Lowest)

			if IsUsed and Owns(Player, Wheel) and not WheelProp.IsWelded(Wheel) and (not Filter or Filter(Wheel)) then
				Found[#Found + 1] = Wheel
			end
		end

		return NotEmpty(Found)
	end

	-- A new physics object breaks every constraint on the prop. Others, like hydraulics, have controllers that would lose them
	local REBUILT = { AdvBallsocket = true, Axis = true, Ballsocket = true, Elastic = true, NoCollide = true, Rope = true }

	local function CanRebuild(Wheel)
		for _, Constraint in pairs(Wheel.Constraints or {}) do
			if IsValid(Constraint) and not REBUILT[Constraint.Type] then return false end
		end

		return true
	end

	local function GetConstraints(Wheels)
		local List, Seen = {}, {}

		for _, Wheel in ipairs(Wheels) do
			for _, Data in ipairs(constraint.GetTable(Wheel)) do
				local Constraint = Data.Constraint

				if not Seen[Constraint] and not Constraint:IsMarkedForDeletion() then
					Seen[Constraint]  = true
					List[#List + 1]   = Data
					Data.SpringLength = Data.Type == "Elastic" and Constraint:GetInternalVariable("length") or nil
				end
			end
		end

		return List
	end

	-- It's only gone by the end of the tick, and a NoCollide won't be made while another is listed
	local function Remove(Data)
		for _, Part in pairs(Data.Entity) do table.RemoveByValue(Part.Entity.Constraints, Data.Constraint) end

		Data.Constraint:Remove()
	end

	local function Rebuild(Data, Player)
		local Parts = {}

		for _, Part in pairs(Data.Entity) do Parts[Part.Index] = Part.Entity end

		local Constraint, Rope = duplicator.CreateConstraintFromTable(Data, Parts)

		if not IsValid(Constraint) then return end

		if Data.SpringLength then -- It's made with the length it's at now
			Constraint:Fire("SetSpringLength", Data.SpringLength)
			Constraint.length = Data.SpringLength
		end

		if not IsValid(Player) then return end

		local Kind = IsValid(Rope) and "ropeconstraints" or "constraints"

		Player:AddCount(Kind, Constraint)
		Player:AddCleanup(Kind, Constraint)

		if IsValid(Rope) then Player:AddCleanup(Kind, Rope) end
	end

	local function ChangePhysics(Wheel, Change)
		local Old             = Wheel:GetPhysicsObject()
		local Linear, Angular = Old:GetDamping()
		local HasGravity      = Old:IsGravityEnabled()

		Change(Wheel)

		local Phys = Wheel:GetPhysicsObject()
		Phys:SetDamping(Linear, Angular)
		Phys:EnableGravity(HasGravity)
	end

	-- Changes the physics of wheels without losing what holds them
	local function Reshape(Wheels, Player, Change)
		local Constraints = GetConstraints(Wheels)

		for _, Data in ipairs(Constraints) do Remove(Data) end
		for _, Wheel in ipairs(Wheels) do ChangePhysics(Wheel, Change) end
		for _, Data in ipairs(Constraints) do Rebuild(Data, Player) end
	end

	local function MakeEdged(Wheel, Mins, Maxs)
		local Old                   = Wheel:GetPhysicsObject()
		local Mass, Material, Moves = Old:GetMass(), Old:GetMaterial(), Old:IsMotionEnabled()

		Wheel:PhysicsInit(SOLID_VPHYSICS)
		Wheel:SetCollisionBounds(Mins, Maxs)

		local Phys = Wheel:GetPhysicsObject()
		Phys:SetMass(Mass)
		Phys:SetMaterial(Material)
		Phys:EnableMotion(Moves)

		Wheel._IsSpherical = nil
		Wheel.noradius     = nil
		Wheel.obbcenter    = nil

		duplicator.ClearEntityModifier(Wheel, "MakeSphericalCollisions")
	end

	Solutions.MakeSpherical = {
		Find  = function(Vehicle, Player) return FindWheels(Vehicle, Player, "Edged", CanRebuild) end,
		Apply = function(Wheels, Player, Vehicle, _, Reverts)
			local Bounds = {}

			for _, Wheel in ipairs(Wheels) do Bounds[Wheel] = { Wheel:GetCollisionBounds() } end

			Reshape(Wheels, Player, ACF.MakeSpherical)
			Invalidate(Vehicle)

			Reverts[#Reverts + 1] = function()
				local Left = {}

				for _, Wheel in ipairs(Wheels) do
					if IsValid(Wheel) and Wheel._IsSpherical then Left[#Left + 1] = Wheel end
				end

				Reshape(Left, Player, function(Wheel) MakeEdged(Wheel, unpack(Bounds[Wheel])) end)
				Invalidate(Vehicle)
			end

			return ("Made %s spherical."):format(CountWheels(#Wheels))
		end,
	}

	local function SetMaterial(Player, Wheel, Material)
		local Phys = Wheel:GetPhysicsObject()

		construct.SetPhysProp(Player, Wheel, 0, nil, { GravityToggle = Phys:IsGravityEnabled(), Material = Material })
	end

	Solutions.AddGrip = {
		Find  = function(Vehicle, Player) return FindWheels(Vehicle, Player, "Slick") end,
		Apply = function(Wheels, Player, Vehicle, _, Reverts)
			for _, Wheel in ipairs(Wheels) do
				local Old = Wheel:GetPhysicsObject():GetMaterial()

				SetMaterial(Player, Wheel, GRIPPY)

				Reverts[#Reverts + 1] = function()
					if IsValid(Wheel) then SetMaterial(Player, Wheel, Old) end
				end
			end

			Invalidate(Vehicle)

			Reverts[#Reverts + 1] = function() Invalidate(Vehicle) end

			return ("Changed the material of %s to %s."):format(CountWheels(#Wheels), GRIPPY)
		end,
	}
end

do -- MARK: Wheels that aren't driven
	-- The closest driven wheel on the same side, and its gearbox
	local function GetSprocket(Vehicle, Player, Wheel)
		local Bad       = Tuning.GetBadWheels(Vehicle)
		local Center    = Vehicle.Baseplate:WorldSpaceCenter()
		local Own       = Wheel:WorldSpaceCenter()
		local Best, Box = nil, nil
		local Least     = math.huge

		for _, Driven in ipairs(Bad.Driven) do
			local Gearbox = next(Driven.ACF_Gearboxes or {})

			if IsValid(Gearbox) and Owns(Player, Driven) and Tuning.IsRoadWheel(Wheel, Driven, Bad.Up) then
				local Pos      = Driven:WorldSpaceCenter()
				local Side     = Gearbox:GetDriveDir()
				local Distance = Own:DistToSqr(Pos)

				if Distance < Least and (Own - Center):Dot(Side) * (Pos - Center):Dot(Side) > 0 then
					Best, Box, Least = Driven, Gearbox, Distance
				end
			end
		end

		return Best, Box
	end

	local function CanLink(Gearbox, Wheel)
		local _, Output = Mobility.Ports.GetSide(Gearbox, Wheel:GetPos())

		return CanReach(Gearbox, Wheel) and not ACF.IsDriveshaftAngleExcessive(Wheel, nil, Gearbox, Output)
	end

	local function FindPairs(Vehicle, Player, GetOther)
		local Pairs = {}

		for _, Wheel in ipairs(Tuning.GetBadWheels(Vehicle).Loose) do
			local Other = Owns(Player, Wheel) and GetOther(Wheel, GetSprocket(Vehicle, Player, Wheel))

			if Other then Pairs[#Pairs + 1] = { Wheel, Other } end
		end

		return NotEmpty(Pairs)
	end

	Solutions.LockWheels = {
		Label = "Lock to Sprocket",
		Find  = function(Vehicle, Player)
			return FindPairs(Vehicle, Player, function(_, Sprocket) return Sprocket end)
		end,
		Apply = function(Pairs, Player, Vehicle, _, Reverts)
			for _, Pair in ipairs(Pairs) do
				if not Player:CheckLimit("constraints") then return nil, LIMIT end

				local Constraint = Mobility.Drivetrain.WheelGroup.Lock(Pair[1], Pair[2])

				if not IsValid(Constraint) then return nil, "One of your wheels can't be locked to your sprocket." end

				Player:AddCount("constraints", Constraint)
				Player:AddCleanup("constraints", Constraint)

				Reverts[#Reverts + 1] = function() SafeRemoveEntity(Constraint) end
			end

			Invalidate(Vehicle)

			return ("Locked %s to your sprocket."):format(CountWheels(#Pairs))
		end,
	}

	Solutions.LinkWheels = {
		Label = "Link to Gearbox",
		Find  = function(Vehicle, Player)
			return FindPairs(Vehicle, Player, function(Wheel, _, Gearbox) return Gearbox and CanLink(Gearbox, Wheel) and Gearbox end)
		end,
		Apply = function(Pairs, _, _, _, Reverts)
			for _, Pair in ipairs(Pairs) do
				local Wheel, Gearbox  = Pair[1], Pair[2]
				local Linked, Message = Gearbox:Link(Wheel)

				if not Linked then return nil, Message end

				Reverts[#Reverts + 1] = function()
					if IsValid(Gearbox) and IsValid(Wheel) then Gearbox:Unlink(Wheel) end
				end
			end

			return ("Linked %s to your gearbox."):format(CountWheels(#Pairs))
		end,
	}
end

do -- MARK: Fuel and crew
	Solutions.LinkFuel = {
		Find = function(Vehicle, Player)
			local Pairs = {}
			local Tanks = Vehicle.Baseplate:CFW_GetContraption().entsbyclass.acf_fueltank or {}

			for _, Train in ipairs(Vehicle.Trains) do
				for _, Engine in ipairs(Train.Engines) do
					if Owns(Player, Engine) and not next(Engine:ACF_GetUserVar("FuelTanks")) then
						for Tank in pairs(Tanks) do
							if Owns(Player, Tank) and Engine.FuelTypes[Tank.FuelType] and CanReach(Engine, Tank) then Pairs[#Pairs + 1] = { Engine, Tank } end
						end
					end
				end
			end

			return NotEmpty(Pairs)
		end,
		Apply = function(Pairs, _, _, _, Reverts)
			for _, Pair in ipairs(Pairs) do
				local Engine, Tank    = Pair[1], Pair[2]
				local Linked, Message = Engine:Link(Tank)

				if not Linked then return nil, Message end

				Reverts[#Reverts + 1] = function()
					if IsValid(Engine) and IsValid(Tank) then Engine:Unlink(Tank) end
				end
			end

			return "Linked your engines to your fuel tanks."
		end,
	}

	local function UpdateDriver(Crew, Baseplate)
		Crew.CrewType.UpdateHighFreq(Crew)
		Baseplate:UpdateDriverMod()
	end

	Solutions.TurnDriver = {
		Find = function(Vehicle, Player)
			local Penalty = Vehicle.Baseplate.DriverPenalty
			local Found   = {}

			if not Penalty or Penalty.Drivers[1] then return end

			for _, Crew in ipairs(Penalty.Misaligned) do
				if Owns(Player, Crew) and IsValid(Crew:GetParent()) then Found[#Found + 1] = Crew end
			end

			return NotEmpty(Found)
		end,
		Apply = function(Drivers, _, Vehicle, _, Reverts)
			local Baseplate   = Vehicle.Baseplate
			local Up, Forward = Baseplate:GetUp(), Baseplate:GetForward()

			for _, Crew in ipairs(Drivers) do
				local Old    = Crew:GetLocalAngles()
				local Angles = Crew:GetAngles()
				local Facing = -Crew:GetRight() -- As its DriverAligned goes by

				Angles:RotateAroundAxis(Up, math.deg(math.atan2(Facing:Cross(Forward):Dot(Up), Facing:Dot(Forward))))

				Crew:SetLocalAngles(Crew:GetParent():WorldToLocalAngles(Angles))

				UpdateDriver(Crew, Baseplate)

				Reverts[#Reverts + 1] = function()
					if not IsValid(Crew) or not IsValid(Baseplate) then return end

					Crew:SetLocalAngles(Old)

					UpdateDriver(Crew, Baseplate)
				end
			end

			return "Turned your driver to face forward."
		end,
	}
end

--- @param Todo table
--- @param Text string
--- @param ... string # Ids of the solutions it could have
function Tuning.AddTodo(Todo, Text, ...)
	Todo[#Todo + 1] = { Text = Text, Solutions = { ... } }
end

--- Swaps the solutions in a Todo list for the buttons that the window shows.
--- @param Vehicle table # From GetVehicle
--- @param Request table # Speed (km/h) and Resizes it was last fixed with
function Tuning.AddButtons(Todo, Vehicle, Player, Request)
	for _, Line in ipairs(Todo) do
		Line.Buttons = {}

		for _, Id in ipairs(Line.Solutions) do
			local Solution = Solutions[Id]
			local Targets  = Solution.Find(Vehicle, Player, Request)
			local Label    = Solution.Label or GENERIC

			if Targets then table.insert(Line.Buttons, { Id = Id, Label = isfunction(Label) and Label(Targets) or Label }) end
		end

		Line.Solutions = nil
	end
end

--- @param Id string
--- @param Vehicle table # From GetVehicle, outdated after this
--- @param Request table # Speed (km/h) and Resizes to fix it with after this, which some solutions change
--- @param Reverts table # Gets functions that put everything back
--- @return string? # What it did
--- @return table? # Why it couldn't: Title and Text
function Tuning.Solve(Id, Vehicle, Player, Request, Reverts)
	local Solution = Solutions[Id]
	local Targets  = Solution and Solution.Find(Vehicle, Player, Request)

	if not Targets then return end -- Solved some other way since

	local Line, Problem = Solution.Apply(Targets, Player, Vehicle, Request, Reverts)

	return Line, Problem and { Title = "Can't fix this problem", Text = Problem }
end

--- @param Reverts table # From Solve
--- @return boolean # Whether there was anything to revert
function Tuning.Revert(Reverts)
	for Index = #Reverts, 1, -1 do Reverts[Index]() end

	return Reverts[1] ~= nil
end
