jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF         = ACF
local Classes     = ACF.Classes
Classes.DefineClass("ACF.EngineTypes.Electric", "ACF.EngineTypes.BaseEngineType", function(CLASS, BASE)
	CLASS.Name        = "Generic Electric Engine"
	CLASS.ShortName   = "Electric Motor"
	CLASS.TorqueScale = 0.5
	CLASS.HealthMult  = 0.75
	CLASS.IsElectric  = true
	CLASS.Scaling     = "Power" -- Continuous rating, as ACF has no heat to limit a peak rating by
	CLASS.Fuel        = { ["ACF.FuelTypes.Electric"] = true }

	CLASS.MinThrottle = -100 -- Reverses its current to run backwards

	-- Fitted to liquid-cooled traction motors with published continuous ratings, from car motors to bus and
	-- truck direct drives. Their size, and so their mass, goes by the torque they hold; their speed is no
	-- free choice, as a bigger rotor bursts at a lower speed, so the rating sets both
	CLASS.TopSpeed   = 12000 -- rpm a small motor's bearings allow; production ones run 9,200 to 18,000
	-- rpm * Nm^(1/3), the rotor's rim speed limit: 1700 Nm at 6000 rpm, near a Leaf's 250 at 10,500
	CLASS.TipSpeed   = 71580
	-- Top speed over base speed, its constant power range, as a Leaf's flat 320 Nm to 3283 of 10,500 rpm
	CLASS.PowerRange = 3.2
	-- kg by continuous Nm, at the exponent industrial motors scale with size by
	CLASS.MassLaw    = { 0.913, 0.78 }
	-- Rotor kg*m^2 by motor kg, within 30% for radial motors of 85 to 1780 kg
	CLASS.InertiaLaw = { 2.89e-5, 5 / 3 }
	-- Share of its rating its windings and inverter lose at rated torque, growing with torque squared
	CLASS.CopperLoss = 0.05

	local BEARINGS = 0.005 -- Of its continuous torque
	-- Of its rating, lost turning unpowered at top speed, as its magnets drag through the iron
	local IRON     = 0.03
	local FLYWHEEL = 0.45 * math.pi -- kg*m^2 per unit of FlywheelMass, as the engine entity scales its inertia

	-- Flat torque to its base speed, then constant power to its top speed; the corner lands on a knot
	do
		local Base  = 1 / CLASS.PowerRange
		local Count = 16
		local Curve = {}

		for I = 0, Count do Curve[I + 1] = math.min(1, Base * Count / math.max(I, 1e-9)) end

		CLASS.TorqueCurve = Curve
	end

	-- Rating over its draw at the rated point, so the menu's consumption reads as that draw
	CLASS.Efficiency = 1 / (1 + CLASS.CopperLoss + BEARINGS + IRON / CLASS.PowerRange ^ 2)

	--- Continuous torque and top speed for a continuous rating in kW.
	--- @param Size number
	--- @return number, number
	function CLASS:GetRating(Size)
		local Torque = Size * 1e3 * self.PowerRange / (self.TopSpeed * ACF.RPMToRadS)

		if Torque <= (self.TipSpeed / self.TopSpeed) ^ 3 then return Torque, self.TopSpeed end

		Torque = (Size * 1e3 * self.PowerRange * 30 / (math.pi * self.TipSpeed)) ^ 1.5

		return Torque, self.TipSpeed / Torque ^ (1 / 3)
	end

	function CLASS.CalculateFuelUsage()
		return ACF.FuelRate / 3600 -- kWh per kJ. GetFuelRate adds its losses to the draw
	end

	function CLASS:GetTorque(Size)
		return self:GetTorqueForPower(Size, 0, self:GetRedline(Size))
	end

	function CLASS:GetMass(Size)
		local Torque = self:GetRating(Size)

		return self.MassLaw[1] * Torque ^ self.MassLaw[2]
	end

	function CLASS:GetRedline(Size)
		local _, Redline = self:GetRating(Size)

		return Redline
	end

	function CLASS:GetIdle()
		return 0
	end

	function CLASS:GetFlywheel(Size)
		return self.InertiaLaw[1] * self:GetMass(Size) ^ self.InertiaLaw[2] / FLYWHEEL
	end

	function CLASS:GetLosses(Engine)
		return BEARINGS * Engine.Torque, IRON * Engine.Torque / self.PowerRange, 0
	end

	function CLASS.SetupInputs(_, Inputs)
		Inputs[#Inputs + 1] = "Regen (On a range from 0 to 100, how hard the motor brakes by charging its battery.)"
	end

	if SERVER then -- MARK: Running
		-- An electric motor runs whenever it is switched on. Its throttle is signed, so it drives either way,
		-- and its friction clutch is also its regenerative brake.

		local IsValid     = IsValid
		local abs         = math.abs
		local min         = math.min
		local Clamp       = math.Clamp
		local RPM_TO_RADS = ACF.RPMToRadS

		CLASS.CanStall = false -- Full torque from standstill

		function CLASS:InitState(EntTbl)
			EntTbl.Regen       = EntTbl.Regen or 0
			EntTbl.RegenTorque = EntTbl.RegenTorque or 0
			EntTbl.ChargeShare = EntTbl.ChargeShare or 0 -- Share of what its friction clutch holds that charges
			EntTbl.ChargeTank  = EntTbl.ChargeTank or false -- The battery it charges
		end

		function CLASS:UpdateState(EntTbl)
			return EntTbl.Active, false
		end

		--- A flat battery leaves it switched on but powerless, so it can still charge. Driving and
		--- regenerating share one current, so regen takes its share of the torque first and the throttle gets
		--- what is left.
		function CLASS:GetThrottle(EntTbl)

			if not EntTbl.Active or EntTbl.Discharged then return 0 end

			local Left = 1 - EntTbl.Regen

			return Clamp(EntTbl.Throttle, -Left, Left)
		end

		function CLASS:GetStarter()
			return 0
		end

		--- W lost in its windings and inverter. Grows with the square of the current, so of the torque, at any
		--- speed.
		function CLASS:GetCopperLoss(EntTbl, Torque)
			return self.CopperLoss * EntTbl.PeakPower * 1e3 * (Torque / EntTbl.PeakTorqueHeld) ^ 2
		end

		--- It draws the work its torque does plus its losses. Holding torque at a standstill still costs the
		--- copper loss, and torque against the way it turns comes back as charge.
		--- @param EntTbl table
		--- @param Throttle number
		--- @param Omega number
		--- @return number # kWh per second before the fuel rate, negative while charging
		function CLASS:GetFuelRate(EntTbl, Throttle, Omega)
			local Drive = self:GetDrive(EntTbl, Throttle, Omega)
			local Power = Drive * Omega + abs(Throttle) * self:GetLossTorque(EntTbl, Omega) * abs(Omega)
				+ self:GetCopperLoss(EntTbl, Drive)

			return EntTbl.FuelUse * Power * 1e-3
		end

		--- Its draw is worked out from the losses it has, so it needs no scaling.
		function CLASS:GetFuelScale()
			return 1
		end

		--- Quoted as what its rated power draws, without the losses its running draw adds.
		function CLASS:GetPeakFuelRate(EntTbl)
			return EntTbl.FuelUse * EntTbl.PeakPower
		end

		--- A flat battery leaves it switched on without power, so regenerating can charge it again.
		function CLASS:RunDry(EntTbl)
			EntTbl.Discharged = true

			return true
		end

		local function CanCharge(Tank)
			return IsValid(Tank) and Tank:CanCharge()
		end

		-- The battery it last charged, or the one it draws from, or any other linked one with room left
		local function FindChargeTank(EntTbl)
			local Tank = EntTbl.ChargeTank

			-- Unless that battery was unlinked since
			if CanCharge(Tank) and EntTbl.ACF_LiveData.FuelTanks[Tank] then return Tank end

			Tank = EntTbl.FuelTank

			if CanCharge(Tank) then return Tank end

			for Other in pairs(EntTbl.ACF_LiveData.FuelTanks) do
				if CanCharge(Other) then return Other end
			end

			return false
		end

		--- Regenerating, it brakes with up to the torque it could drive with at that speed, capped where its
		--- copper loss would eat what it recovers, so it fades out near a standstill. With no battery to
		--- charge, it coasts.
		function CLASS:GetHold(EntTbl, Omega, Throttle)
			local Hold   = BASE.GetHold(self, EntTbl, Omega, Throttle)
			local Regen  = EntTbl.Regen
			local Charge = 0
			local Tank   = false

			if Regen ~= 0 and EntTbl.Active then Tank = FindChargeTank(EntTbl) end

			if Tank then
				local Rated  = EntTbl.PeakTorqueHeld
				local Copper = self:GetCopperLoss(EntTbl, Rated)
				local Speed  = abs(Omega)

				Charge = Regen * EntTbl.PeakTorque
					* ACF.GetTorque(EntTbl.TorqueCurve, Speed / (EntTbl.LimitRPM * RPM_TO_RADS))

				-- Above this torque the copper loss exceeds what is recovered
				if Copper > 0 then Charge = min(Charge, Speed * Rated * Rated / Copper) end
			end

			EntTbl.ChargeTank  = Tank
			-- Its bearings brake it too, but charge nothing
			EntTbl.ChargeShare = Charge > 0 and Charge / (Hold + Charge) or 0

			return Hold + Charge
		end

		--- Its load follows its current, which goes with its torque, driving or regenerating. The throttle
		--- alone doesn't count, so a flat battery is quiet. Switched off it is silent.
		--- @param EntTbl table
		--- @return number # rpm
		--- @return number # Load
		--- @return number # Level
		function CLASS:GetSound(EntTbl)
			local Torque = abs(EntTbl.Torque) + EntTbl.RegenTorque

			return abs(EntTbl.FlyRPM), min(Torque / EntTbl.PeakTorqueHeld, 1), EntTbl.Active and 1 or 0
		end

		--- Charges its battery with what it braked by regenerating.
		function CLASS:PostStep(EntTbl, Omega, Drive, Held, DeltaTime)
			local Tank  = EntTbl.ChargeTank
			local Brake = abs(Held * EntTbl.ChargeShare) / DeltaTime

			EntTbl.RegenTorque = Brake

			if Brake == 0 or not IsValid(Tank) then return end

			-- Regen and the drive share one current, so regen pays only the copper loss their combined torque
			-- adds to the drive's own
			local Total  = Drive - (Omega < 0 and -Brake or Brake)
			local Copper = self:GetCopperLoss(EntTbl, Total) - self:GetCopperLoss(EntTbl, Drive)
			local Charge = EntTbl.FuelUse * (Brake * abs(Omega) - Copper) * DeltaTime * 1e-3

			Tank:Consume(-Charge)

			EntTbl.FuelUsage = EntTbl.FuelUsage - 60 * Charge / DeltaTime
		end
	end
end)
