include("shared.lua")

-- The wheel is a sphere to traces. It draws as a tyre, turned by the steering and rolling along, with the piston going up into the leg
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

	-- It's parented, so its own velocity says nothing. Drawing twice in a frame moves it nowhere the second time
	local Pos = self:GetPos()
	local Moved = Pos - (self.ACF_RollPos or Pos)

	if Now - Last > 0.25 then Moved = vector_origin end -- wasn't drawn for a while

	self.ACF_Roll = ((self.ACF_Roll or 0) + Moved:Dot(Heading) / (D * 0.5) * 57.3) % 360
	self.ACF_RollTime, self.ACF_RollPos = Now, Pos

	local M = Matrix()
	local Lean = IsValid(Gear) and ACF.GetGearLean(Gear) or 0
	local Crown = Vector(0, 0, 10.4 / 16 * D)

	-- The same pose as ACF.PoseGearWheel
	if Lean ~= 0 then M:Translate(Vector(0, 0, -ACF.GetCamberDrop(Gear, Lean))) end
	M:Translate(Crown)
	M:Rotate(Angle(0, -Steer, 0))
	M:Rotate(Angle(0, 0, Lean))
	M:Translate(-Crown)
	M:Rotate(Angle(self.ACF_Roll, 0, 0))
	M:Scale(Vector(D / 16, W / 5.12, D / 16))

	self:EnableMatrix("RenderMultiply", M)

	local R = D + 4
	self:SetRenderBounds(Vector(-R, -R, -R), Vector(R, R, R))
	self:DrawModel()

	if not IsValid(Gear) then return end

	local Size = Gear.GetSize and Gear:GetSize()
	if not Size then return end

	-- Where the scissor link sits on the leg, seen from the wheel
	local Upper = self:WorldToLocal(Gear:LocalToWorld(Vector(Size.x * 0.7, 0, Size.z * -0.436)))

	ACF.DrawGearLeg(Gear, self:GetPos(), self:GetAngles(), Steer, Upper.x, Upper.z)
end
