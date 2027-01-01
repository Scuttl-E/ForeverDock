local addonName, Dock = ...
local Extras = {}
Dock.FrameExtras = Extras
local secret = issecretvalue or function() return false end
local _, class = UnitClass("player")
local function readable(v)
    if not secret(v) then return v end
end

-- Missing preferences mean off on existing profiles. Only new profiles seed defaults.
Extras.player = {
    {"dockMana", "Mana while shifted", "DRUID"},
    {"dockHappy", "Pet happiness", "HUNTER"},
    {"dockDismiss", "Right-click to dismiss totems", "SHAMAN"},
}
Extras.target = {
    {"Cast", "Casting bar", true}, {"Assist", "Target of target", true},
    {"Marker", "Raid marker"}, {"Rank", "Elite / rare"}, {"Quest", "Quest target"},
    {"Threat", "Threat"}, {"ThreatPercent","Threat percentage",false,true},
    {"TargetLeader", "Group leader"}, {"TargetPvP", "PvP flag"},
}
if class == "ROGUE" or class == "DRUID" then
    table.insert(Extras.target, 3, {"Points", "Combo points", true})
end

function Extras:Defaults(p)
    for _, item in ipairs(self.player) do
        if not item[3] or item[3] == class then p[item[1]] = true end
    end
    for _, key in ipairs({"situationalFriendly","situationalEnemy"}) do
        for _, field in ipairs({"Cast","Marker","Rank","Quest","Points"}) do
            p[key..field], p[key.."Vertical"..field] = true, true
        end
        local assist = C_CVar and C_CVar.GetCVarBool and readable(C_CVar.GetCVarBool("showTargetOfTarget"))
        p[key.."Assist"], p[key.."VerticalAssist"] = assist == true, assist == true
    end
end

local function icon(parent, file, size)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    t:SetSize(size,size)
    t:SetTexture(file)
    t:Hide()
    return t
end

local function text(parent)
    local t = parent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    t:SetWordWrap(false)
    t:SetShadowOffset(1,-1)
    t:SetShadowColor(0,0,0,1)
    Dock.Fonts.Style(t,"frames")
    return t
end

local function event(frame, name)
    pcall(frame.RegisterEvent,frame,name)
end

local function meter(parent,r,g,b)
    local bar = CreateFrame("StatusBar",nil,parent)
    bar:SetStatusBarTexture(Dock.Theme.ResourceFill)
    bar:SetStatusBarColor(r,g,b)
    local bg = bar:CreateTexture(nil,"BACKGROUND")
    bg:SetPoint("TOPLEFT",-1,1)
    bg:SetPoint("BOTTOMRIGHT",1,-1)
    bg:SetColorTexture(0.035,0.025,0.025,0.94)
    return bar
end

local player
local function updatePlayer(f)
    local kind = readable(UnitPowerType("player"))
    local shifted = kind == Enum.PowerType.Rage or kind == Enum.PowerType.Energy
    f.mana:SetShown(shifted)
    if shifted then
        f.mana:SetMinMaxValues(0,UnitPowerMax("player",Enum.PowerType.Mana))
        f.mana:SetValue(UnitPower("player",Enum.PowerType.Mana))
    end
end

function Extras:StopPlayer()
    if not player then return end
    player:UnregisterAllEvents()
    player:Hide()
    player.mana:Hide()
end

function Extras:Player(p, portrait, resource, replaced)
    self:StopPlayer()
    if not replaced or class ~= "DRUID" or not p.dockMana then return end
    if not player then
        player = CreateFrame("Frame",nil,portrait)
        player.mana = meter(resource,0.12,0.42,1)
        player.mana:SetPoint("BOTTOMLEFT",resource,"BOTTOMLEFT",6,3)
        player.mana:SetPoint("BOTTOMRIGHT",resource,"BOTTOMRIGHT",-6,3)
        player.mana:SetHeight(3)
        player:SetScript("OnEvent",updatePlayer)
    end
    player.mana:SetFrameLevel(resource.meter:GetFrameLevel()+1)
    for _, name in ipairs({"UNIT_DISPLAYPOWER","UNIT_POWER_UPDATE","UNIT_MAXPOWER"}) do
        player:RegisterUnitEvent(name,"player")
    end
    event(player,"UPDATE_SHAPESHIFT_FORM")
    event(player,"PLAYER_ENTERING_WORLD")
    player:Show()
    updatePlayer(player)
end

local function Known(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and not secret(value) then return value end
end

-- Original cohesive rank stars use base addon media, not a native atlas
-- alias or a font-dependent '+' glyph. At a fixed 10 logical units these
-- retain the established narrow title lane, including scaled miniatures.
-- Use the actual addon folder so the Test and public builds share the code.
local rankMedia="Interface\\AddOns\\"..(type(addonName)=="string" and addonName or "ForeverDock").."\\Media\\"
local rankFiles={elite="RankElite.tga",rare="RankRare.tga",rareelite="RankRareElite.tga"}
local modernRankFiles={
    elite="RankModernMedallionElite.tga",rare="RankModernMedallionRare.tga",
    rareelite="RankModernMedallionRareElite.tga",worldboss="RankModernMedallionBoss.tga",
}
local SKULL="UI-HUD-UnitFrame-Target-HighLevelTarget_Icon"
local QUEST="UI-HUD-UnitFrame-Target-PortraitOn-Boss-Quest"
local LEADER="UI-HUD-UnitFrame-Player-Group-LeaderIcon"
local PVP={
    Alliance="UI-HUD-UnitFrame-Player-PVP-AllianceIcon",
    Horde="UI-HUD-UnitFrame-Player-PVP-HordeIcon",
    FFA="UI-HUD-UnitFrame-Player-PVP-FFAIcon",
}
local atlasCache={}
local function AtlasExists(atlas)
    if not atlas then return false end
    if atlasCache[atlas]~=nil then return atlasCache[atlas] end
    local available=true
    if C_Texture and C_Texture.GetAtlasInfo then
        available=type(Known(C_Texture.GetAtlasInfo,atlas))=="table"
    end
    atlasCache[atlas]=available
    return available
end
local function AtlasRun(atlas,fallback)
    if AtlasExists(atlas) then return "|A:"..atlas..":10:10|a" end
    return fallback
end
local function RankKind(demo,unit,key)
    if demo then
        local frames=Dock.SituationalFrames
        return (frames and Known(frames.GetPreviewRank,frames,unit or "target",key)) or "elite"
    end
    return Known(UnitClassification,unit or "target")
end
function Extras:RankBadge(demo,unit,key,modern)
    local rank=RankKind(demo,unit,key)
    if modern then
        local file=modernRankFiles[rank]
        if file then return "|T"..rankMedia..file..":12:12|t",16 end
        return
    end
    local file=rankFiles[rank]
    if file then return "|T"..rankMedia..file..":10:10|t",14 end
    -- Retain the verified native high-level boss skull for Classic.
    if rank=="worldboss" then return AtlasRun(SKULL,"|cffffd36aB|r"),14 end
end

local function NewAtlasBadge(parent)
    local badge=CreateFrame("Frame",nil,parent)
    badge:EnableMouse(false)
    badge.art=badge:CreateTexture(nil,"OVERLAY",nil,7)
    badge.art:SetAllPoints()
    badge.glyph=text(badge)
    badge.glyph:SetPoint("CENTER")
    badge.glyph:SetTextColor(1,.85,.48)
    badge:Hide()
    return badge
end
local function Badge(badge,shown,atlas,fallback)
    if not shown then badge:Hide(); return end
    local ok,result=false,nil
    if AtlasExists(atlas) then ok,result=pcall(badge.art.SetAtlas,badge.art,atlas,false) end
    local useAtlas=ok and not secret(result) and result~=false
    badge.art:SetShown(not not useAtlas)
    badge.glyph:SetShown(not useAtlas)
    if not useAtlas then badge.glyph:SetText(fallback or "") end
    badge:Show()
end

local function ThreatColor(status)
    if type(status)~="number" or status<0 or status>3 then return end
    if type(GetThreatStatusColor)=="function" then
        local ok,r,g,b=pcall(GetThreatStatusColor,status)
        if ok and not secret(r) and not secret(g) and not secret(b) and type(r)=="number" and type(g)=="number" and type(b)=="number" then
            return r,g,b
        end
    end
    -- Native threat palette, even when helper is unavailable.
    if status==3 then return 1,.16,.16
    elseif status==2 then return 1,.6,.15
    elseif status==1 then return 1,.95,.47
    else return .65,.65,.65 end
end

-- The threat cue tints only the existing portrait chrome. The Classic ring
-- retains its active theme texture and native shape; the Modern masked
-- circular rim retains its normal graphite color when threat is absent.
-- The face, portrait size, badges and all health/resource art are untouched.
local function ReadRGBA(region,method,default)
    if type(region[method])=="function" then
        local ok,r,g,b,a=pcall(region[method],region)
        if ok and not secret(r) and not secret(g) and not secret(b) and not secret(a)
            and type(r)=="number" and type(g)=="number" and type(b)=="number" and type(a)=="number" then
            return {r,g,b,a}
        end
    end
    return default
end

local function PortraitThreat(f,r,g,b)
    local parent=f.parent
    if not parent or not parent.ring or not parent.rim then return end
    local hasColor=f.portraitEnabled and type(r)=="number" and type(g)=="number" and type(b)=="number"
    local previous=f.rimTint
    if previous and (not hasColor or previous.modern~=f.modern) then
        if previous.modern then parent.rim:SetColorTexture(unpack(previous.base))
        else parent.ring:SetVertexColor(unpack(previous.base)) end
        f.rimTint=nil
        previous=nil
    end
    if not hasColor then return end
    if previous and previous.r==r and previous.g==g and previous.b==b then return end
    local base=previous and previous.base or
        (f.modern and ReadRGBA(parent.rim,"GetColorTexture",{.20,.20,.20,1})
            or ReadRGBA(parent.ring,"GetVertexColor",{1,1,1,1}))
    if f.modern then parent.rim:SetColorTexture(r,g,b,base[4])
    else parent.ring:SetVertexColor(r,g,b,base[4]) end
    f.rimTint={r=r,g=g,b=b,modern=f.modern,base=base}
end

-- Blizzard's texture renderer can consume restricted marker indices directly.
-- Never compare, format or cache the restricted value in addon code.
local function PaintMarker(texture, unit, preview)
    local index = 8
    if not preview then index = GetRaidTargetIndex(unit) end
    if not secret(index) and (type(index) ~= "number" or index < 1 or index > 8) then return false end
    SetRaidTargetIconTexture(texture, index)
    return true
end

-- Classification chrome uses only public settings and classification tokens.
-- Geometry is prepared outside combat. The live path only paints/hides the
-- decoration; neither the native/secure unit nor its health, text or hit area
-- changes with rank.
local metals={
    elite={{.98,.79,.33},{1,.85,.43},{1,.76,.18}},
    rare={{.75,.85,.96},{.87,.94,1},{.78,.87,1}},
    rareelite={{.98,.79,.33},{.87,.94,1},{1,.76,.18},{.78,.87,1}},
    worldboss={{1,.30,.20},{1,.85,.43},{1,.24,.13},{1,.78,.24}},
}
function Extras:PortraitEdge(portrait)
    local t=portrait:CreateTexture(nil,"OVERLAY",nil,6)
    t:SetAllPoints()
    t:SetTexture(rankMedia.."UnitKeyline.tga")
end

function Extras:LeaderSuffix(demo,unit)
    local leads=demo or Known(UnitLeadsAnyGroup,unit)
    if leads==nil then leads=Known(UnitIsGroupLeader,unit) end
    if leads==true then return " "..AtlasRun(LEADER,"|cffffd36a^|r") end
end

local CLASSIC_ART={
    top="RankClassicRail.tga",base="RankClassicRail.tga",
    edge="RankClassicEdge.tga",near="RankClassicEdge.tga",
    upper="RankClassicCorner.tga",lower="RankClassicCorner.tga",
}
local SPECIAL_CLASSIC={
    rareelite={rail="RankClassicRareEliteRail.tga",edge="RankClassicRareEliteEdge.tga",corner="RankClassicRareEliteCorner.tga"},
    worldboss={rail="RankClassicBossRail.tga",edge="RankClassicBossEdge.tga",corner="RankClassicBossCorner.tga"},
}
local MODERN_REGIONS={"medallion"}
local function TrimTexture(parent,layer,sublevel,file)
    local t=parent:CreateTexture(nil,layer,nil,sublevel)
    t:SetBlendMode("BLEND")
    if file then t:SetTexture(rankMedia..file) end
    t:Hide()
    return t
end

local function NewTrim(f)
    local a=CreateFrame("Frame",nil,f)
    a:EnableMouse(false)
    a:Hide()
    -- Classic's original rails remain below its ornaments. Modern uses
    -- only a single transparent star outside the meter's existing rim.
    for _,key in ipairs({"top","base","edge","near"}) do
        a[key]=TrimTexture(a,"BORDER",0,CLASSIC_ART[key])
    end
    for _,key in ipairs({"upper","lower"}) do
        a[key]=TrimTexture(a,"ARTWORK",2,CLASSIC_ART[key])
    end
    a.split=TrimTexture(a,"BORDER",1)
    a.medallion=TrimTexture(a,"ARTWORK",3,modernRankFiles.elite)
    a.rareUpper=TrimTexture(a,"ARTWORK",2,SPECIAL_CLASSIC.rareelite.corner)
    a.rareLower=TrimTexture(a,"ARTWORK",2,SPECIAL_CLASSIC.rareelite.corner)
    a.rareGem=TrimTexture(a,"ARTWORK",3,SPECIAL_CLASSIC.rareelite.edge)
    a.bossEnd=TrimTexture(a,"ARTWORK",4,"RankClassicBossDragon.tga")
    return a
end

-- The meter text lanes and star use the same public dimensions. Reserve
-- space at layout time so a combat rank change never moves labels.
function Extras.ModernRankSize(body,width)
    local size=math.max(1,math.min(48,math.floor(body*.84+.5),math.floor(width*.38)))
    return size,math.floor(size*.39+.5)
end

local function LayoutTrim(f,parent,get)
    if f.trim then f.trim:Hide() end
    if parent.dockVertical or not f.flags.Rank then return 0 end
    local hp=parent.health:GetParent()
    local bottom=get("Resource") and parent.power:GetParent() or hp
    local mirror=get("Mirror")
    local side=mirror and "LEFT" or "RIGHT"
    local other=mirror and "RIGHT" or "LEFT"
    local sign=mirror and -1 or 1
    local a=f.trim
    if not a then a=NewTrim(f);f.trim=a end
    local hpLevel,powerLevel=parent.health:GetFrameLevel(),parent.power:GetFrameLevel()
    if f.modern then
        -- Health feedback draws at meter + 1, title text at meter + 4.
        a:SetFrameLevel(math.max(hpLevel,powerLevel)+2)
    else
        a:SetFrameLevel(math.min(parent.portrait:GetFrameLevel()-1,hpLevel,powerLevel))
    end
    a:ClearAllPoints()
    a:SetPoint("TOPLEFT",hp,"TOPLEFT")
    a:SetPoint("BOTTOMRIGHT",bottom,"BOTTOMRIGHT")
    a.mirrored=mirror
    local modern=f.modern
    local healthHeight=hp:GetHeight()
    local bodyHeight=healthHeight+(bottom~=hp and bottom:GetHeight() or 0)
    local u,v=mirror and 1 or 0,mirror and 0 or 1
    for key in pairs(CLASSIC_ART) do a[key]:ClearAllPoints();a[key]:SetShown(not modern) end
    for _,key in ipairs(MODERN_REGIONS) do a[key]:ClearAllPoints();a[key]:SetShown(modern) end
    for _,t in ipairs({a.rareUpper,a.rareLower,a.rareGem,a.bossEnd}) do t:ClearAllPoints();t:Hide() end
    a.split:ClearAllPoints()
    a.split:SetPoint("BOTTOMLEFT",hp,"BOTTOMLEFT")
    a.split:SetPoint("BOTTOMRIGHT",hp,"BOTTOMRIGHT")
    a.split:SetHeight(1);a.split:SetColorTexture(.04,.035,.04,1)
    a.split:SetShown(not modern and bottom~=hp)

    local extension
    if modern then
        local size,overlap=Extras.ModernRankSize(bodyHeight,parent.rankMeterWidth or get("Width"))
        extension=size-overlap
        a.medallion:SetSize(size,size)
        a.medallion:SetPoint(other,a,side,-sign*overlap,0)
        a.medallion:SetTexCoord(0,1,0,1)
    else
        -- Antique metallic rails and sculpted turns meet end-to-end. The
        -- horizontal rail stops inside the corner's short joining lip; no
        -- solid colour rectangle crosses the carved talons. Scale ornament
        -- height to the bar so the centre remains available for HP values.
        local cw=math.max(22,math.min(36,math.floor(healthHeight*1.30+.5)))
        local ch=math.min(cw*.5,math.max(5,bodyHeight*.48))
        local lip=cw/8
        extension=.18*cw
        local turn=.40*ch
        local join=.74*cw
        local function Rail(t,vertical,dy,flip)
            t:SetPoint(vertical..other,a,vertical..other,0,dy)
            t:SetPoint(vertical..side,a,vertical..side,-sign*join,dy)
            t:SetHeight(lip)
            t:SetTexCoord(0,1,flip and 1 or 0,flip and 0 or 1)
        end
        Rail(a.top,"TOP",lip/2,false)
        Rail(a.base,"BOTTOM",-lip/2,true)
        a.upper:SetSize(cw,ch);a.lower:SetSize(cw,ch)
        a.upper:SetPoint("TOP"..side,a,"TOP"..side,sign*extension,turn)
        a.lower:SetPoint("BOTTOM"..side,a,"BOTTOM"..side,sign*extension,-turn)
        a.upper:SetTexCoord(u,v,0,1);a.lower:SetTexCoord(u,v,1,0)
        a.edge:SetPoint("TOP"..side,a,"TOP"..side,lip/2*sign,-.50*ch)
        a.edge:SetPoint("BOTTOM"..side,a,"BOTTOM"..side,lip/2*sign,.50*ch)
        a.edge:SetWidth(lip)
        a.near:SetPoint("TOP"..other,a,"TOP"..other,-lip/2*sign,0)
        a.near:SetPoint("BOTTOM"..other,a,"BOTTOM"..other,-lip/2*sign,0)
        a.near:SetWidth(lip)
        a.near:SetTexCoord(v,u,0,1)
        a.near:SetShown(not get("Portrait"))

        -- Preserve every original Elite/Rare rail/corner anchor above.
        -- Rare Elite's more expansive gilt wings are separately prepared
        -- at the same height: longer feathers, never taller into auras.
        -- The right half of the edge atlas holds the sapphire clasp.
        local gemHeight=math.min(31,bodyHeight*.64)
        a.rareGem:SetSize(gemHeight*22/32,gemHeight)
        a.rareGem:SetPoint(other,a,side,-sign*4,0)
        a.rareGem:SetTexCoord(.5+.5*u,.5+.5*v,0,1)
        a.edge:SetTexCoord(u,v,0,1)
        local rareWidth=math.min(42,cw*1.14)
        local rareExtension=extension+math.min(3,cw*.09)
        a.rareUpper:SetSize(rareWidth,ch);a.rareLower:SetSize(rareWidth,ch)
        a.rareUpper:SetPoint("TOP"..side,a,"TOP"..side,sign*rareExtension,turn)
        a.rareLower:SetPoint("BOTTOM"..side,a,"BOTTOM"..side,sign*rareExtension,-turn)
        a.rareUpper:SetTexCoord(u,v,0,1);a.rareLower:SetTexCoord(u,v,1,0)

        -- Scale the dragon as one piece, including its horns and neck.
        -- Keep its aspect ratio on both single and double meters.
        local crestHeight=math.min(48,bodyHeight+turn)
        local bossWidth=crestHeight*40/46
        a.bossEnd:SetSize(bossWidth,crestHeight)
        a.bossEnd:SetPoint(other,a,side,-sign*4,0)
        a.bossEnd:SetTexCoord(u,v,0,1)
        -- Reserve the widest *configured* ornament only for the external
        -- badge/status rail. Rank changes never reanchor anything in combat.
        extension=math.max(extension,rareExtension,bossWidth-4)
    end
    a.rankKind=nil
    return extension
end

local function PaintTrim(f,kind)
    local a=f.trim
    if not a then return end
    local c=metals[kind]
    if not c or f.parent.dockVertical then a:Hide();return end
    if a.rankKind~=kind then
        a.rankKind=kind
        -- Texture masks are grayscale/white. Retain their material shading
        -- and independently colour mixed ranks without colouring HP/power.
        local function Tint(texture,color)texture:SetVertexColor(color[1],color[2],color[3],1)end
        if f.modern then
            -- Solid, precoloured star art gives each tier a distinct,
            -- legible insignia, without layering or recolouring the meters.
            a.medallion:SetTexture(rankMedia..modernRankFiles[kind])
        else
            local special=SPECIAL_CLASSIC[kind]
            local isRareElite=kind=="rareelite"
            a.upper:SetShown(not isRareElite);a.lower:SetShown(not isRareElite)
            a.rareUpper:SetShown(isRareElite);a.rareLower:SetShown(isRareElite)
            a.rareGem:SetShown(isRareElite)
            local span=isRareElite and .5 or 1
            local u,v=a.mirrored and span or 0,a.mirrored and 0 or span
            a.edge:SetTexCoord(u,v,0,1)
            a.near:SetTexCoord(v,u,0,1)
            a.bossEnd:SetShown(kind=="worldboss")
            for _,key in ipairs({"top","base","edge","near","upper","lower"}) do
                local file=CLASSIC_ART[key]
                if special then
                    file=(key=="top" or key=="base") and special.rail
                        or (key=="edge" or key=="near") and special.edge or special.corner
                end
                a[key]:SetTexture(rankMedia..file)
                if special then a[key]:SetVertexColor(1,1,1,1) end
            end
            if not special then
                -- Original Elite and Rare rendering, unchanged.
                for _,key in ipairs({"top","base","edge","near"}) do Tint(a[key],c[1]) end
                for _,key in ipairs({"upper","lower"}) do Tint(a[key],c[2]) end
            end
        end
    end
    a:Show()
end

local function CastEdge(shell,modern)
    if not shell.lip then
        shell.lip=shell.fill:CreateTexture(nil,"OVERLAY")
        shell.lip:SetPoint("TOPLEFT");shell.lip:SetPoint("TOPRIGHT")
        shell.lip:SetHeight(1)
    end
    shell.lip:SetColorTexture(1,modern and .92 or .78,modern and .84 or .42,modern and .18 or .34)
end



local function RefreshRank(f)
    local p,demo=f.flags,f.preview
    local unit=f.unit or "target"
    local rank
    if f.parent.dockVertical then
        rank=p.Rank and Extras:RankBadge(demo,unit,f.key,f.modern)
    end
    PaintTrim(f,p.Rank and not f.parent.dockVertical and RankKind(demo,unit,f.key))
    f.rank:SetText(rank or "")
    f.rank:SetShown(not not (rank and not f.parent.rankInline))
end

local function RefreshIdentity(f)
    local p,demo=f.flags,f.preview
    local unit=f.unit or "target"
    local ok, painted = false, false
    if p.Marker then ok, painted = pcall(PaintMarker, f.mark, unit, demo) end
    f.mark:SetShown(ok and painted)
    Badge(f.quest,p.Quest and (demo or Known(UnitIsQuestBoss,unit)==true),QUEST,"!")
    Badge(f.leader,p.TargetLeader and not f.parent.leaderInline and
        Extras:LeaderSuffix(demo and (f.key=="situationalFriendly" or unit=="targettarget"),unit)~=nil,LEADER,"^")
    local faction
    if p.TargetPvP then
        if demo then faction=f.key=="situationalFriendly" and "Alliance" or "Horde"
        elseif Known(UnitIsPVPFreeForAll,unit)==true then faction="FFA"
        elseif Known(UnitIsPVP,unit)==true then faction=Known(UnitFactionGroup,unit) or "unknown" end
    end
    local pvpAtlas=PVP[faction]
    if faction=="Alliance" or faction=="Horde" then
        if not AtlasExists(pvpAtlas) then pvpAtlas="UI-HUD-UnitFrame-SmallCircle-"..faction end
    end
    Badge(f.pvp,faction~=nil,pvpAtlas,"P")
    RefreshRank(f)

    local canThreat=p.Threat and not f.restrictionPending and (demo or Known(UnitIsDead,unit)~=true)
    local status=canThreat and (demo and 3 or Known(UnitThreatSituation,"player",unit))
    local r,g,b=ThreatColor(status)
    if r and status>0 then PortraitThreat(f,r,g,b)
    else PortraitThreat(f) end
    local display,detail
    if canThreat and p.ThreatPercent then
        if demo then display,detail=100,3
        elseif type(UnitDetailedThreatSituation)=="function" and Known(UnitClassification,unit)~="minus" then
            local ok,tanking,detailStatus,_,raw=pcall(UnitDetailedThreatSituation,"player",unit)
            if ok and not secret(tanking) and type(tanking)=="boolean" then
                detail=not secret(detailStatus) and detailStatus or nil
                if tanking then display=Known(UnitThreatPercentageOfLead,"player",unit)
                else
                    display=not secret(raw) and raw or nil
                    if PlayerUtil and Known(PlayerUtil.IsPlayerEffectivelyTank)==true then detail=2 end
                end
            end
        end
    end
    local nr,ng,nb=ThreatColor(detail or status)
    if type(display)=="number" and display==display and math.abs(display)<1e9 and display~=0 and nr then
        local label=string.format("%.0f%%",display)
        local _,fontSize=f.threatText:GetFont()
        if secret(fontSize) or type(fontSize)~="number" then fontSize=12 end
        f.threatText:SetWidth(math.max(48,math.min(144,math.ceil(#label*fontSize*.75+8))))
        f.threatText:SetText(label)
        f.threatText:SetTextColor(nr,ng,nb)
        f.threatText:Show()
    else
        f.threatText:SetText("")
        f.threatText:Hide()
    end
end

function Extras:RefreshIdentity(parent)
    local f=parent.fdExtras
    if f and f.profile and f.flags then RefreshIdentity(f) end
end

-- The preview selector changes only the enemy sample rank; no event,
-- secure layout, native target or other sample needs to be rebuilt.
function Extras:RefreshPreviewRank(parent)
    local f=parent and parent.fdExtras
    if f and f.preview and f.key=="situationalEnemy" and f.flags then RefreshRank(f) end
end

-- Static name-row height (not a name measurement or native aura count).
-- User text, portrait and health geometry are never resized by an indicator.
local function IdentityLane(parent,get)
    local name=get("Name")
    if parent.dockVertical and parent.dockVisualBounds then
        local g=parent.dockVisualBounds
        local title=name~="hidden" and name~="nameplate" and g.title>0
        local y=title and (g.titleY+g.title/2) or (g.meterTop+9)
        local extent=title and math.max(g.assembly,g.titleWidth) or g.assembly
        return g.center-extent/2,g.center+extent/2,-y
    end
    local textRegion=name=="above" and parent.heading or name=="nameplate" and parent.plateName or parent.label
    -- The original native name text already uses public preconfigured
    -- anchors. Resolve only its Y anchor, never its contents or string width.
    local y=-parent:GetHeight()/2
    if textRegion and name~="hidden" then
        local ok,_,_,_,_,offset=pcall(textRegion.GetPoint,textRegion,1)
        if ok and not secret(offset) and type(offset)=="number" then
            if name=="above" then y=-math.min(parent:GetHeight()/2,8)
            elseif name=="nameplate" then y=-math.min(parent:GetHeight()/2,4)
            else y=y+offset end
        end
    end
    return -parent:GetWidth()/2,parent:GetWidth()/2,y
end

local function LayoutIdentity(f,parent,get)
    local mark,quest,leader,pvp=f.mark,f.quest,f.leader,f.pvp
    local extension=LayoutTrim(f,parent,get)
    local left,right,y=IdentityLane(parent,get)
    if get("Mirror") then left=left-extension else right=right+extension end
    local diameter=get("Portrait") and parent.portrait:GetWidth() or 0
    local portrait=diameter>=28
    for _,badge in ipairs({mark,quest,leader,pvp,f.rank,f.threatText}) do badge:ClearAllPoints() end
    local rightSide=not parent.dockVertical and get("Mirror")
    local railRight=not parent.dockVertical or (parent.dockVisualBounds and parent.dockVisualBounds.auraLeft)
    local railSide=railRight and "RIGHT" or "LEFT"
    local rail=railRight and right or left
    local function Place(badge,x,yOffset,size)
        badge:SetSize(size,size)
        badge:SetPoint("CENTER",parent,"TOP",x,yOffset)
    end
    if portrait then
        local size=math.max(8,math.min(14,math.floor(diameter*.29)))
        local inset=diameter*.1464
        for _,badge in ipairs({mark,quest,leader,pvp}) do badge:SetSize(size,size) end
        mark:SetSize(size*1.2,size*1.2)
        mark:SetPoint("CENTER",parent.portrait,rightSide and "TOPRIGHT" or "TOPLEFT",rightSide and -inset or inset,-inset)
        leader:SetPoint("CENTER",parent.portrait,rightSide and "TOPLEFT" or "TOPRIGHT",rightSide and inset or -inset,-inset)
        quest:SetPoint("CENTER",parent.portrait,rightSide and "BOTTOMRIGHT" or "BOTTOMLEFT",rightSide and -inset or inset,inset)
        pvp:SetPoint("CENTER",parent.portrait,"BOTTOM",0,1)
    else
        -- Fixed two-by-two compact rail next to the name/frame. In vertical
        -- presentations only the configured side is used to avoid the side
        -- aura lane; icon count/depth never moves an identity indicator.
        local sign=railRight and 1 or -1
        local near=rail+sign*7
        local far=rail+sign*18
        local railY=y
        if not parent.dockVertical then
            local height=parent:GetHeight()
            railY=height<20 and -height/2 or math.max(-height+10,math.min(-10,y))
        end
        Place(mark,far+sign,railY+6,12)
        Place(leader,near,railY+5,10)
        Place(quest,near,railY-5,10)
        Place(pvp,far,railY-5,10)
    end
    -- Rank only uses this rail when no literal prefix can be drawn.
    local rankSide=(parent.dockVertical or not portrait) and railSide or "LEFT"
    local rankSign=rankSide=="RIGHT" and 1 or -1
    local rankEdge=rankSide=="RIGHT" and right or left
    f.rank:SetPoint(rankSide=="RIGHT" and "LEFT" or "RIGHT",parent,"TOP",rankEdge+rankSign*(portrait and 4 or 25),y)
    f.rank:SetJustifyH(rankSide=="RIGHT" and "LEFT" or "RIGHT")
    -- Percentage is a separate badge, not reserved name width. On the
    -- vertical rail's free side use the same static side but a second lane.
    local pctSide=parent.dockVertical and railSide or (rightSide and portrait and "LEFT" or "RIGHT")
    local pctSign=pctSide=="RIGHT" and 1 or -1
    local pctEdge=pctSide=="RIGHT" and right or left
    local pctGap=parent.dockVertical and (portrait and 32 or 53) or (portrait and 4 or 53)
    f.threatText:SetPoint(pctSide=="RIGHT" and "LEFT" or "RIGHT",parent,"TOP",pctEdge+pctSign*pctGap,y)
    f.threatText:SetWidth(48)
    f.threatText:SetJustifyH(pctSide=="RIGHT" and "LEFT" or "RIGHT")
    return extension
end

-- Shared orientation-aware aura renderer is configured outside combat.
-- Native groups bind literally to targettarget and remain bounded by the
-- miniature's separately resolved aura preferences.
local function ClearMiniIdentity(a)
    local identity=a and a.miniIdentity
    if identity then
        PortraitThreat(identity)
        PaintTrim(identity,nil)
        for _,badge in ipairs({identity.mark,identity.quest,identity.leader,identity.pvp,identity.rank,identity.threatText}) do badge:Hide() end
        identity.rank:SetText("")
        identity.threatText:SetText("")
    end
    if a and a.status then a.status:Hide() end
end

local function ClearMiniature(a)
    if not a then return end
    Dock.SituationalFrames:ClearMiniature(a)
    ClearMiniIdentity(a)
end

local function SetMiniAuras(a,visible,demo,refresh)
    if a then Dock.SituationalFrames:ShowMiniatureAuras(a,visible,demo,refresh) end
end

local function AssistStatus(unit,demo)
    if demo then return "" end
    if Known(UnitIsUnconscious,unit) then return UNCONSCIOUS or "Unconscious" end
    if Known(UnitIsDeadOrGhost,unit) then return DEAD or "Dead" end
    if Known(UnitIsConnected,unit)==false then return PLAYER_OFFLINE or "Offline" end
    return ""
end
local function RefreshAlternate(f)
    local alt=f.alt
    if not alt then return end
    local native=TargetFrame and TargetFrame.powerBarAlt
    if f.preview or not native or (native.IsForbidden and native:IsForbidden()) or Known(native.IsShown,native)~=true then
        alt:Hide()
        return
    end
    local index=ALTERNATE_POWER_INDEX or (Enum and Enum.PowerType and Enum.PowerType.Alternate)
    if type(index)~="number" then alt:Hide() return end
    local ok=pcall(function()
        local value=UnitPower("target",index)
        if secret(value) or type(value)=="number" then
            local caption=Known(GetUnitPowerBarStrings,"target")
            if type(caption)~="string" or caption=="" then caption="Encounter power" end
            alt.label:SetFormattedText("%s: %d",caption,value)
            local barType
            if not secret(native.barInfo) and type(native.barInfo)=="table"
                and not (issecrettable and issecrettable(native.barInfo)) then barType=Known(function() return native.barInfo.barType end) end
            -- Counter or unknown mechanics are a numeric readout, not a guessed percentage.
            local ranged=type(barType)=="number" and barType~=(ALT_POWER_TYPE_COUNTER or 4) and pcall(function()
                local lo,hi=native.minPower,native.maxPower
                if not secret(lo) and not secret(hi) and (type(lo)~="number" or type(hi)~="number" or hi<=lo) then
                    error("Alternate power bounds unavailable")
                end
                alt.fill:SetMinMaxValues(lo,hi)
                alt.fill:SetValue(value)
            end)
            local texture=alt.fill:GetStatusBarTexture()
            if texture then texture:SetAlpha(ranged and 1 or 0) end
            alt:Show()
        else alt:Hide() end
    end)
    if not ok then alt:Hide() end
end

local function refreshTarget(f)
    local p, demo = f.flags, f.preview
    RefreshAlternate(f)
    RefreshIdentity(f)
    if p.Assist and f.assist then
        local a=f.assist
        local exists=demo or Known(UnitExists,"targettarget")==true
        if a.dockSecureUnit then
            -- Driver owns its visible body and hit surface; Lua never moves
            -- or changes a protected shown state in combat.
            local shown=a:IsShown()
            exists=not secret(shown) and shown==true
        else a:SetShown(not not exists) end
        if exists then
            local rendered=Dock.SituationalFrames:PaintMiniature(a,demo and "Target of target" or nil)
            local status=AssistStatus("targettarget",demo)
            if rendered==false and not demo and status=="" then status="Unavailable" end
            a.status:SetText(status)
            a.status:SetShown(not demo and status~="")
            SetMiniAuras(a,true,demo,f.auraDirty)
            f.auraDirty=nil
            if a.miniIdentity then RefreshIdentity(a.miniIdentity) end
        else
            ClearMiniature(a)
        end
    end
    if p.Points and f.combo then
        local use = demo or class=="ROGUE" or readable(UnitPowerType("player"))==Enum.PowerType.Energy
        f.combo:SetShown(not not use)
        if use then
            local count = demo and 4 or GetComboPoints("player","target")
            if not secret(count) and (type(count) ~= "number" or count == 0) then
                f.combo:Hide()
            else
                local cap=demo and 5 or (Enum and Enum.PowerType and Enum.PowerType.ComboPoints and Known(UnitPowerMax,"player",Enum.PowerType.ComboPoints))
                cap=type(cap)=="number" and math.max(0,math.min(5,cap)) or 5
                for i, segment in ipairs(f.combo.segments) do
                    segment:SetShown(i<=cap)
                    segment:SetValue(count)
                end
            end
        end
    end
end

local function detail(parent,r,g,b)
    local shell = Dock.SituationalFrames:DetailMeter(parent,r,g,b)
    shell.label = text(shell.fill)
    shell.label:SetPoint("LEFT",shell,4,0)
    shell.label:SetPoint("RIGHT",shell,-4,0)
    shell.label:SetJustifyH("CENTER")
    return shell
end

-- A single compact horizontal readout, even for a vertical parent.
local function CreateIdentity(f,parent,unit)
    f.parent,f.unit=parent,unit
    f.mark=icon(f,"Interface\\TargetingFrame\\UI-RaidTargetingIcons",12)
    f.quest,f.leader,f.pvp=NewAtlasBadge(f),NewAtlasBadge(f),NewAtlasBadge(f)
    f.rank=text(f);f.rank:Hide()
    f.threatText=text(f);f.threatText:Hide()
    f.rimTint=nil
end

local function MiniatureAppearance(profile,key)
    return Dock.MiniatureSettings:Appearance(profile,key)
end

local function MiniatureScale(profile,key,get)
    local settings=Dock.MiniatureSettings
    if settings.RelativeScale then return settings:RelativeScale(profile,key)/100 end
    return get("AssistRelativeScale")/100
end

local function layoutAssist(a,appearance,key,preview)
    local frames=Dock.SituationalFrames
    if not frames:ConfigureMiniature(a,appearance,key,preview,a.dockSecureUnit==true) then return false end
    local identity=a.miniIdentity
    identity:SetFrameLevel(a.portrait:GetFrameLevel()+4)
    identity.flags={}
    local any=false
    for _,field in ipairs({"Marker","Rank","Quest","TargetLeader","TargetPvP","Threat","ThreatPercent"}) do
        identity.flags[field]=appearance[field]==true
        if field~="ThreatPercent" then any=any or identity.flags[field] end
    end
    identity.key,identity.preview=key,preview
    identity.modern=appearance.Style=="modern"
    identity.portraitEnabled=appearance.Portrait==true
    local rankExtension=LayoutIdentity(identity,a,function(field)return appearance[field] end)
    identity:SetShown(any)
    -- Status always remains legible even when the optional name is hidden.
    -- Place the short text away from the four auras and fixed identity rail.
    a.status:ClearAllPoints()
    local g=a.dockVisualBounds
    if a.dockVertical and g then
        local right=g.auraLeft==true
        local extent=math.max(g.assembly or g.width,g.titleWidth or 0)/2
        local x=(g.center or 0)+(right and 1 or -1)*(extent+(any and 108 or 4))
        a.status:SetPoint(right and "LEFT" or "RIGHT",a,"TOP",x,-(g.meterTop or 0)-9)
    else
        -- Mirrored horizontal rank ornaments carry their decoration on
        -- this same side. Reserve the configured outer reach even while
        -- unranked so a live classification cannot obscure status text.
        local extra=appearance.Mirror and rankExtension or 0
        a.status:SetPoint("RIGHT",a,"LEFT",-4-extra,0)
    end
    return true
end

local function createAssist(f,parent,secure)
    local host=secure and parent or f
    local suffix=secure and "Assist"..(parent:GetName() or "") or nil
    local a=Dock.SituationalFrames:CreateMiniature(host,secure,suffix)
    if not a then return end
    a.status=text(a)
    a.status:SetTextColor(1,.58,.38)
    a.status:Hide()
    local identity=CreateFrame("Frame",nil,a)
    identity:SetAllPoints()
    identity:EnableMouse(false)
    CreateIdentity(identity,a,"targettarget")
    a.miniIdentity=identity
    if a.dockSecureUnit then
        a:HookScript("OnShow",function()
            a.refreshFace=true
            f.dirty=true
            f.auraDirty=true
        end)
        -- Shared miniature already clears its data on hide.
        a:HookScript("OnHide",function() ClearMiniIdentity(a) end)
    end
    return a
end

local function newTarget(parent)
    local f = CreateFrame("Frame",nil,parent)
    f:Hide()
    f:SetAllPoints()
    CreateIdentity(f,parent,"target")
    if (class=="ROGUE" or class=="DRUID") and GetComboPoints then
        f.combo = CreateFrame("Frame",nil,f)
        f.combo:SetSize(98,8)
        f.combo.segments = {}
        for i=1,5 do
            local bar = meter(f.combo,1,0.58,0.11)
            bar:SetSize(17,7)
            bar:SetPoint("LEFT",(i-1)*20,0)
            bar:SetMinMaxValues(i-1,i)
            f.combo.segments[i]=bar
        end
    end
    f:SetScript("OnEvent",function(self,name,unit)
        if self.sharedPower and (name=="UNIT_POWER_UPDATE" or name=="UNIT_MAXPOWER")
            and not secret(unit) and unit~=nil and unit~="player" and unit~="target" and unit~="targettarget" then return end
        local mini=self.assist
        if mini and (name=="PLAYER_TARGET_CHANGED" or (name=="UNIT_TARGET"
            and (secret(unit) or unit==nil or unit=="target" or unit=="targettarget"))) then
            ClearMiniature(mini)
            mini.refreshFace=true
            self.auraDirty=true
        end
        if name=="PLAYER_TARGET_CHANGED" or name=="ADDON_RESTRICTION_STATE_CHANGED" then
            -- A different or newly restricted target cannot inherit the
            -- previous target's threat color while native events settle.
            PortraitThreat(self)
            if mini then ClearMiniIdentity(mini) end
            if name=="ADDON_RESTRICTION_STATE_CHANGED" and C_Timer and C_Timer.After then
                -- The notice precedes new restrictions, so do not re-tint
                -- from a pre-restriction value on this same update.
                local token={}
                self.restrictionPending=token
                if mini and mini.miniIdentity then mini.miniIdentity.restrictionPending=token end
                C_Timer.After(0,function()
                    if self.restrictionPending==token then
                        self.restrictionPending=nil
                        if mini and mini.miniIdentity and mini.miniIdentity.restrictionPending==token then mini.miniIdentity.restrictionPending=nil end
                        self.dirty=true
                    end
                end)
            end
        end
        if name=="UNIT_TARGET" or name=="PLAYER_TARGET_CHANGED" or name=="UNIT_PORTRAIT_UPDATE"
            or name=="PLAYER_ENTERING_WORLD" or name=="UNIT_NAME_UPDATE" then
            if self.assist then self.assist.refreshFace=true end
            self.auraDirty=true
        elseif name=="UNIT_AURA" then self.auraDirty=true end
        self.dirty = true
    end)
    if parent.dockSecureUnit then
        parent:HookScript("OnShow",function()
            if f.assist then f.assist.refreshFace=true end
            f.auraDirty=true
            f.dirty=true
        end)
        parent:HookScript("OnHide",function() PortraitThreat(f) end)
    end
    parent.fdExtras = f
    return f
end

function Extras:StopTarget(parent)
    local f = parent.fdExtras
    if not f then return true end
    PortraitThreat(f)
    if f.secureAssist then
        if InCombatLockdown() then return false end
        if not Dock.SituationalFrames:SecureVisibility(f.secureAssist,nil) then return false end
    end
    for _,a in pairs({f.secureAssist,f.displayAssist}) do
        ClearMiniature(a)
        if a.miniIdentity then a.miniIdentity.restrictionPending=nil end
        if not a.dockSecureUnit then a:Hide() end
    end
    f:UnregisterAllEvents()
    f:SetScript("OnUpdate",nil)
    f:Hide()
    f.profile,f.restrictionPending,f.live=nil,nil,nil
    return true
end

-- Offscreen parking keeps the native cast bar ticking. A hidden-parent
-- fallback does not: do not mirror frozen progress while it is invisible.
-- Forward potentially restricted native values directly to display widgets.
local function mirrorCast(f,dt)
    f.elapsed = (f.elapsed or 0)+dt
    if f.elapsed < 0.033 then return end
    f.elapsed = 0
    local bar = TargetFrame and TargetFrame.spellbar
    local cast = f.cast
    if not bar or (bar.IsForbidden and bar:IsForbidden()) or not bar.Text
        or Known(bar.IsShown,bar)~=true or Known(bar.IsVisible,bar)~=true then
        cast:Hide()
        return
    end
    cast.fill:SetMinMaxValues(bar:GetMinMaxValues())
    cast.fill:SetValue(bar:GetValue())
    -- Native cast bar already represents cast/channel and interruption state.
    -- Prefer native colors delivered directly to the rendering sink (never
    -- inspect or compare restricted spellcasts).
    if bar.GetStatusBarColor then
        local ok=pcall(function() cast.fill:SetStatusBarColor(bar:GetStatusBarColor()) end)
        if not ok then cast.fill:SetStatusBarColor(.76,.48,.16) end
    end
    cast.label:SetText(bar.Text:GetText())
    cast.shield:SetShown(bar.BorderShield and readable(bar.BorderShield:IsShown()) or false)
    cast:Show()
end

-- Preview-only drag handles. Save offsets in the owning unit's coordinate
-- space so scaling or moving the layout carries the panels with it.
local function arrange(widget,parent,key,field,preview,edge,opposite,base,x,y,scale)
    local function move(dx,dy)
        widget:ClearAllPoints()
        widget:SetPoint(opposite,parent,edge,(x+dx)/scale,(base+y+dy)/scale)
    end
    move(0,0)
    if widget.dockSecureUnit then return end
    widget:EnableMouse(preview)
    widget:SetScript("OnUpdate",nil)
    widget:SetScript("OnDragStop",nil)
    if not preview then
        widget:SetScript("OnDragStart",nil)
        return
    end
    widget:RegisterForDrag("LeftButton")
    widget:SetScript("OnDragStart",function(self)
        if not Dock:CanEditFloatingOpacity() then return end
        local a,b=GetCursorPosition()
        local factor=parent:GetEffectiveScale()
        self:SetScript("OnUpdate",function()
            local u,v=GetCursorPosition()
            move((u-a)/factor,(v-b)/factor)
        end)
        self:SetScript("OnDragStop",function()
            self:SetScript("OnUpdate",nil)
            local u,v=GetCursorPosition()
            move(0,0)
            if widget:IsVisible() and Dock:CanEditFloatingOpacity() then
                Dock:SetDetailPosition(key,field,x+(u-a)/factor,y+(v-b)/factor)
            end
        end)
    end)
    widget:SetScript("OnHide",function(self) self:SetScript("OnUpdate",nil) end)
end

-- Keep the cast lane below power and the identity lane above the name.
-- Reserve configured space between casts and target changes to keep auras still.
local function SetExtrasLive(f,visible)
    if not f or f.live==visible then return end
    f.live=visible
    if visible then
        f:Show()
        f.auraDirty=true
        refreshTarget(f)
    else
        PortraitThreat(f)
        if f.assist then
            ClearMiniature(f.assist)
            if not f.assist.dockSecureUnit then f.assist:Hide() end
        end
        f:Hide()
    end
end

function Extras:Target(parent, profile, key, preview, replacing, prepare)
    local f = parent.fdExtras
    if parent.dockSecureUnit and InCombatLockdown() then return end
    local ready=f and f.profile==profile and f.preview==preview
    if not replacing and not preview then
        if f and f.profile then
            if not parent.dockSecureUnit and ready then SetExtrasLive(f,false)
            elseif not InCombatLockdown() then self:StopTarget(parent) end
        end
        return
    end
    if ready then
        if not parent.dockSecureUnit and not prepare then SetExtrasLive(f,replacing or preview) end
        return
    end
    -- The ordinary fallback is preconfigured outside combat as well; never
    -- create or resize a protected or dynamically selected mini during combat.
    if InCombatLockdown() then
        if not parent.fdExtrasPreparePending then
            parent.fdExtrasPreparePending=true
            if Dock.RequestNativeParityRefresh then Dock:RequestNativeParityRefresh() end
        end
        return
    end
    parent.fdExtrasPreparePending=nil
    parent.secureAssistFault=nil
    if self:StopTarget(parent)==false then parent.secureAssistFault=true; return end
    local function get(field) return Dock.SituationalFrames:Active(profile,key,field) end
    local flags, any = {}, false
    for _, item in ipairs(self.target) do
        local k = item[1]
        flags[k] = get(k) == true
        if k~="ThreatPercent" then any = any or flags[k] end
    end
    local canAlt=not preview and TargetFrame and TargetFrame.powerBarAlt and
        (type(ALTERNATE_POWER_INDEX)=="number" or Enum and Enum.PowerType and type(Enum.PowerType.Alternate)=="number")
    if not any and not canAlt then return end
    f = f or newTarget(parent)
    parent.secureAssistFault=nil
    f.assist=nil
    f.auraDirty=true
    f.flags, f.profile, f.preview, f.key = flags, profile, preview, key
    f:SetFrameLevel(parent.portrait:GetFrameLevel()+4)
    local frames = Dock.SituationalFrames
    local modern = get("Style") == "modern"
    f.modern,f.portraitEnabled=modern,get("Portrait")==true
    local width = parent.dockVertical and math.max(128,get("Width")) or get("Width")
    -- Use configured rows, never restricted live aura counts. Side-mounted
    -- vertical auras do not consume space above or below the frame.
    local strip = parent.auras
    local clearance = 0
    if not parent.dockVertical and strip and strip.layout and strip.layout.depth > 0 then
        clearance = strip.outerEdge
    end
    local upper = strip and strip.above and clearance or 0
    local top, bottom = upper + 2, clearance - upper + 1
    local function place(widget, field, upper)
        local scale=field=="Assist" and MiniatureScale(profile,key,get) or get(field.."Scale")/100
        local x,y=get(field.."X"),get(field.."Y")
        widget:SetScale(scale)
        local aboveExtra,belowExtra=0,0
        if field=="Assist" then
            local bounds=frames:MiniatureVisualBounds(widget)
            local half=widget:GetHeight()/2
            if bounds then
                aboveExtra=math.max(0,bounds.top-half)
                belowExtra=math.max(0,-bounds.bottom-half)
            end
        end
        local base=upper and (top+belowExtra*scale) or (-bottom-aboveExtra*scale)
        arrange(widget,parent,key,field,preview,upper and "TOP" or "BOTTOM",
            upper and "BOTTOM" or "TOP",base,x,y,scale)
        local depth=(widget:GetHeight()+aboveExtra+belowExtra)*scale+2
        if upper then top=top+depth else bottom=bottom+depth end
    end

    LayoutIdentity(f,parent,get)

    if flags.Assist then
        local appearance=MiniatureAppearance(profile,key)
        local previous=top
        local function Setup(a)
            if not a then return false end
            f.assist=a
            if not layoutAssist(a,appearance,key,preview) then return false end
            place(a,"Assist",true)
            return true
        end
        local useSecure=parent.dockSecureUnit==true and not preview
        if useSecure then
            f.secureAssist=f.secureAssist or createAssist(f,parent,true)
            if Setup(f.secureAssist) and frames:FitSecureHit(f.secureAssist,f.secureAssist.health:GetParent())
                and frames:SecureVisibility(f.secureAssist,"[@targettarget,exists] show; hide") then
                -- Root and displayed miniature share the same protected surface.
            else
                parent.secureAssistFault=true
                local retired=not f.secureAssist or frames:SecureVisibility(f.secureAssist,nil)
                top=previous
                if retired then
                    if f.secureAssist then ClearMiniature(f.secureAssist) end
                    f.displayAssist=f.displayAssist or createAssist(f,parent,false)
                    if not Setup(f.displayAssist) then flags.Assist=false end
                else flags.Assist=false end
            end
        else
            f.displayAssist=f.displayAssist or createAssist(f,parent,false)
            if not Setup(f.displayAssist) then flags.Assist=false end
        end
        if not flags.Assist then
            if f.assist and not f.assist.dockSecureUnit then f.assist:Hide() end
            top=previous
        end
    end
    if f.combo then
        f.combo:Hide()
        if flags.Points then place(f.combo,"Points",true) end
    end
    if flags.Cast then
        if not f.cast then
            f.cast = detail(f,0.76,0.48,0.16)
            f.cast.shield=icon(f.cast.fill,"Interface\\Icons\\Ability_Warrior_DefensiveStance",13)
            f.cast.shield:SetPoint("RIGHT",f.cast,"LEFT",-2,0)
        end
        f.cast:SetSize(width,14)
        frames:StyleDetail(f.cast, modern)
        CastEdge(f.cast,modern)
        place(f.cast,"Cast",false)
        if preview then
            f.cast:Show()
            f.cast.shield:Hide()
            f.cast.fill:SetMinMaxValues(0,100)
            f.cast.fill:SetValue(65)
            f.cast.label:SetText("Casting")
        else
            mirrorCast(f,1)

        end
    elseif f.cast then f.cast:Hide() end
    if canAlt then
        f.alt=f.alt or detail(f,.42,.44,.75)
        f.alt:SetSize(width,14)
        frames:StyleDetail(f.alt,modern)
        f.alt:ClearAllPoints()
        f.alt:SetPoint("TOP",parent,"BOTTOM",0,-bottom)
        f.alt:EnableMouse(false)
        RefreshAlternate(f)
    elseif f.alt then f.alt:Hide() end
    if not preview then
        for _, name in ipairs({"PLAYER_TARGET_CHANGED","PLAYER_ENTERING_WORLD","RAID_TARGET_UPDATE","GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED",
            "UNIT_THREAT_SITUATION_UPDATE","UNIT_THREAT_LIST_UPDATE","UNIT_TARGET","UNIT_CLASSIFICATION_CHANGED","UNIT_FACTION",
            "PLAYER_FLAGS_CHANGED","QUEST_LOG_UPDATE","ADDON_RESTRICTION_STATE_CHANGED"}) do event(f,name) end
        if flags.Assist then
            for _, name in ipairs({"UNIT_HEALTH","UNIT_MAXHEALTH","UNIT_NAME_UPDATE","UNIT_PORTRAIT_UPDATE",
                "UNIT_AURA","UNIT_FLAGS","UNIT_CONNECTION","UNIT_HEAL_PREDICTION","UNIT_ABSORB_AMOUNT_CHANGED","UNIT_HEAL_ABSORB_AMOUNT_CHANGED"}) do
                pcall(f.RegisterUnitEvent,f,name,"targettarget")
            end
        end
        if canAlt then
            event(f,"UNIT_POWER_BAR_SHOW")
            event(f,"UNIT_POWER_BAR_HIDE")
        end
        -- Register each event once. Three units exceed older clients' two-unit filter.
        local points = flags.Points and f.combo
        f.sharedPower = flags.Assist and canAlt
        for _,name in ipairs({"UNIT_POWER_UPDATE","UNIT_MAXPOWER"}) do
            if f.sharedPower then event(f,name)
            elseif canAlt then f:RegisterUnitEvent(name,"player","target")
            elseif points and flags.Assist then f:RegisterUnitEvent(name,"player","targettarget")
            elseif points then f:RegisterUnitEvent(name,"player")
            elseif flags.Assist then f:RegisterUnitEvent(name,"targettarget") end
        end
        if points and flags.Assist then f:RegisterUnitEvent("UNIT_DISPLAYPOWER","player","targettarget")
        elseif points then f:RegisterUnitEvent("UNIT_DISPLAYPOWER","player")
        elseif flags.Assist then f:RegisterUnitEvent("UNIT_DISPLAYPOWER","targettarget") end
        if points then
            event(f,"COMBO_TARGET_CHANGED")
            f:RegisterUnitEvent("UNIT_POWER_FREQUENT","player")
            pcall(f.RegisterUnitEvent,f,"UNIT_POWER_POINT_CHARGE","player")
        end
    end
    if not preview then
        f:SetScript("OnUpdate",function(self,dt)
            if self.dirty then self.dirty=nil; refreshTarget(self) end
            if self.flags.Cast then mirrorCast(self,dt) end
        end)
    end
    if prepare and not parent.dockSecureUnit and not preview then
        f.live=false
        f:Hide()
    else
        f.live=true
        refreshTarget(f)
        f:Show()
    end
end
