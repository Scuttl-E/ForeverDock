local _, Dock = ...
local G = {}
Dock.NameplatePreviewGeometry = G

-- Read only current Blizzard setup. No actual unit, nameplate, model or frame
-- is accessed here. Output positions are native UI units relative to the
-- centre of a representative native plate root, not the settings window.
-- The fallback dimensions are for Forever/Camelot, not Mainline.
local secret = issecretvalue or function() return false end
local function n(v)
    return not secret(v) and type(v)=="number" and v==v and v>-10000 and v<10000
end
local function public(v) return not secret(v) end
local function fld(t,k)
    if not public(t) or not t then return end
    local ok,v=pcall(function() return t[k] end)
    if ok and public(v) then return v end
end
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b=pcall(fn,...)
    if ok and public(a) and public(b) then return a,b end
end
local function clamp(v,base,min,max)
    return n(v) and math.max(min, math.min(max,v)) or base
end
local function cvar(key)
    return call(fld(C_CVar,"GetCVar") or GetCVar,key)
end
local function cnum(key,default,min,max)
    local value=cvar(key)
    local v=public(value) and tonumber(value)
    return clamp(v,default,min,max)
end
local function cbool(key,default)
    local value=cvar(key)
    if value==1 or value==true or value=="1" then return true end
    if value==0 or value==false or value=="0" then return false end
    return default
end
local function enum(domain,key) return fld(fld(Enum,domain),key) end
local function cbit(key,domain,entry)
    local index=enum(domain,entry)
    if n(index) then
        local v=call(fld(C_CVar,"GetCVarBitfield"),key,index)
        if type(v)=="boolean" then return v end
    end
end
local function pickEnum(domain,value,names)
    if value==nil then return end
    for _,name in ipairs(names) do
        if enum(domain,name)==value then return name end
    end
end

local sizeScales={Small={.75,.8,.8,.75}, Medium={1,1,1,1}, Large={1.25,1.25,1.25,1.25},
    ExtraLarge={1.4,1.4,1.4,1.4}, Huge={1.6,1.6,1.6,1.6}}
local function nativeInputs()
    local exact = true
    local native=NamePlateSetupOptions
    local styleValue=cnum("nameplateStyle",-1,-1,100)
    local nativeStyle=pickEnum("NamePlateStyle",styleValue,{"Classic","Thin","Modern","Block","CastFocus","HealthFocus","Legacy"})
    if not nativeStyle then
        if fld(native,"useClassicHealthBar")==true then nativeStyle="Classic"
        elseif fld(native,"unitNameAnchorStyle")==1 then nativeStyle=fld(native,"spellNameInsideCastBar")==true and "Block" or "Modern"
        elseif fld(native,"spellNameInsideCastBar")==true then nativeStyle="CastFocus"
        else nativeStyle="Thin" end
        exact=false
    end
    local classic=nativeStyle=="Classic"
    local sizeValue=cnum("nameplateSize",-1,-1,100)
    local sizeName=pickEnum("NamePlateSize",sizeValue,{"Small","Medium","Large","ExtraLarge","Huge"})
    local sc=sizeScales[sizeName] or sizeScales.Medium
    if not sizeName then exact=false end
    local scaleTable=fld(NamePlateConstants,classic and "NAME_PLATE_SCALES_CLASSIC_STYLE" or "NAME_PLATE_SCALES")
    local scale=fld(scaleTable,sizeValue)
    local hs0=classic and sizeName=="Small" and .8 or sc[1]
    local function readNative(key,value,min,max)
        local v=fld(native,key)
        if not n(v) or v<min or v>max then exact=false; return value end
        return v
    end
    local function readBool(key,value)
        local b=fld(native,key)
        if type(b)~="boolean" then exact=false;return value end
        return b
    end
    local hs=readNative("horizontalScale",hs0,.25,5)
    local vs=readNative("verticalScale",sc[2],.25,5)
    local classScale=readNative("classificationScale",sc[3],.25,5)
    local as=clamp(fld(scale,"aura"),classic and sizeName=="Small" and .8 or sc[4],.25,5)
    local auraFactor=cnum("nameplateAuraScale",1,.1,5)
    local auraPadding=cnum("nameplateDebuffPadding",2,0,100)
    local nHeight=readNative("healthBarFontHeight",(classic and 10 or 14)*vs,4,100)
    local hHeight=readNative("healthBarHeight",(classic and 10 or (nativeStyle=="Modern" or nativeStyle=="Block" or nativeStyle=="HealthFocus") and 20 or 13)*vs,1,200)
    local cHeight=readNative("castBarHeight",(classic and 10 or (nativeStyle=="Block" or nativeStyle=="CastFocus") and 16 or 6)*vs,1,100)
    local cFont=readNative("castBarFontHeight",10*vs,4,100)
    local cIcon=readNative("castIconHeight",10*vs,4,100)
    local castGap=readNative("castBarToHealthBarSpacing",(classic and 4 or 2)*vs,0,32)
    local nameGap=readNative("healthBarToNameAboveSpacing",(classic and 4 or 2)*vs,0,32)
    local inset=readNative("insetWidth",12*hs,0,100)
    local nameStyle=readNative("unitNameAnchorStyle",(nativeStyle=="Modern" or nativeStyle=="Block") and 1 or classic and 3 or 2,1,3)
    local castInside=readBool("spellNameInsideCastBar",classic or nativeStyle=="Block" or nativeStyle=="CastFocus")
    classic=readBool("useClassicHealthBar",classic)
    local classicCast=readBool("useClassicCastBar",classic)
    local cFullHeight=cHeight+(castInside and 0 or cIcon)
    local auraSize=clamp(fld(NamePlateConstants,"AURA_ITEM_HEIGHT"),25,1,100)*auraFactor*as
    local lWidth=readNative("playerLevelDiffWidth",28*classScale,4,200)
    local lHeight=readNative("playerLevelDiffHeight",((nativeStyle=="Modern" or nativeStyle=="Block") and 23 or 16)*classScale,1,200)
    local lFont=readNative("levelFontHeight",10*vs,4,100)
    local w,h=call(fld(C_NamePlate,"GetNamePlateSize"))
    if (not n(w) or w<=2 or not n(h) or h<=2) and nativeStyle and sizeName and n(styleValue) and styleValue>=0 then
        -- Blizzard's driver getters honour an explicitly supplied base size.
        -- They compute/read dimensions only; never call UpdateNamePlateOptions.
        local driver=NamePlateDriverFrame
        local readonlyScale={horizontal=hs,vertical=vs,classification=classScale,aura=as}
        local dw=call(fld(driver,"GetNamePlateWidth"),driver,styleValue,readonlyScale)
        local dh=call(fld(driver,"GetNamePlateHeight"),driver,styleValue,readonlyScale)
        if n(dw) and dw>2 and n(dh) and dh>2 then w,h=dw,dh end
    end
    if not n(w) or w<=2 or not n(h) or h<=2 then
        exact=false
        w=(classic and 152 or 190)*hs
        h=auraSize+auraPadding+(nameStyle~=1 and nHeight or 0)+hHeight+cHeight+(castInside and 0 or cFont)
    end
    local borderWidth=readNative("healthBarBorderWidth",classic and 128*hs or 0,0,600)
    local borderHeight=readNative("healthBarBorderHeight",classic and 16*vs or 0,0,200)
    return {exact=exact, nativeStyle=nativeStyle, nativeClassic=classic, nativeClassicCast=classicCast,
        rootWidth=w,rootHeight=h,horizontal=hs,vertical=vs,classificationScale=classScale,
        inset=inset,hHeight=hHeight,cHeight=cHeight,cFullHeight=cFullHeight,cFont=cFont,cIcon=cIcon,
        castInside=castInside,nHeight=nHeight,nameStyle=nameStyle,castGap=castGap,nameGap=nameGap,
        nameJustification=fld(native,"nameJustificationWhenAboveHealthBar")=="LEFT" and "LEFT" or "CENTER",
        auraSize=auraSize, auraGap=auraPadding,
        levelWidth=lWidth,levelHeight=lHeight,levelFontHeight=lFont,levelGap=5,
        healthBorderWidth=borderWidth,healthBorderHeight=borderHeight}
end

local function auraKinds(role,nativeOnly)
    if nativeOnly then return {} end
    if role=="friendlyNpc" then return cbool("nameplateShowDebuffsOnFriendly",false) and {"debuff"} or {} end
    local key,domain
    if role=="friendlyPlayer" then key,domain="nameplateFriendlyPlayerAuraDisplay","NamePlateFriendlyPlayerAuraDisplay"
    elseif role=="enemyPlayer" then key,domain="nameplateEnemyPlayerAuraDisplay","NamePlateEnemyPlayerAuraDisplay"
    else key,domain="nameplateEnemyNpcAuraDisplay","NamePlateEnemyNpcAuraDisplay" end
    local d,b,c=cbit(key,domain,"Debuffs"),cbit(key,domain,"Buffs"),
        cbit(key,domain,role=="enemyNpc" and "CrowdControl" or "LossOfControl")
    local kinds={}
    if d then kinds[#kinds+1]="debuff" end
    if b then kinds[#kinds+1]="buff" end
    if c then kinds[#kinds+1]=role=="enemyNpc" and "control" or "loss" end
    if d==nil and b==nil and c==nil and role~="friendlyPlayer" then kinds[#kinds+1]="debuff" end
    return kinds
end

function G:Resolve(opts,context)
    opts,context=opts or {},context or {}
    local role=context.role or context.scope or "enemyNpc"
    local nativeOnly=context.nativeOnly
    if nativeOnly==nil then nativeOnly=role=="friendlyPlayer" and cbool("nameplateShowOnlyNameForFriendlyPlayerUnits",false) end
    local visible=context.healthVisible
    if visible==nil then visible=opts.health~="hide" and (opts.health~="combat" or context.combat~=false) end
    visible=visible and not nativeOnly
    local base=nativeInputs()
    -- Preview-only switches compose: selection, cast, rank, raid marker and
    -- aura examples can coexist without mutating native settings.
    local example=context.example or "normal"
    local rank=context.rank or (example=="boss" or example=="elite" or example=="rare") and example or "normal"
    local marker=context.marker
    if marker==nil then marker=example=="marked" end
    local auraWanted=context.aura
    if auraWanted==nil then auraWanted=example=="normal" or example=="marked" end
    local percent=cbit("nameplateInfoDisplay","NamePlateInfoDisplay","CurrentHealthPercent")==true
    local value=cbit("nameplateInfoDisplay","NamePlateInfoDisplay","CurrentHealthValue")==true
    base.healthText=visible and ((value and "820" or "")..(value and percent and " " or "")..(percent and "73%" or "")) or ""
    base.healthTextHeight=base.nHeight
    base.reserve=nativeOnly and 0 or base.levelWidth+base.levelGap
    local lineHeight=clamp(context.nameHeight,base.nHeight,4,100)
    local rw,rh=base.rootWidth,base.rootHeight
    local castWidth=math.max(1,rw-2*base.inset)
    local holderWidth=math.max(1,castWidth-base.reserve)
    local holderX=(rw-base.reserve)*.5
    local holderY=base.cFullHeight+base.castGap+base.hHeight*.5
    local hpWidth=math.max(1,holderWidth-(base.nativeClassic and 24.25*base.horizontal or 0))
    local hpX=holderX-(base.nativeClassic and 8.625*base.horizontal or 0)
    local hpY=holderY+(base.nativeClassic and .5*base.vertical or 0)
    local castW=math.max(1,castWidth-(base.nativeClassicCast and 24.25*base.horizontal or 0))
    local castH=base.castInside and base.cFullHeight or base.cHeight
    local castX=rw*.5+(base.nativeClassicCast and 8.625*base.horizontal or 0)
    local castY=castH*.5+(base.castInside and 0 or base.cIcon)+(base.nativeClassicCast and .5*base.vertical or 0)
    local nameInside=base.nameStyle==1
    local nameAlign=(nativeOnly or base.nameStyle==3) and "CENTER" or (nameInside and "LEFT" or base.nameJustification)
    local nameGap=nativeOnly and 2 or base.nameGap
    local nameWidth=(nameInside and math.max(1,holderWidth-8)) or math.max(1,castWidth)
    local nameCenter=nameInside and holderX or (base.nameStyle==3 and holderX or rw*.5)
    local nameY=nameInside and holderY or holderY+base.hHeight*.5+nameGap+lineHeight*.5
    local input={rootWidth=rw,rootHeight=rh,allowOverflow=true,
        barLeft=hpX-hpWidth*.5,barRight=hpX+hpWidth*.5,barBottom=hpY-base.hHeight*.5,barTop=hpY+base.hHeight*.5,
        castLeft=castX-castW*.5,castRight=castX+castW*.5,castBottom=castY-castH*.5,castTop=castY+castH*.5,
        nameLeft=nameCenter-nameWidth*.5,nameRight=nameCenter+nameWidth*.5,nameBottom=nameY-lineHeight*.5,nameTop=nameY+lineHeight*.5,
        nameAlign=nameAlign,nameMode=nameInside and "inside" or "above",hasHealth=visible,onlyName=nativeOnly,
        nameHeight=lineHeight,nameGap=nameGap,castGap=base.castGap,levelReserve=base.reserve,
        healthTextReserve=base.healthText~="" and clamp(context.healthTextWidth,(#base.healthText)*lineHeight*.56+4,0,rw) or 0,
        nameRenderedWidth=context.nameRenderedWidth,nameUnboundedWidth=context.nameRenderedWidth,inlineRenderedWidth=context.inlineRenderedWidth,inlineGap=3,castLabelBottom=base.castInside and 0 or castY-castH*.5-base.cFont}
    local layout=Dock.NameplateLayout
    local solved=layout and layout.Resolve and layout.Resolve(input,opts)
    if type(solved)~="table" then
        base.exact=false
        solved=input
    end
    local function bounds(prefix)
        local l,r,b,t=solved[prefix.."Left"],solved[prefix.."Right"],solved[prefix.."Bottom"],solved[prefix.."Top"]
        if not (n(l) and n(r) and n(b) and n(t) and r>l and t>b) then
            l,r,b,t=input[prefix.."Left"],input[prefix.."Right"],input[prefix.."Bottom"],input[prefix.."Top"]
        end
        return (l+r)*.5-rw*.5,(b+t)*.5-rh*.5,r-l,t-b,l-rw*.5,r-rw*.5
    end
    local healthX,healthY,healthW,healthH=bounds("bar")
    local castCX,castCY,castWidthApplied,castHeightApplied=bounds("cast")
    local nameCX,nameCY,nameW,nameH,nameL,nameR=bounds("name")
    nameAlign=solved.nameAlign or nameAlign
    nameInside=(solved.nameMode or input.nameMode)=="inside"
    local nameAnchorX=nameAlign=="LEFT" and nameL or nameAlign=="RIGHT" and nameR or nameCX
    local nativeNameIntrinsic=base.nameStyle==3 and not nativeOnly
    local nameBottomPinned=(not opts.namePosition or opts.namePosition=="native") and not nameInside
    -- Measure the *rendered* sample, not the nominal anchor lane. The same
    -- helper is used for native live aura clearance, including inline data.
    local nameExtras={nameRenderedWidth=context.nameRenderedWidth,nameHeight=lineHeight,
        nativeNameIntrinsic=nativeNameIntrinsic,nameBottomPinned=nameBottomPinned,
        inlineSuffixWidth=solved.inlineSuffixWidth or 0,inlineHeight=context.inlineHeight}
    local nameVisual=layout and layout.ResolveNameVisualBounds and layout.ResolveNameVisualBounds(solved,nameExtras)
    local markerSize=22*clamp(opts.markerScale,100,50,150)/100
    local nativeRankSize=22*base.classificationScale -- Native classification frame footprint.
    local rankSize=20*base.classificationScale
    local markerX=nativeOnly and nameAnchorX or healthX-healthW*.5-markerSize*.5
    local markerY=nativeOnly and nameCY+nameH*.5+10+markerSize*.5 or healthY
    local rankAllowed=(role=="enemyNpc" or role=="friendlyNpc") and cbit("nameplateInfoDisplay","NamePlateInfoDisplay","RarityIcon")~=false
    local showRank=rankAllowed and opts.rank~="hide" and (rank=="elite" or rank=="rare" or rank=="boss" or context.exampleRank==true)
    local showMarker=marker==true
    if showMarker then showRank=false end
    -- Custom rank texture itself is stock 20px × 1.35; its frame, aura
    -- anchors, raid marker priority and Native style remain unchanged.
    if showRank and (opts.style=="classic" or opts.style=="modern") then
        rankSize=27*base.classificationScale
    end
    local auraKindsVisible={}
    if auraWanted then
        for _,kind in ipairs(auraKinds(role,nativeOnly)) do
            if opts.auraVisibility~="hide" or kind=="control" or kind=="loss" then
                auraKindsVisible[#auraKindsVisible+1]=kind
            end
        end
    end
    -- The actual adapter uses the same effective positions and closest-first
    -- order (including mixed Native/custom on one side).
    local ap=opts.auraPosition or "native"
    local positions=layout and layout.GetAuraPositions and layout.GetAuraPositions(opts) or {buff=ap,debuff=ap}
    local function direction(pos,kind)
        if layout and layout.AuraDirection then return layout.AuraDirection(pos,kind) end
        return pos=="native" and (kind=="buff" and "left" or "above") or pos
    end
    local togetherDirection=direction(positions.buff,"buff")==direction(positions.debuff,"debuff")
    if togetherDirection and opts.auraOrder=="buff"
        and auraKindsVisible[1]=="debuff" and auraKindsVisible[2]=="buff" then
        auraKindsVisible[1],auraKindsVisible[2]=auraKindsVisible[2],auraKindsVisible[1]
    end
    local auraSize=base.auraSize*(nativeOnly and 1 or clamp(opts.auraScale,100,50,150)/100)
    local basePad=math.max(0,base.auraGap)
    local auraSamples={}
    local ordinaryIndex=0
    local firstKind,firstX,firstY,firstSize,firstOffsetX,firstOffsetY
    local nativeControlSize=0
    for _,kind in ipairs(auraKindsVisible) do
        if kind=="loss" then nativeControlSize=math.max(nativeControlSize,auraSize*30/25)
        elseif kind=="control" then nativeControlSize=math.max(nativeControlSize,auraSize) end
    end
    local holderCenter=healthX+holderX-hpX
    local holderW=healthW+holderWidth-hpWidth
    solved.holderLeft,solved.holderRight=holderCenter-holderW*.5+rw*.5,holderCenter+holderW*.5+rw*.5
    -- Ordinary auras clear actual sample artwork, not invisible stock
    -- classification or level slots. Keep the native control lane intact.
    local leftEdge=healthX-healthW*.5+rw*.5
    if showRank then leftEdge=math.min(leftEdge,healthX-healthW*.5-nativeRankSize*.5-rankSize*.5+rw*.5) end
    if showMarker then leftEdge=math.min(leftEdge,markerX-markerSize*.5+rw*.5) end
    local nativeRight=healthX+healthW*.5+base.reserve+rw*.5
    local separateLevel=opts.level~="inline" and opts.level~="hide" and visible
    local rightEdge=separateLevel and nativeRight or healthX+healthW*.5+rw*.5
    local controlGap=5+base.reserve
    local controlRight=nativeControlSize>0 and math.max(rightEdge,nativeRight+controlGap+nativeControlSize) or rightEdge
    local widgetBottom=castCY-castHeightApplied*.5-(base.castInside and 0 or base.cFont)+rh*.5
    for _,kind in ipairs(auraKindsVisible) do
        local size=kind=="loss" and auraSize*30/25 or auraSize
        local ordinary=kind=="buff" or kind=="debuff"
        if ordinary then ordinaryIndex=ordinaryIndex+1 end
        local position=ordinary and positions[kind] or "native"
        local chained=ordinary and togetherDirection and firstKind~=nil
        local ox,oy=0,0
        if ordinary then
            if layout and layout.GetAuraOffset then ox,oy=layout.GetAuraOffset(opts,kind)
            else
                ox,oy=clamp(opts.auraX,0,-64,64),clamp(opts.auraY,0,-64,64)
                if opts.auraMode=="separate" then
                    ox,oy=clamp(opts[kind.."X"],ox,-64,64),clamp(opts[kind.."Y"],oy,-64,64)
                end
            end
        end
        local ax=healthX-healthW*.5+size*.5
        local ay=math.max(healthY+healthH*.5,nameCY+nameH*.5)+basePad+size*.5
        if kind=="buff" then ax=leftEdge-rw*.5-5-size*.5;ay=healthY
        elseif kind=="control" or kind=="loss" then
            ax=healthX+healthW*.5+base.levelGap+base.levelWidth+5+size*.5;ay=healthY
        end
        -- The shared pure resolver models the actual native list anchoring
        -- rules. The stock fallback remains a qualified illustrative sample.
        if layout and layout.ResolveAuraPosition then
            local resolved=layout.ResolveAuraPosition(solved,position,kind,size,basePad,{
                leftEdge=leftEdge,rightEdge=rightEdge,controlRight=controlRight,controlGap=controlGap,widgetBottom=widgetBottom,
                firstKind=chained and firstKind or nil,firstX=chained and firstX or nil,firstY=chained and firstY or nil,
                firstWidth=firstSize or auraSize,firstHeight=firstSize or auraSize,
                nameRenderedWidth=nameExtras.nameRenderedWidth,nameHeight=nameExtras.nameHeight,
                nativeNameIntrinsic=nameExtras.nativeNameIntrinsic,nameBottomPinned=nameExtras.nameBottomPinned,
                inlineSuffixWidth=nameExtras.inlineSuffixWidth,inlineHeight=nameExtras.inlineHeight,
                auraX=ox,auraY=oy,firstOffsetX=firstOffsetX,firstOffsetY=firstOffsetY})
            if type(resolved)=="table" and n(resolved.x) and n(resolved.y) then ax,ay=resolved.x-rw*.5,resolved.y-rh*.5 end
        elseif position=="above" then ax=healthX;ay=math.max(healthY+healthH*.5,nameCY+nameH*.5)+basePad+size*.5
        elseif position=="below" then ax=healthX;ay=math.min(healthY-healthH*.5,castCY-castHeightApplied*.5,nameCY-nameH*.5)-basePad-size*.5
        elseif position=="left" then ax=healthX-healthW*.5-basePad-size*.5;ay=healthY
        elseif position=="right" then ax=healthX+healthW*.5+base.reserve+basePad+size*.5;ay=healthY end
        if chained and not (layout and layout.ResolveAuraPosition) then
            local dir=direction(position,kind)
            ax,ay=firstX-rw*.5+ox-firstOffsetX,firstY-rh*.5+oy-firstOffsetY
            local d=(firstSize+size)/2+2
            if dir=="left" then ax=ax-d elseif dir=="right" then ax=ax+d
            elseif dir=="above" then ay=ay+d elseif dir=="below" then ay=ay-d end
        elseif not (layout and layout.ResolveAuraPosition) then ax,ay=ax+ox,ay+oy end
        auraSamples[#auraSamples+1]={kind=kind,size=size,x=ax,y=ay}
        if ordinary and not firstKind then
            firstKind,firstX,firstY,firstSize=kind,ax+rw*.5,ay+rh*.5,size
            firstOffsetX,firstOffsetY=ox,oy
        end
    end
    local firstAura=auraSamples[1]
    base.healthWidth,base.healthHeight=healthW,healthH
    base.healthContainerWidth,base.healthContainerHeight=healthW+holderWidth-hpWidth,healthH
    base.healthX,base.healthY=healthX,healthY
    base.holderX,base.holderY=healthX+holderX-hpX,healthY+holderY-hpY
    base.castWidth,base.castHeight=castWidthApplied,castHeightApplied
    base.castX,base.castY=castCX,castCY
    base.castCenterX,base.castCenterY=castCX,castCY
    base.offsetX,base.offsetY=solved.offsetX or 0,solved.offsetY or 0
    base.appliedWidth,base.appliedHeight,base.appliedCastScale=solved.width or 100,solved.height or 100,solved.castScale or 100
    base.nameX,base.nameY,base.nameHeight,base.nameWidth=nameAnchorX,nameCY,base.nHeight,nameW
    base.nameInside,base.nameAlign,base.nameGap=nameInside,nameAlign,nameGap
    base.nameMode=solved.nameMode or input.nameMode
    base.nameIntrinsic=solved.nameIntrinsic==true or nativeNameIntrinsic
    if type(nameVisual)=="table" then
        base.nameVisual={
            left=n(nameVisual.left) and nameVisual.left-rw*.5 or nil,
            right=n(nameVisual.right) and nameVisual.right-rw*.5 or nil,
            bottom=n(nameVisual.bottom) and nameVisual.bottom-rh*.5 or nil,
            top=n(nameVisual.top) and nameVisual.top-rh*.5 or nil,
        }
    end
    base.markerSize,base.markerX,base.markerY=markerSize,markerX,markerY
    base.rankSize,base.rankX,base.rankY=rankSize,healthX-healthW*.5-nativeRankSize*.5,healthY
    base.auras=auraSamples
    base.auraSize,base.auraKind,base.auraX,base.auraY=firstAura and firstAura.size or auraSize,
        firstAura and firstAura.kind,firstAura and firstAura.x,firstAura and firstAura.y
    local integrated=visible and (opts.level==nil or opts.level=="auto" or opts.level=="native")
        and (opts.style=="classic" or opts.style=="modern")
    -- Keep the real level label center; the matching custom art narrows the
    -- visual gap to two units, without shifting native label/click geometry.
    base.levelSegmentWidth=integrated and (base.levelWidth+math.max(0,base.levelGap-2)) or base.levelWidth
    if integrated then
        base.levelX,base.levelY=healthX+healthW*.5+2+base.levelSegmentWidth*.5,healthY
    else
        base.levelX,base.levelY=healthX+healthW*.5+base.levelGap+base.levelWidth*.5,healthY+.5
    end
    base.showLevel=opts.level=="inline" or (opts.level~="hide" and not nativeOnly)
    base.levelInline=opts.level=="inline"
    base.inlineAvailable=solved.inlineAvailable
    base.nativeOnly,base.healthVisible=nativeOnly,visible
    base.showMarker,base.showRank=showMarker,showRank
    base.showCast,base.showAura=not nativeOnly,#auraSamples>0
    base.previewStyle=opts.style or "native"
    base.showCastName=cbit("nameplateCastBarDisplay","NamePlateCastBarDisplay","SpellName")~=false
    base.showCastIcon=cbit("nameplateCastBarDisplay","NamePlateCastBarDisplay","SpellIcon")~=false
    base.castFontHeight,base.castIconSize=base.cFont,base.cIcon
    base.nativeClassName=role=="friendlyPlayer" and cbool("nameplateUseClassColorForFriendlyPlayerUnitNames",false)
    base.nativeClassHealth=cbool(role=="friendlyPlayer" and "nameplateShowFriendlyClassColor" or "nameplateShowClassColor",false)
    base.nativeReactionName=base.nativeStyle=="Legacy"
    base.issues=solved.issues or {}
    base.isExact=base.exact
    return base
end
