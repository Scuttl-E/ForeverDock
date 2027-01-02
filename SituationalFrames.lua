local addonName, Dock = ...
local Frames = {}
Dock.SituationalFrames = Frames
local isSecret = issecretvalue or function() return false end

Frames.Entries = {
    { key = "situationalPlayer", label = "Player", role = "offense", unit = "player", offset = -185 },
    { key = "situationalEnemy", label = "Enemy target", role = "offense", unit = "target", offset = 185, reaction = UnitCanAttack, hostile = true },
    { key = "situationalFriendly", label = "Friendly target", role = "healing", unit = "target", offset = 185, reaction = UnitIsFriend },
}

local classic = {
    Style = "classic", Orientation = "horizontal", PortraitSize = 0,
    VerticalWidth = 44, VerticalHeight = 150, PortraitBelow = false, ResourceLeft = false,
    Portrait = true, Mirror = false, Resource = true, ShowLevel = false, Name = "inside", Align = "auto",
    NameAlign = "auto", HealthAlign = "auto", ClassColorName = false, ShowClass = false, LargerName = false,
    HealthText = "none", ResourceText = "none", HealthFeedback = true, Width = 180, Height = 22,
    Scale = 100, Opacity = 100, BuffLimit=24, DebuffLimit=12, AuraSlots=0, AuraGap=2, AuraReverse=false,
    AuraScale = 100, ShowBuffs = false, ShowDebuffs = false, AuraSwipe = false, AuraAbove = false, VerticalAuraLeft = false,
}
Frames.Modes = {
    situationalPlayer = {"offense", "either", "healing", "always", "combat", "off"},
    situationalEnemy = {"offense", "target", "combat", "off"},
    situationalFriendly = {"healing", "target", "combat", "off"},
}
-- Attention is separate from the frame's look and layout membership. Missing
-- fields mean the old unconditional behavior; no migration writes are needed.
local attention = { Attention = "none", HealthBelow = 100, LowHealthPulse = false, PulseBelow = 30 }
Frames.AttentionModes = {"none", "health", "debuff", "either", "both"}
local attentionModes = {none=true, health=true, debuff=true, either=true, both=true}
function Frames:NeedsHealth(mode) return mode == "health" or mode == "either" or mode == "both" end
function Frames:NeedsDebuff(mode) return mode == "debuff" or mode == "either" or mode == "both" end
Frames.Ranges = {
    HealthBelow = {1, 100}, PulseBelow = {1, 100},
    VerticalWidth = {32, 280}, VerticalHeight = {60, 420}, PortraitSize = {0, 64}, Width = {100, 420}, Height = {16, 54}, Scale = {50, 200}, Opacity = {0, 100},
    BuffLimit={1,40}, DebuffLimit={1,40}, AuraSlots={0,40}, AuraGap={0,10},
    AuraScale = {50, 200}, X = {-2000, 2000}, Y = {-2000, 2000} }
local values = { Name = {inside=true, nameplate=true, stacked=true, above=true, hidden=true}, Align = {auto=true, LEFT=true, CENTER=true, RIGHT=true} }
values.Style = {classic=true, modern=true}
values.Orientation = {horizontal=true, vertical=true}
values.NameAlign, values.HealthAlign = values.Align, values.Align
local numbers = {none=true, percent=true, current=true, both=true}
values.HealthText = {none=true, percent=true, current=true, both=true, combined=true}
values.ResourceText = numbers
values.Anchor = {layout=true, dock=true, fixed=true}

-- Horizontal fields keep their original keys. Only orientation and the
-- global native-frame policies are shared between presentations.
local verticalFields = {AuraAbove="VerticalAuraLeft"}
local verticalDefaults = {
    VerticalName="plate", VerticalHealthText="percent", Mount="top", PowerLayout="attached",
    PowerWidth=10, CaptionWidth=0, ValuePosition="auto", VerticalKeepNative=false,
}
values.VerticalName = {nameplate=true, plate=true, above=true, below=true, hidden=true}
values.VerticalStyle = values.Style
values.Mount = {top=true, bottom=true, hidden=true}
values.PowerLayout = {attached=true, separate=true, bottom=true, hidden=true}
values.ValuePosition = {auto=true, inside=true, below=true}
Frames.Ranges.PowerWidth, Frames.Ranges.CaptionWidth = {6,24}, {0,320}
for _, field in ipairs({"Width","Height","X","Y","Anchor","Visibility","Style","Scale","Opacity",
    "Name","NameAlign","HealthAlign","Align","ShowLevel","ClassColorName","ShowClass","LargerName","HealthText","ResourceText","HealthFeedback","PortraitSize",
    "BuffLimit","DebuffLimit","AuraSlots","AuraGap","AuraReverse","ShowBuffs","ShowDebuffs","AuraScale","AuraSwipe","KeepNative","Attention","HealthBelow","LowHealthPulse","PulseBelow"}) do
    local v = "Vertical" .. field
    verticalFields[field] = v
    if verticalDefaults[v] == nil then
        verticalDefaults[v] = classic[v]
        if verticalDefaults[v] == nil then verticalDefaults[v] = classic[field] end
        if verticalDefaults[v] == nil then verticalDefaults[v] = attention[field] end
    end
    Frames.Ranges[v] = Frames.Ranges[v] or Frames.Ranges[field]
    values[v] = values[v] or values[field]
end
values.VerticalAttention = attentionModes
for _, item in ipairs(Dock.FrameExtras.target) do
    local function extra(field, default, range)
        classic[field] = default
        verticalFields[field] = "Vertical"..field
        verticalDefaults["Vertical"..field] = default
        Frames.Ranges[field], Frames.Ranges["Vertical"..field] = range, range
    end
    extra(item[1], item[4]==true)
    if item[3] then
        extra(item[1].."Scale",100,{50,200})
        extra(item[1].."X",0,{-2000,2000})
        extra(item[1].."Y",0,{-2000,2000})
    end
end

function Frames:Field(profile, key, field)
    if profile[key .. "Orientation"] == "vertical" then return verticalFields[field] or field end
    return field
end

function Frames:Active(profile, key, field)
    if profile[key.."Orientation"]=="vertical" then
        if field=="Portrait" then return self:Read(profile,key,"Mount")~="hidden" end
        if field=="Resource" then return self:Read(profile,key,"PowerLayout")~="hidden" end
    end
    return self:Read(profile, key, self:Field(profile, key, field))
end

-- Leave Blizzard in control unless the user explicitly chose Hide.
function Frames:NativeTargetMode(profile)
    return profile and profile.nativeTargetMode=="hide" and "hide" or "keep"
end

function Frames:Range(profile, key, field)
    local range = self.Ranges[field]
    if field ~= "Height" or profile[key .. "Name"] ~= "stacked" then return range end
    -- ResourceMeter has a 1/8-height lip on each side. Leave space inside
    -- the continuous health fill for both font lines and their descenders.
    local _, size = GameFontHighlightSmall:GetFont()
    if isSecret(size) or type(size) ~= "number" then size = 12 end
    local minimum = math.max(40, math.ceil((2 * (Dock.Fonts.Size(size, "frames") + (profile[key.."LargerName"] and 2 or 0)) + 4) / 0.75))
    return {minimum, math.max(minimum, range[2])}
end

function Frames:Read(profile, key, field)
    -- Dormant old values are not read, normalized or removed.
    if field=="TextOutline" or field=="VerticalTextOutline" then return "auto" end
    local v = profile[key .. field]
    if attention[field] ~= nil then
        if field == "Attention" then return attentionModes[v] and v or attention.Attention end
        if field == "LowHealthPulse" then return v == true end
        local n = tonumber(v)
        return n and n == n and math.max(1, math.min(100, math.floor(n + 0.5))) or attention[field]
    end
    if field == "VerticalX" or field == "VerticalY" then
        return v or 0
    end
    if field == "Height" and profile[key .. "Name"] == "stacked" then
        local range = self:Range(profile, key, field)
        return math.max(range[1], math.min(range[2], tonumber(v) or classic.Height))
    end
    if field == "NameAlign" or field == "HealthAlign" then
        return values[field][v] and v or "auto"
    end
    if v ~= nil then return v end
    if verticalDefaults[field] ~= nil then return verticalDefaults[field] end
    if field == "VerticalVisibility" then return profile[key .. "Visibility"] or "off" end
    if field == "X" or field == "Y" then return 0 end
    if field == "Anchor" or field == "VerticalAnchor" then
        local mode = self:Read(profile, key, field == "Anchor" and "Visibility" or "VerticalVisibility")
        return (mode == "offense" or mode == "healing" or mode == "either") and "layout" or "fixed"
    end
    return classic[field]
end

-- Static defaults only. Inherited vertical offsets and dynamic anchors
-- are intentionally not treated as equivalent to a stored value.
function Frames:ImplicitPreference(fullKey)
    for _, entry in ipairs(self.Entries) do
        if fullKey:sub(1,#entry.key)==entry.key then
            local field=fullKey:sub(#entry.key+1)
            if verticalDefaults[field]~=nil then return verticalDefaults[field] end
            if field=="HealthFeedback" then return classic[field] end
            for _, item in ipairs(Dock.FrameExtras.target) do
                if field==item[1] or (item[3] and (field==item[1].."X" or field==item[1].."Y" or field==item[1].."Scale")) then
                    return classic[field]
                end
            end
        end
        for field, default in pairs(attention) do
            if fullKey == entry.key .. field then return default end
        end
        for _, field in ipairs({"BuffLimit","DebuffLimit","AuraSlots","AuraGap","AuraReverse","Orientation", "AuraAbove", "VerticalAuraLeft", "VerticalWidth", "VerticalHeight", "PortraitBelow", "ResourceLeft", "ClassColorName", "ShowClass", "LargerName"}) do
            if fullKey == entry.key .. field then return classic[field] end
        end
    end
end

function Frames:Valid(key, field, v)
    if field=="TextOutline" or field=="VerticalTextOutline" then return false end
    if field == "Visibility" or field == "VerticalVisibility" then
        for _, mode in ipairs(self.Modes[key]) do if v == mode then return true end end
        return false
    end
    if field == "Attention" then return attentionModes[v] == true end
    if field == "LowHealthPulse" then return type(v) == "boolean" end
    if values[field] then return values[field][v] == true end
    if type(verticalDefaults[field]) == "boolean" then return type(v) == "boolean" end
    return type(v) == "boolean" and (type(classic[field]) == "boolean"
        or (field == "KeepNative" and key ~= "situationalPlayer"))
end

-- Snapshot formerly shared settings once. A never-used vertical frame
-- starts compact, but retains the user's activation and position.
local function HasLegacyVertical(profile,key)
    return profile[key.."Orientation"]=="vertical" or profile[key.."VerticalWidth"]~=nil
        or profile[key.."VerticalHeight"]~=nil or profile[key.."VerticalX"]~=nil
        or profile[key.."VerticalY"]~=nil or profile[key.."VerticalAuraLeft"]~=nil
        or profile[key.."PortraitBelow"]==true or profile[key.."ResourceLeft"]==true
end

function Frames:StartVertical(profile, key)
    local legacy=HasLegacyVertical(profile,key)
    local changes = {[key.."VerticalReady"]=true}

    local function seed(field, value)
        if profile[key..field]==nil then changes[key..field]=value end
    end
    for field, destination in pairs(verticalFields) do
        if field~="Width" and field~="Height" and field~="AuraAbove" and field~="Name"
            and (legacy or field=="Visibility" or field=="X" or field=="Y" or field=="Anchor"
                or field=="KeepNative" or attention[field]~=nil) then
            local value=profile[key..field]
            if field=="Style" and value=="nameplate" then value="classic" end
            seed(destination,value)
        end
    end
    if legacy then
        seed("VerticalWidth",110)
        seed("VerticalHealthText",profile[key.."HealthText"] or "none")
        seed("VerticalName",profile[key.."Name"]=="hidden" and "hidden" or "plate")
        seed("Mount",profile[key.."Portrait"]==false and "hidden" or profile[key.."PortraitBelow"] and "bottom" or "top")
        seed("PowerLayout",profile[key.."Resource"]==false and "hidden" or "separate")
    end
    return changes
end

-- Former Nameplate Style masked independently stored component preferences.
-- Keep the exact sparse originals for recovery; the migrated component values
-- are the only values used by rendering, editing, appearance copy and reset.
function Frames:HasLegacyNameplate(profile)
    for _,entry in ipairs(self.Entries) do
        local key=entry.key
        if profile[key.."Style"]=="nameplate" or profile[key.."VerticalStyle"]=="nameplate" then return true end
    end
    return false
end

local function MigrateLegacyNameplate(profile,key,prefix)
    if profile[prefix.."Style"]~="nameplate" then return end
    local changes={
        [prefix.."Style"]="modern", [prefix.."Name"]="nameplate", [prefix.."HealthText"]="combined",
        [prefix.."NameAlign"]=prefix==key and "LEFT" or "CENTER",
        [prefix.."HealthAlign"]=prefix==key and "LEFT" or "CENTER",
    }
    if prefix==key then
        changes[key.."Portrait"]=false
        changes[key.."Resource"]=false
        changes[key.."Mirror"]=false
    else
        changes[key.."Mount"]="hidden"
        changes[key.."PowerLayout"]="hidden"
        changes[key.."ValuePosition"]="below"
    end
    local recovery=profile.situationalNameplateLegacy
    if type(recovery)~="table" then recovery={}; profile.situationalNameplateLegacy=recovery end
    if not recovery[prefix] then
        local snapshot={}
        for field in pairs(changes) do snapshot[field]=profile[field] end
        recovery[prefix]=snapshot
    end
    for field,value in pairs(changes) do profile[field]=value end
end

function Frames:Init(profile)
    for _, entry in ipairs(self.Entries) do
        local key = entry.key
        if not self:Valid(key, "Visibility", profile[key .. "Visibility"]) then
            profile[key .. "Visibility"] = profile[key] == true and entry.role or "off"
        end
        profile[key] = nil
        local combined = profile[key .. "ShowAuras"]
        if combined ~= nil then
            for _, field in ipairs({"ShowBuffs", "ShowDebuffs"}) do
                if profile[key .. field] == nil then profile[key .. field] = combined == true end
            end
            profile[key .. "ShowAuras"] = nil
        end
        if not profile[key.."VerticalReady"] and HasLegacyVertical(profile,key) then
            for k,v in pairs(self:StartVertical(profile,key)) do profile[k]=v end
        end
        -- Seed the existing vertical snapshot from pre-conversion preferences,
        -- then migrate only orientations that actually used the old style.
        MigrateLegacyNameplate(profile,key,key)
        MigrateLegacyNameplate(profile,key,key.."Vertical")
    end
end

local sharedLook = {"Style","PortraitSize","Name","ShowLevel","ClassColorName","ShowClass","LargerName","Align","NameAlign","HealthAlign",
    "HealthText","ResourceText","HealthFeedback","Width","Height","Scale","Opacity","BuffLimit","DebuffLimit","AuraSlots","AuraGap","AuraReverse","AuraScale","ShowBuffs","ShowDebuffs","AuraSwipe","AuraAbove"}
local horizontalLook = {"Portrait","Mirror","Resource"}
local verticalLook = {"Mount","PowerLayout","ResourceLeft","PowerWidth","CaptionWidth","ValuePosition"}
for _,field in ipairs(sharedLook) do
    horizontalLook[#horizontalLook+1]=field
    verticalLook[#verticalLook+1]=verticalFields[field]
end
local function Look(profile,key)
    return profile[key.."Orientation"]=="vertical" and verticalLook or horizontalLook
end

function Frames:ResetAppearance(profile,key)
    local changes = {}
    for _,field in ipairs(Look(profile,key)) do
        local value=verticalDefaults[field]
        if value==nil then value=classic[field] end
        changes[key..field]=value
    end
    return changes
end

local keepWhenMatching = {BuffLimit=true, DebuffLimit=true, AuraSlots=true, AuraGap=true, AuraReverse=true, Mirror=true, PortraitBelow=true, ResourceLeft=true, ShowBuffs=true, ShowDebuffs=true, AuraSwipe=true, AuraAbove=true, VerticalAuraLeft=true}
local targetKeys = {situationalEnemy=true, situationalFriendly=true}

function Frames:TargetCopyPlan(profile, source, target, scope)
    if not profile or source == target or not self.Modes[source] or not self.Modes[target]
        or (scope ~= "full" and (scope ~= "match" or not targetKeys[source] or not targetKeys[target])) then return end
    local plan = {profile=profile, source=source, target=target, scope=scope, fields={}, changes={}}
    -- Copies affect only the matching active orientation.
    if Look(profile,source) ~= Look(profile,target) then return end
    for _, field in ipairs(Look(profile,source)) do
        if scope == "full" or not keepWhenMatching[field:gsub("^Vertical","")] and field~="VerticalAuraLeft" then
            local value = self:Read(profile, source, field)
            local range = self:Range(profile, source, field)
            if range then
                if type(value) ~= "number" or value ~= value then return end
                value = math.max(range[1], math.min(range[2], math.floor(value + 0.5)))
            elseif not self:Valid(target, field, value) then
                return
            end
            local before = self:Read(profile, target, field)
            local key = target .. field
            -- Height has a font-aware effective minimum in the stacked layout.
            -- When copying a different name layout, an equal old *effective* height
            -- can conceal a lower raw height which would reappear after the copy.
            local heightChangesLayout = field == "Height"
                and self:Read(profile, source, "Name") ~= self:Read(profile, target, "Name")
                and profile[key] ~= value
            if before ~= value or heightChangesLayout then
                plan.fields[#plan.fields+1] = {field=field, key=key, before=before, after=value, rawBefore=profile[key]}
                plan.changes[key] = value
            end
        end
    end
    return plan
end

function Frames:Follows(profile, entry, role)
    local mode = self:Active(profile, entry.key, "Visibility")
    return mode == role or mode == "either"
end

-- Independent frames can be arranged without joining the layout transform.
function Frames:InLayoutPreview(profile, entry, role)
    local mode = self:Active(profile, entry.key, "Visibility")
    if mode == "always" or mode == "target" or mode == "combat" then
        return entry.unit == "player" or entry.role == role
    end
    return self:Follows(profile, entry, role)
end

local frames, settings, preview = {}
local enemyPreviewRank="elite"
local ordinaryFrames, secureFrames = {}, {}
local nativePark, nativeStatus = nil, "Native target retained"
local nativeHiddenHolder,nativeHolderFallback
local nativeHolderRetry=true
local nativeParkRetry,secureRefreshPending=true,false
local secureFault=false
local nativeParkCheckedAt
local secureFailures={}
local referenceKey, previewPartner, previewCleanup
local moving
local outlines = {}
local actionHandle, layoutDrag
local events = CreateFrame("Frame")
local auraPresence, debuffTriggers, attentionTriggers = {}, false, false
local restrictionPending
local unknownAura = {} -- separate from a known false; nil means no current query
local function InvalidateAuras(unit)
    if unit == "player" or unit == "target" then auraPresence[unit] = nil else auraPresence = {} end
end

local function HasDebuff(unit)
    local status = auraPresence[unit]
    if status ~= nil then
        if status == unknownAura then return nil end
        return status
    end
    -- The filtered instance-ID list is public when aura access is allowed.
    -- Never inspect individual IDs, aura records, names, or private auras.
    local ok, present = pcall(function()
        if not C_UnitAuras or not C_UnitAuras.GetUnitAuraInstanceIDs then return nil end
        local ids = C_UnitAuras.GetUnitAuraInstanceIDs(unit, "HARMFUL", 1)
        if isSecret(ids) or type(ids) ~= "table" or (issecrettable and issecrettable(ids))
            or (canaccesstable and not canaccesstable(ids)) then return nil end
        local count = #ids
        if isSecret(count) or (canaccessvalue and not canaccessvalue(count)) then return nil end
        return count > 0
    end)
    if not ok or type(present) ~= "boolean" then auraPresence[unit] = unknownAura return nil end
    auraPresence[unit] = present
    return present
end

-- Build step curves from public preferences only. The client evaluates the
-- unit's potentially-secret health and sends opacity directly to its renderer.
local function PrepareCurve(frame, field, threshold, opacity)
    local record = frame[field]
    if record and record.threshold == threshold and record.opacity == opacity and record.curve then return end
    local new = {threshold=threshold, opacity=opacity}
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateCurve()
        c:SetType(Enum.LuaCurveType.Step)
        c:AddPoint(0, opacity)
        c:AddPoint(threshold / 100, 0)
        return c
    end)
    if ok then new.curve = curve end
    frame[field] = new
end

local function SetHealthAlpha(region, unit, record, fallback)
    if record and record.curve then
        -- In particular don't test `result == nil`: even that is a forbidden
        -- comparison when a valid health query returns a secret number.
        local ok = pcall(function()
            region:SetAlpha(UnitHealthPercent(unit, false, record.curve))
        end)
        if ok then return true end
    end
    region:SetAlpha(fallback)
    return false
end

-- Returns a public logical eligibility plus whether to use the health display
-- curve. Aura absence is never inferred from hidden icons or denied access.
local function AttentionState(mode, unit)
    if mode == "none" then return true, false end
    if mode == "health" then return true, true end
    local present = HasDebuff(unit)
    if present == nil then
        -- Debuff knowledge can be unavailable in combat. Combined modes
        -- still have a usable health threshold; debuff-only has none.
        return true, mode == "either" or mode == "both"
    end
    if mode == "debuff" then return present, false, present end
    if mode == "either" then return true, not present, present end
    return present, present, present -- low health AND debuff
end

local function StopPulse(frame)
    local pulse = frame.lowHealthPulse
    if not pulse then return end
    if pulse.playing then pulse.animation:Stop() pulse.playing = false end
    pulse.previewing = nil
    pulse.gate:SetAlpha(0)
    pulse.gate:Hide()
end

local function ConfigurePulse(frame)
    if not frame.lowHealthPulse then
        -- Anchor to the health shell, not the portrait, captions or resource
        -- rail. An independent alpha gate applies the secret health result;
        -- only its child is animated, so configured frame opacity is intact.
        local gate = CreateFrame("Frame", nil, frame)
        gate:EnableMouse(false)
        local glow = CreateFrame("Frame", nil, gate)
        glow:EnableMouse(false)
        glow:SetAllPoints(gate)
        for _, side in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
            local line = glow:CreateTexture(nil, "OVERLAY")
            line:SetColorTexture(1, .32, .14, .8)
            if side == "TOP" or side == "BOTTOM" then
                line:SetPoint(side .. "LEFT", glow, side .. "LEFT")
                line:SetPoint(side .. "RIGHT", glow, side .. "RIGHT")
                line:SetHeight(2)
            else
                line:SetPoint("TOP" .. side, glow, "TOP" .. side)
                line:SetPoint("BOTTOM" .. side, glow, "BOTTOM" .. side)
                line:SetWidth(2)
            end
        end
        local animation = glow:CreateAnimationGroup()
        animation:SetLooping("BOUNCE")
        local pulse = animation:CreateAnimation("Alpha")
        pulse:SetFromAlpha(.24)
        pulse:SetToAlpha(.86)
        pulse:SetDuration(.9)
        pulse:SetSmoothing("IN_OUT")
        frame.lowHealthPulse = {gate=gate, glow=glow, animation=animation}
        gate:SetAlpha(0)
        gate:Hide()
    end
    local gate, shell = frame.lowHealthPulse.gate, frame.health:GetParent()
    gate:ClearAllPoints()
    gate:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, 0)
    gate:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", 0, 0)
    gate:SetFrameLevel(shell:GetFrameLevel() + 4)
    frame.lowHealthPulse.glow:SetFrameLevel(gate:GetFrameLevel() + 1)
end

local function RefreshPulse(frame, entry, visible, previewing)
    local pulse = frame.lowHealthPulse
    if not pulse or not visible or not Frames:Active(settings, entry.key, "LowHealthPulse") then
        StopPulse(frame)
        return
    end
    previewing = not not previewing
    if pulse.previewing ~= nil and pulse.previewing ~= previewing then StopPulse(frame) end
    pulse.previewing = previewing
    if previewing then pulse.gate:SetAlpha(1) -- a deliberate public preview example
    elseif not SetHealthAlpha(pulse.gate, entry.unit, frame.pulseCurve, 0) then
        StopPulse(frame) -- fail closed: don't claim to know about low health
        return
    end
    pulse.gate:Show()
    if not pulse.playing then pulse.animation:Play() pulse.playing = true end
end
-- WoW owns live aura selection, textures and expiration. Only the layout
-- preview uses addon-owned textures, never combat aura records.
local auraSize = 20
-- All distances here are in unscaled icon units. Never count live aura data.
local function AuraLayout(get, span)
    local relative=get("AuraScale")/get("Scale")
    local gap=get("AuraGap")
    local step=auraSize+gap
    local slots=get("AuraSlots")
    if slots==0 then slots=math.max(1,math.floor((span/relative+gap)/step)) end
    local buffs=get("ShowBuffs") and get("BuffLimit") or 0
    local debuffs=get("ShowDebuffs") and get("DebuffLimit") or 0
    local lines=math.ceil(buffs/slots)+math.ceil(debuffs/slots)
    return {relative=relative,gap=gap,step=step,slots=slots,lineSize=slots*step-gap,
        span=math.max(0,math.min(slots,buffs+debuffs)*step-gap),
        depth=math.max(0,lines*step-gap),buffs=buffs,debuffs=debuffs,reverse=get("AuraReverse")}
end
local function NewAuraSwipe(parent, icon)
    local clock = CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
    clock:SetAllPoints(icon)
    clock:EnableMouse(false)
    clock:SetReverse(true)
    clock:SetDrawSwipe(true)
    clock:SetSwipeColor(0, 0, 0, .65)
    clock:SetDrawEdge(false)
    clock:SetDrawBling(false)
    clock:SetHideCountdownNumbers(true)
    Dock.ActionStyles.AuraClock(clock, .65)
    return clock
end

local function InitAuraIcon(button, swipe, hover)
    -- Flow layout reserves space but only anchors the pooled button.
    button:SetSize(auraSize, auraSize)
    local icon = button.dockAuraIcon
    if not icon then
        icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(button)
        button.dockAuraIcon = icon
    end
    button:SetIcon(icon)
    Dock.ActionStyles.Aura(button, icon)
    if swipe and button.SetDurationCooldown then
        -- WoW owns timing and clears the clock when the pooled aura changes.
        button.dockSwipe = button.dockSwipe or NewAuraSwipe(button, icon)
        button:SetDurationCooldown(button.dockSwipe)
    end
    -- Let WoW resolve the hovered aura, including restricted combat data.
    button:SetMouseClickEnabled(false)
    button:SetMouseMotionEnabled(hover)
    button:SetTooltipAnchorPoint("ANCHOR_BOTTOMLEFT", 0, 0)
    button:SetHideTooltipInCombat(not hover)
end

local function SelectAuraPool(strip, container)
    if strip.container == container then return false end
    if strip.container then
        -- Hide first: the old pool must stop receiving mouse motion before
        -- its parent can acquire a health-dependent or zero alpha.
        strip.container:Hide()
        strip.container:SetEnabled(false)
    end
    strip.container = container
    return true
end

local function PrepareAuraPool(strip, entry, mode, buffs, debuffs, swipe, hover)
    if not hover then mode = mode .. "Display" end
    if swipe then mode = mode .. "Swipe" end
    strip.containers = strip.containers or {}
    local container = strip.containers[mode]
    local layout=strip.layout
    local fresh=not container
    if fresh then
        container = CreateFrame("AuraContainer", nil, strip, "CustomAuraContainerTemplate")
        strip.containers[mode] = container
        container:Hide()
        container:SetEnabled(false)
        container:SetSize(1, 1)
        container:SetUnit(entry.unit)
        container:SetFlowLayoutPadding(0, 0, 0, 0)
    end
    local filters = AuraUtil.AuraFilters
    local function Group(key, filter, order, limit)
        local options={elementWidth=auraSize,elementHeight=auraSize,elementSpacing=layout.gap,
            lineSpacing=layout.gap,groupLineSpacing=layout.gap,layoutIndex=order}
        if fresh then
            container:AddAuraGroup(key, filter, {
                maxFrameCount=limit, layout=options,
                sortMethod=AuraContainerSortMethod.Default,
                sortDirection=AuraContainerSortDirection.Normal,
                initializeFrame=function(button) InitAuraIcon(button,swipe,hover) end,
            })
        else
            container:SetAuraGroupMaxFrameCount(key,limit)
            container:SetAuraGroupLayout(key,options)
        end
    end
    if debuffs then
        Group("Debuffs",AuraUtil.CreateFilterString(filters.Harmful,filters.IncludeNameplateOnly),
            buffs and not entry.hostile and 2 or 1,layout.debuffs)
    end
    if buffs then Group("Buffs",filters.Helpful,debuffs and entry.hostile and 2 or 1,layout.buffs) end
    local direction = AnchorUtil.FlowDirection
    local edge
    if strip.vertical then
        edge = (layout.reverse and "BOTTOM" or "TOP") .. (strip.left and "RIGHT" or "LEFT")
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Vertical)
        container:SetFlowLayoutMaximumLineSize(strip.lineSize)
        container:SetFlowLayoutGrowthDirection(strip.left and direction.Left or direction.Right, layout.reverse and direction.Up or direction.Down)
    else
        edge = (strip.above and "BOTTOM" or "TOP") .. (strip.mirrored and "RIGHT" or "LEFT")
        container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
        container:SetFlowLayoutMaximumLineSize(strip.lineSize)
        container:SetFlowLayoutGrowthDirection(strip.mirrored and direction.Left or direction.Right, strip.above and direction.Up or direction.Down)
    end
    strip.edge=edge
    container:SetFlowLayoutAnchorPoint(edge)
    container:ClearAllPoints()
    container:SetPoint(edge, strip, edge, 0, 0)
    return container
end

local function PrepareOrHover(strip, entry)
    if not strip.orDisplay or strip.orHover or InCombatLockdown() or restrictionPending then return end
    -- If Apply was interrupted by a restriction or happened in lockdown,
    -- recover the alternate on the next safe refresh. Never create this
    -- alternate in combat; reuse its already configured native pool there.
    local buffs = Frames:Active(settings, entry.key, "ShowBuffs") == true
    local debuffs = Frames:Active(settings, entry.key, "ShowDebuffs") == true
    local mode = buffs and (debuffs and "both" or "buffs") or (debuffs and "debuffs")
    if not mode then return end
    strip.orHover = PrepareAuraPool(strip, entry, mode, buffs, debuffs, strip.swipe, true)
    strip.orHover:Hide()
    strip.orHover:SetEnabled(false)
end

local function ConfigureAuras(strip, entry, buffs, debuffs)
    local mode = buffs and (debuffs and "both" or "buffs") or (debuffs and "debuffs")
    local swipe = Frames:Active(settings, entry.key, "AuraSwipe") == true
    local condition = Frames:Active(settings, entry.key, "Attention")
    local positive = (Frames:Active(settings, entry.key, "Opacity") or 100) > 0
    strip.swipe = swipe
    strip.orDisplay, strip.orHover = nil, nil
    if not mode then SelectAuraPool(strip, nil) return end
    local default = PrepareAuraPool(strip, entry, mode, buffs, debuffs, swipe, positive and not Frames:NeedsHealth(condition))
    SelectAuraPool(strip, default)
    strip.debuffsFirst=entry.hostile
    if condition == "either" and positive then
        -- Both native pools are configured here, never lazily on a combat
        -- aura event. A known public debuff can remove the health gate.
        strip.orDisplay = default
        PrepareOrHover(strip, entry)
    end
    default:SetEnabled(true)
end

local function SelectOrAuraPool(frame, allowHover)
    local strip = frame.auras
    if not strip.orDisplay then return end
    if SelectAuraPool(strip, allowHover and strip.orHover or strip.orDisplay) then
        frame.auraMode = nil
    end
end

local function ShowAuras(strip, enabled, previewed)
    strip:SetShown(enabled)
    if strip.orDisplay and strip.container then
        strip.container:SetEnabled(enabled and not previewed)
    end
    local index=0
    if enabled then strip.container:SetShown(not previewed) end
    if enabled and previewed then
        local edge,step=strip.edge,strip.layout.step
        local function PreviewIcon(texture,line,offset)
            index=index+1
            local icon = strip.icons[index] or strip:CreateTexture(nil, "ARTWORK")
            strip.icons[index] = icon
            icon:SetSize(auraSize, auraSize)
            icon:ClearAllPoints()
            if strip.vertical then
                icon:SetPoint(edge,strip,edge,line*(strip.left and -step or step),offset*(strip.layout.reverse and step or -step))
            else
                icon:SetPoint(edge,strip,edge,offset*(strip.mirrored and -step or step),line*(strip.above and step or -step))
            end
            icon:SetTexture(texture)
            Dock.ActionStyles.Aura(strip, icon)
            icon:Show()
            if strip.swipe then
                icon.sampleClock = icon.sampleClock or NewAuraSwipe(strip, icon)
                icon.sampleClock:SetCooldown(GetTime() - (index * 37 % 115), 120)
                icon.sampleClock:Show()
            elseif icon.sampleClock then icon.sampleClock:Hide() end
        end
        -- Match the native group boundaries even when the last line is partial.
        local lineStart=0
        local function PreviewGroup(count,first,second)
            for i=0,count-1 do
                PreviewIcon(i%2==0 and first or second,lineStart+math.floor(i/strip.lineSlots),i%strip.lineSlots)
            end
            lineStart=lineStart+math.ceil(count/strip.lineSlots)
        end
        if strip.debuffsFirst then PreviewGroup(strip.layout.debuffs,136243,136118) end
        PreviewGroup(strip.layout.buffs,135987,135932)
        if not strip.debuffsFirst then PreviewGroup(strip.layout.debuffs,136243,136118) end
    end
    -- Release only samples no longer displayed. Reused preview icons retain
    -- their own mask/crop/overlay instead of detaching and repainting each tick.
    for i=index+1,#strip.icons do
        local icon=strip.icons[i]
        Dock.ActionStyles.Aura(nil,icon)
        icon:Hide()
        if icon.sampleClock then icon.sampleClock:Hide() end
    end
end

local function Meter(frame)
    local shell = CreateFrame("Frame", nil, frame)
    shell:SetAllPoints(frame)
    local meter, mask, channel, well = Dock.Theme.ResourceMeter(shell)
    shell.mask, shell.channel, shell.well = mask, channel, well
    shell.edge = shell:CreateTexture(nil, "BACKGROUND", nil, -5)
    shell.edge:SetAllPoints()
    Dock.Theme.Color(shell.edge, "SetColorTexture", "accent", .72, .55, .4, .8)
    shell.track = shell:CreateTexture(nil, "BACKGROUND", nil, -4)
    shell.track:SetColorTexture(.055, .05, .06, 1)
    shell.sheen = meter:CreateTexture(nil, "ARTWORK", nil, 1)
    shell.sheen:SetAllPoints()
    shell.sheen:SetColorTexture(1, 1, 1, 1)
    meter:SetMinMaxValues(0, 1)
    return meter
end

-- Classic horizontal bars keep their original chamfered art. Tall bars use
-- a fixed-width rim so the horizontal corner art is never stretched vertically.
local function StyleMeter(meter, modern, vertical)
    local shell = meter:GetParent()
    meter:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    local inset = modern and 1 or vertical and 2 or nil
    shell.edge:SetShown(inset ~= nil)
    if shell.modernEdge ~= modern then
        if modern then
            -- Keep modern chrome neutral across all themes, including live
            -- theme changes. A classic vertical rim still uses its theme.
            Dock.Theme.UnbindColor(shell.edge)
            shell.edge:SetColorTexture(.20, .20, .20, 1)
        else
            Dock.Theme.Color(shell.edge, "SetColorTexture", "accent", .72, .55, .4, .8)
        end
        shell.modernEdge = modern
    end
    shell.track:SetShown(inset ~= nil)
    shell.sheen:SetShown(modern or vertical)
    if shell.verticalSheen ~= vertical then
        shell.verticalSheen = vertical
        shell.sheen:SetGradient(vertical and "HORIZONTAL" or "VERTICAL",
            CreateColor(0,0,0,vertical and .19 or .10), CreateColor(1,1,1,vertical and .13 or .08))
    end
    if shell.flatInset == inset then return end
    local texture = meter:GetStatusBarTexture()
    if not shell.flatInset then texture:RemoveMaskTexture(shell.mask) end
    shell.flatInset = inset
    shell.channel:SetShown(not inset)
    shell.well:SetShown(not inset)
    texture:SetTexture(modern and "Interface\\Buttons\\WHITE8X8" or Dock.Theme.ResourceFill)
    if inset then
        shell.track:SetPoint("TOPLEFT", inset, -inset)
        shell.track:SetPoint("BOTTOMRIGHT", -inset, inset)
    else
        texture:AddMaskTexture(shell.mask)
    end
    -- A style change may leave the shell at exactly the same size.
    Dock.Theme.FitResourceMeter(shell, shell:GetSize())
end

-- Target details use the same shell, mask and theme bindings as the unit.
function Frames:DetailMeter(parent, r, g, b)
    local bar = Meter(parent)
    bar:SetStatusBarColor(r, g, b)
    local shell = bar:GetParent()
    shell:ClearAllPoints()
    shell.fill = bar
    return shell
end

function Frames:StyleDetail(shell, modern)
    StyleMeter(shell.fill, modern, false)
end

local function IndividualPreview()
    return settings and preview and Frames.Modes[preview] and Dock:CanEditFloatingOpacity()
end

local function PreviewReference()
    if not IndividualPreview() then return end
    if previewPartner then return previewPartner end
    if preview ~= "situationalPlayer" then return "situationalPlayer" end
    local mode = Frames:Active(settings,"situationalPlayer","Visibility")
    if mode == "healing" or (mode == "either" and Dock.Bars:IsCombatVisible("healing")) then
        return "situationalFriendly"
    elseif mode == "offense" or mode == "either" then
        return "situationalEnemy"
    elseif Frames:Active(settings,"situationalEnemy","Visibility") == "off" and Frames:Active(settings,"situationalFriendly","Visibility") ~= "off" then
        return "situationalFriendly"
    end
    return "situationalEnemy"
end

local function IsReference(entry)
    return IndividualPreview() and entry.key == referenceKey
end

-- Sample classification is session state only. A live enemy, friendly sample,
-- miniature target-of-target and whole-layout preview must never inherit it.
function Frames:CanPreviewEnemyRank()
    return not not (not InCombatLockdown() and IndividualPreview()
        and (preview=="situationalEnemy" or referenceKey=="situationalEnemy"))
end

function Frames:GetPreviewRank(unit,key)
    if unit=="target" and key=="situationalEnemy" and self:CanPreviewEnemyRank() then
        return enemyPreviewRank
    end
    return "elite"
end

function Frames:SetEnemyPreviewRank(rank)
    if isSecret(rank) or not self:CanPreviewEnemyRank() then return false end
    if rank~="normal" and rank~="elite" and rank~="rare" and rank~="rareelite" and rank~="worldboss" then return false end
    if enemyPreviewRank==rank then return true end
    enemyPreviewRank=rank
    self:Refresh()
    local frame=frames.situationalEnemy
    if frame and not frame.dockSecureUnit and Dock.FrameExtras.RefreshPreviewRank then
        Dock.FrameExtras:RefreshPreviewRank(frame)
    end
    return true
end

local function Role(entry)
    local mode = Frames:Active(settings, entry.key, "Visibility")
    if mode == "either" then
        if preview == "healing" or preview == "offense" then return preview end
        -- An appearance preview must not move a live Player who follows
        -- whichever layout is actually visible. Whole-layout preview above
        -- still deliberately uses the role being edited.
        return Dock.Bars:IsCombatVisible("healing") and "healing" or "offense"
    end
    if mode == "offense" or mode == "healing" then return mode end
end

local function Place(frame, entry)
    local key = entry.key
    frame.layoutRole = Role(entry)
    local factor, groupX, groupY = Dock.Layout.SituationalTransform(settings, frame.layoutRole)
    local scale = (Frames:Active(settings, key, "Scale") or 100) / 100
    frame:SetScale(scale * factor)
    frame:ClearAllPoints()
    local anchor, dy = Dock.CombatRows:Attachment(settings, frame.layoutRole, Frames:Active(settings, key, "Anchor"))
    local w, h = Dock.Canvas:GetSize()
    frame:SetPoint("CENTER", anchor, "BOTTOMLEFT",
        entry.offset + Frames:Read(settings, key, Frames:Field(settings, key, "X")) + (w / 2 + groupX) / (scale * factor),
        -110 + Frames:Read(settings, key, Frames:Field(settings, key, "Y")) + (h / 2 + groupY + dy) / (scale * factor))
end

local function IsPreviewed(entry)
    return settings and preview and ((IndividualPreview() and preview == entry.key)
        or (Dock:CanEditFloatingOpacity() and (preview == "offense" or preview == "healing")
            and Frames:InLayoutPreview(settings, entry, preview)))
end

function Frames:SetDragHighlight(frame, shown)
    if shown and not frame.dragHighlight then
        local highlight = CreateFrame("Frame", nil, frame)
        highlight:SetAllPoints(frame)
        highlight:SetFrameLevel(frame:GetFrameLevel() + 5)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            local line = highlight:CreateTexture(nil, "OVERLAY")
            if side == "TOP" or side == "BOTTOM" then
                line:SetPoint(side .. "LEFT", highlight, side .. "LEFT", -2, 0)
                line:SetPoint(side .. "RIGHT", highlight, side .. "RIGHT", 2, 0)
                line:SetHeight(2)
            else
                line:SetPoint("TOP" .. side, highlight, "TOP" .. side, 0, 0)
                line:SetPoint("BOTTOM" .. side, highlight, "BOTTOM" .. side, 0, 0)
                line:SetWidth(2)
            end
            Dock.Theme.Color(line, "SetColorTexture", "highlight", 0.95, 0.80, 0.48, 1)
        end
        frame.dragHighlight = highlight
    end
    if frame.dragHighlight then
        if shown then
            local highlight, bounds = frame.dragHighlight, frame.dockVisualBounds
            highlight:ClearAllPoints()
            if bounds then
                highlight:SetPoint("TOPLEFT", frame, "CENTER", bounds.left, bounds.top)
                highlight:SetPoint("BOTTOMRIGHT", frame, "CENTER", bounds.right, bounds.bottom)
            else
                highlight:SetAllPoints(frame)
            end
        end
        frame.dragHighlight:SetShown(shown)
    end
end

local function Pointer()
    local x, y = GetCursorPosition()
    local scale = Dock.Canvas:GetEffectiveScale()
    return x / scale, y / scale
end

local function DrawOutlines(drag, dx, dy)
    for _, item in ipairs(drag.items) do
        item.outline:ClearAllPoints()
        item.outline:SetPoint("CENTER", Dock.Canvas, "BOTTOMLEFT", item.x + dx, item.y + dy)
    end
end

local function StopLayoutDrag(save)
    local drag = layoutDrag
    if not drag then return end
    layoutDrag = nil
    drag.surface:SetScript("OnUpdate", nil)
    for _, item in ipairs(drag.items) do item.outline:Hide() end
    if not save or not preview or not Dock:CanEditFloatingOpacity() then return end
    local x, y = Pointer()
    local dx, dy = x - drag.x, y - drag.y
    if drag.whole then
        local _, groupX, groupY = Dock.Layout.SituationalTransform(settings, preview)
        Dock:SetSituationalGroup(preview, "position", groupX + dx, groupY + dy)
    else
        Dock:MoveSituationalBar(preview, dx, dy)
    end
end

function Frames:StartLayoutDrag(surface, whole)
    if not preview or not Dock:CanEditFloatingOpacity() then return end
    StopLayoutDrag(false)
    local holder = Dock.Bars:GetCombatContainer(preview)
    local subjects = {}
    if holder then subjects[#subjects + 1] = { holder } end
    if whole then
        for _, entry in ipairs(self.Entries) do
            if self:Follows(settings, entry, preview) and frames[entry.key] then subjects[#subjects + 1] = { frames[entry.key] } end
        end
        Dock.TimerVisibility:AddLayoutPreviewRegions(preview, subjects)
    end
    local items = {}
    for index, subject in ipairs(subjects) do
        local frame = subject[1]
        local x, y = frame:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            local ratio = frame:GetEffectiveScale() / Dock.Canvas:GetEffectiveScale()
            local outline = outlines[index]
            if not outline then
                outline = CreateFrame("Frame", nil, Dock.Canvas)
                outline:SetFrameStrata("HIGH") -- Layout settings stay above drag outlines.
                outlines[index] = outline
            end
            local w, h = frame:GetSize()
            local offsetX, offsetY = 0, 0
            local bounds = frame.dockVisualBounds
            if bounds then
                w, h = bounds.right - bounds.left, bounds.top - bounds.bottom
                offsetX, offsetY = (bounds.left + bounds.right) / 2, (bounds.top + bounds.bottom) / 2
            end
            outline:SetSize(w * ratio + 4, h * ratio + 4)
            self:SetDragHighlight(outline, true)
            outline:Show()
            items[#items + 1] = { outline = outline, x = (x + offsetX) * ratio, y = (y + offsetY) * ratio }
        end
    end
    if #items == 0 then return end
    local x, y = Pointer()
    local drag = { surface = surface, whole = whole, items = items, x = x, y = y }
    layoutDrag = drag
    DrawOutlines(drag, 0, 0)
    surface:SetScript("OnUpdate", function()
        local nowX, nowY = Pointer()
        DrawOutlines(drag, nowX - x, nowY - y)
    end)
end

function Frames:FinishLayoutDrag()
    StopLayoutDrag(true)
end

local function RefreshActionHandle()
    local holder = (preview == "offense" or preview == "healing") and Dock:CanEditFloatingOpacity() and Dock.Bars:GetCombatContainer(preview)
    if not holder then
        if actionHandle then actionHandle:Hide() end
        if not preview or InCombatLockdown() or (layoutDrag and not layoutDrag.whole) then StopLayoutDrag(false) end
        return
    end
    if not actionHandle then
        actionHandle = CreateFrame("Frame", nil, Dock.Canvas)
        actionHandle:SetFrameStrata("HIGH")
        actionHandle:EnableMouse(true)
        actionHandle:RegisterForDrag("LeftButton")
        actionHandle:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then Frames:SetDragHighlight(self, true) end
        end)
        actionHandle:SetScript("OnMouseUp", function(self) Frames:SetDragHighlight(self, false) end)
        actionHandle:SetScript("OnHide", function(self) Frames:SetDragHighlight(self, false) end)
        actionHandle:SetScript("OnDragStart", function(self)
            Frames:SetDragHighlight(self, false)
            Frames:StartLayoutDrag(self, false)
        end)
        actionHandle:SetScript("OnDragStop", function() Frames:FinishLayoutDrag() end)
        Dock.Options:BindLayoutClick(actionHandle, "bar")
    end
    if actionHandle.holder ~= holder then
        actionHandle:ClearAllPoints()
        actionHandle:SetAllPoints(holder)
        actionHandle.holder = holder
    end
    actionHandle:Show()
end

local function StopDrag(save)
    if not moving then return end
    local drag = moving
    moving = nil
    drag.frame:StopMovingOrSizing()
    Frames:SetDragHighlight(drag.frame, false)
    if save and IsPreviewed(drag.entry) then
        local x, y = drag.frame:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            local key = drag.entry.key
            local offsetX = Frames:Read(settings, key, Frames:Field(settings, key, "X")) + x - drag.x
            local offsetY = Frames:Read(settings, key, Frames:Field(settings, key, "Y")) + y - drag.y
            Dock:SetSituationalFrame(key, "Position", offsetX, offsetY)
        end
    end
    if settings then Place(drag.frame, drag.entry) end
end

local function OutlineKind(flags)
    local outline=""
    for flag in (flags or ""):gmatch("[^,%s]+") do
        -- Some native flag representations contain both tokens. Thickness
        -- wins regardless of their order in GetFont's response.
        if flag=="THICKOUTLINE" then return flag end
        if flag=="OUTLINE" then outline=flag end
    end
    return outline
end

local function SlugFlag(flags)
    for flag in (flags or ""):gmatch("[^,%s]+") do if flag:upper()=="SLUG" then return true end end
    return false
end

local function TextOutline(text,original,sizeDelta)
    local rawFace,size,flags=text:GetFont()
    if isSecret(rawFace) or isSecret(size) or isSecret(flags) or type(rawFace)~="string" or type(size)~="number" then return end
    local face=rawFace
    if Dock.Fonts.FrameFile then
        face=Dock.Fonts.FrameFile(rawFace)
        if not face then
            if Dock.Fonts.Shadow then Dock.Fonts.Shadow(text,"frames",false,flags) end
            return
        end
    end
    local current=OutlineKind(flags)
    local hasSlug=SlugFlag(flags)
    local treatment=Dock.Fonts.FrameTreatment and Dock.Fonts.FrameTreatment()
    local conventional=treatment=="none" or treatment=="OUTLINE" or treatment=="THICKOUTLINE"
    local slugReceipt=text.dockOutlineSlug
    if slugReceipt and (rawFace~=slugReceipt.face or size~=slugReceipt.size or flags~=slugReceipt.flags) then
        text.dockOutlineSlug,slugReceipt=nil,nil
    end
    local inheritedAlias
    if text.dockDefaultOutline==nil then
        -- The existing group font setting is authoritative for ordinary
        -- text even if a native response aliases its requested thick flag.
        local inherited=OutlineKind(Dock.Fonts.Flags and Dock.Fonts.Flags("frames",flags,false,face) or flags)
        -- Explicit Appearance treatments win even on the special upright,
        -- split-name and combined-health runs. The legacy Nameplate outline
        -- is only a fallback for Default/Keep, not another user preference.
        text.dockDefaultOutline=treatment and inherited or (original or inherited)
        if inherited=="THICKOUTLINE" and current~="THICKOUTLINE" then
            current="THICKOUTLINE"
            inheritedAlias=true
        end
    end
    local wanted=text.dockDefaultOutline
    local applied=text.dockAppliedThick
    if applied then
        if rawFace==applied.face and size==applied.size and flags==applied.flags then
            -- The native metadata can canonicalise an applied thick outline
            -- to the ordinary flag. A successful owned request disambiguates
            -- that state; a changed font face/size/flags invalidates it.
            current="THICKOUTLINE"
        else
            text.dockAppliedThick=nil
        end
    end
    -- In the inherited alias case establish a confirmed native request once
    -- rather than trusting the ambiguous metadata for later transitions.
    local base=size
    local prior=text.dockFontAdjustment
    if prior and prior.face==face and prior.applied==size then base=prior.base end
    local desired=sizeDelta and math.max(1,base+sizeDelta) or size
    -- The shared treatment owns thickness. Preserve compatible renderer
    -- metadata from Fonts.Style; Thick cannot be combined with Slug.
    local conventionalMismatch=conventional and hasSlug
    local canRepair=not InCombatLockdown()
    local removeSlug=hasSlug and (wanted=="THICKOUTLINE" or conventionalMismatch and canRepair)
    local restoreSlug=not conventional and wanted~="THICKOUTLINE" and slugReceipt~=nil and not hasSlug
    if conventional and (conventionalMismatch or current~=wanted) and not inheritedAlias
        and desired==size and Dock.Fonts.RepairOrdinaryFont then
        if canRepair then
            Dock.Fonts.RepairOrdinaryFont(text,face,size,Dock.Fonts.Flags("frames",flags,false,face),"frames")
        end
        return
    end
    if current==wanted and not inheritedAlias and desired==size and not removeSlug and not restoreSlug then return end
    local parts={}
    for flag in (flags or ""):gmatch("[^,%s]+") do
        if flag~="OUTLINE" and flag~="THICKOUTLINE" and not (removeSlug and flag:upper()=="SLUG") then
            parts[#parts+1]=flag
        end
    end
    if restoreSlug then
        parts[#parts+1]="SLUG"
        if Dock.Fonts.Shadow then Dock.Fonts.Shadow(text,"frames",false,table.concat(parts,",")) end
    end
    -- Clear both native outline flags before switching between two outline
    -- styles: a direct Thick → Outline transition can leave the thick bit
    -- active. Keep the same face/size and all unrelated flags on both calls.
    if current~="" and wanted~="" then
        local accepted,cleared=pcall(text.SetFont,text,face,size,table.concat(parts,","))
        if not accepted or cleared==false then
            if restoreSlug and Dock.Fonts.Shadow then Dock.Fonts.Shadow(text,"frames",false,flags or "") end
            if inheritedAlias then text.dockDefaultOutline=nil end
            return
        end
        text.dockAppliedThick=nil
    end
    if wanted~="" then parts[#parts+1]=wanted end
    local appliedFlags=table.concat(parts,",")
    local accepted,success=pcall(text.SetFont,text,face,desired,appliedFlags)
    if not accepted or success==false then
        -- A failed second write must not strand the font in its intermediate
        -- cleared style; restore only the public font metadata we just read.
        local rollback=flags or ""
        -- A confirmed native thick request can read back as OUTLINE. Restore
        -- that requested thickness, not merely its ambiguous readback alias.
        if current=="THICKOUTLINE" and OutlineKind(flags)~="THICKOUTLINE" then
            local prior={}
            for flag in (flags or ""):gmatch("[^,%s]+") do
                if flag~="OUTLINE" and flag~="THICKOUTLINE" then prior[#prior+1]=flag end
            end
            prior[#prior+1]="THICKOUTLINE"
            rollback=table.concat(prior,",")
        end
        local restored,receipt=pcall(text.SetFont,text,face,size,rollback)
        if restored and receipt==true and current=="THICKOUTLINE" then
            local file,height,actual=text:GetFont()
            if not isSecret(file) and not isSecret(height) and not isSecret(actual)
                and type(file)=="string" and type(height)=="number" and type(actual)=="string" then
                text.dockAppliedThick={face=file,size=height,flags=actual}
            end
        end
        if Dock.Fonts.Shadow then Dock.Fonts.Shadow(text,"frames",false) end
        return
    end
    if sizeDelta then
        text.dockFontAdjustment=desired~=base and {face=face,base=base,applied=desired} or nil
    end
    text.dockAppliedThick=nil
    local file,height,actual=text:GetFont()
    local readable=not isSecret(file) and not isSecret(height) and not isSecret(actual)
        and type(file)=="string" and type(height)=="number" and type(actual)=="string"
    if conventional and readable and canRepair and Dock.Fonts.RepairOrdinaryFont
        and (SlugFlag(actual) or OutlineKind(actual)~=wanted and wanted~="THICKOUTLINE") then
        Dock.Fonts.RepairOrdinaryFont(text,face,desired,Dock.Fonts.Flags("frames",actual,false,face),"frames")
        file,height,actual=text:GetFont()
        readable=not isSecret(file) and not isSecret(height) and not isSecret(actual)
            and type(file)=="string" and type(height)=="number" and type(actual)=="string"
    end
    if not conventional and wanted=="THICKOUTLINE" and (removeSlug or slugReceipt) and readable and not SlugFlag(actual) then
        text.dockOutlineSlug={face=file,size=height,flags=actual}
    elseif conventional or wanted~="THICKOUTLINE" then
        text.dockOutlineSlug=nil
    end
    -- SetFont may reset renderer-specific shadow state; restore the shared
    -- applied choice after every accepted flag/size transition, not just Slug.
    if Dock.Fonts.Shadow and (readable or not conventional) then
        Dock.Fonts.Shadow(text,"frames",false,readable and actual or appliedFlags)
    end
    -- Cache only a confirmed successful thick request, and only public
    -- returned metadata. Ordinary/None must not inherit this marker.
    if success==true and wanted=="THICKOUTLINE" and readable then
        text.dockAppliedThick={face=file,size=height,flags=actual}
    end
end

-- Explicit public text width plus one corresponding edge/centre anchor makes
-- justification effective even when FontStrings previously had intrinsic width.
-- The caller supplies only the existing geometry; no unit strings are measured.
local function AlignedText(text,parent,justify,width,center,y,top)
    width=math.max(1,width)
    local point,offset
    if justify=="LEFT" then point,offset=top and "TOPLEFT" or "LEFT", -width/2
    elseif justify=="RIGHT" then point,offset=top and "TOPRIGHT" or "RIGHT",width/2
    else point,offset=top and "TOP" or "CENTER",0 end
    text:ClearAllPoints()
    text:SetWidth(width)
    text:SetPoint(point,parent,top and "TOP" or "CENTER",center+offset,y)
    text:SetJustifyH(justify)
end

-- Conditional displays cannot parent protected buttons. Their independent
-- right-click receivers are available only outside combat.
local contextFrame, contextGUID, contextReceiver

local function PublicIdentity(unit)
    if type(UnitGUID) ~= "function" or type(UnitNameUnmodified) ~= "function" then return end
    local ok, guid, name, realm = pcall(function()
        local id = UnitGUID(unit)
        local n, r = UnitNameUnmodified(unit)
        return id, n, r
    end)
    if not ok or isSecret(guid) or isSecret(name) or isSecret(realm)
        or type(guid) ~= "string" or guid == "" or type(name) ~= "string" or name == "" then return end
    return guid
end

local function ContextEnvironmentReady()
    if restrictionPending or InCombatLockdown() then return false end
    if not C_RestrictedActions or not C_RestrictedActions.GetAddOnRestrictionState or not Enum
        or not Enum.AddOnRestrictionType or not Enum.AddOnRestrictionState
        or not Menu or type(Menu.GetManager) ~= "function" then return false end
    local ok, allowed = pcall(function()
        for _, name in ipairs({"Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat"}) do
            local kind = Enum.AddOnRestrictionType[name]
            if kind == nil then return false end
            local state = C_RestrictedActions.GetAddOnRestrictionState(kind)
            if isSecret(state) or state ~= Enum.AddOnRestrictionState.Inactive then return false end
        end
        local modifier = type(IsModifierKeyDown) == "function" and IsModifierKeyDown()
        if isSecret(modifier) or modifier then return false end
        local targeting = type(SpellIsTargeting) == "function" and SpellIsTargeting()
        if isSecret(targeting) or targeting then return false end
        if type(GetCursorInfo) == "function" then
            local cursor = GetCursorInfo()
            if isSecret(cursor) or cursor ~= nil then return false end
        end
        return true
    end)
    return ok and allowed == true
end

local function GetOwnedContext(surface)
    if not surface or not Menu or not Menu.GetManager then return end
    -- Only inspect the owner. Blizzard builds and executes the menu.
    local ok, menu = pcall(function()
        local root = Menu.GetManager():GetOpenMenu()
        if not root or not root.GetOwnerRegion or not root.Close then return end
        local owner = root:GetOwnerRegion()
        if not isSecret(owner) and owner == surface then return root end
    end)
    if ok and not isSecret(menu) then return menu end
end

-- Unit-frame hover must follow the very same native default-anchor path as
-- world unit tooltips. ForeverDock's managed tooltip hook will then apply
-- the user's existing position, formatting and redundant-health-bar policy.
-- Never hide a tooltip belonging to an aura, world unit, or another menu.
local function HideOwnedUnitTooltip(owner)
    local tip=GameTooltip
    if not tip or not owner then return end
    pcall(function()
        if (tip.IsForbidden and tip:IsForbidden()) or (tip.HasAnyForbiddenAspects and tip:HasAnyForbiddenAspects()) then return end
        local current=tip:GetOwner()
        if not isSecret(current) and current==owner then tip:Hide() end
    end)
end

local function RelatedUnitRoot(button)
    return button.dockPortraitOwner or button
end

local function GetRelatedUnitContext(button)
    if GetOwnedContext(button) then return true end
    local root=RelatedUnitRoot(button)
    if root~=button and GetOwnedContext(root) then return true end
    local portrait=root.portraitReceiver
    return portrait~=nil and portrait~=button and GetOwnedContext(portrait)~=nil
end

local function HideRelatedUnitTooltips(button)
    HideOwnedUnitTooltip(button)
    local root=RelatedUnitRoot(button)
    if root~=button then HideOwnedUnitTooltip(root) end
    local portrait=root.portraitReceiver
    if portrait and portrait~=button then HideOwnedUnitTooltip(portrait) end
end

local function ShowUnitFrameTooltip(button)
    local tip=GameTooltip
    if not tip or type(tip.SetUnit)~="function" or type(GameTooltip_SetDefaultAnchor)~="function" then return end
    -- A context menu can stay open while the cursor returns to its owner.
    -- Do not recreate an overlapping tooltip during that interaction.
    if GetRelatedUnitContext(button) then HideOwnedUnitTooltip(button);return end
    local ok,shown=pcall(function()
        if (tip.IsForbidden and tip:IsForbidden()) or (tip.HasAnyForbiddenAspects and tip:HasAnyForbiddenAspects()) then return false end
        GameTooltip_SetDefaultAnchor(tip,button)
        local displayed=tip:SetUnit(button.unit)
        if isSecret(displayed) or not displayed then return false end
        tip:Show()
        return true
    end)
    if not ok or not shown then HideOwnedUnitTooltip(button) end
end

local function CloseContext(frame)
    if contextFrame and (not frame or contextFrame == frame) then
        local menu = GetOwnedContext(contextReceiver or contextFrame.contextSurface)
        contextFrame, contextGUID, contextReceiver = nil, nil, nil
        if menu then pcall(menu.Close, menu) end
    end
end

local function SuspendReceiver(frame,surface)
    if not surface then return end
    surface.dockGUID=nil
    if not InCombatLockdown() then pcall(surface.Hide,surface) end
    if contextFrame==frame and contextReceiver==surface then CloseContext(frame) end
end

local function SuspendContext(frame)
    SuspendReceiver(frame,frame.contextSurface)
    SuspendReceiver(frame,frame.portraitContextSurface)
    CloseContext(frame)
end

local function SuspendAllContexts()
    for _, frame in pairs(frames) do SuspendContext(frame) end
end

-- Never open a unit popup from addon Lua. Even a native-looking menu
-- created that way can block protected actions in the marker submenu.
local function SetUnitMenu(button, owner)
    button:SetAttribute("*type2", "togglemenu")
    button:HookScript("PostClick", function(self, mouseButton)
        if mouseButton ~= "RightButton" or not GetOwnedContext(self) then return end
        HideRelatedUnitTooltips(self)
        if owner then
            contextFrame, contextGUID, contextReceiver = owner, self.dockGUID, self
            HideOwnedUnitTooltip(owner)
        end
    end)
end

local function CreateContextSurface(frame, entry)
    local surface = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    surface:Hide()
    surface:SetAttribute("unit", entry.unit)
    SetUnitMenu(surface, frame)
    surface:SetFrameStrata("MEDIUM")
    surface:RegisterForClicks("RightButtonUp")
    surface:SetMouseMotionEnabled(false)
    surface:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
    surface:SetMouseClickEnabled(true)
    -- Only the secure driver can retire a protected receiver in combat.
    -- The normal refresh rechecks eligibility before showing it again.
    surface:SetAttribute("_onstate-combat", [[if newstate == "hide" then self:Hide() end]])
    RegisterStateDriver(surface, "combat", "[combat] hide; idle")
    return surface
end

local function HitNumber(v)
    return not isSecret(v) and type(v)=="number" and v==v and math.abs(v)<math.huge
end

local function ReadHitRect(region,reference)
    if not region or not reference then return end
    local ok,x,y,w,h,scale,root=pcall(function()
        local l,b,width,height=region:GetRect()
        return l,b,width,height,region:GetEffectiveScale(),reference:GetEffectiveScale()
    end)
    if not ok or not HitNumber(x) or not HitNumber(y) or not HitNumber(w) or not HitNumber(h)
        or not HitNumber(scale) or not HitNumber(root) or w<=0 or h<=0 or scale<=0 or root<=0 then return end
    local factor=scale/root
    x,y,w,h=x*factor,y*factor,w*factor,h*factor
    if not HitNumber(x) or not HitNumber(y) or not HitNumber(w) or not HitNumber(h) or w<=0 or h<=0 then return end
    return x,y,w,h
end

local function SameHitRect(region,reference,x,y,w,h)
    local rx,ry,rw,rh=ReadHitRect(region,reference)
    local epsilon=.75
    return rx~=nil and math.abs(rx-x)<=epsilon and math.abs(ry-y)<=epsilon
        and math.abs(rw-w)<=epsilon and math.abs(rh-h)<=epsilon
end

local function PortraitShown(frame)
    local portrait=frame.portrait
    if not portrait then return false end
    local ok,shown=pcall(portrait.IsShown,portrait)
    return ok and not isSecret(shown) and shown==true
end

local function UpdateReceiver(frame,entry,guid,region,field,unsupportedField,level)
    local x,y,w,h=ReadHitRect(region,UIParent)
    if not x then SuspendReceiver(frame,frame[field]);return end
    if not frame[field] and not frame[unsupportedField] then
        local ok,surface=pcall(CreateContextSurface,frame,entry)
        if ok then frame[field]=surface else frame[unsupportedField]=true end
    end
    local surface=frame[field]
    if not surface then return end
    -- Copy only public screen coordinates. The independent OOC secure
    -- receivers must NEVER be anchored to a conditional display itself.
    local ok,ready=pcall(function()
        if surface.dockX~=x or surface.dockY~=y or surface.dockW~=w or surface.dockH~=h then
            surface:ClearAllPoints()
            surface:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",x,y)
            surface:SetSize(w,h)
            surface.dockX,surface.dockY,surface.dockW,surface.dockH=x,y,w,h
        end
        if surface:GetFrameLevel()~=level then surface:SetFrameLevel(level) end
        surface.dockGUID=guid
        surface:Show()
        -- The new portrait-only surface must be physically aligned as
        -- intended. Never leave a guessed/offscreen receiver shown.
        if field=="portraitContextSurface" then return SameHitRect(surface,UIParent,x,y,w,h) end
        return true
    end)
    if not ok or not ready then SuspendReceiver(frame,surface) end
end

local function UpdateContext(frame, entry, eligible, environment)
    if not eligible or not environment then return end -- already suspended by Refresh
    local guid=PublicIdentity(entry.unit)
    if not guid then SuspendContext(frame);return end
    if contextFrame==frame and contextGUID~=guid then CloseContext(frame) end
    UpdateReceiver(frame,entry,guid,frame.health:GetParent(),"contextSurface","contextUnsupported",frame.health:GetFrameLevel()+3)
    -- A separate portrait rectangle avoids an oversized union spanning the
    -- empty title/resource/side lanes on tall or mirrored unit frames.
    if PortraitShown(frame) then
        UpdateReceiver(frame,entry,guid,frame.portrait,"portraitContextSurface","portraitContextUnsupported",frame.portrait:GetFrameLevel()+3)
    else
        SuspendReceiver(frame,frame.portraitContextSurface)
    end
end

function Frames:CreatePortrait(frame)
    local portrait = CreateFrame("Frame", nil, frame)
    frame.portrait = portrait
    portrait:SetSize(32, 32)
    frame.rim = portrait:CreateTexture(nil, "BACKGROUND", nil, -2)
    frame.rim:SetAllPoints()
    -- This circular rim is modern-only; the classic portrait ring is unchanged.
    frame.rim:SetColorTexture(.20, .20, .20, 1)
    local backing = portrait:CreateTexture(nil, "BACKGROUND", nil, -1)
    backing:SetColorTexture(.035, .03, .04, 1)
    local outer = portrait:CreateMaskTexture()
    outer:SetAtlas("CircleMask")
    outer:SetAllPoints()
    frame.rim:AddMaskTexture(outer)
    frame.face = portrait:CreateTexture(nil, "ARTWORK")
    frame.face:SetPoint("CENTER")
    frame.face:SetSize(28, 28)
    local mask = portrait:CreateMaskTexture()
    mask:SetAtlas("CircleMask")
    mask:SetAllPoints(frame.face)
    backing:SetAllPoints(frame.face)
    backing:AddMaskTexture(mask)
    frame.face:AddMaskTexture(mask)
    Dock.FrameExtras:PortraitEdge(portrait)
    local ring = portrait:CreateTexture(nil, "OVERLAY")
    frame.ring = ring
    ring:SetAllPoints()
    Dock.Theme.SetTexture(ring, Dock.Theme.PortraitRing)
end

-- Native unit interaction belongs to the visible frame itself. Its secure
-- visibility is selected before combat, never inferred from a secret alpha.
local function SecureSupported()
    return type(SecureUnitButton_OnLoad)=="function" and type(RegisterStateDriver)=="function"
        and type(UnregisterStateDriver)=="function" and type(SecureCmdOptionParse)=="function"
        and not InCombatLockdown()
end

function Frames:NewSecureUnit(parent, unit, suffix, portraitOwner)
    if not SecureSupported() then return end
    local frame
    local name=(addonName or "ForeverDock").."SecureUnit"..suffix
    if secureFailures[name] then return end
    local ok = pcall(function()
        frame=CreateFrame("Button",name,parent,"SecureUnitButtonTemplate")
        frame:Hide()
        frame.unit=unit
        frame.dockPortraitOwner=portraitOwner
        SecureUnitButton_OnLoad(frame,unit)
        if unit ~= "targettarget" then SetUnitMenu(frame) end
        frame:EnableMouse(true)
        frame:SetIgnoreParentAlpha(not portraitOwner and unit~="targettarget")
        frame:SetScript("OnEnter",ShowUnitFrameTooltip)
        frame:SetScript("OnLeave",HideOwnedUnitTooltip)
        frame:HookScript("OnHide",HideOwnedUnitTooltip)
    end)
    if not ok then
        secureFailures[name]=true
        if frame then pcall(frame.Hide,frame) end
        return
    end
    frame.dockSecureUnit=true
    return frame
end

function Frames:SecureVisibility(frame,rule)
    if not frame or not frame.dockSecureUnit or InCombatLockdown() or not SecureSupported() then return false end
    if rule and frame.dockSecureRule==rule and not frame.dockSecureUncertain then return true end
    local ok=pcall(function()
        if frame.dockSecureRule or frame.dockSecureUncertain then UnregisterStateDriver(frame,"visibility") end
        frame.dockSecureRule,frame.dockSecureUncertain=nil,nil
        if not rule then frame:Hide(); return end
        frame.dockSecureUncertain=true
        RegisterStateDriver(frame,"visibility",rule)
        frame.dockSecureRule,frame.dockSecureUncertain=rule,nil
        frame:SetShown(SecureCmdOptionParse(rule)=="show")
    end)
    if not ok then
        local cleared=pcall(UnregisterStateDriver,frame,"visibility")
        if cleared then frame.dockSecureRule,frame.dockSecureUncertain=nil,nil
        else frame.dockSecureUncertain=true end
        pcall(frame.Hide,frame)
    end
    if not rule then
        local accepted,shown=pcall(frame.IsShown,frame)
        return accepted and not isSecret(shown) and shown==false and not frame.dockSecureRule and not frame.dockSecureUncertain
    end
    return ok
end

local function HidePortraitReceiver(frame)
    local hit=frame.portraitReceiver
    if not hit then return true end
    local ok,hidden=pcall(function()
        hit:Hide()
        local shown=hit:IsShown()
        return not isSecret(shown) and shown==false
    end)
    return ok and hidden==true
end

local function FitPortraitReceiver(frame)
    if not frame.dockSecureUnit or InCombatLockdown() then return false end
    frame.portraitHitReady=false
    -- A hidden portrait has no input surface. Geometry denial keeps the
    -- proven health receiver rather than creating a guessed clickable gap.
    if not PortraitShown(frame) then return HidePortraitReceiver(frame) end
    local x,y,w,h=ReadHitRect(frame.portrait,frame)
    if not x then return HidePortraitReceiver(frame) end
    local hit=frame.portraitReceiver
    if not hit then
        local name=frame:GetName()
        if type(name)~="string" then return true end
        hit=Frames:NewSecureUnit(frame.portrait,frame.unit,"Portrait"..name,frame)
        if not hit then return true end
        frame.portraitReceiver=hit
    end
    local ok,ready=pcall(function()
        -- Only an already-secure visual root gets a protected child.
        -- Portrait geometry is an OOC appearance setting; the child follows
        -- its real artwork wherever its parent moves, including in combat.
        hit:SetAllPoints(frame.portrait)
        hit:SetHitRectInsets(0,0,0,0)
        hit:SetFrameStrata("MEDIUM")
        hit:SetFrameLevel(frame.portrait:GetFrameLevel()+2)
        hit:Show()
        return SameHitRect(hit,frame,x,y,w,h)
    end)
    if not ok or not ready then return HidePortraitReceiver(frame) end
    frame.portraitHitReady=true
    return true
end

-- Public geometry only. The secure root retains its exact health rectangle;
-- a second, native secure receiver covers just the visible portrait artwork.
function Frames:FitSecureHit(frame,shell)
    if not frame.dockSecureUnit or InCombatLockdown() then return false end
    local ok, result=pcall(function()
        local scale=frame:GetEffectiveScale()
        local childScale=shell:GetEffectiveScale()
        local left,bottom,width,height=frame:GetRect()
        local x,y,w,h=shell:GetRect()
        for _,v in ipairs({scale,childScale,left,bottom,width,height,x,y,w,h}) do
            if isSecret(v) or type(v)~="number" or v~=v then return false end
        end
        if not scale or not childScale or not left or not bottom or not width or not height or not x or not y or not w or not h
            or scale<=0 or childScale<=0 or width<=0 or height<=0 or w<=0 or h<=0 then return false end
        local factor=childScale/scale
        local l=x*factor-left
        local b=y*factor-bottom
        local r=width-l-w*factor
        local t=height-b-h*factor
        local epsilon=.75
        if l< -epsilon or r< -epsilon or t< -epsilon or b< -epsilon
            or l+r>=width or t+b>=height then return false end
        frame:SetHitRectInsets(math.max(0,l),math.max(0,r),math.max(0,t),math.max(0,b))
        return FitPortraitReceiver(frame)
    end)
    return ok and result==true
end

local function CreateVisuals(frame,entry)
    frame.health = Meter(frame)
    local reactionColors = FACTION_BAR_COLORS
    local color = reactionColors and reactionColors[entry.hostile and 2 or 5]
    if color then
        frame.health:SetStatusBarColor(color.r, color.g, color.b)
    elseif entry.hostile then
        frame.health:SetStatusBarColor(0.76, 0.19, 0.19)
    else
        frame.health:SetStatusBarColor(0.21, 0.58, 0.18)
    end
    frame.power = Meter(frame)
    Frames:CreatePortrait(frame)
    frame.nameBar = Meter(frame)
    frame.nameBar:SetValue(1)
    local function Text(parent, defaultShadow)
        local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if defaultShadow then
            text:SetShadowOffset(1,-1)
            text:SetShadowColor(0,0,0,1)
        end
        Dock.Fonts.Style(text,"frames")
        text:SetWordWrap(false)
        return text
    end
    frame.independent = Text(frame)
    frame.independent:SetPoint("LEFT", frame, "RIGHT", 6, 0)
    frame.independent:SetText("Independent")
    frame.independent:SetTextColor(1, .82, .5)
    frame.independent:Hide()
    frame.label, frame.heading = Text(frame.health), Text(frame.nameBar)
    frame.hpText, frame.powerText = Text(frame.health), Text(frame.power)
    frame.hpMax, frame.powerMax = Text(frame.health), Text(frame.power)
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(frame.health:GetFrameLevel() + 4)
    frame.caption, frame.readout = Text(overlay,true), Text(overlay,true)
    -- These two runs share one existing name lane; no new caption row.
    frame.titleRun, frame.classDetail = Text(overlay), Text(overlay)
    for _,run in ipairs({frame.titleRun,frame.classDetail}) do
        run:SetJustifyH("LEFT")
        run:SetMaxLines(1)
        run:Hide()
    end
    frame.nameTag = CreateFrame("Frame", nil, frame)
    Dock.Theme.Backdrop(frame.nameTag, "plaque")
    frame.nameTag:Hide()
    frame.letters = {}
    frame.plateName = Text(overlay,true)
    frame.plateName:Hide()
    for _,text in ipairs({frame.plateName,frame.readout}) do
        TextOutline(text,"OUTLINE")
        text:SetTextColor(1,1,1)
        text:SetJustifyH("LEFT")
    end
    for _, text in ipairs({frame.caption, frame.readout}) do
        text:SetTextColor(1,1,1)
        text:Hide()
    end
    frame.auras = CreateFrame("Frame", nil, frame)
    frame.auras:SetSize(132, 44)
    frame.auras.icons = {}
end

local function Create(entry,secure)
    local frame
    if secure then
        frame=Frames:NewSecureUnit(Dock.Canvas,entry.unit,entry.key)
        if not frame then return end
    else
        frame=CreateFrame("Frame", nil, Dock.Canvas)
    end
    frame:SetSize(180, 32)
    frame:SetClampedToScreen(true)
    frame:SetFrameStrata("MEDIUM")
    if not secure then
    frame:SetMovable(true)
    frame:EnableMouse(false)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" and IsPreviewed(entry) and Dock:CanEditFloatingOpacity() then
            Frames:SetDragHighlight(self, true)
        end
    end)
    frame:SetScript("OnMouseUp", function(self) if not moving then Frames:SetDragHighlight(self, false) end end)
    frame:SetScript("OnHide", function(self) Frames:SetDragHighlight(self, false) StopPulse(self) SuspendContext(self) end)
    frame:SetScript("OnDragStart", function(self)
        if not IsPreviewed(entry) or not Dock:CanEditFloatingOpacity() then return end
        local x, y = self:GetCenter()
        if not isSecret(x) and not isSecret(y) and x and y then
            moving = { frame = self, entry = entry, x = x, y = y }
            Frames:SetDragHighlight(self, true)
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function() StopDrag(true) end)
    Dock.Options:BindLayoutClick(frame, "units", entry.key)
    else
        frame:HookScript("OnShow",function()
            -- A secure visibility transition can occur after the corresponding
            -- target event. Refresh its live artwork once after driver state
            -- has settled; never write its protected frame's geometry.
            if secureRefreshPending or not C_Timer or not C_Timer.After then return end
            secureRefreshPending=true
            C_Timer.After(0,function()
                secureRefreshPending=false
                if settings then Frames:Refresh("all") end
            end)
        end)
        frame:HookScript("OnHide",function(self)
            StopPulse(self)
            if self.healthFeedback and Dock.HealthFeedback then Dock.HealthFeedback:Clear(self) end
        end)
    end
    CreateVisuals(frame,entry)
    frame:Hide()
    return frame
end

local function Geometry(get)
    local name=get("Name")
    local title = name=="above" and (get("LargerName") and 20 or 17) or 0
    local resource = get("Resource") and (get("ResourceText") == "none" and 10 or 16) or 0
    local height = get("Height")
    if name=="nameplate" then
        local _,size=GameFontHighlightSmall:GetFont()
        if isSecret(size) or type(size)~="number" or size<=0 then size=12 end
        size=Dock.Fonts.Size(size,"frames")
        size=size+(get("LargerName") and 2 or 0)
        title=math.max(9,math.ceil(size*.6))
        height=math.max(24,height,math.ceil(size*1.5))
    end
    local body = height + resource
    local diameter = get("PortraitSize")
    if diameter == 0 then diameter = math.min(40, body) end
    if not get("Portrait") then diameter = 0 end
    local total = title + math.max(body, diameter)
    return total, title, resource, diameter, body, height
end

-- Vertical dimensions describe the health column. The full assembly and
-- its public bounds are computed together, independent of combat strings.
local function VerticalGeometry(get)
    local _, size = GameFontHighlightSmall:GetFont()
    if isSecret(size) or type(size)~="number" or size<=0 then size=12 end
    size=Dock.Fonts.Size(size,"frames")
    local line=math.ceil(size*1.2)+3
    local nameSize=size+(get("LargerName") and 2 or 0)
    local width,height=get("Width"),get("Height")
    local name,power=get("Name"),get("PowerLayout")
    local letters=name=="nameplate"
    -- Upright glyphs stay in the spine. Their optional class/level legend
    -- uses a horizontal caption clear of the portrait and health/power.
    local classCaption = letters and get("ShowClass")
    if letters then name=classCaption and "below" or "hidden" end
    local healthText,resourceText=get("HealthText"),get("ResourceText")
    local valueLines=healthText=="both" and 2 or healthText~="none" and 1 or 0
    local position=get("ValuePosition")
    local budget=math.ceil(size*(healthText=="percent" and 2.7 or healthText=="combined" and 10 or 6)+10)
    local externalHP=valueLines>0 and (position=="below" or (position=="auto" and (letters or width<budget)))
    local valueHeight=line*valueLines
    local title=name=="hidden" and 0 or (classCaption and line or math.ceil(nameSize*1.2)+3)+4
    local titleWidth=get("CaptionWidth")
    if titleWidth==0 then titleWidth=math.max(124,math.ceil(size*11),width) end
    if classCaption then
        titleWidth=math.max(titleWidth,math.ceil(size*14))
    elseif name~="hidden" and get("ShowClass") then
        if get("CaptionWidth")==0 then
            titleWidth=math.max(titleWidth,math.ceil(size*20))
        end
    end
    local railWidth=(power=="attached" or power=="separate") and get("PowerWidth") or 0
    local railGap=power=="separate" and 5 or 0
    local sign=get("ResourceLeft") and -1 or 1
    local railX=sign*(width/2+railGap+railWidth/2)
    local bottom=power=="bottom" and get("PowerWidth") or 0
    local assembly=width+railWidth+railGap
    local center=sign*(assembly-width)/2
    local diameter=get("PortraitSize")
    if diameter==0 then diameter=math.min(54,math.max(32,assembly)) end
    local mount=get("Mount")
    if mount=="hidden" then diameter=0 end
    local overlap=name=="plate" and mount=="top" and 2 or math.min(7,math.floor(diameter/5))
    local letterStep=math.ceil(nameSize*1.12)+1
    local letterStart=3+(mount=="top" and overlap or 0)
    local bottomClearance=3+(mount=="bottom" and overlap or 0)
    if letters then
        -- Allow at least one whole upright glyph even with two health rows
        -- inside a very short column. The saved Height stays unchanged.
        height=math.max(height,letterStart+letterStep+bottomClearance+(not externalHP and valueHeight or 0))
    end
    local above=mount=="top" and diameter-overlap or 0
    local below=mount=="bottom" and diameter-overlap or 0
    local meterTop=above+(name=="below" and 0 or title)
    local bodyEnd=meterTop+height+bottom
    local titleY=name=="below" and bodyEnd+below or above
    local portraitY=mount=="bottom" and bodyEnd+below-diameter/2 or diameter/2
    local footerTop=bodyEnd+below+(name=="below" and title or 0)
    local footerLines=power~="hidden" and resourceText~="none" and (resourceText=="both" and 2 or 1) or 0
    local healthFooter=externalHP and valueHeight+4 or 0
    local powerFooter=footerLines>0 and footerLines*line+4 or 0
    local footer=healthFooter+powerFooter
    local total=footerTop+footer
    local separateCaptions=externalHP and footerLines>0
    local labelWidth=math.max(assembly,math.ceil(size*((separateCaptions or healthText=="combined") and 12 or 8)+16))
    local valueTop=externalHP and footerTop+2 or meterTop+(height-valueHeight)/2
    if letters and not externalHP then valueTop=meterTop+height-valueHeight-bottomClearance end
    local outside=math.max(diameter,title>0 and titleWidth or 0,footer>0 and labelWidth or 0)/2
    local contentLeft,contentRight=center-assembly/2,center+assembly/2
    local left,right=math.min(contentLeft,center-outside),math.max(contentRight,center+outside)
    local layout=AuraLayout(get,height)
    local relative=layout.relative
    local auraWidth,auraHeight=layout.depth*relative,layout.span*relative
    local auraTop=meterTop+(layout.reverse and height-auraHeight or 0)
    local auraLeft = get("AuraAbove") -- mapped to VerticalAuraLeft by Field
    -- Portrait lips may project into the first or last icon.
    if above>0 or (below>0 and auraTop+auraHeight>meterTop+height-overlap) then
        contentLeft=math.min(contentLeft,center-diameter/2)
        contentRight=math.max(contentRight,center+diameter/2)
    end
    if auraTop+auraHeight>bodyEnd or auraTop<meterTop then contentLeft,contentRight=left,right end
    local auraX = auraLeft and contentLeft - 4 or contentRight + 4
    if auraWidth > 0 then
        if auraLeft then left = math.min(left, auraX - auraWidth)
        else right = math.max(right, auraX + auraWidth) end
    end
    local visualHeight = math.max(total, auraTop+auraHeight)
    return {
        width=width, height=height, total=total, title=title, titleWidth=titleWidth,
        diameter=diameter, portraitY=portraitY, titleY=titleY, center=center, bottomBar=bottom,
        letterStep=letterStep, letterStart=letterStart, letterSpace=height-letterStart-bottomClearance-(not externalHP and valueHeight or 0),
        classCaption=classCaption, plate=name=="plate", assembly=assembly, overlap=overlap,
        meterTop=meterTop, resource=railWidth, railX=railX, footerTop=footerTop,
        footerLines=footerLines, footer=footer, labelWidth=labelWidth,
        powerTop=footerTop+healthFooter, powerFooter=powerFooter,
        healthFooter=healthFooter, externalHP=externalHP, separateCaptions=separateCaptions,

        valueLines=valueLines, valueTop=valueTop, valueHeight=valueHeight, valueWidth=externalHP and labelWidth or width,
        auraLeft=auraLeft, auraX=auraX, auraTop=auraTop, relative=relative,
        layout=layout, auraSlots=layout.slots, auraLine=layout.lineSize, auraWidth=auraWidth, auraHeight=auraHeight,
        left=left, right=right, top=total/2-math.min(0,auraTop), bottom=total/2-visualHeight,
    }
end

local function SettingsGetter(profile, key)
    return function(field) return Frames:Read(profile, key, Frames:Field(profile, key, field)) end
end

-- Stable, public visual envelope relative to the saved frame centre.
-- Horizontal bounds preserve their established behavior.
function Frames:VisualBounds(profile, entry)
    local get = SettingsGetter(profile, entry.key)
    if get("Orientation") == "vertical" then return VerticalGeometry(get) end
    local h = Geometry(get)
    local w = get("Width")
    return {left=-w/2, right=w/2, top=h/2, bottom=-h/2}
end

function Frames:AutoPortraitSize(profile, key)
    local function get(field)
        if field == "PortraitSize" then return 0 end
        return self:Read(profile, key, self:Field(profile, key, field))
    end
    if get("Orientation") == "vertical" then return VerticalGeometry(get).diameter end
    local _, _, _, diameter = Geometry(get)
    return diameter
end

function Frames:IncludeBounds(profile, role, height, include)
    local factor, _, dy = Dock.Layout.SituationalTransform(profile, role)
    for _, entry in ipairs(self.Entries) do
        local function get(field) return self:Read(profile, entry.key, self:Field(profile, entry.key, field)) end
        if self:Follows(profile, entry, role) and get("Anchor") == "layout" then
            local scale = get("Scale") * factor / 100
            local bounds = self:VisualBounds(profile, entry)
            local center = height / 2 + dy + (get("Y") - 110) * scale
            include(center + (bounds.top + bounds.bottom) / 2 * scale, (bounds.top - bounds.bottom) * scale)
        end
    end
end

-- Public display-format sizing, never measurements of an actual unit label.
-- Unit health/name and even their rendered string widths may be secret.
-- A separate, unanchored font probe receives only constant public glyphs,
-- so the normal native FontString truncation remains bounded and identical
-- in and out of combat. Retain the old allocation if the lane is already tight.
local healthTextProbe, healthTextBudgets = nil, {}
local function HealthTextBudget(mode, entry)
    if mode ~= "both" and mode ~= "current" and mode ~= "percent" and mode ~= "combined" then return end
    local digits = entry.unit == "player" and 5 or 7
    local key = mode .. digits
    if healthTextBudgets[key] then return healthTextBudgets[key] end
    if not healthTextProbe then
        healthTextProbe = Dock.Fonts.Text("frames", Dock.Canvas, nil, "OVERLAY", "GameFontHighlightSmall")
        healthTextProbe:Hide()
    end
    if not healthTextProbe.GetUnboundedStringWidthForText then return end
    local function Measure(publicText)
        local ok, value = pcall(healthTextProbe.GetUnboundedStringWidthForText, healthTextProbe, publicText)
        if ok and not isSecret(value) and type(value) == "number" and value > 0 and value < math.huge then return value end
    end
    local digit = 0
    for n = 0, 9 do
        local w = Measure(tostring(n))
        if not w then return end
        digit = math.max(digit, w)
    end
    local w
    if mode == "percent" then
        local suffix = Measure("%")
        if suffix then w = 3 * digit + suffix end
    elseif mode == "both" then
        local separator = Measure(" / ")
        if separator then w = 2 * digits * digit + separator end
    elseif mode == "current" then
        w = digits * digit
    elseif mode == "combined" then
        -- Up to 1000.0K (100.0%), or an unabridged native current-value
        -- fallback. All metric inputs are fixed public punctuation/glyphs.
        local m,k=Measure("..M (%)"),Measure("..K (%)")
        if m and k then w=math.max(digits*digit,9*digit+math.max(m,k)) end
    end
    if w then
        -- Allow a little clearance for rounding, outline and shadow.
        w = math.ceil(w) + 3
        healthTextBudgets[key] = w
        return w
    end
end

-- Slice the themed 512x32 channel around its bevels. The caps keep
-- their proportions as the health column grows or the rail narrows.
local function ColumnRim(meter, width, height, modern)
    local shell=meter:GetParent()
    if modern or width==0 then
        if shell.rimPieces then shell.rimPieces:Hide() end
        return
    end
    shell.edge:Hide()
    local rim=shell.rimPieces
    if not rim then
        rim=CreateFrame("Frame",nil,shell)
        shell.rimPieces=rim
        rim:SetAllPoints()
        rim:SetFrameLevel(shell:GetFrameLevel())
        rim.pieces={}
        local u,v={0,12/512,500/512,1},{0,12/32,20/32,1}
        for y=1,3 do
            for x=1,3 do
                if x~=2 or y~=2 then
                    local tex=rim:CreateTexture(nil,"BACKGROUND")
                    Dock.Theme.SetTexture(tex,Dock.Theme.MeterChannel,u[x],u[x+1],v[y],v[y+1])
                    rim.pieces[#rim.pieces+1]={tex,x,y}
                end
            end
        end
    end
    rim:Show()
    local cap=math.min(7,math.floor((width-1)/2),math.floor((height-1)/2))
    local xs,ys={0,cap,width-cap,width},{0,cap,height-cap,height}
    for _,part in ipairs(rim.pieces) do
        local tex,x,y=unpack(part)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT",rim,"TOPLEFT",xs[x],-ys[y])
        tex:SetSize(xs[x+1]-xs[x],ys[y+1]-ys[y])
    end
end

local function OrientVertical(frame, get, modern)
    local g = VerticalGeometry(get)
    frame.dockVertical, frame.dockVisualBounds = true, g
    frame:SetSize(g.width, g.total)
    frame.portrait:SetFrameLevel(math.max(frame.health:GetFrameLevel(), frame.power:GetFrameLevel(),
        frame.nameBar:GetFrameLevel()) + 2)
    frame.rim:SetShown(modern)
    frame.ring:SetShown(not modern)
    frame.portrait:ClearAllPoints()
    frame.portrait:SetPoint("CENTER", frame, "TOP", g.center, -g.portraitY)
    frame.portrait:SetShown(g.diameter > 0)
    if g.diameter > 0 then
        frame.portrait:SetSize(g.diameter, g.diameter)
        frame.face:SetSize(g.diameter*.87,g.diameter*.87)
    end
    local function Column(meter, x, width, y, height)
        local shell = meter:GetParent()
        shell:ClearAllPoints()
        shell:SetPoint("TOPLEFT", frame, "TOPLEFT", (g.width - width) / 2 + x, -y)
        shell:SetSize(math.max(1, width), math.max(1, height))
        shell:SetShown(width > 0 and height > 0)
    end
    Column(frame.health, 0, g.width, g.meterTop, g.height)
    ColumnRim(frame.health,g.width,g.height,modern)
    if g.bottomBar>0 then
        -- The bottom bar uses the native horizontal channel and mask.
        Column(frame.power,0,g.width,g.meterTop+g.height,g.bottomBar)
        if frame.power:GetParent().rimPieces then frame.power:GetParent().rimPieces:Hide() end
    else
        Column(frame.power,g.railX,g.resource,g.meterTop,g.height)
        ColumnRim(frame.power,g.resource,g.height,modern)
    end
    frame.nameBar:GetParent():Hide()
    if g.plate then
        local tag=frame.nameTag
        tag:ClearAllPoints()
        tag:SetPoint("TOP",frame,"TOP",g.center,-g.titleY)
        tag:SetSize(g.titleWidth,g.title)
        tag:Show()
        g.autoTag=get("CaptionWidth")==0
    end
    local align=get("Align")
    if align=="auto" then align="CENTER" end
    local nameAlign,hpAlign=get("NameAlign"),get("HealthAlign")
    if nameAlign=="auto" then nameAlign=align end
    if hpAlign=="auto" then hpAlign=align end
    local function Caption(text, width, y, height, rows, wrap, justify)
        local pad = math.min(3, width / 4)
        local x = ((text==frame.hpText or text==frame.hpMax or text==frame.readout) and not g.externalHP) and 0 or g.center
        if frame.isPlate and (text==frame.hpText or text==frame.hpMax or text==frame.readout) then
            text:SetHeight(math.max(1,height))
            AlignedText(text,frame,justify,width-2*pad,x,-y,true)
        else
            text:ClearAllPoints()
            text:SetPoint("TOPLEFT", frame, "TOPLEFT", (g.width - width) / 2 + pad + x, -y)
            text:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", (width - g.width) / 2 - pad + x, -y - math.max(1, height))
            text:SetJustifyH(justify)
        end
        text:SetJustifyV("MIDDLE")
        text:SetWordWrap(wrap)
        text:SetNonSpaceWrap(false)
        text:SetMaxLines(math.max(1, rows))
        text:SetShown(rows > 0)
    end
    frame.label:Hide()
    frame.heading:Hide()
    frame.titleAlign=nameAlign
    frame.titleWidth=math.max(1,g.titleWidth-(g.plate and 14 or 6))
    local captionTop=g.titleY+(not g.classCaption and get("Mount")=="top" and get("Name")~="below" and g.overlap or 0)
    if g.plate then
        frame.caption:ClearAllPoints()
        frame.caption:SetPoint("LEFT",frame.nameTag,"LEFT",7,0)
        frame.caption:SetPoint("RIGHT",frame.nameTag,"RIGHT",-7,0)
        frame.caption:SetJustifyH(nameAlign)
        frame.caption:Show()
    else
        Caption(frame.caption,g.titleWidth,captionTop,g.title-(captionTop-g.titleY),g.title>0 and 1 or 0,false,nameAlign)
    end
    -- Single-line FontStrings can discard everything after a newline.
    local function Pair(first, second, width, y, height, rows, justify)
        local h=height/math.max(1,rows)
        Caption(first,width,y,h,rows>0 and 1 or 0,false,justify)
        Caption(second,width,y+h,h,rows==2 and 1 or 0,false,justify)
    end
    Pair(get("HealthText")=="combined" and frame.readout or frame.hpText,frame.hpMax,g.valueWidth,g.valueTop,g.valueHeight,g.valueLines,hpAlign)
    Pair(frame.powerText,frame.powerMax,g.labelWidth,g.powerTop+2,g.powerFooter-4,g.footerLines,align)
    if frame.isPlate then
        local shell=frame.health:GetParent()
        local slots=math.max(1,math.floor(g.letterSpace/g.letterStep))
        g.slots=slots
        local face,size=frame.plateName:GetFont()
        for i=1,slots do
            local letter=frame.letters[i]
            if not letter then
                letter=Dock.Fonts.Text("frames",frame.plateName:GetParent(),nil,"OVERLAY","GameFontHighlightSmall")
                frame.letters[i]=letter
            end
            -- Preserve the existing glyph font synchronisation, but never
            -- overwrite its non-outline flags or reset identical font metadata.
            local oldFace,oldSize,flags=letter:GetFont()
            if not isSecret(face) and not isSecret(size) and not isSecret(oldFace)
                and not isSecret(oldSize) and not isSecret(flags) and type(face)=="string" and type(size)=="number"
                and (face~=oldFace or size~=oldSize) then
                local concrete=face
                if Dock.Fonts.FrameFile then concrete=Dock.Fonts.FrameFile(face) end
                if concrete then
                    if Dock.Fonts.ApplyFont then Dock.Fonts.ApplyFont(letter,concrete,size,flags or "","frames")
                    else pcall(letter.SetFont,letter,concrete,size,flags or "") end
                end
            end
            TextOutline(letter,"OUTLINE")
            AlignedText(letter,shell,nameAlign,g.width-4,0,-g.letterStart-(i-1)*g.letterStep,true)
            letter:SetWordWrap(false)
            letter:SetMaxLines(1)
            letter:Hide()
        end
        -- Opaque names cannot be split, compared or measured in Lua.
        -- A native single-line fallback occupies only the health column
        -- rather than extending into portrait, power or aura positions.
        AlignedText(frame.plateName,shell,nameAlign,g.width-4,0,-g.letterStart,true)
        frame.plateName:SetMaxLines(1)
    end
    frame.independent:ClearAllPoints()
    frame.independent:SetPoint("BOTTOM", frame, "TOP", 0, 5)

    local strip = frame.auras
    strip.vertical, strip.left, strip.lineSlots, strip.lineSize = true, g.auraLeft, g.auraSlots, g.auraLine
    strip.layout=g.layout
    strip:SetScale(g.relative)
    strip:SetSize(math.max(1, g.auraWidth / g.relative), math.max(1, g.layout.span))
    strip:ClearAllPoints()
    strip:SetPoint(g.auraLeft and "TOPRIGHT" or "TOPLEFT", frame, "TOP",
        g.auraX / g.relative, -g.auraTop / g.relative)
end

local function RestoreHorizontalText(frame)
    -- Don't leave vertical caption dimensions or aura geometry behind.
    if not frame.dockVertical then return end
    frame.dockVertical, frame.dockVisualBounds = nil, nil
    for _,meter in ipairs({frame.health,frame.power}) do
        local rim=meter:GetParent().rimPieces
        if rim then rim:Hide() end
    end
    for _,text in ipairs({frame.heading,frame.label,frame.hpText,frame.powerText,frame.plateName,frame.readout}) do
        text:ClearAllPoints()
        text:SetSize(0,0)
        text:SetWordWrap(false)
        text:SetMaxLines(0)
    end
    frame.independent:ClearAllPoints()
    frame.independent:SetPoint("LEFT", frame, "RIGHT", 6, 0)
    frame.auras.vertical,frame.auras.left,frame.auras.lineSlots,frame.auras.lineSize=nil,nil,nil,nil
    frame.auras:SetSize(132,44)
end

local function Orient(frame, entry, read)
    local get = read or function(field) return Frames:Read(settings, entry.key, Frames:Field(settings, entry.key, field)) end
    local vertical, modern = get("Orientation")=="vertical",get("Style")=="modern"
    local plate=get("Name")=="nameplate"
    frame.largeTitle=get("LargerName")
    local nameSize=frame.largeTitle and 2 or 0
    local metaSize=-1
    for _,text in ipairs({frame.independent,frame.hpText,frame.hpMax,frame.powerText,frame.powerMax}) do TextOutline(text) end
    for _,text in ipairs({frame.label,frame.heading,frame.caption}) do
        TextOutline(text,nil,(vertical and plate and get("ShowClass") and text==frame.caption) and metaSize or nameSize)
    end
    TextOutline(frame.plateName,"OUTLINE",nameSize)
    TextOutline(frame.readout,"OUTLINE")
    -- These reusable runs can switch between ordinary and nameplate defaults.
    local default=plate and "OUTLINE" or frame.label.dockDefaultOutline
    for _,run in ipairs({frame.titleRun,frame.classDetail}) do
        if run.dockTitleDefault~=default then
            run.dockTitleDefault,run.dockDefaultOutline=default,nil
        end
        TextOutline(run,default,run==frame.titleRun and nameSize or metaSize)
        local reference=plate and frame.plateName or vertical and frame.caption or frame.label
        if reference.GetShadowOffset and reference.GetShadowColor then
            local x,y=reference:GetShadowOffset()
            local r,g,b,a=reference:GetShadowColor()
            if not isSecret(x) and not isSecret(y) and type(x)=="number" and type(y)=="number" then run:SetShadowOffset(x,y) end
            if not isSecret(r) and not isSecret(g) and not isSecret(b) and not isSecret(a)
                and type(r)=="number" and type(g)=="number" and type(b)=="number" and type(a)=="number" then run:SetShadowColor(r,g,b,a) end
        end
        if Dock.Fonts.Shadow then Dock.Fonts.Shadow(run,"frames") end
        run:Hide()
    end
    frame.titleCache=nil
    for _,letter in ipairs(frame.letters) do
        TextOutline(letter,"OUTLINE")
        letter:Hide()
    end
    if frame.isPlate then
        -- Leaving explicit Nameplate lanes must restore the original ordinary
        -- text anchoring (including two-row and vertical-to-horizontal changes).
        frame.hpText:SetSize(0,0)
        frame.hpMax:SetSize(0,0)
    end
    for _,text in ipairs({frame.hpText,frame.hpMax,frame.powerMax,frame.caption,frame.plateName,frame.readout}) do text:Hide() end
    for _,text in ipairs({frame.plateName,frame.readout}) do
        text:ClearAllPoints()
        text:SetSize(0,0)
        text:SetWordWrap(false)
        text:SetMaxLines(0)
    end
    frame.nameTag:Hide()
    frame.isPlate=get("Name")=="nameplate"
    StyleMeter(frame.health, modern, vertical)
    StyleMeter(frame.power, modern, vertical and get("PowerLayout")~="bottom")
    StyleMeter(frame.nameBar, modern, false)
    if vertical then OrientVertical(frame,get,modern) return end
    RestoreHorizontalText(frame)
    local mirror, face = get("Mirror"), get("Portrait")
    local side = mirror and "RIGHT" or "LEFT"
    local align = get("Align")
    if align == "auto" then align = side end
    local name, width, height = get("Name"), get("Width"), get("Height")
    local total,title,resource,diameter,body,effectiveHeight=Geometry(get)
    height=effectiveHeight
    frame:SetSize(width,total)
    frame.portrait:SetFrameLevel(math.max(frame.health:GetFrameLevel(), frame.power:GetFrameLevel(),
        frame.nameBar:GetFrameLevel()) + 2)
    frame.ring:SetShown(not modern)
    frame.rim:SetShown(modern)
    frame.portrait:ClearAllPoints()
    local top = title + (total - title - body) / 2
    frame.portrait:SetPoint(side, frame, side, 0, -title / 2)
    frame.portrait:SetShown(face)
    if face then
        frame.portrait:SetSize(diameter, diameter)
        frame.face:SetSize(diameter*.87,diameter*.87)
    end
    local function Row(meter, inset, y, h, opposite)
        local shell = meter:GetParent()
        shell:ClearAllPoints()
        shell:SetPoint("TOPLEFT", frame, "TOPLEFT", mirror and (opposite or 0) or inset, -y)
        shell:SetPoint("TOPRIGHT", frame, "TOPRIGHT", mirror and -inset or -(opposite or 0), -y)
        shell:SetHeight(math.max(1, h))
        shell:SetShown(h > 0)
    end
    local hpInset, powerInset = math.floor(diameter * 0.41), math.floor(diameter * 0.41)
    Row(frame.nameBar, 0, 0, frame.isPlate and 0 or title)
    Row(frame.health, hpInset, top, height)
    Row(frame.power, powerInset, top + height, resource)
    frame.rankMeterWidth=width-hpInset
    local freePad=5
    if modern and get("Rank") then
        local _,overlap=Dock.FrameExtras.ModernRankSize(body,frame.rankMeterWidth)
        freePad=math.max(freePad,overlap+1)
    end
    local function Fit(text, parent, inset, alignment, left, right, y)
        local pad = math.max(5, diameter - inset)
        local edge=(parent==frame.health or parent==frame.power) and freePad or 5
        local leftPad,rightPad=(mirror and edge or pad)+(left or 0),(mirror and pad or edge)+(right or 0)
        local shellWidth=width-(text==frame.heading and 0 or inset)
        local meterInset=modern and 1 or shellWidth/128
        if (text==frame.label and (name=="inside" or name=="stacked")) or (text==frame.heading and name=="above") or text==frame.plateName then
            frame.titleAlign,frame.titleWidth=alignment,math.max(1,shellWidth-2*meterInset-leftPad-rightPad)
        end
        if frame.isPlate and (text==frame.plateName or text==frame.readout or text==frame.hpText) then
            AlignedText(text,parent,alignment,shellWidth-2*meterInset-leftPad-rightPad,
                (leftPad-rightPad)/2,y or 0,false)
        else
            text:ClearAllPoints()
            text:SetPoint("LEFT", parent, "LEFT", leftPad, y or 0)
            text:SetPoint("RIGHT", parent, "RIGHT", -rightPad, y or 0)
            text:SetJustifyH(alignment)
        end
    end
    local stacked, hasValues = name == "stacked", get("HealthText") ~= "none"
    local split = name == "inside" and hasValues
    local nameAlign, healthAlign = get("NameAlign"), get("HealthAlign")
    if nameAlign == "auto" then nameAlign = stacked and "CENTER" or align end
    if healthAlign == "auto" then
        healthAlign = stacked and "CENTER" or (split and (nameAlign == "RIGHT" and "LEFT" or "RIGHT") or align)
    end
    -- For the single-row modes, use disjoint slots even when both texts
    -- request the same alignment. Align each text within its own slot.
    local order = { LEFT = 1, CENTER = 2, RIGHT = 3 }
    local right = order[nameAlign] > order[healthAlign] or (nameAlign == healthAlign and nameAlign == "RIGHT")
    local share, rest, gap = 0, 0, 0
    if split then
        -- Use the actual public geometry of the meter, including its inset
        -- and portrait clearance. The two text lanes can never overlap.
        local shellWidth = width - hpInset
        local meterInset = modern and 1 or shellWidth / 128
        local lane = shellWidth - 2 * meterInset - math.max(5, diameter - hpInset) - freePad
        local oldSpan = width - diameter - 6
        local oldShare = math.floor(oldSpan * ((get("HealthText") == "both" or get("HealthText")=="combined") and 0.58 or 0.43))
        local oldValueLane = lane - (oldSpan - oldShare)
        if get("HealthText")=="combined" then
            -- Combined is longer than the established single-row formats.
            -- Keep both lanes nonzero; the native renderer truncates if tight.
            oldValueLane=math.max(oldValueLane,math.floor(lane*.68))
        end
        local budget = HealthTextBudget(get("HealthText"), entry)
        share = math.max(1, math.min(oldValueLane, budget or oldValueLane, lane - 1))
        -- Retain at least the previous name width if the public-format
        -- cap couldn't shorten the value lane. With space reclaimed,
        -- spend at most two UI units of it on clean text separation.
        gap = math.min(2, math.max(0, oldSpan - lane + oldValueLane - share))
        rest = lane - share
    end
    local rowOffset = stacked and hasValues and height * 0.75 / 4 or 0
    local reserved = share + gap
    Fit(frame.label, frame.health, hpInset, nameAlign, right and reserved or 0, right and 0 or reserved, rowOffset)
    local value=get("HealthText")=="combined" and frame.readout or frame.hpText
    Fit(value, frame.health, hpInset, healthAlign, right and 0 or rest, right and rest or 0, frame.isPlate and -height*.12 or -rowOffset)
    if frame.isPlate then
        Fit(frame.plateName,frame.health,hpInset,nameAlign,0,0,height/2)
        frame.plateName:Show()
    end
    Fit(frame.powerText, frame.power, powerInset, align)
    Fit(frame.heading, frame.nameBar, diameter, nameAlign)
    frame.label:SetShown(name == "inside" or stacked)
    frame.heading:SetShown(name=="above")
    value:SetShown(hasValues)
    frame.powerText:SetShown(get("ResourceText") ~= "none")
    local strip=frame.auras
    local layout=AuraLayout(get,width-8)
    strip.layout,strip.lineSlots,strip.lineSize=layout,layout.slots,layout.lineSize
    strip.mirrored,strip.above=mirror~=layout.reverse,get("AuraAbove")
    strip:SetSize(math.max(1,layout.span),math.max(1,layout.depth))
    -- Auras own the innermost lane. Moving a detail never moves this anchor.
    local relative = layout.relative
    local start = strip.mirrored and "RIGHT" or "LEFT"
    local offset = strip.above and 1 or -1
    strip.outerEdge = math.abs(offset) + layout.depth * relative
    strip:ClearAllPoints()
    strip:SetPoint((strip.above and "BOTTOM" or "TOP")..start, frame,
        (strip.above and "TOP" or "BOTTOM")..start, (strip.mirrored and -4 or 4)/relative,
        offset/relative)
end

local function CompactAmount(amount)
    if not isSecret(amount) and type(amount)=="number" then
        if amount>=1000000 then return ("%.1fM"):format(amount/1000000) end
        if amount>=1000 then return (("%.1fK"):format(amount/1000):gsub("%.0K","K")) end
        return tostring(amount)
    end
    local abbreviate=AbbreviateNumbers or AbbreviateLargeNumbers
    if abbreviate then
        local ok,result=pcall(abbreviate,amount)
        if ok then return result end
    end
    return amount
end

local function PlateHealth(text,unit,sample,current,caption)
    local ok=pcall(function()
        local percent=sample and 78 or UnitHealthPercent(unit,false,CurveConstants.ScaleTo100)
        if caption then text:SetFormattedText("%s %s (%.1f%%)",caption,CompactAmount(current),percent)
        else text:SetFormattedText("%s (%.1f%%)",CompactAmount(current),percent) end
    end)
    if not ok then text:SetText(current) end
end

local function Value(text, mode, current, maximum, unit, sample, power, powerType, vertical, caption, maxText)
    if not mode or mode == "none" then return end
    if vertical and mode=="both" then
        if not isSecret(current) and not isSecret(maximum) then
            text:SetText((caption and caption.." " or "")..CompactAmount(current).." /")
            maxText:SetText(CompactAmount(maximum))
        else
            if caption then text:SetFormattedText("%s %d /",caption,current)
            else text:SetFormattedText("%d /",current) end
            maxText:SetFormattedText("%d",maximum)
        end
    elseif vertical and mode=="current" and not isSecret(current) then
        local amount=CompactAmount(current)
        text:SetText(caption and caption.." "..amount or amount)
    elseif mode == "both" then
        text:SetFormattedText("%d / %d",current,maximum)
    elseif mode == "current" then
        if caption then text:SetFormattedText("%s %d", caption, current) else text:SetText(current) end
    elseif sample then
        local value = power and "64%" or "78%"
        if caption then text:SetFormattedText("%s %s", caption, value) else text:SetText(value) end
    else
        -- The percentage may be secret, or the query may be unavailable in
        -- this context. Pass the result only to the native text renderer; a
        -- failed query clears stale digits without preventing visibility or
        -- warning updates for the rest of the frame.
        local ok = pcall(function()
            local percent
            if power then percent = UnitPowerPercent(unit, powerType, false, CurveConstants.ScaleTo100)
            else percent = UnitHealthPercent(unit, false, CurveConstants.ScaleTo100) end
            if caption then text:SetFormattedText("%s %.0f%%", caption, percent)
            else text:SetFormattedText("%.0f%%", percent) end
        end)
        if not ok then text:SetText("") end
    end
end

-- Only a real player can supply a player class. Creature UnitClass results
-- are not a substitute. No secret value becomes a key, comparison, glyph
-- sequence or cached colour. The palette and localized spelling are WoW's.
local function ClassIdentity(entry, sample)
    local label, token
    if sample and entry.unit ~= "player" then
        token = entry.hostile and "WARRIOR" or "PRIEST"
        label = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token]
    else
        local ok, player = pcall(UnitIsPlayer, entry.unit)
        if not ok or isSecret(player) or not player then return end
        ok, label, token = pcall(UnitClass, entry.unit)
        if not ok then return end
    end
    if isSecret(token) or type(token) ~= "string" then return end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if isSecret(color) then return end
    if not color and C_ClassColor and C_ClassColor.GetClassColor then
        local ok, native = pcall(C_ClassColor.GetClassColor, token)
        if ok and not isSecret(native) then color = native end
    end
    if isSecret(color) or type(color) ~= "table" then return end
    local r,g,b = color.r,color.g,color.b
    local function channel(x)
        return not isSecret(x) and type(x)=="number" and x>=0 and x<=1
    end
    if not channel(r) or not channel(g) or not channel(b) then return end
    local hex = ("|cff%02x%02x%02x"):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5))
    if isSecret(label) or type(label)~="string" or label=="" then return hex end
    return hex,label
end

local function WriteName(text, name, hex, suffix, prefix)
    if isSecret(name) then
        -- The native formatter can accept a restricted name as data; Lua
        -- never formats, measures, or caches it. Fail back to WoW's raw
        -- name if this client refuses rich formatting in this context.
        if prefix then
            local ok=pcall(text.SetFormattedText,text,hex and "%s%s%s|r%s" or "%s%s%s%s",prefix,hex or "",name,suffix or "")
            if ok then return nil,true end
        end
        if hex or suffix then
            local ok=pcall(text.SetFormattedText,text,hex and "%s%s|r%s" or "%s%s%s",hex or "",name,suffix or "")
            if ok then return nil,false end
        end
        text:SetText(name)
        return nil,false
    end
    if type(name)~="string" then text:SetText(name);return nil,false end
    if hex then name=hex..name.."|r" end
    if suffix then name=name..suffix end
    if prefix then name=prefix..name end
    text:SetText(name)
    return name,prefix~=nil
end

-- Shape public glyphs at two sizes; never inspect a live FontString's width.
-- If explicit public-string measurement is unavailable, the bounded native
-- single-run path still renders the entire title inline, including opaque names.
local function InlineTitle(frame,text,name,hex,level,classText,class)
    local levelText=level and ("|cffffd36a"..level.."|r")
    local meta=levelText
    if classText then meta=meta and meta.." "..classText or classText end
    local suffix=meta and ((level and not classText and not frame.largeTitle and " - " or " ")..meta)
    local leader=frame.leaderSuffix
    if leader then suffix=leader..(suffix or "") end
    local public=not isSecret(name) and type(name)=="string"
    local rich=public and (classText or (level and frame.largeTitle)) and frame.titleWidth
    local prefix=frame.rankPrefix
    local prefixWidth=prefix and (frame.rankPrefixBudget or 18) or 0
    if prefix and (not frame.titleWidth or frame.titleWidth<prefixWidth+6) then prefix=nil;prefixWidth=0 end
    local cache=frame.titleCache
    if rich and cache and cache.text==text and cache.name==name and cache.hex==hex and cache.meta==meta and cache.prefix==prefix and cache.leader==leader then
        frame.rankInline=cache.prefix~=nil
        return cache.rendered,cache.width
    end
    local function Single()
        local rendered,used=WriteName(text,name,hex,suffix,prefix)
        frame.rankInline=used==true
        return rendered
    end
    frame.titleRun:Hide()
    frame.classDetail:Hide()
    frame.titleCache=nil
    if not rich then return Single() end
    local rendered=(prefix or "")..(hex and hex..name.."|r" or name)..suffix
    local function width(run,s)
        local ok,w=pcall(run.GetUnboundedStringWidthForText,run,s)
        if ok and not isSecret(w) and type(w)=="number" and w>0 and w<100000 then return math.ceil(w)+1 end
    end
    local nr,mr=frame.titleRun,frame.classDetail
    local fullName=width(nr,name)
    if leader and fullName then fullName=fullName+14 end
    if prefix and fullName then fullName=fullName+prefixWidth end
    local digits=level and tostring(level)
    local plain=classText and ((digits and digits.." " or "").."("..class..")") or digits
    local fullMeta=width(mr,plain)
    local reserve=digits and width(mr,digits) or 0
    local lane=frame.titleWidth
    local occupied
    if fullName and fullMeta and reserve and lane>=reserve+8 and (digits or lane>fullName+3) then
        local gap=2
        local nw=math.min(fullName,lane-reserve-gap)
        if prefix and nw<prefixWidth+6 then prefix=nil;return Single() end
        local mw=math.max(0,math.min(fullMeta,lane-nw-gap))
        occupied=nw+(mw>0 and gap+mw or 0)
        local justify=frame.titleAlign
        local x=justify=="RIGHT" and -occupied or justify=="CENTER" and -occupied/2 or 0
        -- A space keeps the underlying lane's native line box intact.
        text:SetText(" ")
        nr:ClearAllPoints(); nr:SetPoint("LEFT",text,justify,x,0)
        nr:SetWidth(nw);WriteName(nr,name,hex,leader,prefix);nr:Show()
        frame.rankInline=prefix~=nil
        if mw>0 then
            mr:ClearAllPoints();mr:SetPoint("LEFT",nr,"RIGHT",gap,0)
            mr:SetWidth(mw);mr:SetText(meta);mr:Show()
        end
    else
        return Single()
    end
    frame.titleCache={text=text,name=name,hex=hex,meta=meta,prefix=prefix,leader=leader,rendered=rendered,width=occupied}
    return rendered,occupied
end

local function StackName(frame,name,level,hex)
    local g=frame.dockVisualBounds
    if isSecret(name) or type(name)~="string" then
        for _,letter in ipairs(frame.letters) do letter:Hide() end
        g.lastName=nil
        WriteName(frame.plateName,name,hex,level and (" |cffffd36a"..level.."|r"))
        frame.plateName:Show()
        return
    end
    if level and g.slots<2 then level=nil end
    if g.lastName==name and g.lastLevel==level and g.lastHex==hex then return end
    g.lastName,g.lastLevel,g.lastHex=name,level,hex
    frame.plateName:Hide()
    local limit=g.slots-(level and 1 or 0)
    local n=0
    -- Keep UTF-8 characters intact, including Cyrillic player names.
    for glyph in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if n==limit then
            if n>0 then WriteName(frame.letters[n],"…",hex) end
            break
        end
        n=n+1
        WriteName(frame.letters[n],glyph,hex)
        frame.letters[n]:Show()
    end
    if level then
        n=n+1
        frame.letters[n]:SetText("|cffffd36a"..level.."|r")
        frame.letters[n]:Show()
    end
    for i=n+1,g.slots do frame.letters[i]:Hide() end
end

local function Paint(frame, entry, sample, read)
    local unit, key = entry.unit, entry.key
    local get=read or function(field) return Frames:Active(settings,key,field) end
    local name = sample or UnitName(unit)
    local stacked=frame.isPlate and frame.dockVertical
    local hasTitle = frame.isPlate or get("Name") ~= "hidden"
    local demo=not not (sample or (not read and (IsPreviewed(entry) or IsReference(entry))))
    local rank,rankBudget
    local canLead=entry.unit=="target" or entry.unit=="targettarget"
    local oldLeader=frame.leaderSuffix
    frame.leaderSuffix=nil
    if canLead and hasTitle and not stacked and get("TargetLeader") and (not demo or not entry.hostile) then
        frame.leaderSuffix=Dock.FrameExtras:LeaderSuffix(demo,unit)
    end
    frame.leaderInline=frame.leaderSuffix~=nil
    if frame.dockVertical and not read and entry.unit=="target" and get("Rank") then
        rank,rankBudget=Dock.FrameExtras:RankBadge(demo,unit,key,get("Style")=="modern")
    elseif frame.dockVertical and read and entry.unit=="targettarget" and get("Rank") then
        rank,rankBudget=Dock.FrameExtras:RankBadge(demo,unit,key,get("Style")=="modern")
    end
    frame.rankPrefixBudget=rankBudget
    local previous=frame.rankInline
    local oldPrefix=frame.rankPrefix
    frame.rankPrefix=hasTitle and not stacked and rank and (rank.." ") or nil
    frame.rankInline=false
    local tint = hasTitle and get("ClassColorName")
    local showClass = hasTitle and get("ShowClass")
    local hex, class
    if tint or showClass then hex, class = ClassIdentity(entry, sample) end
    local nameHex = tint and hex or nil
    local classText = showClass and hex and class and (hex.."("..class..")|r") or nil
    local level
    if hasTitle and get("ShowLevel") then
        local ok,n = pcall(UnitLevel,sample and "player" or unit)
        if ok and not isSecret(n) and type(n) == "number" and n > 0 then level=n end
    end
    if stacked then
        -- The explicitly upright name keeps its level in the letter column.
        if frame.dockVisualBounds.classCaption then frame.caption:SetText(classText or "") end
        StackName(frame,name,level,nameHex)
    elseif frame.isPlate then InlineTitle(frame,frame.plateName,name,nameHex,level,classText,class)
    elseif frame.dockVertical then
        local rendered,used = InlineTitle(frame,frame.caption,name,nameHex,level,classText,class)
        local g=frame.dockVisualBounds
        -- Only resize the decorative plaque. Keep frame and aura anchors stable.
        if g.autoTag then
            if isSecret(name) or type(name)~="string" then
                if g.tagName then frame.nameTag:SetWidth(g.titleWidth) end
                g.tagName=nil
            elseif g.tagName~=rendered then
                g.tagName=rendered
                local ok,w=true,used
                if not w then ok,w=pcall(frame.caption.GetUnboundedStringWidthForText,frame.caption,rendered) end
                local width=g.titleWidth
                if ok and not isSecret(w) and type(w)=="number" and w>0 then
                    width=math.min(width,math.max(48,math.ceil(w)+20))
                end
                frame.nameTag:SetWidth(width)
            end
        end
    else
        local above=get("Name")=="above"
        local text=above and frame.heading or frame.label
        local inactive=above and frame.label or frame.heading
        local meta=level and ("|cffffd36a"..level.."|r")
        if classText then meta=meta and meta.." "..classText or classText end
        WriteName(inactive,name,nameHex,meta and ((level and not classText and " - " or " ")..meta))
        InlineTitle(frame,text,name,nameHex,level,classText,class)
    end
    if not read and frame.fdExtras and (previous~=frame.rankInline or oldPrefix~=frame.rankPrefix or oldLeader~=frame.leaderSuffix) then Dock.FrameExtras:RefreshIdentity(frame) end
    if not frame.dockVertical and get("Name") == "above" then
        local reaction = not sample and entry.hostile and UnitReaction(unit, "player")
        if not isSecret(reaction) and reaction == 4 then frame.nameBar:SetStatusBarColor(0.46, 0.36, 0.08)
        elseif entry.hostile then frame.nameBar:SetStatusBarColor(0.46, 0.10, 0.09)
        else frame.nameBar:SetStatusBarColor(0.08, 0.32, 0.12) end
    end
    if get("Portrait") ~= false and (not read or frame.refreshFace or frame.miniFaceDemo~=not not sample) then
        SetPortraitTexture(frame.face, sample and "player" or unit)
        if read then frame.refreshFace=false;frame.miniFaceDemo=not not sample end
    end
    local hp, maxHP = sample and 780 or UnitHealth(unit), sample and 1000 or UnitHealthMax(unit)
    frame.health:SetMinMaxValues(0, maxHP)
    frame.health:SetValue(hp)
    if frame.healthFeedback and Dock.HealthFeedback then frame.feedbackRendered=Dock.HealthFeedback:Update(frame,unit,not not sample)==true end
    local mode=get("HealthText")
    if mode=="combined" then
        PlateHealth(frame.readout,unit,sample,hp,frame.dockVisualBounds and frame.dockVisualBounds.separateCaptions and "HP")
    else
        Value(frame.hpText, mode, hp, maxHP, unit, sample, nil, nil, frame.dockVertical,
            frame.dockVisualBounds and frame.dockVisualBounds.separateCaptions and "HP",frame.hpMax)
    end
    if get("Resource") == false then return end
    local powerType, token
    if sample then powerType, token = 0, "MANA" else powerType, token = UnitPowerType(unit) end
    local color = not isSecret(token) and PowerBarColor and PowerBarColor[token]
    frame.power:SetStatusBarColor(color and color.r or 0.15, color and color.g or 0.40, color and color.b or 0.67)
    local maximum = sample and 500 or UnitPowerMax(unit)
    local hasPower = isSecret(maximum) or (type(maximum) == "number" and maximum > 0)
    frame.power:SetShown(hasPower)
    if hasPower then
        local current = sample and 320 or UnitPower(unit)
        frame.power:SetMinMaxValues(0, maximum)
        frame.power:SetValue(current)
        Value(frame.powerText, get("ResourceText"), current, maximum, unit, sample, true, powerType, frame.dockVertical,
            frame.dockVisualBounds and frame.dockVisualBounds.separateCaptions and "Power",frame.powerMax)
    end
end


-- Shared unit artwork, not a second primary unit-frame lifecycle. The
-- miniature owns a resolved read-only appearance snapshot and is configured
-- only outside combat; its caller owns relative scale/position/secure hit
-- proof, existence driver and the deliberately limited native aura pool.
function Frames:CreateMiniature(parent,secure,suffix)
    if InCombatLockdown() or not parent then return end
    local frame
    local ok=pcall(function()
        if secure then
            frame=self:NewSecureUnit(parent,"targettarget",suffix)
            if not frame then return end
        else
            frame=CreateFrame("Frame",nil,parent)
            frame:EnableMouse(false)
        end
        frame.dockMiniature=true
        frame.unit="targettarget"
        frame:SetSize(180,32)
        frame:SetFrameStrata("MEDIUM")
        local entry={unit="targettarget",key="miniature",hostile=false}
        frame.miniEntry=entry
        CreateVisuals(frame,entry)
        frame:Hide()
        frame:HookScript("OnHide",function(self) Frames:ClearMiniature(self) end)
    end)
    if not ok then
        if frame then pcall(frame.Hide,frame) end
        return
    end
    return frame
end

function Frames:MiniatureAutoPortraitSize(appearance)
    if type(appearance)~="table" then return end
    local function get(field)
        if field=="PortraitSize" then return 0 end
        return appearance[field]
    end
    local ok,diameter=pcall(function()
        if get("Orientation")=="vertical" then return VerticalGeometry(get).diameter end
        local _,_,_,d=Geometry(get)
        return d
    end)
    if ok and not isSecret(diameter) and type(diameter)=="number" then return diameter end
end

function Frames:MiniatureVisualBounds(frame)
    if not frame or not frame.dockMiniature or not frame.miniAppearance then return end
    if frame.dockVertical and frame.dockVisualBounds then
        local g=frame.dockVisualBounds
        return {left=g.left,right=g.right,top=g.top,bottom=g.bottom}
    end
    local w,h=frame:GetSize()
    if isSecret(w) or isSecret(h) or type(w)~="number" or type(h)~="number" then return end
    local bounds={left=-w/2,right=w/2,top=h/2,bottom=-h/2}
    local strip=frame.auras
    if strip.layout and strip.layout.depth>0 then
        local span=strip.layout.span*strip.layout.relative
        if strip.mirrored then bounds.left=math.min(bounds.left,w/2-4-span)
        else bounds.right=math.max(bounds.right,-w/2+4+span) end
        if strip.above then bounds.top=bounds.top+strip.outerEdge
        else bounds.bottom=bounds.bottom-strip.outerEdge end
    end
    return bounds
end

local function ConfigureMiniatureAuras(frame,entry,get,hover)
    local strip=frame.auras
    local buffs,debuffs=get("ShowBuffs")==true,get("ShowDebuffs")==true
    local mode=buffs and (debuffs and "both" or "buffs") or (debuffs and "debuffs")
    strip.swipe=get("AuraSwipe")==true
    strip.orDisplay,strip.orHover=nil,nil
    strip.debuffsFirst=entry.hostile
    if not mode then
        SelectAuraPool(strip,nil)
        strip:Hide()
        return true
    end
    local ok,container=pcall(PrepareAuraPool,strip,entry,mode,buffs,debuffs,strip.swipe,hover)
    if not ok or not container then
        SelectAuraPool(strip,nil)
        strip:Hide()
        return false
    end
    SelectAuraPool(strip,container)
    container:SetEnabled(false)
    container:Hide()
    strip:Hide()
    return true
end

function Frames:ConfigureMiniature(frame,appearance,parentEntryKey,preview,allowAuraHover)
    if InCombatLockdown() or not frame or not frame.dockMiniature or type(appearance)~="table" then return false end
    -- The supplied appearance uses resolved logical keys, not a mutable
    -- primary profile or a key prefix. Keep its scalar snapshot per object.
    local snapshot={}
    for key,v in pairs(appearance) do
        if not isSecret(v) and (type(v)=="string" or type(v)=="number" or type(v)=="boolean") then
            snapshot[key]=v
        end
    end
    local function get(field) return snapshot[field] end
    local ok,result=pcall(function()
        frame.miniAppearance=nil
        frame.feedbackRendered=nil
        frame.miniEntry.parentKey=parentEntryKey
        frame.miniEntry.hostile=parentEntryKey=="situationalEnemy"
        frame.refreshFace=true
        frame.miniAuraMode=nil
        Orient(frame,frame.miniEntry,get)
        -- Primary frame Configure compensates its aura scale for the root
        -- scale. The miniature uses that exact same relative value, while
        -- FrameExtras alone applies the additional miniature scale.
        if frame.auras.layout then frame.auras:SetScale(frame.auras.layout.relative) end
        frame.miniAuraReady=ConfigureMiniatureAuras(frame,frame.miniEntry,get,
            frame.dockSecureUnit==true and allowAuraHover==true and not preview)
        if Dock.HealthFeedback then
            local shell=frame.health:GetParent()
            if get("HealthFeedback") then
                frame.healthFeedback=Dock.HealthFeedback:Attach(frame,frame.health,
                    not shell.flatInset and shell.mask or nil,not not frame.dockVertical,
                    get("Style")=="modern",false,{frame.label,frame.hpText,frame.hpMax})
            else
                Dock.HealthFeedback:Detach(frame)
                frame.healthFeedback=false
            end
        end
        frame.miniAppearance=snapshot
        frame.miniRead=get
        return true
    end)
    if not ok or not result then
        frame.miniAppearance,frame.miniRead=nil,nil
        self:ClearMiniature(frame)
        return false
    end
    return true
end

function Frames:ShowMiniatureAuras(frame,visible,sample,refresh)
    if not frame or not frame.dockMiniature then return false end
    local strip=frame.auras
    local enabled=not not (visible and strip.container and frame.miniAuraReady)
    local previewed=not not sample
    if previewed and InCombatLockdown() then enabled=false;previewed=false end
    local mode=enabled and (previewed and "preview" or "live") or false
    local changed=frame.miniAuraMode~=mode
    local ok=pcall(function()
        if changed then
            if strip.container then strip.container:SetEnabled(enabled and not previewed) end
            ShowAuras(strip,enabled,previewed)
            frame.miniAuraMode=mode
        end
        if mode=="live" and (changed or refresh) then strip.container:UpdateAllAuras() end
    end)
    if not ok then
        frame.miniAuraMode=nil
        pcall(strip.Hide,strip)
        if strip.container then pcall(strip.container.SetEnabled,strip.container,false) end
        return false
    end
    return frame.miniAuraReady==true
end

-- Clear values without changing the secure root's shown state or geometry.
-- In a target transition the secure driver may show the mini before an
-- event arrives, so stale targettarget information cannot remain displayed.
function Frames:ClearMiniature(frame)
    if not frame or not frame.dockMiniature then return end
    frame.titleCache=nil
    frame.feedbackRendered=nil
    frame.rankPrefix,frame.rankPrefixBudget,frame.rankInline=nil,nil,false
    frame.refreshFace=true
    if frame.face then pcall(frame.face.SetTexture,frame.face,nil) end
    self:ShowMiniatureAuras(frame,false,false)
    if frame.dockVisualBounds then frame.dockVisualBounds.lastName=nil end
    if frame.healthFeedback and Dock.HealthFeedback then Dock.HealthFeedback:Clear(frame) end
    for _,meter in ipairs({frame.health,frame.power}) do pcall(meter.SetValue,meter,0) end
    for _,region in ipairs({frame.label,frame.heading,frame.caption,frame.plateName,
        frame.titleRun,frame.classDetail,frame.hpText,frame.hpMax,frame.readout,frame.powerText,frame.powerMax}) do
        pcall(region.SetText,region,"")
    end
    for _,letter in ipairs(frame.letters or {}) do pcall(letter.SetText,letter,"") end
end

function Frames:PaintMiniature(frame,sample)
    if not frame or not frame.dockMiniature or not frame.miniRead then return false end
    local demo=sample and (type(sample)=="string" and sample or "Target of target") or nil
    local entry=frame.miniEntry
    -- Relation is about the actual targettarget, not the parent target.
    -- Withheld reaction information gets a neutral health tint.
    local hostile
    if demo then hostile=false
    else
        local ok,canAttack=pcall(UnitCanAttack,"player","targettarget")
        if ok and not isSecret(canAttack) and type(canAttack)=="boolean" then hostile=canAttack end
    end
    entry.hostile=hostile==true
    local color=hostile~=nil and FACTION_BAR_COLORS and FACTION_BAR_COLORS[hostile and 2 or 5]
    local ok=pcall(function()
        if color then frame.health:SetStatusBarColor(color.r,color.g,color.b)
        elseif hostile==true then frame.health:SetStatusBarColor(.76,.19,.19)
        elseif hostile==false then frame.health:SetStatusBarColor(.21,.58,.18)
        else frame.health:SetStatusBarColor(.42,.42,.42) end
        Paint(frame,entry,demo,frame.miniRead)
        if hostile==nil and not frame.dockVertical and frame.miniRead("Name")=="above" then
            frame.nameBar:SetStatusBarColor(.24,.24,.24)
        end
    end)
    if not ok then self:ClearMiniature(frame);return false end
    return true
end

-- Alpha zero does not disable a protected frame's mouse input. Prefer
-- keeping the native target subtree visible but verified offscreen, so its
-- cast bar still ticks. If placement cannot be verified, use a genuinely
-- hidden parent (like the native player replacement) outside combat. Neither
-- path changes native unit attributes, events, input flags, or CVars.
local PARK_POINT, PARK_OFFSET = "BOTTOMLEFT", 10000
local function PublicNumber(value)
    return not isSecret(value) and type(value)=="number" and value==value
end

local function Parked(target)
    local ok, result=pcall(function()
        local count=target:GetNumPoints()
        if not PublicNumber(count) then return nil end
        if count~=1 then return false end
        local point,relative,other,x,y=target:GetPoint(1)
        if isSecret(point) or isSecret(relative) or isSecret(other)
            or not PublicNumber(x) or not PublicNumber(y) then return nil end
        return point==PARK_POINT and relative==UIParent and other=="TOPRIGHT"
            and x==PARK_OFFSET and y==PARK_OFFSET
    end)
    if ok then return result end
end

local function EditModeActive()
    local ok,active=pcall(function()
        if not EditModeManagerFrame then return false end
        if EditModeManagerFrame.editModeActive then return true end
        return EditModeManagerFrame.IsEditModeActive and EditModeManagerFrame:IsEditModeActive()
    end)
    return ok and active==true
end

local function NativeOffscreen(target)
    local ok,result=pcall(function()
        local sw,sh=UIParent:GetSize()
        local screenScale=UIParent:GetEffectiveScale()
        if not PublicNumber(sw) or not PublicNumber(sh) or not PublicNumber(screenScale) or screenScale<=0 then return false end
        local function Outside(f)
            local x,y,w,h=f:GetRect()
            local scale=f:GetEffectiveScale()
            if not PublicNumber(x) or not PublicNumber(y) or not PublicNumber(w) or not PublicNumber(h)
                or not PublicNumber(scale) or scale<=0 or w<=0 or h<=0 then return false end
            return x*scale>sw*screenScale or y*scale>sh*screenScale
                or (x+w)*scale<0 or (y+h)*scale<0
        end
        if not Outside(target) then return false end
        local seen=0
        local function CheckChildren(parent)
            for _,child in ipairs({parent:GetChildren()}) do
                seen=seen+1
                if seen>1024 then return false end
                local visible=child:IsVisible()
                if isSecret(visible) or type(visible)~="boolean" then return false end
                if visible then
                    local forbidden=child.IsForbidden and child:IsForbidden()
                    if isSecret(forbidden) or forbidden then return false end
                    local click,motion=child:IsMouseClickEnabled(),child:IsMouseMotionEnabled()
                    if isSecret(click) or isSecret(motion) or type(click)~="boolean" or type(motion)~="boolean" then return false end
                    if (click or motion) and not Outside(child) then return false end
                    if not CheckChildren(child) then return false end
                end
            end
            return true
        end
        return CheckChildren(target)
    end)
    return ok and result==true
end

local function RestoreNativeTarget()
    if not nativePark or InCombatLockdown() then return not nativePark end
    local state=nativePark
    if state.restorePending and not nativeParkRetry then return false end
    -- A blocked native setter must not be retried on every health update.
    nativeParkRetry=false
    local ok,restored=pcall(function()
        local forbidden=state.target.IsForbidden and state.target:IsForbidden()
        if isSecret(forbidden) or forbidden then return false end
        -- Only release a receipt for a demonstrably external placement;
        -- an opaque/denied geometry read is not evidence of a new owner.
        local parked=Parked(state.target)
        if parked==nil and not state.incomplete then return false end
        if parked or state.incomplete then
            state.incomplete=true
            state.target:ClearAllPoints()
            for _,point in ipairs(state.points) do state.target:SetPoint(unpack(point,1,5)) end
            local count=state.target:GetNumPoints()
            if not PublicNumber(count) or count~=#state.points then return false end
            for i,saved in ipairs(state.points) do
                local point,relative,other,x,y=state.target:GetPoint(i)
                if isSecret(point) or isSecret(relative) or isSecret(other)
                    or not PublicNumber(x) or not PublicNumber(y) or point~=saved[1] or relative~=saved[2]
                    or other~=saved[3] or x~=saved[4] or y~=saved[5] then return false end
            end
            state.incomplete=false
        end
        local clamped=state.target:IsClampedToScreen()
        if isSecret(clamped) or type(clamped)~="boolean" then return false end
        if clamped==false and state.clamped then
            state.target:SetClampedToScreen(true)
            local current=state.target:IsClampedToScreen()
            if isSecret(current) or current~=true then return false end
        end
        return true
    end)
    if ok and restored then nativePark=nil; return true end
    state.restorePending=true
    return false
end

local function TryParkNativeTarget(hidden)
    local target=TargetFrame
    if not hidden or EditModeActive() then
        if RestoreNativeTarget() then nativeStatus="Native target retained"
        else nativeStatus="Native target position restoration pending" end
        return false
    end
    local allowed,available=pcall(function()
        if not target or isSecret(target) or not UIParent then return false end
        local forbidden=target.IsForbidden and target:IsForbidden()
        return not isSecret(forbidden) and not forbidden
    end)
    if not allowed or not available then
        nativeStatus="Native target retained: placement unavailable"
        return false
    end
    if nativePark then
        if nativePark.target==target and nativePark.proofPending then
            nativeStatus="Native target hide verification pending"
            return false
        end
        if nativePark.target==target and Parked(target) then
            local ok,clamped=pcall(target.IsClampedToScreen,target)
            if ok and not isSecret(clamped) and clamped==false then
                local now=GetTime and GetTime()
                local recheck=nativeParkRetry or not PublicNumber(now) or not nativeParkCheckedAt or now-nativeParkCheckedAt>=.5
                if not recheck or NativeOffscreen(target) then
                    if recheck then
                        nativeParkCheckedAt=PublicNumber(now) and now or nil
                        nativePark.deferredProofDone=nil
                    end
                    nativeParkRetry=false
                    nativeStatus="Native target deliberately hidden offscreen"
                    return true
                end
            end
        end
        local exhausted=nativePark.deferredProofDone
        if not RestoreNativeTarget() then
            nativeStatus="Native target position restoration pending"
            return false
        end
        -- A next-frame proof is allowed once for this anchor transaction.
        -- If that proof failed, do not restart the same transaction here.
        if exhausted then return false end
        -- Re-snapshot a genuinely changed placement once.
        nativeParkRetry=true
    end
    if InCombatLockdown() then
        nativeStatus="Native target retained: change pending until out of combat"
        return false
    end
    if not nativeParkRetry then return false end
    nativeParkRetry=false
    local state={target=target,points={}}
    local ok,result=pcall(function()
        local count=target:GetNumPoints()
        local clamped=target:IsClampedToScreen()
        if not PublicNumber(count) or count<1 or count>8 or isSecret(clamped) or type(clamped)~="boolean" then return false end
        state.clamped=clamped
        for i=1,count do
            local point,relative,other,x,y=target:GetPoint(i)
            if isSecret(point) or type(point)~="string" or isSecret(relative) or isSecret(other) or type(other)~="string"
                or not PublicNumber(x) or not PublicNumber(y) then return false end
            state.points[i]={point,relative,other,x,y}
        end
        -- Snapshot the complete anchor set before changing any protected state.
        nativePark=state
        state.incomplete=true
        if clamped then target:SetClampedToScreen(false) end
        target:ClearAllPoints()
        target:SetPoint(PARK_POINT,UIParent,"TOPRIGHT",PARK_OFFSET,PARK_OFFSET)
        if not Parked(target) then return false end
        state.incomplete=false
        if NativeOffscreen(target) then return true end
        -- GetRect can lag a layout change. Leave the exact owned anchor
        -- (without changing alpha) for one frame and recheck once. A later
        -- Keep/Edit Mode restore invalidates this receipt and callback.
        if C_Timer and type(C_Timer.After)=="function" then
            local token={}
            state.proofPending=token
            C_Timer.After(0,function()
                if nativePark~=state or state.proofPending~=token then return end
                state.proofPending=nil
                state.deferredProofDone=true
                nativeParkRetry,nativeHolderRetry=true,true
                if settings then Frames:Refresh("target") end
            end)
            return "pending"
        end
        return false
    end)
    if not ok or not result then
        RestoreNativeTarget()
        nativeStatus="Native target retained: no safe hide confirmed"
        return false
    end
    if result=="pending" then
        nativeStatus="Native target hide verification pending"
        return false
    end
    local now=GetTime and GetTime()
    nativeParkCheckedAt=PublicNumber(now) and now or nil
    nativeStatus="Native target deliberately hidden offscreen"
    return true
end

-- Only a hidden parent guarantees that future native children (including
-- newly pooled aura buttons) cannot receive invisible mouse input. Turning
-- off current children individually cannot cover those created in combat.
-- Never destroy or hide the native frame itself; Blizzard retains its own
-- Show/Hide state and events. Earn the holder receipt before claiming Hide.
local function HolderHidesTarget(target)
    local state=nativeHolderFallback
    if not state or isSecret(target) or state.target~=target then return false end
    local ok,hidden=pcall(function()
        local forbidden=target.IsForbidden and target:IsForbidden()
        if isSecret(forbidden) or forbidden then return false end
        local parent,shown,visible=target:GetParent(),nativeHiddenHolder:IsShown(),target:IsVisible()
        return not isSecret(parent) and parent==nativeHiddenHolder
            and not isSecret(shown) and shown==false and not isSecret(visible) and visible==false
    end)
    return ok and hidden==true
end

local function RestoreNativeHolder()
    local state=nativeHolderFallback
    if not state then return true end
    if InCombatLockdown() or (state.restorePending and not nativeHolderRetry) then return false end
    nativeHolderRetry=false
    local ok,restored=pcall(function()
        local target=state.target
        local forbidden=target.IsForbidden and target:IsForbidden()
        if isSecret(forbidden) or forbidden then return false end
        local parent=target:GetParent()
        if isSecret(parent) or not parent then return false end
        -- A new parent from another addon belongs to it, not to us.
        if parent==nativeHiddenHolder then
            target:SetParent(state.parent)
            local current=target:GetParent()
            if isSecret(current) or current~=state.parent then return false end
        end
        return true
    end)
    if ok and restored then nativeHolderFallback=nil; return true end
    state.restorePending=true
    return false
end

local function TryHideNativeHolder(target)
    if HolderHidesTarget(target) then return true end
    if InCombatLockdown() or not nativeHolderRetry or not target then return false end
    if nativeHolderFallback and not RestoreNativeHolder() then return false end
    nativeHolderRetry=false
    local ok,hidden=pcall(function()
        if isSecret(target) or not UIParent then return false end
        local forbidden=target.IsForbidden and target:IsForbidden()
        if isSecret(forbidden) or forbidden then return false end
        local parent=target:GetParent()
        -- Only acquire Blizzard's native root, not a third-party holder.
        if isSecret(parent) or parent~=UIParent then return false end
        if not nativeHiddenHolder then
            local holder=CreateFrame("Frame",nil,UIParent,"SecureHandlerStateTemplate")
            holder:EnableMouse(false)
            holder:SetAllPoints(UIParent)
            holder:Hide()
            nativeHiddenHolder=holder
        end
        local shown=nativeHiddenHolder:IsShown()
        if isSecret(shown) or shown~=false then return false end
        local targetShown=target:IsShown()
        nativeHolderFallback={target=target,parent=parent,retryWhenShown=not isSecret(targetShown) and targetShown==false}
        target:SetParent(nativeHiddenHolder)
        return HolderHidesTarget(target)
    end)
    if ok and hidden then return true end
    -- A failed or blocked setter can partially acquire the parent. Keep the
    -- restoration receipt if the exact original parent is not yet restored.
    RestoreNativeHolder()
    return false
end

local function UseNativeTarget(hidden)
    if not hidden or EditModeActive() then
        TryParkNativeTarget(false)
        if not RestoreNativeHolder() then nativeStatus="Native target parent restoration pending" end
        return false
    end
    local target=TargetFrame
    if HolderHidesTarget(target) then
        -- Retry offscreen once on explicit Apply/world/regen, or when the
        -- first target appears after a no-target startup. Do not churn the
        -- native parent on health, aura, or ordinary target-swap updates.
        local state=nativeHolderFallback
        local ok,shown=pcall(target.IsShown,target)
        local first=state.retryWhenShown and ok and not isSecret(shown) and shown==true
        if not InCombatLockdown() and (nativeHolderRetry or first) then
            state.retryWhenShown=false
            if RestoreNativeHolder() then
                nativeParkRetry=true
                nativeHolderRetry=true
            else
                nativeStatus="Native target hidden; parent restoration pending"
                return true
            end
        else
            nativeStatus="Native target hidden; mirrored cast timing may be unavailable"
            return true
        end
    elseif nativeHolderFallback and not RestoreNativeHolder() then
        nativeStatus="Native target hide unavailable: parent restoration pending"
        return false
    end
    if TryParkNativeTarget(true) then return true end
    if nativePark and nativePark.proofPending then return false end
    -- No transparent, interactive fallback. Either acquire a genuinely
    -- hidden native subtree outside combat, or leave its input and visual
    -- state alone until the next safe transition.
    if TryHideNativeHolder(target) then
        nativeStatus="Native target hidden; mirrored cast timing may be unavailable"
        return true
    end
    if InCombatLockdown() then
        nativeStatus="Native target retained: hide pending until out of combat"
    else
        nativeStatus="Native target retained: safe hide unavailable"
    end
    return false
end

function Frames:NativeTargetStatus()
    if not settings or self:NativeTargetMode(settings)~="hide" then return nativeStatus end
    -- A visible plain miniature may be usable even if one optional native
    -- data provider is not available. Report that limitation without
    -- changing explicit Hide, secure eligibility, or stored preferences.
    for _,key in ipairs({"situationalEnemy","situationalFriendly"}) do
        local frame=frames[key]
        local extras=frame and frame.fdExtras
        local mini=extras and not extras.preview and extras.flags and extras.flags.Assist and extras.assist
        local appearance=mini and mini.miniAppearance
        if appearance then
            local ok,visible=pcall(mini.IsVisible,mini)
            if ok and not isSecret(visible) and visible then
                if appearance.HealthFeedback and (not mini.healthFeedback or mini.feedbackRendered==false) then
                    return nativeStatus.." (target of target health feedback unavailable)"
                elseif (appearance.ShowBuffs or appearance.ShowDebuffs) and mini.miniAuraReady==false then
                    return nativeStatus.." (target of target auras unavailable)"
                end
            end
        end
    end
    return nativeStatus
end

function Frames:Refresh(refreshUnit)
    if not settings then return end
    RefreshActionHandle()
    local replacement
    local contextEnvironment = ContextEnvironmentReady()
    local individual = IndividualPreview()
    local arranging = (preview == "offense" or preview == "healing") and Dock:CanEditFloatingOpacity()
    for _, entry in ipairs(self.Entries) do
        local frame = frames[entry.key]
        if frame then
            local reaction = not entry.reaction or entry.reaction("player", entry.unit)
            local matches = not isSecret(reaction) and reaction
            local exists = UnitExists(entry.unit)
            local visibility = Frames:Active(settings, entry.key, "Visibility")
            local role = Role(entry)
            if not frame.dockSecureUnit and frame.layoutRole ~= role and not moving then Place(frame, entry) end
            local standalone = visibility == "always" or visibility == "target"
                or (visibility == "combat" and InCombatLockdown())
            local live = not isSecret(exists) and exists and matches
                and (standalone or (role and Dock.Bars:IsCombatVisible(role)))
            local previewed = IsPreviewed(entry)
            local referenced = IsReference(entry)
            local showing = previewed or referenced
            if frame.dockSecureUnit then
                local visible=frame:IsVisible()
                live=not isSecret(visible) and visible==true
                showing,previewed,referenced=false,false,false
            else
                live = live and (showing or not (individual or arranging))
            end
            local condition = Frames:Active(settings, entry.key, "Attention")
            local healthGate, knownDebuff = false, nil
            local baseOpacity = (Frames:Active(settings, entry.key, "Opacity") or 100) / 100
            if live and not showing then
                local eligible
                eligible, healthGate, knownDebuff = AttentionState(condition, entry.unit)
                live = live and eligible
            end
            local constantVisible = live and not showing and baseOpacity > 0 and not healthGate
            local canContext = not frame.dockSecureUnit and constantVisible and (condition == "none"
                or ((condition == "debuff" or condition == "either") and knownDebuff == true))
            -- Disarm the receiver before a health curve or zero alpha can
            -- make its parent invisible, not afterwards.
            if not canContext or not contextEnvironment then SuspendContext(frame) end
            PrepareOrHover(frame.auras, entry)
            SelectOrAuraPool(frame, constantVisible and knownDebuff == true and not restrictionPending)
            if condition ~= "none" then
                if live and healthGate then SetHealthAlpha(frame, entry.unit, frame.attentionCurve, baseOpacity)
                else frame:SetAlpha(baseOpacity) end
            end
            frame.independent:SetShown(not not (arranging and previewed and not role))
            local sample = showing and not live and entry.label
            if live or sample then Paint(frame, entry, sample)
            elseif frame.healthFeedback and Dock.HealthFeedback then Dock.HealthFeedback:Clear(frame) end
            local enabled = frame.auras.container and (live or showing)
            local mode = enabled and (showing and "preview" or "live") or false
            local changed = frame.auraMode ~= mode
            if changed then
                ShowAuras(frame.auras, not not enabled, showing)
                frame.auraMode = mode
            end
            if not frame.dockSecureUnit then
                frame:EnableMouse(not not previewed)
                frame:SetShown(not not (live or sample))
            end
            RefreshPulse(frame, entry, live or sample, showing)
            UpdateContext(frame, entry, canContext, contextEnvironment)
            -- A different target can reuse the same visible strip.
            if mode == "live" and (changed or refreshUnit == entry.unit or refreshUnit == "all") then
                frame.auras.container:UpdateAllAuras()
            end
            if live and not sample and entry.unit == "target" and (Frames:Active(settings, entry.key, "Opacity") or 100) > 0 then
                replacement = entry
            end
        end
    end
    local hidden = UseNativeTarget(Frames:NativeTargetMode(settings)=="hide")
    if secureFault and hidden then
        nativeStatus=nativeStatus.." (secure replacement could not be verified)"
    end
    if hidden and replacement then
        local candidate=frames[replacement.key]
        if candidate and not candidate.dockSecureUnit then
            nativeStatus=nativeStatus.." (replacement is display-only)"
        end
        if candidate and Frames:Active(settings,replacement.key,"HealthFeedback") and not candidate.feedbackRendered then
            nativeStatus=nativeStatus.." (health feedback unavailable)"
        end
        if TargetFrame and TargetFrame.powerBarAlt then
            local ok,shown=pcall(TargetFrame.powerBarAlt.IsShown,TargetFrame.powerBarAlt)
            if ok and not isSecret(shown) and shown then
                nativeStatus=nativeStatus.." (native encounter-power art/tooltip not reproduced)"
            end
        end
    end
    for _, entry in ipairs(self.Entries) do
        local frame = frames[entry.key]
        if frame and entry.unit == "target" and not frame.dockSecureUnit then
            local sample = not not (IsPreviewed(entry) or IsReference(entry))
            Dock.FrameExtras:Target(frame, settings, entry.key, sample, replacement==entry)
        end
    end
end

local function SecurePlan(entry)
    if preview or not SecureSupported() then return end
    local key=entry.key
    if Frames:Active(settings,key,"Attention")~="none" or (Frames:Active(settings,key,"Opacity") or 100)<=0 then return end
    local mode=Frames:Active(settings,key,"Visibility")
    if mode=="off" or mode=="either" then return end
    local parent=Dock.Canvas
    local role=Role(entry)
    if role then
        parent=Dock.Bars:GetCombatContainer(role)
        if not parent then return end
        local ok,s1,s2=pcall(function() return parent:GetEffectiveScale(),Dock.Canvas:GetEffectiveScale() end)
        if not ok or not PublicNumber(s1) or not PublicNumber(s2) or math.abs(s1-s2)>0.0001 then return end
    end
    local test=entry.unit=="player" and "@player,exists"
        or (entry.hostile and "@target,exists,harm" or "@target,exists,help")
    if mode=="combat" then test=test..",combat" end
    return parent,"["..test.."] show; hide"
end

local function RetireFrame(frame)
    if not frame then return end
    if Dock.FrameExtras:StopTarget(frame)==false and frame.unit=="target" then secureFault=true end
    StopPulse(frame)
    SuspendContext(frame)
    SelectAuraPool(frame.auras,nil)
    if frame.healthFeedback and Dock.HealthFeedback then Dock.HealthFeedback:Clear(frame) end
    if frame.dockSecureUnit then
        return Frames:SecureVisibility(frame,nil)
    else frame:Hide(); return true end
end

local function ConfigureFrame(entry,forceDisplay)
    local key = entry.key
    local parent,rule
    if not forceDisplay then parent,rule=SecurePlan(entry) end
    local cache=parent and secureFrames or ordinaryFrames
    local frame=cache[key]
    if not frame then
        frame=Create(entry,parent~=nil)
        cache[key]=frame
    end
    if not frame then
        if entry.unit=="target" then secureFault=true end
        if forceDisplay then return end
        return ConfigureFrame(entry,true)
    end
    if frames[key]~=frame and not RetireFrame(frames[key]) and frames[key] then
        if entry.unit=="target" then secureFault=true end
        return
    end
    frames[key]=frame
    if frame.dockSecureUnit then frame:SetParent(parent) end
    if Dock.FrameExtras:StopTarget(frame)==false then
        if entry.unit=="target" then secureFault=true end
        if not forceDisplay and RetireFrame(frame) then return ConfigureFrame(entry,true) end
        return
    end
    local scale = Frames:Active(settings, key, "Scale") or 100
    local opacity = (Frames:Active(settings, key, "Opacity") or 100) / 100
    if opacity <= 0 or Frames:NeedsHealth(Frames:Active(settings, key, "Attention")) then
        -- Reconfiguration can replace an interactive pool with a health-
        -- gated/transparent one. Retire it before writing the new opacity.
        SelectAuraPool(frame.auras, nil)
    end
    Place(frame, entry)
    Orient(frame, entry)
    frame:SetAlpha(opacity)
    if Dock.HealthFeedback then
        local shell=frame.health:GetParent()
        if Frames:Active(settings,key,"HealthFeedback") then
            frame.healthFeedback=Dock.HealthFeedback:Attach(frame,frame.health,not shell.flatInset and shell.mask or nil,
                not not frame.dockVertical,Frames:Active(settings,key,"Style")=="modern",true,{frame.label,frame.hpText,frame.hpMax})
        else
            Dock.HealthFeedback:Detach(frame)
            frame.healthFeedback=false
        end
    end
    if Frames:NeedsHealth(Frames:Active(settings, key, "Attention")) then
        PrepareCurve(frame, "attentionCurve", Frames:Active(settings, key, "HealthBelow"), opacity)
    else frame.attentionCurve = nil end
    if Frames:Active(settings, key, "LowHealthPulse") then
        PrepareCurve(frame, "pulseCurve", Frames:Active(settings, key, "PulseBelow"), 1)
        ConfigurePulse(frame)
    else frame.pulseCurve = nil StopPulse(frame) end
    frame.auras:SetScale((Frames:Active(settings, key, "AuraScale") or 100) / scale)
    ConfigureAuras(frame.auras, entry, Frames:Active(settings, key, "ShowBuffs") == true,
        Frames:Active(settings, key, "ShowDebuffs") == true)
    frame.auraMode = nil
    if frame.dockSecureUnit then
        if not Frames:FitSecureHit(frame,frame.health:GetParent()) or not Frames:SecureVisibility(frame,rule) then
            if entry.unit=="target" then secureFault=true end
            if RetireFrame(frame) then return ConfigureFrame(entry,true) end
            return
        end
        if entry.unit=="target" then
            Dock.FrameExtras:Target(frame,settings,key,false,true)
            if frame.secureAssistFault then secureFault=true end
        end
    elseif entry.unit=="target" then
        local sample=not not (IsPreviewed(entry) or IsReference(entry))
        Dock.FrameExtras:Target(frame,settings,key,sample,true,true)
    end
end

function Frames:Apply(profile)
    if InCombatLockdown() then previewCleanup=true; return end
    SuspendAllContexts()
    StopDrag(false)
    settings = profile
    nativeParkRetry=true
    nativeHolderRetry=true
    secureFault=false
    referenceKey = PreviewReference()
    InvalidateAuras()
    debuffTriggers, attentionTriggers = false, false
    local wanted, watchAuras = false, false
    for _, entry in ipairs(self.Entries) do
        if Frames:Active(profile, entry.key, "Visibility") ~= "off" or IsReference(entry) or IsPreviewed(entry) then
            ConfigureFrame(entry)
            wanted = true
            watchAuras = watchAuras or self:Active(profile,entry.key,"ShowBuffs") or self:Active(profile,entry.key,"ShowDebuffs")
            local condition = Frames:Active(profile, entry.key, "Attention")
            debuffTriggers = debuffTriggers or self:NeedsDebuff(condition)
            attentionTriggers = attentionTriggers or condition ~= "none" or Frames:Active(profile, entry.key, "LowHealthPulse")
        elseif frames[entry.key] then
            if RetireFrame(frames[entry.key]) then frames[entry.key]=nil
            elseif entry.unit=="target" then secureFault=true end
        end
    end
    events:UnregisterAllEvents()
    if wanted or Frames:NativeTargetMode(profile) == "hide" or nativePark or nativeHolderFallback then
        events:RegisterEvent("PLAYER_TARGET_CHANGED")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
    if wanted then
        events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
        events:RegisterEvent("PARTY_LEADER_CHANGED")
        events:RegisterEvent("MODIFIER_STATE_CHANGED")
        events:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
        events:RegisterEvent("CURSOR_CHANGED")
        if debuffTriggers or watchAuras then
            events:RegisterUnitEvent("UNIT_AURA", "player", "target")
        end
        for _, event in ipairs({"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
            "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_PORTRAIT_UPDATE", "UNIT_FACTION"}) do
            events:RegisterUnitEvent(event, "player", "target")
        end
        pcall(events.RegisterUnitEvent,events,"UNIT_CLASSIFICATION_CHANGED","target")
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:RegisterEvent("CVAR_UPDATE")
        for _,name in ipairs({"UNIT_HEAL_PREDICTION","UNIT_ABSORB_AMOUNT_CHANGED","UNIT_HEAL_ABSORB_AMOUNT_CHANGED","UNIT_MAX_HEALTH_MODIFIERS_CHANGED"}) do
            pcall(events.RegisterUnitEvent,events,name,"player","target")
        end
    elseif Frames:NativeTargetMode(profile)=="hide" or nativePark or nativeHolderFallback then
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    self:Refresh()
end

function Frames:SetPreview(role, partner)
    local retainEnemyRank=self:CanPreviewEnemyRank()
    SuspendAllContexts()
    StopLayoutDrag(false)
    StopDrag(false)
    preview=role
    previewPartner = self.Modes[role] and self.Modes[partner] and partner~=role
        and (role=="situationalPlayer" or partner=="situationalPlayer") and partner or nil
    referenceKey=PreviewReference()
    if not retainEnemyRank or not self:CanPreviewEnemyRank() then enemyPreviewRank="elite" end
    if not settings then return end
    if Dock:CanEditFloatingOpacity() then
        self:Apply(settings)
    else
        previewCleanup=true
        self:Refresh()
    end
end

function Frames:DiagnoseAuras(report)
    local frame = frames.situationalEnemy
    if not frame or not frame:IsShown() then return report("Enemy frame hidden.") end
    if not frame.auraMode then return report("Enemy aura strip disabled.") end
    local container = frame.auras.container
    report("Enemy auras: " .. frame.auraMode .. ", native container visible: " .. tostring(container:IsVisible()))
end

function Frames:Relinquish()
    if InCombatLockdown() then return false end
    SuspendAllContexts()
    StopDrag(false)
    settings, preview, referenceKey, previewPartner, previewCleanup = nil, nil, nil, nil, nil
    enemyPreviewRank="elite"
    InvalidateAuras()
    debuffTriggers, attentionTriggers = false, false
    restrictionPending = nil
    RefreshActionHandle()
    events:UnregisterAllEvents()
    local retired=true
    for _, frame in pairs(frames) do
        StopPulse(frame)
        SuspendContext(frame)
        frame.auraMode = nil
        SelectOrAuraPool(frame, false)
        if frame.auras.container then frame.auras.container:SetEnabled(false) end
        if not RetireFrame(frame) then retired=false end
    end
    nativeParkRetry,nativeHolderRetry=true,true
    UseNativeTarget(false)
    if nativePark or nativeHolderFallback then return false,"The native target position or parent could not be restored." end
    if not retired then return false,"A secure unit-frame receiver could not be retired." end
    return true
end

events:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_AURA" then
        if debuffTriggers then
            -- The event unit may itself be secret. Refresh both literal unit
            -- tokens rather than comparing or interpreting its payload.
            local known = not isSecret(unit) and (unit == "player" or unit == "target")
            local refresh = known and unit or "all"
            InvalidateAuras(refresh)
            return Frames:Refresh(refresh)
        end
        if isSecret(unit) then return end
        for _, entry in ipairs(Frames.Entries) do
            local frame = frames[entry.key]
            if entry.unit == unit and frame and frame.auraMode == "live" and frame.auras.container then
                frame.auras.container:UpdateAllAuras()
            end
        end
        return
    elseif event == "CVAR_UPDATE" then
        if isSecret(unit) or type(unit)~="string" or unit:lower()~="showtempmaxhealthloss" then return end
    elseif event == "PLAYER_TARGET_CHANGED" then
        nativeParkRetry=true
        if not nativeHolderFallback then nativeHolderRetry=true end
        SuspendAllContexts()
        InvalidateAuras("target")
        return Frames:Refresh("target")
    elseif event == "PLAYER_ENTERING_WORLD" then
        nativeParkRetry=true
        nativeHolderRetry=true
        SuspendAllContexts()
        InvalidateAuras()
        return Frames:Refresh("all")
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- The event precedes restriction activation. Discard prior knowledge
        -- now and refresh once next frame, when the new restrictions apply.
        InvalidateAuras()
        if restrictionPending then return end
        local token = {}
        restrictionPending = token
        -- This notification precedes restriction activation. Remove the old
        -- interaction proof immediately, and never re-arm it while pending.
        for _, frame in pairs(frames) do
            SuspendContext(frame)
            if frame.auras.orHover and frame.auras.container == frame.auras.orHover then
                local wasLive = frame.auraMode == "live"
                SelectOrAuraPool(frame, false)
                if wasLive then ShowAuras(frame.auras, true, false) frame.auraMode = "live" end
            end
        end
        C_Timer.After(0, function()
            if restrictionPending ~= token then return end
            restrictionPending = nil
            -- A profile can be loaded between preactivation and this callback.
            -- Refresh the current module settings, never the superseded table.
            if settings then
                InvalidateAuras()
                Frames:Refresh("all")
            end
        end)
        return
    elseif event == "UNIT_FACTION" then
        SuspendAllContexts()
        InvalidateAuras()
    elseif event == "PLAYER_REGEN_DISABLED" then
        SuspendAllContexts()
        InvalidateAuras()
        StopDrag(false)
        if preview and Frames.Modes[preview] then
            preview,referenceKey,previewPartner=nil,nil,nil
            enemyPreviewRank="elite"
            previewCleanup=true
            if Dock.Options.CancelFramePreview then Dock.Options:CancelFramePreview() end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        nativeParkRetry=true
        nativeHolderRetry=true
        InvalidateAuras()
        if previewCleanup and settings and Dock:CanEditFloatingOpacity() then
            previewCleanup=nil
            Frames:Apply(settings)
            return
        end
    end
    Frames:Refresh()
end)


if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter",function()
        if nativePark or nativeHolderFallback then
            nativeParkRetry,nativeHolderRetry=true,true
            UseNativeTarget(false)
        end
    end,Frames)
    EventRegistry:RegisterCallback("EditMode.Exit",function()
        if settings and Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
    end,Frames)
end
