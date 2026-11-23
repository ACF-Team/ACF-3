include("shared.lua")

local Unit = 12 -- hologram models are 12 units across

-- The wheel is a sphere to the physics. It draws as a tyre, turned by the steering and rolling along, with the piston going up into the leg
function ENT:Draw()
	local Gear = self:GetNW2Entity("ACF_Gear")
	local D = self:GetNW2Float("ACF_GearDiameter", 16)
	local W = self:GetNW2Float("ACF_GearWidth", 5)
	local Steer = IsValid(Gear) and Gear:GetNW2Float("ACF_GearSteer", 0) or 0

	-- Roll it along with how far it went the way it points
	local Now = CurTime()
	local Last = self.ACF_RollTime or Now
	local Forward = self:GetForward()
	local Turn = math.rad(-Steer)
	local Heading = Forward * math.cos(Turn) - self:GetRight() * math.sin(Turn)

	self.ACF_Roll = ((self.ACF_Roll or 0) + self:GetVelocity():Dot(Heading) * (Now - Last) / (D * 0.5) * 57.3) % 360
	self.ACF_RollTime = Now

	local M = Matrix()
	M:Rotate(Angle(0, -Steer, 0))
	M:Rotate(Angle(self.ACF_Roll, 0, 0))
	M:Rotate(Angle(0, 0, 90))
	M:Scale(Vector(D / Unit, D / Unit, W / Unit))

	self:EnableMatrix("RenderMultiply", M)

	local R = D + 4
	self:SetRenderBounds(Vector(-R, -R, -R), Vector(R, R, R))
	self:DrawModel()

	-- Piston, up from the middle of the wheel
	local Model = self.ACF_Piston

	if not IsValid(Model) then
		Model = ClientsideModel("models/holograms/hq_cylinder.mdl", RENDERGROUP_OPAQUE)
		Model:SetNoDraw(true)
		Model:SetMaterial("phoenix_storms/metalset_1-2")
		self.ACF_Piston = Model
	end

	local L = self:GetNW2Float("ACF_GearPiston", 10)
	local Thick = self:GetNW2Float("ACF_GearLeg", 2) * 0.7
	local PM = Matrix()

	PM:Translate(Vector(0, 0, L * 0.5))
	PM:Scale(Vector(Thick / Unit, Thick / Unit, L / Unit))

	Model:SetPos(self:GetPos())
	Model:SetAngles(self:GetAngles())
	Model:EnableMatrix("RenderMultiply", PM)
	Model:DrawModel()
end

function ENT:OnRemove()
	if IsValid(self.ACF_Piston) then self.ACF_Piston:Remove() end
end
