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

--- The next commands are all carried out, whatever came before.
function ENT:ForgetCommands()
	self.Commands = nil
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
