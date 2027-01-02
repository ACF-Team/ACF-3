-- Models of the aircraft parts, and what each country's version of them looks like
local ACF = ACF

ACF.AircraftModels = {}

for _, Name in ipairs({
	"jet_axial", "jet_centrifugal", "jet_turbofan", "jet_pulse", "jet_ram", "jet_motor", "rocket_engine", "burner", "puffer",
	"intake_round", "intake_rectangle", "intake_half", "intake_wedge", "prop_hub", "prop_blade", "prop_duct", "rotor_hub", "rotor_grip",
	"rotor_blade", "gear_strut", "gear_piston", "gear_fork", "gear_link", "gear_wheel", "control_surface",
	"grid_fin", "rocket_leg_mount", "rocket_leg", "rocket_leg_strut", "rocket_leg_ball", "rocket_leg_foot",
}) do
	ACF.AircraftModels[Name] = "models/acf/aircraft/" .. Name .. ".mdl"
end

-- Bodygroup options are numbered in the order the models have them
local Nozzles = { fixed = 0, variable = 1, long = 2, serrated = 3, flat = 4, swivel = 5, multi = 6 }

local Designs = {
	US = { Skin = 0, Cowl = 0, Nozzle = "variable", ModernNozzle = "serrated", ModernVectoring = "flat", Bell = 0, Blade = 1, Spinner = 0, TwoBladeHub = 1, Tip = 2, Leg = 1, SteeredLeg = 1, Tyres = 0 },
	EU = { Skin = 0, Cowl = 1, Nozzle = "variable", Bell = 0, Blade = 1, Spinner = 1, TwoBladeHub = 0, Tip = 1, Leg = 1, SteeredLeg = 0, Tyres = 0 },
	RU = { Skin = 1, Cowl = 2, Nozzle = "long", Bell = 1, Blade = 3, Spinner = 0, TwoBladeHub = 0, Tip = 0, Leg = 0, SteeredLeg = 2, Tyres = 1 },
	CN = { Skin = 2, Cowl = 3, Nozzle = "long", ModernNozzle = "serrated", Bell = 0, Blade = 3, Spinner = 0, TwoBladeHub = 0, Tip = 2, Leg = 0, SteeredLeg = 0, Tyres = 1 },
}

ACF.AircraftDesigns = Designs

ACF.AircraftDesignChoices = {
	{ Value = "US", Label = "#acf.menu.designs.us" },
	{ Value = "EU", Label = "#acf.menu.designs.eu" },
	{ Value = "RU", Label = "#acf.menu.designs.ru" },
	{ Value = "CN", Label = "#acf.menu.designs.cn" },
}

--- The model a jet uses, from its specs
function ACF.GetJetModel(Specs)
	local Models = ACF.AircraftModels

	if Specs.Type == "Pulsejet" then return Models.jet_pulse end
	if Specs.Type == "Ramjet" then return Models.jet_ram end
	if Specs.Type == "Motorjet" then return Models.jet_motor end
	if Specs.Centrifugal then return Models.jet_centrifugal end

	return Specs.Type == "HighBypass" and Models.jet_turbofan or Models.jet_axial
end

--- Bodygroups of a jet
function ACF.GetJetGroups(Specs, Era, Kind, DesignName)
	local Design = Designs[DesignName] or Designs.US
	local Modern = Era == "Modern"
	local Nozzle = "fixed"

	if Kind == "Swivel" then
		Nozzle = "swivel"
	elseif Kind == "MultiNozzle" then
		Nozzle = "multi"
	elseif Kind == "Vectoring" then
		Nozzle = Modern and (Design.ModernVectoring or Design.ModernNozzle) or Design.Nozzle
	elseif Specs.Afterburner then
		Nozzle = Modern and Design.ModernNozzle or Design.Nozzle
	end

	return {
		cowl   = Design.Cowl,
		casing = Era == "Early" and 0 or Specs.Centrifugal and 1 or Modern and 2 or 1,
		nozzle = Nozzles[Nozzle],
	}
end

--- What each part looks like, by class. Get reads one of its menu settings
--- They return its model, size, design and bodygroups
ACF.AircraftLooks = ACF.AircraftLooks or {}

if CLIENT then return end

--- Gives a part its model, skin, bodygroups and size
function ACF.DressAircraftPart(Entity)
	local Model, Size, DesignName, Groups = ACF.AircraftLooks[Entity:GetClass()](function(Name) return Entity:ACF_GetUserVar(Name) end)
	local Design = Designs[DesignName]

	if Entity.ScaleData.Path ~= Model then
		-- The same scale on another model still needs new physics
		Entity.Scale = nil
		Entity:SetScaledModel(Model)
	end

	Entity:SetMaterial("")
	Entity:SetSkin(Design and Design.Skin or 0)

	for Name, Value in pairs(Groups or {}) do
		local ID = Entity:FindBodygroupByName(Name)

		if ID >= 0 then Entity:SetBodygroup(ID, Value) end
	end

	Entity:SetSize(Size)
end
