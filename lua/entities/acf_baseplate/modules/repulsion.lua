local ACF      	      = ACF
local Clock           = ACF.Utilities.Clock

local IsEntityValid   = ACF.Optimizations.IsEntityValid
local IsPhysObjValid  = ACF.Optimizations.IsPhysObjValid
local ENTITY          = FindMetaTable("Entity")
local VECTOR          = FindMetaTable("Vector")
local PHYSOBJ         = FindMetaTable("PhysObj")

-- Returns nothing for baseplates that can't repel others
local function GetBaseplateProperties(Ent)
	if not IsEntityValid(Ent) then return end

	local Size = ENTITY.GetTable(Ent).BaseplateSize
	if not Size then return end
	if ENTITY.IsPlayerHolding(Ent) then return end

	local Physics = ENTITY.GetPhysicsObject(Ent)
	if not IsPhysObjValid(Physics) then return end

	local Contraption = ENTITY.CFW_GetContraption(Ent)
	if not Contraption or not ACF.DoesContraptionHavePlayers(Contraption) then return end

	local EntX, EntY = VECTOR.Unpack(Size)

	return Physics, PHYSOBJ.GetPos(Physics), Contraption, math.sqrt((EntX / 2) ^ 2 + (EntY / 2) ^ 2)
end

local function CalculateSphereIntersection(Pos1, Radius1, Pos2, Radius2)
	local Dir = Pos2 - Pos1
	local Dist = VECTOR.Length(Dir)
	VECTOR.Normalize(Dir)

	local Intersection = Dist - Radius1 - Radius2
	return Intersection, Dir, (Pos1 * Radius1 + Pos2 * Radius2) / (Radius1 + Radius2)
end

-- Reused every tick, indexed by the order in which the baseplates were found
local Baseplates, PhysObjs, Positions, Contraptions, Radii = {}, {}, {}, {}, {}

hook.Add("Think", "ACF_Baseplate_Collision_Simulation", function()
	local Count = 0
	for _, Baseplate in ipairs(ACF.ActiveBaseplatesArray) do
		local Physics, Pos, Contraption, Radius = GetBaseplateProperties(Baseplate)
		if not Physics then continue end

		Count = Count + 1
		Baseplates[Count], PhysObjs[Count], Positions[Count], Contraptions[Count], Radii[Count] = Baseplate, Physics, Pos, Contraption, Radius
	end

	for i = 1, Count - 1 do
		for j = i + 1, Count do
			if Contraptions[i] == Contraptions[j] then continue end

			local BP1, BP2 = Baseplates[i], Baseplates[j]

			-- Final chance for addons to handle it. If something returns false, we continue.
			if hook.Run("ACF_OnBaseplateRepulsion", BP1, BP2) == false then continue end

			local Pos1, Pos2, Radius1, Radius2 = Positions[i], Positions[j], Radii[i], Radii[j]
			if VECTOR.DistToSqr(Pos1, Pos2) > (Radius1 + Radius2) ^ 2 then continue end

			local IntersectionDistance, IntersectionDirection, IntersectionCenter = CalculateSphereIntersection(Pos1, Radius1, Pos2, Radius2)

			local Physics1, Physics2 = PhysObjs[i], PhysObjs[j]
			local Vel1, Vel2 = PHYSOBJ.GetVelocity(Physics1), PHYSOBJ.GetVelocity(Physics2)
			local PhysMass1, PhysMass2 = PHYSOBJ.GetMass(Physics1), PHYSOBJ.GetMass(Physics2)
			local TotalMass1, TotalMass2 = Contraptions[i].totalMass or PhysMass1, Contraptions[j].totalMass or PhysMass2

			local CollisionForce1 = ((Vel1 / 4) + ( IntersectionDirection * IntersectionDistance * 150)) * 100
			local CollisionForce2 = ((Vel2 / 4) + (-IntersectionDirection * IntersectionDistance * 150)) * 100

			local BP1Force = CollisionForce1 * math.Clamp(PhysMass1 / TotalMass1, 0, 1)
			local BP2Force = CollisionForce2 * math.Clamp(PhysMass2 / TotalMass2, 0, 1)

			local BP1LinImpulse, BP1AngImpulse = PHYSOBJ.CalculateForceOffset(Physics1, BP1Force, IntersectionCenter)
			PHYSOBJ.ApplyForceCenter(Physics1, BP1LinImpulse)
			PHYSOBJ.ApplyTorqueCenter(Physics1, PHYSOBJ.LocalToWorldVector(Physics1, BP1AngImpulse * 2)) -- Are you sure this was a good idea?
			BP1:PlayBaseplateRepulsionSound(Vel1)

			local BP2LinImpulse, BP2AngImpulse = PHYSOBJ.CalculateForceOffset(Physics2, BP2Force, IntersectionCenter)
			PHYSOBJ.ApplyForceCenter(Physics2, BP2LinImpulse)
			PHYSOBJ.ApplyTorqueCenter(Physics2, PHYSOBJ.LocalToWorldVector(Physics2, BP2AngImpulse * 2)) -- Are you sure this was a good idea?
			BP2:PlayBaseplateRepulsionSound(Vel2)
		end
	end
end)

function ENT:PlayBaseplateRepulsionSound(Vel)
	local SelfTbl = ENTITY.GetTable(self)
	local Hard = VECTOR.Length(Vel) > 500 and true or false
	local Now  = Clock.CurTime
	local Prev = SelfTbl.LastPlayRepulsionSound
	if Prev and Now - Prev < 0.75 then return end

	SelfTbl.LastPlayRepulsionSound = Now
	ENTITY.EmitSound(self, Hard and "MetalVehicle.ImpactHard" or "MetalVehicle.ImpactSoft", 150, math.Rand(0.92, 1.05), 1, CHAN_AUTO, 0, 0)
end