local addon, Dock = ...
local Preview = {}
Dock.NameplatePreview = Preview

-- Inert examples. No world unit, native pool or targeting changes.
local samples = {
    friendlyPlayer = { "Auralindria-Ironstake",           "MAGE",    true,  true  },
    friendlyNpc    = { "Stormwind Royal Guard", false,     true,  false },
    enemyPlayer    = { "Gorath",           "WARRIOR", false, true  },
    enemyNpc       = { "Blackrock Flameweaver",  false,     false, false },
}
local colors = {
    green = {0, 1, 0}, friendly = {.12, .65, .20},
    hostile = {1, .18, .18}, native = {1, 1, 1},
    MAGE = {.25, .78, .92}, WARRIOR = {.78, .61, .43},
}
local secret = issecretvalue or function() return false end
local function publicNumber(value)
    return not secret(value) and type(value)=="number" and value==value and math.abs(value)<math.huge
end
local function number(value, base, low, high)
    if not publicNumber(value) then value=base end
    return math.min(high, math.max(low,value))
end
local function attempt(obj,method,...)
    if not obj or type(obj[method])~="function" then return false end
    local ok,value=pcall(obj[method],obj,...)
    return ok and not secret(value) and value~=false,value
end
local function read(obj,method)
    local ok,value=attempt(obj,method)
    if ok then return value end
end
local function nativeBool(key, fallback)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if get then
        local ok, value = pcall(get, key)
        if ok and not secret(value) then
            if value == "1" or value == 1 or value == true then return true end
            if value == "0" or value == 0 or value == false then return false end
        end
    end
    return fallback
end
local function place(region, point, parent, relative, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, parent, relative, x or 0, y or 0)
end
local function toggle(region, value)
    if value then region:Show() else region:Hide() end
end
local function passive(frame)
    frame:EnableMouse(false)
    attempt(frame,"EnableMouseWheel",false)
    return frame
end
local function fill(parent, layer, r, g, b, alpha)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetColorTexture(r, g, b, alpha or 1)
    return tex
end
local function ink(parent, template)
    local label = parent:CreateFontString(nil, "OVERLAY", template)
    label:SetJustifyH("CENTER")
    if label.SetWordWrap then label:SetWordWrap(false) end
    return label
end
local function templateName()
    return _G.SystemFont_NamePlate and "SystemFont_NamePlate" or "GameFontHighlight"
end
local function classColor(class)
    local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c and not secret(c) and publicNumber(c.r) and publicNumber(c.g) and publicNumber(c.b) then
        return {c.r,c.g,c.b}
    end
    return colors[class] or colors.native
end
local function drawColor(sample,role,policy,nativeClassic)
    local class,friendly,player=sample[2],sample[3],sample[4]
    if policy=="green" or (policy=="auto" and role=="friendlyNpc") then return colors.green end
    if policy=="reaction" then
        local c=FACTION_BAR_COLORS and FACTION_BAR_COLORS[friendly and 5 or 2]
        if c and not secret(c) and publicNumber(c.r) and publicNumber(c.g) and publicNumber(c.b) then return {c.r,c.g,c.b} end
        return friendly and colors.friendly or colors.hostile
    end
    if player and (policy=="class" or (friendly and nativeBool("nameplateUseClassColorForFriendlyPlayerUnitNames",false))) then
        return classColor(class)
    end
    if nativeClassic then return friendly and colors.green or colors.hostile end
    return colors.native
end
local function healthColor(sample)
    if sample[4] and nativeBool(sample[3] and "nameplateShowFriendlyClassColor" or "nameplateShowClassColor",false) then
        return classColor(sample[2])
    end
    return sample[3] and colors.friendly or colors.hostile
end

-- Private sample icons expose their role only; never request a unit/spell aura.
local auraLabels={buff="Example buff",debuff="Example debuff",
    control="Example crowd control",loss="Example loss of control"}
local function hideAuraTooltip(hit)
    if GameTooltip and GameTooltip:IsOwned(hit) then GameTooltip:Hide() end
end
local function showAuraTooltip(hit)
    local title=auraLabels[hit.fdAuraKind]
    if not title or not GameTooltip then return end
    GameTooltip:SetOwner(hit,"ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine("Preview only - not a live aura.",1,1,1,true)
    GameTooltip:Show()
end

local function build(host)
    local p = {}
    p.scene = passive(CreateFrame("Frame",nil,host))
    p.scene:SetAllPoints(host)
    if p.scene.SetClipsChildren then p.scene:SetClipsChildren(true) end
    local backdrop = fill(p.scene,"BACKGROUND",.025,.032,.038,.72)
    backdrop:SetAllPoints(p.scene)
    local upper=fill(p.scene,"BORDER",.55,.55,.60,.16)
    upper:SetHeight(1);upper:SetPoint("TOPLEFT",p.scene,"TOPLEFT");upper:SetPoint("TOPRIGHT",p.scene,"TOPRIGHT")
    local lower=fill(p.scene,"BORDER",.55,.55,.60,.16)
    lower:SetHeight(1);lower:SetPoint("BOTTOMLEFT",p.scene,"BOTTOMLEFT");lower:SetPoint("BOTTOMRIGHT",p.scene,"BOTTOMRIGHT")

    -- This anchor is in menu layout units. The separate group below it has
    -- native UI scale, so offsets, font heights, health and trim geometry
    -- retain the same physical size independent of the options-panel scale.
    p.reference=passive(CreateFrame("Frame",nil,p.scene));p.reference:SetSize(1,1)
    p.plateLayer=passive(CreateFrame("Frame",nil,p.scene));p.plateLayer:SetSize(1,1)
    p.plateLayer:SetFrameLevel(p.scene:GetFrameLevel()+4)
    place(p.plateLayer,"CENTER",p.reference,"CENTER")
    p.center=passive(CreateFrame("Frame",nil,p.plateLayer));p.center:SetSize(1,1)
    p.center:SetPoint("CENTER",p.plateLayer,"CENTER")

    p.bar=passive(CreateFrame("StatusBar",nil,p.plateLayer))
    p.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    p.bar:SetMinMaxValues(0,100);p.bar:SetValue(73)
    p.trough=fill(p.bar,"BACKGROUND",.08,.09,.11,1);p.trough:SetAllPoints(p.bar)
    p.classicBorder=p.bar:CreateTexture(nil,"ARTWORK",nil,-1)
    p.classicBorder:SetTexture("Interface\\Tooltips\\Nameplate-Border");p.classicBorder:Hide()
    p.nativeSelected=p.bar:CreateTexture(nil,"OVERLAY",nil,2)
    p.nativeSelected:SetAllPoints(p.bar);p.nativeSelected:Hide()
    p.nativeGlow=p.bar:CreateTexture(nil,"OVERLAY",nil,1)
    p.nativeGlow:SetColorTexture(1,1,1,.16)
    p.nativeGlow:SetBlendMode("ADD");p.nativeGlow:Hide()
    p.cast=passive(CreateFrame("StatusBar",nil,p.plateLayer))
    p.cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    p.cast:SetStatusBarColor(.94,.63,.17);p.cast:SetMinMaxValues(0,100);p.cast:SetValue(62)
    p.castWell=fill(p.cast,"BACKGROUND",.13,.11,.08);p.castWell:SetAllPoints(p.cast)
    local textLayer=passive(CreateFrame("Frame",nil,p.plateLayer));textLayer:SetAllPoints(p.plateLayer)
    textLayer:SetFrameLevel(p.plateLayer:GetFrameLevel()+2)
    p.name=ink(textLayer,templateName())
    p.level=ink(textLayer,templateName());p.level:SetText("40")
    p.healthText=ink(textLayer,templateName());p.healthText:SetJustifyH("RIGHT")
    p.healthText:Hide()
    p.mark=textLayer:CreateTexture(nil,"OVERLAY")
    p.mark:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    p.rank=textLayer:CreateTexture(nil,"OVERLAY")
    p.rank:SetTexture("Interface\\AddOns\\"..addon.."\\Media\\RankElite.tga")
    p.castIcon=textLayer:CreateTexture(nil,"OVERLAY")
    p.castIcon:SetTexCoord(.08,.92,.08,.92)
    p.castName=ink(textLayer,"GameFontHighlightSmall")

    p.auras,p.auraHits={},{}
    for i=1,3 do
        local aura=textLayer:CreateTexture(nil,"ARTWORK")
        aura:SetTexCoord(.08,.92,.08,.92);aura:Hide()
        p.auras[i]=aura
        local hit=passive(CreateFrame("Frame",nil,textLayer))
        hit:SetAllPoints(aura)
        hit:SetFrameLevel(textLayer:GetFrameLevel()+1)
        hit:EnableMouse(true)
        attempt(hit,"SetMouseClickEnabled",false)
        attempt(hit,"SetMouseMotionEnabled",true)
        hit:SetScript("OnEnter",showAuraTooltip)
        hit:SetScript("OnLeave",hideAuraTooltip)
        hit:SetScript("OnHide",hideAuraTooltip)
        hit:Hide()
        p.auraHits[i]=hit
    end
    p.aura=p.auras[1] -- first sample for legacy callers/tests
    p.status=ink(p.scene,"GameFontDisableSmall")
    p.status:SetWidth(240);p.status:SetPoint("BOTTOM",p.scene,"BOTTOM",0,4)
    p.status:SetWordWrap(true)
    p.status:Hide()
    return p
end

-- These are private sample strings only. Remove the preceding draw's width
-- before measuring, so a short native sample never truncates a later long one.
local function naturalWidth(label)
    local width=read(label,"GetUnboundedStringWidth")
    if publicNumber(width) and width>0 then return width end
    label:SetWidth(0)
    width=read(label,"GetStringWidth")
    return publicNumber(width) and width or nil
end

local function scaleFor(host)
    local a,b=read(UIParent,"GetEffectiveScale"),read(host,"GetEffectiveScale")
    if publicNumber(a) and publicNumber(b) and a>0 and b>0 then return a/b end
    return 1
end
local function status(p,message)
    p.status:SetText(message or "")
    toggle(p.status,message~=nil and message~="")
end

local scaleEvents={"DISPLAY_SIZE_CHANGED","UI_SCALE_CHANGED"}
local function isVisible(widget)
    local ok,v=attempt(widget,"IsVisible")
    return ok and v==true
end
local function watchScale(widget,enable)
    if widget.fdScaleWatching==enable then return end
    widget.fdScaleWatching=enable
    for _,event in ipairs(scaleEvents) do attempt(widget,enable and "RegisterEvent" or "UnregisterEvent",event) end
end
local function redraw(widget)
    if widget.fdRole then Preview:Draw(widget,widget.fdRole,widget.fdOptions,widget.fdContext) end
end
function Preview:Create(parent)
    local widget=passive(CreateFrame("Frame",nil,parent))
    widget:SetSize(408,134)
    widget:SetScript("OnShow",function(self) watchScale(self,true);redraw(self) end)
    widget:SetScript("OnHide",function(self)
        watchScale(self,false)
        local p=self.fdNameplateSample
        if p then for _,hit in ipairs(p.auraHits) do hideAuraTooltip(hit) end end
    end)
    widget:SetScript("OnSizeChanged",redraw)
    widget:SetScript("OnEvent",function(self) if isVisible(self) then redraw(self) end end)
    function widget:RefreshScale()
        local p=self.fdNameplateSample
        if p and p.ratio~=scaleFor(self) then redraw(self) end
    end
    function widget:Update(settings,scope,context)
        local schema=Dock.NameplateSettings
        local role=samples[scope] and scope or "enemyNpc"
        if not schema or not schema.Resolved then return end
        self.fdRole,self.fdOptions,self.fdContext=role,schema:Resolved(settings or {},role),context
        if not self.fdNameplateSample then
            self.fdNameplateSample=build(self)
            watchScale(self,isVisible(self))
        end
        redraw(self)
    end
    return widget
end

local function geometry(options,role,nativeOnly,health,lineHeight,context,nameWidth,healthTextWidth,inlineWidth,inlineHeight)
    local g=Dock.NameplatePreviewGeometry
    if g and g.Resolve then
        local ok,v=pcall(g.Resolve,g,options,{role=role,scope=role,example=context.example,rank=context.rank,
            marker=context.marker,aura=context.aura,nativeOnly=nativeOnly,healthVisible=health,nameHeight=lineHeight,
            nameRenderedWidth=nameWidth,healthTextWidth=healthTextWidth,inlineRenderedWidth=inlineWidth,inlineHeight=inlineHeight})
        if ok and type(v)=="table" and not secret(v) then return v end
    end
    -- Representative fallback when the build doesn't expose native layout
    -- reads. Deliberately disclose the approximation in the preview.
    local width=123*number(options.width,100,75,125)/100
    local height=10*number(options.height,100,75,125)/100
    local x=nativeOnly and 0 or number(options.offsetX,0,-32,32)
    local y=nativeOnly and 0 or number(options.offsetY,0,-32,32)
    return {exact=false,healthWidth=width,healthHeight=height,healthX=x,healthY=y,
        castWidth=width,castHeight=6*number(options.castScale,100,50,150)/100,castX=x,castY=y-height/2-8,
        offsetX=x,offsetY=y,nameX=x,nameY=nativeOnly and 0 or y+height/2+9,nameHeight=13,nameAlign="CENTER",
        nameWidth=width,levelX=x+width/2+12,levelY=y,levelWidth=20,levelFontHeight=11,showLevel=true,
        markerSize=14*number(options.markerScale,100,50,150)/100,
        auraSize=12*number(options.auraScale,100,50,150)/100,auraGap=2,nameGap=2}
end
local function atlas(tex,name)
    if not name then return false end
    return attempt(tex,"SetAtlas",name,false)
end
local function nativeState(p,g,state,custom,health)
    p.nativeSelected:Hide();p.nativeGlow:Hide()
    if custom or not health or state=="normal" then return end
    if not g.nativeClassic and (state=="target" or state=="focus")
        and NamePlateConstants and atlas(p.nativeSelected,NamePlateConstants.SELECTED_BORDER_ATLAS) then
        local color=state=="focus" and NAMEPLATE_BORDER_FOCUS_TARGET_COLOR or NAMEPLATE_BORDER_TARGET_COLOR
        if color and publicNumber(color.r) and publicNumber(color.g) and publicNumber(color.b) then
            p.nativeSelected:SetVertexColor(color.r,color.g,color.b,1)
        else p.nativeSelected:SetVertexColor(1,.92,.23,1) end
        p.nativeSelected:Show()
    else
        -- Native Classic and hover use a fill-local cue rather than a full
        -- stock selected-border outline.
        local fillTexture=p.bar:GetStatusBarTexture()
        if fillTexture then p.nativeGlow:SetAllPoints(fillTexture);p.nativeGlow:Show() end
    end
end
local function nativeBars(p,g)
    local bar=p.bar:GetStatusBarTexture()
    if g.nativeClassic then
        p.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-TargetingFrame-BarFill")
        p.trough:SetColorTexture(.08,.09,.11,1)
        local w,h=g.healthBorderWidth,g.healthBorderHeight
        if publicNumber(w) and w>0 and publicNumber(h) and h>0 then
            p.classicBorder:SetSize(w,h)
            place(p.classicBorder,"CENTER",p.center,"CENTER",g.holderX or 0,g.holderY or 0)
            p.classicBorder:Show()
        else p.classicBorder:Hide() end
    else
        p.classicBorder:Hide()
        if not atlas(bar,"UI-HUD-CoolDownManager-Bar") then
            p.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        end
        if not atlas(p.trough,"UI-HUD-CoolDownManager-Bar-BG") then
            p.trough:SetColorTexture(.08,.09,.11,1)
        end
    end
    if g.nativeClassicCast then
        p.cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        p.cast:SetStatusBarColor(.94,.63,.17)
        p.castWell:SetColorTexture(0,0,0,.5)
    else
        if atlas(p.cast:GetStatusBarTexture(),"ui-castingbar-filling-standard") then
            p.cast:SetStatusBarColor(1,1,1)
        else
            p.cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
            p.cast:SetStatusBarColor(.94,.63,.17)
        end
        if not atlas(p.castWell,"ui-castingbar-background") then p.castWell:SetColorTexture(.13,.11,.08,1) end
    end
end
local function font(label,height,key,g,kind)
    local template=templateName()
    label:SetFontObject(template)
    local face,size,flags=label:GetFont()
    local styler=Dock.NameplateStyle
    if g and kind and styler and styler.PreviewNativeFont then
        local ok,f,h,fl=pcall(styler.PreviewNativeFont,styler,label,g,kind)
        if ok and type(f)=="string" and publicNumber(h) then
            face,size,flags,height=f,h,fl,h
        end
    end
    local fonts=Dock.Fonts
    height=number(height,size or 13,6,45)
    if fonts and fonts.NativeFace and fonts.Size and fonts.Flags and fonts.ApplyFont then
        face=fonts.NativeFace("plates") or face
        if type(face)=="string" then
            height=fonts.Size(height,"plates",true)
            local treatment=fonts.Flags("plates",flags or "",true,face)
            fonts.ApplyFont(label,face,height,treatment,"plates",true)
        end
    elseif type(face)=="string" and label.SetFont then
        label:SetFont(face,height,flags or "")
    end
end

function Preview:Draw(host,role,options,context)
    local p=host.fdNameplateSample
    if not p then p=build(host);host.fdNameplateSample=p end
    options,context=options or {},context or {}
    role=samples[role] and role or "enemyNpc"
    local sample=samples[role]
    local friendly=sample[3]
    local example=context.example or "normal"
    local visualState=context.state or "normal"
    local npc=not sample[4]
    local rankExample=context.rank or (example=="elite" or example=="rare" or example=="boss") and example or "normal"
    local castExample=context.cast or (example=="casting" or example=="protected" or example=="channel") and example or "off"
    local marked=context.marker
    if marked==nil then marked=example=="marked" end
    local boss=npc and rankExample=="boss"
    local rank=npc and (rankExample=="elite" and "elite" or rankExample=="rare" and "rare" or boss and "worldboss") or nil
    local sampleName=boss and (friendly and "Archbishop Benedictus" or "Onyxia") or sample[1]
    local casting=castExample~="off"
    p.level:SetText(boss and "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:0|t" or (sample[4] and "60" or "57"))
    p.castName:SetText(castExample=="channel" and "Mind Flay" or friendly and "Flash Heal" or "Fireball")
    p.castIcon:SetTexture(castExample=="channel" and "Interface\\Icons\\Spell_Shadow_SiphonMana" or friendly and "Interface\\Icons\\Spell_Holy_FlashHeal" or "Interface\\Icons\\Spell_Fire_FlameBolt")
    local displayRole=role
    local nativeOnly=role=="friendlyPlayer" and nativeBool("nameplateShowOnlyNameForFriendlyPlayerUnits",false)
    local health=options.health~="hide" and not nativeOnly and (options.health~="combat" or context.combat~=false)
    local inline=options.level=="inline"
    local g=geometry(options,displayRole,nativeOnly,health,nil,context)
    local custom=options.style=="classic" or options.style=="modern"
    -- The Boss sample has an unknown level. If its custom classification
    -- skull is actually visible, show it once, at the same left position
    -- as Elite/Rare. Hidden rank and Native style keep independent levels.
    local bossAsRank=boss and custom and g.showRank==true and not marked
    local renderOptions=options
    if bossAsRank then
        renderOptions={}
        for k,v in pairs(options) do renderOptions[k]=v end
        renderOptions.level="hide";inline=false
        g=geometry(renderOptions,displayRole,nativeOnly,health,nil,context)
    end
    p.name:SetText(sampleName)
    font(p.name,g.nameFontHeight or g.nameHeight,"plates",not custom and g or nil,"name")
    p.healthText:SetText(g.healthText or "")
    font(p.healthText,g.healthTextHeight or g.nameHeight,"plates",not custom and g or nil,"health")
    local face,lineHeight,flags=p.name:GetFont()
    local inlineWidth,inlineHeight
    if inline and type(face)=="string" and publicNumber(lineHeight) and p.level.SetFont then
        -- Exactly the same size and skull atlas markup as the real inline
        -- label. Measure this private sample before centering the full group.
        p.level:SetFontObject(templateName());p.level:SetFont(face,math.max(8,lineHeight-1),flags or "")
        if boss then
            local side=math.max(16,math.floor(lineHeight*1.8+.5))
            p.level:SetText("|A:ui-hud-nameplates-levelindicator-skull:"..side..":"..side.."|a")
            inlineWidth,inlineHeight=side,side
        else inlineWidth,inlineHeight=naturalWidth(p.level),math.max(8,lineHeight-1) end
    end
    if publicNumber(lineHeight) then
        local nameWidth=naturalWidth(p.name)
        local hpWidth=naturalWidth(p.healthText)
        g=geometry(renderOptions,displayRole,nativeOnly,health,lineHeight,context,nameWidth,publicNumber(hpWidth) and hpWidth+4 or nil,inlineWidth,inlineHeight)
    end
    host.fdSampleIssues=g.issues
    host.fdLimitHint=nil
    if g.issues and (g.issues.width or g.issues.height or g.issues.offsetX or g.issues.offsetY) then
        host.fdLimitHint="Sample geometry is limited by its native layout. Actual plates may have different available space."
    end
    local ratio=scaleFor(host)
    p.plateLayer:SetScale(ratio);p.ratio=ratio
    place(p.reference,"CENTER",p.scene,"CENTER",0,0)

    local width=number(g.healthWidth,123,1,2000)
    local height=number(g.healthHeight,10,1,2000)
    p.bar:SetSize(width,height)
    place(p.bar,"CENTER",p.center,"CENTER",g.healthX,g.healthY)
    nativeBars(p,g)
    if custom then p.classicBorder:Hide() end
    toggle(p.trough,not custom)
    toggle(p.castWell,not custom)
    local hpColor=healthColor(sample)
    p.bar:SetStatusBarColor(hpColor[1],hpColor[2],hpColor[3])
    p.bar:SetAlpha(number(options.healthOpacity,100,0,100)*.01)
    toggle(p.bar,health)
    local styler=Dock.NameplateStyle
    -- Native health values are an independent sample label, not part of the name.
    p.healthText:SetText(g.healthText or "")
    p.healthText:SetWidth(math.max(1,width-8))
    place(p.healthText,"RIGHT",p.bar,"RIGHT",-4,0)
    toggle(p.healthText,health and g.healthText~=nil and g.healthText~="")

    if g.inlineAvailable==false then inline=false end
    -- Canonical applied font/effects; pending profile selection is disclosed
    -- by the Appearance panel and never applied to a native/shared font here.
    local face,actualHeight,flags=p.name:GetFont()
    if inline and type(face)=="string" and publicNumber(actualHeight) and p.level.SetFont then
        p.level:SetFontObject(templateName());p.level:SetFont(face,math.max(8,actualHeight-1),flags or "")
        if p.name.GetShadowColor and p.name.GetShadowOffset and p.level.SetShadowColor and p.level.SetShadowOffset then
            p.level:SetShadowColor(p.name:GetShadowColor());p.level:SetShadowOffset(p.name:GetShadowOffset())
        end
    else
        font(p.level,g.levelFontHeight or 11,"plates",g,"level")
    end
    p.name:SetText(sampleName);p.name:SetJustifyH(g.nameAlign or "CENTER")
    local nameWidth=number(g.nameWidth,g.nameAlign=="LEFT" and (g.healthContainerWidth or width)-8
        or (g.rootWidth or width)-2*(g.inset or 0),1,2000)
    -- The layout's name rectangle is a nominal alignment lane; custom names
    -- themselves use a single anchor and their full natural fontstring width.
    local intrinsic=g.nameIntrinsic==true
    p.name:SetWidth(intrinsic and 0 or nameWidth)
    local nameX,nameY=g.nameX or 0,g.nameY or 0
    place(p.name,g.nameAlign or "CENTER",p.center,"CENTER",nameX,nameY)
    local color=drawColor(sample,displayRole,options.nameColor or "auto",g.nativeClassic)
    p.name:SetTextColor(color[1],color[2],color[3])
    p.level:SetTextColor(1,.82,.28)
    local opacity=number(options.nameOpacity,100,10,100)*.01
    p.name:SetAlpha(opacity);p.level:SetAlpha(inline and opacity or 1)
    local level=not bossAsRank and (inline or (options.level~="hide" and health and g.showLevel~=false))
    if inline then
        if intrinsic then
            place(p.level,"LEFT",p.name,"RIGHT",3,0)
        else
        local width=math.min(nameWidth,p.name:GetStringWidth() or nameWidth)
        if g.nameAlign=="LEFT" then
            place(p.level,"LEFT",p.name,"LEFT",width+3,0)
        elseif g.nameAlign=="RIGHT" then
            place(p.level,"LEFT",p.name,"RIGHT",3,0)
        else place(p.level,"LEFT",p.name,"CENTER",width*.5+3,0) end
        end
    else
        place(p.level,"CENTER",p.center,"CENTER",g.levelX or 0,g.levelY or 0)
    end
    toggle(p.level,level)

    local marker=marked and g.showMarker~=false
    local markerSize=number(g.markerSize,14,1,200)
    p.mark:SetSize(markerSize,markerSize)
    if publicNumber(g.markerX) and publicNumber(g.markerY) then place(p.mark,"CENTER",p.center,"CENTER",g.markerX,g.markerY)
    else place(p.mark,"RIGHT",p.name,"LEFT",-5,0) end
    toggle(p.mark,marker)
    local rankSize=number(g.rankSize,22,1,200)
    p.rank:SetSize(rankSize,rankSize)
    local rankAtlas=bossAsRank and "ui-hud-nameplates-levelindicator-skull"
        or rankExample=="rare" and "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" or "nameplates-icon-elite-gold"
    if not atlas(p.rank,rankAtlas) then
        if bossAsRank then p.rank:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
        else p.rank:SetTexture("Interface\\AddOns\\"..addon.."\\Media\\"..(rankExample=="rare" and "RankRare.tga" or "RankElite.tga")) end
    end
    if publicNumber(g.rankX) and publicNumber(g.rankY) then place(p.rank,"CENTER",p.center,"CENTER",g.rankX,g.rankY)
    else place(p.rank,"RIGHT",p.name,"LEFT",-5,0) end
    toggle(p.rank,not marker and g.showRank==true)
    -- An aura is an actual sample spell, not the spell icon of the cast.
    local aura=not nativeOnly and g.showAura==true
    local cast=casting and not nativeOnly and g.showCast~=false
    local auraSamples=g.auras or (aura and {{kind=g.auraKind,size=g.auraSize,x=g.auraX,y=g.auraY}} or {})
    for i,texture in ipairs(p.auras) do
        local sampleAura=aura and auraSamples[i]
        local hit=p.auraHits[i]
        if sampleAura then
            local auraSize=number(sampleAura.size,12,1,200)
            texture:SetSize(auraSize,auraSize)
            if sampleAura.kind=="buff" then texture:SetTexture("Interface\\Icons\\Spell_Holy_WordFortitude")
            elseif sampleAura.kind=="control" or sampleAura.kind=="loss" then texture:SetTexture("Interface\\Icons\\Spell_Frost_FrostNova")
            else texture:SetTexture("Interface\\Icons\\Spell_Shadow_ShadowWordPain") end
            if publicNumber(sampleAura.x) and publicNumber(sampleAura.y) then place(texture,"CENTER",p.center,"CENTER",sampleAura.x,sampleAura.y)
            else place(texture,"BOTTOM",p.name,"TOP",0,g.auraGap or 2) end
            texture:Show()
            local changed=hit.fdAuraKind~=sampleAura.kind
            hit.fdAuraKind=sampleAura.kind
            hit:Show()
            if changed and GameTooltip and GameTooltip:IsOwned(hit) then showAuraTooltip(hit) end
        else
            hit.fdAuraKind=nil
            hideAuraTooltip(hit)
            hit:Hide();texture:Hide()
        end
    end
    p.cast:SetSize(number(g.castWidth,width,1,2000),number(g.castHeight,6,1,2000))
    place(p.cast,"CENTER",p.center,"CENTER",g.castX or 0,g.castY or -20)
    -- Keep native fill identity, channel and interrupt cues in the sample.
    local castAtlas=castExample=="channel" and "ui-castingbar-filling-channel"
        or castExample=="protected" and "ui-castingbar-uninterruptable" or "ui-castingbar-filling-standard"
    if not g.nativeClassicCast and atlas(p.cast:GetStatusBarTexture(),castAtlas) then
        p.cast:SetStatusBarColor(1,1,1)
    else
        p.cast:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        if castExample=="channel" then p.cast:SetStatusBarColor(.20,.72,.34)
        elseif castExample=="protected" then p.cast:SetStatusBarColor(.57,.57,.57)
        else p.cast:SetStatusBarColor(.94,.63,.17) end
    end
    toggle(p.cast,cast)
    local castIconSize=number(g.castIconSize,g.castHeight or 12,6,200)
    p.castIcon:SetSize(castIconSize,castIconSize)
    place(p.castIcon,"RIGHT",p.cast,"LEFT",-2,0)
    toggle(p.castIcon,cast and g.showCastIcon==true)
    font(p.castName,g.castFontHeight or 9,"plates",not custom and g or nil,"cast")
    if g.castInside==false then place(p.castName,"TOP",p.cast,"BOTTOM",0,-1)
    else place(p.castName,"CENTER",p.cast,"CENTER",0,0) end
    toggle(p.castName,cast and g.showCastName==true)
    -- The native painter owns stock trough, borders and level badge. Custom
    -- artwork is applied to both meters only after these native baselines.
    if styler and styler.PaintNativePreview then
        styler:PaintNativePreview(p,g,visualState,health,{
            style=options.style or "native",role=role,cast=cast and castExample or "off",
            rank=rankExample,marker=marked,aura=aura,inline=inline,levelVisible=level,
        },custom)
    else nativeState(p,g,visualState,custom,health) end
    if styler and styler.PaintPreview then
        styler:PaintPreview(p.bar,options.style or "native",health,options.rank~="hide" and rank or nil,visualState,"health")
        styler:PaintPreview(p.cast,options.style or "native",cast,nil,"normal","cast")
    end
    local hw,hh=read(host,"GetWidth"),read(host,"GetHeight")
    local halfW,halfH=1,1
    local function extent(x,y,w,h)
        if not (publicNumber(x) and publicNumber(y) and publicNumber(w) and publicNumber(h)) then return end
        halfW=math.max(halfW,math.abs(x)+w*.5)
        halfH=math.max(halfH,math.abs(y)+h*.5)
    end
    local realNameWidth=read(p.name,"GetStringWidth") or nameWidth
    if not publicNumber(realNameWidth) then realNameWidth=nameWidth end
    if not intrinsic then realNameWidth=math.min(realNameWidth,nameWidth) end
    local nameCenter=nameX+(g.nameAlign=="LEFT" and realNameWidth*.5 or g.nameAlign=="RIGHT" and -realNameWidth*.5 or 0)
    local nameHeight=publicNumber(actualHeight) and actualHeight or g.nameHeight or 14
    extent(nameCenter,nameY,realNameWidth,nameHeight)
    if health then extent(g.healthX,g.healthY,width+8,height+8) end
    if level then
        if inline then
            local levelWidth=read(p.level,"GetUnboundedStringWidth") or read(p.level,"GetStringWidth")
            if publicNumber(inlineWidth) then levelWidth=inlineWidth
            elseif not publicNumber(levelWidth) or boss then levelWidth=boss and nameHeight or nameHeight*2 end
            extent(nameCenter+realNameWidth*.5+3+levelWidth*.5,nameY,levelWidth,boss and levelWidth or nameHeight)
        else
            local segment=g.levelSegmentWidth or g.levelWidth or 28
            local segmentHeight=(g.healthHeight or height)+8
            if boss and custom then
                local nativeSide=g.levelHeight or 16
                local skullSide=math.min(40,math.max(24,math.floor(math.max(height*1.8,nativeSide*1.4)+.5)))
                segment,segmentHeight=math.max(segment,skullSide),math.max(segmentHeight,skullSide)
            end
            extent(g.levelX or 0,g.levelY or 0,segment,segmentHeight)
        end
    end
    if marker then extent(g.markerX or 0,g.markerY or 0,markerSize,markerSize)
    elseif g.showRank then extent(g.rankX or 0,g.rankY or 0,rankSize,rankSize) end
    if aura then
        for _,sampleAura in ipairs(auraSamples)do
            local size=number(sampleAura.size,12,1,200)
            extent(sampleAura.x or 0,sampleAura.y or 0,size,size)
        end
    end
    if cast then
        local cw=g.castWidth or width
        local ch=g.castHeight or 6
        extent(g.castX or 0,g.castY or 0,cw+8,ch+8)
        if g.showCastIcon then extent((g.castX or 0)-cw*.5-2-castIconSize*.5,g.castY or 0,castIconSize,castIconSize) end
        if g.showCastName and g.castInside==false then
            local castNameWidth=read(p.castName,"GetStringWidth") or cw
            extent(g.castX or 0,(g.castY or 0)-ch*.5-1-(g.castFontHeight or 10)*.5,castNameWidth,g.castFontHeight or 10)
        end
    end
    -- Preserve actual nameplate scale when it fits. A long intrinsic name
    -- must still be readable within the fixed preview well, so fit only when
    -- necessary, and clearly label the sample's local zoom.
    local zoom=ratio
    if publicNumber(hw) and publicNumber(hh) and hw>24 and hh>32 then
        if halfW*2*ratio>hw-12 or halfH*2*ratio>hh-12 then
            zoom=math.min(ratio,(hw-12)/(halfW*2),(hh-26)/(halfH*2))
            zoom=math.max(.05,zoom)
        end
    end
    p.plateLayer:SetScale(zoom)
    p.status:SetWidth(math.max(40,(hw or 248)-8))
    if zoom<ratio-.001 then status(p,("Preview fitted to %d%%"):format(math.floor(zoom/ratio*100+.5)))
    elseif not g.exact then status(p,"Example size (native unavailable)")
    else status(p,nil) end
end
