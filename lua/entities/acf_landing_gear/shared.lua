DEFINE_BASECLASS("acf_base_scalable")

ENT.ACF_Limit      = 16
ENT.ACF_NoAeroBake = true

ACF.Entities.AutoRegister(2026123102, function()
	MENU_FIELD("String",  "Kind",           {Title = "#acf.menu.fields.acf_landing_gear.kind", Default = "Wheel", Choices = {
		{ Value = "Wheel", Label = "#acf.menu.landing_gear.wheel" },
		{ Value = "Leg", Label = "#acf.menu.landing_gear.leg" },
	}})
	MENU_FIELD("Number",  "WheelDiameter",  {Title = "#acf.menu.fields.acf_landing_gear.wheel_diameter", Min = 4, Max = 60, Default = 16, Decimals = 1})
	MENU_FIELD("Number",  "StrutLength",    {Title = "#acf.menu.fields.acf_landing_gear.strut_length", Min = 6, Max = 150, Default = 30, Decimals = 1})
	MENU_FIELD("Number",  "Reach",          {Title = "#acf.menu.fields.acf_landing_gear.reach", Min = 12, Max = 300, Default = 90, Decimals = 1})
	MENU_FIELD("Number",  "Stroke",         {Title = "#acf.menu.fields.acf_landing_gear.stroke", Min = 1, Max = 40, Default = 8, Decimals = 1})
	MENU_FIELD("String",  "Retract",        {Title = "#acf.menu.fields.acf_landing_gear.retract", Default = "Backward", Choices = {
		{ Value = "Backward", Label = "#acf.menu.landing_gear.backward" },
		{ Value = "Forward", Label = "#acf.menu.landing_gear.forward" },
		{ Value = "Left", Label = "#acf.menu.landing_gear.left" },
		{ Value = "Right", Label = "#acf.menu.landing_gear.right" },
		{ Value = "Fixed", Label = "#acf.menu.landing_gear.fixed" },
	}})
	MENU_FIELD("Number",  "RetractAngle",   {Title = "#acf.menu.fields.acf_landing_gear.retract_angle", Min = 30, Max = 150, Default = 90, Decimals = 0})
	MENU_FIELD("Number",  "RetractTime",    {Title = "#acf.menu.fields.acf_landing_gear.retract_time", Min = 1, Max = 15, Default = 4, Decimals = 1})
	MENU_FIELD("Boolean", "StartRetracted", {Title = "#acf.menu.fields.acf_landing_gear.start_retracted", Default = false})
	MENU_FIELD("Boolean", "Steerable",      {Title = "#acf.menu.fields.acf_landing_gear.steerable", Default = false})
	MENU_FIELD("Number",  "MaxSteer",       {Title = "#acf.menu.fields.acf_landing_gear.max_steer", Min = 5, Max = 80, Default = 45, Decimals = 0})
	MENU_FIELD("Number",  "Camber",         {Title = "#acf.menu.fields.acf_landing_gear.camber", Min = -60, Max = 60, Default = 0, Decimals = 1})
	MENU_FIELD("Boolean", "TaxiDrive",      {Title = "#acf.menu.fields.acf_landing_gear.taxi_drive", Default = false})
	MENU_FIELD("String",  "Design",         {Title = "#acf.menu.fields.design", Default = "US", Choices = ACF.AircraftDesignChoices})
end, "Landing Gear")

ENT.ACF_StaticWireInputs = {
	"Deploy (1 lowers the gear, 0 raises it.)",
	"Brake (0 to 1.)",
	"Steer (-1 to 1, turns the wheel right as far as it's allowed. Steerable gear only.)",
	"Drive (-1 to 1, pushes forward or back on the ground. Gear with a taxi drive only.)",
}

ENT.ACF_StaticWireOutputs = {
	"Deployed (1 when it's down and locked, 0 when it's up, in between while it moves.)",
	"Weight On Wheels (1 while it carries the aircraft.)",
	"Load (Newtons on the strut.)",
	"Compression (How far the strut is pushed in, in percent.)",
	"Entity (The landing gear itself.) [ENTITY]",
}

-- Leg swing while it raises: pitch for forward and back, roll to the sides. For 90 degrees, RetractAngle goes further or less far
ACF.LandingGearSwing = {
	Backward = Angle(90, 0, 0),
	Forward  = Angle(-90, 0, 0),
	Left     = Angle(0, 0, -90),
	Right    = Angle(0, 0, 90),
}

--- Everything about a gear from its menu settings, the same numbers in the menu and on the server. Inches and kg
--- Load ratings go with the tyre: about 12 kg per square inch of wheel, a Cub's 8 in wheel carries 770 kg, an airliner's 50 in one 30 tonnes
--- A leg is one that folds out of a rocket, Reach is how far out its foot goes
function ACF.LandingGearSpecs(Diameter, Length, Stroke, Kind, Reach)
	local Rated  = 12 * Diameter * Diameter
	local Mass   = 0.035 * Rated -- real gear is 3 to 5 percent of what it carries
	local Radius = Diameter * 0.5
	local Leg    = math.max(0.12 * Diameter, 1)

	if Kind == "Leg" then
		local Span  = math.sqrt(Reach * Reach + Length * Length)
		local Girth = Span / 100

		return {
			IsLeg   = true,
			Rated   = Rated,
			Mass    = Mass,
			Housing = 8 * Girth,
			Radius  = Radius,
			Width   = Diameter * 0.8,
			Leg     = 2 * Girth,
			Stroke  = math.min(Stroke, Length * 0.5),
			Length  = Length,
			Reach   = Reach,
			Size    = Vector(8, 38, 8) * Girth,

			-- The strut pushes straight up over the foot
			Top    = Vector(Reach, 0, 0),
			Hub    = Vector(Reach, 0, -Length),
			DragAt = Vector(Reach, 0, -Length) * 0.5,
			Area   = Reach * 22 * Girth,

			HousingMass = Mass * 0.7,
		}
	end

	Stroke = math.min(Stroke, Length * 0.8)

	-- The cylinder the piston slides out of, the part bolted to the airframe
	local Housing = math.max(Length - Stroke - Radius, Length * 0.3)

	return {
		Rated   = Rated,
		Mass    = Mass,
		Housing = Housing,
		Radius  = Radius,
		Width   = math.max(Diameter * 0.32, 1.5),
		Leg     = Leg,
		Stroke  = Stroke,
		Length  = Length,
		Size    = Vector(Leg, Leg, Housing),

		-- Where the leg meets the airframe, and the wheel's middle fully extended, in the gear's own frame
		Top    = Vector(0, 0, Housing * 0.5),
		Hub    = Vector(0, 0, Housing * 0.5 - Length),
		DragAt = Vector(0, 0, Housing * 0.5 - Length),
		Area   = Diameter * math.max(Diameter * 0.32, 1.5) + Leg * Length,
	}
end

function ACF.AircraftLooks.acf_landing_gear(Get)
	local Specs   = ACF.LandingGearSpecs(Get("WheelDiameter"), Get("StrutLength"), Get("Stroke"), Get("Kind"), Get("Reach"))
	local Retract = Get("Retract")

	return Specs.IsLeg and ACF.AircraftModels.rocket_leg_mount or ACF.AircraftModels.gear_strut, Specs.Size, Get("Design"), {
		pivot    = Retract == "Fixed" and 2 or (Retract == "Left" or Retract == "Right") and 1 or 0,
		steering = not Specs.IsLeg and Get("Steerable") and 1 or 0,
	}
end

--- 0 when it's up, 1 when it's down, moving toward the target at its own pace
--- Both realms run this, so the client follows along without being sent every step
function ENT:GetExtend()
	local Now  = CurTime()
	local Last = self.ACF_ExtendTime
	local Cur  = self.ACF_Extend or self:GetNW2Float("ACF_GearTarget", 1)

	if Last == Now then return Cur end

	local Target = self:GetNW2Float("ACF_GearTarget", 1)

	if Last and Cur ~= Target then
		local Step = self:GetNW2Float("ACF_GearRate", 0.25) * (Now - Last)

		Cur = Cur + math.Clamp(Target - Cur, -Step, Step)
	end

	self.ACF_Extend, self.ACF_ExtendTime = Cur, Now

	return Cur
end
