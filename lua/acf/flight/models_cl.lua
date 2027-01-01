-- Drawing helpers for the aircraft parts
local ACF    = ACF
local Shared = {}

local abs, max, min, sqrt, atan2, deg = math.abs, math.max, math.min, math.sqrt, math.atan2, math.deg
local sin, cos, rad = math.sin, math.cos, math.rad

--- One clientside model shared by every part that draws it by hand
function ACF.GetAircraftModel(Name)
	local Model = Shared[Name]

	if not IsValid(Model) then
		Model = ClientsideModel(ACF.AircraftModels[Name], RENDERGROUP_BOTH)
		if not IsValid(Model) then return end

		Model:SetNoDraw(true)
		Shared[Name] = Model
	end

	return Model
end

--- Turns a bone of the model, in the model's own axes. Skips bones the model doesn't have
function ACF.TurnBone(Entity, Name, Turn, Shift)
	local Bones = Entity.ACF_Bones

	if not Bones or Entity.ACF_BonesOf ~= Entity:GetModel() then
		Bones = {}
		Entity.ACF_Bones, Entity.ACF_BonesOf = Bones, Entity:GetModel()
	end

	local ID = Bones[Name]

	if ID == nil then
		ID = Entity:LookupBone(Name) or false
		Bones[Name] = ID
	end

	if not ID then return end

	Entity:ManipulateBoneAngles(ID, Turn)
	if Shift then Entity:ManipulateBonePosition(ID, Shift) end
end

--- Shows a part on the toolgun, with what's set in its menu
function ACF.GhostAircraftPart(Context)
	local function Get(Name) return Context:Get(Name) end

	local function Update()
		-- Settings can change with another page open
		if ACF.Menu.GetGhostClasses() ~= Context.ClassName then return end

		local Model, Size, DesignName, Groups = ACF.AircraftLooks[Context.ClassName](Get)
		local Design = ACF.AircraftDesigns[DesignName]

		ACF.UpdateGhostEntity({ Primary = { Model = Model, Material = "", Scale = Size, Skin = Design and Design.Skin, Groups = Groups } })
	end

	Context:OnChange("ToolgunGhost", nil, Update)
	Update()
end

local DrawScale = Vector()
local Pose = Matrix()

--- Draws a shared model at a place with its own scale. Flip mirrors it across its own Y
function ACF.DrawAircraftModel(Name, Pos, Ang, X, Y, Z, Color_, Skin, Groups, Flip)
	local Model = ACF.GetAircraftModel(Name)
	if not Model then return end

	Pose:Identity()
	DrawScale:SetUnpacked(X, Flip and -Y or Y, Z)
	Pose:Scale(DrawScale)

	Model:EnableMatrix("RenderMultiply", Pose)
	Model:SetRenderOrigin(Pos)
	Model:SetRenderAngles(Ang)
	Model:SetSkin(Skin or 0)
	Model:SetColor(Color_ or color_white)

	if Groups then
		for ID, Value in pairs(Groups) do Model:SetBodygroup(ID, Value) end
	end

	Model:SetupBones()

	if Flip then render.CullMode(MATERIAL_CULLMODE_CW) end
	Model:DrawModel()
	if Flip then render.CullMode(MATERIAL_CULLMODE_CCW) end
end

local Origin = Vector()
local Turned = Angle()

--- How far a gear's wheel leans right now. It straightens out as the gear folds, so it still fits where it went without camber
function ACF.GetGearLean(Gear)
	return Gear:GetNW2Float("ACF_GearLean", 0) * Gear:GetExtend()
end

-- Outline of the tyres in the models, how far out from the middle and how far from the axle. The twin's are the outer one of the two
local Tyre = { { 0.6, 8 }, { 1.6, 7.7 }, { 2.6, 6.5 } }
local Twin = { { 3.8, 8 }, { 4.6, 7.7 }, { 5.3, 6.5 } }

--- How far out of the leg a leaning wheel has to come to still touch the ground, it'd hang over it or sink in otherwise
--- The ground is met where the middle of an unleaned wheel would, straight down the leg, and that may be splayed
function ACF.GetCamberDrop(Gear)
	local Lean = Gear:GetNW2Float("ACF_GearLean", 0)
	if Lean == 0 then return 0 end

	local Scale = Gear:GetNW2Float("ACF_GearDiameter", 16) / 16
	local Width = Gear:GetNW2Float("ACF_GearWidth", 5) / 5.12
	local Splay = Gear:GetNW2Float("ACF_GearSplay", 0)
	local Tilt  = rad(Lean - Splay) -- of the wheel, to the ground
	local Sin, Cos = abs(sin(Tilt)), abs(cos(Tilt))
	local Leg = max(cos(rad(Splay)), 0.5)
	local Low = 0

	for _, Edge in ipairs(Gear:GetNW2Int("ACF_GearTyres", 0) == 2 and Twin or Tyre) do
		Low = max(Low, Edge[2] * Scale * Cos + Edge[1] * Width * Sin)
	end

	return (18.4 * Scale - (10.4 * Scale * cos(Tilt) + Low) / Leg) * Gear:GetExtend()
end

--- Where a gear's wheel and fork are with the steering and the camber on them, from the wheel's middle and the leg's angles
--- They lean from the top of the fork, so that stays on the piston
function ACF.PoseGearWheel(Gear, Pos, Ang, Steer)
	local Crown = 10.4 / 16 * Gear:GetNW2Float("ACF_GearDiameter", 16)
	local Lean  = ACF.GetGearLean(Gear)
	local Top   = Pos + Ang:Up() * (Crown - ACF.GetCamberDrop(Gear))

	Turned:Set(Ang)
	Turned:RotateAroundAxis(Ang:Up(), -Steer)
	Turned:RotateAroundAxis(Turned:Forward(), Lean)

	return Top - Turned:Up() * Crown, Turned
end

--- Piston, fork and scissor links between a gear's cylinder and its wheel
--- Pos is the wheel's middle, Ang the leg's, UpperX and UpperZ where the scissor sits on the cylinder in the leg's frame from there
function ACF.DrawGearLeg(Gear, Pos, Ang, Steer, UpperX, UpperZ)
	local Radius  = Gear:GetNW2Float("ACF_GearDiameter", 16) * 0.5
	local Width   = Gear:GetNW2Float("ACF_GearWidth", 5) / 5.12
	local Piston  = Gear:GetNW2Float("ACF_GearPiston", 10)
	local Leg     = Gear:GetNW2Float("ACF_GearLeg", 2)
	local Length  = Gear:GetNW2Float("ACF_GearLength", 30)
	local Color_  = Gear:GetColor()
	local Skin    = Gear:GetSkin()
	local Scale   = Radius / 8
	local Crown   = 10.4 * Scale
	local Drop    = ACF.GetCamberDrop(Gear)

	local ForkPos, ForkAng = ACF.PoseGearWheel(Gear, Pos, Ang, Steer)

	Origin:Set(Ang:Up())
	Origin:Mul(Crown - Drop)
	Origin:Add(Pos)

	ACF.DrawAircraftModel("gear_piston", Origin, Ang, Leg * 0.5, Leg * 0.5, max(Piston - Crown + Drop, 0.5) / 10, Color_)
	ACF.DrawAircraftModel("gear_fork", ForkPos, ForkAng, Scale, Width, Scale, Color_, Skin, { [1] = Gear:GetNW2Int("ACF_GearLegType", 0), [2] = Gear:GetNW2Bool("ACF_GearDriven", false) and 1 or 0 })

	-- Two links that fold as the piston goes in
	local LowerX, LowerZ = 2.2 * Scale, 9.1 * Scale - Drop
	local Dx, Dz = UpperX - LowerX, UpperZ - LowerZ
	local Dist   = max(sqrt(Dx * Dx + Dz * Dz), 0.1)
	local Full   = max(Length - LowerZ, Dist)
	local Link   = max(min(Full * 0.36, Dist), Dist * 0.51)
	local Out    = sqrt(max(Link * Link - Dist * Dist * 0.25, 0))
	local ElbowX = (UpperX + LowerX) * 0.5 + Out * abs(Dz) / Dist
	local ElbowZ = (UpperZ + LowerZ) * 0.5 - Out * Dx / Dist * (Dz < 0 and -1 or 1)
	local Thick  = Leg * 0.45

	for I = 1, 2 do
		local X, Z = UpperX, UpperZ
		if I == 2 then X, Z = LowerX, LowerZ end

		local LinkPos, LinkAng = LocalToWorld(Vector(X, 0, Z), Angle(deg(atan2(Z - ElbowZ, ElbowX - X)), 0, 0), Pos, Ang)

		ACF.DrawAircraftModel("gear_link", LinkPos, LinkAng, Link / 6, Thick, Thick, Color_)
	end
end

local DiscMaterial = Material("models/acf/aircraft/blur_disc")

--- What fast blades blur into. Strength 0 to 1
function ACF.DrawBlurDisc(Pos, Normal, Diameter, Strength, Spin)
	local Light = render.ComputeLighting(Pos, Normal) + render.GetAmbientLightColor()
	local Color_ = Color(min(Light.x * 160, 200), min(Light.y * 160, 200), min(Light.z * 160, 200), 255 * Strength)

	render.SetMaterial(DiscMaterial)
	render.DrawQuadEasy(Pos, Normal, Diameter, Diameter, Color_, Spin)
	render.DrawQuadEasy(Pos, -Normal, Diameter, Diameter, Color_, -Spin)
end
