local ACF        = ACF
local Drivetrain = ACF.Mobility.Drivetrain
local Adapters   = Drivetrain.Adapters
local Gearbox    = setmetatable(Adapters.Gearbox or {}, { __index = Adapters.BaseDriver })

Adapters.Gearbox = Gearbox
Gearbox.__index  = Gearbox

local abs         = math.abs
local RPM_TO_RADS = ACF.RPMToRadS
local EMPTY       = {}

--- Binds a gearbox to its input and links. What kind of gearbox it is decides the rest, through its class. Its
--- torque rating caps the clutches feeding it, so past its rating it slips at its input while its outputs stay
--- locked together.
--- @param Entity entity
--- @param Input table
--- @param Train table
--- @param System table
function Gearbox.New(Entity, Input, Train, System)
	local EntTbl = Entity:GetTable()
	local Class  = EntTbl.ClassData
	local Object = setmetatable({
		Entity       = Entity,
		EntTbl       = EntTbl,
		Class        = Class,
		Input        = Input,
		Train        = Train,
		Links        = {},
		Feeds        = {},
		ShaftFeeds   = {},
		Engines      = false, -- What feeds it, from AddFeed
		Source       = false,
		ShiftsItself = Class.ShiftsItself, -- Its gearing is then worked out every tick
		Efficiency   = 1,
		EffHealth    = false, -- Health the efficiency was worked out from. It only changes with damage
		EffMax       = false,
		-- Rating, gearing and Operational are left for its first step to set
	}, Gearbox)

	Class:OnBuilt(Object, System)

	EntTbl.ACF_Adapter = Object -- For its driver to read what its wheels hold it at

	return Object
end

--- @param Clutch table
--- @param Engines table? # Those on the shaft it comes from
--- @param Source table? # The gearbox it comes from, if not a shaft
function Gearbox:AddFeed(Clutch, Engines, Source)
	local Feeds = self.Feeds

	Feeds[#Feeds + 1] = Clutch

	self.Engines = self.Engines or Engines
	self.Source  = self.Source or Source

	if Engines then
		local ShaftFeeds = self.ShaftFeeds

		ShaftFeeds[#ShaftFeeds + 1] = Clutch
	end
end

--- Which way its engines push its input, whichever way that turns now. Only a motor's throttle can be negative, and any
--- gearbox before it may reverse it.
--- @return number # 1 or -1, 0 while nothing pushes it
function Gearbox:GetDriveSign()
	for _, Engine in ipairs(self.Engines or EMPTY) do
		local Throttle = Engine.Throttle

		if Throttle and Throttle ~= 0 then return Throttle < 0 and -1 or 1 end
	end

	local Source = self.Source
	local Ratio  = Source and Source.EntTbl.GearRatio or 0

	if Ratio == 0 then return 0 end

	return Source:GetDriveSign() * (Ratio < 0 and -1 or 1)
end

do -- MARK: As an output
	-- As another gearbox's output it puts nothing on the chassis, which only a clutch to a wheel does.
	-- Its driver doesn't brake it either, so it never keeps that driver stepping.

	--- As another gearbox's output, no more than this one's rating may reach it.
	function Gearbox:AdjustClutch(Clutch)
		Clutch.OutputCapacity = self.EntTbl.MaxTorque
	end

	--- Only while something it drives does. Declutched from its wheels it spins freely, and a CVT following
	--- it would shift tall as the engine revs.
	function Gearbox:HoldsSpeed()
		local Records = self.Links

		for I = 1, #Records do
			local Record = Records[I]

			if Record.Clutch:IsActive() and Record.Target:HoldsSpeed() then return true end
		end

		return false
	end
end

function Gearbox:GetSideBody(Side)
	return self.Class:GetSideBody(self, Side)
end

--- Input rpm its engaged outputs hold it at. Outputs that held locked last tick set it. One slipping beside
--- them is left out, as it would set a ratio the shaft doesn't turn at and run the engine out of its band.
--- When every output slips they all count: they turn as slowly as the vehicle, which brings the ratio down to
--- where they can pull.
--- @return number? # nil with no output engaged
--- @return boolean? # Whether any of them held locked
function Gearbox:GetLockedRPM()
	local Sum, Count         = 0, 0
	local SlipSum, SlipCount = 0, 0

	for _, Record in ipairs(self.Links) do
		local Clutch = Record.Clutch

		if Clutch:IsActive() and Record.Target:HoldsSpeed() then
			local Speed = Clutch.Output.Omega / Clutch.Ratio

			if Clutch.Saturated then
				SlipSum   = SlipSum + Speed
				SlipCount = SlipCount + 1
			else
				Sum   = Sum + Speed
				Count = Count + 1
			end
		end
	end

	local Held = Count > 0

	if not Held then Sum, Count = SlipSum, SlipCount end
	if Count == 0 then return end

	return Sum / Count / RPM_TO_RADS, Held
end

-- Reads its gearing, rating and clutch engagement, and sets them on its links
local function Recalculate(self, Entity, EntTbl, Operational)
	local Class  = self.Class
	local Rating = EntTbl.MaxTorque

	Class:UpdateGearing(self, Entity, EntTbl)

	self.Operational = Operational
	self.Rating      = Rating
	self.GearRatio   = EntTbl.GearRatio -- After the gearing update, as finishing a shift sets it
	self.LeftRatio   = Class:GetSideRatio(EntTbl, 0)
	self.RightRatio  = Class:GetSideRatio(EntTbl, 1)

	for _, Clutch in ipairs(self.ShaftFeeds) do
		Clutch.Ratio      = 1
		Clutch.Multiplier = 1
		Clutch.Capacity   = Rating
	end

	for _, Record in ipairs(self.Links) do
		Class:SetLink(self, Record, Operational, Rating, self.Efficiency)

		Record.Capacity = Record.Clutch.Capacity
	end
end

--- Its gearing and clutches only change with its inputs, a shift, damage, its legality or a reconfigure, and
--- are worked out again only then. Every tick each link is reset to them and handed to its target, which may
--- scale it, as a wheel does.
--- @param DeltaTime number
function Gearbox:PreStep(DeltaTime)
	local Entity      = self.Entity
	local EntTbl      = self.EntTbl
	local Operational = ACF.IsOperational(Entity, EntTbl)
	local Health      = EntTbl.ACF
	local Changed     = self.ShiftsItself or EntTbl.ACF_GearingDirty or not EntTbl.InGear
		or Operational ~= self.Operational
		or EntTbl.GearRatio ~= self.GearRatio or EntTbl.MaxTorque ~= self.Rating

	if Health.Health ~= self.EffHealth or Health.MaxHealth ~= self.EffMax then
		self.Efficiency = EntTbl.GetEfficiency(Entity, EntTbl)
		self.EffHealth  = Health.Health
		self.EffMax     = Health.MaxHealth
		Changed         = true
	end

	if Changed then
		EntTbl.ACF_GearingDirty = false

		Recalculate(self, Entity, EntTbl, Operational)
	end

	local Disabled = EntTbl.Disabled

	self:AdjustLinks(EntTbl.DriverCrewMod, Disabled and 0 or EntTbl.LBrake, Disabled and 0 or EntTbl.RBrake)

	self.Class:PreStep(self, Changed, DeltaTime)
end

--- Out of every running engine's reach on a sleeping chassis, its clutches hold what it last set and nothing
--- turns it. An input change or a shift is still applied, so a clutch that engages finds it ready. Anything
--- else that changed is caught when it steps again, as PreStep compares against what it last worked out.
Gearbox.QuietPost = true -- PostStep is skipped too. Its torque, slip and reaction are all zero at rest

function Gearbox:StepAsleep(DeltaTime)
	local EntTbl = self.EntTbl

	if EntTbl.ACF_GearingDirty or not EntTbl.InGear then self:PreStep(DeltaTime) end
end

--- Registers as a gearbox that may skip its step while no running engine reaches it. One whose gearing is
--- worked out every tick never skips.
function Gearbox:Enroll(_, _, Boxes)
	if not self.ShiftsItself then Boxes[#Boxes + 1] = self end
end

-- It brakes its wheels as it steps, so it can't skip while one of them doesn't
local function DrivesAwake(self, Quiet)
	local Records = self.Links

	for I = 1, #Records do
		if Records[I].Target:HoldsAwake(Quiet) then return true end
	end

	return false
end

function Gearbox:CanGoQuiet(Reached, Quiet)
	if self.Class:IsReached(self, Reached) or DrivesAwake(self, Quiet) then return false end
	if self.Operational == nil then return end -- Must step once first, so its clutches hold what it last set

	return true
end

function Gearbox:PostStep(DeltaTime)
	local Entity    = self.Entity
	local EntTbl    = self.EntTbl
	local Class     = self.Class
	local Capped    = false
	local LeftSlip  = false
	local RightSlip = false

	Class:PostStep(self)

	for _, Record in ipairs(self.Links) do
		local Clutch = Record.Clutch

		if Clutch.Saturated and Clutch:IsActive() then
			if Record.Link.Side == 0 then LeftSlip = true else RightSlip = true end
		end
	end

	for _, Clutch in ipairs(self.Feeds) do
		if Clutch.Saturated then Capped = true end
	end

	self:React()

	EntTbl.ACF_InputOmega = self.Input.Omega -- Carried over when the drivetrain is rebuilt

	EntTbl.RecordTorque(Entity, abs(Class:GetDraw(self)) / DeltaTime, Capped, LeftSlip, RightSlip, EntTbl)
end
