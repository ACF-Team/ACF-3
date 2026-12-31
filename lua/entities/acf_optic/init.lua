AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

local ACF         = ACF
local Classes     = ACF.Classes
local Contraption = ACF.Contraption
local Damage      = ACF.Damage
local DefaultType = "ACF.Sensors.Optic.Camera.Gen2"

--===============================================================================================--
-- Spawning and Updating
--===============================================================================================--

do -- Spawning
	function ENT:ACF_PreSpawn(_, _, _, Data)
		self.ACF = {}

		local Sensor = Data and Data.Sensor
		local Class  = Classes.GetTypeByName(Sensor and Sensor.Type or DefaultType) or Classes.GetTypeByName(DefaultType)

		Contraption.SetModel(self, Class.Model)
	end

	-- Looking straight ahead until an optic controller turns it
	function ENT:ACF_OnSpawn()
		self.LookDir = Vector(1, 0, 0)
		self:SetNW2Vector("ACF_OpticDir", self.LookDir)
	end
end

do -- Updating
	function ENT:ACF_PostUpdateEntityData()
		local Sensor = self:ACF_GetUserVar("Sensor")
		local Group  = Classes.GetBaseClass(Sensor:GetType())

		Contraption.SetModel(self, Sensor.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name      = Sensor.Name
		self.ShortName = Sensor.ID
		self.EntType   = Group.Name
		self.ClassType = Group.ID
		self.BaseCost  = Sensor.Cost

		self:ACF_SetEntityName("ACF " .. self.Name)
		self:SetNW2String("ACF_OpticType", Classes.GetTypeName(Sensor:GetType())) -- Its viewer's client draws the class's sensor

		local ZoomMin = self:ACF_GetUserVar("ZoomMin")
		local ZoomMax = self:ACF_GetUserVar("ZoomMax")

		if ZoomMin > ZoomMax then ZoomMin, ZoomMax = ZoomMax, ZoomMin end

		ZoomMin = math.max(ZoomMin, Sensor.MinFOV or 0) -- No narrower than the generation's sensor allows
		ZoomMax = math.max(ZoomMax, ZoomMin)

		self.ZoomMin    = ZoomMin
		self.ZoomMax    = ZoomMax
		self.Priority   = self:ACF_GetUserVar("Priority")

		-- Read by the viewer's client to aim and zoom
		self:SetNW2Float("ACF_OpticZoomMin", ZoomMin)
		self:SetNW2Float("ACF_OpticZoomMax", ZoomMax)
		self:SetNW2Float("ACF_OpticZoomSpeed", self:ACF_GetUserVar("ZoomSpeed"))
		self:SetNW2Float("ACF_OpticZoomSmoothing", self:ACF_GetUserVar("ZoomSmoothing"))
		self:SetNW2Float("ACF_OpticSlewMin", self:ACF_GetUserVar("SlewMin"))
		self:SetNW2Float("ACF_OpticSlewMax", self:ACF_GetUserVar("SlewMax"))
		self:SetNW2Float("ACF_OpticGimbal", self:ACF_GetUserVar("GimbalCone"))

		for _, Name in ipairs({ "MinElevation", "MaxElevation", "MinAzimuth", "MaxAzimuth" }) do
			self:SetNW2Float("ACF_Optic" .. Name, self:ACF_GetUserVar(Name))
		end

		if IsValid(self.Controller) then self.Controller:SortOptics() end

		-- ACF.Activate(self, true) is invoked automatically by ACF_UpdateEntityData after this.

		Contraption.SetMass(self, Sensor.Mass)
	end
end

--===============================================================================================--
-- Meta Funcs
--===============================================================================================--

function ENT:ACF_OnDamage(DmgResult, DmgInfo)
	return Damage.doPropDamage(self, DmgResult, DmgInfo)
end

function ENT:GetCost()
	return self.BaseCost or 0
end

function ENT:Enable()
	if not ACF.CheckLegal(self) then return end

	self:UpdateOverlay()
end

function ENT:Disable() end

function ENT:ACF_UpdateOverlayState(State)
	local Controller = self.Controller

	if not IsValid(Controller) then
		State:AddWarning("Needs an optic controller")
	elseif Controller.Optic == self then
		State:AddSuccess("In use")
	else
		State:AddKeyValue("Controller", "Linked")
	end

	State:AddNumber("Priority", self.Priority)
end

-- Its optic controller moves on to its next optic
function ENT:OnRemove()
	if IsValid(self.Controller) then self.Controller:Unlink(self) end
end
