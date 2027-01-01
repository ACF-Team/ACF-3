local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local WheelGroup = Drivetrain.WheelGroup or {}

Drivetrain.WheelGroup = WheelGroup

local ENTITY         = FindMetaTable("Entity")
local PHYSOBJ        = FindMetaTable("PhysObj")
local VECTOR         = FindMetaTable("Vector")
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid
local Clock          = ACF.Utilities.Clock
local Clamp          = math.Clamp
local abs            = math.abs

local MAX_IMPULSE  = Drivetrain.MaxPhysImpulse
-- deg. An AdvBallsocket with less range than this on every axis locks two props together
local LOCKED_RANGE = 1
local LOCK         = 0.001 -- deg. Range that Lock leaves
local MAX_GROUP    = 64 -- Most props locked to one wheel, in case a whole contraption is locked up
-- s a wheel's claim on a locked prop lasts unless renewed, which happens with every search
local CLAIM_LIFE   = 3
local EMPTY        = {}
-- Locked prop to the wheel adapter that pushes it, across all drivetrains
local OwnerOf      = setmetatable({}, { __mode = "kv" })
local ClaimedAt    = setmetatable({}, { __mode = "k" })
local Push         = Vector()
local Found        = {} -- Scratch for GetLocked
local Locked       = {}

-- The props locked to a driven wheel through AdvBallsockets turn with it as one body, as a track's road wheels
-- do with its sprocket. Pushed alone, the wheel would leave them to follow through the constraints a tick
-- late, and a braked track would roll down a slope.

local function IsLocked(Constraint)
	return Constraint.Type == "AdvBallsocket"
		and abs((tonumber(Constraint.xmax) or 0) - (tonumber(Constraint.xmin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.ymax) or 0) - (tonumber(Constraint.ymin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.zmax) or 0) - (tonumber(Constraint.zmin) or 0)) < LOCKED_RANGE
end

--- Locks a wheel to a driven one
--- @return entity|boolean # The constraint, false if it couldn't be made
function WheelGroup.Lock(Wheel, Driven)
	return constraint.AdvBallsocket(Wheel, Driven, 0, 0, Vector(), Vector(), 0, 0, -LOCK, -LOCK, -LOCK, LOCK, LOCK, LOCK, 0, 0, 0, 1, 0)
end

-- Only one wheel pushes a locked prop, across all drivetrains. A claim lapses once its wheel's drivetrain is
-- rebuilt or it stops being renewed, so a removed or relinked wheel gives up its props.
local function ClaimedByOther(Prop, Owner)
	local Other = OwnerOf[Prop]

	return Other ~= nil and Other ~= Owner and not Other.Train.Stale
		and Clock.CurTime - ClaimedAt[Prop] < CLAIM_LIFE
end

--- The unlinked props locked to a wheel, directly or in a chain. Driven wheels have their own adapter, and the
--- chassis, parented props and ACF entities are left out.
--- @param Entity entity # The wheel
--- @param Chassis entity?
--- @param Owner table? # The wheel's adapter, so that props another wheel claimed are left out
--- @return table # The props, reused by the next call
function WheelGroup.GetLocked(Entity, Chassis, Owner)
	for Key in pairs(Found) do Found[Key] = nil end
	for I = #Locked, 1, -1 do Locked[I] = nil end

	Found[Entity] = true

	local Current, Head = Entity, 0

	while Current and #Locked < MAX_GROUP do
		for _, Constraint in pairs(Current.Constraints or EMPTY) do
			local Other = IsValid(Constraint) and IsLocked(Constraint)
				and (Constraint.Ent1 == Current and Constraint.Ent2 or Constraint.Ent1)

			if Other and IsValid(Other) and not Found[Other] and not (Owner and ClaimedByOther(Other, Owner))
				and Other ~= Chassis and not Other.IsACFEntity and not IsValid(ENTITY.GetParent(Other))
				and not next(Other.ACF_Gearboxes or EMPTY) and not next(Other.ACF_Engines or EMPTY) then
				Found[Other] = true

				if IsPhysObjValid(ENTITY.GetPhysicsObject(Other)) then Locked[#Locked + 1] = Other end
			end
		end

		Head    = Head + 1
		Current = Locked[Head]
	end

	return Locked
end

--- Finds the props locked to a wheel and claims them for it.
--- @param Owner table # The wheel's adapter
--- @param Entity entity # The wheel
--- @param Phys physobj
--- @param Axis vector # Local to the wheel
--- @param Chassis entity?
--- @param Last table # The group it had, whose claims are given up
--- @return table # { Entity, Phys, Inertia } per prop
--- @return number # kg*m^2 they add about the wheel's axis
function WheelGroup.Find(Owner, Entity, Phys, Axis, Chassis, Last)
	local GetAxialInertia = Drivetrain.WheelProp.GetAxialInertia
	local AxisWorld       = PHYSOBJ.LocalToWorldVector(Phys, Axis)
	local Group           = {}
	local Sum             = 0
	local Now             = Clock.CurTime

	for _, Member in ipairs(Last) do
		if OwnerOf[Member.Entity] == Owner then OwnerOf[Member.Entity] = nil end
	end

	for _, Other in ipairs(WheelGroup.GetLocked(Entity, Chassis, Owner)) do
		local OtherPhys = ENTITY.GetPhysicsObject(Other)
		local Inertia   = GetAxialInertia(OtherPhys, PHYSOBJ.WorldToLocalVector(OtherPhys, AxisWorld))

		Group[#Group + 1] = { Entity = Other, Phys = OtherPhys, Inertia = Inertia }
		OwnerOf[Other]    = Owner
		ClaimedAt[Other]  = Now
		Sum               = Sum + Inertia
	end

	return Group, Sum
end

--- Each locked prop takes a share of its wheel's push in proportion to its inertia, about the same axis, so
--- they all change speed together.
--- @param Owner table
--- @param Group table
--- @param Share number # deg/s of speed change
--- @param AxisWorld vector
--- @param Applied number # What the wheel itself was handed
--- @return number # Applied, with what the props were handed added
function WheelGroup.Push(Owner, Group, Share, AxisWorld, Applied)
	for I = 1, #Group do
		local Member = Group[I]

		-- A member another wheel claimed, or one removed since the last search, gets no push until the next
		if OwnerOf[Member.Entity] == Owner then
			local Part = Clamp(Share * Member.Inertia, -MAX_IMPULSE, MAX_IMPULSE)

			VECTOR.Set(Push, AxisWorld)
			VECTOR.Mul(Push, Part)

			if pcall(PHYSOBJ.ApplyTorqueCenter, Member.Phys, Push) then Applied = Applied + Part end
		end
	end

	return Applied
end
