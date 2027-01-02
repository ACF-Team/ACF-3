AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")

include("shared.lua")

local ACF    = ACF
local Flight = ACF.Flight

local InchToMeter = 0.0254
local GridArea    = 3    -- a grid fin's walls steer about as well as this many plates of its chord, less what they take off each other
local GridDrag    = 0.25 -- Cd over the whole face, from all the wall edges
local HoldTime    = 0.5  -- seconds after the last write of a zero angle that the input still holds the surface

-- What the AIO may use the surface for. A new table every time, so the AIO sees it changed
local function UpdateAxes(Entity)
	local Roll  = Entity:ACF_GetUserVar("Roll") or false
	local Pitch = Entity:ACF_GetUserVar("Pitch") or false
	local Yaw   = Entity:ACF_GetUserVar("Yaw") or false
	local Flaps = Entity:ACF_GetUserVar("Flaps") or false
	local Names = {}

	if Pitch then Names[#Names + 1] = "Pitch" end
	if Roll then Names[#Names + 1] = "Roll" end
	if Yaw then Names[#Names + 1] = "Yaw" end
	if Flaps then Names[#Names + 1] = "Flaps" end

	-- In the flight core's order, nil when it's left to the AIO
	Entity.ACF_Axes     = Names[1] and { Roll, Pitch, Yaw, Flaps = Flaps, Steers = Roll or Pitch or Yaw } or nil
	Entity.ACF_AxesText = Names[1] and table.concat(Names, ", ") or "Automatic"
end

function ENT:ACF_PreSpawn()
	self:SetScaledModel(ACF.AircraftModels.control_surface)
end

function ENT:ACF_PostUpdateEntityData()
	local IsGrid = self:ACF_GetUserVar("Kind") == "GridFin"
	local Span   = self:ACF_GetUserVar("Span")
	local Width  = self:ACF_GetUserVar("Width")

	ACF.DressAircraftPart(self)
	UpdateAxes(self)

	self.ACF_GridArea    = IsGrid and GridArea or nil
	self.ACF_FlightTick  = IsGrid and self.GridTick or nil
	self.GridFace        = Span * Width * InchToMeter * InchToMeter

	-- A grid fin turns about its middle
	self:SetNW2Float("ACF_GridWidth", IsGrid and Width or 0)
	self:SetNW2Float("ACF_DeflectionRate", self:ACF_GetUserVar("Rate"))
	self:SetNW2Float("ACF_Hinge", IsGrid and 0.5 or self:ACF_GetUserVar("Hinge"))
	self:SetTargetDeflection(self.ACF_WantedDeflection or 0)
	self:SetFold(IsGrid and self.ACF_WantsFold)
end

--- Called by the flight core every tick on a grid fin. It's a lot of walls in the wind even when it isn't steering
function ENT:GridTick(State)
	local Pos   = self:GetPos()
	local V     = State.Phys:GetVelocityAtPoint(Pos) * InchToMeter
	local Speed = V:Length()

	local Fold  = self:GetFold()

	-- It doesn't steer until it's all the way out, the strips have to be told
	local Folded = Fold > 0

	if self.ACF_Folded ~= Folded then
		self.ACF_Folded = Folded
		State.HealthStamp = (State.HealthStamp or 0) + 1
	end

	if Speed < 1 or Fold >= 1 or ACF.IsDestroyed(self) then return end

	local Drag = 0.5 * (State.AirDensity or Flight.AirDensity) * Speed * GridDrag * self.GridFace * (1 - Fold)

	Flight.AddForceRaw(State.Base, -V.x * Drag, -V.y * Drag, -V.z * Drag, Pos.x, Pos.y, Pos.z)
end

--- Folds a grid fin down against the body, or swings it back out
function ENT:SetFold(Folded)
	self.ACF_WantsFold = Folded or false

	self:GetFold()
	self:SetNW2Float("ACF_FoldTarget", Folded and 1 or 0)
end

ACF.AddInputAction("acf_control_surface", "Fold", function(Entity, Value)
	if Entity.ACF_GridArea then Entity:SetFold(Value ~= 0) end
end)

--- Moves toward Degrees, held inside the surface's limits
function ENT:SetTargetDeflection(Degrees)
	self.ACF_WantedDeflection = Degrees

	-- Finish the step toward the old target first
	self:GetDeflection()
	self:SetNW2Float("ACF_TargetDeflection", math.Clamp(Degrees, -self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")))
end

ACF.AddInputAction("acf_control_surface", "Deflection", function(Entity, Value)
	Entity.ACF_InputDeflection = Value
	Entity.ACF_InputTime       = CurTime()

	Entity:SetTargetDeflection(Value)
end)

--- Whether the Deflection input holds this surface, a flap that's down for one. The AIO trims around those instead of steering with them.
--- Zero gives it back, unless something keeps writing it
function ENT:IsDeflectionHeld()
	if not self.ACF_InputTime then return false end

	return self.ACF_InputDeflection ~= 0 or CurTime() - self.ACF_InputTime < HoldTime
end

function ENT:Think()
	local Deflection = self:GetDeflection()

	if Deflection ~= self.ACF_OutputDeflection then
		self.ACF_OutputDeflection = Deflection

		WireLib.TriggerOutput(self, "Deflection", Deflection)
		self:UpdateOverlay()
	end

	self:NextThink(CurTime() + 0.1)

	return true
end

function ENT:ACF_UpdateOverlayState(State)
	State:AddNumber("Deflection", math.Round(self:GetDeflection(), 1), " deg")
	State:AddKeyValue("Limits", ("%s up, %s down"):format(self:ACF_GetUserVar("MaxUp"), self:ACF_GetUserVar("MaxDown")))
	State:AddKeyValue("Axes", self.ACF_AxesText or "Automatic")
	State:AddNumber("Rate", self:ACF_GetUserVar("Rate"), " deg/s")
end
