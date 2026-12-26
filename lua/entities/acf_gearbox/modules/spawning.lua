local ACF         	 = ACF
local Contraption 	 = ACF.Contraption
local Clamp       	 = math.Clamp

local IsEntityValid  = ACF.Optimizations.IsEntityValid
local IsPhysObjValid = ACF.Optimizations.IsPhysObjValid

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
		Entity.MinGear      = Gearbox.Gears.Min
		Entity.MaxGear      = MaxGear
		Entity.GearCount    = Entity.MaxGear
		Entity.ScaleMult    = Scale
		Entity.DualClutch   = CanDualClutch and Entity:ACF_GetUserVar("DualClutch") or Gearbox.DualClutch
		Entity.In           = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("input")).Pos), Entity.Shape == "T" and -vector_forward or vector_right)
		Entity.OutL         = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("driveshaftL")).Pos), Entity.Shape == "ST" and vector_left or vector_right)
		Entity.OutR         = ACF.LocalPlane(Entity:WorldToLocal(Entity:GetAttachment(Entity:LookupAttachment("driveshaftR")).Pos), vector_left)
		Entity.HitBoxes     = ACF.GetHitboxes(Gearbox.Model, Scale)

		if CanDualClutch and Entity.DualClutch then
			Entity.Name = Entity.Name .. ", Dual Clutch"
		end

		Entity:ACF_SetEntityName("ACF " .. Entity.Name)

		-- ACF.Activate(Entity, true) is invoked automatically by ACF_UpdateEntityData after this.
		local PhysObj = Entity:GetPhysicsObject()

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
		local Contraption = self:CFW_GetContraption()
		local Baseplate = Contraption and Contraption.ACF_Baseplate
		local HasBaseplate = IsEntityValid(Baseplate)
		local Val = HasBaseplate and Baseplate.DriverCrewMod or ACF.CrewFallbackCoef
		self.DriverCrewMod = Clamp(Val, ACF.CrewFallbackCoef, 1)

		-- Only the torque sent to wheels and effectors is cut, so gearboxes feeding other gearboxes are left alone
		local Penalized = self.DriverCrewMod < 1 and (next(self:ACF_GetUserVar("Wheels") or {}) or next(self:ACF_GetUserVar("Effectors") or {}))

		if Penalized then
			local Penalty = HasBaseplate and Baseplate.DriverPenalty

			self:SetRequirement("gearbox_driver", false, {
				Percent    = math.Round(self.DriverCrewMod * 100),
				Reason     = Penalty and Penalty.Reason or "not part of a baseplate's contraption",
				Baseplate  = HasBaseplate and Baseplate or nil,
				Drivers    = Penalty and Penalty.Drivers,
				Misaligned = Penalty and Penalty.Misaligned,
			})
		else
			self:SetRequirement("gearbox_driver", true)
		end

		return self.DriverCrewMod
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
			Inputs[#Inputs + 1] = "Left Brake (Sets the amount of power given to the left side brakes.)"
			Inputs[#Inputs + 1] = "Right Brake (Sets the amount of power given to the right side brakes.)"
		else
			Inputs[#Inputs + 1] = "Clutch (Sets the percentage of power, from 0 to 1, that will not be passed to the output.)"
			Inputs[#Inputs + 1] = "Brake (Sets the amount of power given to the brakes.)"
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
		self.LoadTicks      = 0
		self.CappedTicks    = 0
		self.LBrake         = 0
		self.RBrake         = 0
		self.ChangeFinished = 0
		self.InGear         = false
		self.Braking        = false
		self.LastBrake      = 0
		self.LastActive     = 0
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

		-- A reconfigure can invalidate existing links (no-op on a fresh spawn).
		if next(self.Engines) then
			for Engine in pairs(self.Engines) do self:Unlink(Engine) self:Link(Engine) end
		end

		if next(self:ACF_GetUserVar("Wheels")) then
			for Wheel in pairs(self:ACF_GetUserVar("Wheels")) do self:Unlink(Wheel) self:Link(Wheel) end
		end

		if next(self.GearboxIn) then
			for Box in pairs(self.GearboxIn) do Box:Unlink(self) Box:Link(self) end
		end

		if next(self:ACF_GetUserVar("GearboxOut")) then
			for Box in pairs(self:ACF_GetUserVar("GearboxOut")) do self:Unlink(Box) self:Link(Box) end
		end

		self:UpdateLinkHints()
	end
end ----------------------------------------------------
