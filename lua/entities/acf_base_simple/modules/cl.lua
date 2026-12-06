return function(BaseClass)
    local HideInfo = ACF.HideInfoBubble
    local WireRender = Wire_Render

    function ENT:Initialize(...)
        BaseClass.Initialize(self, ...)

        self:Update()
    end
    function ENT:Update() end

    local ENTITY = FindMetaTable("Entity")

    -- Subtypes that draw their model differently (e.g. clipped) override this rather than Draw
    function ENT:ACF_DrawModel()
        ENTITY.DrawModel(self)
    end

    -- Copied from base_wire_entity: DoNormalDraw's notip arg isn't accessible from ENT:Draw defined there.
    function ENT:Draw()
        local HaloTip = not HideInfo()

        local RenderContext = ACF.RenderContext
        local LookedAt = RenderContext.LookAt == self

        if HaloTip and LookedAt and RenderContext.ShouldDrawOutline then
            self:DrawEntityOutline()
        end

        self:ACF_DrawModel()

        WireRender(self)
    end
end