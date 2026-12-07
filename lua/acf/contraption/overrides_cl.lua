hook.Add("OnEntityCreated", "ACF Stub Exploitables", function(Entity)
	timer.Simple(1, function()
		if not IsValid(Entity) then return end
		if not Entity.IsACFEntity then return end

		Entity.RenderOverride = nil

		-- Improved Clipping draws clips through RenderOverride, so give back its own
		if Entity.ACF_Clippable and Entity.ImprovedClipping then ImprovedClipping.Sync(Entity) end
	end)
end)