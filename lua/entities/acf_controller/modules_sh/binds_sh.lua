-- Rebindable AIO controller actions, Default is a BUTTON_CODE combo held in full. Ammo keys are never rebindable.
ACF.ControllerBinds = {
	{ ID = "MoveForward",      Label = "Move Forward",    Default = { KEY_W } },
	{ ID = "MoveBack",         Label = "Move Back",       Default = { KEY_S } },
	{ ID = "TurnLeft",         Label = "Turn Left",       Default = { KEY_A } },
	{ ID = "TurnRight",        Label = "Turn Right",      Default = { KEY_D } },
	{ ID = "Brake",            Label = "Brake",           Default = { KEY_SPACE } },

	{ ID = "Fire1",            Label = "Fire Primary",    Default = { MOUSE_LEFT } },
	{ ID = "Fire2",            Label = "Fire Secondary",  Default = { MOUSE_RIGHT } },
	{ ID = "Fire3",            Label = "Fire Tertiary",   Default = { KEY_LALT } },
	{ ID = "FireSmoke",        Label = "Fire Smoke",      Default = { KEY_T } },

	{ ID = "ToggleTurretLock", Label = "Toggle Turret Lock", Default = { KEY_R } },
	{ ID = "CameraCycle",      Label = "Cycle Camera",    Default = { KEY_LCONTROL, KEY_F }, Clientside = true },
	{ ID = "RadarLock",        Label = "Lock Radar Target", Default = { KEY_F }, Clientside = true },
	{ ID = "ToggleRadar",      Label = "Toggle Radar",    Default = { KEY_LALT, KEY_H }, Clientside = true },
	{ ID = "Unflip",           Label = "Unflip Vehicle",  Default = { KEY_RALT, KEY_X }, Clientside = true },
	{ ID = "Lase",             Label = "Lase Ballistic Computer", Default = { MOUSE_MIDDLE } },

	-- A strict superset of Lase's combo, so it takes precedence over Lase while both are held
	{ ID = "LaseReset",        Label = "Reset Ballistic Computer Lase", Default = { MOUSE_MIDDLE, KEY_LCONTROL } },

	-- Control the linked optic controller, see ENT.OPTIC_BINDS
	{ ID = "CycleVision",      Label = "Cycle Optic Night Vision/Thermal", Default = { KEY_N }, Clientside = true },
	{ ID = "PointTrack",       Label = "Toggle Optic Point Tracking", Default = { KEY_LCONTROL, KEY_G }, Clientside = true },

	-- Aircraft, only read while the controller flies one. Sharing keys with driving is fine, but not with anything above that works in the air.
	-- Fire Secondary and Tertiary don't, an aircraft fires whatever is picked with Fire Primary
	-- Q, E and C open menus or leave the seat, so flying stays off them
	{ ID = "ThrottleUp",       Label = "Throttle Up (aircraft)",   Default = { KEY_LSHIFT } },
	{ ID = "ThrottleDown",     Label = "Throttle Down (aircraft)", Default = { KEY_LCONTROL } },
	{ ID = "YawLeft",          Label = "Rudder Left (aircraft)",   Default = { KEY_LALT, KEY_A } },
	{ ID = "YawRight",         Label = "Rudder Right (aircraft)",  Default = { KEY_LALT, KEY_D } },
	{ ID = "RollLeft",         Label = "Roll / Strafe Left (aircraft)",     Default = { KEY_A } },
	{ ID = "RollRight",        Label = "Roll / Strafe Right (aircraft)",    Default = { KEY_D } },
	{ ID = "PitchUp",          Label = "Pitch Up (aircraft)",      Default = { KEY_S } },
	{ ID = "PitchDown",        Label = "Pitch Down (aircraft)",    Default = { KEY_W } },
	{ ID = "FreeLook",         Label = "Free Look (aircraft)",     Default = { KEY_LALT } },
	{ ID = "FlightMode",       Label = "Mouse Combat / Key Cruise (aircraft)", Default = { KEY_V } },
	{ ID = "AltitudeHold",     Label = "Altitude Hold (aircraft)", Default = { KEY_LALT, KEY_B }, Networked = true },
	{ ID = "LandingGear",      Label = "Raise / Lower Gear (aircraft)", Default = { KEY_G } },
	{ ID = "Flaps",            Label = "Flaps Up / Takeoff / Landing (aircraft)", Default = { KEY_LALT, KEY_F } },
	{ ID = "Airbrake",         Label = "Airbrakes In / Out (aircraft)", Default = { KEY_H }, Networked = true },
	{ ID = "SweepBack",        Label = "Wing Sweep Next Step (aircraft)", Default = { KEY_UP }, Networked = true },
	{ ID = "SweepForward",     Label = "Wing Sweep Last Step (aircraft)", Default = { KEY_DOWN }, Networked = true },
	{ ID = "SweepAuto",        Label = "Automatic Wing Sweep (aircraft)", Default = { KEY_LALT, KEY_UP }, Networked = true },
	{ ID = "NextWeapon",       Label = "Next Weapon (aircraft)",   Default = { KEY_B }, Clientside = true },
	{ ID = "WeaponMode",       Label = "Release Mode / Gun Ammo (aircraft)", Default = { KEY_LALT, KEY_R }, Clientside = true },
	{ ID = "Diagnostics",      Label = "Cycle Flight Diagnostics (aircraft)", Default = { KEY_J }, Clientside = true },
	{ ID = "Climb",            Label = "Climb (helicopter, hot air)", Default = { KEY_SPACE } },
	{ ID = "Descend",          Label = "Descend (helicopter, hot air)", Default = { KEY_LCONTROL } },
}

-- Bits used to network an action as its index into ACF.ControllerBinds instead of its ID string
ACF.CONTROLLER_BIND_INDEX_BITS = 6
assert(#ACF.ControllerBinds <= 2 ^ ACF.CONTROLLER_BIND_INDEX_BITS - 1, "ACF.ControllerBinds has outgrown its networked index bit width")

-- Networked ones are only toggles and get sent by themselves, there are more actions than the usercmd has room for.
-- Held actions ride in the usercmd's MouseX, then MouseY once those 13 bits are full, tagged to tell them apart from real mouse movement
local CMD_TAG         = 0x4000
local CMD_TAG_MASK    = 0xE000
local CMD_ACTION_MASK = 0x1FFF
local CMD_CHANNEL_BITS = 13

local CmdBinds = {}

for Index, Bind in ipairs(ACF.ControllerBinds) do
	Bind.Index = Index

	if not Bind.Clientside and not Bind.Networked then
		local Slot = #CmdBinds

		Bind.Channel = Slot < CMD_CHANNEL_BITS and 1 or 2
		Bind.CmdBit  = bit.lshift(1, Slot % CMD_CHANNEL_BITS)
		CmdBinds[#CmdBinds + 1] = Bind
	end
end

assert(#CmdBinds <= CMD_CHANNEL_BITS * 2, "ACF.ControllerBinds has outgrown the usercmd action bits")

if SERVER then
	local RecacheActionState = ENT.RecacheActionState
	local Handlers = {} -- ActionID -> Handler(Entity, SelfTbl), registered by the module owning the action
	local Drivers  = setmetatable({}, {__mode = "k"}) -- Player -> the controller they're driving

	--- Registers a handler run on an action's down edge, held actions use ENT.GetBindState instead.
	function ENT.AddBindHandler(ActionID, Handler)
		Handlers[ActionID] = Handler
	end

	function ENT.TrackDriver(Ply, Entity)
		Drivers[Ply] = Entity
	end

	local function SetAction(Entity, SelfTbl, Bind, Down)
		if not RecacheActionState(SelfTbl, Bind.ID, Down) then return end
		if not Down then return end

		local Handler = Handlers[Bind.ID]
		if Handler then Handler(Entity, SelfTbl) end
	end

	hook.Add("StartCommand", "ACFControllerActions", function(Ply, Cmd)
		local Entity = Drivers[Ply]
		if not Entity then return end

		if not IsValid(Entity) or Entity.Driver ~= Ply then
			Drivers[Ply] = nil
			return
		end

		local Value = Cmd:GetMouseX()
		if bit.band(Value, CMD_TAG_MASK) ~= CMD_TAG then return end

		local Second = Cmd:GetMouseY()
		if bit.band(Second, CMD_TAG_MASK) ~= CMD_TAG then Second = CMD_TAG end

		local SelfTbl = Entity:GetTable()
		local Mask    = bit.band(Value, CMD_ACTION_MASK)
		local Mask2   = bit.band(Second, CMD_ACTION_MASK)
		local Changed = bit.bxor(Mask, SelfTbl.ActionMask or 0)
		local Changed2 = bit.bxor(Mask2, SelfTbl.ActionMask2 or 0)
		if Changed == 0 and Changed2 == 0 then return end

		SelfTbl.ActionMask, SelfTbl.ActionMask2 = Mask, Mask2

		for _, Bind in ipairs(CmdBinds) do
			local BindChanged, BindMask = Changed, Mask
			if Bind.Channel == 2 then BindChanged, BindMask = Changed2, Mask2 end

			if bit.band(BindChanged, Bind.CmdBit) ~= 0 then
				SetAction(Entity, SelfTbl, Bind, bit.band(BindMask, Bind.CmdBit) ~= 0)
			end
		end
	end)

	-- Every action in singleplayer, only the networked ones otherwise
	net.Receive("ACF_Controller_Action", function(_, ply)
		local EntIndex = net.ReadUInt(MAX_EDICT_BITS)
		local Index = net.ReadUInt(ACF.CONTROLLER_BIND_INDEX_BITS)
		local Down = net.ReadBool()

		local Entity = Entity(EntIndex)
		if not IsValid(Entity) then return end
		if Entity.Driver ~= ply then return end

		local Bind = ACF.ControllerBinds[Index]
		if not Bind or not game.SinglePlayer() and not Bind.Networked then return end

		SetAction(Entity, Entity:GetTable(), Bind, Down)
	end)
end

if CLIENT then
	-- Overrides sit with the defaults since the controller reads them at runtime, the menu only edits them.
	local Folder   = "acf/controller"
	local BindFile = "keybinds.json"
	local Saved -- lazy-loaded: { [ActionID] = {codes} }

	local function Load()
		if not Saved then Saved = ACF.LoadFromFile(Folder, BindFile) or {} end
		return Saved
	end

	--- Returns the saved ActionID -> {codes} overrides, an action missing from it uses its Default.
	function ACF.GetSavedControllerBinds()
		return Load()
	end

	--- Saves (or, with a nil Codes, clears) one action's combo. Written immediately, rebinding is rare.
	function ACF.SaveControllerBind(ActionID, Codes)
		local Store = Load()
		Store[ActionID] = Codes
		ACF.SaveToJSON(Folder, BindFile, Store, true)
	end

	-- True if every code in Small is also present in Big
	local function IsSubset(Small, Big)
		for _, Code in ipairs(Small) do
			local Found = false
			for _, OtherCode in ipairs(Big) do
				if Code == OtherCode then Found = true break end
			end
			if not Found then return false end
		end
		return true
	end

	-- Tracks the driver's rebound keys from button events, resolving largest combo first so a superset suppresses its subsets.
	return function(State)
		local Entries = {}  -- One per bind with its combo and state, largest combo first
		local Affected = {} -- BUTTON_CODE -> the only entries a change of it can affect, in Entries order
		local Held = {}     -- BUTTON_CODE -> true while down, tracked from button events
		local ActionMask, ActionMask2   = 0, 0
		local PressedMask, PressedMask2 = 0, 0 -- Presses since the last usercmd, a tap can start and end between two

		local function ReloadBinds()
			local Overrides = ACF.GetSavedControllerBinds() -- Via the global, this file is included more than once

			Entries, Affected = {}, {}
			ActionMask, PressedMask, ActionMask2, PressedMask2 = 0, 0, 0, 0
			for _, Bind in ipairs(ACF.ControllerBinds) do
				Entries[#Entries + 1] = {Bind = Bind, Codes = Overrides[Bind.ID] or Bind.Default, Supersets = {}, Down = false}
			end
			table.sort(Entries, function(A, B) return #A.Codes > #B.Codes end)

			-- Every combo containing this entry's own suppresses it and makes its codes affect it
			for _, Entry in ipairs(Entries) do
				for _, Other in ipairs(Entries) do
					if IsSubset(Entry.Codes, Other.Codes) then
						-- Strictly bigger only, two binds on the same combo must not suppress each other
						if #Other.Codes > #Entry.Codes then Entry.Supersets[#Entry.Supersets + 1] = Other end

						for _, Code in ipairs(Other.Codes) do
							local List = Affected[Code] or {}
							Affected[Code] = List

							if List[#List] ~= Entry then List[#List + 1] = Entry end
						end
					end
				end
			end
		end
		ReloadBinds()
		ACF.ReloadControllerBinds = ReloadBinds

		local function IsComboDown(Codes)
			for _, Code in ipairs(Codes) do
				if not Held[Code] then return false end
			end
			return true
		end

		local function Resolve(List)
			for _, Entry in ipairs(List) do
				local Down = IsComboDown(Entry.Codes)

				for _, Superset in ipairs(Entry.Supersets) do -- A bigger combo that is down wins
					if Superset.Down then Down = false break end
				end

				if Entry.Down ~= Down then
					Entry.Down = Down

					local Bind = Entry.Bind

					if Bind.Clientside then
						hook.Run("ACF_ControllerBindChanged", Bind.ID, Down)
					elseif game.SinglePlayer() or Bind.Networked then
						net.Start("ACF_Controller_Action", game.SinglePlayer())
						net.WriteUInt(State.MyController:EntIndex(), MAX_EDICT_BITS)
						net.WriteUInt(Bind.Index, ACF.CONTROLLER_BIND_INDEX_BITS)
						net.WriteBool(Down)
						net.SendToServer()
					elseif Bind.Channel == 2 then
						if Down then
							ActionMask2  = bit.bor(ActionMask2, Bind.CmdBit)
							PressedMask2 = bit.bor(PressedMask2, Bind.CmdBit)
						else
							ActionMask2 = bit.band(ActionMask2, bit.bnot(Bind.CmdBit))
						end
					elseif Down then
						ActionMask  = bit.bor(ActionMask, Bind.CmdBit)
						PressedMask = bit.bor(PressedMask, Bind.CmdBit)
					else
						ActionMask = bit.band(ActionMask, bit.bnot(Bind.CmdBit))
					end
				end
			end
		end

		-- Single entry point for the driver's buttons, local or forwarded, relayed on "ACF_ControllerButton" for other consumers
		local function OnButtonChanged(Code, Down)
			if not IsValid(State.MyController) then return end
			if (Held[Code] or false) == Down then return end -- Only act on real transitions, never a repeat

			Held[Code] = Down or nil

			hook.Run("ACF_ControllerButton", Code, Down)

			local List = Affected[Code]
			if List then Resolve(List) end
		end

		-- Prediction replays recent commands, so without the check a quick tap's press and release would both happen again
		hook.Add("PlayerButtonDown", "ACFControllerBindDown", function(Ply, Code)
			if Ply ~= LocalPlayer() or not IsFirstTimePredicted() then return end
			OnButtonChanged(Code, true)
		end)

		hook.Add("PlayerButtonUp", "ACFControllerBindUp", function(Ply, Code)
			if Ply ~= LocalPlayer() or not IsFirstTimePredicted() then return end
			OnButtonChanged(Code, false)
		end)

		hook.Add("CreateMove", "ACFControllerActions", function(Cmd)
			if Cmd:CommandNumber() == 0 then return end
			if not IsValid(State.MyController) then return end
			if game.SinglePlayer() then return end

			Cmd:SetMouseX(bit.bor(CMD_TAG, ActionMask, PressedMask))
			Cmd:SetMouseY(bit.bor(CMD_TAG, ActionMask2, PressedMask2))
			PressedMask, PressedMask2 = 0, 0
		end)

		-- Singleplayer fallback, PlayerButtonDown/Up don't fire client side there
		net.Receive("ACF_Controller_Button", function()
			OnButtonChanged(net.ReadUInt(8), net.ReadBool())
		end)

		-- Reseed on sitting down, for keys already held and because the server clears its action states then
		return function()
			Held = {}
			ActionMask, PressedMask, ActionMask2, PressedMask2 = 0, 0, 0, 0

			for _, Entry in ipairs(Entries) do
				Entry.Down = false

				for _, Code in ipairs(Entry.Codes) do
					if input.IsButtonDown(Code) then Held[Code] = true end
				end
			end

			Resolve(Entries)
		end
	end
end
