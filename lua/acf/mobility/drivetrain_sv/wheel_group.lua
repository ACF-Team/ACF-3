jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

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
local MAX_GROUP    = 64 -- Most props locked to one wheel, in case a whole contraption is locked up
-- s a wheel's claim on a locked prop lasts unless renewed, which happens with every search
local CLAIM_LIFE   = 3
local EMPTY        = {}
-- Locked prop to the wheel adapter that pushes it, across all drivetrains
local OwnerOf      = setmetatable({}, { __mode = "kv" })
local ClaimedAt    = setmetatable({}, { __mode = "k" })
local Push         = Vector()
local Found        = {} -- Scratch for Find
local Queue        = {}

-- The props locked to a driven wheel through AdvBallsockets turn with it as one body, as a track's road wheels
-- do with its sprocket. Pushed alone, the wheel would leave them to follow through the constraints a tick
-- late, and a braked track would roll down a slope.

local function IsLocked(Constraint)
	return Constraint.Type == "AdvBallsocket"
		and abs((tonumber(Constraint.xmax) or 0) - (tonumber(Constraint.xmin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.ymax) or 0) - (tonumber(Constraint.ymin) or 0)) < LOCKED_RANGE
		and abs((tonumber(Constraint.zmax) or 0) - (tonumber(Constraint.zmin) or 0)) < LOCKED_RANGE
end

-- Only one wheel pushes a locked prop, across all drivetrains. A claim lapses once its wheel's drivetrain is
-- rebuilt or it stops being renewed, so a removed or relinked wheel gives up its props.
local function ClaimedByOther(Prop, Owner)
	local Other = OwnerOf[Prop]

	return Other ~= nil and Other ~= Owner and not Other.Train.Stale
		and Clock.CurTime - ClaimedAt[Prop] < CLAIM_LIFE
end

--- Finds the unlinked props locked to a wheel, directly or in a chain, and claims them for it. Driven wheels
--- have their own adapter, and the chassis, parented props and ACF entities are left out.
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
	local Head            = 1
	local Now             = Clock.CurTime

	for _, Member in ipairs(Last) do
		if OwnerOf[Member.Entity] == Owner then OwnerOf[Member.Entity] = nil end
	end

	for Key in pairs(Found) do Found[Key] = nil end
	for I = #Queue, 1, -1 do Queue[I] = nil end

	Found[Entity] = true
	Queue[1]      = Entity

	while Queue[Head] and #Group < MAX_GROUP do
		local Current = Queue[Head]

		Head = Head + 1

		for _, Constraint in pairs(Current.Constraints or EMPTY) do
			local Other = IsValid(Constraint) and IsLocked(Constraint)
				and (Constraint.Ent1 == Current and Constraint.Ent2 or Constraint.Ent1)

			if Other and IsValid(Other) and not Found[Other] and not ClaimedByOther(Other, Owner)
				and Other ~= Chassis and not Other.IsACFEntity and not IsValid(ENTITY.GetParent(Other))
				and not next(Other.ACF_Gearboxes or EMPTY) and not next(Other.ACF_Engines or EMPTY) then
				local OtherPhys = ENTITY.GetPhysicsObject(Other)

				Found[Other] = true

				if IsPhysObjValid(OtherPhys) then
					local Inertia = GetAxialInertia(OtherPhys, PHYSOBJ.WorldToLocalVector(OtherPhys, AxisWorld))

					Queue[#Queue + 1] = Other
					Group[#Group + 1] = { Entity = Other, Phys = OtherPhys, Inertia = Inertia }
					OwnerOf[Other]    = Owner
					ClaimedAt[Other]  = Now
					Sum               = Sum + Inertia
				end
			end
		end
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
