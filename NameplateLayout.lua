local _, Dock = ...
local L = {}
Dock.NameplateLayout = L

-- All calculations are in the local native UnitFrame coordinate system. Neither
-- the engine-managed world anchor nor the global plate size/stacking is changed.
local secret = issecretvalue or function() return false end
local function num(v) return not secret(v) and type(v)=="number" and v==v and v>-1e6 and v<1e6 end
local function val(v,d) return num(v) and v or d end
local function clamp(v,l,h) if l>h then return 0 end; return math.max(l,math.min(h,v)) end
local function option(v,d,l,h) return clamp(val(v,d),l,h) end
local function close(a,b) return num(a) and num(b) and math.abs(a-b)<.1 end
local function issue(out,key,requested,applied,reason)
    out.issues[key]={requested=requested,applied=applied,reason=reason}
end
local function check(out,key,want,got,reason)
    if type(want)=="number" and not close(want,got) or type(want)~="number" and want~=got then
        issue(out,key,want,got,reason)
    end
end
local function size(a,b) return math.max(1,b-a) end
local function mid(a,b) return (a+b)/2 end
local function healthSpan(width,root,reserve,percent,allowance)
    return math.min(width*percent/100,math.max(width,root+2*allowance-reserve))
end
local function adaptiveSide(measured,suffix,width)
    -- No inference from clipped name rectangles or restricted name data.
    -- The existing four-unit inset on each side is the available lane.
    return num(measured) and measured>0 and measured+suffix<=math.max(0,width-8) and "LEFT" or "CENTER"
end

-- The sample and live adapter supply actual visual bar rectangles, not a
-- hardcoded native template. Each input may vary by native size and style.
function L.Resolve(input,opts)
    opts=opts or {}
    local r={}
    for k,v in pairs(input) do r[k]=v end
    r.issues={}
    local rw,rh=input.rootWidth,input.rootHeight
    local bl,br,bb,bt=input.barLeft,input.barRight,input.barBottom,input.barTop
    local cl,cr,cb,ct=input.castLeft,input.castRight,input.castBottom,input.castTop
    local nl,nr,nb,nt=input.nameLeft,input.nameRight,input.nameBottom,input.nameTop
    local bw,bh,cw,ch,nw,nh=size(bl,br),size(bb,bt),size(cl,cr),size(cb,ct),size(nl,nr),size(nb,nt)
    local w=option(opts.width,100,75,125)
    local h=option(opts.height,100,75,125)
    local x=option(opts.offsetX,0,-32,32)
    local y=option(opts.offsetY,0,-32,32)
    local cs=option(opts.castScale,100,50,150)
    local nx=option(opts.nameX,0,-32,32)
    local ny=option(opts.nameY,0,-32,32)
    local mode=opts.namePosition or "native"
    local align=opts.nameAlign or "native"
    local chosenMode=mode=="native" and (input.nameMode or "above") or mode
    local chosenAlign=align=="native" and (input.nameAlign or "CENTER") or align=="adaptive" and "CENTER" or align
    local reserve=math.max(0,val(input.levelReserve,0))
    local wantInline=opts.level=="inline"
    -- Runtime measures only our own public level/skull glyph; preview can
    -- supply its own synthetic measured glyph width. No name-text width is
    -- needed to centre an intrinsic name + separate suffix as one cluster.
    local suffix=wantInline and option(opts.inlineSuffixWidth,0,0,256) or 0
    if wantInline and opts.inlineSuffixWidth==nil and num(input.inlineRenderedWidth) and input.inlineRenderedWidth>0 then
        suffix=option(input.inlineRenderedWidth+val(input.inlineGap,3),0,0,256)
    end
    local legacyInline=wantInline and math.max(24,math.min(48,nh*2+5)) or 0
    -- Intrinsic name text is never squeezed into the health bar or shortened
    -- to make room for a separate level. Name bounds here are an alignment
    -- reference, not the FontString's rendered width or a giant hit area.
    local inline=0
    r.inlineReserve=0
    r.nameIntrinsic=false
    if input.onlyName then
        -- Engine names-only mode has stock fixed hit geometry; leave its
        -- placement alone, but inline can still use the existing free margin.
        r.width,r.height,r.offsetX,r.offsetY,r.castScale,r.nameX,r.nameY=100,100,0,0,100,0,0
        r.nameMode,r.nameAlign=input.nameMode,align=="adaptive" and "CENTER" or input.nameAlign
        local visibleWidth=math.min(nw,math.max(0,val(input.nameRenderedWidth,nw)))
        local visibleRight=r.nameAlign=="LEFT" and nl+visibleWidth or r.nameAlign=="RIGHT" and nr or mid(nl,nr)+visibleWidth/2
        r.inlineAvailable=not wantInline or visibleRight+legacyInline<=rw
        check(r,"width",w,100,"Native names-only mode")
        check(r,"height",h,100,"Native names-only mode")
        check(r,"offsetX",x,0,"Native names-only mode")
        check(r,"offsetY",y,0,"Native names-only mode")
        check(r,"castScale",cs,100,"Native names-only mode")
        check(r,"nameX",nx,0,"Native names-only mode")
        check(r,"nameY",ny,0,"Native names-only mode")
        if mode~="native" then check(r,"namePosition",mode,r.nameMode,"Native names-only mode") end
        if align~="native" and align~="adaptive" then check(r,"nameAlign",align,r.nameAlign,"Native names-only mode") end
        return r
    end
    if input.hasHealth==false then
        check(r,"width",w,100,"Health bar hidden")
        check(r,"height",h,100,"Health bar hidden")
        w,h=100,100
        if chosenMode=="inside" and mode~="native" then chosenMode="above" end
    end
    -- Actual native hit anchors follow the true child regions. Allow the
    -- deliberately small user nudges/scale within the same native root family
    -- rather than pinning all adjustment to the already occupied stock box.
    local allowance=input.allowOverflow and 32 or 0
    local targetW=healthSpan(bw,rw,reserve,w,allowance)
    if align=="adaptive" then
        local measured=val(opts.nameRenderedWidth,val(input.nameUnboundedWidth,nil))
        chosenAlign=adaptiveSide(measured,suffix,targetW)
        r.adaptiveAlign=chosenAlign
    end
    local targetH=math.min(bh*h/100,math.max(bh,rh+2*allowance))
    -- Scale height against the real remaining name lane. Font/health text
    -- changes are independent from horizontal placement.
    local reservedHeight=(chosenMode=="inside" and 0 or nh+math.max(2,val(input.nameGap,3)))
    targetH=math.min(targetH,math.max(bh,rh+2*allowance-reservedHeight))
    local targetC=ch*cs/100
    local bx=mid(bl,br)
    bl,br=bx-targetW/2,bx+targetW/2
    bt=bb+targetH
    -- Cast is a separate meter; custom styles align its full visible span
    -- with health. Native can retain its stock width when no width was edited.
    if opts.style=="classic" or opts.style=="modern" or w~=100 then cl,cr=bl,br end
    ct=cb+targetC
    local nativeNameMode=input.nameMode or "above"
    local changedName=mode~="native" or align~="native" or nx~=0 or ny~=0 or wantInline
    r.nameIntrinsic=changedName
    -- Explicitly preserve a stock untouched layout. This is also important
    -- for simplified/hidden-name plates whose FontString box is tiny.
    if not changedName and w==100 and h==100 and x==0 and y==0 and cs==100 and
        opts.style~="classic" and opts.style~="modern" then
        r.width,r.height,r.offsetX,r.offsetY,r.castScale,r.nameX,r.nameY=100,100,0,0,100,0,0
        r.nameMode,r.nameAlign=input.nameMode,input.nameAlign;r.inlineAvailable=true
        return r
    end
    local gap=math.max(2,val(input.nameGap,3))
    if changedName and mode~="native" then
        nl,nr=bl+4,math.max(bl+4,br-4)
        -- The selected mode remains the selected mode even if native health
        -- values share the row: the user's explicit full-name request allows
        -- the real glyphs to extend past either edge of this reference lane.
        if chosenMode=="inside" then
            nb,nt=mid(bb,bt)-nh/2,mid(bb,bt)+nh/2
        elseif chosenMode=="nameplate" then
            -- Same top-edge straddle as horizontal situational unit frames.
            nb,nt=bt-nh/2,bt+nh/2
        elseif chosenMode=="below" then
            -- A small additional gutter makes fine +/- name nudges visible
            -- without shifting the whole assembly by an equal opposite
            -- amount. Larger negative nudges reopen the cast lane.
            local belowGap=math.max(gap,4)
            nt=bb-belowGap; nb=nt-nh
            local delta=math.min(0,nb-belowGap-4-ct)
            cb,ct=cb+delta,ct+delta
        else
            nb,nt=bt+gap,bt+gap+nh
        end
    else
        local deltaX=mid(bl,br)-mid(input.barLeft,input.barRight)
        nl,nr=nl+deltaX,nr+deltaX
        if nativeNameMode=="inside" then
            local dy=mid(bb,bt)-mid(input.barBottom,input.barTop)
            nb,nt=nb+dy,nt+dy
            nr=math.min(nr,br-4)
        else
            local dy=bt-input.barTop
            nb,nt=nb+dy,nt+dy
        end
        -- Keep at least a nonempty native lane when the bar is narrowed.
        if nr<=nl+1 then nr=nl+1 end
    end
    if align=="adaptive" or wantInline and (chosenAlign=="CENTER" or align~="native" or mode~="native") then
        -- A native level badge is a separate data cell. Even WoW position
        -- + Auto (when it resolves to centre) should centre the inline text
        -- over the actual painted health bar, not over the detached badge.
        -- Keep the stock vertical baseline, and use native side references
        -- for Auto left/right where the user didn't choose a new alignment.
        nl,nr=bl+4,math.max(bl+4,br-4)
    end
    local minX=math.min(bl,cl,nl)
    local maxX=math.max(br+reserve,cr,nr+inline)
    local minY=math.min(bb,nb)
    local maxY=math.max(bt,nt)
    -- Cast label may extend below the native root under stock layout; a
    -- custom below-name row must reserve that space instead of hiding text.
    local castLabelBottom=val(input.castLabelBottom,input.castBottom)+(cb-input.castBottom)
    if chosenMode=="below" then minY=math.min(minY,cb,castLabelBottom) end
    -- Preserve any stock overflow but not newly introduced overflow. Shift
    -- the group toward the available room when growing an asymmetric bar.
    local oldLeft=math.min(-allowance,input.barLeft,input.castLeft,input.nameLeft)
    local oldRight=math.max(rw+allowance,input.barRight+reserve,input.castRight,input.nameRight)
    local oldBottom=math.min(-allowance,input.barBottom,input.nameBottom)
    local oldTop=math.max(rh+allowance,input.barTop,input.nameTop)
    local lx,hx=oldLeft-minX,oldRight-maxX
    local ly,hy=oldBottom-minY,oldTop-maxY
    local ax=clamp(x,lx,hx)
    local ay=clamp(y,ly,hy)
    bl,br,cl,cr,nl,nr=bl+ax,br+ax,cl+ax,cr+ax,nl+ax,nr+ax
    bb,bt,cb,ct,nb,nt=bb+ay,bt+ay,cb+ay,ct+ay,nb+ay,nt+ay
    local anx=clamp(nx,-allowance-nl,rw+allowance-nr-inline)
    local any=clamp(ny,-allowance-nb,rh+allowance-nt)
    if chosenMode=="below" then
        -- Keep the requested fine offset meaningful. Limit only actual row
        -- collisions (allow the gap to compress to one unit).
        any=clamp(any,math.max(-allowance-nb,ct+1-nb),bb-1-nt)
    end
    nl,nr,nb,nt=nl+anx,nr+anx,nb+any,nt+any
    r.barLeft,r.barRight,r.barBottom,r.barTop=bl,br,bb,bt
    r.castLeft,r.castRight,r.castBottom,r.castTop=cl,cr,cb,ct
    -- Use unshifted lane for hit bounds. The label's own glyph extent is
    -- applied only to the intrinsic anchor, never to clickable plate width:
    -- for a centre anchor nameWidth/2 on each side, shifting by half the
    -- appended suffix puts the whole aggregate exactly on that centre.
    r.nameLaneLeft,r.nameLaneRight=nl,nr
    local shift=chosenAlign=="RIGHT" and suffix or chosenAlign=="CENTER" and suffix/2 or 0
    r.nameLeft,r.nameRight,r.nameBottom,r.nameTop=nl-shift,nr-shift,nb,nt
    r.inlineSuffixWidth=suffix
    r.width,r.height,r.offsetX,r.offsetY,r.castScale=targetW*100/bw,targetH*100/bh,ax,ay,targetC*100/ch
    r.nameMode,r.nameAlign,r.nameX,r.nameY=chosenMode,chosenAlign,anx,any
    r.inlineAvailable=true
    check(r,"width",opts.width or 100,r.width,"Limited by native plate width")
    check(r,"height",opts.height or 100,r.height,"Limited by native plate height")
    check(r,"offsetX",x,ax,"Limited by native plate width")
    check(r,"offsetY",y,ay,"Limited by native plate height")
    check(r,"castScale",cs,r.castScale,"Limited by native plate size")
    if mode~="native" then check(r,"namePosition",mode,chosenMode,"Health bar hidden") end
    if align~="native" and align~="adaptive" then check(r,"nameAlign",align,chosenAlign,"Native name alignment") end
    check(r,"nameX",nx,anx,"Limited by native plate width")
    check(r,"nameY",ny,any,"Limited by other plate rows")
    return r
end

-- Extent of the visible name and its optional separately rendered inline
-- level. The nominal lane remains a hit/anchor reference, never a clipping
-- rectangle for intrinsic names. Inputs are public measured glyph sizes.
function L.ResolveNameVisualBounds(layout,extras)
    extras=extras or {}
    if extras.nameShown==false then return nil end
    local l,r,b,t=layout.nameLeft,layout.nameRight,layout.nameBottom,layout.nameTop
    if not (num(l) and num(r) and num(b) and num(t)) then return nil end
    local align=layout.nameAlign or "CENTER"
    local anchor=align=="LEFT" and l or align=="RIGHT" and r or mid(l,r)
    local h=math.max(1,val(extras.nameHeight,t-b))
    local intrinsic=layout.nameIntrinsic or extras.nativeNameIntrinsic
    local width=val(extras.nameRenderedWidth,val(layout.nameUnboundedWidth,nil))
    if not intrinsic and (not num(width) or width<=0) then width=val(layout.nameRenderedWidth,nil) end
    if not num(width) or width<=0 then width=nil end
    if not intrinsic then width=math.min(r-l,width or r-l) end
    if extras.nameBottomPinned then t=b+h else local y=mid(b,t);b,t=y-h/2,y+h/2 end
    local nameBottom,nameTop=b,t
    local suffix=layout.inlineAvailable~=false and math.max(0,val(extras.inlineSuffixWidth,val(layout.inlineSuffixWidth,0))) or 0
    local extraH=suffix>0 and math.max(0,val(extras.inlineHeight,h)-h)/2 or 0
    b,t=b-extraH,t+extraH
    local a,z
    if width then
        a=align=="LEFT" and anchor or align=="RIGHT" and anchor-width or anchor-width/2
        z=a+width+suffix
    end
    return {left=a,right=z,bottom=b,top=t,l=a,r=z,b=b,t=t,anchorX=anchor,
        centerY=mid(nameBottom,nameTop),nameBottom=nameBottom,nameTop=nameTop,
        suffix=suffix,extraHeight=extraH,intrinsic=not not intrinsic,align=align}
end

-- One source of truth for ordinary aura placement and the editor's order
-- availability. Native remains split: Buffs left, Debuffs above.
function L.AuraDirection(position,kind)
    if position==nil or position=="native" then return kind=="buff" and "left" or "above" end
    if position=="above" or position=="below" or position=="left" or position=="right" then return position end
end
function L.GetAuraPositions(opts)
    opts=opts or {}
    local function resolved(pos,fallback)
        if L.AuraDirection(pos,"buff") and pos~=nil then return pos end
        return fallback
    end
    local shared=resolved(opts.auraPosition,"native")
    if opts.auraMode~="separate" then return {buff=shared,debuff=shared} end
    return {buff=resolved(opts.buffPosition,shared),debuff=resolved(opts.debuffPosition,shared)}
end
-- Offsets are in native plate coordinates, not scaled aura-holder units.
function L.GetAuraOffset(o,kind)
    local x,y=option(o.auraX,0,-64,64),option(o.auraY,0,-64,64)
    if o.auraMode=="separate" then
        if kind=="buff" then return option(o.buffX,x,-64,64),option(o.buffY,y,-64,64)
        elseif kind=="debuff" then return option(o.debuffX,x,-64,64),option(o.debuffY,y,-64,64) end
    end
    return x,y
end
-- Representative native grid-item centre for the settings preview. Native
-- buff and debuff lists have different stock anchors. Special CC/LoC stay
-- native regardless of the ordinary aura position choice.
function L.ResolveAuraPosition(layout,position,kind,iconSize,pad,extras)
    extras=extras or {}
    iconSize=val(iconSize,25);pad=math.max(0,val(pad,2))
    local bl,br,bb,bt=layout.barLeft,layout.barRight,layout.barBottom,layout.barTop
    local name=L.ResolveNameVisualBounds(layout,extras)
    local top=math.max(bt,name and name.top or extras.nameShown~=false and val(layout.nameTop,bt) or bt)
    local bottom=math.min(bb,name and name.bottom or extras.nameShown~=false and val(layout.nameBottom,bb) or bb,val(layout.castBottom,bb),
        val(layout.castLabelBottom,bb),val(extras.widgetBottom,bb))
    local left=val(extras.leftEdge,bl)
    local right=val(extras.rightEdge,br)
    local control=math.max(right,val(extras.controlRight,right))
    local ordinary=kind=="buff" or kind=="debuff"
    if not ordinary then
        return {x=right+val(extras.controlGap,5)+iconSize/2,y=mid(bb,bt),position="native"}
    end
    local ox,oy=option(extras.auraX,0,-64,64),option(extras.auraY,0,-64,64)
    -- When the second lane follows the first, subtract the primary's
    -- translation. Changing a primary offset must never drag the other lane.
    if extras.firstKind and extras.firstKind~=kind and num(extras.firstX) and num(extras.firstY) then
        local direction=L.AuraDirection(position,kind)
        local x,y=extras.firstX+ox-val(extras.firstOffsetX,ox),extras.firstY+oy-val(extras.firstOffsetY,oy)
        local dx=(val(extras.firstWidth,iconSize)+iconSize)/2+2
        local dy=(val(extras.firstHeight,iconSize)+iconSize)/2+2
        if direction=="left" then x=x-dx
        elseif direction=="right" then x=x+dx
        elseif direction=="above" then y=y+dy
        elseif direction=="below" then y=y-dy end
        return {x=x,y=y,position=position or "native"}
    end
    local function ordinaryPoint(x,y,position)
        return {x=x+ox,y=y+oy,position=position}
    end
    if position==nil or position=="native" then
        if kind=="buff" then
            return ordinaryPoint(math.min(left,name and name.left or left)-5-iconSize/2,mid(bb,bt),"native")
        end
        return ordinaryPoint(val(layout.holderLeft,bl)+iconSize/2,top+pad+iconSize/2,"native")
    end
    left=math.min(left,val(layout.castLeft,bl),name and name.left or left)
    control=math.max(control,val(layout.castRight,br),name and name.right or control)
    local gap=math.max(4,pad)
    local second=extras.firstKind and extras.firstKind~=kind
    local dx=second and val(extras.firstWidth,iconSize)+2 or 0
    local dy=second and val(extras.firstHeight,iconSize)+2 or 0
    if position=="above" then return ordinaryPoint(mid(bl,br),top+gap+dy+iconSize/2,position)
    elseif position=="below" then return ordinaryPoint(mid(bl,br),bottom-gap-dy-iconSize/2,position)
    elseif position=="left" then return ordinaryPoint(left-gap-dx-iconSize/2,mid(bb,bt),position)
    elseif position=="right" then return ordinaryPoint(control+gap+dx+iconSize/2,mid(bb,bt),position) end
end

-- Native adapter. All reads are checked before arithmetic; no world GetRect,
-- unit name contents, health value, restricted aura data or new secure button.
local function fld(o,k)
    if secret(o) or not o then return end
    local ok,v=pcall(function() return o[k] end)
    if ok and not secret(v) then return v end
end
local function call(o,k,...)
    local f=fld(o,k)
    if type(f)~="function" then return false end
    return pcall(f,o,...)
end
local function read(o,k,...)
    local ok,v=call(o,k,...)
    if ok and not secret(v) then return v end
end
local function number(o,k) local v=read(o,k); if num(v) then return v end end
local function valid(o)
    if not o or secret(o) then return false end
    local ok,v=call(o,"IsForbidden")
    return ok and not secret(v) and (v==false or v==nil)
end
local function combat()
    if not InCombatLockdown then return false end
    local ok,v=pcall(InCombatLockdown)
    return not ok or secret(v) or not not v
end
local function points(o)
    local c=number(o,"GetNumPoints")
    if not c or c<1 or c>8 then return end
    local p={}
    for i=1,c do
        local ok,a,b,d,x,y=call(o,"GetPoint",i)
        if not ok or secret(a) or secret(b) or secret(d) or not num(x) or not num(y) or type(a)~="string" or type(d)~="string" then return end
        if b==nil then b=read(o,"GetParent") end
        if not b then return end
        p[i]={a,b,d,x,y}
    end
    return p
end
local function hitpoints(o)
    local ok,p=call(o,"GetHitTestPoints")
    if not ok or secret(p) or type(p)~="table" then return end
    local out={}
    for i,v in ipairs(p) do
        if secret(v) or type(v)~="table" then return end
        local a,b,c,x,y=fld(v,"point"),fld(v,"relativeTo"),fld(v,"relativePoint"),fld(v,"offsetX"),fld(v,"offsetY")
        if type(a)~="string" or not b or type(c)~="string" or not num(x) or not num(y) then return end
        out[i]={a,b,c,x,y}
    end
    return out
end
local function equal(a,b)
    if type(a)=="number" then return close(a,b) end
    if type(a)=="string" then return a==b end
    if type(a)~="table" or type(b)~="table" or #a~=#b then return false end
    for _,p in ipairs(a) do
        local found=false
        for _,q in ipairs(b) do
            if p[1]==q[1] and p[2]==q[2] and p[3]==q[3] and close(p[4],q[4]) and close(p[5],q[5]) then found=true;break end
        end
        if not found then return false end
    end
    return true
end
local function get(o,k)
    if k=="Points" then return points(o) end
    if k=="Hit" then return hitpoints(o) end
    if k=="JustifyH" then return read(o,"GetJustifyH") end
    if k=="ExplicitWidth" then
        local w=read(o,"GetWidth",true)
        if num(w) then return w end
        return
    end
    return number(o,"Get"..k)
end
local function writable(o,k)
    if not valid(o) then return false end
    if k=="Hit" then return read(o,"CanChangeHitTestPoints")==true end
    if combat() then
        -- Only unprotected scales can safely be restored on a pool release.
        if k~="Scale" or read(o,"IsProtected")~=false then return false end
    end
    if type(fld(o,"CanChangeProtectedState"))=="function" and read(o,"CanChangeProtectedState")~=true then return false end
    return true
end
local function set(o,k,v)
    if not writable(o,k) then return false end
    if k=="Hit" then
        local p={}
        for i,a in ipairs(v) do p[i]={point=a[1],relativeTo=a[2],relativePoint=a[3],offsetX=a[4],offsetY=a[5]} end
        if not call(o,"SetHitTestPoints",p) then return false end
        return equal(hitpoints(o),v)
    elseif k=="Points" then
        if not call(o,"ClearAllPoints") then return false end
        for _,p in ipairs(v) do if not call(o,"SetPoint",unpack(p)) then return false end end
    elseif k=="ExplicitWidth" then
        local ok,res=call(o,"SetWidth",v)
        if not ok or secret(res) or res==false then return false end
        -- IgnoreRect readback, where offered, is the explicit requested
        -- width, unlike GetWidth() which reports the resolved text rectangle.
        return true
    elseif not call(o,"Set"..k,v) then return false end
    return equal(get(o,k),v)
end
local active=setmetatable({},{__mode="k"})
local pending={}
local function base(s,o,k)
    if not valid(o) then return end
    local now=get(o,k)
    local r=s.props[o] and s.props[o][k]
    if r and now and equal(now,r.last) then return r.base end
    -- The engine reports visible anchored dimensions, not the old explicit
    -- dimensions. Preserve the original values used by one-axis native
    -- point pairs instead of deriving yesterday's baseline from our new size.
    local pr=s.props[o] and s.props[o].Points
    if pr and pr.last and equal(points(o),pr.last) then
        if k=="Width" and pr.width then return pr.width end
        if k=="Height" and pr.height then return pr.height end
    end
    return now
end
local function write(s,o,k,want)
    if not valid(o) then return false end
    local now=get(o,k)
    if now==nil or want==nil then return false end
    local fields=s.props[o] or {};s.props[o]=fields
    local rec=fields[k]
    local b=rec and equal(now,rec.last) and rec.base or now
    if equal(now,want) then return true end
    if not writable(o,k) then return false end
    local width,height
    if k=="Points" then
        width,height=base(s,o,"Width"),base(s,o,"Height")
    end
    if set(o,k,want) then
        if equal(b,want) then fields[k]=nil else fields[k]={base=b,last=get(o,k),width=width,height=height} end
        return true
    end
    -- A failed mutation may have changed only the first point. Roll back
    -- immediately; if denied retain the exact observed partial receipt.
    local got=get(o,k)
    if got and not equal(now,got) then
        if not set(o,k,now) then fields[k]={base=b,last=get(o,k) or got} end
    else
        -- A zero-point partial failure has no representable shape; restore
        -- the snapshot before allowing further mutations of this region.
        if k=="Points" and not got then
            if not set(o,k,now) then fields[k]={base=b,last=false} end
        end
    end
    return false
end
local function release(s,o,k)
    local f=s.props[o];local rec=f and f[k]
    if not rec then return true end
    if not valid(o) then return false end
    local now=get(o,k)
    if rec.last==false then
        if now then f[k]=nil;return true end
        if set(o,k,rec.base) then f[k]=nil;return true end
        return false
    end
    if now==nil then return false end
    if not equal(now,rec.last) or set(o,k,rec.base) then f[k]=nil;return true end
    return false
end
local function restore(frame,s,currentPlate)
    if not valid(frame) then pending[frame]=s;return false end
    -- A pooled UnitFrame can be assigned to a *new* accessible base after
    -- the old root became forbidden. Restore its child receipts via that
    -- independently verified current parent; never write the old root.
    local parent=read(frame,"GetParent")
    currentPlate=currentPlate or parent
    local transferred=currentPlate~=s.plate and currentPlate==parent and valid(currentPlate)
        and fld(currentPlate,"UnitFrame")==frame
    if not transferred and (not valid(s.plate) or parent and parent~=s.plate or
        not parent and fld(s.plate,"UnitFrame")~=frame) then pending[frame]=s;return false end
    if transferred then
        local old=s.props[s.plate]
        if old then old.Hit=nil end
    end
    local done=true
    for o,f in pairs(s.props) do
        for k in pairs(f) do if k~="Hit" and not release(s,o,k) then done=false end end
    end
    -- Do not restore old hit bounds while displaced native visuals remain.
    if done then for o,f in pairs(s.props) do if f.Hit and not release(s,o,"Hit") then done=false end end end
    if done then active[frame]=nil;pending[frame]=nil else pending[frame]=s end
    return done
end
function L:Restore(plate,frame) local s=active[frame];return not s or restore(frame,s,plate) end
function L:HasPendingRestores() return next(pending)~=nil end
function L:RetryRestores()
    if combat() then return end
    for f,s in pairs(pending) do restore(f,s) end
end
function L:GetStatus(role)
    local result
    for _,s in pairs(active) do
        if s.role==role and s.issues and next(s.issues) then
            result=result or {}
            for k,v in pairs(s.issues) do result[k]=result[k] or v end
        end
    end
    return result
end
function L:HasLimitedPlate(role) return self:GetStatus(role)~=nil end
function L:IsInlineAvailable(frame) return active[frame] and active[frame].inlineAvailable==true end

-- Resolve public anchor graphs in local units. Supports two-corner, three
-- point BOTTOM/LEFT/RIGHT, and single-point + size layouts; the native
-- reference may be the cast holder, actual bar, name FontString, text, etc.
local function factor(p,axis)
    if axis==1 then return p:find("LEFT",1,true) and 0 or p:find("RIGHT",1,true) and 1 or .5 end
    return p:find("BOTTOM",1,true) and 0 or p:find("TOP",1,true) and 1 or .5
end
local function reader(s,frame,plate,rw,rh,native)
    local cache,working={},{}
    cache[frame]={l=0,r=rw,b=0,t=rh};cache[plate]=cache[frame]
    local rect
    local frameScale=number(frame,"GetEffectiveScale") or 1
    local function axis(o,ps,a)
        local constraints={}
        local hasEdge=false
        for _,p in ipairs(ps) do if factor(p[1],a)~=.5 then hasEdge=true;break end end
        local sc=(number(o,"GetEffectiveScale") or frameScale)/frameScale
        for _,p in ipairs(ps) do
            -- A stock caster can have BOTTOM + LEFT + RIGHT. In WoW the
            -- BOTTOM sets vertical placement, the side pair sets horizontal
            -- span; treating BOTTOM as a third X or LEFT as a second Y
            -- creates contradictory dimensions.
            local f=factor(p[1],a)
            local q=(not hasEdge or f~=.5) and rect(p[2])
            if q then
                local l,h=a==1 and q.l or q.b,a==1 and q.r or q.t
                constraints[#constraints+1]={f,l+factor(p[3],a)*(h-l)+p[a==1 and 4 or 5]*sc}
            end
        end
        if #constraints==0 then return end
        local first=constraints[1]
        local d
        for _,c in ipairs(constraints) do
            if c[1]~=first[1] then d=(c[2]-first[2])/(c[1]-first[1]);break end
        end
        if not d then
            local k=a==1 and "Width" or "Height"
            d=native and base(s,o,k) or number(o,"Get"..k)
            if not d then return end
            d=d*sc
        end
        if not num(d) or d<0 then return end
        local l=first[2]-first[1]*d
        return l,l+d
    end
    rect=function(o)
        if not valid(o) then return end
        if cache[o] then return cache[o] end
        if working[o] then return end
        working[o]=true
        local p=native and base(s,o,"Points") or points(o)
        local out
        if p then
            local l,r=axis(o,p,1);local b,t=axis(o,p,2)
            if l and r and b and t then out={l=l,r=r,b=b,t=t} end
        end
        working[o]=nil;cache[o]=out
        return out
    end
    return rect
end
local function box(p,frame,centerY,owner)
    local fs=number(frame,"GetEffectiveScale") or 1
    local sc=(number(owner,"GetEffectiveScale") or fs)/fs
    if centerY then
        return {{"LEFT",frame,"BOTTOMLEFT",p.l/sc,centerY/sc},{"RIGHT",frame,"BOTTOMLEFT",p.r/sc,centerY/sc}}
    end
    return {{"BOTTOMLEFT",frame,"BOTTOMLEFT",p.l/sc,p.b/sc},{"TOPRIGHT",frame,"BOTTOMLEFT",p.r/sc,p.t/sc}}
end
local function naturalPoint(p,frame,owner,align,nativeAbove)
    local fs=number(frame,"GetEffectiveScale") or 1
    local sc=(number(owner,"GetEffectiveScale") or fs)/fs
    local a=align=="LEFT" and "LEFT" or align=="RIGHT" and "RIGHT" or "CENTER"
    local x=a=="LEFT" and p.l or a=="RIGHT" and p.r or mid(p.l,p.r)
    local y=mid(p.b,p.t)
    if nativeAbove then
        -- Stock Above uses BOTTOM/BOTTOMLEFT to the health TOP. Preserve
        -- that vertical baseline exactly even when the selected font has
        -- a different rendered height from the public stock layout metric.
        a=a=="LEFT" and "BOTTOMLEFT" or a=="RIGHT" and "BOTTOMRIGHT" or "BOTTOM"
        y=p.b
    end
    return {{a,frame,"BOTTOMLEFT",x/sc,y/sc}}
end
local function bounds(r,l,b,ri,t) return {l=r[l],r=r[ri],b=r[b],t=r[t]} end
local function delta(a,b) return not(close(a.l,b.l) and close(a.r,b.r) and close(a.b,b.b) and close(a.t,b.t)) end
local function inherit(q,inner,desired)
    return {l=desired.l+(q.l-inner.l),r=desired.r+(q.r-inner.r),b=desired.b+(q.b-inner.b),t=desired.t+(q.t-inner.t)}
end
local function transform(o,s,percent)
    if not valid(o) then return percent==100 end
    if percent==100 then return release(s,o,"Scale") end
    if read(o,"IsProtected")~=false then return false end
    local b=base(s,o,"Scale")
    return b and write(s,o,"Scale",b*percent/100)
end
local ordinaryKeys={"DebuffListFrame","BuffListFrame"}
local function auraPadding()
    local fn=fld(C_CVar,"GetCVar") or GetCVar
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,"nameplateDebuffPadding")
    if not ok or secret(v) then return end
    local n=tonumber(v)
    if num(n) and n>=0 and n<=100 then return n end
end
local function auraNameExtras(frame,r,o)
    local name=fld(frame,"name")
    local ok,_,height=call(name,"GetFont")
    local measure=val(o.nameRenderedWidth,nil)
    if not measure then measure=number(name,"GetUnboundedStringWidth") end
    local centered=NamePlateConstants and fld(fld(NamePlateConstants,"NAME_ANCHOR_STYLES"),"CenteredAboveHealthBar") or 3
    local nativeIntrinsic=read(name,"GetNumPoints")==1 or fld(NamePlateSetupOptions,"unitNameAnchorStyle")==centered
    local pinned=(not o.namePosition or o.namePosition=="native") and r.nameMode=="above"
    local fs,ns=number(frame,"GetEffectiveScale"),number(name,"GetEffectiveScale")
    local ratio=fs and ns and fs>0 and ns>0 and ns/fs or 1
    if measure then measure=measure*ratio end
    local h=ok and num(height) and height*ratio or math.max(1,r.nameTop-r.nameBottom)
    local suffix=val(r.inlineSuffixWidth,0)
    -- An inline boss atlas is taller than numeric glyphs. It is not yet
    -- attached when the plate layout runs; its public configured height can
    -- be supplied by runtime, or conservatively cover the enlarged skull.
    local inlineHeight=suffix>0 and val(o.inlineHeight,math.max(16,math.floor(h*1.8+.5))) or h
    return {nameRenderedWidth=measure,nameHeight=h,nativeNameIntrinsic=nativeIntrinsic,
        nameBottomPinned=pinned,nameShown=read(name,"IsShown")~=false,
        inlineSuffixWidth=suffix,inlineHeight=inlineHeight}
end
-- Both adapters place the two real holders independently, or chain the
-- secondary to the primary when their effective side is the same. This
-- preserves native grid growth and avoids phantom gaps from a hidden group.
local function orderAuraGroups(o,buff,debuff)
    local positions=L.GetAuraPositions(o)
    local bdir=L.AuraDirection(positions.buff,"buff")
    local ddir=L.AuraDirection(positions.debuff,"debuff")
    local same=bdir==ddir
    local first,second=debuff,buff
    if same then
        local function drawn(group)
            local shown=read(group,"IsShown")
            if shown==false then return false end
            -- Separate same-side groups should not reserve a slot for a
            -- visibly empty native list. The native grid has no static child
            -- frames and RefreshList detaches inactive pooled icons; one
            -- public child count is sufficient, never traverse aura frames
            -- or inspect aura data. Preserve existing Together behaviour.
            if o.auraMode=="separate" and number(group,"GetNumChildren")==0 then return false end
            return shown~=false
        end
        local b,d=drawn(buff),drawn(debuff)
        if b and (not d or o.auraOrder=="buff") then first,second=buff,debuff end
    end
    return positions,same,first,second,bdir
end
-- The chained holder inherits its primary's translation from the anchor.
-- Subtract that translation before applying its own offset, at plate scale.
local function auraPointShift(o,owner,buff,relative,chained)
    local x,y=L.GetAuraOffset(o,owner==buff and "buff" or "debuff")
    if chained then
        local rx,ry=L.GetAuraOffset(o,relative==buff and "buff" or "debuff")
        return x-rx,y-ry
    end
    return x,y
end
local function chainAuraGroup(put,secondary,primary,direction)
    if direction=="above" then put(secondary,"BOTTOM",primary,"TOP",0,2,true)
    elseif direction=="below" then put(secondary,"TOP",primary,"BOTTOM",0,-2,true)
    elseif direction=="left" then put(secondary,"RIGHT",primary,"LEFT",-2,0,true)
    elseif direction=="right" then put(secondary,"LEFT",primary,"RIGHT",2,0,true) end
end
local function auraPlans(frame,r,o,castFloor)
    local pad=auraPadding() or 2
    local gap=math.max(4,pad)
    local af=fld(frame,"AurasFrame")
    local debuff,buff=fld(af,ordinaryKeys[1]),fld(af,ordinaryKeys[2])
    local hp=fld(fld(frame,"HealthBarsContainer"),"healthBar")
    local name=fld(frame,"name")
    local H=fld(frame,"HealthBarsContainer")
    if o.auraVisibility=="hide" then return {} end
    if not valid(hp) or not valid(H) or not valid(debuff) or not valid(buff) then return nil end
    -- Only stock presentation flags determine priority. Both holders are
    -- positioned in a non-overlapping chain even if one is temporarily empty.
    local positions,same,first,second,direction=orderAuraGroups(o,buff,debuff)
    local plans={}
    local frameScale=number(frame,"GetEffectiveScale") or 1
    local function scale(owner)
        local n=number(owner,"GetEffectiveScale")
        local sc=n and n/frameScale or option(o.auraScale,100,50,150)/100
        return sc>0 and sc or 1
    end
    local function point(owner,a,relative,edge,x,y)
        local sc=scale(owner)
        return {a,relative,edge,x/sc,y/sc}
    end
    local function put(owner,a,relative,edge,x,y,chained)
        local ox,oy=auraPointShift(o,owner,buff,relative,chained)
        plans[#plans+1]={owner=owner,points={point(owner,a,relative,edge,x+ox,y+oy)}}
    end
    local visual=L.ResolveNameVisualBounds(r,auraNameExtras(frame,r,o))
    local hasName=visual and valid(name)
    local bx,by=mid(r.barLeft,r.barRight),mid(r.barBottom,r.barTop)
    -- Public native edges make the comparison exact when readable. When
    -- restricted, err outward from the stock reference, not inward.
    local function edge(object,side)
        local a=number(object,side=="left" and "GetLeft" or "GetRight")
        local f=number(frame,"GetLeft")
        local sc,fs=number(object,"GetEffectiveScale"),number(frame,"GetEffectiveScale")
        if a and f and sc and fs and fs>0 then return a*sc/fs-f end
    end
    local function sideSize(o,fallback)
        if not valid(o) or read(o,"IsShown")==false then return 0 end
        return (number(o,"GetWidth") or fallback)*scale(o)
    end
    local left=fld(frame,"ClassificationFrame")
    local raid=fld(frame,"RaidTargetFrame")
    if not valid(left) then left=raid end
    if not valid(left) then left=hp end
    local right=fld(af,"CrowdControlListFrame")
    local loss=fld(af,"LossOfControlFrame")
    if not valid(right) or read(right,"IsShown")~=true then right=loss end
    if not valid(right) or read(right,"IsShown")~=true then
        local level=fld(frame,"PlayerLevelDiffFrame")
        right=(o.level~="inline" and o.level~="hide" and valid(level) and read(level,"IsShown")==true) and level or hp
    end
    local function side(owner,isLeft,native,force)
        local ox,oy=L.GetAuraOffset(o,owner==buff and "buff" or "debuff")
        local side=isLeft and "left" or "right"
        local reference=isLeft and left or right
        local a=isLeft and "RIGHT" or "LEFT"
        local to=isLeft and "LEFT" or "RIGHT"
        local sign=isLeft and -1 or 1
        local space=native and 5*scale(owner) or gap
        local baseEdge=edge(reference,side)
        local barEdge=isLeft and r.barLeft or r.barRight
        local outer=baseEdge or barEdge
        local bound=hasName and visual[side]
        local castEdge=isLeft and r.castLeft or r.castRight
        local extra=0
        if not native and num(castEdge) then extra=math.max(0,sign*(castEdge-outer)) end
        if num(bound) then
            extra=math.max(extra,sign*(bound-outer),0)
        elseif hasName and visual.intrinsic then
            -- Secret/unreadable intrinsic width: attach directly to the true
            -- name edge. Even a zero-width string must clear the native
            -- health/marker/control region, so include a conservative stock
            -- span when its public edge cannot be obtained.
            local conservative=baseEdge
            if not conservative then
                if isLeft then
                    conservative=barEdge-sideSize(left,28)-sideSize(raid,28)-8
                else
                    conservative=barEdge+math.max(0,val(r.levelReserve,0))+16+sideSize(right,80)
                end
            end
            if not native and num(castEdge) then
                conservative=isLeft and math.min(conservative,castEdge) or math.max(conservative,castEdge)
            end
            local suffix=isLeft and 0 or visual.suffix
            local outward=math.max(0,sign*(conservative-visual.anchorX))+suffix
            put(owner,a,name,to,sign*(space+outward),by-visual.centerY)
            return
        end
        if force or not native or extra>.1 or ox~=0 or oy~=0 then put(owner,a,reference,to,sign*(space+extra),0) end
    end
    local function nameEdge(owner,above,space)
        local edgeName=above and "TOP" or "BOTTOM"
        local anchor=visual.align=="LEFT" and edgeName.."LEFT" or visual.align=="RIGHT" and edgeName.."RIGHT" or edgeName
        local a=above and "BOTTOM" or "TOP"
        put(owner,a,name,anchor,bx-visual.anchorX,(above and 1 or -1)*(space+visual.extraHeight))
    end
    local function place(owner,kind,position,force)
        local dir=L.AuraDirection(position,kind)
        if position=="native" and kind=="buff" then side(owner,true,true,force)
        elseif position=="native" and kind=="debuff" then
            local ox,oy=L.GetAuraOffset(o,kind)
            if force or ox~=0 or oy~=0 or hasName and (r.nameIntrinsic or visual.top>r.barTop and visual.extraHeight>0) then
                local useName=hasName and visual.top>=r.barTop
                plans[#plans+1]={owner=owner,points={
                    point(owner,"LEFT",H,"LEFT",ox,oy),
                    point(owner,"BOTTOM",useName and name or hp,"TOP",ox,
                        pad*scale(owner)+(useName and visual.extraHeight or 0)+oy)}}
            end
        elseif dir=="above" then
            if hasName and visual.top>=r.barTop then nameEdge(owner,true,gap)
            else put(owner,"BOTTOM",hp,"TOP",0,gap) end
        elseif dir=="below" then
            local bottom=math.min(r.barBottom,val(castFloor,r.castBottom))
            local widgets=fld(frame,"WidgetContainer")
            if valid(widgets) and read(widgets,"IsShown")==true then put(owner,"TOP",widgets,"BOTTOM",0,-gap)
            elseif hasName and visual.bottom<=bottom then nameEdge(owner,false,gap)
            else put(owner,"TOP",frame,"BOTTOMLEFT",bx,bottom-gap) end
        elseif dir=="left" then side(owner,true,false)
        elseif dir=="right" then side(owner,false,false) end
    end
    if same then
        local kind=first==buff and "buff" or "debuff"
        place(first,kind,positions[kind],true)
        chainAuraGroup(put,second,first,direction)
    else
        place(buff,"buff",positions.buff)
        place(debuff,"debuff",positions.debuff)
    end
    return plans
end
-- Called AFTER the actual inline label, native badge suppression and art.
-- Unlike the preflight sample, actual name width/position may differ from
-- a public scratch string (native target scale, markup, selected font).
-- Never compute on restricted coordinates; use real region edges.
local function actualAuraPlans(frame,r,o,castFloor,label)
    local af=fld(frame,"AurasFrame")
    local debuff,buff=fld(af,"DebuffListFrame"),fld(af,"BuffListFrame")
    local H=fld(frame,"HealthBarsContainer")
    local hp=fld(H,"healthBar")
    local C=fld(frame,"CastBarsContainer")
    local cast=fld(C,"castBar")
    local name=fld(frame,"name")
    if o.auraVisibility=="hide" then return {},false end
    if not valid(hp) or not valid(H) or not valid(debuff) or not valid(buff) then return end
    if not valid(name) or read(name,"IsShown")==false then name=nil end
    if not valid(label) or read(label,"IsShown")==false then label=nil end
    local pad=auraPadding() or 2
    local gap=math.max(4,pad)
    local plans,conservative,uncertain={},false,{}
    local fs=number(frame,"GetEffectiveScale")
    local function ratio(obj)
        local sc=number(obj,"GetEffectiveScale")
        return fs and fs>0 and sc and sc>0 and sc/fs or nil
    end
    local function scale(obj) return ratio(obj) or option(o.auraScale,100,50,150)/100 end
    local function edge(obj,side)
        local sc=ratio(obj)
        local n=number(obj,"Get"..side)
        if sc and n then return n*sc end
    end
    local function center(obj,axis)
        local a,b=edge(obj,axis=="X" and "Left" or "Bottom"),edge(obj,axis=="X" and "Right" or "Top")
        return a and b and mid(a,b)
    end
    local function point(obj,which,relative,to,x,y)
        local sc=scale(obj)
        return {which,relative,to,x/sc,y/sc}
    end
    local function put(obj,which,relative,to,x,y,chained)
        local ox,oy=auraPointShift(o,obj,buff,relative,chained)
        plans[#plans+1]={owner=obj,points={point(obj,which,relative,to,x+ox,y+oy)}}
    end
    local function visible(obj)
        if not valid(obj) or read(obj,"IsShown")~=true or read(obj,"IsCollapsed")==true then return false end
        local a=number(obj,"GetEffectiveAlpha") or number(obj,"GetAlpha")
        return not a or a>0
    end
    -- Stock ClassificationFrame and RaidTargetFrame are collapsible
    -- placeholders: an existing region is NOT proof of drawn artwork.
    -- The native rank texture may be enlarged beyond its holder by Classic/
    -- Modern, so use the genuine visible glyph when it exists.
    local function visibleGlyph(holder,key)
        if not visible(holder) then return nil end
        local icon=fld(holder,key)
        if valid(icon) then return visible(icon) and icon or nil end
        return holder
    end
    local positions,same,first,second,direction=orderAuraGroups(o,buff,debuff)
    local classify=fld(frame,"ClassificationFrame")
    local raid=fld(frame,"RaidTargetFrame")
    local level=fld(frame,"PlayerLevelDiffFrame")
    local cc,loc=fld(af,"CrowdControlListFrame"),fld(af,"LossOfControlFrame")
    local rankGlyph=visibleGlyph(classify,"classificationIndicator")
    local raidGlyph=visibleGlyph(raid,"RaidTargetIcon")
    local rankLeft=rankGlyph or raidGlyph or hp
    local shownLevel=not label and o.level~="hide" and visible(level)
    local stockRight=visible(cc) and cc or visible(loc) and loc or shownLevel and level or hp
    local rightText=label or name
    local bx,by=mid(r.barLeft,r.barRight),mid(r.barBottom,r.barTop)
    local extras=auraNameExtras(frame,r,o)
    extras.inlineSuffixWidth=label and val(o.inlineSuffixWidth,val(r.inlineSuffixWidth,0)) or 0
    if label then
        extras.inlineHeight=val(o.inlineRenderedHeight,extras.inlineHeight)
    end
    local visual=name and L.ResolveNameVisualBounds(r,extras)
    local nameY=visual and visual.centerY or by
    -- Stock regions are included independently: the native classification,
    -- raid marker, level/crowd-control and cast must not be swallowed.
    local function candidates(default,other,...)
        local list,seen={},{}
        local function add(obj)
            if valid(obj) and not seen[obj] then seen[obj]=true;list[#list+1]=obj end
        end
        add(default);add(other)
        for i=1,select("#",...) do add(select(i,...)) end
        return list
    end
    local function farther(list,side,sign)
        local best,bound
        local complete=true
        for _,obj in ipairs(list) do
            local e=edge(obj,side)
            if not e then complete=false
            elseif not bound or sign*(e-bound)>0 then best,bound=obj,e end
        end
        return best,bound,complete
    end
    local function localWidth(obj)
        if not valid(obj) then return nil end
        local w,sc=number(obj,"GetWidth"),ratio(obj)
        if w and w>0 and sc then return w*sc end
    end
    local function localHeight(obj)
        local h,sc=number(obj,"GetHeight"),ratio(obj)
        if h and h>0 and sc then return h*sc end
    end
    local function side(owner,isLeft,native,force)
        local ox,oy=L.GetAuraOffset(o,owner==buff and "buff" or "debuff")
        local which=isLeft and "RIGHT" or "LEFT"
        local rel=isLeft and "LEFT" or "RIGHT"
        local sideName=isLeft and "Left" or "Right"
        local sign=isLeft and -1 or 1
        local stock=isLeft and rankLeft or stockRight
        local text=isLeft and name or rightText
        local space=native and 5*scale(owner) or gap
        local list=isLeft and candidates(stock,hp,rankGlyph,raidGlyph,not native and visible(cast) and cast,name) or
            candidates(stock,hp,visible(cc) and cc,visible(loc) and loc,
                shownLevel and level,visible(cast) and cast,name,label)
        local best,_,complete=farther(list,sideName,sign)
        local ref=complete and best or stock
        local extra=0
        if not complete and text and visual then
            -- With unreadable world rects, an actual intrinsic glyph width
            -- plus public scale is better evidence than a scratch string.
            -- A structural LEFT/RIGHT anchor fixes the matching side even
            -- if text width is unavailable; no phantom zero-width margin.
            local nw=localWidth(name)
            local suffix=label and (localWidth(label) and localWidth(label)+3 or extras.inlineSuffixWidth) or 0
            local actualBound
            if nw and visual.intrinsic then
                local a=visual.align=="LEFT" and visual.anchorX or visual.align=="RIGHT" and visual.anchorX-nw or visual.anchorX-nw/2
                actualBound=isLeft and a or a+nw+suffix
            elseif visual.intrinsic and (isLeft and visual.align=="LEFT" or not isLeft and visual.align=="RIGHT" and not label) then
                actualBound=visual.anchorX
            elseif not visual.intrinsic then
                actualBound=isLeft and r.nameLeft or r.nameRight+suffix
            end
            local barEdge=isLeft and r.barLeft or r.barRight
            if actualBound and sign*(actualBound-barEdge)<=-4 then
                ref=stock
            else
                -- The real name/inline label always supplies the actual
                -- outer edge in uncertain cases. Estimate only missing
                -- clearance towards the genuine occupied health footprint;
                -- never turn a scratch estimate into a stock-relative
                -- assumption about where the rendered glyph ends.
                ref=text
                local stockEdge=barEdge
                if isLeft then
                    if rankGlyph then stockEdge=stockEdge-(localWidth(rankGlyph) or (o.style=="classic" or o.style=="modern") and 27 or 20) end
                    if raidGlyph and raidGlyph~=rankGlyph then stockEdge=stockEdge-(localWidth(raidGlyph) or 22*option(o.markerScale,100,50,150)/100) end
                    if not native and visible(cast) then stockEdge=math.min(stockEdge,r.castLeft) end
                else
                    -- Native control anchors still follow the native level
                    -- holder's RIGHT even when its artwork is hidden by
                    -- inline-level alpha. Preserve that actual occupied
                    -- control offset, not a phantom level when no control
                    -- holder is visible.
                    if shownLevel or stockRight==cc or stockRight==loc then
                        stockEdge=stockEdge+math.max(0,val(r.levelReserve,0))
                    end
                    if stockRight==cc or stockRight==loc then
                        -- Retain genuine native control clearance. An enabled
                        -- control holder can acquire protected icons mid-combat.
                        -- UpdateControlAnchors uses spacing 5 +
                        -- rightManagedAuraOffset (the same reserved level
                        -- width), beyond the native level's own RIGHT.
                        stockEdge=stockEdge+5+math.max(0,val(r.levelReserve,0))+
                            math.max(localWidth(cc) or (visible(cc) and 80 or 0),
                                localWidth(loc) or (visible(loc) and 80 or 0))
                    end
                    if visible(cast) then stockEdge=math.max(stockEdge,r.castRight) end
                end
                local estimate=actualBound
                if not estimate and visual.intrinsic then
                    -- Public scratch width is approximate, especially when
                    -- the native effective scale is secret. Use a SMALL
                    -- conservative glyph-width margin, not the earlier full
                    -- zero-width worst case for a readable medium name.
                    local measured=val(extras.nameRenderedWidth,nil)
                    if num(measured) and measured>0 then
                        local width=math.max(0,measured-math.max(4,math.min(10,measured*.08)))
                        local a=visual.align=="LEFT" and visual.anchorX or visual.align=="RIGHT" and visual.anchorX-width or visual.anchorX-width/2
                        estimate=isLeft and a or a+width+suffix
                    end
                end
                -- With no usable width at all, keep safe bar-only fallback.
                -- Never reserve invisible rank/raid footprints or the former
                -- arbitrary +8 marker pad.
                extra=math.max(0,sign*(stockEdge-(estimate or visual.anchorX)))
                if not actualBound then conservative=true;uncertain[owner==buff and "buff" or "debuff"]=true end
            end
        end
        local ry=center(ref,"Y")
        local hy=center(hp,"Y")
        local dy=hy and ry and hy-ry or ((ref==name or ref==label) and by-nameY or 0)
        -- Native XML starts on the classification holder. If it is
        -- hidden/alpha-zero or only its visible texture is farther out,
        -- replace that old anchor rather than leaving a phantom gap.
        if force or not native or ref~=classify or ref~=stock or extra>.1 or ox~=0 or oy~=0 then
            put(owner,which,ref,rel,sign*(space+extra),dy)
        end
    end
    -- Above/below follows an actual outermost region vertically (including
    -- the real boss skull). Horizontal alignment uses health centre or its
    -- native left edge; when the name's rect is secret the stable name
    -- anchor and actual vertical edge remain available to the engine.
    local function vertical(owner,above,native,force)
        local ox,oy=L.GetAuraOffset(o,owner==buff and "buff" or "debuff")
        local sv=above and "Top" or "Bottom"
        local sign=above and 1 or -1
        local target=fld(cast,"CastTargetNameText")
        local widget=fld(frame,"WidgetContainer")
        -- Empty stock containers/strings can be IsShown() without any
        -- actual anchored content. Never let those replace a genuine cast
        -- or name boundary merely because their size/rect is unavailable.
        local function anchored(obj)
            if not visible(obj) then return false end
            local n=number(obj,"GetNumPoints")
            if n~=nil then return n>0 end
            return edge(obj,"Bottom")~=nil and edge(obj,"Top")~=nil
        end
        local actualCast=valid(cast) and cast or valid(C) and C or hp
        local stock=above and hp or actualCast
        local list=above and candidates(hp,name,label) or
            candidates(hp,actualCast,anchored(target) and target,anchored(widget) and widget,name,label)
        local best,_,complete=farther(list,sv,sign)
        local ref=best or stock
        local extra=0
        if not complete then
            if above then
                if name and visual then
                    -- Always follow the actual native name top when its
                    -- apparent row is highest. Extra glyph height protects
                    -- a separately anchored inline skull.
                    if r.nameMode=="above" or r.nameMode=="nameplate" or visual.top>=r.barTop then
                        ref=name
                        extra=math.max(0,r.barTop-visual.top)
                        if label then extra=math.max(extra,math.max(0,(val(o.inlineRenderedHeight,localHeight(label) or extras.nameHeight)-extras.nameHeight)/2)) end
                    end
                end
            else
                local floor=math.min(r.barBottom,r.castBottom,val(castFloor,r.castBottom),
                    visual and visual.bottom or r.barBottom)
                local refFloor
                if not best then
                    -- Opaque name/cast rect: anchor the genuine lower row
                    -- directly, rather than a nominal root or unanchored
                    -- optional cast-target placeholder.
                    if name and visual and visual.bottom<r.castBottom then
                        ref=name
                    else ref=actualCast end
                end
                if ref==name or ref==label then
                    refFloor=visual and visual.bottom or r.barBottom
                    if ref==name and label and visual then
                        extra=math.max(0,(val(o.inlineRenderedHeight,localHeight(label) or extras.nameHeight)-extras.nameHeight)/2)
                    end
                elseif ref==hp then refFloor=r.barBottom
                elseif ref==actualCast then refFloor=r.castBottom
                else refFloor=floor end
                -- Public candidates already supplied the real lowest
                -- coordinate, but still cover an opaque optional glyph or
                -- cast floor conservatively. A small scale/rounding margin
                -- protects actual native baseline drift.
                extra=math.max(extra,math.max(0,refFloor-floor))+math.max(4,extras.nameHeight*.25)
                conservative=true;uncertain[owner==buff and "buff" or "debuff"]=true
            end
        end
        local rel=above and "TOP" or "BOTTOM"
        local which=above and (native and "BOTTOMLEFT" or "BOTTOM") or "TOP"
        local desired=native and edge(H,"Left") or center(hp,"X")
        local rx=center(ref,"X")
        local dx
        if desired and rx then dx=desired-rx
        elseif ref==name and visual then
            if visual.align=="LEFT" then rel=rel.."LEFT" elseif visual.align=="RIGHT" then rel=rel.."RIGHT" end
            dx=(native and (r.holderLeft or r.barLeft) or bx)-visual.anchorX
        elseif ref==label then
            -- The label is attached to the name's real RIGHT. If its
            -- horizontal coordinate is opaque, place above/below that
            -- region rather than estimating a forbidden name width.
            dx=0
        else
            if native then rel=rel.."LEFT" end
            dx=0
        end
        local space=native and pad*scale(owner) or gap
        if not force and native and ox==0 and oy==0 and not r.nameIntrinsic and not label and
            (ref==hp and r.nameMode=="inside" or ref==name and r.nameMode=="above") then return end
        put(owner,which,ref,rel,dx,sign*(space+extra))
    end
    local function place(owner,kind,position,force)
        local dir=L.AuraDirection(position,kind)
        if dir=="left" then side(owner,true,position=="native",force)
        elseif dir=="right" then side(owner,false,false,force)
        elseif dir=="above" then vertical(owner,true,position=="native",force)
        elseif dir=="below" then vertical(owner,false,false,force) end
    end
    if same then
        local kind=first==buff and "buff" or "debuff"
        -- Force the native primary anchor in a mixed chain so switching
        -- order never leaves its previous secondary dependency in place.
        place(first,kind,positions[kind],true)
        chainAuraGroup(put,second,first,direction)
    else
        place(buff,"buff",positions.buff)
        place(debuff,"debuff",positions.debuff)
    end
    if same and conservative then uncertain.buff,uncertain.debuff=true,true end
    return plans,conservative,uncertain
end
local relevant={"width","height","offsetX","offsetY","castScale","namePosition","nameAlign","nameX","nameY","auraPosition"}
local function requested(opts,k)
    return opts[k] or (k=="namePosition" or k=="nameAlign" or k=="auraPosition") and "native" or (k=="width" or k=="height" or k=="castScale") and 100 or 0
end
local function blocked(s,opts,reason,keys)
    for _,k in ipairs(keys or relevant) do
        local v=requested(opts,k)
        local d=requested({},k)
        if v~=d then issue(s,k,v,d,reason) end
    end
end

function L:Apply(plate,frame,role,opts,healthVisible)
    if not valid(plate) or not valid(frame) then return end
    local s=active[frame]
    if s and (pending[frame] or s.plate~=plate or s.role~=role) then
        if not restore(frame,s,plate) then return end
        s=nil
    end
    if not s then s={plate=plate,role=role,props={},issues={}};active[frame]=s end
    if combat() then
        -- Native combat changes still reset geometry themselves. Never move
        -- a name/health row and strand the click area on a combat-only tick.
        -- Keep the prior inline capability only for an already applied row.
        s.issues={}
        blocked(s,opts,"Layout edits apply after combat")
        return
    end
    s.issues={};s.inlineAvailable=false
    local only=read(frame,"IsShowOnlyName")
    local widget=fld(frame,"widgetsOnlyMode")
    if only==nil or widget==true then blocked(s,opts,"Native layout unavailable");return end
    local hw=fld(frame,"HealthBarsContainer")
    local cw=fld(frame,"CastBarsContainer")
    local hp=fld(hw,"healthBar")
    local cast=fld(cw,"castBar")
    local name=fld(frame,"name")
    local rw,rh=number(frame,"GetWidth"),number(frame,"GetHeight")
    if not rw or not rh or rw<=4 or rh<=4 then blocked(s,opts,"Native dimensions unavailable");return end
    if only==true then
        -- Native names-only may not expose a health/statusbar at all. Inline
        -- level is a readout, not a relocation: preserve the stock cleared
        -- hit points and accept a readable short name if the label fits.
        if not restore(frame,s,plate) then return end
        s={plate=plate,role=role,props={},issues={}};active[frame]=s
        blocked(s,opts,"Native names-only mode")
        if opts.nameAlign=="adaptive" then
            if write(s,name,"JustifyH","CENTER") then s.issues.nameAlign=nil end
        end
        local nativeName=reader(s,frame,plate,rw,rh,true)(name)
        if nativeName and opts.level=="inline" then
            local width=number(name,"GetStringWidth")
            local align=read(name,"GetJustifyH")
            local nh=math.max(8,nativeName.t-nativeName.b)
            if width and width>0 then
                width=math.min(width,nativeName.r-nativeName.l)
                local right=align=="LEFT" and nativeName.l+width or align=="RIGHT" and nativeName.r or mid(nativeName.l,nativeName.r)+width/2
                s.inlineAvailable=right+math.max(24,math.min(48,nh*2+5))<=rw
            end
            if not s.inlineAvailable then issue(s,"level","inline","auto","Inline label does not fit the native name") end
        end
        return
    end
    local geometry=reader(s,frame,plate,rw,rh,true)
    local H,C,hp0,c0,n0=geometry(hw),geometry(cw),geometry(hp),geometry(cast),geometry(name)
    -- Independent bar/offset changes can use known stock placement even when
    -- the name or its cast geometry is briefly unreadable. Report only the
    -- affected features instead of silently discarding all of them.
    if not H or not hp0 then blocked(s,opts,"Native health anchors unavailable",{"width","height","offsetX","offsetY"});return end
    local actualName=n0~=nil
    local actualCast=c0~=nil and C~=nil
    c0=c0 or C or {l=hp0.l,r=hp0.r,b=0,t=math.max(1,hp0.b-2)}
    local nh=number(name,"GetHeight") or 12
    n0=n0 or {l=hp0.l+4,r=hp0.r-4,b=hp0.t+2,t=hp0.t+2+nh}
    local inside=n0.b<hp0.t and n0.t>hp0.b
    local hidden=healthVisible==false or only==true
    local nativeNameMode=inside and "inside" or n0.t<=hp0.b and "below" or "above"
    local reserve=0
    local level=fld(frame,"PlayerLevelDiffFrame")
    local lev=geometry(level)
    if lev and lev.l>=hp0.r-.1 then reserve=math.max(0,lev.r-hp0.r) end
    local castText=geometry(fld(cast,"Text"))
    local valueReserve=0
    if inside or opts.namePosition=="inside" then
        for _,key in ipairs({"Text","LeftText","RightText"}) do
            local tx=fld(hp,key)
            if read(tx,"IsShown")==true then
                local rectangle=geometry(tx)
                local w=number(tx,"GetStringWidth") or number(tx,"GetWidth")
                if rectangle then valueReserve=math.max(valueReserve,hp0.r-rectangle.l+2)
                elseif w then valueReserve=valueReserve+w+2 end
            end
        end
    end
    local input={rootWidth=rw,rootHeight=rh,barLeft=hp0.l,barRight=hp0.r,barBottom=hp0.b,barTop=hp0.t,
        castLeft=c0.l,castRight=c0.r,castBottom=c0.b,castTop=c0.t,nameLeft=n0.l,nameRight=n0.r,nameBottom=n0.b,nameTop=n0.t,
        nameMode=nativeNameMode,nameAlign=base(s,name,"JustifyH") or "CENTER",
        nameGap=math.max(2,n0.b-hp0.t),levelReserve=reserve,hasHealth=not hidden,onlyName=only==true,
        castLabelBottom=castText and math.min(castText.b,c0.b) or c0.b,healthTextReserve=valueReserve,
        nameRenderedWidth=number(name,"GetStringWidth"),
        nameUnboundedWidth=opts.nameAlign=="adaptive" and number(name,"GetUnboundedStringWidth") or nil}
    local r=L.Resolve(input,opts)
    s.issues=r.issues
    if only==true then s.inlineAvailable=r.inlineAvailable;return r end
    local dh=bounds(r,"barLeft","barBottom","barRight","barTop")
    local dc=bounds(r,"castLeft","castBottom","castRight","castTop")
    local dn=bounds(r,"nameLeft","nameBottom","nameRight","nameTop")
    local hitL,hitR=r.nameLaneLeft or dn.l,r.nameLaneRight or dn.r
    local moveName=actualName and (r.nameIntrinsic or delta(dn,n0) or r.nameAlign~=input.nameAlign)
    local customPosition=(opts.namePosition and opts.namePosition~="native" and r.nameMode~=nativeNameMode)
    local customHit=moveName and (customPosition or r.nameX~=0 or r.nameY~=0 or
        (r.nameIntrinsic and nativeNameMode~="inside") or hitL<dh.l-10 or hitR>dh.r+10)
    -- When the native hit rectangle cannot naturally follow the real name
    -- (e.g. Below with stock Above), update only its C++ geometry using the
    -- documented capability. No replacement button and no root relocation.
    local oldHit=base(s,plate,"Hit")
    if customHit then
        local l=math.min(dh.l,hitL)-2
        local rr=math.max(dh.r,hitR)+2
        local b=math.min(dh.b,dn.b)-2
        local t=math.max(dh.t,dn.t)+2
        local fs=number(frame,"GetEffectiveScale") or 1
        local ratio=fs/(number(plate,"GetEffectiveScale") or fs)
        local hit={{"TOPLEFT",frame,"BOTTOMLEFT",math.max(0,l)*ratio,math.min(rh,t)*ratio},
                   {"BOTTOMRIGHT",frame,"BOTTOMLEFT",math.min(rw,rr)*ratio,math.max(0,b)*ratio}}
        if not oldHit or #oldHit==0 or not write(s,plate,"Hit",hit) then
            -- Retry in a stock-name layout; sizing remains useful even when
            -- special name placement is not writable on this plate.
            local plain={}
            for k,v in pairs(opts) do plain[k]=v end
            plain.namePosition,plain.nameAlign,plain.nameX,plain.nameY,plain.level="native","native",0,0,"auto"
            local fallback=L.Resolve(input,plain)
            r=fallback;s.issues=fallback.issues
            blocked(s,opts,"Native name hit bounds unavailable",{"namePosition","nameAlign","nameX","nameY"})
            if opts.level=="inline" then issue(s,"level","inline","auto","Native name hit bounds unavailable") end
            dh=bounds(r,"barLeft","barBottom","barRight","barTop")
            dc=bounds(r,"castLeft","castBottom","castRight","castTop")
            dn=bounds(r,"nameLeft","nameBottom","nameRight","nameTop")
            moveName=actualName and delta(dn,n0);customHit=false
        end
    end
    -- Write holder geometry first. Descendant HP keeps its native insets and
    -- actual StatusBar, avoiding stale absolute textures or reparenting.
    local healthOK
    if not delta(dh,hp0) then healthOK=release(s,hw,"Points")
    else healthOK=write(s,hw,"Points",box(inherit(H,hp0,dh),frame,nil,hw)) end
    if not healthOK then
        blocked(s,opts,"Health geometry could not be applied",{"width","height","offsetX","offsetY"})
        dh=hp0
    end
    local castOK=true
    if actualCast then
        if delta(dc,c0) then
            castOK=write(s,cw,"Points",box(inherit(C,c0,dc),frame,nil,cw))
            if castOK then castOK=write(s,cast,"Points",box(dc,frame,nil,cast)) end
            if not castOK then release(s,cast,"Points");release(s,cw,"Points") end
        else castOK=release(s,cast,"Points") and release(s,cw,"Points") end
    else castOK=false end
    if not castOK then blocked(s,opts,"Native cast anchors unavailable",{"castScale"}) end
    local nameOK=true
    if moveName and healthOK and (r.nameMode~="below" or castOK) then
        if r.nameIntrinsic then
            nameOK=write(s,name,"ExplicitWidth",0) and write(s,name,"Points",naturalPoint(dn,frame,name,r.nameAlign,
                (not opts.namePosition or opts.namePosition=="native") and input.nameMode=="above"))
        else
            nameOK=release(s,name,"ExplicitWidth") and write(s,name,"Points",box(dn,frame,mid(dn.b,dn.t),name))
        end
        if nameOK then nameOK=write(s,name,"JustifyH",r.nameAlign) end
        if not nameOK then release(s,name,"Points");release(s,name,"ExplicitWidth");release(s,name,"JustifyH") end
    else
        nameOK=actualName and not moveName and release(s,name,"Points") and release(s,name,"ExplicitWidth") and release(s,name,"JustifyH")
    end
    if not nameOK then blocked(s,opts,"Native name anchors unavailable",{"namePosition","nameAlign","nameX","nameY"}) end
    if customHit and not(nameOK and healthOK and castOK) then
        -- Geometry and the special hit rectangle form one contract. Roll
        -- back the linked visual edit, then report the affected requested
        -- controls. A later native update can reattempt.
        release(s,name,"Points");release(s,name,"ExplicitWidth");release(s,name,"JustifyH")
        release(s,cast,"Points");release(s,cw,"Points");release(s,hw,"Points")
        release(s,plate,"Hit")
        blocked(s,opts,"Native name and hit layout could not be applied")
        nameOK=false
    elseif not customHit then
        release(s,plate,"Hit")
    end
    s.inlineAvailable=nameOK and r.inlineAvailable and (opts.level~="inline" or not s.issues.level)
    s.inlineNatural=nameOK and r.nameIntrinsic and opts.level=="inline" and s.inlineAvailable
    s.inlineAlign=r.nameAlign
    local auras=fld(frame,"AurasFrame")
    local m=opts.markerScale or 100
    if not transform(fld(frame,"RaidTargetFrame"),s,m) then issue(s,"markerScale",m,100,"Native marker scaling unavailable") end
    local a=opts.auraScale or 100
    if not transform(auras,s,a) then issue(s,"auraScale",a,100,"Native aura scaling unavailable") end
    local ap=opts.auraPosition or "native"
    local b,debuffs=fld(auras,"BuffListFrame"),fld(auras,"DebuffListFrame")
    s.result=r;s.auraFloor=math.min(r.castBottom,val(input.castLabelBottom,r.castBottom)+(r.castBottom-input.castBottom))
    local plans=not opts._fdFinalizeAuras and auraPlans(frame,r,opts,s.auraFloor) or nil
    local success=plans~=nil
    local moved={}
    if plans then for _,plan in ipairs(plans) do
        moved[plan.owner]=true
        if not write(s,plan.owner,"Points",plan.points) then success=false;break end
    end end
    if not opts._fdFinalizeAuras then
        if not success or not moved[b] then if valid(b) then release(s,b,"Points") end end
        if not success or not moved[debuffs] then if valid(debuffs) then release(s,debuffs,"Points") end end
        if not success and ap~="native" then issue(s,"auraPosition",ap,"native","Native aura holders unavailable") end
    end
    -- Validate public readback of physical anchors rather than assuming a
    -- successful setter changed the visible plate.
    local observed=reader(s,frame,plate,rw,rh,false)
    local hpLive=observed(hp)
    local fs=number(frame,"GetEffectiveScale") or 1
    local hpScale=(number(hp,"GetEffectiveScale") or fs)/fs
    local liveW,liveH=number(hp,"GetWidth"),number(hp,"GetHeight")
    if healthOK and (not hpLive or delta(hpLive,dh) or liveW and not close(liveW*hpScale,dh.r-dh.l) or
        liveH and not close(liveH*hpScale,dh.t-dh.b)) then
        blocked(s,opts,"Native bar placement did not match requested geometry",{"width","height","offsetX","offsetY"})
        if customHit then
            release(s,name,"Points");release(s,name,"ExplicitWidth");release(s,name,"JustifyH")
            release(s,cast,"Points");release(s,cw,"Points");release(s,hw,"Points")
            release(s,plate,"Hit")
            blocked(s,opts,"Native visual and hit geometry did not agree")
            s.inlineAvailable=false
        end
    end
    return r
end

-- The native Nameplate layout's anchors/dimensions can be secret even when
-- its visual widgets remain accessible to addons.  Forever 1.60.1 exposes
-- the public stock setup constants and global root dimensions, however.
-- Adapt the documented Camelot arrangement rather than *requiring* a
-- getter of a restricted region. Preserve engine-managed root position and
-- real native health/cast/selection/level objects.
local graphApply,graphRestore=L.Apply,L.Restore
local graphStatus,graphInline=L.GetStatus,L.IsInlineAvailable
local graphPending,graphRetry=L.HasPendingRestores,L.RetryRestores
local knownStates=setmetatable({},{__mode="k"})
local knownPending={}
local function nativeNumber(t,k)
    local v=fld(t,k)
    if num(v) then return v end
end
local nativeKeys={"insetWidth","castBarHeight","castIconHeight","healthBarHeight","healthBarFontHeight",
    "castBarToHealthBarSpacing","healthBarToNameAboveSpacing","horizontalScale","verticalScale","playerLevelDiffWidth"}
local previewMap={insetWidth="inset",castBarHeight="cHeight",castIconHeight="cIcon",healthBarHeight="hHeight",healthBarFontHeight="nHeight",
    castBarToHealthBarSpacing="castGap",healthBarToNameAboveSpacing="nameGap",horizontalScale="horizontal",verticalScale="vertical",playerLevelDiffWidth="levelWidth"}
local nativeFlags={"useClassicHealthBar","useClassicCastBar","spellNameInsideCastBar"}
local function nativeInputs(frame)
    local n=NamePlateSetupOptions
    local api=C_NamePlate and C_NamePlate.GetNamePlateSize
    if type(api)~="function" or not n or secret(n) then return end
    local ok,rw,rh=pcall(api)
    if not ok or not num(rw) or not num(rh) or rw<=4 or rh<=4 then return end
    local d={rw=rw,rh=rh}
    local sample
    for _,k in ipairs(nativeKeys) do
        d[k]=nativeNumber(n,k)
        if d[k]==nil then
            if not sample and Dock.NameplatePreviewGeometry then
                local ok,v=pcall(Dock.NameplatePreviewGeometry.Resolve,Dock.NameplatePreviewGeometry,{style="native"},{})
                if ok and type(v)=="table" then sample=v end
            end
            d[k]=sample and val(sample[previewMap[k]],nil)
        end
        if d[k]==nil then return end
    end
    for _,k in ipairs(nativeFlags) do local v=fld(n,k);if type(v)~="boolean" then return end;d[k]=v end
    d.nameStyle=nativeNumber(n,"unitNameAnchorStyle")
    if not d.nameStyle then return end
    local constants=NamePlateConstants and fld(NamePlateConstants,"NAME_ANCHOR_STYLES")
    d.inside=d.nameStyle==(fld(constants,"InsideHealthBar") or 1)
    d.centered=d.nameStyle==(fld(constants,"CenteredAboveHealthBar") or 3)
    d.nameJustify=fld(n,"nameJustificationWhenAboveHealthBar") or "CENTER"
    if d.nameJustify~="LEFT" and d.nameJustify~="RIGHT" then d.nameJustify="CENTER" end
    d.healthTextInside=fld(n,"healthTextInsideBarWhenNameAboveHealthBar")~=false
    d.only=read(frame,"IsShowOnlyName")==true
    -- Camelot ordinary unit plates have a native level frame on the RIGHT
    -- with a +5 offset in the build-matched XML; ShouldDisplay is false for
    -- game objects and native player names-only (already filtered by runtime).
    d.reserve=d.only and 0 or d.playerLevelDiffWidth+5
    d.H={l=d.insetWidth,r=rw-d.insetWidth-d.reserve,b=d.castBarHeight+(d.spellNameInsideCastBar and 0 or d.castIconHeight)+d.castBarToHealthBarSpacing}
    d.H.t=d.H.b+d.healthBarHeight
    d.C={l=d.insetWidth,r=rw-d.insetWidth,b=0,t=d.castBarHeight+(d.spellNameInsideCastBar and 0 or d.castIconHeight)}
    local H,C=d.H,d.C
    local hpOffset=d.useClassicHealthBar and .5*d.verticalScale or 0
    d.hp={l=H.l+(d.useClassicHealthBar and 3.5*d.horizontalScale or 0),
        r=H.r-(d.useClassicHealthBar and 20.75*d.horizontalScale or 0),b=H.b+hpOffset,t=H.t+hpOffset}
    local cOffset=d.useClassicCastBar and .5*d.verticalScale or 0
    d.cast={l=C.l+(d.useClassicCastBar and 20.75*d.horizontalScale or 0),
        r=C.r-(d.useClassicCastBar and 3.5*d.horizontalScale or 0),
        b=C.b+(d.spellNameInsideCastBar and 0 or d.castIconHeight)+cOffset,t=C.t+cOffset}
    local nh=d.healthBarFontHeight
    d.name={l=H.l+(d.inside and 4 or 0),r=H.r+(not d.only and not d.inside and not d.centered and d.reserve or 0)}
    if d.only then d.name.l,d.name.r=H.l+4,H.r-4 end
    if d.inside then d.name.b=mid(H.b,H.t)-nh/2 else d.name.b=H.t+(d.only and 2 or d.healthBarToNameAboveSpacing) end
    d.name.t=d.name.b+nh
    if d.hp.r-d.hp.l<8 or d.hp.t-d.hp.b<=0 or d.cast.r-d.cast.l<8 or d.cast.t-d.cast.b<=0 then return end
    d.nameMode=d.inside and "inside" or "above"
    d.align=(d.only or d.centered) and "CENTER" or d.inside and "LEFT" or d.nameJustify
    return d
end
local function attempt(o,method,...)
    if not valid(o) then return false end
    local fn=fld(o,method)
    if type(fn)~="function" then return false end
    local ok,v=pcall(fn,o,...)
    return ok and not secret(v) and v~=false
end
local function nativePoint(o,p,relative,to,x,y)
    return attempt(o,"SetPoint",p,relative,to,x,y)
end
local function restoreNativeAura(frame,key,d,pad)
    local af=fld(frame,"AurasFrame")
    local list=fld(af,key)
    local hw=fld(frame,"HealthBarsContainer")
    local hp=fld(hw,"healthBar")
    local name=fld(frame,"name")
    if not valid(list) then return false end
    if key=="BuffListFrame" then
        local classify=fld(frame,"ClassificationFrame")
        if not valid(classify) then return false end
        return attempt(list,"ClearAllPoints") and nativePoint(list,"RIGHT",classify,"LEFT",-5,0)
    elseif key=="DebuffListFrame" then
        return pad~=nil and valid(hw) and valid(d.inside and hp or name)
            and attempt(list,"ClearAllPoints") and nativePoint(list,"LEFT",hw,"LEFT",0,0)
            and nativePoint(list,"BOTTOM",d.inside and hp or name,"TOP",0,pad)
    end
    return false
end
local function nativeBox(o,parent,p,rw)
    -- Same two native BOTTOMLEFT/BOTTOMRIGHT anchor relationships, with
    -- explicit height. No ClearAllPoints and no ancestor/root movement.
    return nativePoint(o,"BOTTOMLEFT",parent,"BOTTOMLEFT",p.l,p.b)
        and nativePoint(o,"BOTTOMRIGHT",parent,"BOTTOMRIGHT",p.r-rw,p.b)
        and attempt(o,"SetHeight",p.t-p.b)
end
local function nativeHolder(hw,c,H,C)
    return nativePoint(hw,"BOTTOMLEFT",c,"TOPLEFT",H.l-C.l,H.b-C.t)
        and nativePoint(hw,"BOTTOMRIGHT",c,"TOPRIGHT",H.r-C.r,H.b-C.t)
        and attempt(hw,"SetHeight",H.t-H.b)
end
local function nativeName(frame,hw,hp,d)
    local name=fld(frame,"name")
    if not attempt(name,"ClearAllPoints") or not attempt(name,"SetJustifyH",d.align) then return false end
    if d.only then
        if d.inside then
            return nativePoint(name,"LEFT",hw,"LEFT",4,0) and nativePoint(name,"RIGHT",hw,"RIGHT",-4,0)
        end
        return nativePoint(name,"BOTTOMLEFT",hw,"TOPLEFT",4,2) and nativePoint(name,"BOTTOMRIGHT",hw,"TOPRIGHT",-4,2)
    elseif d.inside then
        return nativePoint(name,"LEFT",hw,"LEFT",4,0) and nativePoint(name,"RIGHT",fld(hp,"Text"),"LEFT",-2,0)
    elseif d.centered then
        return nativePoint(name,"BOTTOM",hw,"TOP",0,d.healthBarToNameAboveSpacing)
    else
        return nativePoint(name,"BOTTOMLEFT",hw,"TOPLEFT",0,d.healthBarToNameAboveSpacing)
            and nativePoint(name,"RIGHT",fld(frame,"PlayerLevelDiffFrame"),"RIGHT",0,0)
    end
end
local function nativeHit(plate,frame,hp,d)
    if combat() or read(plate,"CanChangeHitTestPoints")~=true then return false end
    if d.only then return attempt(plate,"ClearAllHitTestPoints") end
    local name=fld(frame,"name")
    local points={
        {point="TOPLEFT",relativeTo=d.inside and hp or name,relativePoint="TOPLEFT",offsetX=d.inside and -10 or -14,offsetY=d.inside and d.healthBarHeight/2 or 0},
        {point="BOTTOMRIGHT",relativeTo=hp,relativePoint="BOTTOMRIGHT",offsetX=10,offsetY=-d.healthBarHeight/2},
    }
    return attempt(plate,"SetHitTestPoints",points)
end
local function knownObjects(frame)
    local H,C=fld(frame,"HealthBarsContainer"),fld(frame,"CastBarsContainer")
    return H,C,fld(H,"healthBar"),fld(C,"castBar"),fld(frame,"name")
end
local function trustedBase(plate,frame)
    if not valid(plate) or not valid(frame) or fld(plate,"UnitFrame")~=frame then return false end
    local parent=read(frame,"GetParent")
    return parent==nil or parent==plate
end
local function knownRestore(frame,s,currentPlate,dimensions)
    local parent=read(frame,"GetParent")
    currentPlate=currentPlate or parent
    if not trustedBase(currentPlate,frame) then knownPending[frame]=s;return false end
    local different=currentPlate~=s.plate
    -- A native transfer with a confirmed new UpdateAnchors/ApplyFrameOptions
    -- has already reset geometry. Don't write the stale engine root.
    if different then s.edits.hit=nil end
    if s.scaleProps then
        for o,fields in pairs(s.scaleProps.props) do
            for k in pairs(fields) do
                if not release(s.scaleProps,o,k) then knownPending[frame]=s;return false end
            end
        end
        s.scaleProps=nil
    end
    if not next(s.edits) then knownStates[frame]=nil;knownPending[frame]=nil;return true end
    if combat() then knownPending[frame]=s;return false end
    local d=dimensions or nativeInputs(frame)
    if not d then knownPending[frame]=s;return false end
    local H,C,hp,cast,name=knownObjects(frame)
    local e=s.edits
    local function undo(k,fn)
        if e[k] and fn() then e[k]=nil end
    end
    -- Restore only the known properties we've edited, using the *current*
    -- native settings. Do not call Blizzard's UpdateAnchors on a tainted
    -- stack, since its implementation itself reads restricted GetPoint().
    undo("cast",function()
        return nativePoint(C,"BOTTOMLEFT",frame,"BOTTOMLEFT",d.insetWidth,0)
            and nativePoint(C,"BOTTOMRIGHT",frame,"BOTTOMRIGHT",-d.insetWidth,0)
            and attempt(C,"SetHeight",d.C.t-d.C.b)
    end)
    undo("health",function()
        return nativePoint(H,"BOTTOMLEFT",C,"TOPLEFT",0,d.castBarToHealthBarSpacing)
            and nativePoint(H,"BOTTOMRIGHT",C,"TOPRIGHT",-d.reserve,d.castBarToHealthBarSpacing)
            and attempt(H,"SetHeight",d.healthBarHeight)
    end)
    undo("castHeight",function() return attempt(cast,"SetHeight",d.castBarHeight) end)
    undo("nameWidth",function() return attempt(name,"SetWidth",s.stockNameWidth or 0) end)
    undo("name",function() return nativeName(frame,H,hp,d) end)
    undo("justify",function() return attempt(name,"SetJustifyH",d.align) end)
    local auraPad=auraPadding() or s.auraPad
    undo("auraBuff",function() return restoreNativeAura(frame,"BuffListFrame",d,auraPad) end)
    undo("auraDebuff",function() return restoreNativeAura(frame,"DebuffListFrame",d,auraPad) end)
    undo("debuff",function()
        local list=fld(fld(frame,"AurasFrame"),"DebuffListFrame")
        local ok,pad=pcall(function() return tonumber(C_CVar.GetCVar("nameplateDebuffPadding")) end)
        pad=ok and num(pad) and pad or nil
        return pad and nativePoint(list,"BOTTOM",d.inside and hp or name,"TOP",0,pad)
    end)
    if not e.cast and not e.health and not e.castHeight and not e.name and not e.nameWidth and not e.justify then
        undo("hit",function() return nativeHit(currentPlate,frame,hp,d) end)
    end
    if next(e) then knownPending[frame]=s;return false end
    knownPending[frame]=nil;knownStates[frame]=nil
    return true
end
function L:NativeLayoutChanged(frame,kind)
    local s=knownStates[frame]
    if not s then
        local g=active[frame]
        if g then
            g.auraPlan=nil
            if kind~="hit" and kind~="auras" then g.inlineNatural=false;g.inlineAvailable=false end
        end
        return
    end
    s.auraPlan=nil
    if kind=="auras" then return end
    s.signature=nil
    if kind=="hit" then
        s.edits.hit=nil
    else
        -- Native geometry may have restored a two-point font box during
        -- combat. Don't promise intrinsic RIGHT attachment until reapplying.
        s.inlineNatural=false;s.inlineAvailable=false
        -- Native layout functions rewrite their own anchors/heights from
        -- stock constants, including name/justify and the aura top anchor.
        for _,k in ipairs({"cast","health","castHeight","name","justify","debuff"}) do s.edits[k]=nil end
    end
end
local function effectiveAdaptive(d,o,visible,measured,allowOverflow)
    if o.nameAlign~="adaptive" then return nil end
    if d.only then return "CENTER" end
    local width=option(o.width,100,75,125)
    if visible==false then width=100 end
    local allowance=allowOverflow and 32 or 0
    local bw=d.hp.r-d.hp.l
    local span=healthSpan(bw,d.rw,d.reserve,width,allowance)
    local suffix=o.level=="inline" and option(o.inlineSuffixWidth,0,0,256) or 0
    return adaptiveSide(measured,suffix,span)
end
local layoutKeys={"style","width","height","offsetX","offsetY","castScale","namePosition","nameAlign","nameX","nameY","level","markerScale","auraScale","inlineSuffixWidth","_fdFinalizeAuras"}
local function editSignature(d,o,visible,measured,allowOverflow,auraSignature)
    local parts={tostring(allowOverflow),d.hp.l,d.hp.r,d.hp.b,d.cast.l,d.cast.r,d.cast.b,d.cast.t,d.healthBarFontHeight,d.rw,d.rh,d.reserve,d.insetWidth,d.C.t,d.H.b,d.H.t,d.nameStyle,d.align,d.name.t,tostring(d.only),tostring(visible)}
    for _,k in ipairs(layoutKeys) do
        parts[#parts+1]=tostring(o[k] or "")
    end
    if not o._fdFinalizeAuras then
        for _,k in ipairs({"auraPosition","auraVisibility","auraX","auraY","auraOrder","auraMode","buffPosition","debuffPosition","buffX","buffY","debuffX","debuffY"}) do parts[#parts+1]=tostring(o[k] or "") end
    end
    if o.nameAlign=="adaptive" then parts[#parts+1]=effectiveAdaptive(d,o,visible,measured,allowOverflow) end
    if auraSignature then parts[#parts+1]=auraSignature end
    return table.concat(parts,"/")
end
local function nativeInfoReserve(d,hp)
    local width=0
    local enabled=0
    -- Do not inspect the unit's numerical health. Visibility plus font height
    -- provides a conservative representative width if native text is inside.
    if d.inside or d.healthTextInside then
        if read(fld(hp,"LeftText"),"IsShown")==true then width=width+d.healthBarFontHeight*2.8+2;enabled=enabled+1 end
        if read(fld(hp,"RightText"),"IsShown")==true then width=width+d.healthBarFontHeight*3+2;enabled=enabled+1 end
        if enabled==0 and read(fld(hp,"Text"),"IsShown")==true then width=d.healthBarFontHeight*3+2 end
    end
    return width
end
local function nativeApply(plate,frame,role,o,healthVisible,d)
    local s=knownStates[frame]
    if not trustedBase(plate,frame) then return end
    if s and (knownPending[frame] or s.plate~=plate or s.role~=role) then
        if not knownRestore(frame,s,plate,d) then return end
        s=nil
    end
    if not s then s={plate=plate,role=role,issues={},edits={},inlineAvailable=false};knownStates[frame]=s end
    local H,C,hp,cast,name=knownObjects(frame)
    local af=fld(frame,"AurasFrame")
    local hasOrdinary=not d.only and o.auraVisibility~="hide" and
        (valid(fld(af,"BuffListFrame")) or valid(fld(af,"DebuffListFrame")))
    local measured
    if o.nameAlign=="adaptive" or hasOrdinary then
        measured=val(o.nameRenderedWidth,nil)
        if measured==nil then measured=number(name,"GetUnboundedStringWidth") end
    end
    local canHit=read(plate,"CanChangeHitTestPoints")==true
    -- When aura placement runs after the inline label, its bounds are
    -- measured there. Only the immediate path needs a solved layout for
    -- the signature. Keep final aura reconciliation on every refresh.
    local immediate=hasOrdinary and not o._fdFinalizeAuras
    local sig
    if not immediate then
        sig=editSignature(d,o,healthVisible,measured,canHit)
        if s.signature==sig then return s.result end
    end
    local B,K,N=d.hp,d.cast,d.name
    local input={rootWidth=d.rw,rootHeight=d.rh,barLeft=B.l,barRight=B.r,barBottom=B.b,barTop=B.t,
        castLeft=K.l,castRight=K.r,castBottom=K.b,castTop=K.t,
        nameLeft=N.l,nameRight=N.r,nameBottom=N.b,nameTop=N.t,nameMode=d.nameMode,nameAlign=d.align,
        nameGap=d.healthBarToNameAboveSpacing,levelReserve=d.reserve,hasHealth=healthVisible~=false and not d.only,onlyName=d.only,
        castLabelBottom=d.C.b,healthTextReserve=nativeInfoReserve(d,hp),nameRenderedWidth=number(name,"GetStringWidth"),
        nameUnboundedWidth=measured,allowOverflow=canHit}
    local r=L.Resolve(input,o)
    local auraSignature
    if hasOrdinary and not o._fdFinalizeAuras then
        local ap=o.auraPosition or "native"
        local visual=L.ResolveNameVisualBounds(r,auraNameExtras(frame,r,o))
        if visual then
            -- Short measurements that leave the same visual lane do not
            -- cause geometry churn on every native refresh.
            local x=ap=="native" or ap=="left"
            local extra=x and visual.left and math.max(0,r.barLeft-visual.left)
                or ap=="right" and visual.right and math.max(0,visual.right-r.barRight) or nil
            auraSignature=table.concat({tostring(extra and math.ceil(extra) or "unknown"),visual.top,visual.bottom,
                tostring(visual.align)},"/")
        else auraSignature="name-hidden" end
    end
    sig=sig or editSignature(d,o,healthVisible,measured,canHit,auraSignature)
    if combat() then
        if s.signature~=sig then
            s.issues={};blocked(s,o,"Layout edits apply after combat")
        end
        return
    end
    if s.signature==sig then return s.result end
    -- Restore a previously customized native shape before rebuilding from
    -- the current static stock baseline. Avoid cumulative offsets.
    if next(s.edits) or s.scaleProps then
        if not knownRestore(frame,s,plate,d) then return end
        s={plate=plate,role=role,issues={},edits={},inlineAvailable=false};knownStates[frame]=s
    end
    s.signature=sig;s.issues={}
    s.result=r;s.issues=r.issues
    local requestedAlign=o.nameAlign=="adaptive" and r.nameAlign or o.nameAlign
    if d.only then
        s.inlineAvailable=r.inlineAvailable
        if o.nameAlign and o.nameAlign~="native" then
            if attempt(name,"SetJustifyH",requestedAlign) then
                s.edits.justify=true;s.issues.nameAlign=nil
            else issue(s,"nameAlign",o.nameAlign,d.align,"Native names-only alignment rejected") end
        end
        return r
    end
    if not valid(H) or not valid(C) or not valid(hp) then blocked(s,o,"Native health holder unavailable",{"width","height","offsetX","offsetY"});return r end
    -- Native name/hit geometry normally already follows the real bars as
    -- they move. For a custom BELOW/INSIDE or significantly displaced row,
    -- keep native hit bounds synchronized or leave the special row native.
    local explicitName=r.nameIntrinsic
    -- WoW's default above-mode hit area follows name.TOPLEFT. Replace it
    -- with the bounded nominal lane before allowing an arbitrarily long
    -- intrinsic text string, so long labels don't steal nearby clicks.
    local special=explicitName and (not d.inside or r.nameMode~=d.nameMode or (o.nameX or 0)~=0 or (o.nameY or 0)~=0)
    if special and read(plate,"CanChangeHitTestPoints")~=true then
        local plain={};for k,v in pairs(o) do plain[k]=v end
        plain.namePosition,plain.nameX,plain.nameY,plain.nameAlign,plain.level="native",0,0,"native","auto"
        r=L.Resolve(input,plain);s.result=r;s.issues=r.issues
        blocked(s,o,"Native hit area cannot follow this name position",{"namePosition","nameX","nameY"})
        if o.level=="inline" then issue(s,"level","inline","auto","Native name hit bounds unavailable") end
        special=false
        explicitName=false
    end
    local dh=bounds(r,"barLeft","barBottom","barRight","barTop")
    local dc=bounds(r,"castLeft","castBottom","castRight","castTop")
    local dn=bounds(r,"nameLeft","nameBottom","nameRight","nameTop")
    local newH,newC=inherit(d.H,B,dh),inherit(d.C,K,dc)
    local castOK,healthOK,nameOK=true,true,true
    if delta(newC,d.C) then
        s.edits.cast=true
        castOK=nativeBox(C,frame,newC,d.rw)
        if not castOK then blocked(s,o,"Native cast holder rejected movement",{"offsetX","offsetY","castScale"}) end
    end
    if not close(dc.t-dc.b,K.t-K.b) and not d.spellNameInsideCastBar then
        s.edits.castHeight=true
        if not attempt(cast,"SetHeight",dc.t-dc.b) then castOK=false;blocked(s,o,"Native cast height rejected change",{"castScale"}) end
    end
    if delta(newH,d.H) or delta(newC,d.C) then
        s.edits.health=true
        healthOK=nativeHolder(H,C,newH,castOK and newC or d.C)
        if not healthOK then blocked(s,o,"Native health holder rejected geometry",{"width","height","offsetX","offsetY"}) end
    end
    if explicitName and healthOK and castOK then
        s.edits.name=true
        -- Camelot's native name has no explicit width and wordwrap=false.
        -- Release the width cap and anchor ONE side/centre. Native rendering
        -- supplies intrinsic glyph width even when text/metrics are secret.
        s.stockNameWidth=val(read(name,"GetWidth",true),0)
        s.edits.nameWidth=true
        local a=r.nameAlign=="LEFT" and "LEFT" or r.nameAlign=="RIGHT" and "RIGHT" or "CENTER"
        local x=a=="LEFT" and dn.l or a=="RIGHT" and dn.r or mid(dn.l,dn.r)
        local y=mid(dn.b,dn.t)
        if (not o.namePosition or o.namePosition=="native") and d.nameMode=="above" then
            a=a=="LEFT" and "BOTTOMLEFT" or a=="RIGHT" and "BOTTOMRIGHT" or "BOTTOM"
            y=dn.b
        end
        nameOK=attempt(name,"ClearAllPoints") and attempt(name,"SetWidth",0)
            and nativePoint(name,a,frame,"BOTTOMLEFT",x,y) and attempt(name,"SetJustifyH",r.nameAlign)
        if not nameOK then blocked(s,o,"Native name rejected placement",{"namePosition","nameAlign","nameX","nameY"}) end
    elseif o.nameAlign and o.nameAlign~="native" then
        -- Independent setter: alignment must remain useful even when a size
        -- or anchor capability is refused.
        s.edits.justify=true
        nameOK=attempt(name,"SetJustifyH",requestedAlign)
        if not nameOK then issue(s,"nameAlign",o.nameAlign,d.align,"Native name rejected alignment") end
    end
    if special and nameOK and healthOK and castOK then
        s.edits.hit=true
        local left=math.max(-32,math.min(dh.l,r.nameLaneLeft or dn.l)-2)
        local right=math.min(d.rw+32,math.max(dh.r,r.nameLaneRight or dn.r)+2)
        local bottom=math.max(-32,math.min(dh.b,dn.b)-2)
        local top=math.min(d.rh+32,math.max(dh.t,dn.t)+2)
        nameOK=attempt(plate,"SetHitTestPoints",{
            {point="TOPLEFT",relativeTo=frame,relativePoint="BOTTOMLEFT",offsetX=left,offsetY=top},
            {point="BOTTOMRIGHT",relativeTo=frame,relativePoint="BOTTOMLEFT",offsetX=right,offsetY=bottom},
        })
        if not nameOK then blocked(s,o,"Native hit area rejected customised name",{"namePosition","nameX","nameY"}) end
    end
    if not (nameOK and healthOK and castOK) then
        local issues=s.issues
        if knownRestore(frame,s,plate,d) then
            -- Name/hit denial must not cancel otherwise valid native width
            -- and height. Retry once with only the problematic special name
            -- removed; keep direct independent text alignment.
            if not nameOK and healthOK and castOK and explicitName and not o._fdNativeRetry then
                local plain={};for k,v in pairs(o) do plain[k]=v end
                plain.namePosition,plain.nameX,plain.nameY,plain.level,plain._fdNativeRetry="native",0,0,"auto",true
                local rr=nativeApply(plate,frame,role,plain,healthVisible,d)
                local nextState=knownStates[frame]
                if nextState then
                    -- The fallback solved the plain name, not the requested
                    -- inline plan. Permit the next verified attempt to solve it.
                    if o.level=="inline" then
                        nextState.signature=nil
                        nextState.inlineAvailable=false
                    else nextState.signature=sig end
                    for k,v in pairs(issues) do nextState.issues[k]=v end
                    if o.level=="inline" then issue(nextState,"level","inline","auto","Native name placement unavailable") end
                end
                return rr or r
            end
            s={plate=plate,role=role,issues=issues,edits={},inlineAvailable=false}
            if o.level~="inline" then s.signature=sig end
            knownStates[frame]=s
            if o.nameAlign and o.nameAlign~="native" and attempt(name,"SetJustifyH",requestedAlign) then
                s.edits.justify=true;s.issues.nameAlign=nil
            end
        end
        return r
    end
    s.inlineAvailable=r.inlineAvailable and (o.level~="inline" or explicitName)
    s.inlineNatural=o.level=="inline" and explicitName and s.inlineAvailable or false
    -- Scale values are non-positional, normally readable. Keep the existing
    -- conditional receipts for these two independent features.
    local a=o.auraScale or 100;local m=o.markerScale or 100
    s.scaleProps=s.scaleProps or {props={}}
    if not transform(fld(frame,"RaidTargetFrame"),s.scaleProps,m) then issue(s,"markerScale",m,100,"Native marker scaling unavailable") end
    if not transform(fld(frame,"AurasFrame"),s.scaleProps,a) then issue(s,"auraScale",a,100,"Native aura scaling unavailable") end
    local ap=o.auraPosition or "native"
    local floor=newC.b
    local target=fld(cast,"CastTargetNameText")
    if valid(target) and read(target,"IsShown")==true then
        local ok,_,h=call(target,"GetFont")
        floor=math.min(floor,dc.b-(ok and num(h) and h or 12)-2)
    end
    s.auraFloor=floor
    r.holderLeft,r.holderRight=newH.l,newH.r
    if hasOrdinary and not o._fdFinalizeAuras then
        local pad=auraPadding()
        local plans=pad and auraPlans(frame,r,o,floor)
        local success=plans~=nil
        if success then
            s.auraPad=pad
            for _,plan in ipairs(plans) do
                local which=plan.owner==fld(af,"BuffListFrame") and "auraBuff" or "auraDebuff"
                s.edits[which]=true
                if not attempt(plan.owner,"ClearAllPoints") then success=false;break end
                for _,pt in ipairs(plan.points) do
                    if not nativePoint(plan.owner,unpack(pt)) then success=false;break end
                end
                if not success then break end
            end
        end
        if not success then
            -- Aura placement is independent of the successful health/name
            -- layout. Restore both ordinary holders if any edit failed.
            if s.edits.auraBuff and restoreNativeAura(frame,"BuffListFrame",d,pad) then s.edits.auraBuff=nil end
            if s.edits.auraDebuff and restoreNativeAura(frame,"DebuffListFrame",d,pad) then s.edits.auraDebuff=nil end
            issue(s,"auraPosition",ap,"native","Native aura clearance unavailable")
        end
    elseif not o._fdFinalizeAuras and ap~="native" and o.auraVisibility~="hide" then
        issue(s,"auraPosition",ap,"native","Native aura holders unavailable")
    end
    -- Actual getter/readback can legitimately be secret. A public read is
    -- useful evidence when available; it is not a prerequisite for a setter.
    local lw,lh=number(hp,"GetWidth"),number(hp,"GetHeight")
    if lw and not close(lw,dh.r-dh.l) then issue(s,"width",o.width or 100,lw*100/(B.r-B.l),"Native health width readback differs") end
    if lh and not close(lh,dh.t-dh.b) then issue(s,"height",o.height or 100,lh*100/(B.t-B.b),"Native health height readback differs") end
    return r
end
local function auraFailure(s,o,reason)
    if not s then return end
    for _,k in ipairs({"auraX","auraY","buffX","buffY","debuffX","debuffY","buffPosition","debuffPosition"}) do s.issues[k]=nil end
    issue(s,"auraPosition",o.auraPosition or "native","native",reason)
    if o.auraMode=="separate" then
        local p=L.GetAuraPositions(o)
        issue(s,"buffPosition",p.buff,"native",reason)
        issue(s,"debuffPosition",p.debuff,"native",reason)
        for _,kind in ipairs({"buff","debuff"}) do
            local x,y=L.GetAuraOffset(o,kind)
            if x~=0 then issue(s,kind.."X",x,0,reason) end
            if y~=0 then issue(s,kind.."Y",y,0,reason) end
        end
    else
        for _,k in ipairs({"auraX","auraY"}) do
            if num(o[k]) and o[k]~=0 then issue(s,k,o[k],0,reason) end
        end
    end
end
function L:NativeAuraApplyFailed(frame,role,o)
    local s=knownStates[frame] or active[frame]
    if s and s.role==role and not s.issues.auraPosition then
        auraFailure(s,o or {},"Native aura placement unavailable")
    end
end
function L:FinalizeAuraPlacement(plate,frame,role,o,label,styleVisible,visible)
    o=o or {}
    local known=knownStates[frame]
    local s=known or active[frame]
    if o._fdLayoutDeferred or pending[frame] or knownPending[frame] then return true end
    if not s or s.plate~=plate or s.role~=role or not valid(frame) or not valid(plate) then return true end
    if not s.result or s.result.onlyName or read(frame,"IsShowOnlyName")==true then return true end
    if combat() then
        -- Already committed real edge anchors follow actual name/label size;
        -- never attempt new native protected layout during lockdown.
        local pos=L.GetAuraPositions(o)
        local bx,by=L.GetAuraOffset(o,"buff")
        local dx,dy=L.GetAuraOffset(o,"debuff")
        if not s.auraPlan and (pos.buff~="native" or pos.debuff~="native" or bx~=0 or by~=0 or dx~=0 or dy~=0) then
            auraFailure(s,o,"Aura placement applies after combat")
        end
        return true
    end
    local d=known and (o._fdDimensions or nativeInputs(frame))
    o._fdDimensions=nil
    if known and (not d or not trustedBase(plate,frame)) then return true end
    local plans,conservative,uncertain=actualAuraPlans(frame,s.result,o,s.auraFloor,label)
    if not plans then auraFailure(s,o,"Native aura holders unavailable");return false end
    local af=fld(frame,"AurasFrame")
    local wanted={}
    for _,plan in ipairs(plans) do wanted[plan.owner]=plan.points end
    local pad=auraPadding()
    local prior=s.auraPlan or {}
    local success=true
    local function applyHolder(obj,key,nativeKey)
        if not valid(obj) then return false end
        local desired=wanted[obj]
        if not desired then
            if known then
                if not s.edits[key] then return true end
                if restoreNativeAura(frame,nativeKey,d,pad or s.auraPad) then s.edits[key]=nil;return true end
                return false
            end
            return release(s,obj,"Points")
        end
        local observed=points(obj)
        if prior[obj] and equal(prior[obj],desired) and (not observed or equal(observed,desired)) then return true end
        if observed and equal(observed,desired) then return true end
        if not known then return write(s,obj,"Points",desired) end
        s.edits[key]=true;s.auraPad=pad or s.auraPad
        if not attempt(obj,"ClearAllPoints") then return false end
        for _,pt in ipairs(desired) do if not nativePoint(obj,unpack(pt)) then return false end end
        observed=points(obj)
        return not observed or equal(observed,desired)
    end
    local buff,debuff=fld(af,"BuffListFrame"),fld(af,"DebuffListFrame")
    -- Apply primary before secondary. Flipping order while the previous
    -- secondary still references its old primary must never form a cycle.
    for _,plan in ipairs(plans) do
        local isBuff=plan.owner==buff
        if not applyHolder(plan.owner,isBuff and "auraBuff" or "auraDebuff",
            isBuff and "BuffListFrame" or "DebuffListFrame") then success=false;break end
    end
    if success and not wanted[buff] then success=applyHolder(buff,"auraBuff","BuffListFrame") end
    if success and not wanted[debuff] then success=applyHolder(debuff,"auraDebuff","DebuffListFrame") end
    if not success then
        if known then
            for _,a in ipairs({{"auraBuff","BuffListFrame"},{"auraDebuff","DebuffListFrame"}}) do
                if s.edits[a[1]] and restoreNativeAura(frame,a[2],d,pad or s.auraPad) then s.edits[a[1]]=nil end
            end
        else
            if valid(buff) then release(s,buff,"Points") end
            if valid(debuff) then release(s,debuff,"Points") end
        end
        s.auraPlan=nil
        auraFailure(s,o,"Native aura placement rejected or did not match")
        return false
    end
    s.auraPlan=wanted
    s.issues.auraPosition=nil;s.issues.auraX=nil;s.issues.auraY=nil
    s.issues.buffPosition=nil;s.issues.debuffPosition=nil
    s.issues.buffX=nil;s.issues.buffY=nil;s.issues.debuffX=nil;s.issues.debuffY=nil
    if conservative then
        local reason="Native bounds unreadable; conservative edge clearance"
        issue(s,"auraPosition",o.auraPosition or "native",o.auraPosition or "native",reason)
        if o.auraMode=="separate" then
            local p=L.GetAuraPositions(o)
            if uncertain and uncertain.buff then issue(s,"buffPosition",p.buff,p.buff,reason) end
            if uncertain and uncertain.debuff then issue(s,"debuffPosition",p.debuff,p.debuff,reason) end
        end
    end
    return true
end
function L:Apply(plate,frame,role,o,healthVisible)
    local d=nativeInputs(frame)
    -- The runtime gives each pass a fresh render table. Never cache
    -- dimensions on the pooled frame or carry them across events.
    if o._fdFinalizeAuras then o._fdDimensions=nil;o._fdLayoutDeferred=nil end
    if d and trustedBase(plate,frame) then
        if active[frame] and (combat() or not graphRestore(self,plate,frame)) then
            if o._fdFinalizeAuras then o._fdLayoutDeferred=true end
            return
        end
        if o._fdFinalizeAuras then o._fdDimensions=d end
        return nativeApply(plate,frame,role,o,healthVisible,d)
    end
    -- Native edits need current stock dimensions to undo safely. Do not
    -- record those edits as the fallback's baseline during a read failure.
    local s=knownStates[frame]
    if s then
        if next(s.edits) or s.scaleProps or not knownRestore(frame,s,plate) then
            if o._fdFinalizeAuras then o._fdLayoutDeferred=true end
            return
        end
    end
    -- Older/partially mocked builds may still expose readable anchor graphs.
    return graphApply(self,plate,frame,role,o,healthVisible)
end
function L:Restore(plate,frame)
    local s=knownStates[frame]
    if s then return knownRestore(frame,s,plate) end
    return graphRestore(self,plate,frame)
end
function L:GetStatus(role)
    local result=graphStatus(self,role)
    for _,s in pairs(knownStates) do
        if s.role==role and next(s.issues) then
            result=result or {};for k,v in pairs(s.issues) do result[k]=result[k] or v end
        end
    end
    return result
end
-- Inline text/alpha suppression can fail after the geometry itself
-- succeeded. Expose this independently of stale layout and aura receipts.
function L:InlinePresentationStatus(frame,role,reason)
    local s=knownStates[frame] or active[frame]
    if not s or s.role~=role then return end
    if s.inlineFailure and s.issues.level==s.inlineFailure then s.issues.level=nil end
    s.inlineFailure=nil
    if reason and not s.issues.level then
        issue(s,"level","inline","auto",reason)
        s.inlineFailure=s.issues.level
    end
end
function L:IsInlineAvailable(frame)
    if pending[frame] or knownPending[frame] then return false end
    local s=knownStates[frame]
    if s then return s.inlineAvailable==true end
    return graphInline(self,frame)
end
function L:GetInlineMetrics(frame)
    if pending[frame] or knownPending[frame] then return nil end
    local s=knownStates[frame]
    if s and s.inlineNatural and s.inlineAvailable and s.result then
        return {align=s.result.nameAlign,intrinsic=true,reserved=false}
    end
    local g=active[frame]
    if g and g.inlineNatural and g.inlineAvailable then
        return {align=g.inlineAlign,intrinsic=true,reserved=false}
    end
end
function L:HasPendingRestores()
    return next(knownPending)~=nil or graphPending(self)
end
function L:RetryRestores()
    if combat() then return end
    graphRetry(self)
    for frame,s in pairs(knownPending) do self:Restore(read(frame,"GetParent"),frame) end
end
