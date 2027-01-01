local addon, Dock = ...
local Meter = {}
Dock.MeterSizing = Meter

local secret = issecretvalue or function() return false end
local function readable(t)
    return not secret(t) and type(t) == "table" and (not issecrettable or not issecrettable(t))
        and (not canaccesstable or canaccesstable(t))
end

local function meterFont(text, size, face)
    face = face or Dock.Fonts.Face("meter")
    return Dock.Fonts.ApplyFont(text, face, size, Dock.Fonts.Flags("meter", nil, false, face), "meter")
end

local function font(parent)
    local text = Dock.Fonts.Text("meter", parent, nil, "OVERLAY", "GameFontNormal")
    text:SetWordWrap(false)
    text:SetTextColor(1, 0.94, 0.85)
    return text
end

local metrics = {
    {"DamageDone","Damage Done","Damage"}, {"HealingDone","Healing Done","Healing"},
    {"DamageTaken","Damage Taken","Taken"}, {"Interrupts","Interrupts","Kicks"},
    {"Dispels","Dispels","Dispels"},
    {"Dps","DPS","DPS"}, {"Hps","HPS","HPS"},
    {"AvoidableDamageTaken","Avoidable Damage Taken","Avd Taken"},
    {"EnemyDamageTaken","Enemy Damage Taken","Enemy Taken"}, {"Deaths","Deaths","Deaths"},
}
-- Keep the existing profile keys and labels; mirror the native Camelot menu,
-- not every enum Blizzard happens to define (e.g. Absorbs is not a menu item).
local metricGroups = {
    {"Damage", {1,6,3,8,9}},
    {"Healing", {2,7}},
    {"Actions", {4,5,10}},
}
local function isRateMetric(key) return key == "Dps" or key == "Hps" end
local function isDeathMetric(key) return key == "Deaths" end
local function isSupportedMetric(key)
    return Enum and Enum.DamageMeterType and Enum.DamageMeterType[key] ~= nil
end

local function metricFor(p)
    for _, item in ipairs(metrics) do
        if item[1] == p.metric then return item end
    end
    return metrics[p.healing and 2 or 1]
end

local function newRow(frame)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar.nameText, bar.valueText, bar.rank = font(bar), font(bar), font(bar)
    bar.rateText, bar.percentText = font(bar), font(bar)
    bar.icon = bar:CreateTexture(nil, "OVERLAY")
    bar.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    bar.mark = bar:CreateTexture(nil, "OVERLAY")
    bar.mark:SetColorTexture(1, .82, .36)
    bar.mark:SetPoint("TOPLEFT")
    bar.mark:SetPoint("BOTTOMLEFT")
    bar.mark:SetWidth(2)
    return bar
end

-- Measure public examples only. Cache by font so live values never affect layout.
local probe, face
local widths = {}
local function measure(size)
    if face ~= Dock.Fonts.Face("meter") then face, widths = Dock.Fonts.Face("meter"), {} end
    if widths[size] then return widths[size] end
    if not probe then
        probe = font(Dock.Canvas)
        probe:Hide()
    end
    meterFont(probe,size,face)
    local function width(text)
        probe:SetText(text)
        return math.ceil(probe:GetUnboundedStringWidth())
    end
    local digit, single, pair, percent = "0", 0, 0, 0
    for i = 0,99 do
        local text = tostring(i)
        local w = width(text)
        if i < 10 and w > single then single, digit = w, text end
        pair = math.max(pair,w)
        percent = math.max(percent,width(text.."%"))
    end
    local short = 0
    for _, suffix in ipairs({"K","M","B","T"}) do
        short = math.max(short,width(digit:rep(2).."."..digit..suffix),width(digit:rep(3)..suffix))
    end
    local result = {single=single+1, pair=pair+1, percent=percent+1, full=width("100%")+1,
        short=short+1, long=width(digit:rep(7))+1,
        rate=math.max(width("("..digit:rep(4).."."..digit..")"),short+width("()"))+1,
        primaryRate=math.max(width(digit:rep(4).."."..digit),short)+1,
        parens=width("()")+1, death=width(digit:rep(3).."m "..digit:rep(2).."s")+1}
    widths[size] = result
    return result
end

local function placeName(bar,p,hasIcon)
    bar.hasIcon = hasIcon
    local left = 3 + (hasIcon and p.row or 0)
    bar.rank:ClearAllPoints()
    bar.rank:SetPoint("LEFT",bar,"LEFT",left,0)
    if bar.rank:IsShown() then left = left + bar.rankWidth + 2 end
    bar.nameText:ClearAllPoints()
    bar.nameText:SetPoint("LEFT",bar,"LEFT",left,0)
    bar.nameText:SetWidth(math.max(1,bar.nameEnd-left)*p.nameWidth/100)
end

local function layoutRow(bar, p, i)
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", 3, -p.header - 3 - (i-1)*(p.row+p.gap))
    bar:SetSize(p.width-6, p.row)
    local ranks = measure(Dock.Fonts.Size(p.names,"meter"))
    local rankWidth = bar:GetParent().twoDigits and ranks.pair or ranks.single
    local metric = metricFor(p)[1]
    local death = isDeathMetric(metric)
    bar.rank:SetShown(p.rank and not death)
    meterFont(bar.rank,Dock.Fonts.Size(p.names,"meter"))
    bar.rank:SetJustifyH("LEFT")
    bar.rankWidth = rankWidth
    bar.rank:SetWidth(rankWidth)
    local icons = p.icons and metric ~= "EnemyDamageTaken"
    local left = 3 + (bar.rank:IsShown() and rankWidth+2 or 0) + (icons and p.row or 0)
    bar.icon:ClearAllPoints()
    bar.icon:SetPoint("LEFT",bar,"LEFT",3,0)
    bar.icon:SetSize(p.row-2,p.row-2)

    local primaryRate = isRateMetric(metric)
    local rate = p.rate ~= false and (primaryRate or metric == "DamageDone" or metric == "HealingDone")
    local percent = p.percent and not death
    local available = p.width - left - 9
    local gap = p.width < 220 and 2 or 3
    local rateGap = rate and 1 or gap
    local spacing = gap + (rate and rateGap or 0) + (percent and gap or 0)
    local budget = math.max(1,available - math.min(available*.3,4*Dock.Fonts.Size(p.names,"meter")) - spacing)
    local size = math.floor(Dock.Fonts.Size(p.values,"meter")+.5)
    local widthsForSize, totalWidth, needed
    repeat
        widthsForSize = measure(size)
        local amountWidth = p.short and widthsForSize.short or widthsForSize.long
        totalWidth = death and widthsForSize.death or (primaryRate and widthsForSize.primaryRate or amountWidth)
        local secondaryWidth = primaryRate and (amountWidth+widthsForSize.parens) or widthsForSize.rate
        needed = totalWidth + (rate and secondaryWidth or 0) + (percent and widthsForSize.percent or 0)
        if needed <= budget or size <= 8 then break end
        size = math.max(8,math.min(size-1,math.ceil(size*budget/needed)))
    until false
    local scale = math.min(1,budget/needed)
    local right = 3
    local function column(text, enabled, width, padding)
        text:SetShown(enabled)
        if not enabled then return end
        text:ClearAllPoints()
        text:SetPoint("RIGHT",bar,"RIGHT",-right,0)
        text:SetJustifyH("RIGHT")
        meterFont(text,size)
        -- A label holding combat data can return a secret width even after SetWidth.
        local columnWidth = math.floor(width*scale)
        text:SetWidth(columnWidth)
        right = right + columnWidth + (padding or gap)
    end
    column(bar.percentText,not not percent,widthsForSize.percent)
    bar.percentSize, bar.fullPercent = size, false
    bar.fullSize = math.max(8,math.floor(size*widthsForSize.percent/widthsForSize.full))
    column(bar.valueText,true,totalWidth,rateGap)
    local amountWidth = p.short and widthsForSize.short or widthsForSize.long
    column(bar.rateText,rate,primaryRate and (amountWidth+widthsForSize.parens) or widthsForSize.rate)
    Dock.Fonts.Multilingual(bar.nameText, Dock.Fonts.Face("meter"), Dock.Fonts.Size(p.names,"meter"))
    bar.nameText:SetJustifyH("LEFT")
    bar.nameEnd = p.width-6-right
    placeName(bar,p,icons and bar.icon:IsShown() or false)
end

local suffixes = {"","K","M","B","T"}
local function formatAmount(amount)
    local i = 1
    while amount >= 999.5 and i < #suffixes do
        amount, i = amount/1000, i+1
    end
    if i == 1 then return ("%.0f"):format(amount) end
    if amount >= 999.5 then return "999T+" end
    return (amount >= 99.95 and "%.0f%s" or "%.1f%s"):format(amount,suffixes[i])
end

-- Do not inspect secret numeric fields to format or to decide on row size.
local function setNumber(label, amount, short, rate, parenthetical)
    local before, after = parenthetical and "(" or "", parenthetical and ")" or ""
    if secret(amount) then
        if short then
            local ok, value = pcall(AbbreviateNumbers or AbbreviateLargeNumbers, amount)
            if not ok and AbbreviateLargeNumbers then ok, value = pcall(AbbreviateLargeNumbers, amount) end
            if ok then
                if parenthetical then label:SetFormattedText("(%s)",value)
                else label:SetText(value) end
                return
            end
            label:SetText("-")
            return
        end
        if not parenthetical and not rate then label:SetText(amount)
        else label:SetFormattedText(before..(rate and "%.1f" or "%.0f")..after, amount) end
        return
    end
    if type(amount) ~= "number" then label:SetText("-"); return end
    local value
    if rate then
        value = amount >= 9999.95 and formatAmount(amount) or ("%.1f"):format(amount)
    else
        value = (short or amount >= 9999999.5) and formatAmount(amount) or ("%.0f"):format(amount)
    end
    label:SetText(before..value..after)
end

local nativeDeathTimeFormatter
local function deathTime(value)
    if secret(value) or type(value) ~= "number" or value < 0 or value ~= value or value == math.huge then return "" end
    local seconds = math.floor(value)
    if SecondsFormatterMixin and SecondsFormatter and CreateFromMixins then
        -- Use the same native formatter/locale as the underlying death recap UI.
        local ok, formatted = pcall(function()
            if not nativeDeathTimeFormatter then
                local formatter = CreateFromMixins(SecondsFormatterMixin)
                formatter:Init(0, SecondsFormatter.Abbreviation.OneLetter, false, false)
                formatter:SetDesiredUnitCount(2)
                formatter:SetMinInterval(SecondsFormatter.Interval.Seconds)
                nativeDeathTimeFormatter = formatter
            end
            return nativeDeathTimeFormatter:Format(seconds)
        end)
        if ok and not secret(formatted) and type(formatted) == "string" then return formatted end
    end
    return seconds >= 60 and ("%dm %02ds"):format(math.floor(seconds/60),seconds%60) or ("%ds"):format(seconds)
end

local function drawRow(bar, p, s, source, index)
    local metric = metricFor(p)[1]
    local death = isDeathMetric(metric)
    local primaryRate = isRateMetric(metric)
    local class = source.classFilename
    if secret(class) or type(class) ~= "string" then class = nil end
    local color = p.classes and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then bar:SetStatusBarColor(color.r, color.g, color.b, p.bars/100)
    else bar:SetStatusBarColor(Dock.Theme.GetColor("highlight", .63, .33, .23, p.bars/100)) end
    local coords = metric ~= "EnemyDamageTaken" and p.icons and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    local hasIcon = not not coords
    if bar.hasIcon ~= hasIcon then placeName(bar,p,hasIcon) end
    bar.icon:SetShown(hasIcon)
    if coords then bar.icon:SetTexCoord(unpack(coords)) end
    local me = source.isLocalPlayer
    bar.mark:SetShown(not secret(me) and me == true)
    bar.source = not InCombatLockdown() and source or nil
    bar.rank:SetText(index)
    bar.nameText:SetText(source.name)
    local amount, total = source.totalAmount, s.totalAmount
    if death then
        bar:SetMinMaxValues(0,1)
        bar:SetValue(1)
        bar.valueText:SetText(deathTime(source.deathTimeSeconds))
        bar.percentText:SetText("")
    else
        -- Native displays graph total amount even in DPS/HPS mode; the numeric
        -- primary and secondary columns swap, using the requested native enum.
        bar:SetMinMaxValues(0, s.maxAmount)
        bar:SetValue(amount)
        if bar.rateText:IsShown() then
            if primaryRate then setNumber(bar.rateText,amount,p.short,false,true)
            else setNumber(bar.rateText,source.amountPerSecond,false,true,true) end
        end
        if primaryRate then setNumber(bar.valueText,source.amountPerSecond,p.short,true,false)
        else setNumber(bar.valueText,amount,p.short,false,false) end
        if p.percent then
            if not secret(amount) and type(amount) == "number" and not secret(total) and type(total) == "number" and total > 0 then
                local percent = math.floor(100*amount/total+.5)
                local full = percent >= 100
                if full ~= bar.fullPercent then
                    bar.fullPercent = full
                    meterFont(bar.percentText,full and bar.fullSize or bar.percentSize)
                end
                bar.percentText:SetText(percent.."%")
            else
                bar.percentText:SetText("")
            end
        end
    end
    bar:Show()
end

local sample = { combatSources = {}, maxAmount = 1200000, totalAmount = 0 }
for i = 1, 24 do
    local amount = math.floor(1200000/i)
    sample.totalAmount = sample.totalAmount + amount
    sample.combatSources[i] = { name = i == 2 and "You" or "Longplayername-"..i,
        totalAmount = amount, amountPerSecond = amount/120, deathTimeSeconds = i*12, isLocalPlayer = i == 2,
        classFilename = ({"MAGE","PALADIN","ROGUE","WARRIOR"})[(i-1)%4+1] }
end

local function session(frame)
    local p = frame.config
    local types, modes = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType and types and modes) then return end
    local mode = modes[p.overall and "Overall" or "Current"]
    local metric = types[metricFor(p)[1]]
    if not metric then return end
    if frame.sessionID and C_DamageMeter.GetCombatSessionFromID then
        return C_DamageMeter.GetCombatSessionFromID(frame.sessionID, metric)
    end
    if mode then return C_DamageMeter.GetCombatSessionFromType(mode, metric) end
end

local function clearDetails(bar)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(bar) then GameTooltip:Hide() end
end

local function closeDetails(f)
    if f.breakdown then
        f.breakdown:Hide()
        f.breakdown.lines = nil
    end
end

local function paintDetails(panel)
    local lines = panel.lines
    panel.offset = math.max(0,math.min(panel.offset,#lines-10))
    panel:SetHeight(38+math.min(10,#lines)*19)
    for i, row in ipairs(panel.rows) do
        local item = lines[i+panel.offset]
        row.name:SetText(item and item[1] or "")
        row.value:SetText(item and item[2] or "")
    end
    panel.page:SetText(#lines > 10 and ((panel.offset+1).."-"..(panel.offset+10).."/"..#lines) or "")
end

local function newDetails(f)
    local panel = CreateFrame("Frame",nil,f)
    panel:SetWidth(286)
    panel:SetClampedToScreen(true)
    panel:SetFrameLevel(f:GetFrameLevel()+6)
    Dock.Theme.PaintMeterWindow(panel)
    panel.title, panel.page = font(panel), font(panel)
    Dock.Fonts.Multilingual(panel.title, Dock.Fonts.Face("meter"), select(2, panel.title:GetFont()))
    panel.title:SetPoint("TOPLEFT",9,-8)
    panel.title:SetWidth(174)
    panel.title:SetJustifyH("LEFT")
    panel.page:SetPoint("TOPRIGHT",-34,-8)
    meterFont(panel.page,10)
    local close = Dock.Theme.MenuButton(panel,"quiet","meter")
    close:SetPoint("TOPRIGHT",-5,-5)
    close:SetSize(22,20)
    close:SetText("X")
    close:SetScript("OnClick",function() closeDetails(f) end)
    panel.rows = {}
    for i=1,10 do
        local name, value = font(panel), font(panel)
        Dock.Fonts.Multilingual(name, Dock.Fonts.Face("meter"), 12)
        name:SetPoint("TOPLEFT",9,-30-(i-1)*19)
        name:SetWidth(158)
        name:SetJustifyH("LEFT")
        meterFont(value,12)
        value:SetPoint("TOPRIGHT",-9,-30-(i-1)*19)
        panel.rows[i] = {name=name,value=value}
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel",function(self,delta)
        self.offset = self.offset-delta
        paintDetails(self)
    end)
    panel:RegisterEvent("PLAYER_REGEN_DISABLED")
    panel:SetScript("OnEvent",function() closeDetails(f) end)
    return panel
end

-- The displayed row owns its identity. Rankings can change between refresh and click.
local function details(bar, pin)
    local f = bar:GetParent()
    if InCombatLockdown() or f.preview or not bar:IsVisible() or not f.config then return end
    local panel = f.breakdown
    if not pin and (not GameTooltip or (panel and panel:IsShown())) then return end
    local src = bar.source
    if not readable(src) or secret(src.name) or type(src.name) ~= "string" then return end
    if isDeathMetric(metricFor(f.config)[1]) then
        -- The actual displayed entry owns the recap id, including duplicate names.
        -- Hover never opens it; Warcraft's own recap opens only from a direct click.
        local id = src.deathRecapID
        if pin and not secret(id) and type(id) == "number" and id > 0 and OpenDeathRecapUI then
            clearDetails(bar)
            closeDetails(f)
            OpenDeathRecapUI(id)
        end
        return
    end
    local guid, creature = src.sourceGUID, src.sourceCreatureID
    if secret(guid) or secret(creature) or not (guid or creature) then return end
    if pin then
        clearDetails(bar)
        if panel and panel:IsShown() and panel.guid == guid and panel.creature == creature and panel.player == src.name then
            closeDetails(f)
            return
        end
        closeDetails(f)
    end
    local metric = Enum.DamageMeterType[metricFor(f.config)[1]]
    local data
    if f.sessionID and C_DamageMeter.GetCombatSessionSourceFromID then
        data = C_DamageMeter.GetCombatSessionSourceFromID(f.sessionID, metric, guid, creature)
    elseif not f.sessionID and C_DamageMeter.GetCombatSessionSourceFromType then
        local mode = Enum.DamageMeterSessionType[f.config.overall and "Overall" or "Current"]
        data = C_DamageMeter.GetCombatSessionSourceFromType(mode, metric, guid, creature)
    end
    local spells = readable(data) and data.combatSpells
    if not (readable(spells) and C_Spell and C_Spell.GetSpellName) then return end
    local total = src.totalAmount
    local hasTotal = not secret(total) and type(total) == "number" and total > 0
    local percent = f.config.percent and hasTotal
    local lines = {}
    for i = 1, #spells do
        local spell = spells[i]
        if readable(spell) and not secret(spell.spellID) and type(spell.spellID) == "number"
            and not secret(spell.totalAmount) and type(spell.totalAmount) == "number" then
            local name = C_Spell.GetSpellName(spell.spellID)
            if not secret(name) and type(name) == "string" then
                local value = f.config.short and formatAmount(spell.totalAmount) or tostring(spell.totalAmount)
                if percent then value = value .. ("  (%.1f%%)"):format(100*spell.totalAmount/total) end
                lines[#lines+1] = {name, value}
                if not pin and #lines == 8 then break end
            end
        end
    end
    if #lines == 0 then return end
    if pin then
        panel = panel or newDetails(f)
        f.breakdown = panel
        panel.guid, panel.creature, panel.player = guid, creature, src.name
        panel.lines, panel.offset = lines, 0
        panel.title:SetText(hasTotal and (src.name.."  "..formatAmount(total)) or src.name)
        panel:ClearAllPoints()
        local right = f:GetRight()
        if right and right + panel:GetWidth()+6 > UIParent:GetWidth()*UIParent:GetEffectiveScale()/f:GetEffectiveScale() then
            panel:SetPoint("TOPRIGHT",f,"TOPLEFT",-6,0)
        else
            panel:SetPoint("TOPLEFT",f,"TOPRIGHT",6,0)
        end
        paintDetails(panel)
        panel:Show()
        return
    end
    GameTooltip:SetOwner(bar,"ANCHOR_RIGHT")
    GameTooltip:SetText(src.name)
    for _, line in ipairs(lines) do GameTooltip:AddDoubleLine(line[1],line[2]) end
    GameTooltip:Show()
end

local function render(frame)
    local p = frame.config
    local s = frame.preview and sample or session(frame)
    local list = readable(s) and s.combatSources
    local n = readable(list) and #list or 0
    local twoDigits = n >= 10
    if frame.twoDigits ~= twoDigits then
        frame.twoDigits = twoDigits
        if p.rank then
            for i, row in ipairs(frame.rows) do layoutRow(row,p,i) end
        end
    end
    local count = math.min(frame.limit, n)
    frame.offset = math.max(0, math.min(n-count, frame.offset))
    for i, bar in ipairs(frame.rows) do
        local index = frame.offset+i
        if i <= count and readable(list[index]) then drawRow(bar, p, s, list[index], index)
        else bar.source = nil; bar:Hide() end
    end
    if n == 0 then closeDetails(frame) end
    frame.empty:SetShown(n == 0)
    frame.empty:SetText(readable(list) and "No entries" or "Meter unavailable")
    local h = p.auto and math.max(1,count)*(p.row+p.gap)-p.gap+p.header+6 or p.height
    if frame.lastHeight ~= h then frame:SetHeight(h) frame.lastHeight = h end
end

local function update(frame)
    frame.bg:SetShown(not frame.collapsed)
    if frame.collapsed then
        frame.empty:Hide()
        for _, bar in ipairs(frame.rows) do bar:Hide() end
        frame:SetHeight(frame.config.header)
        frame.lastHeight = nil
        return
    end
    if not pcall(render, frame) then
        closeDetails(frame)
        frame:SetHeight(frame.config.header+26)
        frame.lastHeight = nil
        for _, bar in ipairs(frame.rows) do bar:Hide() end
        frame.empty:SetText("Meter unavailable")
        frame.empty:Show()
    end
end

local function refreshHeader(f)
    local p = f.config
    local compact = p.width < 255 or Dock.Fonts.Size(p.title,"meter") > 16
    local metric = metricFor(p)
    local tiny = p.width < 200
    f.metric:SetText(tiny and metric[3]:sub(1,3) or metric[compact and 3 or 2])
    f.segment:SetText(f.sessionID and ("#"..f.sessionID) or (p.overall and (tiny and "All" or "Overall") or (tiny and "Now" or "Current")))
    f.fold:SetText(f.collapsed and "+" or "-")
end

local function selectView(f, key, id)
    closeDetails(f)
    local p = f.config
    if key then
        if not isSupportedMetric(key) then return end
        p.metric = key
        p.healing = nil
        for i, bar in ipairs(f.rows) do layoutRow(bar,p,i) end
    else
        p.overall = id == "Overall"
        f.sessionID = type(id) == "number" and id or nil
    end
    f.offset = 0
    refreshHeader(f)
    update(f)
end

local function addHistory(f, root)
    if f.preview or InCombatLockdown() or not (C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions
        and C_DamageMeter.GetCombatSessionFromID) then return end
    local sessions = C_DamageMeter.GetAvailableCombatSessions()
    if not readable(sessions) then return end
    -- Match the native history order; only the menu height is bounded, not the fight count.
    root:SetScrollMode(300)
    for _, entry in ipairs(sessions) do
        if readable(entry) then
            local id, name = entry.sessionID, entry.name
            if not secret(id) and type(id) == "number" then
                local label = not secret(name) and type(name) == "string" and name ~= "" and name or "Fight"
                root:CreateButton("#"..id.."  "..label, function() selectView(f,nil,id) end)
            end
        end
    end
end

local function headerControl(f, click)
    local button = Dock.Theme.MenuButton(f, "quiet", "meter")
    button:SetScript("OnClick", click)
    return button
end

local resetDialog = addon .. "_RESET_METER"

local function canReset(f)
    return not f.preview and f.config and f.config.enabled and f:IsVisible()
        and not InCombatLockdown() and Dock:CanEditFloatingOpacity()
        and C_DamageMeter and C_DamageMeter.ResetAllCombatSessions
end

local function resetSessions(f, config)
    if not canReset(f) or f.config ~= config then return end
    if not pcall(C_DamageMeter.ResetAllCombatSessions) then
        print(addon .. " could not reset the damage meter.")
        return
    end
    selectView(f,nil,config.overall and "Overall" or "Current")
end

local function requestReset(f)
    if not canReset(f) then return end
    if f.config.confirmReset == false then return resetSessions(f, f.config) end
    StaticPopupDialogs[resetDialog] = StaticPopupDialogs[resetDialog] or {
        text = "Reset all damage meter data? This clears current, overall and previous fights for every meter window. This cannot be undone.",
        button1 = "Reset data", button2 = CANCEL, timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(_, config) resetSessions(f, config) end,
    }
    StaticPopup_Show(resetDialog,nil,nil,f.config)
end

local function meterActions(f, button)
    if f.preview or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(button,function(_,root)
        local config = f.config
        local native = root:CreateButton("WoW original (all windows)",function()
            if config and f.config == config and f:IsVisible() and Dock.WindowSkins and Dock.WindowSkins.SetNativeMeterMode then
                Dock.WindowSkins:SetNativeMeterMode(config)
            end
        end)
        if InCombatLockdown() or not Dock:CanEditFloatingOpacity() then native:SetEnabled(false) end
        local reset = root:CreateButton("Reset data",function() requestReset(f) end)
        if not canReset(f) then reset:SetEnabled(false) end
        root:CreateCheckbox("Confirm before resetting", function()
            return f.config and f.config.confirmReset ~= false
        end, function()
            if f.config then f.config.confirmReset = f.config.confirmReset == false end
        end)
        for _, option in ipairs({{"rate","DPS / HPS"},{"rank","Rank"},{"icons","Class icons"},{"percent","Percentages"},{"short","Short values"}}) do
            local key = option[1]
            root:CreateCheckbox(option[2],function() return f.config and f.config[key] end,function()
                local p = f.config
                if not p or not f:IsShown() then return end
                closeDetails(f)
                p[key] = not p[key]
                for i, bar in ipairs(f.rows) do layoutRow(bar,p,i) end
                update(f)
            end)
        end
    end)
end

local function hint(button, label)
    button:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(label())
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave",clearDetails)
    button:HookScript("OnHide",clearDetails)
end

local function buildHeader(f)
    f.metric = headerControl(f, function(button)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then
            selectView(f, metricFor(f.config)==metrics[1] and "HealingDone" or "DamageDone")
            return
        end
        MenuUtil.CreateContextMenu(button, function(_, root)
            for _, group in ipairs(metricGroups) do
                local titleShown = false
                for _, index in ipairs(group[2]) do
                    local item = metrics[index]
                    local key = item[1]
                    if isSupportedMetric(key) then
                        if not titleShown and root.CreateTitle then root:CreateTitle(group[1]); titleShown = true end
                        root:CreateButton(item[2],function() selectView(f,key) end)
                    end
                end
            end
        end)
    end)
    f.segment = headerControl(f, function(button)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then
            selectView(f,nil,f.config.overall and "Current" or "Overall")
            return
        end
        MenuUtil.CreateContextMenu(button, function(_, root)
            root:CreateButton("Current",function() selectView(f,nil,"Current") end)
            root:CreateButton("Overall",function() selectView(f,nil,"Overall") end)
            pcall(addHistory,f,root)
        end)
    end)
    f.gear = headerControl(f, function(button) meterActions(f,button) end)
    f.edit = headerControl(f, function()
        if not f.preview and Dock:CanEditFloatingOpacity() then Dock.Options:EditMeter() end
    end)
    f.edit:SetText("Edit")
    f.edit:SetEnabled(not f.preview)
    f.gear:SetEnabled(not f.preview)
    hint(f.gear,function() return "Meter settings and reset" end)
    hint(f.edit,function() return "Edit and move meter" end)
    hint(f.metric,function() return metricFor(f.config)[2] end)
    hint(f.segment,function()
        return f.sessionID and ("Fight #"..f.sessionID) or (f.config.overall and "Overall" or "Current fight")
    end)
    local icon = f.gear:CreateTexture(nil,"ARTWORK")
    icon:SetSize(14,14)
    icon:SetPoint("CENTER")
    Dock.Theme.SetTexture(icon,Dock.Theme.OptionsIcon)
    f.fold = headerControl(f, function()
        closeDetails(f)
        f.collapsed = not f.collapsed
        refreshHeader(f)
        update(f)
    end)
end

local function plate(f)
    local panel = CreateFrame("Frame",nil,f)
    panel:SetFrameLevel(f:GetFrameLevel())
    panel:EnableMouse(false)
    panel.slices = {}
    Dock.Theme.PaintMeterWindow(panel, panel.slices)
    return panel
end

local function stylePlate(panel, alpha, border)
    panel:SetAlpha(alpha/100)
    for i, slice in ipairs(panel.slices) do slice:SetShown(i==5 or border) end
end

local function create(preview)
    local f = CreateFrame("Frame", nil, Dock.Canvas)
    f.preview, f.rows, f.twoDigits = preview, {}, false
    f:SetClampedToScreen(true)
    f.bg, f.head = plate(f), plate(f)
    f.head:SetPoint("TOPLEFT")
    f.head:SetPoint("TOPRIGHT")
    f.bg:SetPoint("TOPLEFT",f.head,"BOTTOMLEFT")
    f.bg:SetPoint("BOTTOMRIGHT")
    f.empty = font(f)
    buildHeader(f)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta
        update(self)
    end)
    if not preview then
        f:HookScript("OnHide",closeDetails)
        local elapsed = 0
        f:SetScript("OnUpdate", function(self, dt)
            if self.collapsed then return end
            elapsed = elapsed + dt
            local interval = InCombatLockdown() and .1 or .5
            if elapsed >= interval then
                elapsed = elapsed % interval
                update(self)
            end
        end)
    end
    return f
end

local function apply(f, p)
    if f.config ~= p then f.sessionID, f.collapsed = nil, false end
    if p.rate == nil then p.rate = true end
    f.config, f.offset = p, 0
    f:SetScale(p.scale/100)
    f:SetWidth(p.width)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", Dock.Canvas, "TOPLEFT", p.x*100/p.scale, p.y*100/p.scale)
    p.header = math.max(24,Dock.Fonts.Size(p.title,"meter")+10)
    f.head:SetHeight(p.header)
    stylePlate(f.head,p.tint,p.border)
    stylePlate(f.bg,p.background,p.border)
    local h = p.header-6
    local segmentWidth = p.width < 200 and 34 or 56
    local metricWidth = p.width - segmentWidth - 88
    for _, b in ipairs({f.metric,f.segment,f.gear,f.edit,f.fold}) do b:ClearAllPoints() end
    f.metric:SetPoint("TOPLEFT",4,-3)
    f.metric:SetSize(metricWidth,h)
    meterFont(f.metric:GetFontString(), math.min(Dock.Fonts.Size(p.title,"meter"),metricWidth/(p.width < 200 and 3.2 or p.width < 255 and 4.6 or 7.5)))
    f.segment:SetPoint("LEFT",f.metric,"RIGHT",2,0)
    f.segment:SetSize(segmentWidth,h)
    meterFont(f.segment:GetFontString(),math.min(12,Dock.Fonts.Size(p.title,"meter")))
    f.gear:SetPoint("LEFT",f.segment,"RIGHT",2,0)
    f.gear:SetSize(20,h)
    f.edit:SetPoint("LEFT",f.gear,"RIGHT",2,0)
    f.edit:SetSize(32,h)
    f.fold:SetPoint("LEFT",f.edit,"RIGHT",2,0)
    f.fold:SetSize(20,h)
    refreshHeader(f)
    f.empty:ClearAllPoints()
    f.empty:SetPoint("TOP",0,-p.header-2)
    f.limit = math.floor((p.height-p.header-6+p.gap)/(p.row+p.gap))
    for i = 1, f.limit do
        if not f.rows[i] then
            local row = newRow(f)
            f.rows[i] = row
            if not f.preview then
                row:EnableMouse(true)
                row:SetScript("OnMouseUp",function(self, button)
                    if button == "LeftButton" then pcall(details,self,true) end
                end)
                row:SetScript("OnEnter", function(self) pcall(details,self) end)
                row:SetScript("OnLeave", clearDetails)
                row:SetScript("OnHide", clearDetails)
            end
        end
        layoutRow(f.rows[i], p, i)
    end
    update(f)
end

local live, preview
function Meter:NameLabel()
    local row = live and live.config and live.rows and live.rows[1]
    return row and row.nameText
end

function Meter:Bind(profile, enabled)
    local p = profile and profile.meterDisplay
    if not (enabled and p and p.enabled) then
        if live then live:Hide() live.config = nil end
        return
    end
    live = live or create(false)
    apply(live, p)
    live:SetShown(not (preview and preview:IsShown()))
    return live
end

function Meter:IsEditing()
    return preview and preview:IsShown()
end

function Meter:Preview(p)
    if not self:IsEditing() then Dock.WindowSkins:MaskMeter(true) end
    if live then live:Hide() end
    preview = preview or create(true)
    preview:SetFrameStrata("DIALOG")
    apply(preview, p)
    preview:Show()
    return preview
end

function Meter:Discard()
    if preview and preview:IsShown() then
        preview:StopMovingOrSizing()
        preview:Hide()
        preview.collapsed = false
        Dock.WindowSkins:MaskMeter(live and live.config and live.config.enabled)
        if live and live.config and live.config.enabled then live:Show() end
    end
    if self.toolbar and self.toolbar:IsShown() then
        self.toolbar:StopMovingOrSizing()
        self.toolbar:Hide()
    end
end
