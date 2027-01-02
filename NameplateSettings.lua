local _, Dock = ...
local S = {}
Dock.NameplateSettings = S

-- Saved settings only. Opening the editor, rendering a plate, and loading old
-- profiles must not materialise defaults or claim ownership of a native CVar.
local secret = issecretvalue or function() return false end
local readable = Dock.IsReadableTable or function(v) return not secret(v) and type(v) == "table" end
local scopes = {"friendlyPlayer","friendlyNpc","enemyPlayer","enemyNpc"}
local scopeSet = {}
for _,k in ipairs(scopes) do scopeSet[k] = true end
local fields = {"namePosition","nameAlign","nameX","nameY","rank","style","health","healthOpacity","level","nameColor","nameOpacity","width","height",
    "offsetX","offsetY","markerScale","auraScale","auraVisibility","auraMode","auraPosition","buffPosition","debuffPosition","auraX","auraY","auraOrder","castScale"}
local defaults = {namePosition="native",nameAlign="native",nameX=0,nameY=0,rank="native",style="native",health="native",healthOpacity=100,level="auto",nameColor="auto",nameOpacity=100,
    width=100,height=100,offsetX=0,offsetY=0,markerScale=100,auraScale=100,auraVisibility="native",auraMode="together",auraPosition="native",buffPosition="shared",debuffPosition="shared",auraX=0,auraY=0,auraOrder="auto",castScale=100}
-- A missing lane axis follows the existing role's shared axis. Explicit zero
-- is meaningful (an unshifted lane while the other inherits a nudge).
local laneBase={buffX="auraX",buffY="auraY",debuffX="auraX",debuffY="auraY"}
for _,k in ipairs({"buffX","buffY","debuffX","debuffY"}) do
    fields[#fields+1]=k
    defaults[k]="shared"
end
local enums = {
    auraVisibility={native=true,hide=true},auraPosition={native=true,above=true,below=true,left=true,right=true},
    auraMode={together=true,separate=true},
    buffPosition={shared=true,native=true,above=true,below=true,left=true,right=true},
    debuffPosition={shared=true,native=true,above=true,below=true,left=true,right=true},
    auraOrder={auto=true,buff=true,debuff=true},
    namePosition={native=true,inside=true,above=true,below=true,nameplate=true},
    nameAlign={native=true,LEFT=true,CENTER=true,RIGHT=true,adaptive=true},
    rank={native=true,hide=true},
    style={native=true,classic=true,modern=true},health={native=true,hide=true,combat=true},
    level={auto=true,inline=true,hide=true},
    nameColor={auto=true,native=true,green=true,class=true,reaction=true},
}
local ranges = {auraX={-64,64},auraY={-64,64},healthOpacity={0,100},nameX={-32,32},nameY={-32,32},nameOpacity={10,100},width={75,125},height={75,125},
    offsetX={-32,32},offsetY={-32,32},markerScale={50,150},auraScale={50,150},castScale={50,150}}
for k,base in pairs(laneBase) do ranges[k]=ranges[base] end
local function known(t,v)
    return not secret(v) and type(v)=="string" and t[v]~=nil
end
local function normalized(field,v)
    if secret(v) or v==nil then return nil end
    local e=enums[field]
    if e then return type(v)=="string" and e[v] and v or nil end
    local r=ranges[field]
    if r and type(v)=="number" and v==v and v<math.huge and v>-math.huge then
        return math.max(r[1],math.min(r[2],math.floor(v+.5)))
    end
end
local function tree(p)
    return readable(p) and readable(p.nameplates) and p.nameplates or nil
end
local function row(t,scope)
    return t and readable(t[scope]) and t[scope] or nil
end
local function raw(p,r,scope,field)
    if scope=="friendlyNpc" and field=="health" then
        -- Keep old true/false alias semantics exactly. The conditional third
        -- state cannot be encoded in that boolean, so it uses the role row.
        if r and normalized(field,r[field])=="combat" then return "combat" end
        local v=p.friendlyNpcPlateHealth
        if not secret(v) and type(v)=="boolean" then return v and "native" or "hide" end
    elseif r then return normalized(field,r[field]) end
end
function S:Enabled(p)
    if not readable(p) then return false end
    local c=p.components
    if secret(c) then return false end
    if c==nil then return true end
    return readable(c) and not secret(c.nameplates) and c.nameplates~=false
end
function S:Raw(p,scope,field)
    if not readable(p) or not known(scopeSet,scope) or not known(defaults,field) then return nil end
    return raw(p,row(tree(p),scope),scope,field)
end
local function stored(p,t,scope,field)
    return raw(p,row(t,scope),scope,field) or raw(p,row(t,"shared"),"shared",field)
end
function S:Get(p,scope,field)
    if not known(scopeSet,scope) or not known(defaults,field) then return nil end
    local base=laneBase[field]
    if not readable(p) then return defaults[base or field] end
    local t=tree(p)
    return stored(p,t,scope,field) or (base and stored(p,t,scope,base)) or defaults[base or field]
end
-- Separate lanes default to the current shared preset, without writing a
-- copy of it merely because the user opens or switches the editor. Explicit
-- independent choices stay saved when Together mode is used again.
function S:AuraPosition(p,scope,kind)
    if kind~="buff" and kind~="debuff" then return nil end
    local shared=self:Get(p,scope,"auraPosition")
    if self:Get(p,scope,"auraMode")~="separate" then return shared end
    local selected=self:Get(p,scope,kind=="buff" and "buffPosition" or "debuffPosition")
    return selected and selected~="shared" and selected or shared
end
-- A disposable resolved snapshot, optionally into the caller's reuse buffer.
-- 'auto' is intentional: NPC reaction/class colour and level depend on unit data.
function S:Resolved(p,scope,out)
    if not known(scopeSet,scope) or not readable(p) then return nil end
    local t=tree(p)
    local base,override=row(t,"shared"),row(t,scope)
    out=out or {}
    for _,field in ipairs(fields) do
        out[field]=raw(p,override,scope,field) or raw(p,base,"shared",field) or out[laneBase[field]] or defaults[field]
    end
    return out
end
function S:HasOverrides(p,scope)
    if not readable(p) or not known(scopeSet,scope) then return false end
    for _,field in ipairs(fields) do
        if laneBase[field] then
            if stored(p,tree(p),scope,field)~=nil then return true end
        elseif self:Get(p,scope,field)~=defaults[field] then return true end
    end
    return false
end
function S:Range(field)
    local r=known(ranges,field) and ranges[field]
    if r then return r[1],r[2] end
end
local function writableScope(p,scope)
    -- Unknown storage formats must not be erased just because the new editor
    -- cannot parse them. Older or partially invalid profiles remain recoverable.
    local t=p.nameplates
    if secret(t) or (t~=nil and not readable(t)) then return false end
    local r=t and t[scope]
    return not secret(r) and (r==nil or readable(r))
end
-- Expand old inheritance on first edit. Unedited profiles stay byte-for-byte intact.
local function detach(p)
    local t=tree(p)
    local base=row(t,"shared")
    if not base then return true end
    for _,role in ipairs(scopes) do if not writableScope(p,role) then return false end end
    for _,key in ipairs(fields) do
        local value=normalized(key,base[key])
        if value~=nil and value~=defaults[key] then
            for _,role in ipairs(scopes) do
                if raw(p,t[role],role,key)==nil then
                    if role=="friendlyNpc" and key=="health" and value~="combat" then p.friendlyNpcPlateHealth=value=="native"
                    else
                        t[role]=t[role] or {}
                        t[role][key]=value
                    end
                end
            end
        end
        base[key]=nil
    end
    if not next(base) then t.shared=nil end
    return true
end

function S:Set(p,scope,field,value)
    if not readable(p) or not known(scopeSet,scope) or not known(defaults,field) or secret(value) then return false end
    if not writableScope(p,scope) then return false end
    if value~=nil then
        value=normalized(field,value)
        if value==nil then return false end
        if value==defaults[field] then value=nil end
    end
    if not detach(p) then return false end
    if scope=="friendlyNpc" and field=="health" then
        if value=="combat" then
            -- The generic writer below stores the new canonical enum field.
            p.friendlyNpcPlateHealth=nil
        else
            if value==nil then p.friendlyNpcPlateHealth=nil else p.friendlyNpcPlateHealth=value=="native" end
            local t=tree(p)
            local r=row(t,scope)
            if r then
                r.health=nil
                if not next(r) then t[scope]=nil end
                if not next(t) then p.nameplates=nil end
            end
            return true
        end
    end
    local t=tree(p)
    if not t then
        if value==nil then return true end
        t={}; p.nameplates=t
    end
    local r=row(t,scope)
    if not r then
        if value==nil then return true end
        r={}; t[scope]=r
    end
    r[field]=value
    if not next(r) then t[scope]=nil end
    if not next(t) then p.nameplates=nil end
    return true
end
function S:Reset(p,scope)
    if not readable(p) or not known(scopeSet,scope) or not writableScope(p,scope) then return false end
    -- Preserve unknown/future properties. No side effect on other scopes.
    for _,field in ipairs(fields) do if not self:Set(p,scope,field,nil) then return false end end
    return true
end
function S:Copy(p,from,to)
    if not readable(p) or not known(scopeSet,from) or not known(scopeSet,to)
        or from==to or not writableScope(p,to) or not writableScope(p,from) then return false end
    local src=self:Resolved(p,from)
    -- Copy inheritance rather than freezing the currently displayed fallback.
    for field in pairs(laneBase) do src[field]=stored(p,tree(p),from,field) end
    for _,field in ipairs(fields) do
        if not self:Set(p,to,field,src[field]) then return false end
    end
    return true
end
local function sameExtra(a,b)
    if secret(a) or secret(b) then return false end
    if a==b then return true end
    if not readable(a) or not readable(b) then return false end
    for k,v in pairs(a) do if not sameExtra(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function extraKeysEqual(a,b,ignore)
    if a==b then return true end
    if a then for k,v in pairs(a) do if not ignore[k] and not sameExtra(v,b and b[k]) then return false end end end
    if b then for k in pairs(b) do if not ignore[k] and (not a or a[k]==nil) then return false end end end
    return true
end
function S:SameProfile(a,b)
    if not readable(a) or not readable(b) then return false end
    if secret(a.nameplates) or secret(b.nameplates) or secret(a.friendlyNpcPlateHealth) or secret(b.friendlyNpcPlateHealth) then return false end
    if a.nameplates==b.nameplates and a.friendlyNpcPlateHealth==b.friendlyNpcPlateHealth then return true end
    local at,bt=tree(a),tree(b)
    if (a.nameplates~=nil and not at) or (b.nameplates~=nil and not bt) then
        if not sameExtra(a.nameplates,b.nameplates) then return false end
    end
    local knownRows={shared=true}
    for _,role in ipairs(scopes) do knownRows[role]=true end
    if not extraKeysEqual(at,bt,knownRows) or not extraKeysEqual(row(at,"shared"),row(bt,"shared"),defaults) then return false end
    for _,scope in ipairs(scopes) do
        local ar,br=row(at,scope),row(bt,scope)
        local oldA,oldB=at and at[scope],bt and bt[scope]
        if secret(oldA) or secret(oldB) then return false end
        if (oldA~=nil and not ar) or (oldB~=nil and not br) then
            if not sameExtra(oldA,oldB) then return false end
        end
        if not extraKeysEqual(ar,br,defaults) then return false end
        for _,field in ipairs(fields) do
            local av,bv
            if laneBase[field] then
                av,bv=stored(a,at,scope,field),stored(b,bt,scope,field)
            else av,bv=self:Get(a,scope,field),self:Get(b,scope,field) end
            if av~=bv then return false end
        end
    end
    return true
end
