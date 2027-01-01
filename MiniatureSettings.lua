local _, Dock = ...
local Mini = {}
Dock.MiniatureSettings = Mini

-- Preferences belong to the target role and its parent's active orientation.
-- The miniature's own orientation is itself an optional appearance override.
-- Missing values inherit dynamically; nothing is materialized into a profile.
local secret = issecretvalue or function() return false end
local targets = {situationalEnemy=true,situationalFriendly=true}
local common = {
    "Orientation","Style","Width","Height","PortraitSize","Name","Align","NameAlign","HealthAlign",
    "ShowLevel","ClassColorName","ShowClass","LargerName","HealthText","ResourceText","HealthFeedback",
    "ShowBuffs","ShowDebuffs","BuffLimit","DebuffLimit","AuraSlots","AuraGap","AuraReverse","AuraScale","AuraSwipe","AuraAbove",
    "Marker","Rank","Quest","TargetLeader","TargetPvP","Threat","ThreatPercent",
}
local horizontal = {"Portrait","Mirror","Resource"}
local vertical = {"Mount","PowerLayout","ResourceLeft","PowerWidth","CaptionWidth","ValuePosition"}
local all, membership = {}, {}
local function Add(fields)
    for _,field in ipairs(fields) do all[#all+1]=field; membership[field]=true end
end
Add(common); Add(horizontal); Add(vertical)
local geometry = {Width=true,Height=true,PortraitSize=true,Name=true,AuraAbove=true}
for _,field in ipairs(horizontal) do geometry[field]=true end
for _,field in ipairs(vertical) do geometry[field]=true end

-- The miniature remains compact by default: four harmful auras, no
-- additional identity symbols or threat warning. Appearance and aura layout
-- inherit dynamically, but these optional data choices are miniature-local.
local dataDefaults={ShowBuffs=false,ShowDebuffs=true,BuffLimit=4,DebuffLimit=4,
    Marker=false,Rank=false,Quest=false,TargetLeader=false,TargetPvP=false,Threat=false,ThreatPercent=true}

Mini.ScaleRange = {25,150}
local function number(v)
    return not secret(v) and type(v)=="number" and v==v and math.abs(v)<math.huge
end
local function bounded(v, range)
    if not number(v) then return end
    return math.floor(math.max(range[1],math.min(range[2],v))+.5)
end
function Mini:IsTarget(key)
    return not secret(key) and type(key)=="string" and targets[key]==true
end
local function ParentOrientation(profile,key)
    local v=profile[key.."Orientation"]
    return not secret(v) and v=="vertical" and "vertical" or "horizontal"
end
local function Prefix(profile,key)
    return key..(ParentOrientation(profile,key)=="vertical" and "Vertical" or "")
end
function Mini:Key(profile,key,field)
    if secret(profile) or type(profile)~="table" or not self:IsTarget(key) or secret(field) or type(field)~="string" or not membership[field] then return end
    return Prefix(profile,key).."AssistOverride"..field
end
function Mini:ScaleKey(profile,key)
    if secret(profile) or type(profile)~="table" or not self:IsTarget(key) then return end
    return Prefix(profile,key).."AssistRelativeScale"
end
function Mini:Raw(profile,key,field)
    local stored=self:Key(profile,key,field)
    if stored then return profile[stored] end
end
function Mini:NormalizeScale(value)
    return bounded(value,self.ScaleRange)
end
function Mini:RelativeScale(profile,key)
    local stored=self:ScaleKey(profile,key)
    if not stored then return 60 end
    local explicit=bounded(profile[stored],self.ScaleRange)
    if explicit~=nil then return explicit end
    -- Older profiles used 100% of the old, fixed-size miniature. Keep those
    -- settings intact and map them to a proportional size only at read time.
    local old=Dock.SituationalFrames:Active(profile,key,"AssistScale")
    if not number(old) then old=100 end
    return bounded(old*.6,self.ScaleRange) or 60
end
function Mini:Orientation(profile,key)
    local v=self:Raw(profile,key,"Orientation")
    if not secret(v) and (v=="vertical" or v=="horizontal") then return v end
    return not secret(profile) and type(profile)=="table" and self:IsTarget(key) and ParentOrientation(profile,key) or "horizontal"
end
function Mini:Fields(orientation)
    local result={}
    for _,field in ipairs(common) do result[#result+1]=field end
    for _,field in ipairs(not secret(orientation) and orientation=="vertical" and vertical or horizontal) do result[#result+1]=field end
    return result
end
function Mini:OverrideKeys(profile,key)
    local result={}
    if secret(profile) or type(profile)~="table" or not self:IsTarget(key) then return result end
    for _,field in ipairs(all) do result[#result+1]=self:Key(profile,key,field) end
    return result
end
function Mini:Applicable(profile,key,field)
    if not self:Key(profile,key,field) then return false end
    for _,candidate in ipairs(self:Fields(self:Orientation(profile,key))) do
        if field==candidate then return true end
    end
    return false
end
local function View(profile,key,orientation)
    -- Only this disposable table receives assignments. Reads of saved values
    -- (including false and the target's inactive orientation) are unchanged.
    return setmetatable({[key.."Orientation"]=orientation},{__index=profile})
end
function Mini:Inherited(profile,key,field)
    if secret(profile) or type(profile)~="table" or not self:IsTarget(key) or secret(field) or not membership[field] then return end
    if field=="Orientation" then return ParentOrientation(profile,key) end
    if dataDefaults[field]~=nil then return dataDefaults[field] end
    local frames=Dock.SituationalFrames
    local parentOrientation=ParentOrientation(profile,key)
    local orientation=self:Orientation(profile,key)
    local source=geometry[field] and orientation~=parentOrientation and View(profile,key,orientation) or profile
    return frames:Active(source,key,field)
end
function Mini:Range(profile,key,field)
    if not self:Applicable(profile,key,field) then return end
    local frames=Dock.SituationalFrames
    local orientation=self:Orientation(profile,key)
    local view=View(profile,key,orientation)
    local actual=frames:Field(view,key,field)
    local fallback=frames.Ranges[actual]
    if not fallback then return end
    if field=="Height" and orientation=="horizontal" then
        -- The shared stacked-title height minimum depends on the miniature's
        -- effective Name/LargerName, not a dormant or unrelated parent name.
        view[key.."Name"]=self:Value(profile,key,"Name")
        view[key.."LargerName"]=self:Value(profile,key,"LargerName")
    end
    local ok,r=pcall(frames.Range,frames,view,key,actual)
    return ok and r or fallback
end
function Mini:Normalize(profile,key,field,value)
    if secret(value) or not self:Applicable(profile,key,field) then return end
    local range=self:Range(profile,key,field)
    if range then
        local v=bounded(value,range)
        if v==nil then return end
        if field=="PortraitSize" and v>0 and v<16 then return 16 end
        if field=="CaptionWidth" and v>0 and v<96 then return 96 end
        return v
    end
    if type(value)~="string" and type(value)~="boolean" then return end
    local frames=Dock.SituationalFrames
    local actual=frames:Field(View(profile,key,self:Orientation(profile,key)),key,field)
    if frames:Valid(key,actual,value) then return value end
end
function Mini:Valid(profile,key,field,value)
    return self:Normalize(profile,key,field,value)~=nil
end
function Mini:Value(profile,key,field)
    if not self:Applicable(profile,key,field) then return end
    if field=="Orientation" then return self:Orientation(profile,key) end
    local raw=self:Raw(profile,key,field)
    if not secret(raw) and raw~=nil then
        local normalized=self:Normalize(profile,key,field,raw)
        if normalized~=nil then return normalized end
    end
    local inherited=self:Inherited(profile,key,field)
    local normalized=self:Normalize(profile,key,field,inherited)
    if normalized~=nil then return normalized end
    -- A malformed old parent preference must not become a miniature setting.
    -- Ask the existing frame getters for their appropriate default.
    local frames=Dock.SituationalFrames
    local blank={[key.."Orientation"]=self:Orientation(profile,key)}
    return self:Normalize(profile,key,field,frames:Active(blank,key,field))
end
function Mini:Appearance(profile,key)
    if secret(profile) or type(profile)~="table" or not self:IsTarget(key) then return end
    local orientation=self:Orientation(profile,key)
    local result={}
    for _,field in ipairs(self:Fields(orientation)) do result[field]=self:Value(profile,key,field) end
    -- Include orientation-inactive values for the shared renderer's static
    -- adapter; only the active set is customizable or used in geometry.
    for _,field in ipairs(all) do
        if result[field]==nil then result[field]=self:Inherited(profile,key,field) end
    end
    if orientation=="vertical" then
        result.Portrait=result.Mount~="hidden"
        result.Resource=result.PowerLayout~="hidden"
    end
    -- The root is a child of the actual target. Parent alpha and geometry
    -- scale apply naturally; report them to the shared renderer but do not
    -- add a second independent scale/visibility gate to the miniature.
    local frames=Dock.SituationalFrames
    local scale,opacity=frames:Active(profile,key,"Scale"),frames:Active(profile,key,"Opacity")
    result.Scale=number(scale) and scale or 100
    result.Opacity=number(opacity) and opacity or 100
    return result
end

