-- Sends what the drivetrain visualizer draws. The client asks again every second while it is shown
local ACF      = ACF
local Mobility = ACF.Mobility

local MESSAGE  = "ACF_Drivetrain"
local COOLDOWN = 0.1
local Last     = setmetatable({}, { __mode = "k" })
local GetSlaved

-- Worst first, only one is shown
local PROBLEMS = {
	acf_engine  = { "engine_no_fuel", "engine_no_gearbox", "engine_weak" },
	acf_gearbox = { "controller_backward", "gearbox_no_input", "gearbox_no_output", "gearbox_undersized_max", "gearbox_undersized" },
}

util.AddNetworkString(MESSAGE)

local function GetDriver(Wheel) return next(Wheel.ACF_Gearboxes or {}) or next(Wheel.ACF_Engines or {}) end

do -- MARK: Slaved wheels
	local MAX_SLAVES = 64
	local LOCKED     = 1 -- Degrees

	-- Without range it holds still, and with its limits the wrong way around it does too
	local function IsAxisLocked(Min, Max)
		Min, Max = tonumber(Min) or 0, tonumber(Max) or 0

		return math.abs(Max - Min) < LOCKED or Min > Max
	end

	local function IsSlaved(Constraint)
		return Constraint.Type == "AdvBallsocket"
			and IsAxisLocked(Constraint.xmin, Constraint.xmax)
			and IsAxisLocked(Constraint.ymin, Constraint.ymax)
			and IsAxisLocked(Constraint.zmin, Constraint.zmax)
	end

	--- Every prop that turns with a wheel through ballsockets, directly or in a chain.
	--- @return table # List of each with what it is slaved to
	function GetSlaved(Wheel)
		local Found, List = { [Wheel] = true }, { { Wheel } }

		for I = 1, MAX_SLAVES do
			local Current = List[I] and List[I][1]

			if not Current then break end

			for _, Constraint in pairs(Current.Constraints or {}) do
				local Other = IsValid(Constraint) and IsSlaved(Constraint) and (Constraint.Ent1 == Current and Constraint.Ent2 or Constraint.Ent1)

				if Other and IsValid(Other) and not Found[Other] and not Other.IsACFEntity and not IsValid(Other:GetParent()) then
					Found[Other]    = true
					List[#List + 1] = { Other, Current }
				end
			end
		end

		table.remove(List, 1)

		return List
	end
end

local function GetRoot(Entity)
	local Class = Entity:GetClass()

	if Class == "acf_engine" or Class == "acf_gearbox" then return Entity end
	if Class == "acf_waterjet" then return next(Entity.Gearboxes) end

	local Driver = GetDriver(Entity)

	if Driver then return Driver end

	for _, Slaved in ipairs(GetSlaved(Entity)) do
		Driver = GetDriver(Slaved[1])

		if Driver then return Driver end
	end
end

local function GetBackward(Layout)
	local Gearboxes, Backward = {}, {}

	for _, Gearbox in ipairs(Layout.Gearboxes) do Gearboxes[Gearbox] = true end

	for _, Controller in ipairs(ents.FindByClass("acf_controller")) do
		if Gearboxes[Controller:ACF_GetUserVar("Gearbox")] then
			for _, Gearbox in ipairs(Mobility.Estimates.GetBackward(Controller)) do Backward[Gearbox] = true end
		end
	end

	return Backward
end

local function WriteProblem(Entity, Backward)
	local Hints, Unmet = Entity.ACF_Hints or {}, Entity.ACF_UnmetRequirements or {}
	local Problem      = ""

	for _, Id in ipairs(PROBLEMS[Entity:GetClass()]) do
		if Hints[Id] or Unmet[Id] or Id == "controller_backward" and Backward[Entity] then
			Problem = Id

			break
		end
	end

	net.WriteString(Problem)
end

local function WriteOutputs(Entity)
	local Outputs = {}

	for Gearbox, Link in pairs(Entity:GetDrivenGearboxes()) do Outputs[#Outputs + 1] = { Gearbox, Link.Side } end
	for Wheel, Link in pairs(Entity:GetDrivenWheels()) do Outputs[#Outputs + 1] = { Wheel, Link.Side, Link.Axis } end

	if Entity.GetDrivenEffectors then
		for Effector, Link in pairs(Entity:GetDrivenEffectors()) do Outputs[#Outputs + 1] = { Effector, Link.Side } end
	end

	net.WriteUInt(#Outputs, 8)

	for _, Output in ipairs(Outputs) do
		net.WriteUInt(Output[1]:EntIndex(), MAX_EDICT_BITS)
		net.WriteBool(Output[2] == 1) -- Right side
		net.WriteBool(Output[3] ~= nil)

		if Output[3] then net.WriteVector(Output[3]) end
	end
end

-- What holds a wheel to the chassis between two points, true for what springs
local SUSPENSION = {
	Elastic       = true,
	Hydraulic     = true,
	Muscle        = true,
	WireHydraulic = true,
	Rope          = false,
	Slider        = false,
}

local function WriteSuspension(Wheel)
	local List = {}

	for _, Constraint in pairs(Wheel.Constraints or {}) do
		local IsSpring

		if IsValid(Constraint) then IsSpring = SUSPENSION[Constraint.Type] end

		if IsSpring ~= nil then
			local IsFirst = Constraint.Ent1 == Wheel
			local Other   = IsFirst and Constraint.Ent2 or Constraint.Ent1
			local Near    = IsFirst and Constraint.LPos1 or Constraint.LPos2
			local Far     = IsFirst and Constraint.LPos2 or Constraint.LPos1

			if IsValid(Other) and isvector(Near) and isvector(Far) and #List < 15 then List[#List + 1] = { IsSpring, Other, Near, Far } end
		end
	end

	net.WriteUInt(#List, 4)

	for _, Part in ipairs(List) do
		net.WriteBool(Part[1])
		net.WriteUInt(Part[2]:EntIndex(), MAX_EDICT_BITS)
		net.WriteVector(Part[3])
		net.WriteVector(Part[4])
	end
end

-- Those of one driven wheel that aren't driven themselves
--- @return table # List of them
local function WriteSlaved(Wheels)
	local List, Found = {}, {}

	for Wheel in pairs(Wheels) do
		for _, Slaved in ipairs(GetSlaved(Wheel)) do
			if not Wheels[Slaved[1]] and not Found[Slaved[1]] then
				Found[Slaved[1]] = true
				List[#List + 1]  = Slaved
			end
		end
	end

	net.WriteUInt(#List, 8)

	for _, Slaved in ipairs(List) do
		net.WriteUInt(Slaved[1]:EntIndex(), MAX_EDICT_BITS)
		net.WriteUInt(Slaved[2]:EntIndex(), MAX_EDICT_BITS)
	end

	return List
end

local function WriteWheels(Wheels)
	local List = table.GetKeys(Wheels)

	for _, Slaved in ipairs(WriteSlaved(Wheels)) do List[#List + 1] = Slaved[1] end

	net.WriteUInt(#List, 8)

	for _, Wheel in ipairs(List) do
		net.WriteUInt(Wheel:EntIndex(), MAX_EDICT_BITS)

		WriteSuspension(Wheel)
	end
end

local function WritePort(Port)
	net.WriteVector(Port.Pos)
	net.WriteNormal(-Port.Dir) -- The way it faces
end

local function WriteEngine(Engine, Backward)
	net.WriteUInt(Engine:EntIndex(), MAX_EDICT_BITS)
	WritePort(Engine.Out)
	net.WriteFloat(Engine.PeakPowerRPM or Engine.LimitRPM)

	WriteProblem(Engine, Backward)
	WriteOutputs(Engine)
end

local function WriteGearbox(Gearbox, Backward)
	local Gears = Gearbox.Gears

	net.WriteUInt(Gearbox:EntIndex(), MAX_EDICT_BITS)
	net.WriteString(Gearbox.EntType)
	WritePort(Gearbox.In)
	WritePort(Gearbox.OutL)
	WritePort(Gearbox.OutR)
	net.WriteBool(Gearbox.CVT == true)
	net.WriteFloat(Gearbox.FinalDrive)
	net.WriteUInt(Gearbox.Gear, 5)
	net.WriteUInt(#Gears, 5)

	for I = 0, #Gears do net.WriteFloat(Gears[I] or 0) end

	WriteProblem(Gearbox, Backward)
	WriteOutputs(Gearbox)
end

-- What is linked to an engine or gearbox, and any other pieces of drivetrain on the same vehicle
local function Collect(Root)
	local All, Found  = { Engines = {}, Gearboxes = {}, Wheels = {} }, {}
	local Contraption = Root:CFW_GetContraption()

	local function Add(Entity)
		if Found[Entity] then return end

		local Layout = Mobility.Drivetrain.Layout.New(Entity)

		for _, Name in ipairs({ "Engines", "Gearboxes" }) do
			for _, Part in ipairs(Layout[Name]) do
				Found[Part] = true

				table.insert(All[Name], Part)
			end
		end

		for Wheel in pairs(Layout.Wheels) do All.Wheels[Wheel] = true end
	end

	Add(Root)

	for _, Class in ipairs({ "acf_engine", "acf_gearbox" }) do
		for Entity in pairs(Contraption and Contraption.entsbyclass[Class] or {}) do Add(Entity) end
	end

	return All
end

net.Receive(MESSAGE, function(_, Player)
	local Entity = ACF.ReadEntity()

	if not Entity then return end
	if (Last[Player] or 0) + COOLDOWN > RealTime() then return end

	Last[Player] = RealTime()

	local Root = GetRoot(Entity)

	net.Start(MESSAGE)
	net.WriteUInt(Entity:EntIndex(), MAX_EDICT_BITS)
	net.WriteBool(IsValid(Root))

	if IsValid(Root) then
		local Layout      = Collect(Root)
		local Backward    = GetBackward(Layout)
		local Contraption = Root:CFW_GetContraption()
		local Baseplate   = Contraption and Contraption.ACF_Baseplate

		net.WriteUInt(IsValid(Baseplate) and Baseplate:EntIndex() or 0, MAX_EDICT_BITS)
		net.WriteUInt(#Layout.Engines, 8)
		net.WriteUInt(#Layout.Gearboxes, 8)

		for _, Engine in ipairs(Layout.Engines) do WriteEngine(Engine, Backward) end
		for _, Gearbox in ipairs(Layout.Gearboxes) do WriteGearbox(Gearbox, Backward) end

		WriteWheels(Layout.Wheels)
	end

	net.Send(Player)
end)
