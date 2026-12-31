DEFINE_BASECLASS("acf_base_simple")

include("shared.lua")

language.Add("Cleanup_acf_optic", "ACF Optics")
language.Add("Cleaned_acf_optic", "Cleaned up all ACF Optics")
language.Add("SBoxLimit__acf_optic", "You've hit the ACF Optic limit!")

local Forward = Vector(1, 0, 0)
local Turn    = Angle()

-- Turns the head to where the optic looks, only Gen 3's sensor block tilts too
function ENT:PoseHead()
	local Dir   = self:GetNW2Vector("ACF_OpticDir", Forward)
	local Model = self:GetModel()

	if self.PosedDir == Dir and self.PosedModel == Model then return end

	local Wanted = Dir:Angle()
	local Pose   = LerpAngle(math.min(RealFrameTime() * 20, 1), self.Pose or Wanted, Wanted)

	if math.abs(math.AngleDifference(Pose.y, Wanted.y)) + math.abs(math.AngleDifference(Pose.p, Wanted.p)) < 0.05 then
		Pose = Wanted
		self.PosedDir, self.PosedModel = Dir, Model
	end

	self.Pose = Pose

	local Head   = self:LookupBone("head")
	local Sensor = self:LookupBone("sensor")

	if Head then
		Turn:SetUnpacked(0, Pose.y, 0)
		self:ManipulateBoneAngles(Head, Turn)
	end

	if Sensor then
		Turn:SetUnpacked(math.Clamp(math.NormalizeAngle(Pose.p), -60, 35), 0, 0) -- Any further and it hits the turntable
		self:ManipulateBoneAngles(Sensor, Turn)
	end
end

function ENT:Draw()
	self:PoseHead()

	-- A camera looking through this optic sits inside its head
	if EyePos():DistToSqr(self:GetPivot()) < 16 then return end

	BaseClass.Draw(self)
end
