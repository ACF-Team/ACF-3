local ACF        = ACF
local Ballistics = ACF.Ballistics
local Unpack     = FindMetaTable("Vector").Unpack

Ballistics.Motions = Ballistics.Motions or {}

local Motions = Ballistics.Motions

--- Registers a way for projectiles to move, used by those with its name as their Motion.
--- Step(Projectile, DeltaTime) sets NextPos, TraceTo (where to look for obstacles up to) and Flight. It doesn't handle hits
function Ballistics.RegisterMotion(Name, Step)
	Motions[Name] = Step
end

-- Gravity and drag only, what every projectile without a Motion does
Ballistics.RegisterMotion("Ballistic", function(Bullet, DeltaTime)
	-- In numbers rather than Vectors, like the client's BulletFlight: this runs for every bullet each tick, and dead Vectors are slow to collect
	local FX, FY, FZ = Unpack(Bullet.Flight)
	local AX, AY, AZ = Unpack(Bullet.Accel or ACF.Gravity)
	local PX, PY, PZ = Unpack(Bullet.Pos)

	-- Drag is along the flight, DragCoef * speed^2 / DragDiv
	local Drag = Bullet.DragCoef * math.sqrt(FX * FX + FY * FY + FZ * FZ) / ACF.DragDiv

	AX, AY, AZ = AX - FX * Drag, AY - FY * Drag, AZ - FZ * Drag

	local Half       = 0.5 * DeltaTime
	local Scale      = ACF.Scale * DeltaTime
	local DX, DY, DZ = Scale * (FX + AX * Half), Scale * (FY + AY * Half), Scale * (FZ + AZ * Half)

	Bullet.NextPos = Vector(PX + DX, PY + DY, PZ + DZ)
	Bullet.TraceTo = Vector(PX + DX * 2, PY + DY * 2, PZ + DZ * 2)
	Bullet.Flight  = Vector(FX + AX * DeltaTime, FY + AY * DeltaTime, FZ + AZ * DeltaTime)
end)

-- A projectile's Body is an entity that flies with it, so it can be seen, detected and shot down. It has to have:
--   OnProjectileMoved(Bullet)      -> After every step that didn't end the flight
--   OnProjectileHit(Bullet, Trace) -> Before an impact, return true if the body took care of it and the bullet is gone
--   OnProjectileRemoved(Bullet)    -> When the bullet is gone without an impact, like after leaving the map
-- Bodies step their own bullet with Ballistics.CalcBulletFlight, so an error in a guidance only stops that one.

--- Makes a bullet leave its body behind and carry on as a normal one, drawn by clients
function Ballistics.ReleaseBody(Bullet)
	Bullet.Body                = nil
	Bullet.Motion              = nil
	Bullet.NoEffect            = nil
	Bullet.HandlesOwnIteration = nil

	Ballistics.BulletClient(Bullet, "Init", 0)
end
