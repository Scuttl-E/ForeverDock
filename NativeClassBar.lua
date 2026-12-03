local _, Dock = ...

local NativeClassBar = {}
Dock.NativeClassBar = NativeClassBar

local anchor, totemContent, stock, kind, mouseEnabled
local petButtons, petArt, totemFrames = {}, {}, {}
local totemNames = {
    "MultiCastSummonSpellButton", "MultiCastSlotButton1", "MultiCastSlotButton2",
    "MultiCastSlotButton3", "MultiCastSlotButton4", "MultiCastActionPage1",
    "MultiCastActionPage2", "MultiCastActionPage3", "MultiCastRecallSpellButton", "MultiCastFlyoutFrame",
}

local function Available(frame)
    return frame and not (frame.IsForbidden and frame:IsForbidden())
end

local function SetPoints(frame, points)
    frame:ClearAllPoints()
    for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
end

-- The totem update code reanchors its action pages and first slot to GetParent().
-- Keep that relationship intact, including changes made as new spells are learned.
local function MoveTotemChild(frame, from, to, points)
    local level = frame:GetFrameLevel()
    frame:SetParent(to)
    if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
    frame:ClearAllPoints()
    for _, point in ipairs(points) do
        local relative = point[2]
        if not relative or relative == from then relative = to end
        frame:SetPoint(point[1], relative, point[3], point[4], point[5])
    end
end

local function ClaimPet(bar)
    if not bar.actionButtons or #bar.actionButtons ~= 10 then return end
    for _, button in ipairs(bar.actionButtons) do
        if not Available(button) or button:GetWidth() <= 0 or button:GetHeight() <= 0 then return end
        local parent = button:GetParent()
        if parent ~= bar and not (parent and parent == button.container and parent:GetParent() == bar) then return end
    end
    local captured = {}
    for i, button in ipairs(bar.actionButtons) do
        local points = Dock.ReadNativePoints(button)
        if not points then return end
        captured[i] = { button = button, points = points, scale = button:GetScale() }
    end
    petButtons = captured
    -- The default-position art belongs to the stock bar's original screen location.
    for _, texture in ipairs(bar.BackgroundArtTextures or {}) do
        petArt[texture] = texture:GetAlpha()
        texture:SetAlpha(0)
    end
    return true
end

local function PlacePet(rect)
    local count = #petButtons
    local gap = rect.height * 0.12
    local size = math.min(rect.height, (rect.width - (count - 1) * gap) / count)
    local canvasScale = Dock.Canvas:GetEffectiveScale()
    for i, state in ipairs(petButtons) do
        local button = state.button
        local factor = size / math.max(button:GetWidth(), button:GetHeight())
        button:SetScale(factor * canvasScale / button:GetParent():GetEffectiveScale())
        state.appliedScale = button:GetScale()
        button:ClearAllPoints()
        button:SetPoint("CENTER", anchor, "CENTER", (i - (count + 1) / 2) * (size + gap) / factor, 0)
    end
end

local function ClaimTotems(bar)
    local captured = {}
    for _, name in ipairs(totemNames) do
        local frame = _G[name]
        if not Available(frame) or frame:GetParent() ~= bar then return end
        local points = Dock.ReadNativePoints(frame)
        if not points then return end
        captured[#captured + 1] = { frame = frame, points = points }
    end
    if bar:GetWidth() <= 0 or bar:GetHeight() <= 0 then return end
    if not totemContent then
        totemContent = CreateFrame("Frame", nil, bar)
        totemContent:EnableMouse(false)
    elseif totemContent:GetParent() ~= bar then
        totemContent:SetParent(bar)
    end
    totemContent:SetFrameLevel(bar:GetFrameLevel())
    totemFrames = captured
    for _, child in ipairs(captured) do
        MoveTotemChild(child.frame, bar, totemContent, child.points)
    end
    return true
end

local function PlaceTotems(rect)
    local width, height = stock:GetWidth(), stock:GetHeight()
    local factor = math.min(rect.width / width, rect.height / height)
    totemContent:SetScale(factor * Dock.Canvas:GetEffectiveScale() / stock:GetEffectiveScale())
    totemContent:SetSize(width, height)
    totemContent:ClearAllPoints()
    totemContent:SetPoint("CENTER", anchor, "CENTER")
end

function NativeClassBar:Apply(request, layout)
    if InCombatLockdown() then return nil, "Class controls can be positioned after combat." end
    local bar, rect
    if request == "pet" then
        bar, rect = PetActionBar, layout.wideClassControls
    elseif request == "totem" then
        bar, rect = MultiCastActionBarFrame, layout.auras
    end
    if stock and (stock ~= bar or kind ~= request or not rect) then self:Relinquish() end
    if not rect or not Available(bar) then return true end
    if not anchor then
        anchor = CreateFrame("Frame", nil, Dock.Canvas)
        anchor:EnableMouse(false)
    end
    Dock.Place(anchor, rect)
    if not stock then
        if request == "pet" then
            if not ClaimPet(bar) then return true end
        elseif not ClaimTotems(bar) then return true end
        stock, kind = bar, request
        -- A visible native root can otherwise intercept clicks at its old location.
        mouseEnabled = bar:IsMouseEnabled()
        if mouseEnabled then bar:EnableMouse(false) end
    end
    if kind == "pet" then
        PlacePet(rect)
        self.frame = stock
    else
        PlaceTotems(rect)
        self.frame = totemContent
    end
    self.area = rect
    return true
end

function NativeClassBar:Relinquish()
    if not stock then return true end
    if InCombatLockdown() then return nil, "Class controls can be restored after combat." end
    for _, state in ipairs(petButtons) do
        local button = state.button
        local current = Dock.ReadNativePoints(button)
        if not current or (current[1] and current[1][2] == anchor) then SetPoints(button, state.points) end
        if button:GetScale() == state.appliedScale then button:SetScale(state.scale) end
    end
    for texture, alpha in pairs(petArt) do
        if texture:GetAlpha() == 0 then texture:SetAlpha(alpha) end
    end
    for _, child in ipairs(totemFrames) do
        if child.frame:GetParent() == totemContent then
            MoveTotemChild(child.frame, totemContent, stock, Dock.ReadNativePoints(child.frame) or child.points)
        end
    end
    if mouseEnabled and not stock:IsMouseEnabled() then stock:EnableMouse(true) end
    petButtons, petArt, totemFrames = {}, {}, {}
    self.frame, self.area, stock, kind, mouseEnabled = nil, nil, nil, nil, nil
    return true
end
