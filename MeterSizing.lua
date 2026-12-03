local _, Dock = ...
local Sizing = {}
Dock.MeterSizing = Sizing
local draft

function Sizing:CanOpenEditor()
    local manager = EditModeManagerFrame
    return not InCombatLockdown() and manager and manager.CanEnterEditMode
        and manager:CanEnterEditMode() and not manager:IsEditModeLocked()
end

function Sizing:Status()
    local manager = EditModeManagerFrame
    if not (DamageMeter and DamageMeter.IsInitialized and DamageMeter:IsInitialized()
        and manager and manager.GetActiveLayoutInfo and Enum.EditModeDamageMeterSetting) then
        return false, "Enable the WoW damage meter to adjust its size."
    end
    local layout = manager:GetActiveLayoutInfo()
    if not layout or not self:CanOpenEditor() then return false, "Layout editing is currently unavailable." end
    if manager:IsEditModeActive() or manager:HasActiveChanges() then
        return false, "Finish your changes in WoW Edit Mode first."
    end
    local types = Enum.EditModeLayoutType
    if layout.layoutType == types.Override then
        return false, "This temporary WoW layout is locked."
    end
    -- The native setting writer operates on this exact table. Do not apply to a stale frame on a layout switch.
    if DamageMeter.systemInfo ~= manager:GetActiveLayoutSystemInfo(DamageMeter.system, DamageMeter.systemIndex) then
        return false, "Waiting for the active layout."
    end
    if layout.layoutType == types.Preset then
        return true, "WoW will ask you to save a copy of this preset."
    end
    return true, layout.layoutType == types.Account and "Save in WoW Edit Mode to update this shared layout."
        or "Save in WoW Edit Mode to update this character's layout."
end

function Sizing:Read(key)
    local meter = DamageMeter
    local id = Enum.EditModeDamageMeterSetting and Enum.EditModeDamageMeterSetting[key]
    local range = meter and meter.settingDisplayInfoMap and meter.settingDisplayInfoMap[id]
    if range and meter:IsInitialized() and meter:HasSetting(id) then
        local current = meter:GetSettingValue(id)
        if draft and (draft.layout ~= EditModeManagerFrame:GetActiveLayoutInfo()
            or draft.original[key] ~= nil and draft.original[key] ~= current) then draft = nil end
        return (draft and draft.values[key]) or current, range.minValue, range.maxValue
    end
end

function Sizing:Adjust(key, delta)
    if not self:Status() then return end
    local value, low, high = self:Read(key)
    if not value then return end
    local desired = math.max(low, math.min(high, value + delta))
    if desired == value then return end
    draft = draft or { layout = EditModeManagerFrame:GetActiveLayoutInfo(), original = {}, values = {} }
    draft.original[key] = draft.original[key] or value
    draft.values[key] = desired ~= draft.original[key] and desired or nil
    if not next(draft.values) then draft = nil end
end

function Sizing:Discard() draft = nil end
function Sizing:HasDraft(key)
    return draft ~= nil and (key == nil or draft.values[key] ~= nil)
end

function Sizing:OpenEditor()
    if not self:CanOpenEditor() then return end
    local manager = EditModeManagerFrame
    local changes = draft
    if changes then
        if not self:Status() or changes.layout ~= manager:GetActiveLayoutInfo() then return end
        for key, original in pairs(changes.original) do
            if DamageMeter:GetSettingValue(Enum.EditModeDamageMeterSetting[key]) ~= original then return end
        end
    end
    ShowUIPanel(EditModeManagerFrame)
    if not manager:IsEditModeActive() then return end
    Dock.Options:Close()
    if changes and changes.layout == manager:GetActiveLayoutInfo() then
        for key, value in pairs(changes.values) do
            manager:OnSystemSettingChange(DamageMeter, Enum.EditModeDamageMeterSetting[key], value)
        end
    end
    if DamageMeter and DamageMeter:IsShown() then manager:SelectSystem(DamageMeter) end
    draft = nil
end
