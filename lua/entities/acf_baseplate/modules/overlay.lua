local function ForceText(Newtons)
	if Newtons < 1000 then return Newtons .. " N" end

	return math.Round(Newtons * 0.001, 1) .. " kN"
end

function ENT:ACF_UpdateOverlayState(State)
	local BaseplateType = self:ACF_GetUserVar("BaseplateType")
	local TypeName = ACF.Classes.GetTypeName(BaseplateType:GetType())

	State:AddKeyValue("Type", BaseplateType.Name)
	State:AddSize("Size", self.BaseplateSize[2], self.BaseplateSize[1], self.BaseplateSize[3])
	State:AddHealth("Health", self.ACF.Health, self.ACF.MaxHealth, "", 1)

	if TypeName == "ACF.Baseplates.Aircraft" then
		State:AddNumber("G-Force Ticks", BaseplateType.GForceTicks)
	end

	if self:ACF_GetUserVar("DisableAltE") then
		State:AddLabel("Alt + E Entry Disabled")
	end

	State:SetDetails(true)
	State:AddKeyValue("Network Optimization", self:ACF_GetUserVar("NetworkOptimization") and "Enabled" or "Disabled")
	State:AddKeyValue("Unfreeze On Entry", self:ACF_GetUserVar("UnfreezeOnEntry") and "Enabled" or "Disabled")

	if TypeName == "ACF.Baseplates.Recreational" then
		State:AddKeyValue("Recreational Explosions", BaseplateType.ExplodeOnCollisions and "Enabled" or "Disabled")
	end

	State:SetDetails(false)

	local Estimate = self.VehicleEstimate

	if not Estimate then return end

	local Mass, Physical = Estimate.Mass, Estimate.PhysicalMass

	State:AddDivider()
	State:AddKeyValue("Mass", ("%s total, %s physical (%s%%)"):format(ACF.FormatMass(Mass), ACF.FormatMass(Physical),
		Mass > 0 and math.Round(Physical / Mass * 100) or 100))

	if BaseplateType.Flies then return end -- The ground figures mean nothing in the air

	State:SetDetails(true)
	State:AddKeyValue("Rolling Resistance", ForceText(Estimate.Rolling))
	State:SetDetails(false)

	if not Estimate.TopSpeed then return end

	State:AddKeyValue("Max Climb", Estimate.Climb .. " degrees in the lowest gear" ..
		(Estimate.GripCaps and ", limited by grip" or ""))
	State:AddKeyValue("Theoretical Top Speed", ("About %s km/h, limited by %s"):format(Estimate.TopSpeed,
		Estimate.Gearing and "gearing at redline" or "rolling resistance"))

	if Estimate.Times then State:AddSpeedSlider("Acceleration", Estimate.TopSpeed, unpack(Estimate.Times)) end
end

local MAX_STRAIN  = 0.6 -- Of its power that a vehicle may need to roll at 60 km/h before its engines count as too weak
local GOOD_STRAIN = 0.4 -- What to aim for instead

local function UpdateWeakEngines(Baseplate, Estimate)
	local Contraption = Baseplate:CFW_GetContraption()
	local Engines     = Contraption and Contraption.entsbyclass.acf_engine or {}
	local Strain      = Estimate and Estimate.Strain or 0
	local IsWeak      = Strain > MAX_STRAIN and not Baseplate:ACF_GetUserVar("BaseplateType").Flies
	local Total       = 0

	for Engine in pairs(Engines) do Total = Total + Engine.PeakPower end

	local Data = IsWeak and { Power = math.Round(Total * Strain / GOOD_STRAIN, -1), IsShared = table.Count(Engines) > 1 } or nil

	for Engine in pairs(Engines) do ACF.Hints.Set(Engine, "engine_weak", IsWeak, Data) end
end

--- Run on a timer, since changes to the vehicle's mass or drivetrain don't notify the baseplate.
function ENT:UpdateVehicleEstimate()
	local Estimate = ACF.Mobility.Estimates.ForVehicle(self)

	UpdateWeakEngines(self, Estimate)

	if ACF.SameData(Estimate, self.VehicleEstimate) then return end

	self.VehicleEstimate = Estimate

	self:UpdateOverlay()
end
