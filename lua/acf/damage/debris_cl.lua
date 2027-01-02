local ACF         = ACF
local Damage      = ACF.Damage
local Effects     = ACF.Utilities.Effects
local AllowDebris = GetConVar("acf_debris")
local AutoLod     = GetConVar("acf_debris_autolod")
local CollideAll  = GetConVar("acf_debris_collision")
local DebrisLife  = GetConVar("acf_debris_lifetime")
local GibMult     = GetConVar("acf_debris_gibmultiplier")
local GibLife     = GetConVar("acf_debris_giblifetime")
local GibModel    = "models/gibs/metal_gib%s.mdl"
local MeshMat     = Material("hunter/myplastic") -- Default primitive material, used if one can't be read off the entity
local MaxRetries  = 20 -- About 0.1s of waiting for an entity's clientside data to arrive
local ForceMult   = 4 -- Debris is thrown this much harder than the blast energy alone

local math = math

local AutoLod_TerribleFps = 15
local AutoLod_ReallyBadFps = 25
local AutoLod_LowFps = 35
local AutoLod_OkayFps = 40
local AutoLod_GoodFps = 45

local function Particle(Entity, Effect)
    return CreateParticleSystem(Entity, Effect, PATTACH_ABSORIGIN_FOLLOW)
end

local function FadeAway(Entity)
    if not IsValid(Entity) then return end

    local Smoke = Entity.SmokeParticle
    local Ember = Entity.EmberParticle

    Entity:SetRenderMode(RENDERMODE_TRANSCOLOR)
    Entity:SetRenderFX(kRenderFxFadeSlow) -- NOTE: Not synced to CurTime()
    Entity:CallOnRemove("ACF_Debris_Fade", function()
        Entity:StopAndDestroyParticles()
    end)

    if IsValid(Smoke) then Smoke:StopEmission() end
    if IsValid(Ember) then Ember:StopEmission() end

    timer.Simple(5, function()
        if not IsValid(Entity) then return end

        Entity:Remove()
    end)
end

local function Ignite(Entity, Lifetime, IsGib)
    if IsGib then
        Particle(Entity, "burning_gib_01")

        timer.Simple(Lifetime * 0.2, function()
            if not IsValid(Entity) then return end

            Entity:StopParticlesNamed("burning_gib_01")
        end)
    else
        Entity.SmokeParticle = Particle(Entity, "smoke_small_01b")

        Particle(Entity, "env_fire_small_smoke")

        timer.Simple(Lifetime * 0.4, function()
            if not IsValid(Entity) then return end

            Entity:StopParticlesNamed("env_fire_small_smoke")
        end)
    end
end

-- Draws debris with a mesh captured from the removed entity instead of its model
local function ApplyMeshData(Entity, Data, Color)
    local DebrisMesh = Mesh()

    DebrisMesh:BuildFromTriangles(Data.Tris)

    Entity:SetRenderBounds(Data.Mins, Data.Maxs)
    Entity:PhysicsInitBox(Data.Mins, Data.Maxs) -- The placeholder model's hull is the wrong size for the mesh
    Entity:SetMoveType(MOVETYPE_VPHYSICS)

    local Mat     = Data.Material
    local R, G, B = Color.r / 255, Color.g / 255, Color.b / 255

    Entity.RenderOverride = function(Debris)
        render.SetMaterial(Mat)
        render.SetColorModulation(R, G, B)

        cam.PushModelMatrix(Debris:GetWorldTransformMatrix())
        DebrisMesh:Draw()
        cam.PopModelMatrix()

        render.SetColorModulation(1, 1, 1)
    end

    Entity:CallOnRemove("ACF_Debris_Mesh", function()
        if DebrisMesh:IsValid() then DebrisMesh:Destroy() end
    end)
end

-- NOTE: The caller passes both CanGib and Ignite here, so ShouldIgnite/AutoLOD are offset and the 10th argument is unused
local function CreateDebris(Model, Position, Angles, Material, Color, Normal, Power, ShouldIgnite, AutoLOD, _, MeshData, NoParticles)
    -- TODO: This fixes a crashing bug, but the underlying issue that Model can sometimes be blank ("") isn't fixed yet
    if not util.IsValidModel(Model) then return end

    local Lifetime = DebrisLife:GetFloat() * math.Rand(0.5, 1)
    local DoCollideAll = CollideAll:GetBool()
    local DoParticles = not NoParticles
    local AllowIgnite = ShouldIgnite
    local AllowSmoke = true

    if AutoLOD then
        local FPS = 1 / RealFrameTime()
        if FPS < AutoLod_ReallyBadFps then
            if FPS < math.random(0, AutoLod_TerribleFps) then return end -- their game is basically crashing, dont add to the problem
            DoParticles = false
            DoCollideAll = false
            Lifetime = Lifetime * math.Rand(0.01, 0.1)
        elseif FPS < AutoLod_LowFps then
            AllowIgnite = AllowIgnite and math.random(0, 100) < 15
            AllowSmoke = math.random(0, 100) < 25
            DoCollideAll = false
            Lifetime = Lifetime * math.Rand(0.1, 0.25)
        elseif FPS < AutoLod_OkayFps then
            AllowIgnite = AllowIgnite and math.random(0, 100) < 25
            AllowSmoke = math.random(0, 100) < 50
            DoCollideAll = CollideAll and math.random(0, 100) < 50
            Lifetime = Lifetime * math.Rand(0.25, 0.5)
        elseif FPS <= AutoLod_GoodFps then
            Lifetime = Lifetime * 0.5
        end
    end

    local Debris = ents.CreateClientProp(Model)

    if not IsValid(Debris) then return end

    Debris:SetPos(Position)
    Debris:SetAngles(Angles)
    Debris:SetMaterial(Material)
    Debris:SetColor(Color)

    if not DoCollideAll then
        Debris:SetCollisionGroup(COLLISION_GROUP_WORLD) -- disable collisions
    end

    Debris:Spawn()

    if MeshData then ApplyMeshData(Debris, MeshData, Color) end

    if DoParticles then
        Debris.EmberParticle = Particle(Debris, "embers_medium_01")

        if AllowIgnite and math.Rand(0, 0.5) < ACF.DebrisIgniteChance then
            Ignite(Debris, Lifetime)
        elseif AllowSmoke then
            Debris.SmokeParticle = Particle(Debris, "smoke_exhaust_01a")
        end
    end

    local PhysObj = Debris:GetPhysicsObject()

    if IsValid(PhysObj) then
        PhysObj:ApplyForceOffset(Normal * Power * ForceMult, Position + VectorRand() * 20)
    end

    timer.Simple(Lifetime, function()
        FadeAway(Debris)
    end)

    return Debris
end

local function CreateGib(Position, Angles, Material, Color, Normal, Power, Min, Max, AutoLOD)
    local DoParticles = true
    local AllowIgnite = true
    local Lifetime = GibLife:GetFloat() * math.Rand(0.5, 1)
    if AutoLOD then
        local FPS = 1 / RealFrameTime()
        if FPS < AutoLod_ReallyBadFps then
            if FPS < math.random(0, AutoLod_ReallyBadFps) then return end
            DoParticles = false
            Lifetime = Lifetime * math.Rand(0.01, 0.1)
        elseif FPS < AutoLod_LowFps then
            DoParticles = math.random(0, 100) < 50
            AllowIgnite = math.random(0, 100) < 15
            Lifetime = Lifetime * math.Rand(0.1, 0.25)
        elseif FPS < AutoLod_OkayFps then
            AllowIgnite = math.random(0, 100) < 50
            Lifetime = Lifetime * math.Rand(0.25, 0.5)
        elseif FPS <= AutoLod_GoodFps then
            Lifetime = Lifetime * 0.5
        end
    end
    local Gib = ents.CreateClientProp(GibModel:format(math.random(1, 5)))

    if not IsValid(Gib) then return end

    local Offset   = ACF.RandomVector(Min, Max)

    Offset:Rotate(Angles)

    Gib:SetPos(Position + Offset)
    Gib:SetAngles(AngleRand(-180, 180))
    Gib:SetModelScale(math.Rand(0.5, 2))
    Gib:SetMaterial(Material)
    Gib:SetColor(Color)
    Gib:Spawn()

    if DoParticles then
        Gib.SmokeParticle = Particle(Gib, "smoke_gib_01")

        if AllowIgnite and math.random() < ACF.DebrisIgniteChance then
            Ignite(Gib, Lifetime, true)
        end
    end

    local PhysObj = Gib:GetPhysicsObject()

    if IsValid(PhysObj) then
        PhysObj:ApplyForceOffset(Normal * Power, Gib:GetPos() + VectorRand() * 20)
    end

    timer.Simple(Lifetime, function()
        FadeAway(Gib)
    end)

    return true
end

function Damage.CreateDebris(Model, Position, Angles, Material, Color, Normal, Power, CanGib, Ignite, MeshData, NoParticles)
    if not AllowDebris:GetBool() then return end
    if not Model then return end

    local AutoLOD = AutoLod:GetBool()

    local Debris = CreateDebris(Model, Position, Angles, Material, Color, Normal, Power, CanGib, Ignite, AutoLOD, MeshData, NoParticles)

    if IsValid(Debris) then
        local Multiplier = GibMult:GetFloat()
        local Radius     = Debris:BoundingRadius()
        local Min        = Debris:OBBMins()
        local Max        = Debris:OBBMaxs()

        if CanGib and Multiplier > 0 then
            local GibCount = math.Clamp(Radius * 0.1, 1, math.max(10 * Multiplier, 1))
            if AutoLOD then
                local FPS = 1 / RealFrameTime()
                GibCount = math.Clamp(GibCount, 0, FPS * 0.5)
            end

            for _ = 1, GibCount do
                if not CreateGib(Position, Angles, Material, Color, Normal, Power, Min, Max, AutoLOD) then
                    break
                end
            end
        end
    end

    local EffectTable = {
        Origin = Position, -- TODO: Change this to the hit vector, but we need to redefine HitVec as HitNorm
        Scale = 20,
    }

    Effects.CreateEffect("cball_explode", EffectTable)
end

local EntData = {}

local function SpawnDebris(EntID, Normal, Power, CanGib, Ignite, NoParticles, Retries)
    timer.Simple(0.005, function()
        local EntInfo = EntData[EntID]

        if not EntInfo then
            Retries = (Retries or 0) + 1

            -- The entity was never tracked clientside, stop waiting on data that isn't coming
            if Retries > MaxRetries then return end

            return SpawnDebris(EntID, Normal, Power, CanGib, Ignite, NoParticles, Retries)
        end

        local NewColor = EntInfo.Color:ToVector() * math.Rand(0.3, 0.6)

        Damage.CreateDebris(
            EntInfo.Model,
            EntInfo.Position,
            EntInfo.Angles,
            EntInfo.Material,
            NewColor:ToColor(),
            Normal,
            Power,
            CanGib,
            Ignite,
            EntInfo.Mesh,
            NoParticles
        )

        EntData[EntID] = nil
    end)
end

-- Every primitive shares one placeholder model, so grab the mesh the client actually renders it with
local function GetMeshData(Ent)
    local Result = Ent.primitive.result
    local Tris   = istable(Result) and Result.tris

    if not Tris or #Tris < 3 then return end

    local Render = Ent.primitive.renderMesh

    return {
        Tris = Tris,
        Material = istable(Render) and Render.Material or MeshMat,
        Mins = Ent:OBBMins(),
        Maxs = Ent:OBBMaxs(),
    }
end

-- Store data of potentially ACF-killed entities for debris use, then remove from cache soon after
hook.Add("EntityRemoved", "ACF_Debris_TrackEnts", function(Ent, IsFullUpdate)
    if IsFullUpdate then return end

    local EntID = Ent:EntIndex()
    if EntID == -1 then return end

    local IsPrimitive = istable(Ent.primitive)
    local MeshData    = IsPrimitive and GetMeshData(Ent) or nil

    -- A primitive with no mesh built yet has nothing to show but its placeholder model, so skip it
    if IsPrimitive and not MeshData then return end

    EntData[EntID] = {
        Model = Ent:GetModel(),
        Material = Ent:GetMaterial(),
        Color = Ent:GetColor(),
        Position = Ent:GetPos(),
        Angles = Ent:GetAngles(),
        Mesh = MeshData,
    }

    timer.Simple(10, function()
        if not EntData[EntID] then return end
        EntData[EntID] = nil
    end)
end)

net.Receive("ACF_Debris", function()
    local EntID       = net.ReadUInt(13)
    local Normal      = Vector(net.ReadInt(8) / 100, net.ReadInt(8) / 100, net.ReadInt(8) / 100)
    local Power       = net.ReadUInt(16)
    local CanGib      = net.ReadBool()
    local Ignite      = net.ReadBool()
    local NoParticles = net.ReadBool()

    SpawnDebris(EntID, Normal, Power, CanGib, Ignite, NoParticles)
end)

game.AddParticles("particles/fire_01.pcf")

PrecacheParticleSystem("burning_gib_01")
PrecacheParticleSystem("env_fire_small_smoke")
PrecacheParticleSystem("smoke_gib_01")
PrecacheParticleSystem("smoke_exhaust_01a")
PrecacheParticleSystem("smoke_small_01b")
PrecacheParticleSystem("embers_medium_01")
