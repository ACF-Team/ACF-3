-- ACF entities that may be clipped set ENT.ACF_Clippable and implement:
--   ENT:ACF_CanClip(Clips)   -> false to refuse a set of clips
--   ENT:ACF_OnClipsChanged() -> rebuild whatever follows the clips
-- They also set ENT.ImprovedClippingExternalMesh, since they build their own clipped physics and draw their own seals.

hook.Add("ImprovedClipping_CanClip", "ACF Clippable Entities", function(Entity, Clips)
	if not Entity.ACF_Clippable then return end

	-- Improved Clipping caps them as external meshes, but they're drawn through clip planes like props
	local MaxClips = GetConVar("improved_clipping_max_clips")
	if MaxClips and #Clips > MaxClips:GetInt() then return false end

	if Clips[1] and Entity:ACF_CanClip(Clips) == false then return false end
end)

hook.Add("ImprovedClipping_ClipsChanged", "ACF Clippable Entities", function(Entity)
	if Entity.ACF_Clippable then Entity:ACF_OnClipsChanged() end
end)
