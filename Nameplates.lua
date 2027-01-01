local _, Dock = ...
-- The native plate owns unit identity, data, mouse input, visibility and pooling.
-- We own individual cosmetic values only, never its root, health data, unit
-- attributes or the native CVars. Release is compare-before-restore.
local N = {}
Dock.Nameplates = N
local secret = issecretvalue or function() return false end
local function weak() return setmetatable({}, {__mode="k"}) end
local tracked, prepared, baseHooks, levels, showing = weak(),weak(),weak(),weak(),weak()
local partHooks, partOwners = weak(),weak()
local active, config, options, watcher, queued, busy = false,nil,{},nil,false,false
local dirt, scan = {}, false
local conditionalHealth=false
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
-- Conditional health uses only explicitly public combat facts. In contrast
-- to secure-write guards, an unknown lockdown/unit flag is not a positive.
-- If the plate unit's combat flag is unavailable, use the player's state.
local function showCombatHealth(unit)
    return bool(InCombatLockdown)==true or bool(UnitAffectingCombat,"player")==true
        or bool(UnitAffectingCombat,unit)==true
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

-- Treat WoW's nil false flags as public negatives; opaque values are never
-- coerced or compared. Self, pets/guardians, vehicles and widget plates are
-- not one of our four ordinary unit categories.
local function classify(plate,frame)
    if not allowed(plate) or not allowed(frame) or safeField(plate,"UnitFrame")~=frame then return end
    local got,template=call(plate,"GetUnitFrameTemplate")
    if got and (secret(template) or (type(template)=="string" and template~="NamePlateUnitFrameTemplate")) then return end
    local ok,u=call(plate,"GetUnit")
    if not ok or not unitToken(u) then return end
    local present,current=pcall(C_NamePlate.GetNamePlateForUnit,u,false)
    if not present or secret(current) or current~=plate then return end
    local fu=frame.unit
    if secret(fu) or (fu~=nil and fu~=u) then return end
    local widgets=frame.widgetsOnlyMode
    if secret(widgets) or widgets==true or bool(UnitNameplateShowsWidgetsOnly,u)==true then return end
    if bool(UnitExists,u)~=true or bool(UnitIsMinion,u)~=false
        or bool(UnitIsGameObject,u)==true or bool(UnitIsUnit,u,"vehicle")==true then return end
    local player,friend,hostile=bool(UnitIsPlayer,u),bool(UnitIsFriend,"player",u),bool(UnitCanAttack,"player",u)
    if player==nil or friend==nil or hostile==nil or (player and bool(UnitIsUnit,u,"player")~=false) then return end
    if not player and (bool(UnitTreatAsPlayerForDisplay,u)==true or bool(UnitPlayerControlled,u)==true) then return end
    if friend and hostile~=true then return player and "friendlyPlayer" or "friendlyNpc",u end
    if hostile==true then return player and "enemyPlayer" or "enemyNpc",u end
end
function N:RoleFor(plate,frame)
    local ok,role,u=pcall(classify,plate,frame)
    if ok then return role,u end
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
local function applyAuraVisibility(rec,frame,cfg)
    local auras=safeField(frame,"AurasFrame")
    local readable=allowed(auras)
    local hide=cfg.auraVisibility=="hide"
    for _,entry in ipairs({{"buffVisibility","BuffListFrame"},{"debuffVisibility","DebuffListFrame"}}) do
        local holder=readable and safeField(auras,entry[2])
        if hide and holder and allowed(holder) then
            claim(rec,entry[1],holder,"alpha",{0},auras)
        else
            unclaim(rec,entry[1])
        end
    end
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
    if not levelFn or bool(safeField(name,"IsShown"),name)~=true or (combat() and not levels[frame]) then return end
    local ok,n=pcall(levelFn,unit)
    if not ok or not publicNumber(n) then return end
    -- Camelot's native PlayerLevelDiffFrame shows a skull for any effective
    -- level <= 0. "worldboss" is rank, not an instruction to hide a number.
    local skull=n<=0
    local f,face,h,flags=call(name,"GetFont")
    if not f or secret(face) or type(face)~="string" or not publicNumber(h) or h<=0 or secret(flags) then return end
    if flags~=nil and type(flags)~="string" then return end
    local a=read(name,"alpha")
    if not a then return end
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
local function restore(frame)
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
    if not extra("NameplateStyle","Restore",plate,frame) then done=false end
    if not font("RestoreNameplateFonts",frame) then done=false end
    for k in pairs(rec.values) do if not unclaim(rec,k) then done=false end end
    if done then tracked[frame]=nil else rec.pending=true end
    return done
end
local function effective(role)
    if not options[role] then options[role]=Dock.NameplateSettings:Resolved(config,role) end
    if options[role].health=="combat" then conditionalHealth=true end
    return options[role]
end
local function apply(plate,frame,role,unit)
    local old=tracked[frame]
    if old and (old.plate~=plate or old.role~=role or old.unit~=unit or old.pending) then
        if not restore(frame) then return end
        old=nil
    end
    local rec=old or {plate=plate,role=role,unit=unit,values={}}
    tracked[frame]=rec
    local cfg=effective(role)
    local name=safeField(frame,"name")
    local canSeeName=allowed(name) and bool(safeField(name,"IsShown"),name)==true
    local container,selection=safeField(frame,"HealthBarsContainer"),safeField(frame,"selectionHighlight")
    local hidePolicy=cfg.health=="hide" or (cfg.health=="combat" and not showCombatHealth(unit))
    local hide=hidePolicy and canSeeName and allowed(container) and allowed(safeField(container,"healthBar"))
    local opacity=publicNumber(cfg.healthOpacity) and math.max(0,math.min(100,cfg.healthOpacity)) or 100
    local hid=scaledAlpha(rec,"health",container,hide and 0 or opacity) and hide
    -- This native additive fill is a sibling that ignores parent alpha.
    -- Scale it too, but keep its native hover/target visibility & tint.
    scaledAlpha(rec,"selection",selection,hid and 0 or opacity)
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
    font("ApplyNameplateFonts",frame,cfg,styleVisible)
    applyNameCosmetics(rec,name,cfg)
    applyAuraVisibility(rec,frame,cfg)
    -- The suffix is transient render geometry, not a saved preference.
    -- Compute before styling so name + level align as a single group.
    local presentation=cfg.level=="inline" and canSeeName and prepareLevel(frame,name,unit)
    local rendered={}
    for k,v in pairs(cfg) do rendered[k]=v end
    -- Production defers ordinary aura anchors until the actual inline
    -- label and level visibility have settled, including rollback paths.
    rendered._fdFinalizeAuras=true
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
    local styleOK=extra("NameplateStyle","Apply",plate,frame,role,rendered,unit,styleVisible)
    if not styleOK then extra("NameplateLayout","NativeApplyFailed",frame,role,cfg) end
    -- The same frame also carries PvP flags. Only suppress a confirmed rank.
    local style=Dock.NameplateStyle
    local hideRank=cfg.rank=="hide" and style and style.RankFor and style:RankFor(frame)
    claim(rec,"rank",safeField(frame,"ClassificationFrame"),"alpha",hideRank and {0} or nil)
    local added=styleOK and presentation and inline(frame,name,unit,presentation)
    -- Only keep an inline label if both present native level regions can
    -- actually be suppressed. A denied write must not duplicate the number
    -- or skull, and unreadable levels use the engine's native indicator.
    local noLevel=cfg.level=="hide" or added or (cfg.level=="auto" and not visible)
    local function nativeLevel(key,object)
        return claim(rec,key,object,"alpha",noLevel and {0} or nil)
    end
    local level,classicLevel=safeField(frame,"PlayerLevelDiffFrame"),safeField(frame,"LevelFrame")
    local success=nativeLevel("level",level)
    local successClassic=nativeLevel("classicLevel",classicLevel)
    if added and (not success or not successClassic) then
        added=false
        unclaim(rec,"level");unclaim(rec,"classicLevel")
    end
    if not added then
        clearLevel(frame)
        if presentation and rendered.inlineSuffixWidth>0 then
            -- Failed local attachment or denied native-level suppression:
            -- remove the name alignment compensation once. This is a
            -- geometry-only rollback, not a recursive full skin update.
            rendered.inlineSuffixWidth=0
            rendered.inlineRenderedHeight=0
            extra("NameplateLayout","Apply",plate,frame,role,rendered,styleVisible)
        end
    end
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
end

local inspect,inspectUnit,queue
local function hook(t,method,fn)
    if hooksecurefunc and type(safeField(t,method))=="function" then pcall(hooksecurefunc,t,method,fn) end
end
local function queueFrame(frame)
    if not active or busy or secret(frame) or not frame then return end
    local r=tracked[frame]
    if r and unitToken(r.unit) then queue(r.unit) end
end

-- Geometry fallback retains an applied signature for restricted native anchor
-- layouts. Invalidate it only after genuine native rebuilds; not our own
-- layout calls, target colours, health ticks, or every visible frame.
local function nativeLayoutChanged(frame,method)
    if not active or busy or secret(frame) or not frame then return end
    if tracked[frame] then
        local reason=method=="UpdateHitTestArea" and "hit" or method=="auras" and "auras" or "geometry"
        extra("NameplateLayout","NativeLayoutChanged",frame,reason)
        queueFrame(frame)
    end
end

-- Native name colours can be rewritten during mouseover or health updates.
-- Apply the chosen per-role tint immediately after WoW wrote its own colour,
-- rather than showing alternating native and custom colours until a timer.
-- Revalidate the current native role/token; never touch party/raid frames,
-- stale pooled owners, inaccessible, widget or competing-owner plates.
local function nativeNameChanged(frame)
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
        local nativeVertexWritten=known and not secret(override) and not override
        pcall(applyNameCosmetics,rec,name,effective(role),nativeVertexWritten)
        busy=before
    end
    queueFrame(frame)
end

-- Keep native state transitions authoritative. Observe known component hooks
-- after the engine has run them; never drive casts, health/status values,
-- target/focus flags, mouse input, or poll every rendered frame.
local function preparePart(frame,part,kind)
    if not allowed(part) then return end
    partOwners[part]=frame
    if partHooks[part] or combat() then return end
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
            if kind=="auras" then nativeLayoutChanged(owner,"auras")
            else queueFrame(owner) end
        end)
    end
end
local function prepare(plate,frame)
    if not prepared[frame] then
        if combat() then return false end
        prepared[frame]=true
        hook(frame,"OnUnitCleared",function(f) if tracked[f] then pcall(restore,f) end end)
        -- Coalesce native cascading layout/CVar/unit transitions. An acquired
        -- frame may now belong to a different base; never capture a base here.
        for _,m in ipairs({"OnUnitSet","OnUnitFactionChanged","UpdateIsFriend","UpdateIsSimplified",
            "UpdateWidgetsOnlyMode","UpdateShowOnlyName","UpdateNameClassColor","UpdateRaidTarget"}) do
            hook(frame,m,queueFrame)
        end
        for _,method in ipairs({"UpdateAnchors","ApplyFrameOptions","UpdateHitTestArea"}) do
            local reason=method
            hook(frame,reason,function(f) nativeLayoutChanged(f,reason) end)
        end
    end
    local holder=safeField(frame,"HealthBarsContainer")
    local cast=safeField(frame,"CastBarsContainer")
    preparePart(frame,safeField(holder,"healthBar"),"health")
    preparePart(frame,safeField(cast,"castBar"),"cast")
    preparePart(frame,safeField(frame,"ClassificationFrame"),"classification")
    preparePart(frame,safeField(frame,"PlayerLevelDiffFrame"),"level")
    preparePart(frame,safeField(frame,"AurasFrame"),"auras")
    if not baseHooks[plate] and not combat() then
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
inspect=function(plate,seen)
    if not active or not allowed(plate) then return end
    local frame=safeField(plate,"UnitFrame")
    if not allowed(frame) then return end
    if seen then seen[frame]=true end
    local role,u=N:RoleFor(plate,frame)
    if not role then if tracked[frame] then restore(frame) end;return end
    if prepare(plate,frame) then
        local before=busy;busy=true
        local ok=pcall(apply,plate,frame,role,u)
        busy=before
        if not ok then pcall(restore,frame) end
    end
end
inspectUnit=function(unit)
    if not active then return end
    local ok,plate=pcall(C_NamePlate.GetNamePlateForUnit,unit,false)
    if ok and allowed(plate) then pcall(inspect,plate) end
end
local function all()
    if not active then return end
    local seen={}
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
local function flush()
    queued=false
    local everything,tokens=scan,dirt
    scan=false;dirt={}
    if not active then return end
    if everything then all() else for u in pairs(tokens) do inspectUnit(u) end end
    notifyLayoutStatus()
end
queue=function(u)
    if not active then return end
    if u then dirt[u]=true else scan=true end
    if queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,flush) else flush() end
end
local watchMode, syncWatch
local watchEvents={"NAME_PLATE_UNIT_ADDED","NAME_PLATE_UNIT_REMOVED","UNIT_FACTION","UNIT_LEVEL","UNIT_NAME_UPDATE",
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
local function watch()
    if watcher or not CreateFrame then return end
    watcher=CreateFrame("Frame")
    watcher:SetScript("OnEvent",function(_,event,u)
        if event=="PLAYER_REGEN_ENABLED" or (not active and watchMode=="restore") then
            extra("NameplateStyle","RetryRestores")
            if not active then
                for f in pairs(tracked) do pcall(restore,f) end
                font("RetryNameplateFontRestores")
                syncWatch()
                notifyLayoutStatus()
                return
            end
            queue()
        elseif event=="ADDON_LOADED" then
            if config and N:Owner() then N:Apply(config)
            elseif active and not secret(u) and u=="FontManager" then queue() end
        elseif not active then return
        elseif event=="NAME_PLATE_UNIT_REMOVED" then
            if unitToken(u) then
                dirt[u]=nil
                for f,r in pairs(tracked) do if r.unit==u then pcall(restore,f) end end
                notifyLayoutStatus()
            end
        elseif event=="NAME_PLATE_UNIT_ADDED" then
            if unitToken(u) then queue(u) end
        elseif event=="PLAYER_REGEN_DISABLED" then
            if conditionalHealth then queue() end
        elseif event=="UNIT_FLAGS" then
            -- Unit combat can change even while the player is out of combat.
            -- Use coalesced native events for the actual plate or a mapped
            -- alias; unrelated party/raid flags cannot manufacture a plate.
            if conditionalHealth and not secret(u) then
                if u=="player" then queue()
                elseif unitToken(u) or u=="target" or u=="focus" or u=="mouseover" then queue(u) end
            end
        elseif event=="UNIT_LEVEL" or event=="UNIT_FACTION" or event=="UNIT_NAME_UPDATE" or event=="UNIT_CLASSIFICATION_CHANGED" then
            if unitToken(u) then queue(u) elseif not secret(u) and u=="player" then queue() end
        elseif event=="PLAYER_TARGET_CHANGED" then
            -- The former target receives native UpdateAnchors/UpdateName;
            -- the new target may have no prior plate event (login/reload).
            queue("target")
        elseif event=="PLAYER_FOCUS_CHANGED" then
            queue("focus")
        elseif event=="UPDATE_MOUSEOVER_UNIT" then
            queue("mouseover")
        elseif event=="CVAR_UPDATE" then
            if not secret(u) and type(u)=="string" and u:lower():find("nameplate",1,true) then queue() end
        else queue() end
    end)
    -- Name is rewritten by the native CompactUnitFrame routine. Filtering
    -- first on our weak table avoids touching raid/party/forbidden frames.
    if hooksecurefunc then
        if type(CompactUnitFrame_UpdateName)=="function" then
            pcall(hooksecurefunc,"CompactUnitFrame_UpdateName",nativeNameChanged)
        end
        if type(CompactUnitFrame_UpdatePlayerLevelDiff)=="function" then
            pcall(hooksecurefunc,"CompactUnitFrame_UpdatePlayerLevelDiff",queueFrame)
        end
    end
end
function N:Relinquish()
    active=false;config=nil;options={};dirt={};scan=false;conditionalHealth=false
    for f in pairs(tracked) do pcall(restore,f) end
    if not combat() then extra("NameplateStyle","RetryRestores");font("RetryNameplateFontRestores") end
    syncWatch()
    notifyLayoutStatus()
    if watchMode=="restore" then return false,"Some nameplate cosmetics will return to WoW when native frames are accessible." end
    return true
end
function N:Apply(settings)
    config=settings;options={};conditionalHealth=false
    local enabled=settings and Dock.NameplateSettings:Enabled(settings)
    if not enabled or not self:Available() then self:Relinquish();return end
    active=true;watch();syncWatch();all()
    notifyLayoutStatus()
end
function N:Refresh(settings)
    if settings then return self:Apply(settings) end
    if config then return self:Apply(config) end
end

