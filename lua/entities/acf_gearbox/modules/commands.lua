-- What a driver, such as the AIO controller, asks of a gearbox. How is up to its class. Outputs are sets of its
-- sides, 0 left and 1 right.

--- Sets one of its inputs, unless it was the last value commanded, so what a wire sets in between holds until
--- the command changes.
--- @param Name string
--- @param Value number
function ENT:Command(Name, Value)
	local Commands = self.Commands

	if not Commands then
		Commands      = {}
		self.Commands = Commands
	end

	if Commands[Name] == Value then return end

	Commands[Name] = Value

	self:TriggerInput(Name, Value)
end

--- For chips, which use legacy ratios whatever its wires do.
--- @param Ratio number # Legacy ratio of a CVT, 0 to have it choose
function ENT:SetCVTRatio(Ratio)
	if self.GearboxRealisticRatio and Ratio ~= 0 then Ratio = 1 / Ratio end -- As its input will read it

	self:TriggerInput("CVT Ratio", Ratio)
end

--- The next commands are all carried out, whatever came before.
function ENT:ForgetCommands()
	self.Commands = nil
end

--- Input rpm its wheels hold it at in its current gear. Unlike its engines' rpm, this follows a gear change at once,
--- while a clutch slips for the engines to catch up.
--- @return number? # nil while it drives nothing or is in no drivetrain
function ENT:GetLockedRPM()
	local Adapter = self.ACF_Adapter

	if not Adapter or Adapter.Train ~= self.ACF_Powertrain or Adapter.Train.Stale then return end

	return Adapter:GetLockedRPM()
end

--- @param Direction number # 1 forward, 0 neutral, -1 backward. One without a reverse gear goes forward instead
function ENT:SetDirection(Direction)
	self.ClassData:SetDirection(self, Direction)
end

--- Slows the outputs on the inside of a turn and drives the others. With none of them given it drives them all.
--- @param Inner table # Outputs
--- @param Torque number # Nm its brakes may use on each wheel
--- @param Rate number? # Steer rate, when the vehicle steers with its double differentials
function ENT:Steer(Inner, Torque, Rate)
	self.ClassData:Steer(self, Inner, Torque, Rate)
end

--- Brakes all its wheels.
--- @param Torque number # Nm on each wheel
--- @param Declutched table # Outputs it stops driving meanwhile
function ENT:Brake(Torque, Declutched)
	self.ClassData:Brake(self, Torque, Declutched)
end
