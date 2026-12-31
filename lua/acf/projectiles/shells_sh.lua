-- The pieces ammo types build their shapes from, every size in cm
local GeoPrim     = ACF.GeoPrim
local Projectiles = ACF.Projectiles

--- Adds a primitive to a shape, Offset is where along it the primitive starts
function Projectiles.AddPiece(Parent, Offset, Look, Shape, Params)
	return Parent:AddChild(GeoPrim.New(Shape, Params), Offset):SetLook(Look)
end

local Add = Projectiles.AddPiece

--- A full bore shell with a driving band
--- @param Style table { Look, Nose, Tip?, NoseLook?, FuzeLook?, Stripe? } Nose is its length in calibers, Tip the width of its
--- end from 0 to 1, FuzeLook puts a fuze on it and Stripe paints a ring behind it
function Projectiles.BuildShell(Style, Diameter, Length)
	local Shell  = GeoPrim.New("Group")
	local Radius = Diameter * 0.49 -- The band is what touches the barrel
	local Nose   = math.min(Style.Nose * Diameter, Length * 0.75)
	local Body   = Length - Nose
	local Tail   = math.min(Diameter * 0.25, Body * 0.2)
	local Tip    = Radius * (Style.Tip or 0)
	local Fuze   = Style.FuzeLook and math.min(Diameter * 0.4, Nose * 0.3) or 0

	Add(Shell, 0, Style.Look, "Cone", { Radius = Radius * 0.85, TipRadius = Radius, Height = Tail })
	Add(Shell, Tail, Style.Look, "Cylinder", { Radius = Radius, Height = Body - Tail })
	Add(Shell, Tail + (Body - Tail) * 0.1, "Copper", "Cylinder", { Radius = Diameter * 0.5, Height = math.min(Diameter * 0.15, Body * 0.2) })
	Add(Shell, Body, Style.NoseLook or Style.Look, "Ogive", { Radius = Radius, TipRadius = Tip, Height = Nose - Fuze })

	if Fuze > 0 then
		Add(Shell, Length - Fuze, Style.FuzeLook, "Cone", { Radius = Tip, TipRadius = Tip * 0.4, Height = Fuze })
	end

	if Style.Stripe then
		local Width = math.min(Diameter * 0.15, Body * 0.15)

		Add(Shell, Body - Width, Style.Stripe, "Cylinder", { Radius = Diameter * 0.493, Height = Width })
	end

	return Shell
end

--- A finned bomb with a narrow tail, as fired by mortars
function Projectiles.BuildBomb(Style, Diameter, Length)
	local Bomb   = GeoPrim.New("Group")
	local Radius = Diameter * 0.5
	local Boom   = Length * 0.3
	local Taper  = Length * 0.3
	local Tip    = Radius * 0.3
	local Fuze   = math.min(Diameter * 0.4, Length * 0.1)
	local Nose   = Length * 0.4 - Fuze

	Add(Bomb, 0, "Aluminum", "Cylinder", { Radius = Radius * 0.3, Height = Boom })
	Add(Bomb, 0, "Aluminum", "Fins", { Radius = Radius * 0.3, Span = Radius * 0.65, Chord = Boom * 0.7, TipChord = Boom * 0.5, Thickness = Diameter * 0.02, Count = 8 })
	Add(Bomb, Boom, Style.Look, "Cone", { Radius = Radius * 0.35, TipRadius = Radius, Height = Taper })
	Add(Bomb, Boom + Taper, Style.Look, "Ogive", { Radius = Radius, TipRadius = Tip, Height = Nose })
	Add(Bomb, Length - Fuze, "Steel", "Cone", { Radius = Tip, TipRadius = Tip * 0.4, Height = Fuze })

	if Style.Stripe then
		Add(Bomb, Boom + Taper - Diameter * 0.05, Style.Stripe, "Cylinder", { Radius = Radius * 1.005, Height = Diameter * 0.1 })
	end

	return Bomb
end

--- A long rod with fins, for sabot penetrators and flechettes
function Projectiles.BuildDart(Diameter, Length)
	local Dart = GeoPrim.New("Group")
	local Tip  = math.min(Diameter * 4, Length * 0.25)

	Add(Dart, 0, "Dark", "Cylinder", { Radius = Diameter * 0.5, Height = Length - Tip })
	Add(Dart, Length - Tip, "Steel", "Cone", { Radius = Diameter * 0.5, Height = Tip })
	Add(Dart, 0, "Aluminum", "Fins", { Radius = Diameter * 0.45, Span = Diameter * 0.9, Chord = math.min(Diameter * 4, Length * 0.2), TipChord = Diameter * 1.2, Thickness = Diameter * 0.12, Count = 6 })

	return Dart
end

--- A missile, from its tail the motor, warhead and guidance with a nose over the front
--- @param Stowed boolean Whether its fins are folded against the body, to fit racks and crates
function Projectiles.BuildMissile(Stowed, Diameter, Length, GuidanceLength, WarheadLength)
	local Missile  = GeoPrim.New("Group")
	local Radius   = Diameter * 0.5
	local Nose     = math.min(Diameter * 1.8, Length * 0.4)
	local Body     = Length - Nose
	local Nozzle   = math.min(Diameter * 0.25, Length * 0.05)
	local Motor    = math.Clamp(Length - GuidanceLength - WarheadLength, Nozzle, Body)
	local Warhead  = math.Clamp(Length - GuidanceLength, Motor, Body)
	local IsGuided = GuidanceLength > 0
	local Chord    = math.min(Diameter * 1.6, Length * 0.15)

	local function AddFins(Offset, Scale)
		Add(Missile, Offset, "Aluminum", "Fins", {
			Radius    = Radius * 0.98,
			Span      = Diameter * Scale * (Stowed and 0.08 or 0.8),
			Chord     = Chord * Scale,
			TipChord  = Chord * Scale * 0.5,
			Thickness = Diameter * 0.03,
			Count     = 4,
		})
	end

	Add(Missile, 0, "Dark", "Cone", { Radius = Radius * 0.8, TipRadius = Radius * 0.6, Height = Nozzle })
	Add(Missile, Nozzle, "White", "Cylinder", { Radius = Radius, Height = Motor - Nozzle })
	Add(Missile, Motor, "Olive", "Cylinder", { Radius = Radius, Height = Warhead - Motor })
	Add(Missile, Warhead, "Grey", "Cylinder", { Radius = Radius, Height = Body - Warhead })
	Add(Missile, Body, IsGuided and "Grey" or "Olive", "Ogive", { Radius = Radius, TipRadius = IsGuided and Radius * 0.35 or 0, Height = Nose })

	AddFins(Nozzle, 1)

	if IsGuided then AddFins(Body - Chord * 0.6, 0.6) end

	return Missile
end

--- The case of a round, necked down to the bore if it's any wider
function Projectiles.BuildCase(Bore, Diameter, Length)
	local Case     = GeoPrim.New("Group"):SetLook("Brass")
	local Rim      = math.min(Diameter * 0.06, Length * 0.1)
	local Radius   = Diameter * 0.485
	local Neck     = math.min(Bore * 0.51, Radius)
	local IsNecked = Radius > Neck * 1.03
	local Mouth    = IsNecked and math.min(Bore * 0.35, Length * 0.15) or 0
	local Shoulder = IsNecked and math.min((Diameter - Bore) * 0.8, Length * 0.2) or 0
	local Body     = Length - Rim - Shoulder - Mouth

	Add(Case, 0, nil, "Cylinder", { Radius = Diameter * 0.5, Height = Rim })
	Add(Case, Rim, nil, "Cylinder", { Radius = Radius, Height = Body })

	if IsNecked then
		Add(Case, Rim + Body, nil, "Cone", { Radius = Radius, TipRadius = Neck, Height = Shoulder })
		Add(Case, Length - Mouth, nil, "Cylinder", { Radius = Neck, Height = Mouth })
	end

	return Case
end

--- The propellant of a two piece round, a bag on a short case
function Projectiles.BuildCharge(Diameter, Length)
	local Charge = GeoPrim.New("Group")
	local Base   = math.min(Diameter * 0.3, Length * 0.2)

	Add(Charge, 0, "Brass", "Cylinder", { Radius = Diameter * 0.5, Height = Base })
	Add(Charge, Base, "Cloth", "Cylinder", { Radius = Diameter * 0.47, Height = Length - Base })

	return Charge
end
