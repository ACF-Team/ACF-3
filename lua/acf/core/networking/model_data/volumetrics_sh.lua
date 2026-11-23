local ACF       = ACF
local ModelData = ACF.ModelData

-- Note: Put this in console for good luck: hook.Run("ACF_OnLoadAddon")

-- TODO: Move these into the globals file
local GCmToKgIn = ACF.gCmToKgIn
local ArmorHealthScale = ACF.ArmorHealthScale
local Classes = ACF.Classes

local function GetArmorType(ID) return Classes.GetSubtypeByName("ACF.ArmorTypes.BaseArmorType", "ACF.ArmorTypes." .. tostring(ID)) end

-- Networking: whenever a convex's material is set (serverside), the new material is sent straight to
-- every client. No request/refresh cycle -- just send it the moment it changes.
local MAX_CONVEXES  = 12 -- bits for the convex index and count fields
local MAX_MATERIALS = 5 -- bits for the material index field

local ArmorTypeByIndex   = {} -- index (1-based int) -> armor type ID string
local ArmorTypeIndexByID = {} -- armor type ID string -> index (1-based int)

-- Built once after all armor types are registered; neither table changes after this.
hook.Add("ACF_OnLoadAddon", "ACF_BuildArmorTypeIndex", function()
    local List = {}
    for I, Entry in ipairs(Classes.GetSubtypesAsList("ACF.ArmorTypes.BaseArmorType")) do
        List[I] = Entry
    end

    table.sort(List, function(A, B) return A.ID < B.ID end)

    for I, Entry in ipairs(List) do
        ArmorTypeByIndex[I]           = Entry.ID
        ArmorTypeIndexByID[Entry.ID]  = I
    end
end)

if SERVER then
    util.AddNetworkString("ACF_ConvexMaterialSet")

    local function SendMaterials(Entity, Materials, Player)
        local Count = table.Count(Materials)
        if Count == 0 then return end

        net.Start("ACF_ConvexMaterialSet")
        net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
        net.WriteUInt(Count, MAX_CONVEXES)

        for ConvexID, MaterialID in pairs(Materials) do
            net.WriteUInt(ConvexID, MAX_CONVEXES)
            net.WriteUInt(ArmorTypeIndexByID[MaterialID] or ArmorTypeIndexByID["Default"] or 1, MAX_MATERIALS)
        end

        if Player then net.Send(Player) else net.Broadcast() end
    end

    ACF.SendConvexMaterials = SendMaterials

    -- Materials are only sent when they change, so players joining later need everything set before them
    hook.Add("ACF_OnLoadPlayer", "ACF_ConvexMaterialSync", function(Player)
        for _, Entity in ents.Iterator() do
            local MeshData = Entity.ACF_Volumetric_Mesh
            if not MeshData then continue end

            local Materials
            for ConvexID, Convex in ipairs(MeshData.Convexes) do
                if Convex.Material and Convex.Material ~= "Default" then
                    Materials = Materials or {}
                    Materials[ConvexID] = Convex.Material
                end
            end

            if Materials then SendMaterials(Entity, Materials, Player) end
        end
    end)
end

if CLIENT then
    -- Materials set on the same tick an entity is created can arrive before the entity exists clientside
    local Pending = {} -- EntIndex -> { Materials = {...}, Time = CurTime() }

    net.Receive("ACF_ConvexMaterialSet", function()
        local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
        local Count    = net.ReadUInt(MAX_CONVEXES)

        local Materials = {}
        for _ = 1, Count do
            local ConvexID = net.ReadUInt(MAX_CONVEXES)
            local MatIndex = net.ReadUInt(MAX_MATERIALS)
            Materials[ConvexID] = ArmorTypeByIndex[MatIndex] or "Default"
        end

        local Ent = Entity(EntIndex)
        if not IsValid(Ent) then
            local Entry = Pending[EntIndex]
            if not Entry then
                Entry = { Materials = {} }
                Pending[EntIndex] = Entry
            end

            table.Merge(Entry.Materials, Materials)
            Entry.Time = CurTime()

            return
        end

        ACF.SetConvexMaterials(Ent, Materials)
    end)

    hook.Add("NetworkEntityCreated", "ACF_ConvexMaterialPending", function(Ent)
        local EntIndex = Ent:EntIndex()
        local Entry    = Pending[EntIndex]
        if not Entry then return end

        Pending[EntIndex] = nil

        -- Anything this old was for whatever entity used this index before
        if CurTime() - Entry.Time > 10 then return end

        ACF.SetConvexMaterials(Ent, Entry.Materials)
    end)
end

-- TODO: Merge these lists with the other global ACF filters

-- Classes we should compute the mesh for
local ArmorableClasses = {
    prop_physics = true,
    starfall_prop = true,
    acf_missile = true,
    acf_glatgm = true,

    -- Vehicles
    prop_vehicle_prisoner_pod = true,
    prop_vehicle_jeep = true,
    prop_vehicle_airboat = true,
    prop_vehicle_apc = true,

    -- Primitives
    primitive_shape = true,
    primitive_staircase = true,
    primitive_ladder = true,
    primitive_rail_slider = true,
    primitive_airfoil = true,
    primitive_convex_hull = true,
}

do
    -- Sets the materials ({[ConvexID] = MaterialID, ...}) of one or more convexes.
    -- Batches network updates.
    -- Returns false if any convex was rejected (e.g. an explosive material on too large a convex)
    function ACF.SetConvexMaterials(Entity, Materials, Player, NoStore)
        local MeshData = Entity.ACF_Volumetric_Mesh

        Entity.ACF_Volumetric_Materials = Entity.ACF_Volumetric_Materials or {}

        if not MeshData then
            -- Mesh hasn't been computed yet (e.g. the client received a networked material update
            -- before its own ComputeVolumetricMesh ran). Stash the materials so ComputeVolumetricMesh
            -- picks them up once the mesh exists, instead of silently dropping them.
            for ConvexID, Material in pairs(Materials) do
                -- print("SetConvexMaterial", Entity, ConvexID, Material)
                local ArmorType = GetArmorType(Material) or GetArmorType("Default")
                Entity.ACF_Volumetric_Materials[ConvexID] = ArmorType.ID
            end
            return
        end

        local Changed  = {} -- ConvexID -> ArmorType.ID, for networking/storage
        local AnyOK    = false
        local AllOK    = true

        for ConvexID, Material in pairs(Materials) do
            local Convex = MeshData.Convexes[ConvexID]
            if not Convex then continue end

            local ArmorType = GetArmorType(Material) or GetArmorType("Default")

            if ArmorType.IsExplosive and (Convex.Volume < ACF.MinExplosiveConvexVolume or Convex.Volume > ACF.MaxExplosiveConvexVolume) then
                if SERVER and IsValid(Player) then
                    ACF.Utilities.Messages.SendChat(Player, "Error", "Convex " .. ConvexID .. " is outside the allowed size for an explosive material (range: " .. ACF.MinExplosiveConvexVolume .. "-" .. ACF.MaxExplosiveConvexVolume .. " in³).")
                end
                AllOK = false
                continue
            end

            -- Changing the material shouldn't repair the convex, keep however damaged it was
            local HealthRatio  = Convex.MaxHealth > 0 and math.Clamp(Convex.Health / Convex.MaxHealth, 0, 1) or 1

            Convex.Material    = ArmorType.ID
            Convex.Mass        = Convex.Volume * ArmorType.Density * GCmToKgIn -- Volume is in^3, Density is g/cm^3
            Convex.MaxHealth   = Convex.Volume * ArmorType.HealthMul * ArmorHealthScale -- HealthMul bakes in material density
            Convex.Health      = Convex.MaxHealth * HealthRatio
            Convex.IsExplosive = ArmorType.IsExplosive or nil -- Reactive armor; see Ballistics.DoReactiveArmor

            Entity.ACF_Volumetric_Materials[ConvexID] = Convex.Material
            Changed[ConvexID] = ArmorType.ID
            AnyOK = true
        end

        if not AnyOK then return AllOK end

        local TotalMass    = 0
        local HasReactive  = false
        for _, Conv in ipairs(MeshData.Convexes) do
            TotalMass = TotalMass + Conv.Mass
            if Conv.IsExplosive then HasReactive = true end
        end

        MeshData.TotalMass         = TotalMass
        MeshData.HasReactiveArmor  = HasReactive -- Lets ballistics skip the reactive-armor check entirely for normal entities

        if SERVER then
            ACF.SendConvexMaterials(Entity, Changed)

            local HasNonDefault = false
            for _, MaterialID in pairs(Changed) do
                if MaterialID ~= "Default" then HasNonDefault = true break end
            end

            if HasNonDefault and not Entity.ACF_PreventArmoring then
                local Phys = Entity:GetPhysicsObject()

                -- Remember the mass the entity had before armor first overwrote it, so ACF.RemoveVolumetricMesh
                -- can put it back. Only the first value is kept; later calls are already looking at armored mass.
                if Entity.ACF_OriginalMass == nil and IsValid(Phys) then Entity.ACF_OriginalMass = Phys:GetMass() end

                if not NoStore then duplicator.StoreEntityModifier(Entity, "ACF_ArmorMesh", { Materials = Entity.ACF_Volumetric_Materials, OriginalMass = Entity.ACF_OriginalMass }) end

                local EntACF = Entity.ACF
                if EntACF then
                    ACF.Contraption.SetMass(Entity, TotalMass)
                else
                    if IsValid(Phys) then Phys:SetMass(TotalMass) end
                end

                -- Weighable entities (baseplates) paste their stored weight over the armor's otherwise
                if Entity.ACF_UserWeighable and not NoStore then duplicator.StoreEntityModifier(Entity, "mass", { Mass = TotalMass }) end
            end
        end

        return AllOK
    end

    -- Convenience wrapper for setting a single convex's material; see ACF.SetConvexMaterials.
    function ACF.SetConvexMaterial(Entity, ConvexID, Material, Player, NoStore)
        return ACF.SetConvexMaterials(Entity, { [ConvexID] = Material }, Player, NoStore)
    end

    -- Strips every trace of volumetric armor from an entity and gives it back the mass it had before it was
    -- armored. Used when an entity stops being meshable, currently only makespherical replacing its physobj.
    function ACF.RemoveVolumetricMesh(Entity)
        if not IsValid(Entity) then return end

        Entity.ACF_Volumetric_Mesh              = nil
        Entity.ACF_Volumetric_Materials         = nil
        Entity.ACF_Volumetric_Material_Override = nil

        if CLIENT then return end

        -- The entity can't hold armor anymore, so neither should any dupe of it
        duplicator.ClearEntityModifier(Entity, "ACF_ArmorMesh")
        duplicator.ClearEntityModifier(Entity, "ACF_Armor")

        local Mass = Entity.ACF_OriginalMass
        if not Mass then return end

        Entity.ACF_OriginalMass = nil

        local Phys = Entity:GetPhysicsObject()
        if IsValid(Phys) then Phys:SetMass(Mass) end
    end

    local function ComputeVolumetricMesh(entity)
        if not IsValid(entity) then return end
        if not entity.IsACFEntity and not ArmorableClasses[entity:GetClass()] then return end

        -- print("ComputeVolumetricMesh", entity)

        -- NOTE: I HATE THIS SO MUCH... ONLY PRIMITIVES AND SCALEABLES HAVE VALID CLIENTSIDE PHYSOBJs...
        local Mesh
        local PhysObj = entity:GetPhysicsObject()

        -- This is fine on the client, but not fine on the server
        if SERVER and not IsValid(PhysObj) then return end

        -- Sanitized version of GetMeshConvexes
        if IsValid(PhysObj) then Mesh = ModelData.SanitizeMesh(PhysObj) end

        -- Fallback if no physobj exists on the client
        if CLIENT and not IsValid(PhysObj) then Mesh = ModelData.GetModelMesh(entity:GetModel(), ModelData.GetEntityScale(entity)) end

        -- TODO: Fix the error that forced me to do this...
        local Meshes = Mesh or {}

        -- Rebuilding the mesh (updating, reclipping...) shouldn't repair it, so keep how damaged each convex was.
        -- If the convexes changed, fall back to how damaged the entity was overall.
        local OldRatios, OldRatio
        local OldMesh = entity.ACF_Volumetric_Mesh

        if OldMesh and OldMesh.Convexes then
            local Health, MaxHealth = 0, 0
            OldRatios = {}

            for ConvexID, Convex in ipairs(OldMesh.Convexes) do
                OldRatios[ConvexID] = Convex.MaxHealth > 0 and math.Clamp(Convex.Health / Convex.MaxHealth, 0, 1) or 1
                Health    = Health + Convex.Health
                MaxHealth = MaxHealth + Convex.MaxHealth
            end

            OldRatio = MaxHealth > 0 and math.Clamp(Health / MaxHealth, 0, 1) or 1
        end

        local MeshData = { Convexes = {} }

        for _, Convex in ipairs(Meshes) do
            local Tris   = {}
            local Volume = 0
            local Area   = 0
            local Sum    = Vector()
            local Mins   = Vector(math.huge, math.huge, math.huge)
            local Maxs   = -Mins

            for I = 1, #Convex, 3 do
                local A = Convex[I]
                local B = Convex[I + 1]
                local C = Convex[I + 2]

                Volume = Volume + A:Dot(B:Cross(C)) -- Scalar triple product gives 6 times the volume
                Area   = Area + (B - A):Cross(C - A):Length() -- Cross product length gives twice the triangle's area
                Sum    = Sum + (A + B + C) / 3

                -- Local-space bounds, so a ray can reject the whole convex without touching its triangles
                Mins.x = math.min(Mins.x, A.x, B.x, C.x)
                Mins.y = math.min(Mins.y, A.y, B.y, C.y)
                Mins.z = math.min(Mins.z, A.z, B.z, C.z)
                Maxs.x = math.max(Maxs.x, A.x, B.x, C.x)
                Maxs.y = math.max(Maxs.y, A.y, B.y, C.y)
                Maxs.z = math.max(Maxs.z, A.z, B.z, C.z)

                Tris[#Tris + 1] = { A, B, C }
            end

            Volume = math.abs(Volume) / 6
            Area   = Area / 2
            Sum    = #Tris > 0 and Sum / #Tris or Sum

            -- Material-independent characteristics; material-dependent ones (Material, Mass, Health, MaxHealth)
            -- are filled in below by ACF.SetConvexMaterial.
            MeshData.Convexes[#MeshData.Convexes + 1] = {
                Tris      = Tris,
                Mins      = Mins,
                Maxs      = Maxs,
                Thinnest  = math.min(Maxs.x - Mins.x, Maxs.y - Mins.y, Maxs.z - Mins.z), -- Smallest local bounds size, for the overlap check
                Centroid  = Sum,
                Volume    = Volume,
                MinWidth  = Area > 0 and 2 * Volume / Area or 0, -- Minimum width is empirically atleast half the mean chord length
                Mass      = 0,
                Health    = 0,
                MaxHealth = 0,
                Entity    = entity,
            }
        end

        MeshData.TotalMass         = 0
        entity.ACF_Volumetric_Mesh = MeshData

        local Materials = {}
        for ConvexID in ipairs(MeshData.Convexes) do
            -- Priority: per-convex painted material > global material override > fixed ConvexMaterial > entity-type default.
            -- ACF_Volumetric_Material_Override covers entities converted from the old uniform-RHA system where the
            -- convex count may change after initialization (e.g. hollow cube primitives start solid, reinitialize hollow).
            local Material = entity.ACF_Volumetric_Materials and entity.ACF_Volumetric_Materials[ConvexID]
            if not entity.ACF_PreventArmoring and entity.ACF_Volumetric_Material_Override then
                Material = entity.ACF_Volumetric_Material_Override
            end
            Materials[ConvexID] = Material or entity.ConvexMaterial or "Default"
        end
        ACF.SetConvexMaterials(entity, Materials, nil, true)

        if OldRatios then
            local SameConvexes = #OldRatios == #MeshData.Convexes

            for ConvexID, Convex in ipairs(MeshData.Convexes) do
                Convex.Health = Convex.MaxHealth * (SameConvexes and OldRatios[ConvexID] or OldRatio)
            end
        end

        -- ACF entities track their total health as the sum of their convexes' health, separately from the
        -- per-convex health that armorable props (e.g. prop_physics) take damage on directly.
        if entity.IsACFEntity and entity.ACF then
            local EntACF      = entity.ACF
            local TotalHealth = 0
            for _, Convex in ipairs(MeshData.Convexes) do
                TotalHealth = TotalHealth + Convex.MaxHealth
            end

            -- Same as above, updating the entity keeps however damaged it was
            local Ratio = 1
            if isnumber(EntACF.Health) and isnumber(EntACF.MaxHealth) and EntACF.MaxHealth > 0 then
                Ratio = math.Clamp(EntACF.Health / EntACF.MaxHealth, 0, 1)
            end

            EntACF.MaxHealth = TotalHealth
            EntACF.Health    = TotalHealth * Ratio
        end
    end
    ACF.ComputeVolumetricMesh = ComputeVolumetricMesh

    hook.Add("ACF_OnLoadAddon", "ACF_Volumetric_Detours", function()
        local Detours = ACF and ACF.Detours
        -- print("Loading ACF Volumetric Detours", Detours)

        local PhysInitConvex_Orig PhysInitConvex_Orig = Detours.Metatable("Entity", "PhysicsInitConvex", function(self, Mesh, ...)
            timer.Simple(0, function()
                -- print("PhysicsInitConvex", self, Mesh)
                ComputeVolumetricMesh(self)
            end)
            return PhysInitConvex_Orig(self, Mesh, ...)
        end)

        local PhysInitMultiConvex_Orig PhysInitMultiConvex_Orig = Detours.Metatable("Entity", "PhysicsInitMultiConvex", function(self, Meshes, ...)
            timer.Simple(0, function()
                -- print("PhysicsInitMultiConvex", self, Meshes)
                ComputeVolumetricMesh(self)
            end)
            return PhysInitMultiConvex_Orig(self, Meshes, ...)
        end)

        -- An entity that becomes spherical may have been tagged as armored. Reset to its original mass and remove the volumetric mesh.
        local PhysInitSphere_Orig PhysInitSphere_Orig = Detours.Metatable("Entity", "PhysicsInitSphere", function(self, ...)
            timer.Simple(0, function()
                if not IsValid(self) then return end

                local Phys = self:GetPhysicsObject()
                if not IsValid(Phys) or Phys:GetMesh() then return end

                ACF.RemoveVolumetricMesh(self)
            end)
            return PhysInitSphere_Orig(self, ...)
        end)

        -- Everything in general
        hook.Add("OnEntityCreated", "ACF_Volumetric_Detours", function(ent)
            timer.Simple(0, function()
                -- print("OnEntityCreated", ent)
                ComputeVolumetricMesh(ent)
            end)
        end)
    end)
end

--- Returns the scale about a convex's centroid that moves each side of its thinnest local axis inwards by about Inset.
--- Clamped to half, so convexes thinner than four times the inset keep a core around their centroid.
--- @param Convex table A convex from ACF_Volumetric_Mesh
--- @param Inset number Distance in units to move each side inwards
--- @return number Scale
function ACF.ConvexInsetScale(Convex, Inset)
    local Width = Convex.Thinnest

    return math.Clamp((Width - 2 * Inset) / Width, 0.5, 1)
end

if not util.IntersectRayWithTriangle then
    -- Fallback for different versions of gmod... Rubat... if you can hear me...
    function util.IntersectRayWithTriangle(RayStart, RayEnd, A, B, C)
        local Dir    = RayEnd - RayStart
        local Length = Dir:Length()
        if Length == 0 then return nil end
        Dir = Dir / Length

        local Normal = (C - A):Cross(B - A):GetNormalized()
        local Pos    = util.IntersectRayWithPlane(RayStart, Dir, A, Normal)
        if not Pos then return nil end

        if (B - A):Cross(Pos - A):Dot(Normal) > 0 then return nil end
        if (C - B):Cross(Pos - B):Dot(Normal) > 0 then return nil end
        if (A - C):Cross(Pos - C):Dot(Normal) > 0 then return nil end

        local Frac = (Pos - RayStart):Dot(Dir) / Length
        if Frac < 0 or Frac > 1 then return nil end

        return Pos, Frac
    end
end

-- Slab test of a local-space ray against one convex's bounds. This is the broadphase that stops a ray
-- passing near a prop from testing every triangle of every convex on it. Inv* are reciprocals of the
-- ray direction and Epsilon inflates the box, so float error near a face can never reject a hit the
-- triangle test would have found; being slightly too permissive only costs a wasted triangle pass.
local BoundsEpsilon = 0.5

local function RayHitsBounds(Start, InvX, InvY, InvZ, Mins, Maxs, MaxDist)
    local min, max = math.min, math.max

    local T1 = (Mins.x - BoundsEpsilon - Start.x) * InvX
    local T2 = (Maxs.x + BoundsEpsilon - Start.x) * InvX
    local TMin, TMax = min(T1, T2), max(T1, T2)

    T1 = (Mins.y - BoundsEpsilon - Start.y) * InvY
    T2 = (Maxs.y + BoundsEpsilon - Start.y) * InvY
    TMin, TMax = max(TMin, min(T1, T2)), min(TMax, max(T1, T2))

    T1 = (Mins.z - BoundsEpsilon - Start.z) * InvZ
    T2 = (Maxs.z + BoundsEpsilon - Start.z) * InvZ
    TMin, TMax = max(TMin, min(T1, T2)), min(TMax, max(T1, T2))

    return TMax >= max(TMin, 0) and TMin <= MaxDist
end

local FullDist = 1e5 -- past any mesh's extent

-- Adds the hits of one convex's triangles along LocalStart + LocalDir * [0, Dist], only its exits if ExitsOnly
local function CastConvex(Hits, Entity, Convex, ConvexID, LocalStart, LocalDir, Dist, EntAngles, ExitsOnly)
    local LocalEnd = LocalStart + LocalDir * Dist

    for _, Tri in ipairs(Convex.Tris) do
        local A, B, C = Tri[1], Tri[2], Tri[3]

        local P, Frac = util.IntersectRayWithTriangle(LocalStart, LocalEnd, A, B, C)
        if not P then continue end

        -- GetMeshConvexes triangles wind such that (C-A)x(B-A) points outward (same as ProcessConvexes)
        local Normal  = (C - A):Cross(B - A):GetNormalized()
        local IsEntry = LocalDir:Dot(Normal) < 0 -- Both still local, and rotation preserves the sign
        if ExitsOnly and IsEntry then continue end

        Normal:Rotate(EntAngles)

        Hits[#Hits + 1] = { Pos = Entity:LocalToWorld(P), Normal = Normal, ConvexID = ConvexID, T = Frac * Dist, Entity = Entity, IsEntry = IsEntry }
    end
end

-- Returns every triangle the ray pierces as { Pos, Normal, ConvexID, T, Entity, IsEntry }, unsorted.
-- IsEntry is true when the ray crosses into the face. The ray is a forward half-line bounded by MaxDist
-- (default 1e5, which is past any mesh's extent), so a convex the ray began inside only yields its exit
-- here; the missing entry is synthesized below at T = 0.
-- Filter (optional): a per-entity set { [ConvexID] = true } of convexes to treat as transparent.
function ACF.RayIntersectMesh(Entity, Start, Direction, IncludeDead, Filter, MaxDist)
    local MeshData = Entity.ACF_Volumetric_Mesh
    if not MeshData then return {} end

    MaxDist = MaxDist or FullDist

    -- The ray moves into the entity's frame once rather than every triangle being dragged out into world
    -- space: two engine calls per entity instead of three per triangle. The transform is rigid, so lengths,
    -- dot products and T all carry over unchanged, and only the hits actually kept are converted back.
    local NormDir    = Direction:GetNormalized()
    local LocalStart = Entity:WorldToLocal(Start)
    local LocalDir   = Entity:WorldToLocal(Start + NormDir) - LocalStart
    local EntAngles  = Entity:GetAngles()

    -- A zero direction component would divide to inf and poison the slab comparisons with nan, so it
    -- becomes a large finite number instead.
    local InvX = LocalDir.x ~= 0 and 1 / LocalDir.x or 1e30
    local InvY = LocalDir.y ~= 0 and 1 / LocalDir.y or 1e30
    local InvZ = LocalDir.z ~= 0 and 1 / LocalDir.z or 1e30

    local Hits = {}

    for ConvexID, Convex in ipairs(MeshData.Convexes) do
        if Convex.Health <= 0 and not IncludeDead then continue end -- destroyed convex is transparent to projectiles
        if Filter and Filter[ConvexID] then continue end -- explicitly filtered (already penetrated this flight)

        -- Meshes built before bounds existed (a live reload) simply skip the broadphase
        if Convex.Mins and not RayHitsBounds(LocalStart, InvX, InvY, InvZ, Convex.Mins, Convex.Maxs, MaxDist) then continue end

        local HitsBefore = #Hits

        CastConvex(Hits, Entity, Convex, ConvexID, LocalStart, LocalDir, MaxDist, EntAngles)

        if #Hits - HitsBefore == 1 then
            if Hits[#Hits].IsEntry then
                -- Carries on past MaxDist, its exit still bounds how thick it is
                if MaxDist < FullDist then CastConvex(Hits, Entity, Convex, ConvexID, LocalStart, LocalDir, FullDist, EntAngles, true) end
            else
                -- Started inside this convex: only the exit hit came back. Add the missing entry at T = 0.
                Hits[#Hits + 1] = { Pos = Start, Normal = -NormDir, ConvexID = ConvexID, T = 0, Entity = Entity, IsEntry = true }
            end
        end
    end

    return Hits
end

-- Builds one hit for the gap Left -> Right, taking material and thickness from Source's convex.
-- Top-level (not a closure) so it compiles once. T values are pre-clamped, so GeoThick stays >= 0.
local function BuildGapHit(Left, Right, Source, Direction)
    local Entity, ConvexID = Source.Entity, Source.ConvexID
    local Convex    = Entity.ACF_Volumetric_Mesh.Convexes[ConvexID]
    local ArmorType = GetArmorType(Convex.Material) or GetArmorType("Default")

    return {
        Entity      = Entity,
        ConvexID    = ConvexID,
        GeoThick    = (Right.T - Left.T) * 25.4, -- inches to mm
        ArmorType   = ArmorType,
        HitAngle    = math.deg(math.acos(math.min(1, math.max(-1, -Direction:Dot(Left.Normal))))),
        EntryPos    = Left.Pos,
        ExitPos     = Right.Pos,
        EntryNormal = Left.Normal,
    }
end

-- Front-to-back. At equal distance, entries come before exits so a convex behind Start (both faces
-- at T = 0) meets its exit immediately instead of painting past it.
local function SortIntersections(A, B)
    if A.T == B.T then return A.IsEntry and not B.IsEntry end
    return A.T < B.T
end

-- Pairs intersections into convex hits with "no benefit from clipping": overlapping convexes never
-- add thickness. The innermost convex owns the overlap, and an outer one resumes once the inner exits.
--
-- Every convex has an entry and an exit (see RayIntersectMesh). Resolve by painting: each intersection
-- owns the gap to the next, and each convex paints its own gaps. Visiting entries front-to-back lets a
-- deeper convex overwrite the gaps it clips, so each gap ends up owned by the innermost convex over it.
--
-- Intersections: unsorted list from RayIntersectMesh, sorted here. ClosestOnly returns the first hit
-- or nil. Otherwise returns the full front-to-back list of
-- { Entity, ConvexID, GeoThick, ArmorType, HitAngle, EntryPos, ExitPos, EntryNormal }.
local MinGeoThick = 1 -- minimum thickness to be considered a hit

function ACF.ResolveConvexStack(Intersections, Direction, ClosestOnly)
    table.sort(Intersections, SortIntersections)

    local Count = #Intersections

    -- Gap I is Intersections[I] to Intersections[I + 1], with its owner stored on the left boundary.
    -- Match on (Entity, ConvexID): merged intersections can reuse a ConvexID across entities.
    for Index = 1, Count do
        local Entry = Intersections[Index]
        if not Entry.IsEntry then continue end

        for I = Index, Count - 1 do
            Intersections[I].Owner = Entry

            -- Stop at our own exit; the gap past it is outside this convex.
            local Next = Intersections[I + 1]
            if not Next.IsEntry and Next.Entity == Entry.Entity and Next.ConvexID == Entry.ConvexID then break end
        end
    end

    -- One hit per painted gap. The left boundary gives the entry geometry, so a resumed convex picks up
    -- from the inner exit. Zero-width gaps (a convex entirely behind the start) are skipped.
    local Hits = {}
    for I = 1, Count - 1 do
        local Left  = Intersections[I]
        local Owner = Left.Owner
        if not Owner then continue end

        local Right = Intersections[I + 1]
        if Right.T <= Left.T then continue end

        local Hit = BuildGapHit(Left, Right, Owner, Direction)
        if Hit.GeoThick < MinGeoThick then continue end

        if ClosestOnly then return Hit end
        Hits[#Hits + 1] = Hit
    end

    if ClosestOnly then return nil end
    return Hits
end

-- Every convex entry/exit pair the ray passes through a single entity's mesh, in order (see
-- ACF.ResolveConvexStack). GeoThick is in mm; multiply by ArmorType.KineticMul/.ChemicalMul as needed.
-- Filter (optional) is a per-entity set { [ConvexID] = true } of convexes to treat as transparent.
function ACF.GetConvexHits(Entity, HitPos, Direction, IncludeDead, Filter)
    if not Entity.ACF_Volumetric_Mesh then return {} end

    local Start = HitPos - Direction * 2
    local Hits  = ACF.RayIntersectMesh(Entity, Start, Direction, IncludeDead, Filter)

    return ACF.ResolveConvexStack(Hits, Direction)
end

-- Convenience wrapper returning only the closest convex entry/exit pair (or nil if none); see
-- ACF.ResolveConvexStack's ClosestOnly argument.
function ACF.GetConvexHit(Entity, HitPos, Direction, IncludeDead, Filter)
    if not Entity.ACF_Volumetric_Mesh then return nil end

    local Start = HitPos - Direction * 2
    local Hits  = ACF.RayIntersectMesh(Entity, Start, Direction, IncludeDead, Filter)

    return ACF.ResolveConvexStack(Hits, Direction, true)
end

-- Returns an entity's total health and max health. ACF entities track this directly on their ACF table (damage is
-- deferred to it), while armorable props take damage per convex, so their totals are summed from their convexes.
function ACF.GetEntityHealth(Entity)
    if Entity.IsACFEntity and Entity.ACF then
        return Entity.ACF.Health or 0, Entity.ACF.MaxHealth or 0
    end

    local MeshData = Entity.ACF_Volumetric_Mesh
    if not MeshData then return 0, 0 end

    local Health, MaxHealth = 0, 0

    for _, Convex in ipairs(MeshData.Convexes) do
        Health    = Health + Convex.Health
        MaxHealth = MaxHealth + Convex.MaxHealth
    end

    return Health, MaxHealth
end

-- Testing new trace logic
local function TestTrace( ply )
    local plyTr = ply:GetEyeTrace()
    local dir = ply:GetAimVector()

    local start = plyTr.StartPos
    local endpos = plyTr.HitPos + dir * 10000
    local ents = ents.FindAlongRay(start, endpos)

    local Intersections = {}
    for _, ent in ipairs(ents) do
        if ent == ply then continue end

        local EntHits = ACF.RayIntersectMesh(ent, start, dir, true)
        for _, Hit in ipairs(EntHits) do
            Intersections[#Intersections + 1] = Hit
        end
    end
    -- PrintTable(Intersections)

    local Hits = ACF.ResolveConvexStack(Intersections, dir)

    for Index, Hit in ipairs(Hits) do
        local Col = ACF.GetIndexColor(Index)
        if ACF.Debug.SetDeveloperLevel(1) then
            ACF.Debug.SetTarget(ply)
            ACF.Debug.Line(Hit.EntryPos, Hit.ExitPos, 10, Col, true)
            ACF.Debug.EntityTextAtPosition((Hit.EntryPos + Hit.ExitPos) / 2, 0, Hit.ArmorType.Name, 10, Col)
            ACF.Debug.EntityTextAtPosition((Hit.EntryPos + Hit.ExitPos) / 2, 1, "CID: " .. Hit.ConvexID, 10, Col)
            ACF.Debug.EntityTextAtPosition((Hit.EntryPos + Hit.ExitPos) / 2, 2, "RHAe: " .. math.Round(Hit.GeoThick * Hit.ArmorType.KineticMul), 10, Col)
        end
    end
end

concommand.Add( "test_trace", TestTrace )
if CLIENT then concommand.Add( "test_trace_cl", function() TestTrace( LocalPlayer() ) end ) end

-- Draws the convex hulls (ACF_Volumetric_Mesh) of the entity being looked at.
local function DrawConvexes( ply )
    local Ent = ply:GetEyeTrace().Entity
    print("DrawConvexes", Ent)
    if not IsValid(Ent) then return end

    local MeshData = Ent.ACF_Volumetric_Mesh
    if not MeshData then return end

    for ConvexID, Convex in ipairs(MeshData.Convexes) do
        local Col = ACF.GetIndexColor(ConvexID)
        local FillCol = Color(Col.r, Col.g, Col.b, 80)

        for _, Tri in ipairs(Convex.Tris) do
            local A = Ent:LocalToWorld(Tri[1])
            local B = Ent:LocalToWorld(Tri[2])
            local C = Ent:LocalToWorld(Tri[3])

            if ACF.Debug.SetDeveloperLevel(1) then
                ACF.Debug.SetTarget(ply)
                ACF.Debug.Triangle(A, B, C, 10, FillCol, true)
                ACF.Debug.Line(A, B, 10, color_white, true)
                ACF.Debug.Line(B, C, 10, color_white, true)
                ACF.Debug.Line(C, A, 10, color_white, true)
            end

            local Center = (A + B + C) / 3
            local Normal = (C - A):Cross(B - A):GetNormalized()
            if ACF.Debug.SetDeveloperLevel(1) then
                ACF.Debug.SetTarget(ply)
                ACF.Debug.Line(Center, Center + Normal * 5, 10, Col, true)
            end
        end

        local Center = Ent:LocalToWorld(Convex.Tris[1][1])
        if ACF.Debug.SetDeveloperLevel(1) then
            ACF.Debug.SetTarget(ply)
            ACF.Debug.EntityTextAtPosition(Center, 0, "CID: " .. ConvexID, 10, Col)
        end
    end
end

concommand.Add( "test_draw_convexes", DrawConvexes )
if CLIENT then concommand.Add( "test_draw_convexes_cl", function() DrawConvexes( LocalPlayer() ) end ) end

-- Draws the raw physics convex hulls (PhysObj:GetMeshConvexes()) of the entity being looked at.
local function DrawMeshConvexes( ply )
    local Ent = ply:GetEyeTrace().Entity
    print("DrawMeshConvexes", Ent)
    if not IsValid(Ent) then return end

    local PhysObj = Ent:GetPhysicsObject()
    if not IsValid(PhysObj) then return end

    local Mesh = PhysObj:GetMeshConvexes()
    if not Mesh then return end

    for ConvexID, Hull in ipairs(Mesh) do
        local Col = ACF.GetIndexColor(ConvexID)
        local FillCol = Color(Col.r, Col.g, Col.b, 80)

        for I = 1, #Hull, 3 do
            local A = Ent:LocalToWorld(Hull[I].pos)
            local B = Ent:LocalToWorld(Hull[I + 1].pos)
            local C = Ent:LocalToWorld(Hull[I + 2].pos)

            if ACF.Debug.SetDeveloperLevel(1) then
                ACF.Debug.SetTarget(ply)
                ACF.Debug.Triangle(A, B, C, 10, FillCol, true)
                ACF.Debug.Line(A, B, 10, color_white, true)
                ACF.Debug.Line(B, C, 10, color_white, true)
                ACF.Debug.Line(C, A, 10, color_white, true)
            end

            local Center = (A + B + C) / 3
            local Normal = (C - A):Cross(B - A):GetNormalized()
            if ACF.Debug.SetDeveloperLevel(1) then
                ACF.Debug.SetTarget(ply)
                ACF.Debug.Line(Center, Center + Normal * 5, 10, Col, true)
            end
        end

        local Center = Ent:LocalToWorld(Hull[1].pos)
        if ACF.Debug.SetDeveloperLevel(1) then
            ACF.Debug.SetTarget(ply)
            ACF.Debug.EntityTextAtPosition(Center, 0, "CID: " .. ConvexID, 10, Col)
        end
    end
end

concommand.Add( "test_draw_meshconvexes", DrawMeshConvexes )
if CLIENT then concommand.Add( "test_draw_meshconvexes_cl", function() DrawMeshConvexes( LocalPlayer() ) end ) end