local _, Dock = ...
local Styles = {}
Dock.ActionStyles = Styles
local media = "Interface\\AddOns\\ForeverDock\\Media\\"
local art, viewers, hooked = {}, {}, {}
local PaintHover

function Styles.Get(profile, key)
    local value = profile and profile[key]
    if value == "Modern" or value == "Classic" then return value end
    return "Native"
end

local function Accent(t, role)
    Dock.Theme.Color(t, "SetVertexColor", role or "accent", 1, .68, .28, 1)
end

-- Regions only. Never add children to a viewer's layout or intercept its input.
local function Texture(owner,layer)
    return owner:CreateTexture(nil, layer or "OVERLAY", nil, 5)
end

local function Outline(owner, target, bar, layer)
    local set = {}
    local function Part()
        local t = Texture(owner,layer)
        t:Hide()
        set[#set+1] = t
        return t
    end
    if bar then
        -- Fixed end caps keep the bevel from stretching on long bars.
        local left, middle, right = Part(), Part(), Part()
        for _,t in ipairs(set) do t:SetTexture(media.."TimerBevel.tga"); Accent(t, "actionTrim") end
        left:SetTexCoord(0,.0625,0,1)
        right:SetTexCoord(.9375,1,0,1)
        middle:SetTexCoord(.25,.75,0,1)
        left:SetPoint("TOPLEFT",target); left:SetPoint("BOTTOMLEFT",target)
        right:SetPoint("TOPRIGHT",target); right:SetPoint("BOTTOMRIGHT",target)
        middle:SetPoint("TOPLEFT",left,"TOPRIGHT")
        middle:SetPoint("BOTTOMRIGHT",right,"BOTTOMLEFT")
    else
        local t = Part()
        t:SetAllPoints(target)
        t:SetTexture(media.."ActionBevel.tga")
        Accent(t, "actionTrim")
    end
    set.classic = #set
    for _,side in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local t = Part()
        local horizontal = side=="TOP" or side=="BOTTOM"
        t:SetPoint(horizontal and side.."LEFT" or "TOP"..side,target)
        t:SetPoint(horizontal and side.."RIGHT" or "BOTTOM"..side,target)
        if horizontal then t:SetHeight(1) else t:SetWidth(1) end
        local shade = side=="TOP" and .52 or .29
        t:SetColorTexture(shade,shade,shade+.015,1)
    end
    return set
end

function Styles.Border(owner, target, style, bar)
    local set = art[target]
    if not set then
        if style=="Native" then return end
        set = Outline(owner,target,bar)
        art[target] = set
    end
    if bar and style=="Classic" then
        local width = target:GetWidth()
        if issecretvalue and issecretvalue(width) then width = 40 end
        width = math.max(1, math.min(9,width*.22))
        set[1]:SetWidth(width); set[3]:SetWidth(width)
    end
    if set.style==style then return end
    for i,t in ipairs(set) do
        t:SetShown(i<=set.classic and style=="Classic" or i>set.classic and style=="Modern")
    end
    set.style = style
end

-- Only crop the artwork. Keep the button, mask and cooldown at their original size.
local crops = { Classic = .02, Modern = .08 }
local originals = {}
function Styles.Crop(icon, style)
    if not icon or not icon.GetTexCoord then return end
    local inset, original = crops[style], originals[icon]
    if not inset then
        if original then
            icon:SetTexCoord(unpack(original))
            originals[icon] = nil
        end
        return
    end
    if not original then
        original = {icon:GetTexCoord()}
        if #original ~= 8 then return end
        for _, value in ipairs(original) do
            if (issecretvalue and issecretvalue(value)) or type(value) ~= "number" then return end
        end
        -- Leave rotated or skewed atlas artwork alone.
        if original[1] ~= original[3] or original[5] ~= original[7]
            or original[2] ~= original[6] or original[4] ~= original[8] then return end
        originals[icon] = original
    end
    local left, top, right, bottom = original[1], original[2], original[7], original[8]
    local dx, dy = (right-left)*inset, (bottom-top)*inset
    icon:SetTexCoord(left+dx, right-dx, top+dy, bottom-dy)
end

local function ActionShape(style)
    return style=="Modern" and "Interface\\Buttons\\WHITE8X8" or media.."ActionChamfer.tga"
end

function Styles.Icon(button, style)
    if button.fdForm then
        -- Form icons already have a 6% crop in Native. Replace it, never stack it.
        local inset = crops[style] or .06
        button.icon:SetTexCoord(inset, 1-inset, inset, 1-inset)
    else
        Styles.Crop(button.icon, style)
    end
    local native = style=="Native"
    local shape = ActionShape(style)
    button.fdMask:SetTexture(shape,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    button.fdTrim:SetShown(native)
    Styles.Border(button,button,style,false)
    return shape
end

-- The ordinary cooldown can include GCD or the spell's own cooldown.
-- Keep the engine-selected timer and quiet its artwork, without inferring
-- a timer type from restricted values. Charge/LoC and all countdowns remain
-- owned by LAB. Its cast animation changes the swipe's color alpha, so the
-- matte alpha is in the texture itself and survives the cast-completion reset.
local quietFlags = setmetatable({}, {__mode="k"})
local quietFields = {{"GetDrawEdge","SetDrawEdge"}, {"GetDrawBling","SetDrawBling"}}
local function ReadPublicBool(object, getter)
    if not object or type(object[getter])~="function" then return end
    local ok, value = pcall(object[getter],object)
    if ok and not (issecretvalue and issecretvalue(value)) and type(value)=="boolean" then return value end
end
local function QuietDrawFlags(clock, quiet)
    if InCombatLockdown() then return end
    local flags = quietFlags[clock]
    if not quiet and not flags then return end
    for _, field in ipairs(quietFields) do
        local getter, setter = field[1], field[2]
        if type(clock[setter])=="function" then
            local current = ReadPublicBool(clock,getter)
            if quiet and current==true then
                local ok = pcall(clock[setter],clock,false)
                if ok and ReadPublicBool(clock,getter)~=true then
                    flags = flags or {}
                    flags[getter] = true  -- Only restore a flag we could read and disable.
                    quietFlags[clock] = flags
                end
            elseif not quiet and flags and flags[getter] then
                if current==true then
                    flags[getter] = nil
                elseif current==false then
                    local ok = pcall(clock[setter],clock,true)
                    if ok and ReadPublicBool(clock,getter)==true then flags[getter] = nil end
                end
                -- Unknown readback: retain the receipt for the next public refresh.
            end
        end
    end
    if flags and not next(flags) then quietFlags[clock] = nil end
end

function Styles.Button(button, style)
    -- All our action rows and secure class/form buttons use the selected skin.
    -- Row placement must never change the appearance of the same cooldown.
    local quiet = style=="Classic" or style=="Modern"
    local native = not quiet
    local wasQuiet = button.fdQuietCooldown==true
    local styleChanged = (button.fdStyle or "Native")~=style
    if not styleChanged and wasQuiet==quiet then
        if quiet or quietFlags[button.cooldown] then QuietDrawFlags(button.cooldown,quiet) end
        -- Retry only a previously denied cosmetic operation; no work once
        -- the existing engine-owned hover is correct.
        pcall(PaintHover,button,style)
        return
    end
    local shape = ActionShape(style)
    if styleChanged then
        Styles.Icon(button, style)
        -- The CheckButton still owns the active state, including secure page swaps.
        if not button.fdActive then
            button.fdOriginalCheck = button:GetCheckedTexture()
            local line = Texture(button)
            line:SetPoint("BOTTOMLEFT",button,"BOTTOMLEFT",2,1)
            line:SetPoint("BOTTOMRIGHT",button,"BOTTOMRIGHT",-2,1)
            line:SetHeight(1.4)
            button.fdActive = line
        end
        local line = button.fdActive
        Dock.Theme.UnbindColor(line)
        line:SetColorTexture(1,1,1,1)
        line:SetVertexColor(1,1,1,1)
        if style=="Classic" then Accent(line) end
        if native then
            button:SetCheckedTexture(button.fdOriginalCheck)
            line:Hide()
        else
            button:SetCheckedTexture(line)
        end
    end
    -- Honor LAB's suppression of the ordinary wipe during a cast, even if a
    -- setting or row assignment changes while the cast animation is visible.
    local alpha = 1
    if (quiet or wasQuiet) and ReadPublicBool(button.SpellCastAnimFrame,"IsShown") then alpha=0 end
    local clock = button.cooldown
    if quiet then
        clock:SetSwipeTexture(media.."ActionSweepQuiet"..style..".tga",0,0,0,alpha)
    else
        clock:SetSwipeTexture(shape,0,0,0,alpha*(button.fdForm and .7 or .64))
    end
    if wasQuiet~=quiet then
        -- Theme provides ActionPulse on all these buttons. Suppress its
        -- decorative flash only here, including if the draw flag is unreadable.
        clock:SetBlingTexture(media.."ActionPulse.tga",1,1,1,quiet and 0 or 1)
    end
    if quiet or quietFlags[clock] then QuietDrawFlags(clock,quiet) end
    if styleChanged and button.lossOfControlCooldown then button.lossOfControlCooldown:SetSwipeTexture(shape,.17,0,0,.64) end
    button.fdQuietCooldown = quiet or nil
    button.fdStyle = style
    pcall(PaintHover,button,style)
end

-- Track only our own icon regions. AuraContainer owns aura assignment,
-- filtering, duration and hover, including pooled icons initialized in combat.
local auraStyle, auraOwners, formButtons = "Native", {}, {}
local pendingAuras, pendingForms = {}, {}
local ownedAuraClocks = setmetatable({}, {__mode="k"})
local pendingClocks = setmetatable({}, {__mode="k"})
local auraEvents
local secret = issecretvalue or function() return false end
local masks, masked, petArt, auraCrops = {}, {}, {}, {}

local function Try(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, result = pcall(fn, ...)
    return ok and not secret(result) and result ~= false
end

-- LAB's Update() rewrites the template's named HighlightTexture to
-- stock 46x45 or oversized 52x51 at -2.5,+2.5. Do not fight it with a
-- post-update hook. The actual Button highlight slot can own a different
-- region while the template's parentKey still points to the native one.
-- The engine continues to determine when this is drawn on mouseover.
local hovers = setmetatable({}, {__mode="k"})
local function ReadHover(fn,obj)
    if type(fn)~="function" then return end
    local ok,result=pcall(fn,obj)
    if ok and not secret(result) then return result end
end

local function NativeHover(button,current,rec)
    if not rec or not rec.active then return true end
    if current==rec.custom then
        if not Try(button.SetHighlightTexture,button,rec.original,rec.blend)
            or ReadHover(button.GetHighlightTexture,button)~=rec.original then return false end
    end
    -- Don't overwrite a later foreign alpha write, or replace a highlight
    -- slot that another owner changed while our style was active.
    local alpha=ReadHover(rec.original.GetAlpha,rec.original)
    if type(alpha)~="number" then return false end
    if alpha==0 and rec.alpha~=0 then
        if not Try(rec.original.SetAlpha,rec.original,rec.alpha)
            or ReadHover(rec.original.GetAlpha,rec.original)~=rec.alpha then return false end
    end
    if not Try(rec.custom.Hide,rec.custom) then return false end
    rec.active=false
    return true
end

PaintHover=function(button,style)
    if InCombatLockdown() or not button or not button.fdMask or not button.icon
        or type(button.GetHighlightTexture)~="function" or type(button.SetHighlightTexture)~="function" then return false end
    if button.IsForbidden and ReadHover(button.IsForbidden,button)~=false then return false end
    local current=ReadHover(button.GetHighlightTexture,button)
    if not current then return false end
    local rec=hovers[button]
    if style=="Native" then return NativeHover(button,current,rec) end
    if rec and rec.active then
        if current==rec.custom then return true end
        -- A different writer owns the actual hover slot now. Clean up only
        -- our receipt rather than replace that new owner's artwork.
        if not NativeHover(button,current,rec) then return false end
        if current~=rec.original then rec.foreign=true end
        return true
    end
    if rec and rec.foreign and current~=rec.original then return false end
    if button.HighlightTexture and current~=button.HighlightTexture then return false end
    local alpha=ReadHover(current.GetAlpha,current)
    if type(alpha)~="number" or alpha<=0 then return false end
    local blend=ReadHover(current.GetBlendMode,current) or "ADD"
    local hover=rec and rec.custom
    if not hover then
        hover=button:CreateTexture(nil,"HIGHLIGHT")
        hover:Hide()
        hover:SetTexture("Interface\\Buttons\\WHITE8X8")
        hover:SetAllPoints(button.icon)
        hover:SetVertexColor(1,1,1,.20)
        hover:SetBlendMode("ADD")
        -- Reuse the exact existing icon silhouette, not a second mask:
        -- WHITE8X8 (Modern) or ActionChamfer.tga (Classic).
        hover:AddMaskTexture(button.fdMask)
    end
    rec={original=current,alpha=alpha,blend=blend,custom=hover,active=true}
    hovers[button]=rec
    -- Retain the native parentKey/atlas/anchors untouched for LAB updates
    -- and for Native restoration. Alpha avoids relying on hidden-layer
    -- state; engine switching still owns ordinary mouseover semantics.
    if Try(current.SetAlpha,current,0)
        and Try(button.SetHighlightTexture,button,hover,"ADD")
        and ReadHover(button.GetHighlightTexture,button)==hover then return true end
    local live=ReadHover(button.GetHighlightTexture,button)
    if live then NativeHover(button,live,rec) end
    return false
end

local function ReadCoords(icon)
    local ok, coords = pcall(function() return {icon:GetTexCoord()} end)
    if not ok or #coords ~= 8 then return end
    for i=1,8 do
        local v=coords[i]
        if secret(v) or type(v)~="number" or v~=v or math.abs(v)==math.huge then return end
    end
    return coords
end
local function SameCoords(a,b)
    if not a or not b then return false end
    for i=1,8 do if math.abs(a[i]-b[i])>.000001 then return false end end
    return true
end
local function CropAura(icon, style)
    local old=auraCrops[icon]
    if style=="Native" and not old then return true end
    local current=ReadCoords(icon)
    if not current then return false end
    -- Reused icons or another native writer may have reset the coordinates.
    -- Restore only our own last confirmed write, never stale atlas geometry.
    if old and not SameCoords(current,old.applied) then
        auraCrops[icon],old=nil,nil
    end
    if style=="Native" then
        if not old then return true end
        local ok=Try(icon.SetTexCoord,icon,unpack(old.original))
        if ok and SameCoords(ReadCoords(icon),old.original) then
            auraCrops[icon]=nil
            return true
        end
        return false
    end
    local original=old and old.original or current
    if original[1]~=original[3] or original[5]~=original[7]
        or original[2]~=original[6] or original[4]~=original[8] then
        return true -- Do not crop rotated/skewed atlas artwork.
    end
    local inset=crops[style]
    if not inset then return false end
    local left,top,right,bottom=original[1],original[2],original[7],original[8]
    local dx,dy=(right-left)*inset,(bottom-top)*inset
    left,top,right,bottom=left+dx,top+dy,right-dx,bottom-dy
    local desired={left,top,left,bottom,right,top,right,bottom}
    if SameCoords(current,desired) then return true end
    local ok=Try(icon.SetTexCoord,icon,left,right,top,bottom)
    local actual=ReadCoords(icon)
    if SameCoords(actual,desired) then
        auraCrops[icon]={original=original,applied=actual}
    elseif ok and not actual then
        -- Keep a tentative receipt for later readable confirmation; never
        -- write it back over different public native coordinates.
        auraCrops[icon]={original=original,applied=desired}
    end
    return ok and SameCoords(actual,desired)
end

local function TintPetAura(icon)
    local state,set=petArt[icon],art[icon]
    if not state or not set or state.tinted==state.harmful then return true end
    local ok=true
    for i,t in ipairs(set) do
        if i<=set.classic then
            if state.harmful then
                Dock.Theme.UnbindColor(t)
                if not Try(t.SetVertexColor,t,1,.26,.26,1) then ok=false end
            elseif not Try(Accent,t,"actionTrim") then ok=false end
        else
            local shade=i==set.classic+1 and .52 or .29
            local r,g,b=shade,shade,shade+.015
            if state.harmful then r,g,b=i==set.classic+1 and .86 or .64,.15,.15 end
            if not Try(t.SetColorTexture,t,r,g,b,1) then ok=false end
        end
    end
    if ok then state.tinted=state.harmful end
    return ok
end

local function AuraBorder(owner, icon, style)
    local set=art[icon]
    if not set then
        if style=="Native" then return true end
        -- Keep the native OVERLAY dispel border, symbols and stack count
        -- above our decorative rim. Own icon artwork sits below sublevel 5.
        set=Outline(owner,icon,false,"ARTWORK")
        art[icon]=set
    end
    if set.style==style then return style=="Native" or Try(TintPetAura,icon) end
    local ok=true
    for i,t in ipairs(set) do
        if not Try(t.SetShown,t,i<=set.classic and style=="Classic" or i>set.classic and style=="Modern") then ok=false end
    end
    set.style=ok and style or nil
    if ok and style~="Native" then ok=Try(TintPetAura,icon) end
    return ok
end

local function HasMask(icon,mask)
    if not mask or not icon.GetNumMaskTextures or not icon.GetMaskTexture then return end
    local ok,count=pcall(icon.GetNumMaskTextures,icon)
    if not ok or secret(count) or type(count)~="number" or count<0 or count>64 then return end
    for i=1,count do
        local read,value=pcall(icon.GetMaskTexture,icon,i)
        if not read or secret(value) then return end
        if value==mask then return true end
    end
    return false
end

local function PetOriginal(icon, native)
    local state=petArt[icon]
    if not state then return true end
    local has=HasMask(icon,state.mask)
    if has~=nil then state.attached=has end
    if state.attached~=native then
        local setter=native and icon.AddMaskTexture or icon.RemoveMaskTexture
        local ok=Try(setter,icon,state.mask)
        local after=HasMask(icon,state.mask)
        if after==native or (after==nil and ok) then state.attached=native
        else return false end
    end
    return Try(state.border.SetShown,state.border,native)
end

local function AuraMask(owner, icon, classic)
    local has=HasMask(icon,masks[icon])
    if has~=nil then masked[icon]=has and true or nil end
    if not classic then
        if masked[icon] then
            local ok=Try(icon.RemoveMaskTexture,icon,masks[icon])
            local after=HasMask(icon,masks[icon])
            if after==false or (after==nil and ok) then masked[icon]=nil
            else return false end
        end
        return true
    end
    if not masks[icon] then
        local mask=owner:CreateMaskTexture()
        mask:SetTexture(media.."ActionChamfer.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(icon)
        masks[icon]=mask
    end
    if not masked[icon] then
        local ok=Try(icon.AddMaskTexture,icon,masks[icon])
        local after=HasMask(icon,masks[icon])
        if after==true or (after==nil and ok) then masked[icon]=true
        else return false end
    end
    return true
end

local function RestoreAura(icon)
    -- Each part is independent so a denied crop cannot prevent our mask or
    -- border being removed. Failed receipts stay available for safe retry.
    local crop=Try(CropAura,icon,"Native")
    local mask=Try(AuraMask,nil,icon,false)
    local border=Try(AuraBorder,nil,icon,"Native")
    local pet=Try(PetOriginal,icon,true)
    return crop and mask and border and pet
end

local function PaintAura(owner,icon,style)
    if style=="Native" then return RestoreAura(icon) end
    local ok=Try(function()
        return CropAura(icon,style) and PetOriginal(icon,false)
            and AuraBorder(owner,icon,style) and AuraMask(owner,icon,style=="Classic")
    end)
    if not ok then RestoreAura(icon) end
    return ok
end

local function PaintForm(button,style)
    local ok=not InCombatLockdown() and Try(Styles.Button,button,style)
    if not ok and not InCombatLockdown() and style~="Native" then
        -- Button setup is cosmetic. A denied write must not abort secure
        -- form initialization or leave its original checked texture hidden.
        button.fdStyle=style
        Try(Styles.Button,button,"Native")
    end
    pendingForms[button]=not ok and true or nil
end
function Styles.Form(button)
    formButtons[button]=true
    PaintForm(button,auraStyle)
end
function Styles.Aura(owner,icon)
    if secret(icon) or not icon then return end
    auraOwners[icon]=owner or false
    if InCombatLockdown() then
        -- A native AuraContainer may allocate a new pooled icon in combat.
        -- Draw the unmodified icon and let its native clock/hover initialize;
        -- never attempt cosmetic texture creation or mask/crop mutations then.
        if not owner then Try(AuraBorder,nil,icon,"Native") end
        if auraStyle~="Native" or not owner then pendingAuras[icon]=true end
        return
    end
    local ok=PaintAura(owner,icon,owner and auraStyle or "Native")
    pendingAuras[icon]=not ok and true or nil
    if not owner and ok then auraOwners[icon]=nil end
end
function Styles.PetAura(owner,icon,mask,border)
    petArt[icon]={mask=mask,border=border,attached=true,harmful=false}
    Styles.Aura(owner,icon)
end

function Styles.PetAuraHarmful(icon,harmful)
    local state=petArt[icon]
    if not state then return end
    state.harmful=harmful==true
    -- Existing owned artwork only: keep the red harmful-aura cue even
    -- when the original circular border is hidden by the chosen style.
    if auraStyle~="Native" and not Try(TintPetAura,icon) then pendingAuras[icon]=true end
end

-- Only ForeverDock-created aura timers register here. The new timer may be
-- registered by a pool initializer in combat; defer cosmetic writes in that
-- case. Never inspect/set its duration, reverse mode, countdown, or stacks.
local function PaintAuraClock(clock, nativeAlpha, style)
    if InCombatLockdown() then pendingClocks[clock]=style~="Native" or nil; return end
    local quiet=style=="Classic" or style=="Modern"
    local ok=true
    if nativeAlpha and (quiet or clock.fdQuietAuraAlpha) then
        -- This fade belongs to us and its exact original colour is known.
        -- A template-only pet timer has no public colour getter: do not guess.
        ok=Try(clock.SetSwipeColor,clock,0,0,0,quiet and (128/255) or nativeAlpha)
        if ok then clock.fdQuietAuraAlpha=quiet or nil end
    end
    if quiet or quietFlags[clock] then QuietDrawFlags(clock,quiet) end
    pendingClocks[clock]=(not ok or (not quiet and quietFlags[clock])) and true or nil
end
function Styles.AuraClock(clock,nativeAlpha)
    ownedAuraClocks[clock]=nativeAlpha or false
    PaintAuraClock(clock,nativeAlpha,auraStyle)
end

function Styles.RefreshAuras(profile)
    if InCombatLockdown() then return end
    local style=Styles.Get(profile,"auraStyle")
    local changed=style~=auraStyle
    auraStyle=style
    if not auraEvents and (style~="Native" or next(pendingAuras) or next(pendingForms) or next(pendingClocks)) then
        pcall(function()
            local events=CreateFrame("Frame")
            events:SetScript("OnEvent",function()
                if next(pendingAuras) or next(pendingForms) or next(pendingClocks) then Styles.RefreshAuras({auraStyle=auraStyle}) end
            end)
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
            auraEvents=events
        end)
    end
    for clock,alpha in pairs(ownedAuraClocks) do
        if changed or pendingClocks[clock] then PaintAuraClock(clock,alpha,style) end
    end
    for button in pairs(formButtons) do if changed or pendingForms[button] then PaintForm(button,style) end end
    for icon,owner in pairs(auraOwners) do
        if changed or pendingAuras[icon] then Styles.Aura(owner or nil,icon) end
    end
end

-- Only the native player buff/debuff template's own accessible texture
-- regions. Never read aura data, private anchor contents or alter interaction.
local playerIcons, playerStyle, events, queued = {}, "Native"
local function DecoratePlayerRow(frame)
    if not Dock.IsReadableTable(frame) or frame:IsForbidden() then return end
    local container=frame.AuraContainer
    if not Dock.IsReadableTable(container) or container:IsForbidden() then return end
    -- This build exposes auraFrames, including private anchors with frame
    -- rather than texture Icons. Do not discover or modify arbitrary children.
    local buttons=frame.auraFrames
    if not Dock.IsReadableTable(buttons) then return end
    for _,button in ipairs(buttons) do
        pcall(function()
            if not Dock.IsReadableTable(button) or button:IsForbidden() or button:GetParent()~=container then return end
            local anchor=button.isAuraAnchor
            if secret(anchor) or anchor then return end
            local icon=button.Icon
            if not Dock.IsReadableTable(icon) or not icon.GetObjectType or icon:GetObjectType()~="Texture" then return end
            if icon.IsForbidden and icon:IsForbidden() then return end
            playerIcons[icon]=true
            PaintAura(button,icon,playerStyle)
        end)
    end
end
local function UpdatePlayerIcons()
    queued=nil
    if InCombatLockdown() then return end
    if playerStyle=="Native" then
        for icon in pairs(playerIcons) do
            if RestoreAura(icon) then playerIcons[icon]=nil end
        end
        if events and not next(playerIcons) then events:UnregisterAllEvents() end
        return
    end
    pcall(DecoratePlayerRow,BuffFrame)
    pcall(DecoratePlayerRow,DebuffFrame)
end
function Styles.PlayerAuras(style)
    playerStyle=style
    -- Relinquish in combat records Native now; restoration waits for the
    -- next legal update instead of losing the request or retry receipts.
    if InCombatLockdown() then return end
    if style~="Native" or next(playerIcons) then
        pcall(function()
            if not events then
                local watcher=CreateFrame("Frame")
                watcher:SetScript("OnEvent",function()
                    if queued or InCombatLockdown() then return end
                    queued=true
                    C_Timer.After(0,UpdatePlayerIcons)
                end)
                events=watcher
            end
            events:RegisterUnitEvent("UNIT_AURA","player")
            for _,event in ipairs({"PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD","EDIT_MODE_LAYOUTS_UPDATED",
                "WEAPON_ENCHANT_CHANGED","WEAPON_SLOT_CHANGED"}) do events:RegisterEvent(event) end
        end)
    end
    UpdatePlayerIcons()
end

function Styles.Timer(view,style)
    local bar = view.bar
    Styles.Border(bar,bar,style,true)
    local classic = style=="Classic"
    local pip = Texture(bar)
    pip:SetPoint("CENTER",bar:GetStatusBarTexture(),"RIGHT")
    if classic then
        pip:SetTexture(media.."TimerGem.tga")
        Accent(pip)
    else
        pip:SetColorTexture(1,1,1,1)
    end
    return pip
end

-- Stock 1.60.1 Essential/Utility use the *same* Cooldown for GCD, charge,
-- spell and active-aura timing; Tracked Buffs uses it in reverse. Change
-- only the material, once per pooled widget/style. Blizzard can keep tinting
-- it (muted amber for an active seal, dark for a spell cooling down) without
-- a per-spell hook. Its numerals, swipe visibility, charge-only edge, range,
-- completion/availability alerts, and proc/stack indications stay native.
local viewerMats = {}
local stockSwipe = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"
local matWatcher

local function PublicViewer(frame)
    if not Dock.IsReadableTable(frame) then return false end
    return not frame.IsForbidden or ReadPublicBool(frame,"IsForbidden")==false
end

local function ViewerKind(frame)
    if frame==EssentialCooldownViewer and frame.itemTemplate=="CooldownViewerEssentialItemTemplate" then return "spell" end
    if frame==UtilityCooldownViewer and frame.itemTemplate=="CooldownViewerUtilityItemTemplate" then return "spell" end
    if frame==BuffIconCooldownViewer and frame.itemTemplate=="CooldownViewerBuffIconItemTemplate" then return "buff" end
end

local function WriteViewerMaterial(rec, path)
    if InCombatLockdown() or not PublicViewer(rec.item) or not PublicViewer(rec.clock)
        or rec.item.Cooldown~=rec.clock or rec.clock:GetParent()~=rec.item then return false end
    -- No GetSwipeTexture/GetSwipeColor on this client. Only these exact
    -- templates opt in. Their XML sets the original material; native Lua
    -- assigns the current public tint below. Never inspect duration, spell,
    -- charges or aura data. If the tint is inaccessible, leave it alone.
    local color
    if rec.kind=="spell" then
        color=rec.item.cooldownSwipeColor
    else
        color=rec.item:GetCooldownSwipeColor()
    end
    if secret(color) then return false end
    local r,g,b,a
    if color==nil and rec.kind=="spell" then
        r,g,b,a=1,1,1,1 -- never-painted Essential/Utility XML tint
    elseif Dock.IsReadableTable(color) then
        r,g,b,a=color.r,color.g,color.b,color.a
        if secret(r) or secret(g) or secret(b) or secret(a) or type(r)~="number"
            or type(g)~="number" or type(b)~="number" or type(a)~="number" then return false end
    else
        return false
    end
    return Try(rec.clock.SetSwipeTexture,rec.clock,path,r,g,b,a)
end

local function StyleViewerClock(frame,item,kind,style)
    if not kind or not PublicViewer(item) or item:GetParent()~=frame then return end
    local clock=item.Cooldown
    if not PublicViewer(clock) or clock:GetObjectType()~="Cooldown" or clock:GetParent()~=item then return end
    local rec=viewerMats[clock] or {clock=clock,item=item,kind=kind}
    rec.release=nil
    if rec.style~=style and WriteViewerMaterial(rec,media.."ViewerSweepQuiet"..style..".tga") then
        rec.style=style
        viewerMats[clock]=rec
    end
end

-- Layout containers can have extra children installed by other addons.
-- Only the engine pool knows which Cooldowns actually use these templates.
local function StyleViewerPool(frame,kind,style)
    local pool=frame.itemFramePool
    if not Dock.IsReadableTable(pool) or type(pool.EnumerateActive)~="function" then return end
    for item in pool:EnumerateActive() do
        pcall(StyleViewerClock,frame,item,kind,style)
    end
end

local function RestoreViewerMaterials()
    if InCombatLockdown() then return end
    for clock,rec in pairs(viewerMats) do
        if rec.release then
            local ok,restored=pcall(WriteViewerMaterial,rec,stockSwipe)
            if ok and restored then viewerMats[clock]=nil end
        end
    end
    if matWatcher and not next(viewerMats) then matWatcher:UnregisterAllEvents() end
end

local function ReleaseViewerMaterials()
    if not next(viewerMats) then return end
    for _,rec in pairs(viewerMats) do rec.release=true end
    RestoreViewerMaterials()
    if next(viewerMats) then
        -- A profile can relinquish the whole module in combat and unregister
        -- its own listener. Finish only our outstanding restores on regen.
        if not matWatcher then
            matWatcher=CreateFrame("Frame")
            matWatcher:SetScript("OnEvent", RestoreViewerMaterials)
        end
        matWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        matWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
end


function Styles.Viewer(frame,style,bars,refresh)
    if style=="Native" then ReleaseViewerMaterials(); return end
    if InCombatLockdown() or (frame.IsForbidden and frame:IsForbidden()) then return end
    local kind = not bars and ViewerKind(frame)
    if kind then pcall(StyleViewerPool,frame,kind,style) end
    if not hooked[frame] then
        if type(frame.RefreshLayout)=="function" then hooksecurefunc(frame,"RefreshLayout",refresh) end
        frame:HookScript("OnShow",refresh)
        hooked[frame]=true
    end
    for _,item in ipairs({frame:GetChildren()}) do
        if Dock.IsReadableTable(item) and not item:IsForbidden() then
            local region = item.Icon
            if bars then region = item.Bar end
            if Dock.IsReadableTable(region) and region.GetObjectType and not (region.IsForbidden and region:IsForbidden()) then
                local owner = region.CreateTexture and region or item
                Styles.Border(owner,region,style,bars)
                local icon = not bars and (region.GetTexCoord and region or region.Icon)
                viewers[region] = icon or true
                if icon then Styles.Crop(icon, style) end
            end
        end
    end
end

function Styles.ClearViewers()
    ReleaseViewerMaterials()
    for target, icon in pairs(viewers) do
        if icon ~= true then pcall(Styles.Crop, icon, "Native") end
        pcall(Styles.Border,nil,target,"Native")
        viewers[target]=nil
    end
end
