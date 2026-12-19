jit.off(true, true) -- Short loops once a tick, where recording traces costs more than it saves

local ACF          = ACF
local Utilities    = ACF.Utilities
local Sounds       = Utilities.Sounds
local Clamp        = math.Clamp
local abs          = math.abs
local max          = math.max
local min          = math.min
local TickInterval = engine.TickInterval

-- Seconds to fall silent, so a stalled or switched off engine runs down instead of cutting out
local SOUND_FADE   = 0.4
-- Volume change worth sending on its own, as at a steady speed only the load changes it
local VOLUME_DELTA = 0.02

function ENT:UpdateSound(SelfTbl)
	SelfTbl = SelfTbl or self:GetTable()

	local Path      = SelfTbl.SoundPath
	local LastSound = SelfTbl.LastSound

	if Path ~= LastSound and LastSound ~= nil then
		self:DestroySound()

		SelfTbl.LastSound = Path
	end

	if Path == "" then return end

	local RPM, Load, Target = SelfTbl.TypeData:GetSound(SelfTbl)
	local Level = max(Target, SelfTbl.SoundLevel - TickInterval() / SOUND_FADE)

	SelfTbl.SoundLevel = Level

	if Level <= 0 then
		if SelfTbl.Sound then self:DestroySound() end

		return
	end

	local Pitch  = Clamp(20 + RPM * SelfTbl.SoundPitch * 0.02, 1, 255)
	local Rev    = 0.1 + 0.9 * (RPM / SelfTbl.LimitRPM) ^ 1.5
	local Volume = Level * (0.25 + Rev * Load * 0.666) * SelfTbl.SoundVolume

	-- Sent as a byte of hundredths, which would wrap to near silence when overrun past redline
	Volume = min(Volume, 2.55)

	if SelfTbl.Sound then
		if abs(Pitch - SelfTbl.LastPitch) < 1 and abs(Volume - SelfTbl.LastVolume) < VOLUME_DELTA then
			return
		end

		-- When the rate limit holds it back, the last sent values stay, so it is retried next tick
		if not Sounds.SendAdjustableSound(self, false, Pitch, Volume) then return end
	else
		Sounds.CreateAdjustableSound(self, Path, Pitch, Volume)
		SelfTbl.Sound = true
	end

	SelfTbl.LastPitch  = Pitch
	SelfTbl.LastVolume = Volume
end

function ENT:DestroySound()
	Sounds.SendAdjustableSound(self, true)

	self.LastSound  = nil
	self.LastPitch  = 0
	self.LastVolume = 0
	self.SoundLevel = 0
	self.Sound      = nil
end
