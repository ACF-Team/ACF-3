jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

-- Local variables ---------------------------------

local ACF         	 = ACF
local Contraption 	 = ACF.Contraption
local Mobility    	 = ACF.Mobility
local MobilityObj 	 = Mobility.Objects
local Drivetrain  	 = Mobility.Drivetrain
local Ports       	 = Mobility.Ports
local Sizing      	 = Mobility.Sizing
local Estimates   	 = Mobility.Estimates
local Utilities   	 = ACF.Utilities
local Clock       	 = Utilities.Clock
local Notify      	 = Utilities.Notify
local Clamp       	 = math.Clamp
local abs         	 = math.abs
local min         	 = math.min
local max         	 = math.max
local sqrt        	 = math.sqrt
local MaxDistance 	 = ACF.MobilityLinkDistance * ACF.MobilityLinkDistance
local ANGLE_MARGIN   = 0.8 -- Share of the driveshaft angle limit past which a link is about to break
-- N·m on each wheel, past what locks a heavy tank's wheels; a cap keeps wired garbage finite
local MAX_BRAKE      = 1e6

local ENTITY         = FindMetaTable("Entity")

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid

local ENT_ApplyBrakes

do -- Spawn and Update functions -----------------------
	local Classes = ACF.Classes

	-- Gearbox classes are identified by FQN; derive the legacy short id (e.g. "Manual-T") by stripping
	-- the namespace prefix.
	local function ShortName(Class)
		local Name = Classes.GetTypeName(Class):gsub("^ACF%.Gearboxes%.", "")
		return Name
	end

	-- Assembles the menu's flat Gear1..N / FinalDrive (Gear0) keys into the serialized Gears array,
	-- applying the optional legacy-ratio conversion. The class' own VerifyData (automatic shift points,
	-- CVT min/max RPM) runs afterwards. Runs on raw client/dupe data before serialization.
	function ENT.ACF_OnVerifyClientData(ClientData)
		local ID = ClientData.Gearbox
		if istable(ID) then ID = ID.Type end

		local Class = Classes.GetSubtypeByName("ACF.Gearboxes.BaseGearbox", ID)
			or Classes.GetTypeByName("ACF.Gearboxes.2Gear-T")

		if Class.CanSetGears and ClientData.GearAmount ~= nil then
			local Requested = ACF.CheckNumber(ClientData.GearAmount, Class.Gears.Max)
			ClientData.GearAmount = math.Clamp(math.Round(Requested), math.max(1, Class.Gears.Min), Class.Gears.Max)
		end

		local MaxGears = Class.CanSetGears and (Class.MaxGear or ClientData.GearAmount or Class.Gears.Max) or Class.Gears.Max

		local Gears = istable(ClientData.Gears) and ClientData.Gears or {}

		for I = 1, MaxGears do
			local Gear = ACF.CheckNumber(Gears[I])

			if not Gear then
				Gear = ACF.CheckNumber(ClientData["Gear" .. I], I * 0.1)
				ClientData["Gear" .. I] = nil
			end

			Gears[I] = math.Round(Gear, ACF.GearRatioDecimals)
		end

		for I = MaxGears + 1, #Gears do Gears[I] = nil end

		ClientData.Gears = Gears

		local Final = ACF.CheckNumber(ClientData.FinalDrive)
		if not Final then
			Final = ACF.CheckNumber(ClientData.Gear0, 1)
			ClientData.Gear0 = nil
		end

		ClientData.FinalDrive = math.Round(Final, ACF.GearRatioDecimals)

		-- Class-specific verification (automatic ShiftPoints/Reverse, CVT MinRPM/MaxRPM).
		if Class.VerifyData then Class.VerifyData(ClientData, Class) end
	end

	local function GetMass(Model, PhysObj, Class, Gearbox, ScaledMass)
		if Gearbox then return ScaledMass end

		local Volume = PhysObj:GetVolume()
		local Factor = Volume / ModelData.GetModelVolume(Model)

		return math.Round(Class.Mass * Factor)
	end

	local vector_forward = Vector(1, 0, 0)
	local vector_left    = Vector(0, -1, 0)
	local vector_right   = Vector(0, 1, 0)

	local function UpdateGearbox(Entity, Gearbox)
		local Class         = Classes.GetBaseClass(Gearbox:GetType()) -- the group (for EntType/ClassData)
		local CanDualClutch = Gearbox.CanDualClutch
		local Scale         = Entity:ACF_GetUserVar("GearboxScale") or 1
		local MaxGear       = Gearbox.CanSetGears and (Gearbox.MaxGear or Entity:ACF_GetUserVar("GearAmount")) or Gearbox.Gears.Max
		local ScaledMass, _, TorqueRating = ACF.GetGearboxStats(Gearbox.Mass, Scale, Gearbox.MaxTorque)

		Entity.ACF = Entity.ACF or {}

		Entity:SetScaledModel(Gearbox.Model)
		Entity:SetScale(Scale)

		-- Reconstruct the runtime gear/shift tables from the serialized 1-based arrays, carrying the legacy
		-- [0] sentinel slots. The gearbox class' OnSpawn/OnUpdate may extend these (e.g. automatic appends
		-- the reverse gear at GearCount).
		local Gears  = { [0] = 0 }
		local Shifts = { [0] = -1 }

		for I, V in ipairs(Entity:ACF_GetUserVar("Gears") or {}) do Gears[I] = V end
		for I, V in ipairs(Entity:ACF_GetUserVar("ShiftPoints") or {}) do Shifts[I] = V end

		Entity.Gears              = Gears
		Entity.ShiftPoints        = Shifts
		Entity.FinalDrive         = Entity:ACF_GetUserVar("FinalDrive")
		Entity.Reverse            = Entity:ACF_GetUserVar("Reverse")
		Entity.MinRPM             = Entity:ACF_GetUserVar("MinRPM")
		Entity.MaxRPM             = Entity:ACF_GetUserVar("MaxRPM")
		Entity.GearboxScale       = Scale
		Entity.GearAmount         = MaxGear
		Entity.GearboxRealisticRatio = Entity:ACF_GetUserVar("GearboxRealisticRatio")

		Entity.Name         = Gearbox.Name
		Entity.ShortName    = ShortName(Gearbox:GetType())

		local SplitID       = string.Split(Entity.ShortName, "-")
		Entity.Shape        = SplitID[#SplitID]

		Entity.EntType      = Class and Class.Name or Gearbox.Name
		Entity.ClassData    = Class
		Entity.DefaultSound = Gearbox.Sound
		Entity.SoundPath    = Entity.SoundPath or Gearbox.Sound
		Entity.SwitchTime   = math.Clamp(Gearbox.Switch * Scale, 0.1, 1)
		Entity.MaxTorque    = TorqueRating
		Entity.RatedEfficiency = Gearbox.Efficiency
		Entity.BaseTorque   = Gearbox.MaxTorque
		Entity.MinGear      = Gearbox.Gears.Min
		Entity.MaxGear      = MaxGear
		Entity.GearCount    = Entity.MaxGear
		Entity.ScaleMult    = Scale
		Entity.DualClutch   = CanDualClutch and Entity:ACF_GetUserVar("DualClutch") or Gearbox.DualClutch
		Entity.In           = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("input")).Pos), Entity.Shape == "T" and -vector_forward or vector_right)
		Entity.OutL         = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("driveshaftL")).Pos), Entity.Shape == "ST" and vector_left or vector_right)
		Entity.OutR         = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("driveshaftR")).Pos), vector_left)
		Entity.SingleOutput = Entity.OutL.Pos == Entity.OutR.Pos -- Both attachments mark the same shaft end
		Entity.HitBoxes     = ACF.GetHitboxes(Gearbox.Model, Scale)

		-- A straight clutch's left plane faces back past its input
		if Entity.SingleOutput then Entity.OutL = Entity.OutR end

		if CanDualClutch and Entity.DualClutch then
			Entity.Name = Entity.Name .. ", Dual Clutch"
		end

		Entity:ACF_SetEntityName("ACF " .. Entity.Name)

		ACF.Activate(Entity, true)

		local PhysObj = Entity.ACF.PhysObj

		if IsPhysObjValid(PhysObj) then
			local Mass = GetMass(Gearbox.Model, PhysObj, Class, Gearbox, ScaledMass)

			Contraption.SetMass(Entity, Mass)
		end

		Entity:ChangeGear(1)

		-- ChangeGear doesn't update GearRatio if the gearbox is already in gear 1
		Entity.GearRatio = Entity.Gears[1] * Entity.FinalDrive
		Entity:SendRatio()
	end

	function ENT:UpdateDriverMod()
		local Live = self.ACF_LiveData -- Not there yet while spawning

		return Mobility.Driver.Update(self, Live and (next(Live.Wheels) or next(Live.Effectors)))
	end

	local function CheckRopes(Entity, Target)
		local NiceName = Target == "Wheels" and "Prop" or "Gearbox"
		local Ropes = Entity:ACF_GetUserVar(Target)

		if not next(Ropes) then return end

		local Contraption = Entity:CFW_GetContraption()
		local IsAircraft  = Contraption and Contraption:ACF_IsAircraft()

		local function BreakLink(Ent, Link, Reason, Extra)
			Entity:Unlink(Ent)
			Mobility.BrokenLinks.Add(Entity, Ent, Reason, Link:GetOrigin(), Ent.In and Ent.In.Pos or Vector())
			Notify.EntityWarning(Ent, "Gearbox to " .. NiceName .. " connection broken", Reason .. "!" .. (Extra or ""),
				ACF.Diagnostics.Get("link_broken").Ponder)
		end

		for Ent, Link in pairs(Ropes) do
			local OutPos = Entity:LocalToWorld(Link:GetOrigin())
			local InPos = Ent.In and Ent:LocalToWorld(Ent.In.Pos) or Ent:GetPos()

			-- make sure it is not stretched too far
			if OutPos:Distance(InPos) > Link.RopeLen * 1.5 then
				BreakLink(Ent, Link, "Excessive distance")
				continue
			end

			local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

			if Excessive then
				BreakLink(Ent, Link, "Excessive driveshaft angle (" .. math.Round(Angle) .. " of " .. ACF.MaxDriveshaftAngle .. " deg)")
				continue
			end

			if IsAircraft then
				local WheelPhys = Ent:GetPhysicsObject()
				-- We check the physical stress of the BoxPhys.
				-- If the stress is greater than half the mass of the BoxPhys,
				-- we break the link connection and return.
				-- This prevents aircraft baseplates from being used on grounded
				-- vehicles.
				local Stress = math.max(WheelPhys:GetStress())
				if Stress > 15 then
					BreakLink(Ent, Link, "Excess stress on linked props", "\n(aircraft baseplates cannot have wheel-like gearbox connections)")
					continue
				end
			end
		end
	end

	-- Torque and brakes skip parented wheels, frozen ones and one the gearbox is parented to, frozen wheels only count
	-- while the vehicle itself moves, since whole vehicles are usually frozen while they are built
	local function CheckWheels(Entity)
		local Unusable

		if next(Entity:ACF_GetUserVar("Wheels")) then
			local Chassis = Entity:GetAncestor()
			local BoxPhys = Chassis:GetPhysicsObject()
			local Moving  = IsPhysObjValid(BoxPhys) and BoxPhys:IsMotionEnabled()

			for Wheel in pairs(Entity:ACF_GetUserVar("Wheels")) do
				local Reason

				if IsValid(Wheel:GetParent()) then
					Reason = "Parented"
				elseif Wheel == Chassis then
					Reason = "Carrying this gearbox"
				elseif Moving then
					local Phys = Wheel:GetPhysicsObject()

					if IsPhysObjValid(Phys) and not Phys:IsMotionEnabled() then Reason = "Frozen" end
				end

				if Reason then
					Unusable = Unusable or {}
					Unusable[#Unusable + 1] = { Wheel = Wheel, Reason = Reason }
				end
			end
		end

		Entity:SetRequirement("gearbox_wheels_free", not Unusable, Unusable and { Wheels = Unusable })
	end

	local function AddBentShaft(Bent, Angle, From, FromPos, To, ToPos)
		Bent[#Bent + 1] = { Angle = math.Round(Angle), From = From, FromPos = FromPos, To = To, ToPos = ToPos }
	end

	-- Covers the engines linked into this gearbox too, since engines only check their links while running
	local function CheckAngles(Entity)
		local Warn = ACF.MaxDriveshaftAngle * ANGLE_MARGIN
		local Bent

		for Engine in pairs(Entity.Engines) do
			if IsEntityValid(Engine) then
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Entity, Entity.In, Engine, Engine.Out)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Engine, Engine.Out.Pos, Entity, Entity.In.Pos)
				end
			end
		end

		for _, Links in ipairs({ Entity:ACF_GetUserVar("GearboxOut"), Entity:ACF_GetUserVar("Wheels") }) do
			for Ent, Link in pairs(Links) do
				local _, Angle = ACF.IsDriveshaftAngleExcessive(Ent, Ent.In, Link)

				if Angle > Warn then
					Bent = Bent or {}
					AddBentShaft(Bent, Angle, Entity, Link:GetOrigin(), Ent, Ent.In and Ent.In.Pos or Vector())
				end
			end
		end

		Entity:SetRequirement("driveshaft_angle", not Bent, Bent and { Links = Bent, Limit = ACF.MaxDriveshaftAngle })
	end

	local OVERSIZED = 1.1 -- Rating over the most that can ever reach it past which a gearbox is far too big

	-- Rechecked by the clock, as the engines and gearboxes ahead decide it and changing them never touches
	-- this one
	local function CheckSizing(Entity)
		local Rating = Entity.MaxTorque
		local Most   = Sizing.GetMostInput(Entity)
		local Scale, ScaleRating = Sizing.GetScaleFor(Entity, Most)
		local Under  = Most > Rating
		local Maxed  = Under and ScaleRating < Most
		local Over   = Most > 0 and Rating > Most * OVERSIZED and Scale < Entity.ScaleMult
		local Data   = (Under or Over) and {
			Most    = math.Round(Most),
			Rating  = math.Round(Rating),
			Percent = math.Round(Most / Rating * 100),
			Scale   = Scale,
		}

		if Under then
			local Source, Mult = Sizing.GetMultiplier(Entity)

			Data.Source     = Source
			Data.Multiplier = Mult and math.Round(Mult, 1)
		end

		ACF.Hints.Set(Entity, "gearbox_undersized", Under and not Maxed, Data)
		ACF.Hints.Set(Entity, "gearbox_undersized_max", Maxed, Data)
		ACF.Hints.Set(Entity, "gearbox_oversized", Over, Data)
	end

	-- By the clock for the same reason, and as the vehicle's mass changes without telling it
	local function UpdateWheelEstimate(Entity)
		local Estimate = Estimates.ForGearbox(Entity)

		if ACF.SameData(Estimate, Entity.WheelEstimate) then return end

		Entity.WheelEstimate = Estimate

		Entity:UpdateOverlay()
	end

	function ENT:ACF_SetupWireIO(Inputs, Outputs)
		local Gearbox = self:GetGearbox()

		if Gearbox then
			if Gearbox.SetupInputs  then Gearbox.SetupInputs(self, Inputs) end
			if Gearbox.SetupOutputs then Gearbox.SetupOutputs(self, Outputs) end
		end

		if self.DualClutch then
			Inputs[#Inputs + 1] = "Left Clutch (Sets the percentage of power, from 0 to 1, that will not be passed to the left side output.)"
			Inputs[#Inputs + 1] = "Right Clutch (Sets the percentage of power, from 0 to 1, that will not be passed to the right side output.)"
			Inputs[#Inputs + 1] = "Left Brake (Sets the brake torque, in N·m, on each left side wheel.)"
			Inputs[#Inputs + 1] = "Right Brake (Sets the brake torque, in N·m, on each right side wheel.)"
		else
			Inputs[#Inputs + 1] = "Clutch (Sets the percentage of power, from 0 to 1, that will not be passed to the output.)"
			Inputs[#Inputs + 1] = "Brake (Sets the brake torque, in N·m, on each wheel.)"
		end
	end

	-- Type-specific runtime cleanup (was the "Cleanup Gearbox Data" ACF_On*Entity hooks). Runs after the
	-- gearbox class' OnSpawn/OnUpdate has set the Automatic/CVT flags.
	local function CleanupData(Entity)
		if not Entity.Automatic then Entity.Reverse = nil end
		if not Entity.CVT then Entity.MinRPM = nil; Entity.MaxRPM = nil end

		Entity:SetBodygroup(1, Entity.DualClutch and 1 or 0)
	end

	-------------------------------------------------------------------------------

	-- Spawn-only init (runs before Entity:Spawn(), so the model is ready for physics).
	function ENT:ACF_PreSpawn(_, _, _, ClientData)
		self.ACF            = {}
		self.Engines        = {}
		self.GearboxIn      = {}
		self.TotalReqTq     = 0
		self.TorqueOutput   = 0
		self.LBrake         = 0
		self.RBrake         = 0
		self.ChangeFinished = 0
		self.InGear         = false
		self.Braking        = false
		self.LastBrake      = 0
		self.LClutch        = 1
		self.RClutch        = 1

		-- ClientData isn't verified yet here; resolve defensively for the pre-spawn model. On dupes the
		-- Gearbox field arrives nested ({Type,Data}) and falls through to the default - PostUpdate fixes it.
		local ID = ClientData.Gearbox
		if istable(ID) then ID = ID.Type end

		local Gearbox = Classes.GetSubtypeByName("ACF.Gearboxes.BaseGearbox", ID)
			or Classes.GetTypeByName("ACF.Gearboxes.2Gear-T")

		self:SetScaledModel(Gearbox.Model)

		duplicator.ClearEntityModifier(self, "mass")
		self.DriverCrewMod = ACF.CrewFallbackCoef

		-- Drivers let gearboxes apply full torque to wheels; poll the baseplate's driver crew.
		ACF.AugmentedTimer(function(cfg) self:UpdateDriverMod(cfg) end, function() return IsEntityValid(self) end, nil, {MinTime = 0.1, MaxTime = 0.25})
	end

	function ENT.ACF_CheckSpawnLimit(Player)
		return Player:CheckLimit("_acf_gearbox")
	end

	-- Runs before each reconfigure (and is fired by the framework before deserialize, while the OLD
	-- gearbox config is still live), letting the previous gearbox class tear down its runtime state.
	function ENT:ACF_OnEntityLast()
		local Gearbox = self:GetGearbox()
		if Gearbox and Gearbox.OnLast then Gearbox.OnLast(self) end
	end

	function ENT:ACF_PostUpdateEntityData()
		local Gearbox = self:GetGearbox()

		UpdateGearbox(self, Gearbox)

		-- Gearbox class init (automatic/CVT set up shift/drive state). OnSpawn == OnUpdate for these.
		local Init = Gearbox.OnUpdate or Gearbox.OnSpawn
		if Init then Init(self) end

		CleanupData(self)

		-- A reconfigure can invalidate existing links (no-op on a fresh spawn). Each is redone on the ports
		-- it joined, as picking them again could turn a link around.
		for _, Engine in ipairs(table.GetKeys(self.Engines)) do self:Unlink(Engine) self:Link(Engine) end
		for _, Wheel in ipairs(table.GetKeys(self:ACF_GetUserVar("Wheels"))) do
			self:Unlink(Wheel)
			self:Link(Wheel)
		end
		for _, Box in ipairs(table.GetKeys(self.GearboxIn)) do Box:Unlink(self) Box:LinkOutput(self) end
		for _, Box in ipairs(table.GetKeys(self:ACF_GetUserVar("GearboxOut"))) do
			self:Unlink(Box)
			self:LinkOutput(Box)
		end

		self:UpdateLinkHints()
	end

	function ENT:ACF_PostSpawn()
		timer.Create("ACF Gearbox Clock " .. self:EntIndex(), 3, 0, function()
			if IsEntityValid(self) then
				CheckRopes(self, "GearboxOut")
				CheckRopes(self, "Wheels")
				CheckWheels(self)
				CheckAngles(self)
				CheckSizing(self)
				UpdateWheelEstimate(self)
				self:UpdateLinkHints()
			else
				timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
			end
		end)
	end

	ACF.RegisterLinkSource("acf_gearbox", "GearboxIn")
	ACF.RegisterLinkSource("acf_gearbox", "GearboxOut", nil, true)
	ACF.RegisterLinkSource("acf_gearbox", "Engines")
	ACF.RegisterLinkSource("acf_gearbox", "Wheels", nil, true)
end ----------------------------------------------------

do -- Inputs -------------------------------------------
	local function SetCanApplyBrakes(Gearbox)
		local CanApply = Gearbox.LBrake ~= 0 or Gearbox.RBrake ~= 0

		if CanApply ~= Gearbox.Braking then
			Gearbox.Braking = CanApply

			ENT_ApplyBrakes(Gearbox)
		end
	end

	ACF.AddInputAction("acf_gearbox", "Gear", function(Entity, Value)
		if Entity.Automatic then
			Entity:ChangeDrive(Value)
		else
			Entity:ChangeGear(Value)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Gear Up", function(Entity, Value)
		if not tobool(Value) then return end

		if Entity.Automatic then
			Entity:ChangeDrive(Entity.Drive + 1)
		else
			Entity:ChangeGear(Entity.Gear + 1)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Gear Down", function(Entity, Value)
		if not tobool(Value) then return end

		if Entity.Automatic then
			Entity:ChangeDrive(Entity.Drive - 1)
		else
			Entity:ChangeGear(Entity.Gear - 1)
		end
	end)

	ACF.AddInputAction("acf_gearbox", "Clutch", function(Entity, Value)
		Entity.LClutch = Clamp(1 - Value, 0, 1)
		Entity.RClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Left Clutch", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.LClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Right Clutch", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.RClutch = Clamp(1 - Value, 0, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Lock", function(Entity, Value)
		if Entity.DiffSlip == nil then return end

		Entity.DiffLocked = Value ~= 0

		Entity:UpdateLinkHints() -- A locked differential no longer loses its drive to a side linked to nothing
	end)

	ACF.AddInputAction("acf_gearbox", "Brake", function(Entity, Value)
		Entity.LBrake = Clamp(Value, 0, MAX_BRAKE)
		Entity.RBrake = Clamp(Value, 0, MAX_BRAKE)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Left Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.LBrake = Clamp(Value, 0, MAX_BRAKE)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "Right Brake", function(Entity, Value)
		if not Entity.DualClutch then return end

		Entity.RBrake = Clamp(Value, 0, MAX_BRAKE)

		SetCanApplyBrakes(Entity)
	end)

	ACF.AddInputAction("acf_gearbox", "CVT Ratio", function(Entity, Value)
		if not Entity.CVT then return end

		if Entity.GearboxRealisticRatio and Value ~= 0 then Value = 1 / Value end
		Entity.CVTRatio = Value ~= 0 and Clamp(Value, ACF.MinCVTRatioLegacy, ACF.MaxCVTRatioLegacy) or Value
	end)

	ACF.AddInputAction("acf_gearbox", "Steer Rate", function(Entity, Value)
		if not Entity.DoubleDiff then return end

		Entity.SteerRate = Clamp(Value, -1, 1)
	end)

	ACF.AddInputAction("acf_gearbox", "Hold Gear", function(Entity, Value)
		if not Entity.Automatic then return end

		Entity.Hold = tobool(Value)
	end)

	ACF.AddInputAction("acf_gearbox", "Shift Speed Scale", function(Entity, Value)
		if not Entity.Automatic then return end

		Entity.ShiftScale = Clamp(Value, 0.1, 1.5)
	end)

	-- Any input may move its gearing or clutches, which its drivetrain otherwise doesn't read again; wrapped
	-- in the class's own table, so gearboxes that already cached it see this too
	for Name, Action in pairs(ACF.GetInputActions("acf_gearbox")) do
		ACF.AddInputAction("acf_gearbox", Name, function(Entity, Value)
			Action(Entity, Value)

			Entity.ACF_GearingDirty = true
		end)
	end
end ----------------------------------------------------

do -- Linking ------------------------------------------
	local function GenerateLinkTable(Entity, Target)
		local InPos = Target.In and Target.In.Pos or Vector()
		local InPosWorld = Target:LocalToWorld(InPos)
		local Side, Plane = Ports.GetSide(Entity, InPosWorld)
		local OutPos = Plane.Pos

		local OutPosWorld = Entity:LocalToWorld(OutPos)
		local Excessive, Angle = ACF.IsDriveshaftAngleExcessive(Target, Target.In, Entity, Plane)
		if Excessive then
			Mobility.LinkFailure.Angle(Entity, Plane, Target, Target.In, Angle)

			return nil, Angle
		end

		local Link	= MobilityObj.Link(Entity, Target)

		Link:SetOrigin(OutPos)
		Link:SetTargetPos(InPos)
		Link.OutDirection = Plane.Dir
		Link.Side = Side
		Link.RopeLen = (OutPosWorld - InPosWorld):Length()

		return Link, Angle
	end

	local function LinkWheel(Gearbox, Wheel)
		if Gearbox:ACF_GetUserVar("Wheels")[Wheel] then return false, "This wheel is already linked to this gearbox!" end
		if Gearbox:GetPos():DistToSqr(Wheel:GetPos()) > MaxDistance then
			Mobility.LinkFailure.Distance(Gearbox, Wheel)

			return false, "This wheel is too far away from this gearbox!"
		end

		local Link, DriveshaftAngle = GenerateLinkTable(Gearbox, Wheel)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(DriveshaftAngle) .. " deg)" end

		Gearbox:ACF_GetUserVar("Wheels")[Wheel] = Link
		if not Wheel.ACF_Gearboxes then Wheel.ACF_Gearboxes = {} end
		Wheel.ACF_Gearboxes[Gearbox] = Link

		Wheel:CallOnRemove("ACF_GearboxUnlink" .. Gearbox:EntIndex(), function()
			if IsEntityValid(Gearbox) then
				Gearbox:Unlink(Wheel)
			end
		end)

		Mobility.BrokenLinks.Clear(Gearbox, Wheel)

		ACF.UpdateWheelAxes(Wheel)
		Drivetrain.Invalidate(Gearbox)

		Gearbox:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return true, "Wheel linked successfully!"
	end

	-- Loops are allowed: the drivetrain solves them, and gears that disagree bind against each other as real
	-- ones would
	local function LinkOutput(Gearbox, Target)
		if Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target:ACF_GetUserVar("GearboxOut")[Gearbox] then
			return false, "These gearboxes are already linked to each other!"
		end
		if Gearbox:GetPos():DistToSqr(Target:GetPos()) > MaxDistance then
			Mobility.LinkFailure.Distance(Gearbox, Target)

			return false, "These gearboxes are too far away from each other!"
		end

		local Link, DriveshaftAngle = GenerateLinkTable(Gearbox, Target)

		if not Link then return false, "Cannot link due to excessive driveshaft angle! (" .. math.Round(DriveshaftAngle) .. " deg)" end

		Gearbox:ACF_GetUserVar("GearboxOut")[Target] = Link
		Target.GearboxIn[Gearbox]  = true

		Mobility.BrokenLinks.Clear(Gearbox, Target)
		Drivetrain.Invalidate(Gearbox, Target)

		Gearbox:UpdateLinkHints()
		Target:UpdateLinkHints()
		Gearbox:InvalidateClientInfo()

		return true, ("Gearbox linked, the %s drives the %s."):format(Gearbox.Name, Target.Name)
	end

	--- Links its output into the target's input, whichever way they face; for links whose direction is
	--- already known.
	--- @param Target entity
	function ENT:LinkOutput(Target)
		return LinkOutput(self, Target)
	end

	-- The one whose output faces the other's input drives it, whichever was picked first
	local function LinkGearbox(A, B)
		if A:ACF_GetUserVar("GearboxOut")[B] or B:ACF_GetUserVar("GearboxOut")[A] then
			return false, "These gearboxes are already linked to each other!"
		end

		local Source, Target = Ports.PickGearboxes(A, B)

		return LinkOutput(Source, Target)
	end

	ACF.RegisterClassLink("acf_gearbox", "prop_physics", LinkWheel)
	ACF.RegisterClassLink("acf_gearbox", "acf_gearbox", LinkGearbox)
	ACF.RegisterClassLink("acf_gearbox", "tire", LinkWheel)
end ----------------------------------------------------

do -- Unlinking ----------------------------------------
	local function UnlinkWheel(Gearbox, Wheel)
		if Gearbox:ACF_GetUserVar("Wheels")[Wheel] then
			local Link = Gearbox:ACF_GetUserVar("Wheels")[Wheel]

			if IsValid(Link.Rope) then
				Link.Rope:Remove()
			end

			Gearbox:ACF_GetUserVar("Wheels")[Wheel] = nil

			-- The axis is derived from this table
			if Wheel.ACF_Gearboxes then Wheel.ACF_Gearboxes[Gearbox] = nil end

			Wheel:RemoveCallOnRemove("ACF_GearboxUnlink" .. Gearbox:EntIndex())

			ACF.UpdateWheelAxes(Wheel)
			Drivetrain.Invalidate(Gearbox)

			Gearbox:UpdateLinkHints()
			Gearbox:InvalidateClientInfo()

			return true, "Wheel unlinked successfully!"
		end

		if Wheel.ACF_Gearboxes and Wheel.ACF_Gearboxes[Gearbox] then
			Wheel.ACF_Gearboxes[Gearbox] = nil
		end

		return false, "This wheel is not linked to this gearbox!"
	end

	local function UnlinkGearbox(Gearbox, Target)
		local GearboxToTarget = Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target.GearboxIn[Gearbox]
		local TargetToGearbox = Target:ACF_GetUserVar("GearboxOut")[Gearbox] or Gearbox.GearboxIn[Target]

		if GearboxToTarget or TargetToGearbox then
			local Link = Gearbox:ACF_GetUserVar("GearboxOut")[Target] or Target:ACF_GetUserVar("GearboxOut")[Gearbox]

			if IsValid(Link.Rope) then
				Link.Rope:Remove()
			end

			Gearbox.GearboxIn[Target]  = nil
			Gearbox:ACF_GetUserVar("GearboxOut")[Target] = nil
			Target.GearboxIn[Gearbox]  = nil
			Target:ACF_GetUserVar("GearboxOut")[Gearbox] = nil

			Drivetrain.Invalidate(Gearbox, Target)

			Gearbox:UpdateLinkHints()
			Target:UpdateLinkHints()
			Gearbox:InvalidateClientInfo()

			return true, "Gearbox unlinked successfully!"
		end

		return false, "These gearboxes are not linked to each other!"
	end

	ACF.RegisterClassUnlink("acf_gearbox", "prop_physics", UnlinkWheel)
	ACF.RegisterClassUnlink("acf_gearbox", "acf_gearbox", UnlinkGearbox)
	ACF.RegisterClassUnlink("acf_gearbox", "tire", UnlinkWheel)
end ----------------------------------------------------

do -- Overlay Text -------------------------------------
	local Round = math.Round

	-- Torque readings are nominal, the same units as engine torque, since that is what the rating holds back
	local function TorqueText(Torque)
		return ("%s Nm / %s ft-lb"):format(Round(Torque), Round(Torque * ACF.NmToFtLb))
	end

	local function EfficiencyText(Gearbox)
		local Rated   = Round(Gearbox.RatedEfficiency * 100)
		local Current = Round(Gearbox:GetEfficiency() * 100)

		if Current >= Rated then return Rated .. "% of input" end

		return Current .. "% of input, due to damage"
	end

	local function ClutchText(Engagement, Rating, Slipping)
		if Engagement <= 0 then return "Disengaged" end

		return ("%s%% engaged, holds %s Nm, %s"):format(Round(Engagement * 100), Round(Engagement * Rating),
			Slipping and "slipping" or "locked")
	end

	local function DiffText(Gearbox)
		local Slip = Gearbox.DiffSlip

		if Gearbox.DiffLocked then return "Locked by input" end
		if Slip >= 1 then return "Open" end
		if Slip <= 0 then return "Locked (0% slip)" end

		local Bias = (2 - Slip) / Slip -- Most torque one side may get over the other

		return ("%s%% slip, bias up to %s:1, %s"):format(Round(Slip * 100), Round(Bias, 1),
			Gearbox.DiffSlipping and "slipping" or "holding")
	end

	function ENT:ACF_UpdateOverlayState(State)
		local Final     = ACF.ConvertGearRatio(self.FinalDrive, self.GearboxRealisticRatio)
		local Rating    = self.MaxTorque
		local Input     = self.TorqueOutput

		local RatioFormat = self.GearboxRealisticRatio and "Driver/Driven (Realistic)" or "Driven/Driver (Legacy)"
		State:AddNumber("Scale", self.ScaleMult)
		State:AddNumber("Current Gear", self.Gear)
		State:AddDivider()
		if self.ClassData.WriteGearOverlay then
			self.ClassData.WriteGearOverlay(self, State)
		else
			local Gears = self.Gears

			for I = 1, self.MaxGear do
				local Ratio = ACF.ConvertGearRatio(Gears[I], self.GearboxRealisticRatio)
				State:AddGearRatio("Gear " .. I, Ratio, "", not self.GearboxRealisticRatio)
			end
		end
		State:AddDivider()
		State:AddNumber("Final Drive", Final)
		State:AddKeyValue("Ratio", RatioFormat)
		State:AddDivider()
		State:AddKeyValue("Torque Rating", TorqueText(Rating))
		State:AddKeyValue("Efficiency", EfficiencyText(self))
		local Share  = Round(Input / Rating * 100)
		local Capped = self.InputCapped and ", slipping at rating" or ""

		State:AddKeyValue("Input Torque", ("%s Nm, %s%% of rating%s"):format(Round(Input), Share, Capped))

		if self.DualClutch then
			State:AddKeyValue("Left Clutch", ClutchText(self.LClutch, Rating, self.LeftSlipping))
			State:AddKeyValue("Right Clutch", ClutchText(self.RClutch, Rating, self.RightSlipping))
		else
			State:AddKeyValue("Clutch",
				ClutchText(self.LClutch, Rating, self.LeftSlipping or self.RightSlipping))
		end

		if self.DiffSlip then
			State:AddKeyValue("Differential", DiffText(self))
		end

		local Estimate = self.WheelEstimate

		if Estimate then
			State:AddDivider()
			State:AddKeyValue("Engine to Wheels", Estimate.Reduction == Estimate.TopReduction
				and Estimate.Reduction .. ":1"
				or ("%s:1 in the lowest gear, %s:1 in top gear"):format(Estimate.Reduction, Estimate.TopReduction))
			State:AddKeyValue("Wheel Torque", TorqueText(Estimate.WheelTorque))
			State:AddKeyValue("Speed at Redline", Estimate.RedlineSpeed .. " km/h in top gear")
		end
	end
end ----------------------------------------------------

do -- Gear Shifting ------------------------------------
	local Sounds = Utilities.Sounds

	-- Handles gearing for automatic gearboxes. 0 = Neutral, 1 = Drive, 2 = Reverse
	function ENT:ChangeDrive(Value)
		Value = Clamp(math.floor(Value), 0, 2)

		if self.Drive == Value then return end

		self.Drive = Value

		self:ChangeGear(Value == 2 and self.GearCount or Value)
	end

	function ENT:SendRatio()
		self.LastRatio = self.GearRatio

		local Ratio = ACF.ConvertGearRatio(self.GearRatio, self.GearboxRealisticRatio, ACF.GearRatioDecimals)

		WireLib.TriggerOutput(self, "Ratio", Ratio)
	end

	function ENT:ChangeGear(Value)
		Value = Clamp(math.floor(Value), self.MinGear, self.GearCount)

		if self.Gear == Value then return end

		self.Gear           = Value
		self.InGear         = false
		self.GearRatio      = self.Gears[Value] * self.FinalDrive
		self.ChangeFinished = Clock.CurTime + self.SwitchTime

		local SoundPath  = self.SoundPath

		if SoundPath ~= "" then
			local Pitch = self.SoundPitch and Clamp(self.SoundPitch * 100, 0, 255) or 100
			local Volume = self.SoundVolume or 0.5

			Sounds.SendSound(self, SoundPath, 70, Pitch, Volume)
		end

		WireLib.TriggerOutput(self, "Current Gear", Value)

		self:SendRatio()
	end
end ----------------------------------------------------

do -- Movement -----------------------------------------
	-- ACF.Mobility.Drivetrain decides the torque passed; the gearbox keeps its gearing current and reports
	-- the result

	--- @param InputRPM number
	--- @param LockedRPM number?
	function ENT:UpdateGearing(InputRPM, LockedRPM, SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		if SelfTbl.ChangeFinished < Clock.CurTime then
			SelfTbl.InGear = true
		end

		local Gear = SelfTbl.Gear

		if SelfTbl.CVT and Gear == 1 then
			local Gears = SelfTbl.Gears

			if SelfTbl.CVTRatio > 0 then
				Gears[1] = SelfTbl.CVTRatio
			else
				local MinRPM = SelfTbl.MinRPM
				local Range  = SelfTbl.MaxRPM - MinRPM

				-- The ratio that agrees with the speed it causes, as locked the input only turns as fast as
				-- the ratio sets; a motor driving it backwards shifts it the same way
				local OutputRPM = abs((LockedRPM or InputRPM) * Gears[1])

				Gears[1] = Clamp((sqrt(MinRPM * MinRPM + 4 * Range * OutputRPM) - MinRPM) / (2 * Range),
					SelfTbl.ClassData.LowestRatio, 1)
			end

			local GearRatio = Gears[1] * SelfTbl.FinalDrive
			SelfTbl.GearRatio = GearRatio

			if SelfTbl.LastRatio ~= GearRatio then self:SendRatio() end
		end

		if SelfTbl.Automatic and SelfTbl.Drive == 1 and SelfTbl.InGear then
			local PhysVel = self:GetAncestor():GetPhysicsObject():GetVelocity():Length()

			if not SelfTbl.Hold and Gear ~= SelfTbl.MaxGear and PhysVel > (SelfTbl.ShiftPoints[Gear] * SelfTbl.ShiftScale) then
				self:ChangeGear(Gear + 1)
			elseif PhysVel < (SelfTbl.ShiftPoints[Gear - 1] * SelfTbl.ShiftScale) then
				self:ChangeGear(Gear - 1)
			end
		end
	end

	function ENT:GetEfficiency(SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		-- Internal torque loss from damage
		local Loss = Clamp(((1 - 0.4) / 0.5) * ((SelfTbl.ACF.Health / SelfTbl.ACF.MaxHealth) - 1) + 1, 0.4, 1)

		return Loss * SelfTbl.RatedEfficiency
	end

	function ENT:GetRatedEfficiency()
		return self.RatedEfficiency -- Undamaged, as a gearbox is sized for when it is whole
	end

	--- Ratio of the gear the torque multiplies most in, steering a double differential aside.
	function ENT:GetLowestRatio()
		local Gears  = self.Gears
		local Lowest = math.huge

		for I = 1, self.GearCount do
			local Gear = abs(Gears[I] or 0)

			if self.CVT and I == 1 then Gear = self.CVTRatio > 0 and ACF.MinCVTRatioLegacy or self.ClassData.LowestRatio end
			if Gear > 0 then Lowest = min(Lowest, Gear) end
		end

		return Lowest * abs(self.FinalDrive)
	end

	--- Ratio of the gear the output turns fastest in.
	function ENT:GetHighestRatio()
		local Gears   = self.Gears
		local Highest = 0

		for I = 1, self.GearCount do
			local Gear = abs(Gears[I] or 0)

			if self.CVT and I == 1 then Gear = ACF.MaxCVTRatioLegacy end

			Highest = max(Highest, Gear)
		end

		return Highest * abs(self.FinalDrive)
	end

	--- A double differential steers by slowing one side, then reversing it.
	--- @param Side number
	function ENT:GetSideRatio(Side, SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		local GearRatio = SelfTbl.GearRatio
		local SteerRate = SelfTbl.SteerRate

		if not SelfTbl.DoubleDiff or not SteerRate or SteerRate == 0 then return GearRatio end

		local Rate = SteerRate * 2

		if Side == 0 then return GearRatio * (min(0, Rate) + 1) end

		return GearRatio * (1 - max(0, Rate))
	end

	--- @param Torque number
	--- @param Capped boolean
	--- @param LeftSlip boolean
	--- @param RightSlip boolean
	function ENT:RecordTorque(Torque, Capped, LeftSlip, RightSlip, SelfTbl)
		SelfTbl = SelfTbl or self:GetTable()

		SelfTbl.TorqueOutput  = Torque
		SelfTbl.TotalReqTq    = Torque -- Read by acfTorqueOut
		SelfTbl.InputCapped   = Capped
		SelfTbl.LeftSlipping  = LeftSlip
		SelfTbl.RightSlipping = RightSlip

		-- Already queued for when the cooldown ends
		if SelfTbl.OverlayCooldown and SelfTbl.QueueOverlay then return end

		self:UpdateOverlay()
	end
end ----------------------------------------------------

do -- Braking ------------------------------------------
	-- The drivetrain brakes every wheel with the torque set on its side; braking only has to keep it
	-- stepping. An engine keeps its own going, but a gearbox braking on its own has nothing else to. The
	-- chain keeps going while braking, so relinking, a paste or a repair can't leave a gearbox reading Brake
	-- with no brakes working.
	function ENT_ApplyBrakes(self)
		local SelfTbl = ENTITY.GetTable(self)

		if not SelfTbl.Braking then return end
		-- One chain per gearbox, however often braking starts
		if SelfTbl.LastBrake == Clock.CurTime then return end

		SelfTbl.LastBrake = Clock.CurTime

		if next(SelfTbl.ACF_LiveData.Wheels) then Drivetrain.Run(self, SelfTbl) end

		timer.Simple(Clock.DeltaTime, function()
			if not IsEntityValid(self) then return end

			ENT_ApplyBrakes(self)
		end)
	end
	ENT.ApplyBrakes = ENT_ApplyBrakes
end ----------------------------------------------------

do	-- NET SURFER 2.0
	util.AddNetworkString("ACF_RequestGearboxInfo")
	util.AddNetworkString("ACF_InvalidateGearboxInfo")

	function ENT:InvalidateClientInfo()
		net.Start("ACF_InvalidateGearboxInfo")
			ACF.WriteEntity(self)
		net.Broadcast()
	end

	net.Receive("ACF_RequestGearboxInfo", function(_, Ply)
		local Entity = ACF.ReadEntity()

		if IsEntityValid(Entity) and Entity:GetClass() == "acf_gearbox" then
			local Inputs = {}
			local OutputL = {}
			local OutputR = {}
			local In = Entity.In.Pos
			local OutL = Entity.OutL.Pos
			local OutR = Entity.OutR.Pos

			local SingleTargets, CoupleTargets =
				{ Entity.GearboxIn, Entity.Engines },
				{ Entity:ACF_GetUserVar("GearboxOut"), Entity:ACF_GetUserVar("Wheels"), Entity:ACF_GetUserVar("Effectors") }

			for _, Singles in ipairs(SingleTargets) do
				if next(Singles) then
					for E in pairs(Singles) do
						Inputs[#Inputs + 1] = E:EntIndex()
					end
				end
			end

			-- Each output also says whether its shaft is close to the angle limit, so the client can color it
			local Warn = ACF.MaxDriveshaftAngle * ANGLE_MARGIN

			for _, Couples in ipairs(CoupleTargets) do
				if next(Couples) then
					for E, L in pairs(Couples) do
						local _, Angle = ACF.IsDriveshaftAngleExcessive(E, E.In, L)
						local Output   = { Index = E:EntIndex(), Bent = Angle > Warn }

						if L.Side == 0 then
							OutputL[#OutputL + 1] = Output
						else
							OutputR[#OutputR + 1] = Output
						end
					end
				end
			end

			net.Start("ACF_RequestGearboxInfo")
				ACF.WriteEntity(Entity)

				net.WriteVector(In)
				net.WriteVector(OutL)
				net.WriteVector(OutR)

				net.WriteUInt(#Inputs, 6)
				net.WriteUInt(#OutputL, 6)
				net.WriteUInt(#OutputR, 6)

				if next(Inputs) then
					for _, E in ipairs(Inputs) do
						net.WriteUInt(E, MAX_EDICT_BITS)
					end
				end

				if next(OutputL) then
					for _, Output in ipairs(OutputL) do
						net.WriteUInt(Output.Index, MAX_EDICT_BITS)
						net.WriteBool(Output.Bent)
					end
				end

				if next(OutputR) then
					for _, Output in ipairs(OutputR) do
						net.WriteUInt(Output.Index, MAX_EDICT_BITS)
						net.WriteBool(Output.Bent)
					end
				end

				local Hints = Entity.ACF_Hints

				local Sizing = Hints and (Hints.gearbox_undersized or Hints.gearbox_undersized_max)

				net.WriteBool(Sizing ~= nil)
			net.Send(Ply)
		end
	end)
end

do -- Miscellaneous ------------------------------------
	function ENT:Enable()
		if self.Automatic then
			self:ChangeDrive(self.OldGear)
		else
			self:ChangeGear(self.OldGear)
		end

		self.OldGear = nil

		self:UpdateOverlay()
	end

	function ENT:Disable()
		self.OldGear = self.Automatic and self.Drive or self.Gear

		if self.Automatic then
			self:ChangeDrive(0)
		else
			self:ChangeGear(0)
		end

		self:UpdateOverlay()
	end

	local OUTPUT_FIELDS = { "Wheels", "GearboxOut", "Effectors" }

	-- A differential gives both sides the same torque, so unless its slip or its input locks it a side driving
	-- nothing takes all of it
	local function HasEmptySide(Gearbox)
		local Slip = Gearbox.DiffSlip

		if not Slip or Slip <= 0 or Gearbox.DiffLocked then return false end

		local Left, Right = false, false

		for _, Field in ipairs(OUTPUT_FIELDS) do
			for _, Link in pairs(Gearbox:ACF_GetUserVar(Field)) do
				if Link.Side == 0 then Left = true else Right = true end
			end
		end

		return Left ~= Right
	end

	function ENT:UpdateLinkHints()
		ACF.Hints.Set(self, "gearbox_no_input", not (next(self.Engines) or next(self.GearboxIn)))
		ACF.Hints.Set(self, "gearbox_no_output", not (next(self:ACF_GetUserVar("Wheels"))
			or next(self:ACF_GetUserVar("GearboxOut")) or next(self:ACF_GetUserVar("Effectors"))))
		ACF.Hints.Set(self, "differential_empty_side", HasEmptySide(self))
	end

	function ENT:GetCost()
		local SelfTbl = self:GetTable()

		return ACF.GetGearboxCost(SelfTbl.ClassData, SelfTbl.MaxTorque, SelfTbl.MaxGear)
	end

	-- Prevent people from changing bodygroup
	function ENT:CanProperty(_, Property)
		return Property ~= "bodygroups"
	end

	-- Remove-only teardown. Captured by AutoRegisterV2 as OrigOnRemove; the generated OnRemove runs
	-- ACF_OnEntityLast (which fires the gearbox class' OnLast) + WireLib cleanup around this.
	function ENT:OnRemove(IsFullUpdate)
		if IsFullUpdate then return end

		for Engine in pairs(self.Engines) do
			self:Unlink(Engine)
		end

		for Wheel in pairs(self:ACF_GetUserVar("Wheels") or {}) do
			self:Unlink(Wheel)

			ACF.ReleaseWheelTorqueAxis(Wheel)
		end

		for Gearbox in pairs(self.GearboxIn) do
			Gearbox:Unlink(self)
		end

		timer.Remove("ACF Gearbox Clock " .. self:EntIndex())
	end
end ----------------------------------------------------
