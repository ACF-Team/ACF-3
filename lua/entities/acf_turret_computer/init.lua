AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")

include("shared.lua")

-- Local Vars

local ACF			= ACF
local Contraption	= ACF.Contraption
local Classes		= ACF.Classes
local Utilities		= ACF.Utilities
local Debug			= ACF.Debug
local Sounds		= Utilities.Sounds
local Clock			= Utilities.Clock

local DefaultType = "ACF.Turrets.Computer.Direct"

do	-- Spawn and Update funcs
	-- Appends the selected computer's item-specific wire IO (e.g. the direct
	-- computer's superelevation in/output). Re-run from ACF_PostUpdateEntityData
	-- once the item is known, since the generated wire setup runs pre-deserialize.
	function ENT:ACF_SetupWireIO(Inputs, Outputs)
		local Computer = self:ACF_GetUserVar("Computer")
		if not Computer then return end

		if Computer.SetupInputs  then Computer.SetupInputs(self, Inputs) end
		if Computer.SetupOutputs then Computer.SetupOutputs(self, Outputs) end
	end

	function ENT.ACF_CheckSpawnLimit(Player)
		return Player:CheckLimit("_acf_turret")
	end

	function ENT:ACF_PostSpawn(Player)
		if IsValid(Player) then
			Player:AddCount("_acf_turret", self)
		end

		ACF.Hints.Set(self, "turret_computer_no_gun", true)
	end

	function ENT:ACF_PreSpawn(_, _, _, Data)
		self.ACF = {}

		local Sel   = Data and Data.Computer
		local Class = Classes.GetTypeByName(Sel and Sel.Type or DefaultType) or Classes.GetTypeByName(DefaultType)

		Contraption.SetModel(self, Class.Model)
	end

	function ENT:ACF_PostUpdateEntityData()
		local Computer = self:ACF_GetUserVar("Computer")
		local Class    = Computer:GetType()
		local Group    = Classes.GetBaseClass(Class)

		Contraption.SetModel(self, Computer.Model)

		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)

		self.Name         = Computer.Name
		self.ShortName    = Computer.ID
		self.EntType      = Group.Name
		self.Class        = Group.ID
		self.Computer     = Computer.ID
		self.Active       = true

		self.ComputerInfo = Computer.ComputerInfo
		self.Status       = "Ready"

		self:HaltSimulation()

		self.NextRun      = Clock.CurTime

		self:ACF_SetEntityName("ACF " .. self.Name)
		self:SetNWString("Class", self.Class)

		-- ACF.Activate(self, true) is invoked automatically by ACF_UpdateEntityData after this.

		local Health    = self.ACF.Health
		local MaxHealth = self.ACF.MaxHealth
		self.DamageScale = (Health and MaxHealth) and math.max((Health / (MaxHealth * 0.75)) - 0.25 / 0.75, 0) or 1

		Contraption.SetMass(self, Computer.Mass)
	end
end

do	-- Metamethods and other important stuff
	do	-- Overlay stuff
		function ENT:ACF_UpdateOverlayState(State)
			local Gun = self:ACF_GetUserVar("Gun")

			if IsValid(Gun) then
				State:AddKeyValue("Linked to", tostring(Gun))
			end

			if self.Status then
				State:AddKeyValue("Status", self.Status)
			end

			WireLib.TriggerOutput(self, "Status", self.Status)
		end
	end

	do	-- Link/unlink
		ACF.RegisterLinkSource("acf_turret_computer", "Gun", true, true)

		-- Gun links

		ACF.RegisterClassLink("acf_turret_computer", "acf_gun", function(This, Gun)
			if IsValid(This:ACF_GetUserVar("Gun")) then return false, "This computer already has a gun linked!" end

			This:ACF_SetUserVar("Gun", Gun)

			-- Removing the gun does not unlink it on its own
			Gun:CallOnRemove("ACF_TurretComputer" .. This:EntIndex(), function()
				if IsValid(This) and This:ACF_GetUserVar("Gun") == Gun then This:Unlink(Gun) end
			end)

			ACF.Hints.Set(This, "turret_computer_no_gun", false)

			This:UpdateOverlay(true)

			return true, "Ballistic Computer linked successfully."
		end)

		ACF.RegisterClassUnlink("acf_turret_computer", "acf_gun", function(This, Gun)
			local Linked = This:ACF_GetUserVar("Gun")

			if not IsValid(Linked) then return false, "This computer doesn't have a gun linked!" end
			if Linked ~= Gun then return false, "This computer isn't linked to this gun!" end

			This:ACF_SetUserVar("Gun", nil)

			Gun:RemoveCallOnRemove("ACF_TurretComputer" .. This:EntIndex())

			ACF.Hints.Set(This, "turret_computer_no_gun", true)

			This:UpdateOverlay(true)

			return true, "Ballistic Computer unlinked successfully."
		end)
	end

	do	-- Wire stuff
		ACF.AddInputAction("acf_turret_computer", "Calculate", function(Entity, Value)
			if Entity.Disabled then return end

			if tobool(Value) == true then
				if not Entity.Thinking then Entity:StartSimulation(false) end
			else
				Entity:HaltSimulation("Halted by user")
			end
		end)

		ACF.AddInputAction("acf_turret_computer", "Calculate Superelevation", function(Entity, Value)
			if Entity.Disabled then return end

			if tobool(Value) == true then
				if not Entity.Thinking then Entity:StartSimulation(true) end
			else
				Entity:HaltSimulation("Halted by user")
			end
		end)
	end

	do	-- Simulation stuff
		-- Starts fresh simulation with fresh data
		function ENT:StartSimulation(OneShot)
			if Clock.CurTime < self.NextRun then return end
			local Gun = self:ACF_GetUserVar("Gun")
			if not IsValid(Gun) then return end

			local BD = Gun.BulletData

			if BD.AmmoType == "Empty" then return end

			self.Status = "Calculating..."

			local LocalPosition = self.Inputs["Position"].Value - Gun:LocalToWorld(Gun.Muzzle)

			local StartAngle	= Angle(0, 0, 0)

			local AngleToTarget = LocalPosition:GetNormalized():Angle()
			AngleToTarget:Normalize()

			if self.ComputerInfo.HighArc then
				StartAngle = Angle(math.Clamp(Lerp(0.25, -90, AngleToTarget.p), -89, -45), AngleToTarget.y, 0)
			else
				StartAngle	= Angle(AngleToTarget.p, AngleToTarget.y, 0)
			end

			StartAngle:Normalize()

			if Debug.SetDeveloperLevel(2) then
				Debug.SetTarget(self:CPPIGetOwner())
				Debug.Line(Gun:LocalToWorld(Gun.Muzzle), Gun:LocalToWorld(Gun.Muzzle) + StartAngle:Forward() * 32, 3, Color(255, 0, 0), true)
			end

			self.SimData	= {
				MuzzleVel		= BD.MuzzleVel,
				DragCoef		= BD.DragCoef,
				DragDiv			= ACF.DragDiv,
				Accel			= ACF.Gravity,

				StartAngle		= StartAngle,
				Flight			= StartAngle:Forward() * BD.MuzzleVel * ACF.MeterToInch,
				Pos				= Vector(),
				NextPos			= Vector(),
				Error			= Vector(),
				Spread			= Gun.Spread,

				StartPos		= Gun:LocalToWorld(Gun.Muzzle),
				TargetPos		= self.Inputs["Position"].Value,
				AdjustedTargetPos	= self.Inputs["Position"].Value,
				RelativeVel		= self.Inputs["Velocity"].Value,

				FlightDistance	= 0,
				FlightTime		= 0,
				TotalTime		= 0,

				DeltaTime		= self.ComputerInfo.DeltaTime,
				EndTime			= Clock.CurTime + self.ComputerInfo.MaxThinkTime,
				LastMaxTime		= self.ComputerInfo.MaxThinkTime,
				StartTime		= Clock.CurTime,
				IsOneShot		= OneShot
			}

			self.Thinking	= true

			self:UpdateOverlay()
		end

		-- Adjusts simulation trajectory using data from the last iteration, then restarts
		function ENT:AdjustSimulation()
			local Sim = self.SimData

			self.Thinking = false
			self.Status = "Processing..."

			self:UpdateOverlay()

			local ElapsedTime		= Clock.CurTime - Sim.StartTime

			if not self.ComputerInfo.HighArc then
				if Sim.Pos:DistToSqr(Sim.AdjustedTargetPos - Sim.StartPos) < ((((Sim.FlightDistance + (Sim.RelativeVel * ElapsedTime):Length()) / 100) * self.ComputerInfo.CalcError) ^ 2) then

					WireLib.TriggerOutput(self, "Elevation", Sim.StartAngle.p)
					WireLib.TriggerOutput(self, "Flight Time", Sim.FlightTime)

					if Sim.IsOneShot then
						self:HaltSimulation("Super elevation calculated!")

						return false
					end

					WireLib.TriggerOutput(self, "Angle", Sim.StartAngle)

					local Gun = self:ACF_GetUserVar("Gun")

					if self.ComputerInfo.Constant and tobool(self.Inputs["Calculate"].Value) and IsValid(Gun) then
						local Position = self.Inputs["Position"].Value
						local Velocity = self.Inputs["Velocity"].Value

						-- Keep up with the target, unless the inputs were only given once
						if Position ~= Sim.TargetPos or Velocity ~= Sim.RelativeVel then
							Sim.Error       = Sim.Error + Sim.TargetPos - Position -- The aim point itself hasn't moved
							Sim.TargetPos   = Position
							Sim.RelativeVel = Velocity
							Sim.StartTime   = Clock.CurTime
							ElapsedTime     = 0
						end

						Sim.AdjustedTargetPos = Sim.TargetPos + (Sim.RelativeVel * (ElapsedTime + Sim.FlightTime))

						Sim.StartPos				= Gun:LocalToWorld(Gun.Muzzle)

						Sim.Error					= Sim.Error + (Sim.AdjustedTargetPos - (Sim.StartPos + Sim.Pos))

						local LocalPosition			= (Sim.TargetPos - Sim.StartPos) + Sim.Error

						local AngleToTarget			= LocalPosition:GetNormalized():Angle()
						AngleToTarget:Normalize()

						local StartAngle			= Angle(AngleToTarget.p, AngleToTarget.y, 0)

						self.SimData.StartAngle		= StartAngle
						self.SimData.Flight			= StartAngle:Forward() * Sim.MuzzleVel * ACF.MeterToInch

						self.SimData.TargetPosition	= LocalPosition
						self.SimData.StraightDistance = LocalPosition:Length()

						self.SimData.Pos			= Vector()

						self.SimData.FlightDistance	= 0
						self.SimData.FlightTime		= 0

						self.SimData.LastMaxTime	= self.ComputerInfo.MaxThinkTime
						self.SimData.EndTime		= Clock.CurTime + self.ComputerInfo.MaxThinkTime

						self.Status = "Tracking"
						self:UpdateOverlay()

						self.Thinking = true

						return true
					else
						self:HaltSimulation("Firing solution found!")

						return false
					end
				else
					Sim.AdjustedTargetPos		= Sim.TargetPos + (Sim.RelativeVel * (ElapsedTime + Sim.FlightTime))

					Sim.Error					= Sim.Error + (Sim.AdjustedTargetPos - (Sim.StartPos + Sim.Pos))

					local LocalPosition			= (Sim.TargetPos - Sim.StartPos) + Sim.Error

					local AngleToTarget			= LocalPosition:GetNormalized():Angle()
					AngleToTarget:Normalize()

					local StartAngle			= Angle(AngleToTarget.p, AngleToTarget.y, 0)

					self.SimData.StartAngle		= StartAngle
					self.SimData.Flight			= StartAngle:Forward() * Sim.MuzzleVel * ACF.MeterToInch

					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Cross(Sim.StartPos + LocalPosition, 3, 5, Color(0, 0, 255), true)
					end

					self.SimData.Pos			= Vector()

					self.SimData.FlightDistance	= 0
					self.SimData.FlightTime		= 0

					self.SimData.LastMaxTime	= self.SimData.LastMaxTime * 0.9
					self.SimData.EndTime		= math.max(self.SimData.EndTime, Clock.CurTime + self.SimData.LastMaxTime)

					self.Thinking				= true

					self.Status = "Adjusting..."
					self:UpdateOverlay()

					return true
				end
			else
				if Sim.Pos:DistToSqr(Sim.AdjustedTargetPos - Sim.StartPos) < ((((Sim.FlightDistance + (Sim.RelativeVel * ElapsedTime):Length()) / 100) * self.ComputerInfo.CalcError) ^ 2) then

					WireLib.TriggerOutput(self, "Angle", Sim.StartAngle)
					WireLib.TriggerOutput(self, "Flight Time", Sim.FlightTime)

					self:HaltSimulation("Firing solution found!")

					return false
				else
					Sim.AdjustedTargetPos = Sim.TargetPos + (Sim.RelativeVel * (ElapsedTime + Sim.FlightTime))

					local CorrectLateralDistance	= Sim.StartPos:Distance2D(Sim.AdjustedTargetPos)

					local LateralDistance	= Sim.StartPos:Distance2D(Sim.StartPos + Sim.Pos)

					local ErrorDir2D	= ((Sim.TargetPos - (Sim.StartPos + Sim.Pos)) * Vector(1, 1, 0)):GetNormalized()
					local ErrorDist		= (Sim.StartPos + Sim.Pos):Distance2D(Sim.TargetPos)

					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Line(Sim.StartPos + Sim.Pos, (Sim.StartPos + Sim.Pos) + ErrorDir2D * ErrorDist, 3, Color(255, 0, 0), true)
					end

					local LocalPosition = (Sim.AdjustedTargetPos - Sim.StartPos)

					local AngleToTarget = LocalPosition:GetNormalized():Angle()
					AngleToTarget:Normalize()
					local NextAngle			= -90 + (Sim.StartAngle.p - -90) * (CorrectLateralDistance / math.max(1, LateralDistance))
					if NextAngle > -25 then self:HaltSimulation("Target unable to be reached!") return false end
					AngleToTarget.p			= math.Clamp(NextAngle, -90, -25)

					local StartAngle	= Angle(AngleToTarget.p, AngleToTarget.y, 0)

					self.SimData.StartAngle		= StartAngle
					self.SimData.Flight			= StartAngle:Forward() * Sim.MuzzleVel * ACF.MeterToInch

					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Cross(Sim.StartPos + LocalPosition, 3, 5, Color(0, 0, 255), true)
					end

					self.SimData.Pos			= Vector()

					self.SimData.FlightDistance	= 0
					self.SimData.FlightTime		= 0

					self.SimData.LastMaxTime	= self.SimData.LastMaxTime * 0.9
					self.SimData.EndTime		= math.max(self.SimData.EndTime, Clock.CurTime + self.SimData.LastMaxTime)

					self.Thinking = true

					self.Status = "Adjusting..."
					self:UpdateOverlay()

					return true
				end

			end
		end

		-- Stops the simulation in its tracks and begins cooldown
		function ENT:HaltSimulation(Reason)
			self.Thinking	= false
			self.SimData	= nil

			if Reason then
				self.Status = Reason
			else
				self.Status = "Ready"
			end

			self.NextRun = Clock.CurTime + self.ComputerInfo.Delay

			self:UpdateOverlay()
		end

		-- Actually runs the simulation, can call AdjustSimulation if it thinks the target has been reached
		function ENT:RunSimulation()
			local Sim			= self.SimData

			local DeltaTime		= Sim.DeltaTime
			local Drag			= Sim.Flight:GetNormalized() * (Sim.DragCoef * Sim.Flight:LengthSqr()) / Sim.DragDiv
			local Correction	= 0.5 * (Sim.Accel - Drag) * DeltaTime

			Sim.NextPos			= Sim.Pos + ACF.Scale * DeltaTime * (Sim.Flight + Correction)
			Sim.Flight			= Sim.Flight + (Sim.Accel - Drag) * DeltaTime

			local FlightDistance	= Sim.Pos:Distance(Sim.NextPos)

			Sim.TotalTime		= Sim.TotalTime + DeltaTime

			if Debug.SetDeveloperLevel(2) then
				Debug.SetTarget(self:CPPIGetOwner())
				Debug.Line(Sim.StartPos + Sim.Pos, Sim.StartPos + Sim.NextPos, 5, ColorRand(false), true)
			end

			local Dir = (Sim.NextPos - Sim.Pos):GetNormalized()

			if not self.ComputerInfo.HighArc then
				-- Gets the closest point in a line segment (current step of the trajectory)
				local Point = Sim.Pos + (((Sim.AdjustedTargetPos - Sim.StartPos) - Sim.Pos):Dot(Dir)) / (Dir:Dot(Dir)) * Dir

				if (Dir:Dot(Point - Sim.Pos) >= 0) and (Dir:Dot(Point - Sim.NextPos) <= 0) then

					local Ratio = (Sim.Pos:Distance(Point)) / FlightDistance
					Sim.FlightTime	= Sim.FlightTime + (DeltaTime * Ratio)

					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Line(Sim.StartPos + Sim.Pos, Sim.StartPos + Sim.NextPos, 8, Color(0, 255, 0), true)
						Debug.Cross(Sim.StartPos + Sim.Pos, 15, 8, Color(255, 0, 0), true)
					end

					Sim.Pos		= Point

					Sim.FlightDistance = Sim.FlightDistance + (FlightDistance * Ratio)

					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Cross(Sim.StartPos + Point, 15, 8, Color(255, 255, 255), true)
						Debug.Cross(Sim.StartPos + Sim.NextPos, 15, 8, Color(0, 255, 0), true)
					end

					return self:AdjustSimulation()
				elseif Dir:Dot((Point - Sim.Pos):GetNormalized()) < 0 then
					if Debug.SetDeveloperLevel(2) then
						Debug.SetTarget(self:CPPIGetOwner())
						Debug.Cross(Sim.StartPos + Sim.Pos, 30, 8, Color(255, 0, 0), true)
					end

					return self:AdjustSimulation()
				else
					Sim.FlightTime = Sim.FlightTime + DeltaTime
					Sim.FlightDistance = Sim.FlightDistance + FlightDistance
				end
			else
				local HighZ = (Sim.StartPos + Sim.Pos).z
				local LowZ	= (Sim.StartPos + Sim.NextPos).z
				local TargetZ	= Sim.AdjustedTargetPos.z

				if (HighZ >= TargetZ) and (LowZ <= TargetZ) and (Dir:Dot(Vector(0, 0, -1)) >= 0) then -- Falling down and near the Z target
					local Ratio = 1 - ((TargetZ - LowZ) / (HighZ - LowZ))

					Sim.Pos		= Sim.Pos + ((Sim.NextPos - Sim.Pos) * Ratio)

					Sim.FlightTime		= Sim.FlightTime + (DeltaTime * Ratio)
					Sim.FlightDistance	= Sim.FlightDistance + (FlightDistance * Ratio)

					return self:AdjustSimulation()
				else
					Sim.FlightTime = Sim.FlightTime + DeltaTime
					Sim.FlightDistance = Sim.FlightDistance + FlightDistance
				end
			end

			Sim.Pos				= Sim.NextPos
			return true
		end

		local MaxDistance = ACF.LinkDistance ^ 2
		local UnlinkSound = "physics/metal/metal_box_impact_bullet%s.wav"

		function ENT:Think()
			local Gun = self:ACF_GetUserVar("Gun")

			if IsValid(Gun) then
				if self:GetPos():DistToSqr(Gun:GetPos()) > MaxDistance then
					local USound = UnlinkSound:format(math.random(1, 3))

					Sounds.SendSound(self, USound, 70, 100, 1)
					Sounds.SendSound(Gun, USound, 70, 100, 1)
					self:Unlink(Gun)

					self:HaltSimulation("Gun unlinked!")

					self:NextThink(Clock.CurTime + 0.05)
					return true
				end
			else
				self:NextThink(Clock.CurTime + 0.05)
				return true
			end

			if self.Thinking == false then
				self:NextThink(Clock.CurTime + 0.05)
				return true
			else
				if Clock.CurTime > self.SimData.EndTime then
					self:HaltSimulation("Took too long!")

					self:NextThink(Clock.CurTime + self.ComputerInfo.Delay)
					return true
				end
			end

			-- Run simulation

			for _ = 1, self.ComputerInfo.Bulk do
				if not self.Thinking then break end
				if not self:RunSimulation() then break end
			end

			self:NextThink(Clock.CurTime + self.ComputerInfo.ThinkTime)
			return true
		end
	end

	do	-- ACF Funcs
		function ENT:Enable()
			self.Active	= true
			self:HaltSimulation()
			self:UpdateOverlay()
		end

		function ENT:Disable()
			self.Active	= true
			self:HaltSimulation("Disabled")
			self:UpdateOverlay()
		end

		function ENT:ACF_PostDamage()
			self.DamageScale = math.max((self.ACF.Health / (self.ACF.MaxHealth * 0.75)) - 0.25 / 0.75, 0)
		end

		function ENT:ACF_OnRepaired() -- Normally has OldArmor, OldHealth, Armor, and Health passed
			self.DamageScale = math.max((self.ACF.Health / (self.ACF.MaxHealth * 0.75)) - 0.25 / 0.75, 0)
		end

		function ENT:GetCost()
			return 5
		end

		function ENT:SetActive(Active, Reason)
			local Trigger = (self.Active ~= Active) or (self.InactiveReason ~= Reason)
			if not Active then
				self.InactiveReason = Reason
				self.Active = false
			else
				self.InactiveReason = ""
				self.Active = true
			end

			if Trigger then self:UpdateOverlay(true) end
		end
	end
end