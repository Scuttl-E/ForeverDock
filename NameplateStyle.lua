local addonName, Dock = ...
local Style = {}
Dock.NameplateStyle = Style

-- Native status bars retain values, colours, text, timing, animations and hit
-- tests. This file owns only cosmetic texture regions and their reversible
-- artwork. NameplateLayout owns all geometry, including marker/aura scales.
local media = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local white = "Interface\\Buttons\\WHITE8X8"
local secret = issecretvalue or function() return false end
local function public(v) return not secret(v) end
local function number(v) return public(v) and type(v)=="number" and v==v and v>-1e7 and v<1e7 end
local function field(o,k)
    if not public(o) or not o then return end
    local ok,v=pcall(function() return o[k] end)
    if ok and public(v) then return v end
end
local function call(o,m,...)
    local f=field(o,m)
    if type(f)~="function" then return false end
    return pcall(f,o,...)
end
local function get(o,m,...)
    local ok,v=call(o,m,...)
    if ok and public(v) then return v end
end
local function valid(o)
    local ok,v=call(o,"IsForbidden")
    return ok and public(v) and (v==nil or v==false)
end
local function write(o,m,...)
    local ok,v=call(o,m,...)
    return ok and public(v) and v~=false
end
local function combat()
    if not InCombatLockdown then return false end
    local ok,v=pcall(InCombatLockdown)
    return not ok or not public(v) or v==true
end
local function layout(m,...)
    local l=Dock.NameplateLayout
    if l and l[m] then return l[m](l,...) end
end
local function eq(a,b)
    if type(a)~=type(b) then return false end
    if type(a)=="number" then return math.abs(a-b)<.001 end
    if type(a)~="table" then return a==b end
    if #a~=#b then return false end
    for i=1,#a do
        if type(a[i])=="number" and type(b[i])=="number" then
            if math.abs(a[i]-b[i])>=.001 then return false end
        elseif a[i]~=b[i] then return false end
    end
    return true
end
local function vector(o,m,...)
    local out={call(o,m,...)}
    if not table.remove(out,1) then return end
    for _,v in ipairs(out) do if not public(v) then return end end
    return out
end
local function snapshot(o,kind)
    if not valid(o) then return end
    if kind=="alpha" then
        local a=get(o,"GetAlpha"); if number(a) then return {a} end
    elseif kind=="texture" then
        local ok,tex=call(o,"GetTexture"); local aok,atlas=call(o,"GetAtlas")
        if not ok or not aok or not public(tex) or not public(atlas) then return end
        if atlas then return {"atlas",atlas} end
        if type(tex)=="string" or type(tex)=="number" then return {"file",tex} end
    elseif kind=="uv" then
        local a=vector(o,"GetTexCoord")
        if a and (#a==4 or #a==8) then for i=1,#a do if not number(a[i]) then return end end; return a end
    elseif kind=="slice" then
        local a=vector(o,"GetTextureSliceMargins")
        if a and #a==4 then for i=1,4 do if not number(a[i]) then return end end; return a end
    elseif kind=="center" then
        if get(o,"GetNumPoints")~=1 then return end
        local ok,key,relative,anchor,x,y=call(o,"GetPoint",1)
        if ok and public(key) and key=="CENTER" and public(relative) and relative and public(anchor) and number(x) and number(y) then return {relative,anchor,x,y} end
    elseif kind=="size" then
        local w,h=get(o,"GetWidth"),get(o,"GetHeight")
        if number(w) and number(h) then return {w,h} end
    end
end
local function put(o,kind,v)
    if not v or not valid(o) then return false end
    if kind=="alpha" then return write(o,"SetAlpha",v[1])
    elseif kind=="texture" then return write(o,v[1]=="atlas" and "SetAtlas" or "SetTexture",v[2])
    elseif kind=="uv" then return write(o,"SetTexCoord",unpack(v))
    elseif kind=="slice" then return write(o,"SetTextureSliceMargins",unpack(v))
    elseif kind=="center" then return write(o,"SetPoint","CENTER",v[1],v[2],v[3],v[4])
    elseif kind=="size" then return write(o,"SetSize",v[1],v[2])
    end
end
local function release(s,k)
    local r=s[k]; if not r then return true end
    local now=snapshot(r.o,r.kind)
    if not now then
        -- A few exact Camelot glyphs/level textures have known stock values.
        -- The client can permit cosmetic setters while restricting getters;
        -- use these verified native recipes only (not arbitrary guessing).
        if (r.knownLevelAlpha or r.knownGlyphProperty) and put(r.o,r.kind,r.base) then
            local got=snapshot(r.o,r.kind)
            if not got or eq(got,r.base) then s[k]=nil;return true end
        end
        return false
    end
    local goal=r.base
    if not eq(now,r.last) then
        if not r.uncertain or not eq(now,r.want) then s[k]=nil; return true end
    end
    if not put(r.o,r.kind,goal) then return false end
    local got=snapshot(r.o,r.kind)
    if not got or not eq(got,goal) then return false end
    s[k]=nil; return true
end
-- Capture actual native readback. For file textures a file path may become
-- a file ID; the accepted observed ID is the receipt (not the requested path).
-- Keep original UV/slice state as a group when changing a native atlas.
local function claim(s,k,o,kind,want)
    if not want then return release(s,k) end
    local r=s[k]
    if r and r.o~=o then if not release(s,k) then return false end; r=nil end
    local now=snapshot(o,kind)
    if not now then return false,r and not r.uncertain and eq(r.want,want) and "unreadable" end
    if r and eq(now,r.last) and eq(want,r.want) then return true end
    local base=r and eq(now,r.last) and r.base or now
    if eq(now,want) then return true end
    local ok=put(o,kind,want)
    local got=snapshot(o,kind)
    local accepted=ok and got and (eq(got,want) or (kind=="texture" and want[1]=="file" and got[1]=="file" and not eq(now,got)))
    if accepted then s[k]={o=o,kind=kind,base=base,last=got,want=want}; return true end
    if got and not eq(now,got) then
        s[k]={o=o,kind=kind,base=base,last=got,want=want}
        release(s,k)
    elseif not got then
        -- Do not forget a write just because its verification became secret.
        -- Roll back synchronously while no other writer could have intervened.
        put(o,kind,base)
        local after=snapshot(o,kind)
        if after and eq(after,base) then s[k]=nil
        else s[k]={o=o,kind=kind,base=base,last=after,want=want,uncertain=true} end
    end
    return false
end
local function releaseGroup(s,prefix)
    local ok=true
    -- Texture restoration can reset UV and slice parameters. Restore those
    -- alongside their owning texture using the exact native baseline below.
    for k in pairs(s) do if k:sub(1,#prefix)==prefix then if not release(s,k) then ok=false end end end
    return ok
end
local function readTexture(o,edge)
    local t=snapshot(o,"texture"); if not t then return end
    local uv=edge and snapshot(o,"uv") or nil
    -- StatusBar controls its fill UV dynamically. Do not capture/reset it.
    if edge and not uv then return end
    local slice=edge and snapshot(o,"slice") or nil
    return {tex=t,uv=uv,slice=slice}
end
local function sameTexture(a,b)
    return a and b and eq(a.tex,b.tex) and eq(a.uv,b.uv) and eq(a.slice,b.slice)
end
local function replaceTexture(s,k,o,path,edge)
    local r=s[k]
    local function restore(rec)
        local now=readTexture(rec.o,rec.edge)
        if not now then return false end
        if rec.uncertain then
            if sameTexture(now,rec.base) then return true end
            if not rec.last then
                if not eq(now.tex,rec.appliedTex) and (now.tex[1]~="file" or now.tex[2]~=rec.path) then
                    -- No proven ownership of a foreign file/atlas. There is
                    -- no safe reason to overwrite it once another turn runs.
                    return true
                end
                rec.last=now
            end
        end
        if not eq(now.tex,rec.last.tex) then return true end
        -- A third party/native relayout can alter UV or slice margins without
        -- changing the texture. Preserve those newly observed properties,
        -- rather than either leaking our file or replaying stale dimensions.
        local uv=eq(now.uv,rec.last.uv) and rec.base.uv or now.uv
        local slice=eq(now.slice,rec.last.slice) and rec.base.slice or now.slice
        if not put(rec.o,"texture",rec.base.tex) then return false end
        local got=readTexture(rec.o,rec.edge)
        if not got or not eq(got.tex,rec.base.tex) then return false end
        if uv and not eq(got.uv,uv) and not put(rec.o,"uv",uv) then
            -- Retain a recoverable baseline if the UV restore is denied.
            rec.last=got; return false
        end
        if slice and not eq(got.slice,slice) and not put(rec.o,"slice",slice) then
            rec.last=readTexture(rec.o,rec.edge) or got; return false
        end
        return sameTexture(readTexture(rec.o,rec.edge),{tex=rec.base.tex,uv=uv,slice=slice})
    end
    if r and (not path or o~=r.o) then
        if not restore(r) then return false end
        s[k]=nil; r=nil
    end
    if not path then return true end
    local now=readTexture(o,edge)
    if not now then return false,r and (not r.uncertain or r.nativeResetConfirmed) and r.path==path and "unreadable" end
    if r and sameTexture(now,r.last) and not r.uncertain and r.path==path then return true end
    local base=now
    if r and r.last and eq(now.tex,r.last.tex) then
        base={tex=r.base.tex,uv=eq(now.uv,r.last.uv) and r.base.uv or now.uv,
            slice=eq(now.slice,r.last.slice) and r.base.slice or now.slice}
    end
    local ok=put(o,"texture",{"file",path})
    if edge and ok then
        ok=write(o,"SetTexCoord",0,1,0,1)
        if now.slice then ok=write(o,"SetTextureSliceMargins",0,0,0,0) and ok end
    end
    local got=readTexture(o,edge)
    if got then s[k]={o=o,edge=edge,path=path,base=base,last=got} end
    -- Verify the atlas was replaced, rather than silently composing old art.
    if ok and got and got.tex[1]=="file" and (got.tex[2]==path or not eq(now.tex,got.tex)
        or (r and r.last and eq(now.tex,r.last.tex) and r.path==path)) then return true end
    if not got then
        -- Capture an uncertain receipt before attempting immediate rollback.
        -- Cosmetics can still be restored in combat whenever accessible.
        local rec={o=o,edge=edge,path=path,base=base,last=nil,uncertain=true,appliedTex=snapshot(o,"texture")}
        s[k]=rec
        put(o,"texture",base.tex)
        if base.uv then put(o,"uv",base.uv) end
        if base.slice then put(o,"slice",base.slice) end
        local after=readTexture(o,edge)
        if sameTexture(after,base) then s[k]=nil elseif after and not eq(after.tex,base.tex) then rec.last=after end
    elseif restore(s[k]) then s[k]=nil end
    return false
end
local function restoreTextures(s,prefix)
    local ok=true
    for k in pairs(s) do if k:sub(1,#prefix)==prefix and not replaceTexture(s,k,nil,nil) then ok=false end end
    return ok
end

-- Genuine shared unit-frame materials: Classic uses ResourceFill, the single
-- MeterChannel recess and its mask; Modern has the neutral graphite rim and
-- flat fill. No timer bevels, repeated bars or duplicated native backgrounds.
local art=setmetatable({}, {__mode="k"})
local metals={elite={.98,.77,.32},rare={.76,.86,.96},rareelite={.92,.81,.55},worldboss={1,.69,.21}}
local rimKeys={"top","bottom","left","right"}
local function allPoints(t,bar) t:SetAllPoints(bar) end
local function initArt(bar)
    -- Resume the same private texture pack after a partial allocation
    -- failure, rather than leaking another pack on each attempt.
    local p=art[bar] or {masks={}}
    art[bar]=p
    local function tex(k,layer,sublevel)
        local t=p[k]
        if not t then t=bar:CreateTexture(nil,layer,nil,sublevel);p[k]=t end
        t:Hide()
        return t
    end
    local channel=tex("channel","BACKGROUND",-7)
    channel:SetTexture(Dock.Theme and Dock.Theme.MeterChannel or media.."MeterChannel.tga")
    allPoints(channel,bar)
    local well=tex("well","BACKGROUND",-6)
    allPoints(well,bar)
    if Dock.Theme and Dock.Theme.Color then Dock.Theme.Color(well,"SetColorTexture","meterWell",0,0,0,0)
    else well:SetColorTexture(0,0,0,.25) end
    local mask=p.mask
    if not mask then mask=bar:CreateMaskTexture();p.mask=mask end
    mask:SetTexture(Dock.Theme and Dock.Theme.MeterMask or media.."MeterMask.tga","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    allPoints(mask,bar); if not p.wellMasked then well:AddMaskTexture(mask); p.wellMasked=true end
    local track=tex("track","BACKGROUND",-5);track:SetColorTexture(.055,.05,.06,1);allPoints(track,bar)
    for _,key in ipairs(rimKeys) do
        local t=tex(key,"ARTWORK",4); t:SetColorTexture(.20,.20,.20,1)
        if key=="top" or key=="bottom" then
            local edge=key:upper(); local y=key=="top" and 1 or -1
            t:SetPoint(edge.."LEFT",bar,edge.."LEFT",-1,y);t:SetPoint(edge.."RIGHT",bar,edge.."RIGHT",1,y);t:SetHeight(1)
        else
            local edge=key:upper();local x=key=="left" and -1 or 1
            t:SetPoint("TOP"..edge,bar,"TOP"..edge,x,0);t:SetPoint("BOTTOM"..edge,bar,"BOTTOM"..edge,x,0);t:SetWidth(1)
        end
    end
    local split=tex("split","ARTWORK",4);split:SetColorTexture(.20,.20,.20,.8)
    split:SetPoint("TOPRIGHT",bar,"TOPRIGHT",0,-1);split:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",0,1);split:SetWidth(1)
    local rank=tex("rank","ARTWORK",5); rank:SetPoint("TOPRIGHT",bar,"TOPRIGHT",0,0);rank:SetSize(8,1)
    local sel=tex("sel","OVERLAY",0)
    sel:SetPoint("TOPLEFT",bar,"TOPLEFT",-2,2);sel:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",2,-2)
    p.ready=true
    return p
end
-- The acquired native health/cast child may be safe for purely
-- decorative, private Texture regions even while the native base's C++
-- hit-test/positioning state is locked. Require exact current ownership and
-- a public non-protected visual child before allocating during combat.
local function visualAllocAllowed(bar)
    if get(bar,"IsProtected")~=false then return false end
    local holder=get(bar,"GetParent")
    if not valid(holder) then return false end
    local frame=get(holder,"GetParent")
    if not valid(frame) then return false end
    local plate=get(frame,"GetParent")
    if not valid(plate) or field(plate,"UnitFrame")~=frame then return false end
    return (field(frame,"HealthBarsContainer")==holder and field(holder,"healthBar")==bar)
        or (field(frame,"CastBarsContainer")==holder and field(holder,"castBar")==bar)
end
local function getArt(bar,preview)
    if not valid(bar) then return end
    local p=art[bar]
    if p and p.ready then return p end
    local locked=not preview and combat()
    if locked and not visualAllocAllowed(bar) then return nil,"combat visual allocation unavailable" end
    -- An actual rejected allocation/initialization is retried only once
    -- outside combat, using the already-created regions. No event-rate
    -- retry loop or repeat allocation of an incomplete pack.
    if p and (locked or p.failedOOC) then return nil,"visual pack awaiting safe retry" end
    local ok,v=pcall(initArt,bar)
    if ok then return v end
    p=art[bar]
    if p then p.failedOOC=not locked end
    return nil,"visual initialization denied"
end
local function setShown(o,yes)
    local was=get(o,"IsShown")
    if was==yes then return true end
    return write(o,yes and "Show" or "Hide")
end
-- A level readout is a terminal segment of the SAME skin, not a second
-- badge. Extend the owned backdrop/mask/outer rim across the reserved native
-- space without resizing or recolouring the genuine health fill. Native
-- level/frame hit geometry, cast and aura positions remain unchanged.
local function setExtent(p,bar,extra,style)
    extra=number(extra) and math.max(0,extra) or 0
    if p.extent~=extra then
        for _,key in ipairs({"channel","well","mask","track"}) do
            p[key]:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",extra,0)
        end
        p.sel:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",extra+2,-2)
        p.top:SetPoint("TOPRIGHT",bar,"TOPRIGHT",extra+1,1)
        p.bottom:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",extra+1,-1)
        p.right:SetPoint("TOPRIGHT",bar,"TOPRIGHT",extra+1,0)
        p.right:SetPoint("BOTTOMRIGHT",bar,"BOTTOMRIGHT",extra+1,0)
        p.rank:SetPoint("TOPRIGHT",bar,"TOPRIGHT",extra,0)
        p.extent=extra
    end
    if p.split then
        if style=="classic" then p.split:SetColorTexture(.29,.25,.20,.85)
        else p.split:SetColorTexture(.20,.20,.20,.9) end
        setShown(p.split,extra>0)
    end
end
local function hasMask(t,mask)
    local n=get(t,"GetNumMaskTextures")
    if not number(n) or n<0 or n>32 or type(field(t,"GetMaskTexture"))~="function" then return end
    for i=1,n do
        local ok,v=call(t,"GetMaskTexture",i)
        if not ok or not public(v) then return end
        if v==mask then return true end
    end
    return false
end
local function syncMasks(p,desired)
    if not p or not p.mask then return false end
    local ok=true
    for t in pairs(p.masks) do
        if not desired[t] then
            if valid(t) and (hasMask(t,p.mask)==false or (write(t,"RemoveMaskTexture",p.mask) and hasMask(t,p.mask)~=true)) then
                p.masks[t]=nil else ok=false end
        end
    end
    for t in pairs(desired) do
        -- A readable optional subregion is not automatically a maskable
        -- Texture. Never claim an "uncertain" receipt for a missing setter:
        -- it could not have run, and the absent remover would poison Modern.
        local capable=valid(t) and type(field(t,"AddMaskTexture"))=="function"
            and type(field(t,"RemoveMaskTexture"))=="function"
        if capable then
            local present=hasMask(t,p.mask)
            if p.masks[t]~=true or present==false then
                local written=present==true or write(t,"AddMaskTexture",p.mask)
                local after=hasMask(t,p.mask)
                if after==true or (written and after~=false) then p.masks[t]=true
                elseif after==nil then p.masks[t]="uncertain";ok=false -- actual attempted setter; unique mask
                else p.masks[t]=nil;ok=false end
            end
        else ok=false end
    end
    return ok
end
local function hideArt(bar)
    local p=art[bar]; if not p then return true end
    if not valid(bar) then return false end
    local ok=true
    for _,key in ipairs({"channel","well","track","rank","sel","top","bottom","left","right","split"}) do
        if p[key] and not setShown(p[key],false) then ok=false end
    end
    if p.mask and not syncMasks(p,{}) then ok=false end
    p.mode=nil
    return ok
end
local function pathFor(style,level)
    -- Same restrained feathered halo for our two skins. Native tint decides
    -- target/focus color. No opaque white edge or replacement targeting state.
    return media..(level and "PlateLevelGlow.tga" or "PlateSelectionGlow.tga")
end
local function stateColor(state)
    local c
    if state=="target" then c=NAMEPLATE_BORDER_TARGET_COLOR
    elseif state=="focus" then c=NAMEPLATE_BORDER_FOCUS_TARGET_COLOR end
    local r,g,b=field(c,"r"),field(c,"g"),field(c,"b")
    if number(r) and number(g) and number(b) then return r,g,b end
    if state=="focus" then return .55,.83,1 end
    if state=="hover" then return .95,.95,.95 end
    return 1,.92,.23
end
local function selection(p,style,state)
    if state~="target" and state~="focus" and state~="hover" then setShown(p.sel,false);return end
    if p.selectionStyle~=style then p.sel:SetTexture(pathFor(style,false));p.selectionStyle=style end
    local r,g,b=stateColor(state);p.sel:SetVertexColor(r,g,b,state=="hover" and .65 or 1);p.sel:Show()
end
local function paint(p,style,rank,state)
    if p.mode~=style then
        setShown(p.channel,style=="classic");setShown(p.well,style=="classic");setShown(p.track,style=="modern")
        for _,key in ipairs(rimKeys) do setShown(p[key],style=="modern") end
        p.mode=style
    end
    local metal=metals[rank]
    if metal then
        if p.metal~=metal then p.rank:SetColorTexture(metal[1],metal[2],metal[3],1) end
        p.rank:Show()
    else p.rank:Hide() end
    p.metal=metal
    selection(p,style,state)
end
local function fillPath(style)
    return style=="classic" and (Dock.Theme and Dock.Theme.ResourceFill or media.."ResourceFill.tga") or white
end
function Style:PaintPreview(bar,style,visible,rank,state,kind)
    if not visible or (style~="classic" and style~="modern") then hideArt(bar);return end
    local p=getArt(bar,true); if not p then return end
    local t=get(bar,"GetStatusBarTexture")
    -- Preview has its own stock/cast textures; the native simulation sets
    -- casting-state atlas before this call. Never turn a shield into a gold fill.
    if kind~="cast" and valid(t) then write(t,"SetTexture",fillPath(style)) end
    local desired={}
    if style=="classic" and valid(t) then desired[t]=true end
    syncMasks(p,desired)
    paint(p,style,rank,kind~="cast" and state or nil)
end

local BOSS_RANK_ATLAS="ui-hud-nameplates-levelindicator-skull"
local atlasRank={
    ["nameplates-icon-elite-gold"]="elite",
    ["nameplates-icon-elite-silver"]="rareelite",
    ["UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star"]="rare",
}
function Style:RankFor(frame)
    local c=field(frame,"ClassificationFrame")
    if valid(c) and get(c,"IsShown")==true then return atlasRank[field(c,"classificationAtlasElement")] end
end

local levelArt=setmetatable({}, {__mode="k"})
local function hideLevelArt(level)
    if not level then return true end
    local p=levelArt[level];if not p then return true end
    if not valid(level) then return false end
    local bgOK=setShown(p.bg,false);local selOK=setShown(p.sel,false);return bgOK and selOK
end
local function levelFile(style)
    return style=="classic" and (Dock.Theme and Dock.Theme.MeterChannel or media.."MeterChannel.tga") or media.."PlateLevelModern.tga"
end
local function metrics(level,hp,opts)
    local w=get(level,"GetWidth")
    if not number(w) or w<1 or w>200 then w=field(NamePlateSetupOptions,"playerLevelDiffWidth") end
    if not number(w) or w<1 or w>200 then w=28 end
    local h=get(hp,"GetHeight")
    if not number(h) or h<1 or h>200 then
        local base=field(NamePlateSetupOptions,"healthBarHeight")
        if not number(base) or base<1 or base>200 then base=13 end
        local pct=opts and field(opts,"height");if not number(pct) then pct=100 end
        h=base*pct/100
    end
    return w,h
end
local function levelPad(level,hp,style,w)
    local p=levelArt[level]
    if not p then
        if combat() then return end
        local function create()
            local b=level:CreateTexture(nil,"BACKGROUND",nil,0);local t=level:CreateTexture(nil,"OVERLAY",nil,0)
            b:Hide();t:Hide();return {bg=b,sel=t}
        end
        local ok,v=pcall(create);if not ok then return end;p=v;levelArt[level]=p
    end
    -- Both corners relative to HP guarantee its exact height regardless of
    -- native fixed level-frame height. Only the public configured level width
    -- sets horizontal space; the actual native level FRAME never moves.
    if p.hp~=hp or p.width~=w or p.centerFallback then
        if not write(p.bg,"ClearAllPoints") or not write(p.bg,"SetPoint","TOPLEFT",hp,"TOPRIGHT",2,0)
            or not write(p.bg,"SetPoint","BOTTOMRIGHT",hp,"BOTTOMRIGHT",w+5,0)
            or not write(p.sel,"ClearAllPoints") or not write(p.sel,"SetPoint","TOPLEFT",p.bg,"TOPLEFT",-2,2)
            or not write(p.sel,"SetPoint","BOTTOMRIGHT",p.bg,"BOTTOMRIGHT",2,-2) then
            hideLevelArt(level);return
        end
        p.hp,p.width,p.centerFallback=hp,w,false
    end
    if p.style~=style then
        if not write(p.bg,"SetTexture",levelFile(style)) or not write(p.bg,"SetTexCoord",0,1,0,1)
            or not write(p.sel,"SetTexture",pathFor(style,true)) or not write(p.sel,"SetTexCoord",0,1,0,1) then
            hideLevelArt(level);return
        end
        p.style=style
    end
    return p
end
-- Only exact pinned native glyphs use deterministic fallback: level glyphs
-- with their known stock anchors/sizing, and the classification indicator
-- with its fixed 20x20 XML size. The client's separate ClassificationFrame
-- scale is not changed. Restricted reads retain an exact restoration recipe.
local function knownGlyphProperty(s,k,o,kind,want,base)
    if not valid(o) then return false end
    local now=snapshot(o,kind)
    if now then
        local ok=claim(s,k,o,kind,want)
        local r=s[k]
        -- Rank's stock texture size remains known even when ownership began
        -- with a readable snapshot and subsequent PvP/combat reads go secret.
        if k=="rankIconSize" and r and r.o==o and eq(r.base,base) then r.knownGlyphProperty=true end
        return ok
    end
    local old=s[k]
    if old and old.o~=o then if not release(s,k) then return false end;old=nil end
    if not put(o,kind,want) then return false end
    local got=snapshot(o,kind)
    if got and not eq(got,want) then return false end
    s[k]={o=o,kind=kind,base=old and old.base or base,last=want,want=want,knownGlyphProperty=true}
    return true
end
-- Preserve the native rank atlas and its parent scale/position. WoW's own
-- classification mixin prioritises PvP and raid icons; only the three
-- explicitly recognised rank atlases may receive this cosmetic size boost.
local function paintRankIcon(state,frame,enabled)
    local key="rankIconSize"
    local c=field(frame,"ClassificationFrame")
    if not enabled or not valid(c) or get(c,"IsShown")~=true then
        return release(state.props,key)
    end
    local icon=field(c,"classificationIndicator")
    local atlas=field(c,"classificationAtlasElement")
    if not atlasRank[atlas] or not valid(icon) or get(icon,"IsShown")==false then
        return release(state.props,key)
    end
    local actual=get(icon,"GetAtlas")
    local bossReceipt=state.props.rankBossAtlas
    local ownedBoss=actual==BOSS_RANK_ATLAS and bossReceipt and bossReceipt.o==icon
    if actual and not atlasRank[actual] and not ownedBoss then return release(state.props,key) end
    -- These are the actual unscaled 20x20 texture dimensions in Camelot XML.
    -- Native ClassificationFrame:SetScale still supplies the user's size.
    return knownGlyphProperty(state.props,key,icon,"size",{27,27},{20,20})
end
local function centerLevel(state,level,bg,p,w,h)
    local text=field(level,"playerLevelDiffText")
    local skull=field(level,"highLevelTexture")
    local center={p.bg,"CENTER",0,0};local stock={bg,"CENTER",0,0}
    local textOK=not valid(text) or knownGlyphProperty(state.props,"levelTextCenter",text,"center",center,stock)
    local skullOK=not valid(skull) or knownGlyphProperty(state.props,"levelSkullCenter",skull,"center",center,stock)
    if valid(skull) then
        local baseline=field(NamePlateSetupOptions,"playerLevelDiffHeight")
        if not number(baseline) or baseline<1 or baseline>100 then baseline=18 end
        -- Native atlas has generous transparent padding; a visibly legible
        -- skull is slightly taller than the bar, not another tiny glyph.
        local side=math.min(40,math.max(24,math.floor(math.max(h*1.8,baseline*1.4)+.5)))
        knownGlyphProperty(state.props,"levelSkullSize",skull,"size",{side,side},{baseline,baseline})
    end
    local skullShown=get(skull,"IsShown")==true
    if not textOK and not skullShown or not skullOK and skullShown then
        -- If the actual glyph setter is denied, align our close same-height
        -- pad to the stock glyph center rather than leave it looking high.
        if write(p.bg,"ClearAllPoints") and write(p.bg,"SetPoint","CENTER",bg,"CENTER",-1.5,0) and write(p.bg,"SetSize",w+3,h) then
            p.centerFallback=true
        end
        return false
    end
    return true
end
local function suppressLevelTexture(s,key,t)
    local now=snapshot(t,"alpha")
    if now then return claim(s,key,t,"alpha",{0}),true end
    if not valid(t) or get(t,"GetObjectType")~="Texture" then return false,false end
    local old=s[key]
    if old and old.o~=t then if not release(s,key) then return false,false end;old=nil end
    -- Native XML for playerLevelDiffIcon and selectedBorder has no alpha
    -- override, and its mixin changes visibility/color, not alpha. Use the
    -- pinned baseline only when this exact native property is inaccessible.
    -- Do not require a getter roundtrip to permit cosmetic work, but report
    -- acceptance as unverified until the readback is available.
    if not write(t,"SetAlpha",0) then return false,false end
    local got=snapshot(t,"alpha")
    if got and not eq(got,{0}) then return false,true end
    s[key]={o=t,kind="alpha",base=old and old.base or {1},last={0},want={0},knownLevelAlpha=true}
    return true,got~=nil
end
local function badgeSelection(level,hp,border)
    local target,focus=get(level,"IsTarget"),get(level,"IsFocus")
    if target==nil then target=get(hp,"IsTarget") end
    if focus==nil then focus=get(hp,"IsFocus") end
    local state=target==true and "target" or target==false and focus==true and "focus" or nil
    if target==false and focus==false then return true,false end
    local shown=get(border,"IsShown")
    if not state and shown==false then return true,false end
    -- Preserve native vertex color when it is readable. Target/focus have
    -- distinct colors on Camelot; never tint the actual level/skull text.
    local rgb=vector(border,"GetVertexColor")
    if rgb and number(rgb[1]) and number(rgb[2]) and number(rgb[3]) and (state or shown==true) then
        return true,true,rgb[1],rgb[2],rgb[3]
    end
    if state then
        local c=field(NamePlateConstants,state=="focus" and "FOCUS_TARGET_BORDER_COLOR" or "TARGET_BORDER_COLOR")
        local r,g,b=field(c,"r"),field(c,"g"),field(c,"b")
        if number(r) and number(g) and number(b) then return true,true,r,g,b end
        if state=="focus" then return true,true,1,.49,.039 end
        return true,true,1,1,1
    end
    return false,false
end
local active=setmetatable({}, {__mode="k"})
local pending={}
local healthArt=setmetatable({}, {__mode="k"})
local healthPending={}
-- Test-only aggregate diagnostics. No names, tokens, values, timers or logs.
local healthCounts, healthTrail={},{}
local testDiagnostic=type(addonName)=="string" and addonName:sub(-4)=="Test"
function Style:HealthNote(reason)
    if not testDiagnostic then return end
    healthCounts[reason]=math.min(9999,(healthCounts[reason] or 0)+1)
    local last=healthTrail[#healthTrail]
    if last and last.reason==reason then last.count=math.min(9999,last.count+1)
    else
        if #healthTrail>=12 then table.remove(healthTrail,1) end
        healthTrail[#healthTrail+1]={reason=reason,count=1}
    end
end
function Style:HealthDiagnostic()
    local result={};for k,v in pairs(healthCounts) do result[k]=v end;return result
end
if testDiagnostic and type(SlashCmdList)=="table" then
    local key=addonName:upper().."PLATEHEALTH"
    _G["SLASH_"..key.."1"]="/fdtplatehealth"
    SlashCmdList[key]=function(message)
        if message=="reset" then
            healthCounts,healthTrail={},{}
            print(addonName.." plate health diagnostic reset.")
            return
        end
        local lines={};for reason,count in pairs(healthCounts) do lines[#lines+1]=reason..": "..count end
        table.sort(lines)
        print(addonName.." plate health: "..(#lines>0 and table.concat(lines,"; ") or "No recorded events"))
        local trail={};for _,r in ipairs(healthTrail) do trail[#trail+1]=r.reason.." ("..r.count..")" end
        if #trail>0 then print("Recent: "..table.concat(trail," > ")) end
    end
end
-- 71619 NamePlateUnitFrameMixin:UpdateAnchors rewrites its static health
-- texture (stock Classic file or stock Modern atlas). A post-hook proves
-- the write occurred; remember just that exact public native recipe.
function Style:NativeHealthReset(frame,plate)
    local s=healthArt[frame]
    if not s or s.plate~=plate or healthPending[frame] or not valid(frame) or not valid(plate) then return end
    local bar=field(field(frame,"HealthBarsContainer"),"healthBar")
    local receipt=s.textures.hpFill
    local fill=field(bar,"barTexture")
    local classic=field(NamePlateSetupOptions,"useClassicHealthBar")
    if not receipt or not valid(bar) or bar~=s.bar or fill~=receipt.o or not valid(fill) or type(classic)~="boolean" then return end
    s.nativeHealthReset={o=fill,base={tex=classic and {"file","Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"}
        or {"atlas","UI-HUD-CoolDownManager-Bar"}}}
    self:HealthNote("native static fill reset")
end
local function restoreSkin(state,prefix)
    local ok=true
    if prefix=="hp" or prefix=="" then state.nativeHealthReset=nil end
    if (prefix=="hp" or prefix=="") and state.bar then
        if hideArt(state.bar) then state.bar=nil else ok=false end
    end
    if (prefix=="cast" or prefix=="") and state.cast then
        if hideArt(state.cast) then state.cast=nil else ok=false end
    end
    if (prefix=="level" or prefix=="") and state.level then
        if hideLevelArt(state.level) then state.level=nil else ok=false end
    end
    if not restoreTextures(state.textures,prefix) then ok=false end
    if not releaseGroup(state.props,prefix) then ok=false end
    return ok
end
local function finish(frame,state,plate)
    local isHealth=healthArt[frame]==state
    local owners=isHealth and healthArt or active
    local waiting=isHealth and healthPending or pending
    -- A pool handoff can reparent the same UnitFrame to a new accessible root.
    -- Never access a child through a forbidden current parent.
    local parent=get(frame,"GetParent")
    if plate and valid(plate) and field(plate,"UnitFrame")==frame and parent==plate then state.plate=plate end
    if not valid(frame) or not valid(state.plate) or (parent and parent~=state.plate) then waiting[frame]=state;return false end
    if not restoreSkin(state,"") then waiting[frame]=state;return false end
    waiting[frame]=nil;owners[frame]=nil;return true
end
local chrome={"bgTexture","Background","background","Border","border","BorderTexture"}
local function hideChrome(state,prefix,owner,confirm,frame,unit)
    local ok=true
    for _,key in ipairs(chrome) do
        local t=field(owner,key)
        if t and not valid(t) then ok=false
        elseif get(t,"GetObjectType")=="Texture" then
            local accepted,reason=claim(state.props,prefix..key,t,"alpha",{0})
            -- An optional backplate with an unchanged, previously verified
            -- receipt can be left as-is. No write to an unreadable region.
            if not accepted and not (reason=="unreadable" and confirm and confirm(frame,state.plate,state.role,unit)) then ok=false end
        end
    end
    return ok
end
local function skinBorder(state,prefix,owner,style,level)
    local border=field(owner,"selectedBorder")
    if not valid(border) then return false end
    -- The border texture and its anchors are separate capabilities. When the
    -- client protects an anchor, still use the correct art at the stock
    -- location; never discard the otherwise functioning health skin/size.
    -- Texture-only substitution: keep WoW's visibility, vertex tint and
    -- original anchors. Even when a point getter is restricted this avoids a
    -- hard white box. Atlas restores rejoin the native texture/coordinates.
    local path=pathFor(style,level)
    local changed=replaceTexture(state.textures,prefix.."Border",border,path,true)
    if not changed then changed=replaceTexture(state.textures,prefix.."Border",border,path,false) end
    return changed
end
local function readState(hp)
    local target,focus=get(hp,"IsTarget"),get(hp,"IsFocus")
    if target==true then return "target" end
    if target==false and focus==true then return "focus" end
end
-- A native selection tick usually changes only visibility/tint. Verify
-- actual texture ownership before skipping the full repair path.
function Style:RefreshSelection(frame,plate,bar,verifyOnly)
    local s=healthArt[frame]
    if not s or not s.drawStyle or healthPending[frame] or s.plate~=plate or s.nativeHealthReset then return false end
    local holder=field(frame,"HealthBarsContainer")
    local known,widgets=pcall(function() return frame.widgetsOnlyMode end)
    if not known or not public(widgets) or widgets or not valid(holder) then return false end
    local hp=field(holder,"healthBar")
    local fill=s.textures.hpFill
    if not valid(hp) or s.bar~=hp or (bar and bar~=hp) or not fill or fill.uncertain
        or get(frame,"IsShowOnlyName")~=false
        or get(hp,"GetStatusBarTexture")~=fill.o or not valid(fill.o)
        or not sameTexture(readTexture(fill.o,false),fill.last) then return false end
    -- Recover a previously rejected backdrop on a native callback without
    -- rebuilding layout or reapplying the fill.
    local bg=field(hp,"bgTexture")
    local alpha=valid(bg) and get(bg,"GetAlpha")
    -- One recovery attempt between real repaints. A permanently denied
    -- setter must not run on every hover, selection or damage tick.
    if not s.backdropTried and (s.backdropPending or (number(alpha) and alpha~=0)) then
        local barOK=hideChrome(s,"hpBar",hp)
        local holderOK=hideChrome(s,"hpHolder",field(frame,"HealthBarsContainer"))
        s.backdropPending=not barOK or not holderOK
        s.backdropTried=s.backdropPending
    end
    local pack=art[hp]
    if not pack or pack.mode~=s.drawStyle or (s.drawStyle=="classic"
        and (pack.masks[fill.o]~=true or hasMask(fill.o,pack.mask)==false)) then return false end
    if bar or verifyOnly then
        local border=field(hp,"selectedBorder")
        local receipt=s.textures.hpBorder
        if border and (not receipt or receipt.uncertain or receipt.o~=border or not valid(border)
            or not sameTexture(readTexture(border,receipt.edge),receipt.last)) then return false end
        if verifyOnly then return true end
        local fallback=(not border or get(hp,"ShouldUseSelectedBorder")==false) and readState(hp) or nil
        selection(pack,s.drawStyle,fallback)
    end
    return true
end
local function paintHealth(state,frame,hp,holder,style,rank,levelExtra,confirm,unit)
    local p,why=getArt(hp)
    if not p then Style:HealthNote(why or "health art unavailable");return false end
    if state.bar and state.bar~=hp and not restoreSkin(state,"hp") then Style:HealthNote("old health owner pending");return false end
    state.bar=hp
    local f=get(hp,"GetStatusBarTexture")
    local reset=state.nativeHealthReset;state.nativeHealthReset=nil
    local prior=state.textures.hpFill
    if not valid(f) and prior and field(hp,"barTexture")==prior.o and valid(prior.o)
        and confirm and confirm(frame,state.plate,state.role,unit) then
        -- The explicit native texture field is the identical prior owned fill.
        f=prior.o
    end
    -- The native fill is static art on a genuine StatusBar; preserve its
    -- native colour and measurements. No replacement health calculations.
    local filled,reason=replaceTexture(state.textures,"hpFill",f,fillPath(style),false)
    if not filled then
        -- The confirmed fill itself can become unreadable. Defer this paint;
        -- restoring masks, border and backdrop would dismantle a working bar.
        if reason~="unreadable" or not confirm or not confirm(frame,state.plate,state.role,unit) then
            Style:HealthNote("fill paint unavailable")
            return false
        end
        if reset and reset.o==f and prior and prior.o==f and valid(f) then
            -- Native has actually reset this previously verified fill. Its
            -- public static recipe is exact, even if the resulting texture
            -- getter is temporarily opaque. No protected state/data read.
            prior.base=reset.base
            if not write(f,"SetTexture",fillPath(style)) then
                Style:HealthNote("native fill repaint denied")
                return false
            end
            local got=readTexture(f,false)
            if got and not (eq(got.tex,prior.last.tex) or (got.tex[1]=="file" and got.tex[2]==prior.path)) then
                Style:HealthNote("native fill repaint not accepted")
                return false
            end
            -- Keep earlier verified custom receipt for safe later compare-
            -- before-restore, even if this write could not be read back.
            prior.uncertain=not got
            prior.nativeResetConfirmed=true
            if got then prior.last=got end
            Style:HealthNote(got and "native fill repainted" or "native fill repainted; readback unavailable")
        else
            Style:HealthNote("fill read deferred")
            return true
        end
    end
    local desired={}
    if style=="classic" then
        for _,t in pairs({f,field(hp,"deselectedOverlay"),field(frame,"selectionHighlight"),field(frame,"aggroFlash"),
            field(hp,"myHealPrediction"),field(hp,"otherHealPrediction"),field(hp,"totalAbsorb"),field(hp,"totalAbsorbOverlay"),field(hp,"myHealAbsorb")}) do
            if valid(t) then desired[t]=true end
        end
    end
    local masksOK=syncMasks(p,desired)
    -- Native secondary effects are independent. A denied optional absorb or
    -- overlay mask must not suppress the whole health skin. The primary
    -- Classic fill mask is essential; Modern must remove our old masks.
    if (style=="classic" and p.masks[f]~=true) or (style=="modern" and not masksOK) then
        Style:HealthNote("health mask unavailable");return false
    end
    -- Backdrops are cosmetic. A denied layer cannot revoke the fill.
    local barOK=hideChrome(state,"hpBar",hp,confirm,frame,unit)
    local holderOK=hideChrome(state,"hpHolder",holder,confirm,frame,unit)
    state.backdropTried=nil
    state.backdropPending=not barOK or not holderOK
    if state.backdropPending then
        Style:HealthNote("health backdrop unavailable")
    end
    -- Important: actual FULL bar target/focus border, not selectionHighlight
    -- (an additive cue anchored to current health). WoW continues setting
    -- visibility/vertex colour, so the outline remains full at low HP.
    skinBorder(state,"hp",hp,style,false)
    setExtent(p,hp,0,style)
    -- If even texture access is denied, retain the native selection cue;
    -- do not turn the entire plate back to Native for one optional layer.
    -- WoW's stock Classic setting disables selectedBorder. When using a custom
    -- skin provide the same full rim from its readable native target/focus
    -- state instead, without changing ShouldUseSelectedBorder or its rules.
    local fallback=(not field(hp,"selectedBorder") or get(hp,"ShouldUseSelectedBorder")==false) and readState(hp) or nil
    paint(p,style,rank,fallback)
    return true
end
local function nativeLevel(frame,opts,health,unit)
    if not health or (opts.level~="native" and opts.level~="auto") then return nil,"not requested" end
    local level=field(frame,"PlayerLevelDiffFrame")
    if not valid(level) then return nil,"native separate level unavailable" end
    local shown=get(level,"IsShown")
    if shown==false then return nil,"native separate level hidden" end
    if shown==nil and get(level,"ShouldDisplay",unit)==false then return nil,"native separate level hidden" end
    -- Unknown IsShown alone is not a reason to suppress an ordinary native
    -- badge's skin. Our private regions are attached to that exact level
    -- parent, so they disappear automatically whenever WoW hides its label.
    local bg=field(level,"playerLevelDiffIcon")
    if not valid(bg) then return nil,"native level art unavailable" end
    return level
end
local function paintLevel(state,level,style,opts,bar)
    if not valid(bar) or not valid(level) then return false,"native health or level unavailable" end
    local bg=field(level,"playerLevelDiffIcon")
    if not valid(bg) then return false,"native level art unavailable" end
    if state.level and state.level~=level and not restoreSkin(state,"level") then return false,"previous level restore pending" end
    state.level=level
    local w,h=metrics(level,bar,opts)
    local p=levelPad(level,bar,style,w)
    local hidden,verified=false,false
    if p then hidden,verified=suppressLevelTexture(state.props,"levelBGAlpha",bg) end
    local border=field(level,"selectedBorder")
    if not p or not hidden then
        -- Private pad creation or opacity suppression can be denied. Skin the
        -- actual stock badge at its own position rather than leaving it raw
        -- or covering a second native background with another layer.
        if p then hideLevelArt(level) end
        local restored=release(state.props,"levelBGAlpha")
        local applied=restored and replaceTexture(state.textures,"levelBG",bg,levelFile(style),true)
        if valid(border) then
            release(state.props,"levelBorderAlpha")
            replaceTexture(state.textures,"levelBorder",border,pathFor(style,true),true)
        end
        return applied,applied and "stock badge styled; close pad unavailable" or "native badge artwork unavailable"
    end
    replaceTexture(state.textures,"levelBG",nil,nil)
    setShown(p.bg,true)
    local centered=centerLevel(state,level,bg,p,w,h)
    local status=not centered and "close badge styled; native glyph centering unavailable" or verified and "close badge styled" or "close badge styled; opacity readback unavailable"
    local known,selected,r,g,b=badgeSelection(level,bar,border)
    if valid(border) and known then
        local suppressed=suppressLevelTexture(state.props,"levelBorderAlpha",border)
        if suppressed then
            replaceTexture(state.textures,"levelBorder",nil,nil)
            if selected then write(p.sel,"SetVertexColor",r,g,b,1) end
            setShown(p.sel,selected)
            return true,status
        end
    elseif not valid(border) and known then
        if selected then write(p.sel,"SetVertexColor",r,g,b,1) end
        setShown(p.sel,selected)
        return true,status
    end
    -- No readable native state or opacity setter: preserve the actual
    -- native selection cue. Its anchors/visibility/color are never changed.
    setShown(p.sel,false)
    if valid(border) then
        release(state.props,"levelBorderAlpha")
        replaceTexture(state.textures,"levelBorder",border,pathFor(style,true),true)
    end
    return true,"close badge styled; native selection retained"
end
local function paintCast(state,bar,style)
    if state.cast and state.cast~=bar and not restoreSkin(state,"cast") then return false end
    local p=getArt(bar); if not p then return false end
    state.cast=bar
    local f=get(bar,"GetStatusBarTexture")
    -- CastingBar changes its own fill atlas at interrupt/channel transitions;
    -- keep it, its Spark, BorderShield, ImportantCastIndicator, cast target,
    -- animations, icon, and text untouched. Classic clips only to its mask.
    local desired={}
    if style=="classic" and valid(f) then desired[f]=true end
    if not syncMasks(p,desired) or not hideChrome(state,"castStatic",bar) then return false end
    paint(p,style,nil,nil);return true
end
function Style:Restore(plate,frame)
    if not public(frame) or not frame then return true end
    local state=active[frame]
    local hp=healthArt[frame]
    local ok=not hp or finish(frame,hp,plate)
    if state then finish(frame,state,plate) end
    -- Layout owns its deferred edits through RetryRestores, independently
    -- of this frame's next artwork assignment.
    local l=layout("Restore",plate,frame)
    if l==false then self:HealthNote("layout restore deferred") end
    return ok
end
function Style:RetryRestores()
    for f,s in pairs(healthPending) do finish(f,s,get(f,"GetParent")) end
    for f,s in pairs(pending) do finish(f,s,get(f,"GetParent")) end
    layout("RetryRestores")
end
function Style:HasPendingRestores() return next(healthPending)~=nil or next(pending)~=nil or layout("HasPendingRestores")==true end
function Style:HasLimitedPlate(role) return layout("HasLimitedPlate",role)==true end
-- Read-only summaries for troubleshooting; no per-unit identity, names or
-- restricted values are exposed and no printing/polling is performed.
function Style:LevelStatus(role)
    local counts={}
    for _,s in pairs(active) do
        if (not role or s.role==role) and s.levelStatus then counts[s.levelStatus]=(counts[s.levelStatus] or 0)+1 end
    end
    return counts
end
-- WoW's real World Boss classification uses the same left gold
-- marker as Elite. For custom styles replace that existing atlas only,
-- rather than creating a new unit/marker or relocating the level glyph.
-- This is called before level layout so a verified left skull can absorb
-- the otherwise duplicate unknown-level skull.
function Style:ReleaseBossRank(plate,frame)
    local state=active[frame]
    if not state then return true end
    if state.plate~=plate or not valid(plate) or not valid(frame) or field(plate,"UnitFrame")~=frame then return false end
    return release(state.props,"rankBossAtlas")
end
function Style:PrepareBossRank(plate,frame,role,opts,unit)
    if not valid(plate) or not valid(frame) or field(plate,"UnitFrame")~=frame then return false end
    local state=active[frame]
    if state and (state.plate~=plate or pending[frame]) then return false end
    local boss=false
    if (role=="enemyNpc" or role=="friendlyNpc") and UnitClassification then
        local ok,c=pcall(UnitClassification,unit)
        boss=ok and public(c) and c=="worldboss"
    end
    local c=field(frame,"ClassificationFrame")
    local icon=field(c,"classificationIndicator")
    local actual=get(icon,"GetAtlas")
    local markerAlpha=get(c,"GetAlpha")
    local glyphAlpha=get(icon,"GetAlpha")
    local receipt=state and state.props.rankBossAtlas
    local existing=receipt and receipt.o==icon and not receipt.uncertain and actual==BOSS_RANK_ATLAS
    -- Native owns rarity visibility and raid/PvP marker precedence. Never
    -- invent a rank marker for an unknown/hidden/native-forbidden unit.
    local okWidget,widgets=pcall(function()return frame.widgetsOnlyMode end)
    if get(frame,"IsShowOnlyName")~=false or not okWidget or not public(widgets) or widgets==true
        or not boss or opts.rank=="hide" or (opts.style~="classic" and opts.style~="modern")
        or not valid(c) or not valid(icon) or get(c,"IsShown")~=true or get(icon,"IsShown")~=true
        or not number(markerAlpha) or markerAlpha<=0 or not number(glyphAlpha) or glyphAlpha<=0
        or field(c,"classificationAtlasElement")~="nameplates-icon-elite-gold"
        or (actual~="nameplates-icon-elite-gold" and not existing) then
        if state then self:ReleaseBossRank(plate,frame) end
        return false
    end
    if not state then state={plate=plate,props={},textures={}};active[frame]=state end
    if not claim(state.props,"rankBossAtlas",icon,"texture",{"atlas",BOSS_RANK_ATLAS}) then return false end
    -- Same classification footprint as Elite/Rare; do not alter its holder.
    if not knownGlyphProperty(state.props,"rankIconSize",icon,"size",{27,27},{20,20}) then
        self:ReleaseBossRank(plate,frame);return false
    end
    return get(icon,"GetAtlas")==BOSS_RANK_ATLAS
end
local function resolvedRank(frame,opts,unit)
    local rank=Style:RankFor(frame)
    if not rank and UnitClassification and unit then
        local ok,v=pcall(UnitClassification,unit)
        if ok and public(v) and v=="worldboss" then rank=v end
    end
    if opts.rank=="hide" then rank=nil end
    return rank
end
function Style:ApplyHealth(plate,frame,role,opts,unit,healthVisible)
    if not valid(plate) or not valid(frame) or not public(opts) or type(opts)~="table" then return end
    local state=healthArt[frame]
    if state and (state.plate~=plate or healthPending[frame]) then
        if not finish(frame,state,plate) then return end
        state=nil
    end
    local style=opts.style
    local only=get(frame,"IsShowOnlyName")
    local okWidget,widgets=pcall(function() return frame.widgetsOnlyMode end)
    -- A temporarily unreadable names-only result is not a request to remove
    -- artwork. Leave an already-painted ordinary plate untouched;
    -- an explicit native/hidden/widget state below still takes precedence.
    if only==nil and opts._fdConfirmAssignment and state and state.plate==plate and state.role==role
        and (style=="classic" or style=="modern")
        and healthVisible~=false and state.drawStyle==style
        and state.bar and state.bar==field(field(frame,"HealthBarsContainer"),"healthBar")
        and okWidget and public(widgets) and widgets~=true
        and opts._fdConfirmAssignment(frame,plate,role,unit) then return end
    if only~=false or not okWidget or not public(widgets) or widgets==true or (style~="classic" and style~="modern") then
        if state then finish(frame,state,plate) end
        return
    end
    local holder=field(frame,"HealthBarsContainer")
    local hp=field(holder,"healthBar")
    if healthVisible==false or not valid(holder) or not valid(hp) then
        if state then finish(frame,state,plate) end
        return
    end
    if not state then state={plate=plate,props={},textures={}};healthArt[frame]=state end
    state.role=role
    local rank=resolvedRank(frame,opts,unit)
    local confirm=opts._fdConfirmAssignment and state.drawStyle==style and state.bar==hp and opts._fdConfirmAssignment
    local previousStyle=state.drawStyle
    local previousFill=state.textures.hpFill
    state.drawStyle=nil
    local ok,result=pcall(paintHealth,state,frame,hp,holder,style,rank,0,confirm,unit)
    if ok and result then
        if opts._fdVisualOnly and previousStyle~=style then Style:HealthNote("combat health paint established") end
        state.drawStyle=style
        state.drawRank=rank
    else
        Style:HealthNote(ok and "health paint incomplete" or "health paint error")
        -- Keep only the same verified artwork on the same enemy.
        -- A changed fill, owner or style still requires normal cleanup.
        if confirm and valid(hp) and previousFill and valid(previousFill.o) and previousFill==state.textures.hpFill
            and not previousFill.uncertain and previousFill.o==get(hp,"GetStatusBarTexture")
            and sameTexture(readTexture(previousFill.o,false),previousFill.last)
            and confirm(frame,plate,role,unit) then
            state.drawStyle=previousStyle
            Style:HealthNote("verified health retained")
        else finish(frame,state,plate) end
    end
end
-- Nested frame/base rebuilds share one paint until the queued pass.
-- Recheck the actual fill, mask, border and rank after every native write.
function Style:EnsureHealth(plate,frame,role,opts,unit,healthVisible)
    local skin=healthArt[frame]
    if not skin and (not healthVisible or opts.style=="native") then return end
    if opts._fdReuse and healthVisible and skin and skin.role==role and skin.drawStyle==opts.style
        and skin.drawRank==resolvedRank(frame,opts,unit) and opts._fdConfirmAssignment
        and opts._fdConfirmAssignment(frame,plate,role,unit)
        and self:RefreshSelection(frame,plate,nil,true) then return end
    self:ApplyHealth(plate,frame,role,opts,unit,healthVisible)
end

function Style:FirstLevel(plate,frame,role,opts,unit)
    local skin=healthArt[frame]
    if not skin or skin.plate~=plate or healthPending[frame] or skin.drawStyle~=opts.style
        or skin.role~=role or not valid(skin.bar) or pending[frame] then return end
    local state=active[frame]
    if state and state.plate~=plate then return end
    local level=nativeLevel(frame,opts,true,unit)
    if not level then return end
    if not state then state={plate=plate,role=role,props={},textures={}};active[frame]=state end
    local ok,painted=pcall(paintLevel,state,level,opts.style,opts,skin.bar)
    if not ok or not painted then
        if not restoreSkin(state,"level") then pending[frame]=state end
    end
end

function Style:Apply(plate,frame,role,opts,unit,healthVisible)
    if not valid(plate) or not valid(frame) or not public(opts) or type(opts)~="table" then return end
    -- Delegate geometry even for Native artwork; master switch remains in the
    -- runtime. Native style does not discard the independent size settings.
    if not opts._fdVisualOnly then layout("Apply",plate,frame,role,opts,healthVisible) end
    self:EnsureHealth(plate,frame,role,opts,unit,healthVisible)
    local state=active[frame]
    if state and (state.plate~=plate or pending[frame]) then
        if not finish(frame,state,plate) then return end
        state=nil
    end
    local style=opts.style
    local only=get(frame,"IsShowOnlyName")
    local okWidget,widgets=pcall(function() return frame.widgetsOnlyMode end)
    if only~=false or not okWidget or not public(widgets) or widgets==true or (style~="classic" and style~="modern") then
        if state and not finish(frame,state,plate) then pending[frame]=state end
        return
    end
    local container=field(frame,"CastBarsContainer")
    local cast=field(container,"castBar")
    if not state then state={plate=plate,props={},textures={}};active[frame]=state end
    local rank=resolvedRank(frame,opts,unit)
    -- Rank carries optional independent art: a denied icon operation must
    -- never cancel the health, name, cast or level badge update.
    pcall(paintRankIcon,state,frame,rank~=nil)
    local function undo(prefix)
        if restoreSkin(state,prefix) then return true end
        pending[frame]=state;return false
    end
    local skin=healthArt[frame]
    local health=skin and not healthPending[frame] and skin.drawStyle==style and skin.bar~=nil
    state.role=role
    local level,reason=nativeLevel(frame,opts,health,unit)
    state.levelStatus=reason
    if level and health then
        local ok,result,details=pcall(paintLevel,state,level,style,opts,skin.bar)
        state.levelStatus=ok and details or "native level art operation unavailable"
        if (not ok or not result) and not undo("level") then return end
    elseif not undo("level") then return end
    if valid(container) and valid(cast) then
        local ok,result=pcall(paintCast,state,cast,style)
        if not ok or not result then undo("cast") end
    else undo("cast") end
end

-- Synthetic preview adapter only. Native artwork is sampled from the same
-- build 1.60.1.71619 Camelot assets, dimensions and font setup as the client.
-- It never accesses a live unit or mutates shared FontObjects, native plates,
-- or global setup tables. The editor owns placement/synthetic data; this
-- adapter owns the sample artwork (including cast and level state cues).
local function previewNumber(v,default)
    return number(v) and v or default
end
local function previewAtlas(o,a)
    if type(a)~="string" or not public(a) then return false end
    return write(o,"SetAtlas",a,false)
end
local function previewPoint(o,k,parent,to,x,y)
    write(o,"ClearAllPoints");write(o,"SetPoint",k,parent,to,x or 0,y or 0)
end
local function previewEdges(o,parent,l,t,r,b)
    write(o,"ClearAllPoints")
    write(o,"SetPoint","TOPLEFT",parent,"TOPLEFT",l or 0,t or 0)
    write(o,"SetPoint","BOTTOMRIGHT",parent,"BOTTOMRIGHT",r or 0,b or 0)
end
local function previewTexture(p,key,parent,layer,sub)
    if p[key] then return p[key] end
    if not valid(parent) then return end
    local t=get(parent,"CreateTexture",nil,layer,nil,sub)
    if valid(t) then p[key]=t;setShown(t,false);return t end
end
local function previewShown(t,yes) if t then setShown(t,yes==true) end end
local function previewColor(o,method,color,r,g,b,a)
    local rr,gg,bb=field(color,"r"),field(color,"g"),field(color,"b")
    if number(rr) and number(gg) and number(bb) then r,g,b=rr,gg,bb end
    write(o,method,r,g,b,a or 1)
end
function Style:PreviewNativeFont(label,g,kind)
    g=g or {}
    kind=kind or "name"
    local template,height
    if kind=="level" then template="SystemFont_NamePlateLevel";height=previewNumber(g.levelFontHeight,10)
    elseif kind=="cast" then template="SystemFont_NamePlateCastBar";height=previewNumber(g.castFontHeight or g.cFont,10)
    else
        -- Native chooses the FontObject from the stock style (not custom name
        -- position). Camelot explicitly uses the outlined face above bars too.
        local style=previewNumber(g.nameStyle,2)
        local outlined=style==1 or style==3 or (style==2 and field(NamePlateSetupOptions,"useOutlinedFontWhenAboveHealthBar")~=false)
        template=outlined and "SystemFont_NamePlate_Outlined" or "SystemFont_NamePlate"
        height=previewNumber(g.nameFontHeight or g.nameHeight or g.nHeight,14)
    end
    if not write(label,"SetFontObject",template) then
        write(label,"SetFontObject",kind=="cast" and "GameFontHighlightSmall" or "GameFontHighlight")
    end
    local ok,face,size,flags=call(label,"GetFont")
    if not write(label,"SetTextHeight",height) then
        -- The mock and some clients lack SetTextHeight; set the same stock
        -- text height on this private FontString only.
        if ok and type(face)=="string" and public(face) and public(flags) then write(label,"SetFont",face,height,flags or "") end
    end
    if kind=="name" then
        local line=get(label,"GetLineHeight")
        if number(line) and line>0 then write(label,"SetFontHeight",line) end
    end
    ok,face,size,flags=call(label,"GetFont")
    if not ok or not public(face) or not public(size) or not public(flags) then return end
    local base=previewNumber(size,height)
    local fonts=Dock.Fonts
    if kind=="level" and (g.previewStyle=="classic" or g.previewStyle=="modern") and fonts and fonts.NameplateLevelBaseHeight then
        base=fonts.NameplateLevelBaseHeight(base,g.nHeight or g.nameHeight,g.vertical)
    end
    return face,base,flags
end
local function previewHealth(p,g,state,health,custom)
    previewShown(p.nativeSelected,false);previewShown(p.nativeGlow,false);previewShown(p.nativeDim,false)
    if custom or not health then
        previewShown(p.classicBorder,false);previewShown(p.trough,false);return
    end
    local bar=p.bar
    local fill=get(bar,"GetStatusBarTexture")
    if g.nativeClassic then
        write(bar,"SetStatusBarTexture","Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
        write(p.trough,"SetColorTexture",.08,.09,.11,1)
        previewEdges(p.trough,bar);previewShown(p.trough,true)
        -- Native Classic uses the LOWER half of the stock texture. Rendering
        -- the entire atlas compresses two variants into 16px and makes the
        -- text look disproportionately tall.
        local border=p.classicBorder
        write(border,"SetTexture","Interface\\Tooltips\\Nameplate-Border")
        write(border,"SetTexCoord",0,1,.5,1);write(border,"SetTextureSliceMargins",0,0,0,0)
        write(border,"SetDrawLayer","ARTWORK",1)
        local bw=previewNumber(g.healthBorderWidth,128*previewNumber(g.horizontal,1))
        local bh=previewNumber(g.healthBorderHeight,16*previewNumber(g.vertical,1))
        if bw>0 and bh>0 then
            previewPoint(border,"CENTER",p.center,"CENTER",g.holderX or 0,g.holderY or 0)
            write(border,"SetSize",bw,bh);previewShown(border,true)
        else previewShown(border,false) end
        if state=="target" or state=="hover" or state=="focus" then
            fill=get(bar,"GetStatusBarTexture")
            if valid(fill) then previewEdges(p.nativeGlow,fill);previewShown(p.nativeGlow,true) end
        end
    else
        previewShown(p.classicBorder,false)
        if not previewAtlas(fill,"UI-HUD-CoolDownManager-Bar") then write(bar,"SetStatusBarTexture","Interface\\TargetingFrame\\UI-StatusBar") end
        if not previewAtlas(p.trough,"UI-HUD-CoolDownManager-Bar-BG") then write(p.trough,"SetColorTexture",.08,.09,.11,1) end
        write(p.trough,"SetTexCoord",0,1,0,1);write(p.trough,"SetDrawLayer","BACKGROUND")
        previewEdges(p.trough,bar,-2,3,6,-6);previewShown(p.trough,true)
        -- Native selected border wraps its existing background rather than
        -- the shrinking progress texture; the unselected dim is separate.
        if state=="target" or state=="focus" then
            local constants=NamePlateConstants
            local atlas=field(constants,"SELECTED_BORDER_ATLAS") or "UI-HUD-CoolDownManager-Selected-yellow"
            local off=field(constants,"SELECTED_BORDER_OFFSETS")
            if previewAtlas(p.nativeSelected,atlas) then
                previewEdges(p.nativeSelected,p.trough,previewNumber(field(off,"topLeftX"),-3),previewNumber(field(off,"topLeftY"),2),
                    previewNumber(field(off,"bottomRightX"),0),previewNumber(field(off,"bottomRightY"),2))
                local r,gc,b=stateColor(state)
                write(p.nativeSelected,"SetVertexColor",r,gc,b,1);previewShown(p.nativeSelected,true)
            end
        else
            local dim=previewTexture(p,"nativeDim",bar,"OVERLAY",0)
            if dim and previewAtlas(dim,"ui-hud-nameplates-deselected-overlay") then
                previewEdges(dim,bar,0,1,0,-1);previewShown(dim,true)
            end
        end
    end
end
local function previewLevel(p,g,state,context,style,health)
    local show=health and context.levelVisible==true and not context.inline
    previewShown(p.previewLevelBG,false);previewShown(p.previewLevelBorder,false);previewShown(p.previewLevelSkull,false)
    local custom=style=="classic" or style=="modern"
    local a=art[p.bar]
    if a then setExtent(a,p.bar,0,style) end
    if not show then return end
    local label=p.level;local parent=get(label,"GetParent")
    local bg=previewTexture(p,"previewLevelBG",parent,"BACKGROUND",0)
    local border=previewTexture(p,"previewLevelBorder",parent,"OVERLAY",0)
    local skull=previewTexture(p,"previewLevelSkull",parent,"OVERLAY",1)
    if not bg then return end
    -- Camelot PlayerLevelDiffFrame is 5 units right of the bar and extends
    -- three units above and two below. The editor locates its label at centre.
    local w=previewNumber(g.levelWidth,28)
    local h=previewNumber(g.healthHeight,13)+5
    if custom then
        -- Same two-unit gap and height as the independent native pad. Keep
        -- the genuine stock level label centre: no forced move of the number.
        previewPoint(bg,"TOPLEFT",p.bar,"TOPRIGHT",2,0)
        write(bg,"SetPoint","BOTTOMRIGHT",p.bar,"BOTTOMRIGHT",w+5,0)
        previewPoint(label,"CENTER",bg,"CENTER",0,0)
        write(bg,"SetTexture",levelFile(style));write(bg,"SetTexCoord",0,1,0,1)
    else
        previewPoint(bg,"CENTER",label,"CENTER",0,0);write(bg,"SetSize",w,h)
        if not previewAtlas(bg,"ui-hud-nameplates-levelindicator") then write(bg,"SetColorTexture",.11,.10,.12,1) end
    end
    previewShown(bg,true)
    if border and (state=="target" or state=="focus") then
        if custom then write(border,"SetTexture",pathFor(style,true));write(border,"SetTexCoord",0,1,0,1);previewEdges(border,bg,-2,2,2,-2)
        else previewAtlas(border,"ui-hud-nameplates-levelindicator-rectangle-selected");previewEdges(border,bg,-3,3,3,-4) end
        local c=field(NamePlateConstants,state=="focus" and "FOCUS_TARGET_BORDER_COLOR" or "TARGET_BORDER_COLOR")
        local r,gc,b=stateColor(state);previewColor(border,"SetVertexColor",c,r,gc,b,1);previewShown(border,true)
    end
    if context.rank=="boss" and skull then
        if not previewAtlas(skull,"ui-hud-nameplates-levelindicator-skull") then write(skull,"SetTexture","Interface\\TargetingFrame\\UI-TargetingFrame-Skull") end
        previewPoint(skull,"CENTER",custom and label or bg,"CENTER",0,0)
        local nativeSide=previewNumber(g.levelHeight,16)
        local side=custom and math.min(40,math.max(24,math.floor(math.max(previewNumber(g.healthHeight,13)*1.8,nativeSide*1.4)+.5))) or nativeSide
        write(skull,"SetSize",side,side)
        previewShown(label,false);previewShown(skull,true)
    end
end
local function previewCast(p,g,context,custom)
    local state=context.cast or "off"
    local cast=p.cast
    previewShown(p.previewCastBorder,false);previewShown(p.previewCastShield,false)
    if not valid(cast) or state=="off" or not get(cast,"IsShown") then return end
    local fill=get(cast,"GetStatusBarTexture")
    local atlas=state=="channel" and "ui-castingbar-filling-channel" or state=="protected" and "ui-castingbar-uninterruptable" or "ui-castingbar-filling-standard"
    if not g.nativeClassicCast and previewAtlas(fill,atlas) then write(cast,"SetStatusBarColor",1,1,1)
    else
        write(cast,"SetStatusBarTexture","Interface\\TargetingFrame\\UI-StatusBar")
        local c,r,gc,b=state=="channel" and CASTBAR_CLASSIC_GREEN or state=="protected" and CASTBAR_CLASSIC_GRAY or CASTBAR_CLASSIC_YELLOW,.94,.63,.17
        if state=="channel" then r,gc,b=.20,.72,.34 elseif state=="protected" then r,gc,b=.57,.57,.57 end
        previewColor(cast,"SetStatusBarColor",c,r,gc,b,1)
    end
    if not custom then
        if g.nativeClassicCast then
            write(p.castWell,"SetColorTexture",0,0,0,.5);previewEdges(p.castWell,cast,1,0,-1,0)
            local border=previewTexture(p,"previewCastBorder",cast,"OVERLAY",-1)
            if border then
                write(border,"SetTexture","Interface\\Tooltips\\Nameplate-Border-Castbar");write(border,"SetTexCoord",0,1,.5,1)
                local hs,vs=previewNumber(g.horizontal,1),previewNumber(g.vertical,1)
                local w=previewNumber(g.castBarBorderWidth or field(NamePlateSetupOptions,"castBarBorderWidth"),128*hs)
                local h=previewNumber(g.castBarBorderHeight or field(NamePlateSetupOptions,"castBarBorderHeight"),16*vs)
                previewPoint(border,"CENTER",cast,"CENTER",-8.625*hs,-.5*vs);write(border,"SetSize",w,h);previewShown(border,true)
            end
        else
            if not previewAtlas(p.castWell,"ui-castingbar-background") then write(p.castWell,"SetColorTexture",.13,.11,.08,1) end
            previewEdges(p.castWell,cast,1,0,-1,0)
        end
        previewShown(p.castWell,true)
    else previewShown(p.castWell,false) end
    -- Match native interruptibility cue in all styles; it is not decorative
    -- chrome. For non-Classic cast art the shield replaces the cast icon.
    if state=="protected" then
        local shield=previewTexture(p,"previewCastShield",get(p.castIcon,"GetParent") or cast,"OVERLAY",1)
        if shield then
            if g.nativeClassicCast then
                write(shield,"SetTexture","Interface\\CastingBar\\UI-CastingBar-Small-Shield")
                local hs,vs=previewNumber(g.horizontal,1),previewNumber(g.vertical,1)
                previewEdges(shield,cast,-20*hs,11*vs,13*hs,-13*vs)
            else
                previewAtlas(shield,"nameplates-InterruptShield")
                previewPoint(shield,"RIGHT",p.castIcon or cast,"RIGHT",0,0)
                local w=previewNumber(field(NamePlateSetupOptions,"castBarShieldWidth"),g.castIconSize or 10)
                local h=previewNumber(field(NamePlateSetupOptions,"castBarShieldHeight"),g.castIconSize or 12)
                write(shield,"SetSize",w,h);previewShown(p.castIcon,false)
            end
            previewShown(shield,true)
        end
    end
end
function Style:PaintNativePreview(p,g,state,health,context,custom)
    if type(p)~="table" or type(g)~="table" then return end
    context=context or {}
    local style=custom and context.style or "native"
    if valid(p.bar) then previewHealth(p,g,state,health,custom) end
    previewLevel(p,g,state,context,style,health)
    previewCast(p,g,context,custom)
end
