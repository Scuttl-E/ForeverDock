local addon, Dock = ...
-- The native plate owns unit identity, data, mouse input, visibility and pooling.
-- We own individual cosmetic values only, never its root, health data, unit
-- attributes. The opt-in instance controller below is the sole native CVar
-- exception. Release is compare-before-restore.
local N = {}
Dock.Nameplates = N
local secret = issecretvalue or function() return false end
local function weak() return setmetatable({}, {__mode="k"}) end
local tracked, prepared, baseHooks, levels, showing = weak(),weak(),weak(),weak(),weak()
local partHooks, partOwners, lifecycleHooks, fullPrepared = weak(),weak(),weak(),weak()
local active, config, options, watcher, queued, busy = false,nil,{},nil,false,false
local dirt, scan = {}, false
local byUnit=setmetatable({}, {__mode="v"})
local conditional,combatLevels=weak(),weak()
local unpack = unpack or table.unpack
local owners = {"Plater","BetterBlizzPlates","Kui_Nameplates","Kui_Nameplates_Core","TidyPlates_ThreatPlates","TidyPlates","ThreatPlates","NeatPlates","ElvUI","SmartFriendlyNameplates"}
local function publicNumber(x) return not secret(x) and type(x)=="number" and x==x and math.abs(x)<math.huge end
local function unitToken(x) return not secret(x) and type(x)=="string" and x:match("^nameplate%d+$")~=nil end
local function bool(fn,...)
    if type(fn)~="function" then return end
    local ok,x=pcall(fn,...)
    if ok and not secret(x) and (x==nil or type(x)=="boolean") then return x==true end
end
local function allowed(x)
    if secret(x) or not x then return false end
    local ok,v=pcall(function() return bool(x.IsForbidden,x)==false end)
    return ok and v
end
local function safeField(o,k)
    if secret(o) or not o then return end
    local ok,v=pcall(function() return o[k] end)
    if ok and not secret(v) then return v end
end
local function combat() return InCombatLockdown and bool(InCombatLockdown)~=false end
-- Prefer any explicit positive; otherwise fall back to a known public
-- negative. If both facts are unavailable keep the result unknown rather
-- than letting a transient unreadable player state poison the cache.
local function combatState(a,b)
    if a==true or b==true then return true end
    if a==false or b==false then return false end
end
local function playerInCombat()
    return combatState(bool(InCombatLockdown),bool(UnitAffectingCombat,"player"))
end
local function showCombatHealth(unit)
    return combatState(playerInCombat(),bool(UnitAffectingCombat,unit))
end
local function call(obj,key,...)
    local fn=safeField(obj,key)
    if type(fn)=="function" then return pcall(fn,obj,...) end
    return false
end
local function extra(module,fn,...)
    local m=Dock[module]
    if m and type(m[fn])=="function" then
        local ok,result=pcall(m[fn],m,...)
        return ok and not secret(result) and result~=false
    end
    return true
end
local function font(fn,frame,...)
    local m=Dock.Fonts
    if m and type(m[fn])=="function" then
        local ok,result=pcall(m[fn],frame,...)
        return ok and not secret(result) and result~=false
    end
    return true
end
local function notifyLayoutStatus()
    local callback=Dock.Options and Dock.Options.NameplateLayoutStatusChanged
    if type(callback)=="function" then pcall(callback) end
end

function N:Owner()
    local loaded=(C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    for _,name in ipairs(owners) do if bool(loaded,name)==true then return name end end
end
function N:Available()
    local owner=self:Owner()
    if owner then return false,owner.." manages nameplates." end
    if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit then return false,"Native nameplates unavailable." end
    return true
end

-- Native friendly-player names-only preference for dungeon/raid use.
-- An account-wide compare-before-restore receipt survives a Lua reload
-- and cross-character login. The opt-in is a normal profile field.
do
    local key="nameplateShowOnlyNameForFriendlyPlayerUnits"
    local R={status=nil};N.InstanceFriendlyNames=R
    local receiptKey=addon.."NativePreferenceReceipts"
    local profileKey=addon.."Profiles"
    local profile,enabled,initialized,loggingOut,busy,observed=nil,false,false,false,false,nil
    local suspended,failed,worldReady=false,false,false
    local frame=CreateFrame("Frame")
    local function saved(k)
        local data=_G[k]
        if data==nil then data={};_G[k]=data end
        if type(data)=="table" and not secret(data) then return data end
    end
    local knownStore
    local function storage()
        if not C_CVar or type(C_CVar.GetCVarInfo)~="function" then return knownStore end
        local ok,value,_,account,character=pcall(C_CVar.GetCVarInfo,key)
        if not ok or secret(value) or not (value=="0" or value=="1") or secret(account) or secret(character)
            or type(account)~="boolean" or type(character)~="boolean" then return knownStore end
        -- Native server-character preferences have independent baselines.
        knownStore=character and not account and profileKey or receiptKey;return knownStore
    end
    local function receipt()
        local id=storage();local data=id and _G[id]
        return type(data)=="table" and data.friendlyNames=="0" or false
    end
    local function remember(active)
        local id=storage();local data=id and saved(id)
        if not data then return false end
        data.friendlyNames=active and "0" or nil
        return true
    end
    local function yieldEntry(value)
        suspended=value
        local data=saved(profileKey)
        if data then data.instanceFriendlyNamesYield=value and true or nil end
    end
    local function inScope()
        if type(IsInInstance)~="function" then return end
        local ok,inside,kind=pcall(IsInInstance)
        if not ok or secret(inside) or secret(kind) or type(inside)~="boolean" then return end
        if not inside then return false end
        if type(kind)=="string" then return kind=="party" or kind=="raid" end
    end
    local function read()
        if not C_CVar or type(C_CVar.GetCVar)~="function" then return end
        local ok,value=pcall(C_CVar.GetCVar,key)
        if ok and not secret(value) and (value=="0" or value=="1") then return value end
    end
    local function canWrite(current)
        if combat() or current==nil or not C_CVar or type(C_CVar.GetCVarInfo)~="function"
            or type(C_CVar.SetCVar)~="function" then return false end
        if C_Glue and C_Glue.IsOnGlueScreen then
            local ok,glue=pcall(C_Glue.IsOnGlueScreen)
            if not ok or secret(glue) or glue~=false then return false end
        end
        local ok,value,_,_,_,locked,secure,readonly=pcall(C_CVar.GetCVarInfo,key)
        return ok and not secret(value) and value==current and not secret(locked)
            and not secret(secure) and not secret(readonly)
            and locked==false and secure==false and readonly==false
    end
    local function write(current,wanted)
        if not canWrite(current) then return false end
        local ok,result=pcall(C_CVar.SetCVar,key,wanted)
        return ok and not secret(result) and result==true
    end
    local function recover(current)
        if not receipt() then return true,current end
        if current=="0" then remember(false);return true,current end
        if current=="1" and canWrite(current) then
            write(current,"0")
            current=read()
            if current=="0" then remember(false);return true,current end
        end
        return false,current
    end
    local function notify(status)
        local changed=R.status~=status
        R.status=status
        if changed and Dock.Options and Dock.Options.RefreshInstanceNamesOnly then
            pcall(Dock.Options.RefreshInstanceNamesOnly)
        end
    end
    local function siblingLoaded()
        local other=addon:sub(-4)=="Test" and addon:sub(1,-5) or addon.."Test"
        local isLoaded=(C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
        return bool(isLoaded,other)==true
    end
    local function reconcile(event)
        if busy or not initialized then return end
        local accountStore,charStore=_G[receiptKey],_G[profileKey]
        local possibleReceipt=(type(accountStore)=="table" and accountStore.friendlyNames=="0")
            or (type(charStore)=="table" and charStore.friendlyNames=="0")
        if not possibleReceipt and not (profile and profile.instanceFriendlyNamesOnly==true) and not observed and not suspended then notify(nil);return end
        busy=true
        local inside=worldReady and inScope()
        if not worldReady then inside=nil end
        local wanted=worldReady and enabled and profile and profile.instanceFriendlyNamesOnly==true and not loggingOut
        local owner=N:Owner()
        local current=read()
        local status
        local owns=receipt()
        if possibleReceipt and not storage() then
            busy=false;notify("Waiting to recover the previous WoW preference.");return
        end
        -- Stable and Test installations can share one native CVar; neither
        -- controller should guess which installation owns that value.
        if siblingLoaded() then
            if owns and current=="0" then remember(false) end
            busy=false
            notify((possibleReceipt or wanted) and "Another ForeverDock version is loaded. Disable it to use or restore this setting." or nil)
            return
        end
        -- Observe even in combat. A manual/native change from the value we
        -- wrote, or inherited names-only being switched off, ends this entry.
        if wanted and inside==true and current and
            ((owns and current=="0") or (observed=="1" and current=="0")) then
            if owns then remember(false) end
            yieldEntry(true)
        end
        if not wanted or owner or inside==false or current=="0" then observed=nil end
        if inside==false then
            if suspended then yieldEntry(false) end
            failed=false
        end
        if not wanted or owner or inside~=true then
            if not wanted or owner or inside==false then
                local restored;restored,current=recover(current)
                if not restored then status=combat() and "Previous WoW setting will restore after combat."
                    or "Previous WoW setting could not be restored yet." end
            end
            if wanted and not status and owner then status=owner.." controls nameplates."
            elseif wanted and inside==nil and not status then status="Waiting to identify the instance."
            elseif wanted and inside==false and current=="1" and not status then
                status="WoW is already set to names only. Turn that native setting off here for health bars outside instances."
            end
        elseif suspended then
            status="WoW setting changed manually. Paused until you leave the instance or re-enable."
        elseif failed then
            local restored;restored,current=recover(current)
            status=restored and "WoW did not accept this setting. Re-enable to retry."
                or "Previous WoW setting could not be restored yet."
        elseif current=="1" then
            -- Native preference was already names-only, or our write is active.
            observed="1"
            if not owns then status="WoW is already set to names only. Turn that native setting off outside instances for health bars there." end
        elseif current~="0" or not canWrite(current) then
            status=combat() and "Waiting for combat to end." or "WoW setting unavailable or locked."
        elseif remember(true) then
            -- Save the restoration intent BEFORE requesting a native write.
            local accepted=write(current,"1")
            current=read()
            if current=="1" and accepted then observed="1"
            elseif current=="1" or current==nil then
                status="WoW write unconfirmed; previous setting will be restored."
                current=select(2,recover(current))
                failed=true
            else
                remember(false);failed=true
                status="WoW did not accept this setting. Re-enable to retry."
            end
        else
            status="Native preference receipt unavailable."
        end
        busy=false
        notify(status)
    end
    function R:Policy(p,active)
        profile=p or profile;enabled=active==true
        -- Saved slot changes can turn the opt-in off; release owned state.
        local wanted=enabled and p and p.instanceFriendlyNamesOnly==true
        if p and not wanted and not loggingOut and p.instanceFriendlyNamesOnly~=true then
            if suspended then yieldEntry(false) end
            observed=nil;failed=false
        end
        reconcile("policy")
    end
    function R:ExplicitRetry()
        yieldEntry(false);failed=false;observed=nil
    end
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:SetScript("OnEvent",function(_,event,name)
        if event=="PLAYER_LOGIN" then
            initialized=true
            local data=_G[profileKey]
            suspended=type(data)=="table" and data.instanceFriendlyNamesYield==true
            -- Recover any previous login's orphan receipt first, before
            -- acquiring a new lease. Core applies the current profile later.
            for _,e in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","PLAYER_REGEN_ENABLED","ADDON_LOADED","CVAR_UPDATE"}) do
                frame:RegisterEvent(e)
            end
        elseif event=="PLAYER_ENTERING_WORLD" then worldReady=true
        elseif event=="PLAYER_LOGOUT" then loggingOut=true
        elseif event=="CVAR_UPDATE" and (secret(name) or type(name)~="string" or name:lower()~=key:lower()) then return
        end
        local accountStore,charStore=_G[receiptKey],_G[profileKey]
        local possibleReceipt=(type(accountStore)=="table" and accountStore.friendlyNames=="0")
            or (type(charStore)=="table" and charStore.friendlyNames=="0")
        if initialized and (possibleReceipt or (profile and profile.instanceFriendlyNamesOnly==true)
            or observed or suspended) then reconcile(event) end
    end)
end

-- Treat WoW's nil false flags as public negatives; opaque values are never
-- coerced or compared. Self, pets/guardians, vehicles and widget plates are
-- not one of our four ordinary unit categories.
local function publicGuid(unit)
    if not UnitGUID then return end
    local ok,id=pcall(UnitGUID,unit)
    if ok and not secret(id) and type(id)=="string" then return id end
end
local function classify(plate,frame)
    if not allowed(plate) or not allowed(frame) or safeField(plate,"UnitFrame")~=frame then return end
    local got,template=call(plate,"GetUnitFrameTemplate")
    if got and (secret(template) or (type(template)=="string" and template~="NamePlateUnitFrameTemplate")) then return end
    local ok,u=call(plate,"GetUnit")
    if not ok or secret(u) then return end
    if not unitToken(u) then return nil,nil,u==nil and "assignment" or nil end
    local present,current=pcall(C_NamePlate.GetNamePlateForUnit,u,false)
    if not present or secret(current) then return end
    if current~=plate then return nil,nil,"assignment" end
    local fu=frame.unit
    if secret(fu) then return end
    if fu~=nil and fu~=u then return nil,nil,"assignment" end
    local widgets=frame.widgetsOnlyMode
    if secret(widgets) or widgets==true or (UnitNameplateShowsWidgetsOnly and bool(UnitNameplateShowsWidgetsOnly,u)~=false) then return end
    local exists=bool(UnitExists,u)
    if exists==false then return nil,nil,"assignment" end
    if exists~=true or bool(UnitIsMinion,u)~=false
        or bool(UnitIsGameObject,u)==true or bool(UnitIsUnit,u,"vehicle")==true then return end
    local player,friend,hostile=bool(UnitIsPlayer,u),bool(UnitIsFriend,"player",u),bool(UnitCanAttack,"player",u)
    if player==nil or (player and bool(UnitIsUnit,u,"player")~=false) then return end
    if not player and (bool(UnitTreatAsPlayerForDisplay,u)==true or bool(UnitPlayerControlled,u)==true) then return end
    -- Attackable already determines our enemy role; an unavailable friend
    -- query must not override that independent, positive native fact.
    if hostile==true then return player and "enemyPlayer" or "enemyNpc",u end
    if friend==nil and hostile==nil then
        return nil,u,player and "unknownPlayerReaction" or "unknownNpcReaction"
    end
    if friend==true and hostile==false then return player and "friendlyPlayer" or "friendlyNpc",u end
end
function N:RoleFor(plate,frame)
    local ok,role,u,waiting=pcall(classify,plate,frame)
    if ok then return role,u,waiting end
end

-- Captured before our own first change. A native refresh may establish a new
-- baseline (eg class-colour CVar); don't restore the old baseline over it.
local function read(obj,kind)
    if not allowed(obj) then return end
    if kind=="alpha" then
        local ok,v=call(obj,"GetAlpha")
        if ok and publicNumber(v) and v>=0 and v<=1 then return {v} end
    elseif kind=="color" or kind=="vertex" then
        local ok,r,g,b,a=call(obj,kind=="vertex" and "GetVertexColor" or "GetTextColor")
        if ok and publicNumber(r) and publicNumber(g) and publicNumber(b) and not secret(a)
            and (a==nil or publicNumber(a)) then return {r,g,b,a or 1} end
    end
end
local function same(a,b,kind)
    if not a or not b then return false end
    -- The optional fourth component of SetVertexColor can share a region's
    -- alpha with SetAlpha. RGB and the separate opacity option must have
    -- independent receipts, so our own opacity change isn't a foreign tint.
    local n=(kind=="vertex" or kind=="color") and 3 or #a
    if #a<n or #b<n then return false end
    for i=1,n do if math.abs(a[i]-b[i])>.003 then return false end end
    return true
end
local function put(obj,kind,value)
    if not allowed(obj) then return false end
    local method=kind=="alpha" and "SetAlpha" or kind=="vertex" and "SetVertexColor" or "SetTextColor"
    local applied=value
    if kind=="vertex" or kind=="color" then
        local current=read(obj,kind)
        if not current then return false end
        applied={value[1],value[2],value[3],current[4]}
    end
    local ok,result=call(obj,method,unpack(applied))
    ok=ok and not secret(result) and result~=false
    return ok and same(read(obj,kind),value,kind)
end
local function unclaim(rec,key)
    local e=rec.values[key]
    if not e then return true end
    if e.guard and not allowed(e.guard) then return false end
    local current=read(e.obj,e.kind)
    if not current then return false end -- try after restriction clears
    if same(current,e.last,e.kind) and not put(e.obj,e.kind,e.original) then return false end
    rec.values[key]=nil
    return true
end
local function claim(rec,key,obj,kind,wanted,guard)
    local e=rec.values[key]
    if not wanted or not obj then return unclaim(rec,key) end
    if guard and not allowed(guard) then return false end
    if e and (e.obj~=obj or e.kind~=kind or e.guard~=guard) then if not unclaim(rec,key) then return false end;e=nil end
    local v=read(obj,kind)
    if not v then return false end
    if e and not same(v,e.last,kind) then e.original=v end
    if same(v,wanted,kind) then return true end
    if not e then e={obj=obj,kind=kind,original=v,guard=guard};rec.values[key]=e end
    e.last=wanted
    if put(obj,kind,wanted) then return true end
    -- The native call may have written even if readback was denied.
    unclaim(rec,key)
    return false
end

-- Percent is relative to the native region's own alpha, while the
-- native frame still controls the overall distance/range fade. Read the
-- receipt baseline to avoid compounding on later native refreshes.
local function scaledAlpha(rec,key,obj,percent)
    if not obj or percent==100 then return unclaim(rec,key) end
    local current=read(obj,"alpha")
    if not current then return false end
    local prior=rec.values[key]
    local base=prior and prior.obj==obj and prior.kind=="alpha"
        and same(current,prior.last,"alpha") and prior.original or current
    return claim(rec,key,obj,"alpha",{base[1]*percent/100})
end

local function clearLevel(frame)
    local label=levels[frame]
    if not label or not showing[frame] then return true end
    if not allowed(label) or not call(label,"Hide") then return false end
    if bool(safeField(label,"IsShown"),label)~=false then return false end
    call(label,"SetText","")
    showing[frame]=nil
    return true
end
local function classColor(unit)
    if not UnitClass then return end
    local ok,_,class=pcall(UnitClass,unit)
    if not ok or secret(class) or type(class)~="string" then return end
    local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and not secret(c) and publicNumber(c.r) and publicNumber(c.g) and publicNumber(c.b) then return {c.r,c.g,c.b} end
end
local function nameColor(mode,role,unit)
    if mode=="green" or (mode=="auto" and role=="friendlyNpc") then return {0,1,0} end
    if mode=="class" and (role=="friendlyPlayer" or role=="enemyPlayer") then return classColor(unit) end
    if mode=="reaction" and UnitReaction then
        local ok,i=pcall(UnitReaction,unit,"player")
        local c=ok and publicNumber(i) and FACTION_BAR_COLORS and FACTION_BAR_COLORS[i]
        if c and not secret(c) and publicNumber(c.r) and publicNumber(c.g) and publicNumber(c.b) then return {c.r,c.g,c.b} end
    end
end
-- Blizzard's CompactUnitFrame_UpdateName uses SetVertexColor for hover,
-- class, selection and default colour, not SetTextColor. Own that exact
-- channel when exposed; never fight the engine through a second text tint.
local function applyNameCosmetics(rec,name,cfg,nativeVertexWritten)
    if not allowed(name) or bool(safeField(name,"IsShown"),name)~=true then
        unclaim(rec,"nameColor");unclaim(rec,"nameOpacity")
        return
    end
    local kind=type(safeField(name,"GetVertexColor"))=="function"
        and type(safeField(name,"SetVertexColor"))=="function" and "vertex" or "color"
    -- The stock routine has *just* written this vertex channel. That wins
    -- even if its new RGB happens to equal our previous requested RGB or
    -- is now inaccessible. Reclaim only if actually different and public.
    local old=rec.values.nameColor
    if nativeVertexWritten and kind=="vertex" and old and old.obj==name and old.kind==kind then
        rec.values.nameColor=nil
    end
    claim(rec,"nameColor",name,kind,nameColor(cfg.nameColor,rec.role,rec.unit))
    claim(rec,"nameOpacity",name,"alpha",cfg.nameOpacity~=100 and {cfg.nameOpacity/100} or nil)
end

-- Hide only the two ordinary native aura list visuals, not the parent.
-- The native crowd-control/loss-of-control/private indicators, aura filtering,
-- counters, duration updates and input/tooltips remain under WoW's control.
-- Reconcile the three independent visibility receipts even if another
-- holder is unreadable. A failed release follows the physical frame, not
-- the old friendly unit. Never invent an alpha for an unowned holder.
local function applyIndicators(rec,frame,cfg)
    local auras=safeField(frame,"AurasFrame")
    local hide=cfg.auraVisibility=="hide" and allowed(auras)
    local function aura(key,field)
        local holder=hide and safeField(auras,field)
        if holder and allowed(holder) then return claim(rec,key,holder,"alpha",{0},auras) end
        return unclaim(rec,key)
    end
    local buffs=aura("buffVisibility","BuffListFrame")
    local debuffs=aura("debuffVisibility","DebuffListFrame")
    local style=Dock.NameplateStyle
    local hideRank=cfg.rank=="hide" and style and style.RankFor and style:RankFor(frame)
    local rank=claim(rec,"rank",safeField(frame,"ClassificationFrame"),"alpha",hideRank and {0} or nil)
    rec.indicatorsPending=not buffs or not debuffs or not rank
end

-- An existing label can have restricted anchor dimensions; a single hidden
-- addon-owned measurement FontString uses the same font on UIParent. It
-- measures our public level glyphs and, for Adaptive alignment or aura
-- clearance, public native names. Never pass opaque native text, nor retain
-- a unit name between measurements.
local measureHost,measureGlyph,lastMeasureKey,lastMeasureWidth
local function accepted(o,key,...)
    local ok,v=call(o,key,...)
    return ok and not secret(v) and v~=false
end
local function glyphWidth(label,anyLength)
    if not allowed(label) then return end
    for _,method in ipairs({"GetUnboundedStringWidth","GetStringWidth"}) do
        local ok,width=call(label,method)
        if ok and publicNumber(width) and width>0 and (anyLength or width<1000) then return width end
    end
end
local function privateMeasurementGlyph()
    if not measureGlyph and not combat() and CreateFrame and allowed(UIParent) then
        local ok,host=pcall(CreateFrame,"Frame",nil,UIParent)
        if ok and allowed(host) and accepted(host,"Hide") then
            local made,label=call(host,"CreateFontString",nil,"OVERLAY")
            if made and allowed(label) and accepted(label,"Hide") then
                measureHost,measureGlyph=host,label
            end
        end
    end
    return measureGlyph
end
local function setLevelText(label,p)
    return accepted(label,"SetFont",p.face,p.size,p.flags) and accepted(label,"SetText",p.text)
end
local function measureLevel(frame,p)
    -- The inline atlas explicitly specifies the public pixel width of the
    -- skull; never count markup characters as digits.
    if p.skull then return p.iconSize end
    local label=levels[frame]
    if allowed(label) and setLevelText(label,p) then
        p.preparedLabel=label
        local width=glyphWidth(label)
        if width then return width end
    end
    local key=p.face.."|"..p.size.."|"..p.flags.."|"..p.text
    if key==lastMeasureKey and lastMeasureWidth then return lastMeasureWidth end
    local scratch=privateMeasurementGlyph()
    if allowed(scratch) and setLevelText(scratch,p) then
        local width=glyphWidth(scratch)
        if width then lastMeasureKey,lastMeasureWidth=key,width;return width end
    end
    -- Public numeric fallback only. The live client normally supports the
    -- independent measurement FontString even if the plate is restricted.
    return #p.text*p.size*.64
end
-- Prefer the original glyph's own unbounded measurement when public. A
-- scratch measurement is an estimate only: copy the actual public text
-- format (including native smooth scaling), and never retain unit text.
local function measureName(name)
    if not allowed(name) then return end
    local ok,actual=call(name,"GetUnboundedStringWidth")
    if ok and publicNumber(actual) and actual>0 then return actual end
    local got,text=call(name,"GetText")
    if got and not secret(text) and type(text)=="string" and text~="" then
        local f,face,h,flags=call(name,"GetFont")
        if f and not secret(face) and type(face)=="string" and publicNumber(h) and h>0
            and not secret(flags) and (flags==nil or type(flags)=="string") then
            local scratch=privateMeasurementGlyph()
            if allowed(scratch) and accepted(scratch,"SetFont",face,h,flags or "") then
                -- Restore the reusable private glyph's properties afterwards:
                -- the same glyph also measures the independent level numbers.
                local restore={}
                for _,pair in ipairs({{"GetTextScale","SetTextScale"},
                    {"GetSpacing","SetSpacing"},{"GetSmoothScaling","SetSmoothScaling"}}) do
                    local ng,v=call(name,pair[1]);local sg,old=call(scratch,pair[1])
                    local function public(x) return publicNumber(x) or not secret(x) and type(x)=="boolean" end
                    if ng and sg and public(v) and public(old) and v~=old then
                        if accepted(scratch,pair[2],v) then restore[#restore+1]={pair[2],old} end
                    end
                end
                local copied=accepted(scratch,"SetText",text)
                local width=copied and glyphWidth(scratch,true)
                accepted(scratch,"SetText","")
                for i=#restore,1,-1 do accepted(scratch,restore[i][1],restore[i][2]) end
                if width then return width end
            end
        end
    end
    -- Unknown widths intentionally stay unknown and align to the centre.
end
local function prepareLevel(frame,name,unit)
    local levelFn=UnitEffectiveLevel or UnitLevel
    if not levelFn or bool(safeField(name,"IsShown"),name)~=true or (combat() and not levels[frame]) then
        return nil,"Native inline label unavailable"
    end
    local ok,n=pcall(levelFn,unit)
    if not ok or not publicNumber(n) then
        return nil,"Native level value unavailable",ok and not secret(n) and n==nil
    end
    -- Camelot's native PlayerLevelDiffFrame shows a skull for any effective
    -- level <= 0. "worldboss" is rank, not an instruction to hide a number.
    local skull=n<=0
    local f,face,h,flags=call(name,"GetFont")
    if not f or secret(face) or secret(h) or secret(flags) then return nil,"Native name font unavailable" end
    if type(face)~="string" or not publicNumber(h) or h<=0 or flags~=nil and type(flags)~="string" then
        return nil,"Native name font unavailable",face==nil or h==nil
    end
    local a=read(name,"alpha")
    if not a then return nil,"Native name opacity unavailable" end
    local p={n=n,skull=skull,face=face,size=math.max(8,h-1),flags=flags or "",alpha=a[1],text=tostring(n)}
    if skull then
        p.iconSize=math.max(16,math.floor(h*1.8+.5))
        p.text="|A:ui-hud-nameplates-levelindicator-skull:"..p.iconSize..":"..p.iconSize.."|a"
    end
    p.suffix=math.floor((measureLevel(frame,p)+3)*100+.5)/100
    return p
end

-- Keep the native name as the original FontString (including realm/quest/
-- class and C++ hit anchors). A noninteractive sibling label hugs its visible
-- text; avoid reading, appending or measuring a restricted name in Lua.
local function inline(frame,name,unit,p)
    if not p then return false end
    local n,skull=p.n,p.skull
    local layout=Dock.NameplateLayout
    if layout and type(layout.IsInlineAvailable)=="function" and bool(layout.IsInlineAvailable,layout,frame)~=true then return false end
    local intrinsic,metrics=false,nil
    if layout and type(layout.GetInlineMetrics)=="function" then
        local ok,value=pcall(layout.GetInlineMetrics,layout,frame)
        if ok and not secret(value) and type(value)=="table" then
            -- An actual accepted single-anchor, intrinsic-width native
            -- FontString has its rendered text ending at its right edge.
            -- Let the engine position the level beside that edge; neither
            -- the name itself nor its (possibly secret) width is needed.
            intrinsic=not secret(value.intrinsic) and value.intrinsic==true
            if not secret(value.reserved) and value.reserved==true
                and publicNumber(value.width) and value.width>0
                and not secret(value.align) then metrics=value end
        end
    end
    local dx,anchor=3,"RIGHT"
    if not intrinsic then
        -- Stock native/name-only layouts retain their own anchors. Attach
        -- to the visible name text only when the old native measurements
        -- are public. No synthetic truncation or name rewriting.
        local g,width=call(name,"GetStringWidth")
        local b,box=call(name,"GetWidth")
        local j,justify=call(name,"GetJustifyH")
        if not b or not publicNumber(box) or box<=0 then box=metrics and metrics.width or nil end
        if not j or secret(justify) or (justify~="LEFT" and justify~="CENTER" and justify~="RIGHT") then
            justify=metrics and metrics.align or nil
        end
        local readableWidth=g and publicNumber(width)
        if readableWidth and width<=0 then return false end
        if (not readableWidth or not box or not justify) and not metrics then return false end
        if readableWidth and box and justify then
            dx=math.min(box,width)
            anchor=justify=="LEFT" and "LEFT" or justify=="RIGHT" and "RIGHT" or "CENTER"
            dx=anchor=="LEFT" and dx+3 or anchor=="RIGHT" and 3 or dx/2+3
        end
    end
    local l=levels[frame]
    if not l then
        if combat() then return false end
        local made,v=call(frame,"CreateFontString",nil,"OVERLAY")
        if not made or not allowed(v) then return false end
        l=v;levels[frame]=l;showing[frame]=true -- freshly allocated FontStrings may start shown
    end
    if p.preparedLabel~=l and not setLevelText(l,p) then return false end
    local sh,r,gc,bl,sa=call(name,"GetShadowColor")
    local so,x,y=call(name,"GetShadowOffset")
    if sh and so and publicNumber(r) and publicNumber(gc) and publicNumber(bl) and publicNumber(sa) and publicNumber(x) and publicNumber(y) then
        call(l,"SetShadowColor",r,gc,bl,sa); call(l,"SetShadowOffset",x,y)
    else
        call(l,"SetShadowOffset",0,0)
    end
    local color
    if not skull then
        if bool(UnitCanAttack,"player",unit)==false then color=UNIT_LEVEL_NON_ATTACKABLE end
        if not color and GetQuestDifficultyColor then
            local usable,difficulty=pcall(GetQuestDifficultyColor,n)
            if usable and not secret(difficulty) then color=difficulty end
        end
    end
    if not secret(color) and type(color)=="table" and publicNumber(color.r) and publicNumber(color.g) and publicNumber(color.b) then
        call(l,"SetTextColor",color.r,color.g,color.b,1)
    else call(l,"SetTextColor",1,.85,.53,1) end
    showing[frame]=true
    if not accepted(l,"ClearAllPoints") or not accepted(l,"SetPoint","LEFT",name,anchor,dx,0) or
        not accepted(l,"SetAlpha",p.alpha) or not accepted(l,"Show") then return false end
    return bool(safeField(l,"IsShown"),l)==true
end
-- Cosmetic service markers only. Never change the native soft target or hit area.
local serviceIcons=weak()
local serviceDB,serviceCache=nil,{}
local services={
    {"FLIGHT_MASTER","FlightMaster"},{"REPAIR","Repair"},{"INNKEEPER","Innkeeper"},
    {"BANKER","Banker"},{"AUCTIONEER","Auctioneer"},{"STABLEMASTER","StableMaster"},
    {"TRAINER","Profession"},{"BATTLEMASTER","BattleMaster"},{"BARBER","Barber"},
    {"TRANSMOGRIFIER","Transmogrifier"},{"SPIRIT_HEALER","SpiritHealer"},
    {"VENDOR","Interface\\Icons\\INV_Misc_Bag_10"},
}
local titles={
    ["Gryphon Master"]="FlightMaster",["Wind Rider Master"]="FlightMaster",
    ["Hippogryph Master"]="FlightMaster",["Bat Handler"]="FlightMaster",
    ["Flight Master"]="FlightMaster",["Stable Master"]="StableMaster",
    Innkeeper="Innkeeper",Banker="Banker",Auctioneer="Auctioneer",Repair="Repair",
    Vendor="Interface\\Icons\\INV_Misc_Bag_10",Merchant="Interface\\Icons\\INV_Misc_Bag_10",
}
local function serviceFor(rec)
    local guid=UnitGUID(rec.unit)
    if secret(guid) or type(guid)~="string" then return end
    local id=tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-") or "")
    if not id then return end
    if serviceDB==nil and type(GetLibQuestieDB)=="function" then
        serviceDB=GetLibQuestieDB(8,addon) or false
    end
    if serviceDB then
        if serviceCache[id]~=nil then return serviceCache[id] end
        local flags=serviceDB.Npc.Get(id,"npcFlags")
        if secret(flags) then return end
        if flags==nil then
            local sub=serviceDB.Npc.Get(id,"subName")
            if not secret(sub) and type(sub)=="string" then
                serviceCache[id]=titles[sub] or false
                return serviceCache[id]
            end
            return
        end
        if not publicNumber(flags) then return end
        local masks=serviceDB.Enum.npcFlags
        for _,entry in ipairs(services) do
            local mask=masks[entry[1]]
            if mask and bit.band(flags,mask)~=0 then
                serviceCache[id]=entry[2]
                return entry[2]
            end
        end
        serviceCache[id]=false
        return
    end
    -- Without the optional database, accept exact public English subtitles
    -- only. Read once per assignment, without opening or modifying a tooltip.
    if rec.serviceGuid==guid then return rec.serviceTitle end
    if not combat() and C_TooltipInfo and C_TooltipInfo.GetUnit then
        rec.serviceGuid,rec.serviceTitle=guid,nil
        local data=C_TooltipInfo.GetUnit(rec.unit)
        local line=safeField(safeField(data,"lines"),2)
        local title=safeField(line,"leftText")
        if type(title)=="string" then rec.serviceTitle=titles[title] end
        return rec.serviceTitle
    end
end
local function serviceMarker(frame,rec,name,visible)
    local icon=serviceIcons[frame]
    if icon then icon:Hide() end
    if not visible or not config or config.npcServiceIcons~=true or
        (rec.role~="friendlyNpc" and rec.role~="enemyNpc") then return end
    local asset=serviceFor(rec)
    if not asset then return end
    if not icon then
        if combat() then return end
        icon=frame:CreateTexture(nil,"OVERLAY",nil,6)
        serviceIcons[frame]=icon
        icon:Hide()
        icon:SetSize(20,20)
    end
    if not asset:find("\\",1,true) then asset="Interface\\Minimap\\Tracking\\"..asset end
    if icon:SetTexture(asset)==false then return end
    local dx=0
    local _,align=call(name,"GetJustifyH")
    if not secret(align) and (align=="LEFT" or align=="RIGHT") then
        local _,box=call(name,"GetWidth")
        local _,width=call(name,"GetStringWidth")
        if publicNumber(box) and publicNumber(width) then
            dx=math.max(0,box-width)/2*(align=="LEFT" and -1 or 1)
        end
    end
    icon:ClearAllPoints()
    icon:SetPoint("BOTTOM",name,"TOP",dx,3)
    icon:Show()
    return true
end

local function restore(frame,handoff)
    local rec=tracked[frame]
    if not rec then return true end
    -- A native frame that became forbidden cannot be touched through an
    -- otherwise-readable child. Keep our receipt and retry on a safe event.
    if not allowed(frame) then rec.pending=true;return false end
    local plate=rec.plate
    local got,parent=call(frame,"GetParent")
    if got and not secret(parent) and parent and parent~=plate then
        -- A pooled unit frame may have already acquired a new native plate.
        -- Verify ownership through the actual current parent rather than
        -- indefinitely defer behind an inaccessible former plate.
        if not allowed(parent) or safeField(parent,"UnitFrame")~=frame then rec.pending=true;return false end
        plate=parent
    elseif got and secret(parent) then rec.pending=true;return false end
    if not allowed(plate) then rec.pending=true;return false end
    local done=clearLevel(frame)
    if serviceIcons[frame] and not call(serviceIcons[frame],"Hide") then done=false end
    if not extra("NameplateStyle","Restore",plate,frame) then done=false end
    -- Fonts retain their own pending receipts and retry before applying.
    font("RestoreNameplateFonts",frame)
    -- Failed property receipts hold only native baselines, never unit data.
    -- Reconcile them independently on the next claim or release.
    for k in pairs(rec.values) do
        if not unclaim(rec,k) and not handoff then done=false end
    end
    conditional[frame]=nil
    if done then
        combatLevels[frame]=nil
        if byUnit[rec.unit]==frame then byUnit[rec.unit]=nil end
        tracked[frame]=nil
    else rec.pending=true end
    return done
end
local function effective(role)
    if not options[role] then options[role]=Dock.NameplateSettings:Resolved(config,role) end
    return options[role]
end
local function sameAssignment(frame,plate,role,unit)
    local r=tracked[frame]
    if not r or r.pending or not r.visualContinuity or not lifecycleHooks[frame] or
        r.plate~=plate or r.role~=role or r.unit~=unit or not allowed(plate) or not allowed(frame) then return false end
    -- This is visual-only continuity, never license to reuse unit data.
    -- Exact native association and observed Set/Clear lifecycle are public;
    -- a GUID unavailable specifically in combat need not destroy static art.
    local got,parent=call(frame,"GetParent")
    local uok,actual=call(plate,"GetUnit")
    local mapped,current=pcall(C_NamePlate.GetNamePlateForUnit,unit,false)
    if not got or secret(parent) or parent~=plate or not uok or secret(actual) or actual~=unit
        or safeField(frame,"unit")~=unit or safeField(plate,"UnitFrame")~=frame
        or not mapped or secret(current) or current~=plate then return false end
    local known,widgets=pcall(function() return frame.widgetsOnlyMode end)
    if not known or secret(widgets) or widgets or
        (UnitNameplateShowsWidgetsOnly and bool(UnitNameplateShowsWidgetsOnly,unit)~=false) then return false end
    local id=publicGuid(unit)
    return not (r.guid and id and r.guid~=id)
end
local function nameWidth(name)
    if not allowed(name) or bool(safeField(name,"IsShown"),name)~=true then return end
    local ok,w=call(name,"GetUnboundedStringWidth")
    local natural=ok and publicNumber(w) and w>0 and w or nil
    ok,w=call(name,"GetStringWidth")
    return natural,ok and publicNumber(w) and w or nil
end
local validateCombatLevel
local function refreshLevel(frame,rec,repeatPaint)
    -- If the combat-entry label was removed while native readback was
    -- opaque, retain its receipts and retry only on an actual callback.
    if rec.levelRestorePending and not rec.suppressLevel then
        local a=unclaim(rec,"level")
        local b=unclaim(rec,"classicLevel")
        rec.levelRestorePending=not a or not b
    end
    if rec.suppressLevel then
        rec.levelRestorePending=nil
        claim(rec,"level",safeField(frame,"PlayerLevelDiffFrame"),"alpha",{0})
        claim(rec,"classicLevel",safeField(frame,"LevelFrame"),"alpha",{0})
    elseif not repeatPaint and rec.expectsArt and rec.policy.level=="auto" then
        extra("NameplateStyle","FirstLevel",rec.plate,frame,rec.role,rec.policy,rec.unit)
    end
end
local function applyHealthVisibility(frame,rec,canSeeName,fighting)
    local cfg=rec.policy
    -- A new plate with no affirmative combat fact starts hidden under
    -- this policy, as before. An existing plate retains its last effective
    -- presentation only if neither player nor unit state is public.
    if fighting==nil then fighting=rec.fighting end
    if fighting==nil then fighting=false end
    rec.fighting=fighting
    local container,selection=safeField(frame,"HealthBarsContainer"),safeField(frame,"selectionHighlight")
    local hidePolicy=cfg.health=="hide" or (cfg.health=="combat" and not fighting)
    local hide=hidePolicy and canSeeName and allowed(container) and allowed(safeField(container,"healthBar"))
    local opacity=publicNumber(cfg.healthOpacity) and math.max(0,math.min(100,cfg.healthOpacity)) or 100
    local healthOK=scaledAlpha(rec,"health",container,hide and 0 or opacity)
    local hid=healthOK and hide
    -- This native additive fill is a sibling that ignores parent alpha.
    -- Scale it too, but keep its native hover/target visibility & tint.
    local selectionOK=scaledAlpha(rec,"selection",selection,hid and 0 or opacity)
    rec.alphaPending=not healthOK or not selectionOK
    -- Zero opacity is a visual choice, not a native Hide mode: preserve
    -- the same click area, native level semantics, name, cast and auras.
    local nativeAvailable=bool(safeField(frame,"IsShowOnlyName"),frame)~=true
    if container and bool(safeField(container,"IsShown"),container)==false then nativeAvailable=false end
    local visible=not hid and nativeAvailable
    -- Conditional combat visibility is alpha-only. Prepare the genuine
    -- native health layout and its art even while hidden out of combat,
    -- so protected geometry and private textures need no new work when
    -- combat starts. Keep actual visibility for Auto level suppression.
    local hasHealth=allowed(container) and allowed(safeField(container,"healthBar"))
    local styleVisible=nativeAvailable and (visible or (cfg.health=="combat" and hasHealth))
    rec.expectsArt=styleVisible and hasHealth and cfg.style~="native"
    rec.intentionalNative=cfg.style=="native" or (hid and cfg.health=="hide")
    rec.visible,rec.styleVisible=visible,styleVisible
    return visible,styleVisible
end

local function bossMarkerAtlas(frame)
    local rank=safeField(frame,"ClassificationFrame")
    local icon=safeField(rank,"classificationIndicator")
    if not allowed(rank) or not allowed(icon) or bool(safeField(rank,"IsShown"),rank)~=true
        or bool(safeField(icon,"IsShown"),icon)~=true then return end
    local markerAlpha,glyphAlpha=read(rank,"alpha"),read(icon,"alpha")
    if not markerAlpha or not glyphAlpha or markerAlpha[1]<=0 or glyphAlpha[1]<=0 then return end
    local ok,atlas=call(icon,"GetAtlas")
    if ok and not secret(atlas) and type(atlas)=="string" then return atlas end
end
local function rememberCombatLevel(frame,rec)
    -- Only current dynamic suppression, never ordinary hidden/auto badges.
    combatLevels[frame]=(rec.bossAsRank or showing[frame] or
        (rec.policy.level=="inline" and rec.suppressLevel)) and rec or nil
end
local function apply(plate,frame,role,unit,immediate)
    local old=tracked[frame]
    -- A public GUID change also ends ownership if a pool event was missed.
    local id=old and old.guid and publicGuid(unit)
    local receipts
    if old and ((id and id~=old.guid) or old.plate~=plate or old.role~=role or old.unit~=unit or old.pending or old.visualContinuity==false) then
        receipts=old.values
        if not restore(frame,true) then
            extra("NameplateStyle","HealthNote","previous assignment pending");return
        end
        old=nil
    end
    local rec=old or {plate=plate,role=role,unit=unit,values=receipts or {}}
    -- This public identity is only a guard against reusing an old skin for
    -- another occupant. Never use it to infer a secret faction or level.
    if not old then
        rec.guid=publicGuid(unit)
        rec.visualContinuity=true
    end
    tracked[frame]=rec
    byUnit[unit]=frame
    local cfg=effective(role);rec.policy=cfg
    conditional[frame]=cfg.health=="combat" or nil
    local name=safeField(frame,"name")
    local canSeeName=allowed(name) and bool(safeField(name,"IsShown"),name)==true
    local visible,styleVisible=applyHealthVisibility(frame,rec,canSeeName,cfg.health=="combat" and showCombatHealth(unit))
    -- First paint runs inside the native callback, before the queued
    -- geometry, font measurement, aura placement and badge pass.
    if immediate then
        if not old or rec.indicatorsPending then applyIndicators(rec,frame,cfg) end
        local cosmetics={style=cfg.style,rank=cfg.rank,
            _fdReuse=rec.painted,_fdVisualOnly=combat(),
            _fdConfirmAssignment=old and sameAssignment or nil}
        rec.painted=extra("NameplateStyle","EnsureHealth",plate,frame,role,cosmetics,unit,styleVisible)
        -- Reserve the native badge only while a readable inline replacement
        -- awaits its first layout. The full pass releases both claims if
        -- the inline glyph cannot be placed. Never guess in combat.
        local suppress=cfg.level=="hide" or (cfg.level=="auto" and not visible)
        if cfg.level=="inline" and canSeeName then
            suppress=showing[frame]==true
            if not suppress and not rec.laidOut and not combat() then
                local ok,value=pcall(UnitEffectiveLevel or UnitLevel,unit)
                suppress=ok and publicNumber(value)
            end
        end
        rec.suppressLevel=suppress
        rememberCombatLevel(frame,rec)
        refreshLevel(frame,rec,cosmetics._fdReuse)
        applyNameCosmetics(rec,name,cfg)
        return
    end
    font("ApplyNameplateFonts",frame,cfg,styleVisible)
    applyNameCosmetics(rec,name,cfg)
    applyIndicators(rec,frame,cfg)
    -- The suffix is transient render geometry, not a saved preference.
    -- Compute before styling so name + level align as a single group.
    -- A newly acquired combat plate gets cosmetics immediately, but no
    -- native layout or inline-label geometry until a normal safe refresh.
    local visualOnly=combat() and not fullPrepared[frame]
    -- Rank and level are distinct native channels. A confirmed custom
    -- World Boss's left classification skull can replace a duplicate
    -- unknown-level skull, but never an actual numeric level. Preserve
    -- native/hidden/denied-marker level behaviour.
    local style=Dock.NameplateStyle
    local bossAsRank=false
    if style and type(style.PrepareBossRank)=="function" then
        local ok,shown=pcall(style.PrepareBossRank,style,plate,frame,role,cfg,unit)
        if ok and not secret(shown) and shown==true and cfg.level~="hide" then
            local levelFn=UnitEffectiveLevel or UnitLevel
            if levelFn then
                local got,n=pcall(levelFn,unit)
                if got and publicNumber(n) and n<=0 then
                    local a=claim(rec,"level",safeField(frame,"PlayerLevelDiffFrame"),"alpha",{0})
                    local b=claim(rec,"classicLevel",safeField(frame,"LevelFrame"),"alpha",{0})
                    if a and b then bossAsRank=true
                    else
                        -- Losing native level difficulty information is
                        -- worse than keeping the stock left rank and skull.
                        if type(style.ReleaseBossRank)=="function" then pcall(style.ReleaseBossRank,style,plate,frame) end
                        unclaim(rec,"level");unclaim(rec,"classicLevel")
                    end
                end
            end
        end
    end
    local presentation,fallback,retry
    if cfg.level=="inline" and not visualOnly and not bossAsRank then
        if canSeeName then presentation,fallback,retry=prepareLevel(frame,name,unit)
        elseif allowed(name) and bool(safeField(name,"IsShown"),name)==false then retry=true end
    end
    local rendered={}
    for k,v in pairs(cfg) do rendered[k]=v end
    if bossAsRank then rendered.level="hide" end
    -- Production defers ordinary aura anchors until the actual inline
    -- label and level visibility have settled, including rollback paths.
    rendered._fdFinalizeAuras=true
    rendered._fdVisualOnly=visualOnly
    if visualOnly then rendered._fdLayoutDeferred=true end
    rendered._fdConfirmAssignment=old and sameAssignment or nil
    if config.npcServiceIcons or serviceIcons[frame] then
        local ok,marked=pcall(serviceMarker,frame,rec,name,canSeeName)
        if ok and marked and Dock.NameplateLayout then
            -- Leave room for the marker only in overhead aura lanes.
            local layout=Dock.NameplateLayout
            local positions=layout.GetAuraPositions(rendered)
            for _,kind in ipairs({"buff","debuff"}) do
                if layout.AuraDirection(positions[kind],kind)=="above" then
                    local _,y=layout.GetAuraOffset(cfg,kind)
                    rendered[cfg.auraMode=="separate" and kind.."Y" or "auraY"]=math.min(64,y+23)
                end
            end
        end
    end
    local adaptive=cfg.nameAlign=="adaptive"
    local auras=safeField(frame,"AurasFrame")
    -- Native aura layout can also place ordinary buffs to the side. Allow
    -- clearance against the whole rendered name regardless of alignment.
    -- Prepare even a temporarily empty list while geometry is still writable.
    local needsAuraClearance=cfg.auraVisibility~="hide" and allowed(auras)
        and (allowed(safeField(auras,"BuffListFrame")) or allowed(safeField(auras,"DebuffListFrame")))
    local measure=adaptive or needsAuraClearance
    if cfg.level=="inline" then
        rendered.inlineSuffixWidth=presentation and presentation.suffix or 0
        rendered.inlineRenderedHeight=presentation and (presentation.skull and presentation.iconSize or presentation.size) or 0
    end
    if measure and canSeeName then rendered.nameRenderedWidth=measureName(name) end
    rendered._fdReuse=rec.painted
    rec.painted=nil
    rec.laidOut=true
    local styleOK=extra("NameplateStyle","Apply",plate,frame,role,rendered,unit,styleVisible)
    if not styleOK then extra("NameplateLayout","NativeApplyFailed",frame,role,cfg) end
    local added=styleOK and not rendered._fdLayoutDeferred and presentation and inline(frame,name,unit,presentation)
    if presentation and not added then
        fallback="Inline level placement unavailable"
        retry=styleOK and bool(safeField(plate,"CanChangeHitTestPoints"),plate)~=nil
    end
    -- Only keep an inline label if both present native level regions can
    -- actually be suppressed. A denied write must not duplicate the number
    -- or skull, and unreadable levels use the engine's native indicator.
    rec.bossAsRank=bossAsRank
    rec.bossAtlas=bossAsRank and bossMarkerAtlas(frame) or nil
    local noLevel=cfg.level=="hide" or bossAsRank or added or (cfg.level=="auto" and not visible)
    local function nativeLevel(key,object)
        return claim(rec,key,object,"alpha",noLevel and {0} or nil)
    end
    local level,classicLevel=safeField(frame,"PlayerLevelDiffFrame"),safeField(frame,"LevelFrame")
    local success=nativeLevel("level",level)
    local successClassic=nativeLevel("classicLevel",classicLevel)
    rec.levelRestorePending=not noLevel and (not success or not successClassic) or nil
    if added and (not success or not successClassic) then
        added=false
        fallback="Native level badge could not be hidden"
        -- Only retry an ordinary public setter rejection, never a secret
        -- alpha/forbidden region. Preserve the game's own level fallback.
        retry=(success or read(level,"alpha")) and (successClassic or read(classicLevel,"alpha")) and true
        local a=unclaim(rec,"level")
        local b=unclaim(rec,"classicLevel")
        rec.levelRestorePending=not a or not b
    end
    rec.combatLevelInvalid=nil
    rec.inlineNumber=added and presentation.n or nil
    rec.suppressLevel=cfg.level=="hide" or bossAsRank or added or (cfg.level=="auto" and not visible)
    if not added then
        clearLevel(frame)
        if presentation and not rendered._fdLayoutDeferred and rendered.inlineSuffixWidth>0 then
            -- Failed local attachment or denied native-level suppression:
            -- remove the name alignment compensation once. This is a
            -- geometry-only rollback, not a recursive full skin update.
            rendered.inlineSuffixWidth=0
            rendered.inlineRenderedHeight=0
            extra("NameplateLayout","Apply",plate,frame,role,rendered,styleVisible)
        end
    end
    rememberCombatLevel(frame,rec)
    -- Name and inline label placement are now real, including the native
    -- level receipts above. Aura placement must use those actual outer
    -- edges, not the estimated lane that existed before the label was made.
    -- Give the adapter only the current verified own label, never a pooled
    -- or failed inline candidate; the native name belongs to frame.name.
    local actualLabel=added and levels[frame]
    if not allowed(actualLabel) or bool(safeField(actualLabel,"IsShown"),actualLabel)~=true then actualLabel=nil end
    if not extra("NameplateLayout","FinalizeAuraPlacement",plate,frame,role,rendered,actualLabel,styleVisible,visible) then
        extra("NameplateLayout","NativeAuraApplyFailed",frame,role,rendered)
    end
    extra("NameplateLayout","InlinePresentationStatus",frame,role,not added and fallback or nil)
    -- Retain only public presentation settings for aura-only invalidations.
    -- Always reacquire native dimensions and the current inline label.
    rendered._fdDimensions=nil
    rec.auraOptions=rendered
    rec.nameShown=canSeeName
    rec.nameWidth,rec.boxWidth=nameWidth(name)
    return not added and retry==true
end

local inspect,inspectUnit,queue
-- A ticket remains spent until removal, even after the timer has fired.
-- Only assignments with transient failures allocate one.
local tickets,batch={},nil
local function cancelRetry(unit)
    tickets[unit]=nil
    if batch then
        batch[unit]=nil
        if not next(batch) then batch=nil end
    end
end
local function matches(unit,plate,frame)
    if not allowed(plate) or not allowed(frame) or safeField(plate,"UnitFrame")~=frame then return false end
    local ok,current=pcall(C_NamePlate.GetNamePlateForUnit,unit,false)
    return ok and not secret(current) and current==plate
end
local function recover(pending)
    if pending~=batch then return end
    batch=nil
    if not active or combat() or N:Owner() then return end
    for unit,t in pairs(pending) do
        if tickets[unit]==t and matches(unit,t.plate,t.frame) then
            -- Reclassify before touching a pooled frame, including before
            -- any restore. Never use a role or level saved at discovery.
            if not t.guid or publicGuid(unit)==t.guid then
                pcall(inspect,t.plate,nil,unit,true)
            end
        end
    end
    notifyLayoutStatus()
end
local function retryOnce(unit,plate,frame)
    if not unitToken(unit) or combat() or not C_Timer or type(C_Timer.After)~="function" then return end
    local old=tickets[unit]
    if old and old.plate==plate and old.frame==frame then return end
    if old then cancelRetry(unit) end
    if not matches(unit,plate,frame) then return end
    local t={plate=plate,frame=frame,guid=publicGuid(unit)}
    tickets[unit]=t
    if batch then batch[unit]=t;return end
    local pending={[unit]=t}
    batch=pending
    C_Timer.After(.05,function() recover(pending) end)
end
local function hook(t,method,fn)
    if hooksecurefunc and type(safeField(t,method))=="function" then return pcall(hooksecurefunc,t,method,fn) end
    return false
end
local function queueFrame(frame)
    if not active or busy or secret(frame) or not frame then return end
    local r=tracked[frame]
    if r and unitToken(r.unit) then queue(r.unit) end
end

local function firstPaint(plate,unit)
    if not active or busy or not allowed(plate) or not unitToken(unit) then return end
    busy=true
    local ok=pcall(inspect,plate,nil,unit,false,true)
    busy=false
    if not ok then extra("NameplateStyle","HealthNote","first paint error") end
end

-- Geometry fallback retains an applied signature for restricted native anchor
-- layouts. Invalidate it only after genuine native rebuilds; not our own
-- layout calls, target colours, health ticks, or every visible frame.
local function nativeLayoutChanged(frame,method)
    if not active or busy or secret(frame) or not frame then return end
    if tracked[frame] then
        if method=="UpdateAnchors" then extra("NameplateStyle","NativeHealthReset",frame,tracked[frame].plate) end
        local reason=method=="UpdateHitTestArea" and "hit" or method=="auras" and "auras" or "geometry"
        extra("NameplateLayout","NativeLayoutChanged",frame,reason)
        if method=="UpdateAnchors" or method=="ApplyFrameOptions" or method=="BaseApplyFrameOptions" then
            local rec=tracked[frame]
            if rec then firstPaint(rec.plate,rec.unit) end
        end
        if method=="auras" then queue(tracked[frame].unit,"auras")
        else queueFrame(frame) end
    end
end

-- Native name colours can be rewritten during mouseover or health updates.
-- Apply the chosen per-role tint immediately after WoW wrote its own colour,
-- rather than showing alternating native and custom colours until a timer.
-- Revalidate the current native role/token; never touch party/raid frames,
-- stale pooled owners, inaccessible, widget or competing-owner plates.
local function stableHealth(frame,rec,bar)
    if not sameAssignment(frame,rec.plate,rec.role,rec.unit) then return false end
    if rec.indicatorsPending then
        if N:RoleFor(rec.plate,frame)~=rec.role then return false end
        applyIndicators(rec,frame,rec.policy)
    end
    -- A correct fill cannot prove that an inherited zero alpha was released.
    if rec.alphaPending then return false end
    if rec.intentionalNative then return true end
    if not rec.expectsArt then return false end
    return extra("NameplateStyle","RefreshSelection",frame,rec.plate,bar)
end
local function nativeNameChanged(frame,hover)
    if not active or busy or secret(frame) or not frame then return end
    local rec=tracked[frame]
    if not rec or rec.pending then return end
    local role,unit=N:RoleFor(rec.plate,frame)
    if role==rec.role and unit==rec.unit then
        local before=busy;busy=true
        local name=safeField(frame,"name")
        -- Native CompactUnitFrame_UpdateName always writes vertex color when
        -- showing the stock name, except when an optional override handled
        -- the routine. Do not discard a receipt behind an unknown override.
        local known,override=pcall(function()return frame.UpdateNameOverride end)
        local nativeVertexWritten=hover~="hover" and known and not secret(override) and not override
        local ok=pcall(applyNameCosmetics,rec,name,effective(role),nativeVertexWritten)
        busy=before
        -- Opaque widths carry no new layout information. Name/level events
        -- and native anchor changes still invalidate geometry independently.
        local shown=allowed(name) and bool(safeField(name,"IsShown"),name)
        local natural,box=nameWidth(name)
        if ok and shown==rec.nameShown and natural==rec.nameWidth and box==rec.boxWidth
            and stableHealth(frame,rec) then return end
        if rec.alphaPending or rec.expectsArt then firstPaint(rec.plate,unit) end
    end
    queueFrame(frame)
end

-- Keep native state transitions authoritative. Observe known component hooks
-- after the engine has run them; never drive casts, health/status values,
-- target/focus flags, mouse input, or poll every rendered frame.
local function nativeLevelChanged(frame,selectionOnly)
    if not active or busy or secret(frame) or not frame then return end
    local rec=tracked[frame]
    if not rec then return end
    if sameAssignment(frame,rec.plate,rec.role,rec.unit) then
        busy=true
        if rec.combatLevelInvalid and validateCombatLevel then
            pcall(validateCombatLevel,frame,rec)
            if rec.combatLevelInvalid then busy=false;return end
        end
        local ok=pcall(refreshLevel,frame,rec)
        if rec.indicatorsPending then pcall(applyIndicators,rec,frame,rec.policy) end
        busy=false
        if ok and (selectionOnly or rec.policy.level=="hide") then return end
        if ok and rec.inlineNumber then
            local got,value=pcall(UnitEffectiveLevel or UnitLevel,rec.unit)
            if got and publicNumber(value) and value==rec.inlineNumber then return end
        end
    end
    queueFrame(frame)
end

local function preparePart(frame,part,kind)
    if not allowed(part) then return end
    partOwners[part]=frame
    if partHooks[part] then return end
    partHooks[part]=true
    local methods=kind=="health" and {"UpdateSelectionBorder"}
        or kind=="cast" and {"ApplyStyleAndAnchoring"}
        or kind=="classification" and {"UpdateClassificationIndicator"}
        or kind=="auras" and {"UpdateShownState"}
        or {"UpdateSelectionBorder"}
    for _,method in ipairs(methods) do
        hook(part,method,function(obj)
            if not active or busy or secret(obj) then return end
            local owner=partOwners[obj]
            local rec=owner and tracked[owner]
            if not rec then return end
            if kind=="level" then nativeLevelChanged(owner,true);return end
            if kind=="classification" and rec.values.rank and allowed(owner) and allowed(rec.plate) then
                -- A single Blizzard frame can switch from a hidden PvE rank
                -- to a flag/cart/orb/bounty. Relinquish the old alpha as soon
                -- as WoW changes it, so a PvP indicator is not accidentally
                -- hidden even until the next coalesced refresh.
                local s=Dock.NameplateStyle
                if s and type(s.RankFor)=="function" then
                    local known,rank=pcall(s.RankFor,s,owner)
                    if known and not secret(rank) and not rank then unclaim(rec,"rank") end
                end
            end
            if kind=="health" then
                if stableHealth(owner,rec,obj) then return end
                if rec.alphaPending or rec.expectsArt then firstPaint(rec.plate,rec.unit) end
            end
            if kind=="auras" then nativeLayoutChanged(owner,"auras")
            else queueFrame(owner) end
        end)
    end
end
local function prepare(plate,frame)
    if not prepared[frame] then
        -- hooksecurefunc is a post-observer, not a secure attribute or hit
        -- geometry mutation. Ordinary classified frames may arrive in combat.
        prepared[frame]=true
        if combat() then extra("NameplateStyle","HealthNote","prepared combat frame") end
        local cleared=hook(frame,"OnUnitCleared",function(f)
            local r=tracked[f]
            if not r then return end
            r.visualContinuity=false
            local t=tickets[r.unit]
            if t and t.frame==f then cancelRetry(r.unit) end
            pcall(restore,f)
        end)
        -- Coalesce native cascading layout/CVar/unit transitions. An acquired
        -- frame may now belong to a different base; never capture a base here.
        local assigned=hook(frame,"OnUnitSet",function(f)
            local r=tracked[f]
            if r then r.visualContinuity=false end
            queueFrame(f)
        end)
        lifecycleHooks[frame]=cleared and assigned
        for _,m in ipairs({"OnUnitFactionChanged","UpdateIsFriend","UpdateIsSimplified",
            "UpdateWidgetsOnlyMode","UpdateShowOnlyName","UpdateNameClassColor","UpdateRaidTarget"}) do
            hook(frame,m,queueFrame)
        end
        for _,method in ipairs({"UpdateAnchors","ApplyFrameOptions","UpdateHitTestArea"}) do
            local reason=method
            hook(frame,reason,function(f) nativeLayoutChanged(f,reason) end)
        end
    end
    if not combat() then fullPrepared[frame]=true end
    local holder=safeField(frame,"HealthBarsContainer")
    local cast=safeField(frame,"CastBarsContainer")
    preparePart(frame,safeField(holder,"healthBar"),"health")
    preparePart(frame,safeField(cast,"castBar"),"cast")
    preparePart(frame,safeField(frame,"ClassificationFrame"),"classification")
    preparePart(frame,safeField(frame,"PlayerLevelDiffFrame"),"level")
    preparePart(frame,safeField(frame,"AurasFrame"),"auras")
    if not baseHooks[plate] then
        baseHooks[plate]=true
        hook(plate,"ApplyFrameOptions",function(p)
            if active and not busy and allowed(p) then
                local f=safeField(p,"UnitFrame")
                if f then nativeLayoutChanged(f,"BaseApplyFrameOptions") end
            end
        end)
    end
    return true
end
inspect=function(plate,seen,expected,recovering,immediate)
    if not active then return end
    if not allowed(plate) then extra("NameplateStyle","HealthNote","inaccessible plate");return end
    local frame=safeField(plate,"UnitFrame")
    if not allowed(frame) then extra("NameplateStyle","HealthNote","inaccessible unit frame");return end
    if seen then
        if seen[frame] then
            -- A target/focus alias may have arrived before the definitive
            -- NAME_PLATE_UNIT_ADDED token in the same batch.
            if seen[frame]=="assignment" then retryOnce(expected,plate,frame) end
            return
        end
        seen[frame]=true
    end
    local role,u,waiting=N:RoleFor(plate,frame)
    if (recovering or immediate) and (not role or u~=expected) then return end
    if not role then
        local r=tracked[frame]
        if r and r.visualContinuity and not r.pending and r.plate==plate and r.unit==u and (not expected or expected==u)
            and ((waiting=="unknownNpcReaction" and r.role=="enemyNpc")
                or (waiting=="unknownPlayerReaction" and r.role=="enemyPlayer"))
            and combat() and r.guid and publicGuid(u)==r.guid and options[r.role]==r.policy
            and r.policy and r.policy.style~="native" and bool(safeField(frame,"IsShowOnlyName"),frame)~=true then
            -- Inconclusive reaction, but positively the same public unit on
            -- the same ordinary plate. Leave the skin alone; release label and
            -- service/rank overrides rather than retaining stale unit data.
            -- Native faction/plate/regen events revalidate it normally.
            if clearLevel(frame) then unclaim(r,"level");unclaim(r,"classicLevel") end
            if serviceIcons[frame] then call(serviceIcons[frame],"Hide") end
            unclaim(r,"rank")
            return
        end
        if r then extra("NameplateStyle","HealthNote","classification release");restore(frame) end
        if waiting=="assignment" then
            if seen then seen[frame]=waiting end
            retryOnce(expected,plate,frame)
        end
        return
    end
    if expected and unitToken(expected) and expected~=u then return end
    if prepare(plate,frame) then
        local before=busy;busy=true
        local ok,retry=pcall(apply,plate,frame,role,u,immediate)
        busy=before
        if immediate then
            if not ok then extra("NameplateStyle","HealthNote","first paint error") end
            return
        end
        if not ok then extra("NameplateStyle","HealthNote","runtime paint error");pcall(restore,frame)
        elseif retry then retryOnce(u,plate,frame)
        else
            -- A normal event may have fixed the issue before the timer.
            local t=batch and batch[u]
            if t and t.plate==plate and t.frame==frame then batch[u]=nil end
        end
    else extra("NameplateStyle","HealthNote","unprepared combat frame") end
end
inspectUnit=function(unit,seen)
    if not active then return end
    local ok,plate=pcall(C_NamePlate.GetNamePlateForUnit,unit,false)
    if ok and allowed(plate) then pcall(inspect,plate,seen,unitToken(unit) and unit or nil) end
end
local function all(tokens)
    if not active then return end
    local seen={}
    -- Keep the event token for unsettled plates even if a simultaneous
    -- full refresh subsumes their individual requests.
    for unit in pairs(tokens or {}) do
        if unitToken(unit) then inspectUnit(unit,seen) end
    end
    local function visit(plate)
        if not allowed(plate) then return end
        local frame=safeField(plate,"UnitFrame")
        if allowed(frame) and not seen[frame] then pcall(inspect,plate,seen) end
    end
    local fn=C_NamePlate and C_NamePlate.GetNamePlates
    local ok,plates=pcall(fn)
    local done=false
    if ok and not secret(plates) and type(plates)=="table"
        and (not Dock.IsReadableTable or Dock.IsReadableTable(plates)) then
        -- Blizzard's own ForEachNamePlate uses pairs, not ipairs. A gap
        -- in the aggregate must not skip later existing, unselected plates.
        done=pcall(function()
            for _,plate in pairs(plates) do visit(plate) end
        end)
    end
    if not done then
        local got,target=pcall(C_NamePlate.GetNamePlateForUnit,"target",false)
        if got then visit(target) end
    end
    -- Even a successful aggregate may omit a tracked live plate. Re-verify
    -- its current token using the same authoritative per-unit lookup that
    -- target changes use. Otherwise a menu edit can restore the unselected
    -- plate to stock and seem to take effect only after selecting it.
    local missing={}
    for f,r in pairs(tracked) do
        if not seen[f] then missing[#missing+1]={f,r} end
    end
    for _,entry in ipairs(missing) do
        local f,r=entry[1],entry[2]
        if tracked[f]==r and not seen[f] then
            local got,plate=pcall(C_NamePlate.GetNamePlateForUnit,r.unit,false)
            local live=got and allowed(plate) and safeField(plate,"UnitFrame")
            if allowed(live) then
                if live~=f then pcall(restore,f) end
                visit(plate)
            elseif not allowed(r.plate) or safeField(r.plate,"UnitFrame")~=f
                or bool(UnitExists,r.unit)==false then
                -- Proven release/reassignment or inaccessible owner: use
                -- normal compare-before-restore/pending rules. A denied
                -- lookup alone does not authorize dismantling a live plate.
                pcall(restore,f)
            end
        end
    end
end
local function refreshAuras(unit)
    local frame=byUnit[unit]
    local rec=frame and tracked[frame]
    if not rec or not rec.auraOptions or rec.unit~=unit or rec.alphaPending
        or not sameAssignment(frame,rec.plate,rec.role,unit) then return false end
    local role,current=N:RoleFor(rec.plate,frame)
    if role~=rec.role or current~=unit then return false end
    if rec.indicatorsPending or rec.policy.auraVisibility=="hide" then
        applyIndicators(rec,frame,rec.policy)
    end
    -- Protected anchors follow the last layout until the regen pass.
    if combat() then return true end
    local label=showing[frame] and levels[frame]
    if not allowed(label) or bool(safeField(label,"IsShown"),label)~=true then label=nil end
    return extra("NameplateLayout","FinalizeAuraPlacement",rec.plate,frame,role,rec.auraOptions,
        label,rec.styleVisible,rec.visible)
end
local function flush()
    queued=false
    local everything,tokens=scan,dirt
    scan=false;dirt={}
    if not active then return end
    if everything then all(tokens)
    else
        -- Target, focus and mouseover may all resolve to one UnitFrame.
        local first=next(tokens)
        local seen=first and next(tokens,first) and {} or nil
        -- Full refreshes win even if an alias maps to the same frame.
        local auras=false
        for u,kind in pairs(tokens) do
            if kind=="auras" then auras=true else inspectUnit(u,seen) end
        end
        if auras then
            for u,kind in pairs(tokens) do
                if kind=="auras" and not (seen and seen[byUnit[u]]) then
                    local before=busy;busy=true
                    local ok,done=pcall(refreshAuras,u)
                    busy=before
                    if not ok or not done then inspectUnit(u,seen) end
                end
            end
        end
    end
    notifyLayoutStatus()
end
queue=function(u,kind)
    if not active then return end
    if not u then scan=true
    elseif not kind then dirt[u]=true
    elseif not dirt[u] then dirt[u]=kind end
    if queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,flush) else flush() end
end
local watchMode, syncWatch
local watchEvents={"NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED","FORBIDDEN_NAME_PLATE_UNIT_ADDED","UNIT_FACTION","UNIT_LEVEL","UNIT_NAME_UPDATE",
    "UNIT_CLASSIFICATION_CHANGED","UNIT_FLAGS","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED","CVAR_UPDATE",
    "PLAYER_LEVEL_UP","PLAYER_TARGET_CHANGED","PLAYER_FOCUS_CHANGED","UPDATE_MOUSEOVER_UNIT","ADDON_LOADED"}
syncWatch=function()
    if not watcher then return end
    local mode=active and "active" or "sleep"
    if not active then
        local s=Dock.NameplateStyle
        local stylePending=s and s.HasPendingRestores and select(2,pcall(s.HasPendingRestores,s))==true
        local f=Dock.Fonts
        local fontPending=f and f.HasPendingNameplateFontRestores and select(2,pcall(f.HasPendingNameplateFontRestores))==true
        if next(tracked) or stylePending or fontPending then mode="restore" end
    end
    if watchMode==mode then return end
    watchMode=mode
    watcher:UnregisterAllEvents()
    if mode=="active" then
        for _,ev in ipairs(watchEvents) do pcall(watcher.RegisterEvent,watcher,ev) end
    elseif mode=="restore" then
        for _,ev in ipairs({"PLAYER_REGEN_ENABLED","PLAYER_ENTERING_WORLD","NAME_PLATE_UNIT_REMOVED"}) do
            pcall(watcher.RegisterEvent,watcher,ev)
        end
    end
end
local function updateCombat(frame,playerFighting)
    local rec=frame and tracked[frame]
    if not rec or rec.pending then return end
    local fighting=combatState(playerFighting,bool(UnitAffectingCombat,rec.unit))
    if fighting==nil then fighting=rec.fighting end
    local changed=conditional[frame] and fighting~=rec.fighting
    if not changed and not rec.alphaPending and not rec.indicatorsPending then return end
    if not sameAssignment(frame,rec.plate,rec.role,rec.unit)
        or N:RoleFor(rec.plate,frame)~=rec.role then queue(rec.unit);return end
    if rec.indicatorsPending then applyIndicators(rec,frame,rec.policy) end
    if not changed and not rec.alphaPending then return end
    local name=safeField(frame,"name")
    local shown=allowed(name) and bool(safeField(name,"IsShown"),name)==true
    local hadArt=rec.expectsArt
    local visible=applyHealthVisibility(frame,rec,shown,fighting)
    if rec.policy.level=="auto" and not rec.bossAsRank then
        rec.suppressLevel=not visible
        local level=claim(rec,"level",safeField(frame,"PlayerLevelDiffFrame"),"alpha",not visible and {0} or nil)
        local classic=claim(rec,"classicLevel",safeField(frame,"LevelFrame"),"alpha",not visible and {0} or nil)
        if not level or not classic then queue(rec.unit) end
    end
    if hadArt~=rec.expectsArt then queue(rec.unit) end
end
local lastPlayerCombat
local function combatFlags(unit,entering)
    if secret(unit) then return end
    if unit=="player" then
        -- PLAYER_REGEN_DISABLED is itself an authoritative combat entry.
        -- Revisit the conditional set even if an earlier flag callback
        -- cached true, or a new frame arrived after that callback.
        local fighting=entering and true or playerInCombat()
        if not entering and fighting~=nil and fighting==lastPlayerCombat then return end
        lastPlayerCombat=fighting
        for frame in pairs(conditional) do updateCombat(frame,fighting) end
        return
    end
    local frame
    if unitToken(unit) then frame=byUnit[unit]
    elseif unit=="target" or unit=="focus" or unit=="mouseover" then
        local ok,p=pcall(C_NamePlate.GetNamePlateForUnit,unit,false)
        if ok and allowed(p) then frame=safeField(p,"UnitFrame") end
    end
    local rec=frame and tracked[frame]
    if rec and (conditional[frame] or rec.alphaPending or rec.indicatorsPending) then
        local fighting=playerInCombat()
        -- A per-unit event can observe a different/opaque player fact
        -- while the global memo still describes the previous event. The
        -- next known player event must revisit affected plates.
        if fighting==nil or fighting~=lastPlayerCombat then lastPlayerCombat=nil end
        updateCombat(frame,fighting)
    end
end

validateCombatLevel=function(frame,rec)
    if tracked[frame]~=rec or rec.pending or not sameAssignment(frame,rec.plate,rec.role,rec.unit) then return end
    local role=N:RoleFor(rec.plate,frame)
    local ok,n=pcall(UnitEffectiveLevel or UnitLevel,rec.unit)
    local current=role==rec.role and ok and publicNumber(n)
    local inlineCurrent=current and showing[frame] and rec.inlineNumber~=nil and n==rec.inlineNumber
    local rankCurrent=false
    if current and rec.bossAsRank and n<=0 and rec.bossAtlas then
        local got,classification=pcall(UnitClassification,rec.unit)
        rankCurrent=got and not secret(classification) and classification=="worldboss"
            and bossMarkerAtlas(frame)==rec.bossAtlas
    end
    if rankCurrent then
        if not clearLevel(frame) then rec.combatLevelInvalid=true;return end
        rec.inlineNumber,rec.combatLevelInvalid=nil,nil
        return
    end
    if inlineCurrent and not rec.bossAsRank then rec.combatLevelInvalid=nil;return end
    -- The prior public value is no longer verified for this unit. Remove
    -- only our own label/rank override before releasing native suppression;
    -- never expose both copies if the cosmetic cleanup itself was denied.
    if not clearLevel(frame) then rec.combatLevelInvalid=true;return end
    if rec.bossAsRank and not extra("NameplateStyle","ReleaseBossRank",rec.plate,frame) then
        rec.combatLevelInvalid=true;return
    end
    rec.combatLevelInvalid=nil
    rec.inlineNumber,rec.bossAsRank,rec.bossAtlas=nil,false,nil
    rec.suppressLevel=rec.policy.level=="hide" or (rec.policy.level=="auto" and not rec.visible)
    if not rec.suppressLevel then
        local a=unclaim(rec,"level")
        local b=unclaim(rec,"classicLevel")
        rec.levelRestorePending=not a or not b
    end
    -- A public changed level deliberately uses the native badge until the
    -- next native level update or safe regen refresh, not old inline geometry.
    rememberCombatLevel(frame,rec)
end
local function validateCombatLevels()
    -- No native plate enumeration, skin/geometry pass or unit-value polling:
    -- only our dynamic suppression assignments on the actual combat entry.
    local before=busy;busy=true
    for frame,rec in pairs(combatLevels) do
        if tracked[frame]~=rec then combatLevels[frame]=nil
        else pcall(validateCombatLevel,frame,rec) end
    end
    busy=before
end

local function watch()
    if watcher or not CreateFrame then return end
    watcher=CreateFrame("Frame")
    watcher:SetScript("OnEvent",function(_,event,u)
        if event=="PLAYER_REGEN_ENABLED" or (not active and watchMode=="restore") then
            lastPlayerCombat=nil
            extra("NameplateStyle","RetryRestores")
            font("RetryNameplateFontRestores")
            if not active then
                for f in pairs(tracked) do pcall(restore,f) end
                syncWatch()
                notifyLayoutStatus()
                return
            end
            queue()
        elseif event=="ADDON_LOADED" then
            font("InvalidateNameplateFontOwner")
            if config and N:Owner() then N:Apply(config)
            elseif active and not secret(u) and (u=="FontManager" or (u=="QuestieDB" and config.npcServiceIcons)) then queue() end
        elseif not active then return
        elseif event=="NAME_PLATE_UNIT_REMOVED" then
            if unitToken(u) then
                dirt[u]=nil;cancelRetry(u)
                local f=byUnit[u]
                if f and tracked[f] and tracked[f].unit==u then pcall(restore,f) end
                notifyLayoutStatus()
            end
        elseif event=="PLAYER_ENTERING_WORLD" then
            lastPlayerCombat=nil
            tickets,batch={},nil
            queue()
        elseif event=="NAME_PLATE_UNIT_ADDED" then
            if unitToken(u) then
                cancelRetry(u)
                local got,p=pcall(C_NamePlate.GetNamePlateForUnit,u,false)
                local f=got and allowed(p) and safeField(p,"UnitFrame")
                local r=f and tracked[f]
                if r then r.visualContinuity=false end
                if f then firstPaint(p,u) end
                queue(u)
            end
        elseif event=="FORBIDDEN_NAME_PLATE_UNIT_ADDED" then
            if unitToken(u) then
                local f=byUnit[u]
                if f and tracked[f] and tracked[f].unit==u then tracked[f].visualContinuity=false end
                extra("NameplateStyle","HealthNote","forbidden unit added")
            end
        elseif event=="PLAYER_REGEN_DISABLED" then
            validateCombatLevels()
            combatFlags("player",true)
        elseif event=="UNIT_FLAGS" then
            combatFlags(u)
        elseif event=="UNIT_LEVEL" or event=="UNIT_FACTION" or event=="UNIT_NAME_UPDATE" or event=="UNIT_CLASSIFICATION_CHANGED" then
            if unitToken(u) then queue(u) elseif not secret(u) and u=="player" then queue() end
        elseif event=="PLAYER_TARGET_CHANGED" then
            -- The former target receives native UpdateAnchors/UpdateName;
            -- the new target may have no prior plate event (login/reload).
            queue("target")
        elseif event=="PLAYER_FOCUS_CHANGED" then
            queue("focus")
        elseif event=="UPDATE_MOUSEOVER_UNIT" then
            local ok,p=pcall(C_NamePlate.GetNamePlateForUnit,"mouseover",false)
            local frame=ok and allowed(p) and safeField(p,"UnitFrame")
            if frame and tracked[frame] and not tracked[frame].pending then
                nativeNameChanged(frame,"hover")
            elseif frame then queue("mouseover") end
        elseif event=="CVAR_UPDATE" then
            if not secret(u) and type(u)=="string" and u:lower():find("nameplate",1,true) then queue() end
        else queue() end
    end)
    -- Name is rewritten by the native CompactUnitFrame routine. Filtering
    -- first on our weak table avoids touching raid/party/forbidden frames.
    if hooksecurefunc then
        if type(CompactUnitFrame_UpdateName)=="function" then
            pcall(hooksecurefunc,"CompactUnitFrame_UpdateName",function(frame) nativeNameChanged(frame) end)
        end
        if type(CompactUnitFrame_UpdatePlayerLevelDiff)=="function" then
            pcall(hooksecurefunc,"CompactUnitFrame_UpdatePlayerLevelDiff",function(frame) nativeLevelChanged(frame) end)
        end
    end
end
function N:Relinquish()
    self.InstanceFriendlyNames:Policy(config,false)
    tickets,batch={},nil
    active=false;config=nil;options={};dirt={};scan=false;conditional=weak()
    for f in pairs(tracked) do pcall(restore,f) end
    if not combat() then extra("NameplateStyle","RetryRestores");font("RetryNameplateFontRestores") end
    font("RunSharedNameplateFace",false)
    syncWatch()
    notifyLayoutStatus()
    if watchMode=="restore" then return false,"Some nameplate cosmetics will return to WoW when native frames are accessible." end
    return true
end
function N:Apply(settings)
    font("InvalidateNameplateFontOwner")
    config=settings;options={};conditional=weak();lastPlayerCombat=nil
    local enabled=settings and Dock.NameplateSettings:Enabled(settings)
    local usable=enabled and self:Available()
    if not usable then self:Relinquish();return end
    self.InstanceFriendlyNames:Policy(settings,true)
    font("RunSharedNameplateFace",true)
    active=true;watch();syncWatch();all()
    notifyLayoutStatus()
end
function N:Refresh(settings)
    if settings then return self:Apply(settings) end
    if config then return self:Apply(config) end
end

