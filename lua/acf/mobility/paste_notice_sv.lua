local ACF         = ACF
local Mobility    = ACF.Mobility
local Notify      = ACF.Utilities.Notify
local PasteNotice = Mobility.PasteNotice or {}

Mobility.PasteNotice = PasteNotice

local REVISION = 2026121901 -- Engines saved before it were built for a drivetrain that multiplied their torque
local DELAY    = 1          -- s after the last such engine, as a paste creates its entities over many ticks
local TITLE    = "This vehicle was built for the old drivetrain"
-- Broken into lines by hand, as notices are as wide as their longest line
local TEXT     = table.concat({
	"Its wheels get far less torque now, so it may be slow.",
	"To fix it, hold C, right click an engine or gearbox and select Fix My Drivetrain.",
	"Chips that use the brakes need changes, as those now take Nm per wheel.",
}, "\n")

--- Whether an engine was saved before the current drivetrain.
--- @param Version number|nil # The revision the engine was saved at, nil for the oldest saves
--- @return boolean
function PasteNotice.IsOldSave(Version)
	return (Version or 0) < REVISION
end

--- Tells a player once per paste when an engine they pasted was saved before the current drivetrain.
--- @param Player entity
--- @param Version number|nil # The revision the engine was saved at, nil for the oldest saves
function PasteNotice.Check(Player, Version)
	if not PasteNotice.IsOldSave(Version) or not IsValid(Player) then return end

	timer.Create("ACF Paste Notice " .. Player:EntIndex(), DELAY, 1, function()
		if not IsValid(Player) or Player:GetInfoNum("acf_notify_old_drivetrain", 1) == 0 then return end

		Notify.Start()
		Notify.WithTitle(TITLE)
		Notify.WithDescription(TEXT)
		Notify.WithSilkIcon("information")
		Notify.Duration(30)
		Notify.AddPonderButton("acf.tankbasics.drivetrain")
		Notify.AddDismissButton()
		Notify.AddButton("Don't Show Again"):WithAction("HidePasteNotice")
		Notify.AddPlayer(Player)
		Notify.Transmit()
	end)
end
