local addon, Dock = ...
local Fonts = {}
Dock.Fonts = Fonts
local dir = "Interface\\AddOns\\" .. addon .. "\\Media\\Fonts\\"
Fonts.list = {
    {"DockExtended", "Cabin Extended"}, {"Cabin", "Cabin"},
    {"NotoSans", "Noto Sans"}, {"Roboto", "Roboto"},
    {"OverpassBold", "Overpass Bold"},
}
local files, active, gameFiles = {}, {}, {}
local secret = issecretvalue or function() return false end
local ResolveGameFile
local function loaded(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
end

-- Native font metadata can be a symbolic name rather than an asset path.
-- Preserve concrete paths and only look up bare font-object aliases.
local function ConcreteFile(value)
    if secret(value) or type(value) ~= "string" then return end
    if value:match("^[%a_][%w_]*$") then return ResolveGameFile(value) end
    return value
end

Fonts.FrameFile=ConcreteFile

function Fonts.Face(key, original, prefs)
    prefs = prefs or active
    local id = prefs[key]
    if not id or id == "match" then id = prefs.primary or "DockExtended" end
    return files[id] or ConcreteFile(original) or gameFiles[key] or gameFiles.primary
        or ConcreteFile(STANDARD_TEXT_FONT) or original or STANDARD_TEXT_FONT
end

local function effect(key, suffix, native)
    local value = key and active[key .. suffix]
    if value and value ~= "inherit" then return value end
    return active[(native and "ui" or "primary") .. suffix]
end

-- Both font pickers write these same saved preferences. Only normalize
-- equivalent representations for comparison; never rewrite a saved setup.
function Fonts.FramePreference(key,value)
    if key=="frames" then return value or "match" end
    if key=="framesOutline" or key=="framesShadow" or key=="framesScale" then
        if value=="inherit" then return nil end
        if key=="framesOutline" and value=="OUTLINE,SLUG" then return "SLUG,OUTLINE" end
    end
    if key=="worldTextOutline" or key=="worldTextShadow" then
        if value=="keep" or value=="default" or value=="inherit" then return nil end
        if key=="worldTextOutline" and value=="OUTLINE,SLUG" then return "SLUG,OUTLINE" end
    end
    return value
end

-- Return the *applied* explicit treatment, not a pending UI selection.
-- A missing/Default treatment deliberately leaves each original template.
function Fonts.FrameTreatment()
    local mode=Fonts.FramePreference("framesOutline",effect("frames","Outline",false))
    if mode=="none" or mode=="OUTLINE" or mode=="THICKOUTLINE" or mode=="SLUG" or mode=="SLUG,OUTLINE" then
        return mode
    end
end

-- Treat the flag string as native metadata, not a user-facing typeface.
-- Ordinary/Thick are the traditional styles existing profiles already used.
-- Keep original is deliberately byte-preserving; explicit Slug is opt-in.
local function HasFlag(flags, wanted)
    if secret(flags) or type(flags) ~= "string" then return false end
    for flag in flags:gmatch("[^,%s]+") do
        if flag:upper() == wanted then return true end
    end
    return false
end
Fonts.HasFlag = HasFlag

local function WithoutSlug(flags)
    local parts = {}
    for flag in (flags or ""):gmatch("[^,%s]+") do
        if flag:upper() ~= "SLUG" then parts[#parts+1] = flag end
    end
    return table.concat(parts, ",")
end
Fonts.WithoutSlug = WithoutSlug

local slugSupport, slugProbe = {}, nil
local function publicFace(face)
    return not secret(face) and type(face)=="string" and face~=""
end

-- The client, not an addon version guess, decides whether these flags can
-- be used on this font asset. Do not touch shared/natively owned fonts or
-- change the global UseSlug CVar. Cache only a completed OOC probe.
function Fonts.SupportsSlug(face)
    face = face or files.OverpassBold or files.DockExtended or gameFiles.primary or STANDARD_TEXT_FONT
    if not publicFace(face) or not face:lower():match("%.[%a%d]+$") then return false end
    if slugSupport[face] ~= nil then return slugSupport[face] end
    if (InCombatLockdown and InCombatLockdown()) or not CreateFont then return false end
    if not slugProbe then
        local ok, font = pcall(CreateFont, addon .. "SlugCapabilityFont")
        if not ok or not font then return false end
        slugProbe = font
    end
    if not slugProbe.SetFont or not slugProbe.GetFont then return false end
    local function probe(flags)
        local ok, accepted = pcall(slugProbe.SetFont, slugProbe, face, 14, flags)
        if not ok or accepted == false then return false end
        local read, actualFace, height, actual = pcall(slugProbe.GetFont, slugProbe)
        return read and publicFace(actualFace) and actualFace:lower():gsub("/","\\")==face:lower():gsub("/","\\")
            and not secret(height) and type(height)=="number" and math.abs(height-14)<.01
            and not secret(actual) and type(actual)=="string"
            and HasFlag(flags,"SLUG")==HasFlag(actual,"SLUG")
            and HasFlag(flags,"OUTLINE")==HasFlag(actual,"OUTLINE")
            and not HasFlag(actual,"MONOCHROME") and not HasFlag(actual,"THICKOUTLINE")
    end
    -- A missing/unready asset is not a meaningful capability test.
    if not probe("") then return false end
    local supported = probe("SLUG") and probe("SLUG,OUTLINE")
    slugSupport[face] = supported
    return supported
end

function Fonts.Flags(key, original, native, face)
    local mode = effect(key, "Outline", native)
    if not mode or mode == "keep" or mode == "inherit" then return original or "" end
    if mode~="none" and mode~="OUTLINE" and mode~="THICKOUTLINE" and mode~="SLUG"
        and mode~="SLUG,OUTLINE" and mode~="OUTLINE,SLUG" then return original or "" end
    if secret(original) or (original~=nil and type(original)~="string") then return "" end
    -- Alias forms include the old combined monochrome tokens. Canonicalise
    -- the known style bits only, retaining any unrelated original tokens.
    local parts, mono = {}, false
    for flag in (original or ""):gmatch("[^,%s]+") do
        local upper = flag:upper()
        if upper=="MONOCHROME" or upper=="OUTLINEMONOCHROME" or upper=="THICKOUTLINEMONOCHROME" then
            mono=true
        elseif upper~="OUTLINE" and upper~="THICKOUTLINE" and upper~="SLUG" and upper~="NONE" then
            parts[#parts+1]=flag
        end
    end
    local requestedSlug = mode=="SLUG" or mode=="SLUG,OUTLINE" or mode=="OUTLINE,SLUG"
    local requestedOutline = mode=="OUTLINE" or mode=="SLUG,OUTLINE" or mode=="OUTLINE,SLUG"
    local slug = requestedSlug and Fonts.SupportsSlug(face or (native and Fonts.NativeFace(key) or Fonts.Face(key)))
    if slug then parts[#parts+1]="SLUG"
    elseif mono then parts[#parts+1]="MONOCHROME" end
    if requestedOutline then parts[#parts+1]="OUTLINE"
    elseif mode=="THICKOUTLINE" then parts[#parts+1]="THICKOUTLINE" end
    return table.concat(parts, ",")
end

local shadowReceipts = setmetatable({}, {__mode="k"})
local function ReadShadow(obj)
    if not (obj.GetShadowOffset and obj.GetShadowColor) then return end
    local xy,x,y=pcall(obj.GetShadowOffset,obj)
    local rgba,r,g,b,a=pcall(obj.GetShadowColor,obj)
    if not xy or not rgba then return end
    for _,v in ipairs({x,y,r,g,b,a}) do if secret(v) or type(v)~="number" then return end end
    if x==nil or y==nil or r==nil or g==nil or b==nil or a==nil then return end
    return {offset={x,y},color={r,g,b,a}}
end
local function SetShadow(obj, x,y,r,g,b,a)
    local old=ReadShadow(obj)
    if not old or old.offset[1]~=x or old.offset[2]~=y then pcall(obj.SetShadowOffset,obj,x,y) end
    if not old or old.color[1]~=r or old.color[2]~=g or old.color[3]~=b or old.color[4]~=a then
        pcall(obj.SetShadowColor,obj,r,g,b,a)
    end
end

function Fonts.Shadow(obj, key, native, flags)
    local mode = effect(key, "Shadow", native)
    if not (obj and obj.SetShadowOffset and obj.SetShadowColor) then return end
    if flags==nil and obj.GetFont then
        local ok, _, _, actual=pcall(obj.GetFont,obj)
        if ok and not secret(actual) and type(actual)=="string" then flags=actual end
    end
    local outline=effect(key,"Outline",native)
    local explicitSlug=outline=="SLUG" or outline=="SLUG,OUTLINE" or outline=="OUTLINE,SLUG"
    if explicitSlug and flags==nil then return end
    local slug=HasFlag(flags,"SLUG")
    if slug and (explicitSlug or mode=="on" or mode=="subtle") then
        -- Slug treatment wins over an incompatible drop shadow. Save the
        -- original owned shadow once so a local Thick override can restore
        -- it without modifying the user's stored group preference.
        if not shadowReceipts[obj] then shadowReceipts[obj]=ReadShadow(obj) end
        SetShadow(obj,0,0,0,0,0,0)
        return
    end
    local receipt=shadowReceipts[obj]
    shadowReceipts[obj]=nil
    if mode=="on" or mode=="subtle" then
        SetShadow(obj,1,-1,0,0,0,mode=="subtle" and .55 or 1)
    elseif mode=="off" then
        SetShadow(obj,0,0,0,0,0,0)
    elseif receipt then
        SetShadow(obj,receipt.offset[1],receipt.offset[2],unpack(receipt.color))
    end
end

-- A successful SetFont is not proof that the native renderer discarded its
-- previous outline/Slug flags. Repair only a verified explicit conventional
-- request, never a preserved template or a global CVar. Keep failed receipts
-- weakly by object so a denied reset does not repeat on every layout refresh.
local ordinaryAttempts,ordinaryVerified=setmetatable({}, {__mode="k"}),setmetatable({}, {__mode="k"})
local function ExplicitOrdinary(key,native)
    -- This defensive reset is scoped to the unit-frame/nameplate treatment
    -- under review; retain existing behavior for other font consumers.
    if key~="frames" and not (native and (key=="units" or key=="plates")) then return false end
    local mode=effect(key,"Outline",native)
    return mode=="none" or mode=="OUTLINE" or mode=="THICKOUTLINE"
end

local function ReadFontReceipt(obj)
    if not obj or not obj.GetFont then return end
    local ok,face,height,flags=pcall(obj.GetFont,obj)
    if not ok or not publicFace(face) or secret(height) or type(height)~="number"
        or height<=0 or height~=height or secret(flags)
        or (flags~=nil and type(flags)~="string") then return end
    local file=Fonts.FrameFile(face)
    if not publicFace(file) then return end
    return {face=file,height=height,flags=flags or ""}
end
local function SameAsset(a,b)
    return a:lower():gsub("/","\\")==b:lower():gsub("/","\\")
end
local function SameFontGeometry(receipt,face,height)
    return receipt and SameAsset(receipt.face,face) and math.abs(receipt.height-height)<.01
end
local function FlagSignature(flags)
    local parts={}
    for flag in flags:gmatch("[^,%s]+") do parts[#parts+1]=flag:upper() end
    table.sort(parts)
    return table.concat(parts,",")
end
local function FontThickness(flags)
    if HasFlag(flags,"THICKOUTLINE") or HasFlag(flags,"THICKOUTLINEMONOCHROME") then return "THICKOUTLINE" end
    if HasFlag(flags,"OUTLINE") or HasFlag(flags,"OUTLINEMONOCHROME") then return "OUTLINE" end
    return ""
end
local function WithoutOutlineRenderer(flags)
    local parts={}
    local mono=false
    for flag in flags:gmatch("[^,%s]+") do
        local name=flag:upper()
        if name=="MONOCHROME" or name=="OUTLINEMONOCHROME" or name=="THICKOUTLINEMONOCHROME" then
            mono=true
        elseif name~="SLUG" and name~="OUTLINE" and name~="THICKOUTLINE" then parts[#parts+1]=flag end
    end
    if mono then parts[#parts+1]="MONOCHROME" end
    return table.concat(parts,",")
end
local function WrongRenderer(actual,requested)
    if HasFlag(actual,"SLUG") then return true end
    local got,want=FontThickness(actual),FontThickness(requested)
    -- Some clients expose a confirmed thick request as OUTLINE metadata.
    return got~=want and not (want=="THICKOUTLINE" and got=="OUTLINE")
end
local function HasOrdinaryProof(obj,face,height,flags,actual)
    if not actual then return false end
    local request,readback=FlagSignature(flags),FlagSignature(actual.flags)
    local proof=ordinaryVerified[obj]
    if proof and SameAsset(proof.face,face) and proof.request==request and proof.actual==readback then return true end
    local old=ordinaryAttempts[obj]
    return old and SameFontGeometry(old,face,height) and old.request==request and old.actual==readback
end
local function NeedOrdinaryProof(obj,face,height,flags,actual)
    -- An original thick outline may read back as OUTLINE. Establish one
    -- conventional normal request by neutralizing the template once, not
    -- by assuming identical metadata proves its native visual bit.
    return FontThickness(flags)=="OUTLINE" and actual and FontThickness(actual.flags)~=""
        and not HasOrdinaryProof(obj,face,height,flags,actual)
end
local function RecordOrdinaryProof(obj,face,flags,actual)
    ordinaryVerified[obj]={face=face,request=FlagSignature(flags),actual=FlagSignature(actual.flags)}
    ordinaryAttempts[obj]=nil
end
local function KeepsShadow(key,native)
    local mode=effect(key,"Shadow",native)
    return mode~="on" and mode~="subtle" and mode~="off"
end
local function SafeConventionalReset(obj,face,height,flags,actual,force,preserveShadow)
    if not actual or not SameFontGeometry(actual,face,height) then return actual end
    if not force and not WrongRenderer(actual.flags,flags) then
        RecordOrdinaryProof(obj,face,flags,actual)
        return actual
    end
    if InCombatLockdown and InCombatLockdown() then return actual end
    if obj.IsForbidden then
        local ok,denied=pcall(obj.IsForbidden,obj)
        if not ok or secret(denied) or denied then return actual end
    end
    local signature=FlagSignature(flags)
    local old=ordinaryAttempts[obj]
    if old and SameFontGeometry(old,face,height) and old.request==signature
        and old.actual==FlagSignature(actual.flags) then return actual end

    -- The first requested write already succeeded. This is its readable
    -- receipt, not a guess at the original widget or another addon's style.
    local previous=actual
    local previousShadow=ReadShadow(obj)
    local clear=WithoutOutlineRenderer(flags)
    local function write(request)
        local ok,accepted=pcall(obj.SetFont,obj,face,height,request)
        if not ok or secret(accepted) or accepted==false then return end
        local result=ReadFontReceipt(obj)
        if SameFontGeometry(result,face,height) then return result end
    end
    local cleared=write(clear)
    local result
    if cleared and not HasFlag(cleared.flags,"SLUG") and FontThickness(cleared.flags)=="" then
        result=flags==clear and cleared or write(flags)
    end
    if result and not WrongRenderer(result.flags,flags) then
        if preserveShadow and previousShadow then
            SetShadow(obj,previousShadow.offset[1],previousShadow.offset[2],unpack(previousShadow.color))
        end
        RecordOrdinaryProof(obj,face,flags,result)
        return result
    end
    -- Clearing was denied, opaque, or still had the wrong renderer. Restore
    -- the last readable accepted style and its exact shadow if it changed,
    -- even if the second write gave no public readback. Do not claim success.
    local now=ReadFontReceipt(obj)
    if not now or not SameFontGeometry(now,previous.face,previous.height)
        or FlagSignature(now.flags)~=FlagSignature(previous.flags) then
        pcall(obj.SetFont,obj,previous.face,previous.height,previous.flags)
        now=ReadFontReceipt(obj)
    end
    if previousShadow then
        SetShadow(obj,previousShadow.offset[1],previousShadow.offset[2],unpack(previousShadow.color))
    end
    ordinaryVerified[obj]=nil
    ordinaryAttempts[obj]={face=face,height=height,request=signature,
        actual=FlagSignature(now and now.flags or previous.flags)}
    return now
end

-- Used by the shared frame geometry when already-styled text has a sticky
-- renderer but does not otherwise need a new font or size.
function Fonts.RepairOrdinaryFont(obj,face,height,flags,key,native)
    if not ExplicitOrdinary(key,native) or not publicFace(face)
        or secret(height) or type(height)~="number" or height<=0
        or secret(flags) or type(flags)~="string" then return end
    flags=WithoutSlug(flags)
    local before=ReadFontReceipt(obj)
    local actual=SafeConventionalReset(obj,face,height,flags,before,NeedOrdinaryProof(obj,face,height,flags,before),KeepsShadow(key,native))
    if actual then
        Fonts.Shadow(obj,key,native,actual.flags)
        return actual.flags
    end
end

-- Direct consumers may set an actual font asset on a native or custom
-- FontString. A flag rejected despite the private probe must not cause a
-- Lua error: retry the same face/size without Slug only, never change CVars.
function Fonts.ApplyFont(obj, face, height, flags, key, native)
    if not (obj and obj.SetFont and publicFace(face)) or secret(height) or type(height)~="number"
        or height<=0 or secret(flags) or type(flags)~="string" then return false end
    local ordinary=ExplicitOrdinary(key,native)
    if ordinary then flags=WithoutSlug(flags) end
    local before=ordinary and ReadFontReceipt(obj)
    -- Some clients reject Slug on a widget that still has a drop shadow.
    -- Suppress only after a readable shadow receipt can be restored on a
    -- failed write; native/legacy Keep with no explicit effects stays alone.
    local oldShadow,priorReceipt
    if key and HasFlag(flags,"SLUG") then
        local outline,shadow=effect(key,"Outline",native),effect(key,"Shadow",native)
        if outline=="SLUG" or outline=="SLUG,OUTLINE" or outline=="OUTLINE,SLUG" or shadow=="on" or shadow=="subtle" then
            oldShadow=ReadShadow(obj)
            priorReceipt=shadowReceipts[obj]
            if oldShadow then Fonts.Shadow(obj,key,native,flags) end
        end
    end
    local ok, accepted = pcall(obj.SetFont, obj, face, height, flags)
    if (not ok or accepted==false) and HasFlag(flags,"SLUG") then
        -- In combat do not retry a denied operation on a protected owner.
        local blocked=false
        if InCombatLockdown and InCombatLockdown() and obj.IsProtected then
            local read,protected=pcall(obj.IsProtected,obj)
            blocked=not read or secret(protected) or protected==true
        end
        if not blocked then
            flags=WithoutSlug(flags)
            ok,accepted=pcall(obj.SetFont,obj,face,height,flags)
        end
    end
    if not ok or accepted==false then
        if oldShadow then
            SetShadow(obj,oldShadow.offset[1],oldShadow.offset[2],unpack(oldShadow.color))
            shadowReceipts[obj]=priorReceipt
        end
        return false
    end
    local resultFlags=flags
    if key then
        local actual=flags
        if ordinary then
            -- A previously readable Thick can alias as ordinary OUTLINE
            -- even when its visual bit stuck; clear once on that transition.
            local force=before and ((FontThickness(before.flags)=="THICKOUTLINE" and FontThickness(flags)~="THICKOUTLINE")
                or NeedOrdinaryProof(obj,face,height,flags,before))
            local receipt=SafeConventionalReset(obj,face,height,flags,ReadFontReceipt(obj),force,KeepsShadow(key,native))
            actual=receipt and receipt.flags
            resultFlags=actual -- accepted face/height, only actual public renderer flags
        elseif obj.GetFont and HasFlag(flags,"SLUG") then
            local read,_,_,value=pcall(obj.GetFont,obj)
            if read and not secret(value) and type(value)=="string" then actual=value end
        end
        if actual~=nil then Fonts.Shadow(obj,key,native,actual) end
    end
    return true,resultFlags
end

-- Keep WoW's language fallback chain. A standalone SetFont can lose it
-- even when the requested file contains the characters.
local families, familyCount = {}, 0
local function MakeFamily(face, height)
    local members = {}
    for _, alphabet in ipairs({"roman", "russian", "korean", "simplifiedchinese", "traditionalchinese"}) do
        local path = face
        if alphabet ~= "roman" then
            local stock = GameFontNormalSmall:GetFontObjectForAlphabet(alphabet)
            path = stock and stock:GetFont()
            if not path then return end
        end
        members[#members+1] = {alphabet=alphabet, file=path, height=height, flags=Fonts.Flags("meter",nil,false,path)}
    end
    familyCount = familyCount + 1
    return CreateFontFamily(addon .. "Multilingual" .. familyCount, members)
end

function Fonts.Multilingual(text, face, height)
    if CreateFontFamily and GameFontNormalSmall and GameFontNormalSmall.GetFontObjectForAlphabet then
        local key = face .. ":" .. height
        if families[key] == nil then
            local ok, family = pcall(MakeFamily, face, height)
            families[key] = ok and family or false
        end
        local family = families[key]
        if family then
            if text:GetFontObject() ~= family then
                local horizontal, vertical = text:GetJustifyH(), text:GetJustifyV()
                local r,g,b,a = text:GetTextColor()
                text:SetFontObject(family)
                text:SetJustifyH(horizontal)
                text:SetJustifyV(vertical)
                text:SetTextColor(r,g,b,a)
            end
            Fonts.Shadow(text, "meter", false, Fonts.Flags("meter",nil,false,face))
            return
        end
    end
    Fonts.ApplyFont(text, face, height, Fonts.Flags("meter",nil,false,face), "meter")
end

function Fonts.Size(size, key, native)
    local scale = tonumber(effect(key, "Scale", native))
    if not scale then scale = native and 100 or tonumber(active.scale) or 100 end
    return size * math.min(115, math.max(85, scale)) / 100
end

-- Read-only descriptions for the Appearance page, not renderer settings.
-- Observe the actual public template metadata before applying our effects.
-- No guessed default for opaque, unavailable or dynamic font sources.
local originalEffects, observedStyles = {}, setmetatable({}, {__mode="k"})
local function Samples(key)
    local area = originalEffects[key]
    if not area then
        area = { Outline = {}, Shadow = {} }
        originalEffects[key] = area
    end
    return area
end
local function RecordEffect(key, suffix, label, signature)
    local list = Samples(key)[suffix]
    if label then list[signature or label] = label else list.unavailable = true end
end
local function OutlineDescription(flags)
    if secret(flags) or (flags ~= nil and type(flags) ~= "string") then return end
    local slug, thick, outline, mono
    for token in (flags or ""):gmatch("[^,%s]+") do
        token = token:upper()
        if token == "SLUG" then slug = true
        elseif token == "THICKOUTLINE" then thick = true
        elseif token == "OUTLINE" then outline = true
        elseif token == "MONOCHROME" then mono = true
        elseif token == "THICKOUTLINEMONOCHROME" then thick, mono = true, true
        elseif token == "OUTLINEMONOCHROME" then outline, mono = true, true
        elseif token ~= "NONE" then return end
    end
    if slug then
        if mono or thick then return end
        return outline and "Slug + outline" or "Slug"
    end
    if thick then return mono and "Thick + mono" or "Thick outline" end
    if outline then return mono and "Outline + mono" or "Outline" end
    return mono and "Monochrome" or "None"
end
local function ShadowDescription(obj)
    local shadow = ReadShadow(obj)
    if not shadow then return end
    local x,y = unpack(shadow.offset)
    local r,g,b,a = unpack(shadow.color)
    if a <= 0 or (x == 0 and y == 0) then return "None" end
    if r == 0 and g == 0 and b == 0 and x == 1 and y == -1 then
        if math.abs(a - .55) < .001 then return "Subtle" end
        if a == 1 then return "Strong" end
    end
    for _, n in ipairs({x,y,r,g,b,a}) do if n ~= n or math.abs(n) == math.huge then return end end
    return "Original shadow", ("%g:%g:%g:%g:%g:%g"):format(x,y,r,g,b,a)
end
local function ObserveMetadata(key, obj, nativeAlphabet)
    if secret(obj) then
        RecordEffect(key,"Outline")
        RecordEffect(key,"Shadow")
        return
    end
    if not obj then return end
    local ok, outline, shadow, signature = pcall(function()
        if obj.IsForbidden then
            local forbidden = obj:IsForbidden()
            if secret(forbidden) or forbidden then return end
        end
        if nativeAlphabet and obj.GetFontObjectForAlphabet then
            local alphabet = GetLocale and GetLocale() == "ruRU" and "russian" or "roman"
            local member = obj:GetFontObjectForAlphabet(alphabet)
            if secret(member) then return end
            obj = member or obj
        end
        if not obj.GetFont then return end
        local file, size, flags = obj:GetFont()
        if secret(file) or secret(size) or type(file) ~= "string"
            or file == "" or type(size) ~= "number" or size <= 0 or size ~= size then return end
        local treatment = OutlineDescription(flags)
        local shadow, signature = ShadowDescription(obj)
        -- Metadata alone cannot establish whether a pre-existing Slug
        -- renderer actually draws nonzero native shadow settings.
        if HasFlag(flags,"SLUG") and shadow ~= "None" then shadow = nil end
        return treatment, shadow, signature
    end)
    RecordEffect(key, "Outline", ok and outline or nil)
    RecordEffect(key, "Shadow", ok and shadow or nil, ok and signature or nil)
end
local customTemplates = {
    dock={"GameFontHighlightSmall","GameFontNormal","GameFontNormalSmall","GameFontDisableSmall"},
    actions={"NumberFontNormal","NumberFontNormalSmallGray","GameFontHighlightSmallOutline","GameFontHighlightSmall"},
    frames={"GameFontHighlightSmall","GameFontNormalSmall","NumberFontNormalSmall"},
    chat={"GameFontHighlightSmall","GameFontNormalLarge","ChatFontNormal","ChatFontSmall"},
    tips={"GameFontNormal","GameFontHighlightSmall","GameTooltipHeaderText","GameTooltipText","GameTooltipTextSmall"},
    tracker={"GameFontNormal","GameFontHighlightSmall"},
    meter={"GameFontNormal"},
    party={"GameFontHighlightSmall","GameFontDisableSmall"},
    menu={"GameFontNormal","GameFontNormalSmall","GameFontHighlight","GameFontHighlightSmall",
        "GameFontDisableSmall","GameFontNormalLarge"},
}
local function ObserveStyle(key, obj)
    if not customTemplates[key] or secret(obj) or not obj or observedStyles[obj] or InCombatLockdown() then return end
    observedStyles[obj] = true
    -- First pre-style read only. Reused widgets may already contain an
    -- explicit preference and must not feed that back into the default.
    ObserveMetadata(key, obj)
end

-- Only inspect font metadata. Names and combat values never determine a font.
function Fonts.Style(obj, key, preserveSize)
    if not (obj and obj.GetFont and obj.SetFont) then return end
    ObserveStyle(key, obj)
    local file, size, flags = obj:GetFont()
    if secret(file) or secret(size) or secret(flags) or not file or not size then return end
    file = ConcreteFile(file)
    if not file then
        if key=="frames" then Fonts.Shadow(obj,key,false,flags) end
        return -- Do not style a font that could not be safely restored.
    end
    local face, height = Fonts.Face(key, file), preserveSize and size or Fonts.Size(size, key)
    local styled = Fonts.Flags(key, flags, false, face)
    local previous
    if key == "chat" and obj.GetShadowOffset and obj.GetShadowColor and obj.SetShadowOffset and obj.SetShadowColor then
        previous = {offset={obj:GetShadowOffset()}, color={obj:GetShadowColor()}}
    end
    if face == file and height == size and styled == (flags or "") and not previous then
        -- Equal OUTLINE metadata may conceal native Thick. Only normalize a
        -- deliberate conventional normal selection, only once, outside combat.
        if not ExplicitOrdinary(key,false) or (InCombatLockdown and InCombatLockdown())
            or not NeedOrdinaryProof(obj,face,height,styled,ReadFontReceipt(obj)) then
            Fonts.Shadow(obj, key, false, styled)
            return
        end
    end
    if Fonts.ApplyFont(obj, face, height, styled, key) then return {file,size,flags or "", shadow=previous} end
end

function Fonts.Restore(obj, original)
    if not original then return end
    shadowReceipts[obj]=nil
    obj:SetFont(unpack(original))
    if original.shadow then
        obj:SetShadowOffset(unpack(original.shadow.offset))
        obj:SetShadowColor(unpack(original.shadow.color))
    end
end

-- Buttons change font objects on hover and disable. Keep our face in every state.
local buttonFonts = {}
function Fonts.Button(group, base)
    local key = (group or "menu") .. base
    if not buttonFonts[key] then
        local font = CreateFont(addon .. "Font" .. key)
        font:SetFontObject(_G[base])
        Fonts.Style(font, group or "menu")
        buttonFonts[key] = font
    end
    return buttonFonts[key]
end

function Fonts.Text(key, parent, ...)
    local text = parent:CreateFontString(...)
    Fonts.Style(text, key)
    return text
end

local native = {
    ui = {"GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge", "GameFontNormalHuge",
        "GameFontHighlight", "GameFontHighlightSmall", "GameFontHighlightLarge", "GameFontDisable",
        "GameFontDisableSmall", "GameFontDisableLarge",
        "SystemFont_Small", "SystemFont_Med1", "SystemFont_Med2", "SystemFont_Large"},
    units = {"TextStatusBarText", "TextStatusBarTextLarge", "PlayerName", "TargetFrameTextureFrameName",
        "FocusFrameTextureFrameName", "PetName"},
    plates = {"SystemFont_NamePlate", "SystemFont_NamePlateFixed", "SystemFont_LargeNamePlate",
        "SystemFont_LargeNamePlateFixed", "SystemFont_NamePlate_Outlined", "SystemFont_NamePlateCastBar"},
    combat = {"CombatTextFont", "CombatTextFontOutline"},
    quests = {"QuestFont", "QuestFont_Large", "QuestFont_Huge", "QuestFont_Super_Huge",
        "QuestFont_Shadow_Small", "QuestFont_Shadow_Huge", "QuestFont_Enormous", "QuestFontNormalSmall",
        "QuestFontHighlight", "QuestFontLeft", "QuestTitleFont", "QuestTitleFontBlackShadow"},
    books = {"MailTextFontNormal", "InvoiceTextFontNormal", "InvoiceTextFontSmall", "ItemTextFontNormal"},
    zone = {"ZoneTextFont", "SubZoneTextFont", "PVPInfoTextFont"},
    nativeTips = {"GameTooltipHeader", "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall", "Tooltip_Med", "Tooltip_Small"},
    nativeChat = {"ChatFontNormal", "ChatFontSmall"},
    nativeBars = {"NumberFontNormal", "NumberFontNormalSmall", "NumberFontNormalSmallGray", "NumberFontNormalLarge"},
    world = {},
}
local globals = {ui="STANDARD_TEXT_FONT", plates="NAMEPLATE_FONT", world="UNIT_NAME_FONT", combat="DAMAGE_TEXT_FONT"}

-- Unset native categories inherit the interface preference. An explicit
-- "default" leaves that category alone, even when the parent is customised.
function Fonts.NativeFace(key, prefs)
    prefs = prefs or active
    local id = prefs[key]
    if secret(id) then return end
    if not id or id == "interface" then id = prefs.ui end
    if secret(id) then return end
    if id == "match" then id = prefs.primary or "DockExtended" end
    if not secret(id) and type(id)=="string" then return files[id] end
end

function Fonts.Owner(key)
    if (key=="world" or key=="combat") and loaded("FontManager") then return "FontManager" end
    if key == "plates" and Fonts.NameplateFontOwner then return Fonts.NameplateFontOwner() end
    if key == "combat" and loaded("PlateSCT") then return "PlateSCT" end
    if key == "nativeChat" and loaded("Chattynator") then return "Chattynator" end
    if key == "objective" then
        local kind = Dock.QuestRoutes.Tracker()
        if kind ~= "native" then return Dock.QuestRoutes.labels[kind] end
    end
    if key == "units" and loaded("BetterBlizzFrames") then
        local db = BetterBlizzFramesDB
        if Dock.IsReadableTable(db) and (db.changeUnitFrameFont or db.changeUnitFrameValueFont or db.changeAllFontsIngame) then
            return "BetterBlizzFrames"
        end
    end
end

-- Snapshot native originals before Start changes shared templates. Custom
-- defaults use those templates as they stand after native settings are applied.
local capturedNative, capturedCustom
local function CaptureNativeEffects()
    if capturedNative then return end
    capturedNative = true
    for key, objects in pairs(native) do
        if key ~= "world" and key ~= "combat" then
            local ok, owner = pcall(Fonts.Owner, key)
            if ok and not secret(owner) and owner == nil then
                for _, name in ipairs(objects) do ObserveMetadata(key, _G[name], true) end
                if key == "units" then
                    for _, name in ipairs({"PlayerFrame","TargetFrame","FocusFrame","PetFrame"}) do
                        local frame = _G[name]
                        if secret(frame) then
                            RecordEffect(key,"Outline")
                            RecordEffect(key,"Shadow")
                        elseif frame then
                            local read, obj = pcall(function()
                                if frame.IsForbidden then
                                    local forbidden=frame:IsForbidden()
                                    if secret(forbidden) or forbidden then error("Unavailable frame") end
                                end
                                return frame.name or frame.Name
                            end)
                            if read then
                                ObserveMetadata(key, obj, true)
                            else
                                RecordEffect(key,"Outline")
                                RecordEffect(key,"Shadow")
                            end
                        end
                    end
                end
            end
        end
    end
    local ok, owner = pcall(Fonts.Owner, "objective")
    if ok and not secret(owner) and owner == nil then
        ObserveMetadata("objective", ObjectiveTrackerLineFont, true)
        ObserveMetadata("objective", ObjectiveTrackerHeaderFont, true)
        for n = 8, 28 do ObserveMetadata("objective", _G["ObjectiveTrackerFont"..n], true) end
    end
end
local function CaptureCustomEffects()
    if capturedCustom then return end
    capturedCustom = true
    for key, names in pairs(customTemplates) do
        for _, name in ipairs(names) do ObserveMetadata(key, _G[name]) end
    end
    -- These originals are explicitly supplied by the actual renderers, not
    -- assumptions about Blizzard fonts. Meter labels pass nil original flags;
    -- Nameplate readouts use normal outline, frame captions/extras strong shadow.
    RecordEffect("meter", "Outline", "None")
    RecordEffect("frames", "Outline", "Outline")
    RecordEffect("frames", "Shadow", "Strong")
end

function Fonts.DefaultEffect(key, suffix)
    if suffix ~= "Outline" and suffix ~= "Shadow" then return end
    local seen, unavailable, varies = {}, false, false
    local function include(area)
        local list = originalEffects[area] and originalEffects[area][suffix]
        if list then
            for signature, label in pairs(list) do
                if signature == "unavailable" then unavailable = true else seen[signature] = label end
            end
        else
            unavailable = true
        end
        -- Managed chat/feed and tooltip-card lines can copy different real
        -- source fonts. Never promise a uniform default from a single template.
        if area == "chat" or area == "tips" then varies = true end
    end
    if key == "primary" then
        for area in pairs(customTemplates) do include(area) end
    else
        include(key)
    end
    local count, first = 0
    for _, label in pairs(seen) do count, first = count + 1, label end
    if count > 1 then return "Mixed" end
    if varies then return "Varies" end
    if unavailable then return "Unavailable" end
    return first or "Unavailable"
end

local function ApplyNative(obj, face, key)
    if not (obj and obj.GetFont and obj.SetFont) then return end
    -- Preserve the other alphabets on Blizzard font families.
    if obj.GetFontObjectForAlphabet then
        local alphabet = GetLocale and GetLocale() == "ruRU" and "russian" or "roman"
        obj = obj:GetFontObjectForAlphabet(alphabet) or obj
    end
    local _, size, flags = obj:GetFont()
    if secret(size) or secret(flags) or not size then return end
    if key == "combat" then return obj:SetFont(face, size, flags or "") end
    Fonts.ApplyFont(obj, face, Fonts.Size(size, key, true), Fonts.Flags(key, flags, true, face), key, true)
end

-- File discovery is independent of rendering and of LibSharedMedia.
-- Never let an uninitialised FontString reject a known asset for every widget.
local function Discover(silent)
    local missing = {}
    local check = C_UIFileAsset and C_UIFileAsset.IsKnownFile
    for _, font in ipairs(Fonts.list) do
        local path = dir .. font[1] .. ".ttf"
        local known = true
        if check then
            local ok, result = pcall(check, path)
            if ok and not secret(result) and result == false then known = false end
        end
        if known then
            files[font[1]] = path
        else
            files[font[1]] = nil
            missing[#missing+1] = font[2]
        end
    end
    if not silent and #missing > 0 then print(addon .. " missing font files: " .. table.concat(missing, ", ")) end
end

local function ShareFonts()
    if active.share == false then return end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not media then return end
    for _, font in ipairs(Fonts.list) do
        local path = files[font[1]]
        if path then
            local mask = media.LOCALE_BIT_western
            if font[1] ~= "Cabin" and mask and media.LOCALE_BIT_ruRU then mask = mask + media.LOCALE_BIT_ruRU end
            local ok = pcall(media.Register, media, "font", font[2] .. " (" .. addon .. ")", path, mask)
            if not ok then print(addon .. " could not share " .. font[2]) end
        end
    end
end

-- Report the font on the actual widget without reading any player or chat text.
local function CurrentFile(obj)
    if not obj or not obj.GetFont then return end
    local ok, path = pcall(obj.GetFont, obj)
    if ok and not secret(path) and type(path) == "string" then return path end
end

local function Filename(path)
    return path and path:match("[^/\\]+$") or "unavailable"
end

function Fonts.Diagnose(report, settings)
    if InCombatLockdown() then report("Check fonts outside combat.") return end
    local function inspect(label, key, obj)
        local id = active[key]
        if not id or id == "match" then id = active.primary or "DockExtended" end
        local requested = id == "default" and "game" or (files[id] and id or id .. " (missing)")
        report(label .. " requested " .. requested .. ", actual " .. Filename(CurrentFile(obj)))
    end
    inspect("Dock", "dock", Dock.Player.portrait and Dock.Player.portrait.label)
    inspect("Menu", "menu", buttonFonts.menuGameFontHighlightSmall)
    inspect("ChatFrame1", "chat", ChatFrame1)
    inspect("Meter", "meter", Dock.MeterSizing:NameLabel())
    Dock.ActionButtons:InspectFonts(Dock.Layout.GetFloatingSource(settings, "offense"), "Offensive", inspect)
    Dock.ActionButtons:InspectFonts(Dock.Layout.GetFloatingSource(settings, "healing"), "Support", inspect)
end

-- The client may return a font object name (e.g. GameFontWhite)
-- instead of a file. Follow these aliases before handing anything to SetFont.
ResolveGameFile = function(value)
    local seen = {}
    for _ = 1, 12 do
        if value == nil or secret(value) then return end
        local kind = type(value)
        if kind ~= "string" and kind ~= "table" and kind ~= "userdata" then return end
        if seen[value] then return end
        seen[value] = true
        if kind == "string" then
            local ext = value:lower():match("%.([%a%d]+)$")
            if ext == "ttf" or ext == "otf" or ext == "ttc" or ext == "fon" then
                local check = C_UIFileAsset and C_UIFileAsset.IsKnownFile
                if check then
                    local ok, known = pcall(check, value)
                    if ok and not secret(known) and known == false then return end
                end
                return value
            end
            value = _G[value]
        else
            local path = CurrentFile(value)
            if not path and value.GetFontObjectForAlphabet then
                local ok, font = pcall(value.GetFontObjectForAlphabet, value, "roman")
                if ok and not secret(font) then path = font end
            end
            value = path
        end
    end
end

-- Early, narrow experiment for engine-owned world text only. SavedVariables
-- are readable at our own ADDON_LOADED; the normal login pass remains the
-- authority for all widget fonts, active preferences and profile handling.
local earlyWorldWrites = {}
local function PossiblyEnabled(name)
    if loaded(name) then return true end
    local get=C_AddOns and C_AddOns.GetAddOnEnableState
    if get then
        local ok,state=pcall(get,name)
        if ok then
            if secret(state) then return true end
            if type(state)=="number" then return state~=0 end
        end
    end
    -- If an installed competitor's enable state is unreadable, defer to the
    -- ordinary login pass rather than pollute its captured native originals.
    local info=C_AddOns and C_AddOns.GetAddOnInfo
    if not info then return true end
    local ok,installed=pcall(info,name)
    if ok then return secret(installed) or type(installed)=="string" end
    -- A lookup by absent name can fail rather than return nil. Prove absence
    -- using the installed list when available; an unreadable list is not proof.
    local countFn=C_AddOns.GetNumAddOns
    if not countFn then return true end
    local counted,count=pcall(countFn)
    if not counted or secret(count) or type(count)~="number" or count<0 or count%1~=0 then return true end
    for i=1,count do
        local read,actual=pcall(info,i)
        if not read or not publicFace(actual) or actual==name then return true end
    end
    return false
end

-- GameFontStyles.xml also initializes a separate alphabet-specific Roman
-- name face. Try that existing global only on a supported Roman locale.
-- Do not add a missing global or replace any other alphabet's face.
local romanLocales={enUS=true,enGB=true,deDE=true,esES=true,esMX=true,frFR=true,itIT=true,ptBR=true,ptPT=true}
local romanNameFont="UNIT_NAME_FONT_ROMAN"
local function RomanWorldLocale()
    if not GetLocale then return false end
    local ok,locale=pcall(GetLocale)
    return ok and not secret(locale) and type(locale)=="string" and romanLocales[locale]==true
end
-- Experimental shared world-text renderer treatment, independent of Primary
-- and WoW interface effects. These are the two documented Roman world font
-- family members and their two known Blizzard combat-text child fonts.
-- Changing their accepted metadata is NOT proof the engine uses it for names.
local worldEffectNames={"SystemFont_World","SystemFont_World_ThickOutline","CombatTextFont","CombatTextFontOutline"}
local worldReceipts={}
local worldOutline, worldShadow
local WorldRead, WorldMember
local function WorldModes(prefs)
    local outline,shadow=prefs.worldTextOutline,prefs.worldTextShadow
    if secret(outline) or type(outline)~="string" then outline=nil end
    if secret(shadow) or type(shadow)~="string" then shadow=nil end
    outline=Fonts.FramePreference("worldTextOutline",outline)
    shadow=Fonts.FramePreference("worldTextShadow",shadow)
    if outline~="none" and outline~="OUTLINE" and outline~="THICKOUTLINE"
        and outline~="SLUG" and outline~="SLUG,OUTLINE" then outline=nil end
    if shadow~="off" and shadow~="subtle" and shadow~="on" then shadow=nil end
    return outline,shadow
end

function Fonts.WorldTextEffectsAvailable()
    if not RomanWorldLocale() then return false,"Experimental effects support Roman locales only." end
    if Fonts.Owner("world") or Fonts.Owner("combat") then return false,"Another addon manages world or combat text." end
    for index,name in ipairs(worldEffectNames) do
        if WorldRead(WorldMember(name,index)) then return true end
    end
    return false,"Native world font objects unavailable."
end

WorldRead=function(obj)
    if secret(obj) or not obj then return end
    local ok,result=pcall(function()
        for _,method in ipairs({"IsForbidden","IsProtected"}) do
            if obj[method] then
                local blocked=obj[method](obj)
                if secret(blocked) or blocked~=false then return end
            end
        end
        local font=ReadFontReceipt(obj)
        local shadow=ReadShadow(obj)
        if font and shadow and obj.SetFont and obj.SetShadowOffset and obj.SetShadowColor
            and ResolveGameFile(font.face) then
            return {font=font,shadow=shadow}
        end
    end)
    if ok then return result end
end
local function SameWorldShadow(a,b)
    if not a or not b then return false end
    for i=1,2 do if math.abs(a.offset[i]-b.offset[i])>.001 then return false end end
    for i=1,4 do if math.abs(a.color[i]-b.color[i])>.001 then return false end end
    return true
end
local function SameWorldReceipt(a,b)
    return a and b and SameFontGeometry(a.font,b.font.face,b.font.height)
        and FlagSignature(a.font.flags)==FlagSignature(b.font.flags) and SameWorldShadow(a.shadow,b.shadow)
end
local function WorldSetShadow(obj,shadow)
    SetShadow(obj,shadow.offset[1],shadow.offset[2],unpack(shadow.color))
    return SameWorldShadow(ReadShadow(obj),shadow)
end
local function WorldFontMatches(actual,font,flags)
    if not SameFontGeometry(actual,font.face,font.height) then return false end
    local got,want=FontThickness(actual.flags),FontThickness(flags)
    return HasFlag(actual.flags,"SLUG")==HasFlag(flags,"SLUG")
        and (got==want or (want=="THICKOUTLINE" and got=="OUTLINE"))
        and FlagSignature(WithoutOutlineRenderer(actual.flags))==FlagSignature(WithoutOutlineRenderer(flags))
end
local function WorldSetFont(obj,font,flags)
    local ok,accepted=pcall(obj.SetFont,obj,font.face,font.height,flags)
    if not ok or secret(accepted) or accepted==false then return end
    local actual=ReadFontReceipt(obj)
    if WorldFontMatches(actual,font,flags) then return actual end
end
local function WorldRestore(obj,before,current,failed)
    -- On an owned failed write restore the pre-attempt geometry too; normal
    -- relinquish changes treatment only, keeping the selected face/size.
    local font=not failed and current and current.font or before.font
    if not current or not SameFontGeometry(current.font,font.face,font.height)
        or FlagSignature(current.font.flags)~=FlagSignature(before.font.flags) then
        pcall(obj.SetFont,obj,font.face,font.height,before.font.flags)
    end
    WorldSetShadow(obj,before.shadow)
end
local function RestoreWorldEffects()
    if InCombatLockdown() then return end
    -- Check all receipts before restoring a parent which can change an
    -- inherited child. Yield to genuinely newer/opaque external changes.
    local restore={}
    for _,receipt in ipairs(worldReceipts) do
        local now=WorldRead(receipt.obj)
        if SameWorldReceipt(now,receipt.after) then restore[#restore+1]={receipt,now} end
    end
    for _,item in ipairs(restore) do WorldRestore(item[1].obj,item[1].before,item[2]) end
    worldReceipts={}
    worldOutline,worldShadow=nil,nil
end
WorldMember=function(name,index)
    local family=_G[name]
    if secret(family) or not family then return end
    local ok,obj=pcall(function()
        if family.GetFontObjectForAlphabet then return family:GetFontObjectForAlphabet("roman") end
        -- These two known children are plain Font objects on some clients.
        if index>2 then return family end
    end)
    if ok and not secret(obj) then return obj end
end
local function WorldRequestedFlags(original,outline)
    if not outline then return original end
    local neutral=WithoutOutlineRenderer(original)
    local parts={}
    local slug=outline=="SLUG" or outline=="SLUG,OUTLINE"
    for flag in neutral:gmatch("[^,%s]+") do
        if flag:upper()~="NONE" and (not slug or flag:upper()~="MONOCHROME") then parts[#parts+1]=flag end
    end
    if slug then parts[#parts+1]="SLUG" end
    if outline=="OUTLINE" or outline=="SLUG,OUTLINE" then parts[#parts+1]="OUTLINE"
    elseif outline=="THICKOUTLINE" then parts[#parts+1]="THICKOUTLINE" end
    return table.concat(parts,",")
end
local function WorldRequestedShadow(previous,flags,shadow,outline)
    if (HasFlag(flags,"SLUG") and (outline or shadow)) or shadow=="off" then
        return {offset={0,0},color={0,0,0,0}}
    elseif shadow=="on" or shadow=="subtle" then
        return {offset={1,-1},color={0,0,0,shadow=="subtle" and .55 or 1}}
    end
    return previous
end
local function WorldApplyOne(obj,before,outline,shadow,proof)
    local flags=WorldRequestedFlags(before.font.flags,outline)
    local desiredShadow=WorldRequestedShadow(before.shadow,flags,shadow,outline)
    local matches=FlagSignature(before.font.flags)==FlagSignature(flags)
    -- Previous confirmed receipt avoids needless login resets. Otherwise
    -- clear the known style bits once to avoid sticky Thick/Slug metadata.
    local confirmed=proof and FlagSignature(proof.after.font.flags)==FlagSignature(before.font.flags)
    if confirmed and WorldFontMatches(before.font,before.font,flags) then matches=true end
    local function fail()
        WorldRestore(obj,before,WorldRead(obj),true)
    end
    if outline and (not matches or (outline=="OUTLINE" and not confirmed)) then
        if HasFlag(flags,"SLUG") and not WorldSetShadow(obj,desiredShadow) then fail() return end
        local neutral=WithoutOutlineRenderer(flags)
        if not WorldSetFont(obj,before.font,neutral) then fail() return end
        if FlagSignature(neutral)~=FlagSignature(flags) and not WorldSetFont(obj,before.font,flags) then fail() return end
    end
    if not WorldSetShadow(obj,desiredShadow) then fail() return end
    local after=WorldRead(obj)
    if not after or not WorldFontMatches(after.font,before.font,flags)
        or not SameWorldShadow(after.shadow,desiredShadow) then fail() return end
    return after
end
local function ReconcileWorldEffects(prefs)
    local outline,shadow=WorldModes(prefs)
    if (outline~=worldOutline or shadow~=worldShadow or not Fonts.WorldTextEffectsAvailable()) and #worldReceipts>0 then
        RestoreWorldEffects()
    end
end
local function ApplyWorldEffects(prefs)
    if InCombatLockdown() or not Fonts.WorldTextEffectsAvailable() then return end
    local outline,shadow=WorldModes(prefs)
    if not outline and not shadow then return end
    local old={}
    for _,receipt in ipairs(worldReceipts) do old[receipt.obj]=receipt end
    local seen,objects={},{}
    -- Capture originals before touching any family which could update a child.
    for index,name in ipairs(worldEffectNames) do
        local obj=WorldMember(name,index)
        if obj and not seen[obj] then
            seen[obj]=true
            local before=WorldRead(obj)
            if before then objects[#objects+1]={obj=obj,before=before} end
        end
    end
    local receipts={}
    for _,item in ipairs(objects) do
        local obj=item.obj
        local before=WorldRead(obj)
        local prior=old[obj]
        if before then
            local after=WorldApplyOne(obj,before,outline,shadow,prior)
            if not after then
                -- A family might already have updated an inherited child.
                -- Keep a receipt of that verified inherited change even if
                -- the child's independent cosmetic setter was denied.
                local observed=WorldRead(obj)
                if observed and not SameWorldReceipt(observed,item.before) then after=observed end
            end
            if after then receipts[#receipts+1]={obj=obj,before=prior and prior.before or item.before,after=after}
            elseif prior and SameWorldReceipt(WorldRead(obj),prior.after) then receipts[#receipts+1]=prior end
        end
    end
    worldReceipts=receipts
    worldOutline,worldShadow=outline,shadow
end

local function PrepareWorldGlobal(key,name,face)
    local original=_G[name]
    if not earlyWorldWrites[name] and publicFace(original) and ResolveGameFile(original)
        and publicFace(face) and original~=face then
        earlyWorldWrites[name]={key=key,original=original,written=face}
        _G[name]=face
    end
end

function Fonts.PrepareWorldFonts(profile)
    if InCombatLockdown() or not Dock.IsReadableTable(profile)
        or not Dock.IsReadableTable(profile.fonts) then return end
    -- Do not race another enabled font manager or the release addon if this
    -- is the Test build. The latter deliberately goes inactive on login.
    if PossiblyEnabled("FontManager")
        or (addon=="Forever".."DockTest" and PossiblyEnabled("Forever".."Dock")) then return end
    Discover(true)
    for _,key in ipairs({"world","combat"}) do
        if not Fonts.Owner(key) and (key~="combat" or not PossiblyEnabled("PlateSCT")) then
            local face=Fonts.NativeFace(key,profile.fonts)
            PrepareWorldGlobal(key,globals[key],face)
            if key=="world" and RomanWorldLocale() then PrepareWorldGlobal(key,romanNameFont,face) end
        end
    end
    if not PossiblyEnabled("PlateSCT") then ApplyWorldEffects(profile.fonts) end
end

-- Undo only our own unchanged assignment, never a newer external write.
function Fonts.CancelWorldPreparation()
    RestoreWorldEffects()
    for name,receipt in pairs(earlyWorldWrites) do
        local value=_G[name]
        if not secret(value) and value==receipt.written then _G[name]=receipt.original end
        earlyWorldWrites[name]=nil
    end
end

-- The Test packager adds a release-addon guard in Core. Clean up before
-- that guard can make the Test addon inactive. Keep both names split so
-- its namespace rewrite does not rewrite this cross-addon ownership check.
function Fonts.CancelBlockedTestPreparation()
    if addon=="Forever".."DockTest" and loaded("Forever".."Dock") then Fonts.CancelWorldPreparation() end
end

-- Capture the original faces before applying any interface overrides.
local function CaptureGameFonts()
    gameFiles.primary = ResolveGameFile(STANDARD_TEXT_FONT) or ResolveGameFile(GameFontNormal)
        or ResolveGameFile(GameFontHighlight)
    for key, objects in pairs(native) do
        local value=globals[key] and _G[globals[key]]
        local receipt=globals[key] and earlyWorldWrites[globals[key]]
        if receipt and not secret(value) and value==receipt.written then value=receipt.original end
        local path = ResolveGameFile(value)
        if not path then
            for _, name in ipairs(objects) do
                path = ResolveGameFile(_G[name])
                if path then break end
            end
        end
        gameFiles[key] = path
    end
    gameFiles.objective = ResolveGameFile(ObjectiveTrackerLineFont)
end

function Fonts.GameChoice(key)
    local path = gameFiles[key] or gameFiles.primary
    if not path then return nil, "Game (native font)" end
    local name = Filename(path):gsub("%.[^%.]+$", "")
    local names = {FRIZQT__="Friz Quadrata", ARIALN="Arial Narrow", MORPHEUS="Morpheus", SKURRI="Skurri"}
    return path, "Game (" .. (names[name:upper()] or name) .. ")"
end

function Fonts.Start(settings)
    CaptureGameFonts()
    if not InCombatLockdown() then CaptureNativeEffects() end
    active = Dock.CopyPreferences(settings.fonts or {})
    Discover()
    ShareFonts()
    if InCombatLockdown() then Fonts.CancelWorldPreparation() return end
    ReconcileWorldEffects(active)
    -- Reconcile early engine assignments with the final preferences and
    -- owner state. Leave foreign writes alone if our early choice is stale.
    for name,receipt in pairs(earlyWorldWrites) do
        if Fonts.NativeFace(receipt.key)~=receipt.written or Fonts.Owner(receipt.key)
            or (name==romanNameFont and not RomanWorldLocale()) then
            local value=_G[name]
            if not secret(value) and value==receipt.written then _G[name]=receipt.original end
        end
        earlyWorldWrites[name]=nil
    end
    for key, objects in pairs(native) do
        local face = Fonts.NativeFace(key)
        if key~="plates" and face and not Fonts.Owner(key) then
            if globals[key] and _G[globals[key]] then _G[globals[key]] = face end
            if key=="world" and RomanWorldLocale() then
                local original=_G[romanNameFont]
                if publicFace(original) and ResolveGameFile(original) then _G[romanNameFont]=face end
            end
            if key == "units" then
                for _, unit in ipairs({"PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame"}) do
                    local frame = _G[unit]
                    if frame then pcall(ApplyNative, frame.name or frame.Name, face, key) end
                end
            end
            for _, name in ipairs(objects) do
                local ok = pcall(ApplyNative, _G[name], face, key)
                if not ok then print(addon .. " skipped font for " .. name) end
            end
        end
    end
    -- The ordinary combat face application can reset its child metadata.
    -- Reassert our explicit experimental treatment once, preserving its face.
    ApplyWorldEffects(active)
    CaptureCustomEffects()
end

-- Blizzard's own Accessibility setting uses WorldTextMinSize as a
-- *minimum* character-name size, 0..64 in steps of 2. It is not a
-- profile font-size percentage. Only deliberate user controls call Set.
local worldNameSizeCVar="WorldTextMinSize"
local function NameSizeNumber(value)
    if secret(value) or (type(value)~="number" and type(value)~="string") then return end
    local n=tonumber(value)
    if n and n==n and n~=math.huge and n~=-math.huge then return n end
end
local function ValidNameSize(value)
    return value and value>=0 and value<=64 and value%2==0
end
function Fonts.WorldNameSize()
    if not (C_CVar and C_CVar.GetCVar) then return nil,nil,false,"Unavailable in this client." end
    local ok,raw=pcall(C_CVar.GetCVar,worldNameSizeCVar)
    local current=ok and NameSizeNumber(raw) or nil
    if current==nil then return nil,nil,false,"Unavailable in this client." end
    local info=C_CVar.GetCVarInfo
    if not info then return current,nil,false,"Native write capability unavailable." end
    local read,value,default,_,_,locked,secure,readonly=pcall(info,worldNameSizeCVar)
    local initial=read and NameSizeNumber(default) or nil
    if not ValidNameSize(initial) then initial=nil end
    if not read or NameSizeNumber(value)~=current or secret(locked) or secret(secure) or secret(readonly)
        or locked~=false or secure~=false or readonly~=false or not C_CVar.SetCVar then
        return current,initial,false,"Native setting is not writable."
    end
    if C_Glue and C_Glue.IsOnGlueScreen then
        local checked,onGlue=pcall(C_Glue.IsOnGlueScreen)
        if not checked or secret(onGlue) or onGlue~=false then
            return current,initial,false,"Available only in game."
        end
    end
    if InCombatLockdown() then return current,initial,false,"Change outside combat." end
    return current,initial,true
end

function Fonts.SetWorldNameSize(value)
    if secret(value) or type(value)~="number" or not ValidNameSize(NameSizeNumber(value)) then
        return false,"Invalid minimum name size."
    end
    local current,_,writable,reason=Fonts.WorldNameSize()
    if not writable then return false,reason end
    if current==value then return true end
    local ok,result=pcall(C_CVar.SetCVar,worldNameSizeCVar,tostring(value))
    local read,actual=pcall(C_CVar.GetCVar,worldNameSizeCVar)
    if not ok or secret(result) or result~=true or not read or NameSizeNumber(actual)~=value then
        return false,"The game did not accept the requested size."
    end
    return true
end

-- Per-instance nameplate font ownership. Shared Roman NAME font families can
-- supply the selected face, including where protected plates inherit them.
-- The NAMEPLATE_FONT global, native anchors and data remain untouched.
local plateFontReceipts=setmetatable({}, {__mode="k"})
local plateFontFrames=setmetatable({}, {__mode="k"})
local pendingPlateFontRestore=setmetatable({}, {__mode="k"})
local function PlateFontAllowed(obj)
    if secret(obj) or not obj then return false end
    local ok,allowed=pcall(function()
        if not obj.IsForbidden then return false end
        local denied=obj:IsForbidden()
        return not secret(denied) and not denied
    end)
    return ok and allowed==true
end
local function PlateFontFrameAllowed(frame)
    if not PlateFontAllowed(frame) then return false end
    local ok,plate=pcall(function()
        if frame.GetNamePlateFrame then return frame:GetNamePlateFrame() end
    end)
    if not ok or secret(plate) then return false end
    return not plate or PlateFontAllowed(plate)
end
local function PlateRead(obj)
    if not PlateFontAllowed(obj) then return end
    local ok,receipt=pcall(function()
        local font=ReadFontReceipt(obj)
        if not font or not obj.SetFont then return end
        local family
        if obj.GetFontObject then
            local value=obj:GetFontObject()
            if not secret(value) and value and (type(value)=="table" or type(value)=="userdata") then family=value end
        end
        return {font=font,shadow=ReadShadow(obj),family=family}
    end)
    if ok then return receipt end
end
local function SamePlateFont(a,b)
    return a and b and SameFontGeometry(a,b.face,b.height)
        and FlagSignature(a.flags)==FlagSignature(b.flags)
end
-- Shared supported name-font members, independent of zone or combat state.
-- Only the face is styled. Native size, flags and shadows are preserved;
-- further cosmetics are handled by the ordinary accessible-plate renderer.
-- No forbidden plate/frame, font global assignment, CVars or level/cast family.
do
    local T={}
    Fonts.SharedNameplateFace=T
    local names={"SystemFont_NamePlate","SystemFont_NamePlate_Outlined","SystemFont_NamePlateFixed",
        "SystemFont_LargeNamePlate","SystemFont_LargeNamePlateFixed"}
    local records,lookup={},{}
    local running,events,watching=false,nil,false
    local function locked()
        if type(InCombatLockdown)~="function" then return true end
        local ok,v=pcall(InCombatLockdown)
        return not ok or secret(v) or (v~=nil and v~=false)
    end
    local function checked(obj)
        if secret(obj) or not obj then return end
        for _,key in ipairs({"IsForbidden","IsProtected"}) do
            if obj[key] then
                local block=obj[key](obj)
                if secret(block) or block then return end
            end
        end
        return obj
    end
    local function member(name)
        local family=checked(_G[name]);if not family then return end
        local obj=family
        -- Edit only the Roman member, never flatten Blizzard's alphabet fallback.
        if family.GetFontObjectForAlphabet then obj=checked(family:GetFontObjectForAlphabet("roman")) end
        if obj and obj.GetFont and obj.SetFont then return obj,family end
    end
    local function snapshot(obj)
        local ok,access=pcall(checked,obj)
        if not ok or not access then return end
        local f=ReadFontReceipt(obj)
        if f then return {font=f,shadow=ReadShadow(obj)} end
    end
    local function setfont(obj,want)
        local ok,v=pcall(obj.SetFont,obj,want.face,want.height,want.flags)
        return ok and not secret(v) and v~=false
    end
    -- Data at the two instances of a label can differ independently; don't
    -- adopt a later addon's edit or overwrite it during restoration.
    local function change(obj,r,p,now,want,eq,set,read)
        if not now or not r.base[p] then return not want and not r[p] and not r.pendingShadow end
        local claimed=r[p]
        if claimed and not eq(now,claimed) then
            r[p]=nil;r["yield"..p]=true
        end
        if r["yield"..p] then return not want end
        -- Once the family is restored, remove ONLY our own receipt.
        local target=want or (r[p] and r.base[p])
        if not target then return true end
        if eq(now,target) then
            if eq(now,r.base[p]) then r[p]=nil end
            return true
        end
        local accepted=set(obj,target)
        local actual=read(obj)
        if not actual then
            r.pendingShadow={attempt=target,prior=now,base=r.base[p]}
            return false
        end
        if not eq(actual,now) then r[p]=actual end
        if accepted and actual and eq(actual,target) then
            r[p]=not eq(actual,r.base[p]) and actual or nil
            return true
        end
        -- Denied or normalized unpredictably: undo this attempt when
        -- readable, retaining a receipt for event-driven restoration retry.
        if actual and not eq(actual,now) then
            set(obj,now);local back=read(obj)
            if back then r[p]=not eq(back,r.base[p]) and back or nil
            else r.pendingShadow={attempt=actual,prior=now,base=r.base[p]} end
        end
        return false
    end
    local parts={"face","height","flags"}
    local function eqpart(key,a,b)
        if key=="face" then return SameAsset(a,b) end
        if key=="height" then return math.abs(a-b)<.01 end
        return FlagSignature(a)==FlagSignature(b)
    end
    -- SetFont is one native call, but face, height and flags each have
    -- separate owners. Merge with CURRENT unowned fields even on release.
    local function changefont(obj,r,now,face)
        local own=r.parts or {};r.parts=own
        local yield=r.yieldParts or {};r.yieldParts=yield
        local pending=r.pendingFont
        if pending then
            -- A native setter may mutate before readback becomes unavailable.
            -- The attempted value alone is NOT ownership. Verify it field by
            -- field on recovery, leaving any novel external value alone.
            for _,k in ipairs(parts) do
                if eqpart(k,now[k],pending.attempt[k]) then
                    own[k]=not eqpart(k,now[k],pending.base[k]) and {before=pending.base[k],after=now[k]} or nil
                elseif not eqpart(k,now[k],pending.prior[k]) then
                    own[k]=nil;yield[k]=true
                end
            end
            r.pendingFont=nil
        end
        local ask={face=publicFace(face)}
        local base,target={},{}
        local partial=false
        for _,k in ipairs(parts) do
            if own[k] and not eqpart(k,now[k],own[k].after) then own[k]=nil;yield[k]=true end
            if not ask[k] then yield[k]=nil end
            if yield[k] then partial=true end
            base[k]=own[k] and own[k].before or now[k]
            target[k]=base[k]
        end
        if ask.face and not yield.face then target.face=face end
        local actual=now
        local success=true
        if not SamePlateFont(now,target) then
            local accepted=setfont(obj,target)
            actual=ReadFontReceipt(obj)
            success=accepted and actual and SamePlateFont(actual,target)
            local attempted=target
            if not success and actual and not SamePlateFont(actual,now) then
                attempted=actual
                setfont(obj,now);actual=ReadFontReceipt(obj)
            end
            if not actual then
                r.pendingFont={attempt=attempted,prior=now,base=base}
                r.font=true
                return false
            end
        end
        if actual then
            for _,k in ipairs(parts) do
                if eqpart(k,actual[k],base[k]) then own[k]=nil
                else own[k]={before=base[k],after=actual[k]} end
            end
        end
        r.font=next(own)~=nil
        return success and not partial
    end
    function T:Baseline(value)
        local r=value.family and lookup[value.family]
        if not r then return value end
        local f
        if r.font then
            local b=value.font
            f={face=b.face,height=b.height,flags=b.flags}
            for k,claim in pairs(r.parts) do
                if eqpart(k,b[k],claim.after) then f[k]=claim.before end
            end
        end
        local s=r.shadow and SameWorldShadow(value.shadow,r.shadow) and r.base.shadow
        if f or s then return {font=f or value.font,shadow=s or value.shadow,family=value.family} end
        return value
    end
    local function unwatch()
        if watching then events:UnregisterAllEvents();watching=false end
    end
    function T:Sync()
        if not (running or next(records)) then unwatch();return end
        if not watching then
            if not events then
                events=CreateFrame("Frame")
                events:SetScript("OnEvent",function() T:Sync() end)
            end
            for _,e in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","PLAYER_REGEN_ENABLED","ADDON_LOADED"}) do events:RegisterEvent(e) end
            watching=true
        end
        if locked() then return end
        local owner=Fonts.NameplateFontOwner() or (Dock.Nameplates and Dock.Nameplates:Owner())
        local face=running and not owner and RomanWorldLocale() and Fonts.NativeFace("plates") or nil
        local targets={}
        if publicFace(face) then
            -- Some global names alias the same object. Resolve their actual
            -- Roman members before writing once per supported object.
            for _,name in ipairs(names) do
                local ok,obj,family=pcall(member,name)
                if ok and obj then
                    local r=records[obj]
                    if not r then
                        local base=snapshot(obj)
                        if base then r={base=base};records[obj]=r end
                    end
                    if r then targets[obj]=true;lookup[family]=r;lookup[obj]=r;lookup[name]=r end
                end
            end
        end
        for obj,r in pairs(records) do
            local v=snapshot(obj)
            local eligible=targets[obj]
            -- Require public native metadata before altering this shared
            -- object; if a font setter ever changes its shadow as a side
            -- effect, compare/restore the pre-call shadow immediately.
            if v and v.shadow then
                if r.pendingShadow then
                    local pending=r.pendingShadow
                    if SameWorldShadow(v.shadow,pending.attempt) then
                        r.base.shadow=pending.base
                        r.shadow=not SameWorldShadow(v.shadow,pending.base) and v.shadow or nil
                    elseif not SameWorldShadow(v.shadow,pending.prior) then
                        r.shadow=nil
                    end
                    r.pendingShadow=nil
                end
                -- Preserve an independently changed shadow even when we
                -- later restore the face; don't resurrect a stale tuple.
                if r.shadow and not SameWorldShadow(v.shadow,r.shadow) then r.shadow=nil end
                if not r.shadow then r.base.shadow=v.shadow end
                if not r.font then r.base.font=v.font end
                changefont(obj,r,v.font,eligible and face or nil)
                local now=ReadShadow(obj)
                if now and not SameWorldShadow(now,v.shadow) then
                    r.shadow=now
                end
                change(obj,r,"shadow",now,nil,SameWorldShadow,WorldSetShadow,ReadShadow)
            end
            if not eligible and not r.font and not r.shadow and not r.pendingShadow then records[obj]=nil end
        end
        for key,r in pairs(lookup) do if not r.font and not r.shadow then lookup[key]=nil end end
        if not (running or next(records)) then unwatch() end
    end
    function Fonts.RunSharedNameplateFace(value)
        running=value==true
        -- Legacy Test switches have no role in the permanent behavior.
        -- Drop only that obsolete field; slots, preferences and CVar
        -- restoration receipts remain intact.
        local store=_G[addon.."Profiles"]
        if Dock.IsReadableTable(store) then store.instancePlateFontTests=nil end
        T:Sync()
    end
end

-- Font family references are captured before applying local overrides.
-- Resolve the current Roman member when a family wrapper does not itself
-- expose font metadata (never touch non-Roman alphabet members).
local function PlateFamilyRead(family)
    if secret(family) or not family then return end
    local ok,value=pcall(function()
        local obj=family
        if not obj.GetFont and RomanWorldLocale() and obj.GetFontObjectForAlphabet then
            obj=obj:GetFontObjectForAlphabet("roman")
        end
        if secret(obj) or not obj then return end
        for _,key in ipairs({"IsForbidden","IsProtected"}) do
            if obj[key] then
                local denied=obj[key](obj)
                if secret(denied) or denied then return end
            end
        end
        local font=ReadFontReceipt(obj)
        if font then return {font=font,shadow=ReadShadow(obj),family=family} end
    end)
    if ok then return value end
end
local function CapturePlateInheritance(value)
    local family=PlateFamilyRead(value.family)
    local base=family and Fonts.SharedNameplateFace:Baseline(family)
    value.inherited=base and SamePlateFont(base.font,value.font) or nil
    value.inheritedShadow=base and SameWorldShadow(base.shadow,value.shadow) or nil
end
local function ReadPresentation(obj)
    local ok,values=pcall(function()
        local r,g,b,a=obj:GetTextColor()
        local h,v=obj:GetJustifyH(),obj:GetJustifyV()
        for _,n in ipairs({r,g,b,a}) do if secret(n) or type(n)~="number" then return end end
        if secret(a) or type(a)~="number" or secret(h) or secret(v)
            or type(h)~="string" or type(v)~="string" then return end
        return {r,g,b,a,h,v}
    end)
    if ok then return values end
end
local function RestorePlateOne(obj)
    local old=plateFontReceipts[obj]
    if not old then return true end
    local now=PlateRead(obj)
    if not now then return false end
    local ownsFont=old.after and SamePlateFont(now.font,old.after.font)
    local ownsShadow=old.after and SameWorldShadow(now.shadow,old.after.shadow)
    -- A native SetFontObject may have installed a newer inherited family
    -- with identical font metadata. Distinct known owners take precedence.
    if old.after and now.family and old.after.family and now.family~=old.after.family then
        ownsFont=false
    end
    local restored=true
    local joined,familyState
    if ownsFont and not SamePlateFont(now.font,old.before.font) then
        -- Rejoin native font-object inheritance when available. Preserve
        -- color/justify, which belong to the native relation/rank renderer.
        local family=old.before.family
        familyState=PlateFamilyRead(family)
        local underlying=familyState and Fonts.SharedNameplateFace:Baseline(familyState).font
        -- If this label was demonstrably inherited at capture, rejoin its
        -- original family even if an external font owner has since changed
        -- the family's face. Explicit per-string sizes remain independent.
        local rejoin=old.before.inherited or (underlying and SamePlateFont(underlying,old.before.font))
        if rejoin and not familyState then return false end
        local changedFamily=rejoin and underlying and not SamePlateFont(underlying,old.before.font)
        local view=rejoin and obj.SetFontObject and ReadPresentation(obj)
        if view and obj.SetTextColor and obj.SetJustifyH and obj.SetJustifyV then
            local ok,result=pcall(obj.SetFontObject,obj,family)
            joined=ok and not secret(result) and result~=false
            if joined then
                pcall(obj.SetTextColor,obj,view[1],view[2],view[3],view[4])
                pcall(obj.SetJustifyH,obj,view[5]);pcall(obj.SetJustifyV,obj,view[6])
                local read=PlateRead(obj)
                local nativeRead=read and Fonts.SharedNameplateFace:Baseline(read)
                joined=read and read.family==family and (SamePlateFont(read.font,familyState.font)
                    or SamePlateFont(nativeRead.font,old.before.font))
            end
        end
        if not joined then
            -- A failed rejoin must not pin an old explicit face over a
            -- newer external family. Retry when native access is restored.
            if changedFamily then return false end
            local f=old.before.font
            local ok,result=pcall(obj.SetFont,obj,f.face,f.height,f.flags)
            local read=PlateRead(obj)
            restored=ok and not secret(result) and result~=false and read and SamePlateFont(read.font,f)
        end
    end
    if ownsShadow and old.before.shadow then
        local shadow=old.before.shadow
        if joined and old.before.inheritedShadow and familyState.shadow then shadow=familyState.shadow end
        if not SameWorldShadow(ReadShadow(obj),shadow) then
            restored=WorldSetShadow(obj,shadow) and restored
        end
    elseif now.shadow then
        -- Rejoining the family may reset an externally changed shadow.
        -- Preserve that newest value rather than clobber it.
        local current=PlateRead(obj)
        if current and not SameWorldShadow(current.shadow,now.shadow) then
            restored=WorldSetShadow(obj,now.shadow) and restored
        end
    end
    if restored then
        plateFontReceipts[obj]=nil
        shadowReceipts[obj]=nil
        ordinaryAttempts[obj]=nil
        ordinaryVerified[obj]=nil
    end
    return restored
end
local function PlateFontMembers(frame)
    if not PlateFontFrameAllowed(frame) then return end
    local objects,seen={},{}
    local function add(obj)
        if not secret(obj) and obj and not seen[obj] and PlateFontAllowed(obj) then
            seen[obj]=true;objects[#objects+1]=obj
        end
    end
    local function member(parent,key)
        if not PlateFontAllowed(parent) then return end
        local ok,obj=pcall(function() return parent[key] end)
        if ok and not secret(obj) then return obj end
    end
    add(member(frame,"name"))
    local hp=member(member(frame,"HealthBarsContainer"),"healthBar")
    for _,key in ipairs({"Text","LeftText","RightText"}) do add(member(hp,key)) end
    local level=member(frame,"PlayerLevelDiffFrame")
    local levelText=member(level,"playerLevelDiffText")
    add(levelText)
    local cast=member(member(frame,"CastBarsContainer"),"castBar")
    add(member(cast,"Text"));add(member(cast,"CastTargetNameText"))
    return objects,levelText
end
function Fonts.RestoreNameplateFonts(frame)
    local old=plateFontFrames[frame]
    if not old then pendingPlateFontRestore[frame]=nil;return true end
    if not PlateFontFrameAllowed(frame) then pendingPlateFontRestore[frame]=true;return false end
    local done=true
    for obj in pairs(old) do
        if RestorePlateOne(obj) then old[obj]=nil else done=false end
    end
    if done then plateFontFrames[frame]=nil;pendingPlateFontRestore[frame]=nil
    else pendingPlateFontRestore[frame]=true end
    return done
end
function Fonts.HasPendingNameplateFontRestores()
    return next(pendingPlateFontRestore)~=nil
end
function Fonts.RetryNameplateFontRestores()
    for frame in pairs(pendingPlateFontRestore) do pcall(Fonts.RestoreNameplateFonts,frame) end
end
function Fonts.NameplateFontOwner()
    for _,owner in ipairs({"Plater","BetterBlizzPlates","Kui_Nameplates","ThreatPlates","TidyPlates",
        "ElvUI","FontManager","SmartFriendlyNameplates"}) do
        if loaded(owner) then return owner end
    end
end
-- Compact custom level badge: gently raise only the native separate number
-- towards the stock name height. Compute this from original/native metrics
-- before applying the shared plate Scale once; never scale the already-owned
-- result, modify global font objects, or change a native/inline label.
function Fonts.NameplateLevelBaseHeight(height,nameHeight,verticalScale)
    local function num(v) return not secret(v) and type(v)=="number" and v==v and v>0 and v<1000 end
    local function setup(key)
        local ok,v=pcall(function() return NamePlateSetupOptions and NamePlateSetupOptions[key] end)
        if ok and num(v) then return v end
    end
    local vs=num(verticalScale) and verticalScale or setup("verticalScale") or 1
    vs=math.min(5,math.max(.25,vs))
    local name=num(nameHeight) and nameHeight or setup("healthBarFontHeight") or 14*vs
    local original=num(height) and height or 10*vs
    return math.max(original,math.max(11.5*vs,math.min(13*vs,name*.9)))
end
-- All visible plates share one font owner. The nameplate watcher
-- invalidates this lookup on addon loads and settings application.
local plateFontsManaged
function Fonts.InvalidateNameplateFontOwner()
    plateFontsManaged=nil
end
function Fonts.ApplyNameplateFonts(frame,options,healthVisible)
    if plateFontsManaged==nil then plateFontsManaged=Fonts.NameplateFontOwner()~=nil end
    if plateFontsManaged then return Fonts.RestoreNameplateFonts(frame) end
    if pendingPlateFontRestore[frame] and not Fonts.RestoreNameplateFonts(frame) then return false end
    local file=Fonts.NativeFace("plates")
    local outline=effect("plates","Outline",true)
    local shadow=effect("plates","Shadow",true)
    local scale=tonumber(effect("plates","Scale",true)) or 100
    local wantsOutline=outline and outline~="keep" and outline~="inherit"
    local wantsShadow=shadow=="off" or shadow=="subtle" or shadow=="on"
    local general=file or wantsOutline or wantsShadow or scale~=100
    local customLevel=not secret(options) and type(options)=="table"
        and (options.style=="classic" or options.style=="modern")
        and (options.level=="auto" or options.level=="native") and healthVisible~=false
    if not general and not customLevel then return Fonts.RestoreNameplateFonts(frame) end
    local members,levelText=PlateFontMembers(frame)
    if not members then return false end
    local records=plateFontFrames[frame] or {}
    plateFontFrames[frame]=records
    local present={}
    for _,obj in ipairs(members) do
        if general or (customLevel and obj==levelText) then
        present[obj]=true
        local before=PlateRead(obj)
        if before then
            local old=plateFontReceipts[obj]
            -- A newly acquired public string can inherit a styled shared face.
            -- Derive size from native metrics, never from an already scaled
            -- font; keep explicit per-string height changes independent.
            local observed=Fonts.SharedNameplateFace and Fonts.SharedNameplateFace:Baseline(before) or before
            local orig=old and old.before or observed
            if old then
                -- Native re-layout may reset one property independently.
                -- Rebase only that property, not the other still-owned one.
                if not SamePlateFont(before.font,old.after.font)
                    or (before.family and old.after.family and before.family~=old.after.family) then
                    orig.font,orig.family=observed.font,observed.family
                    CapturePlateInheritance(orig)
                end
                if not SameWorldShadow(before.shadow,old.after.shadow) then
                    orig.shadow=observed.shadow
                    local family=PlateFamilyRead(orig.family)
                    local base=family and Fonts.SharedNameplateFace:Baseline(family)
                    orig.inheritedShadow=base and SameWorldShadow(base.shadow,orig.shadow) or nil
                end
            else
                records[obj]=true
                CapturePlateInheritance(orig)
            end
            local face=file or orig.font.face
            local baseHeight=orig.font.height
            if customLevel and obj==levelText then baseHeight=Fonts.NameplateLevelBaseHeight(baseHeight) end
            local height=Fonts.Size(baseHeight,"plates",true)
            local flags=Fonts.Flags("plates",orig.font.flags,true,face)
            local desiredShadow=orig.shadow and WorldRequestedShadow(orig.shadow,flags,shadow,wantsOutline and outline or nil)
            local fontMatches=SameFontGeometry(before.font,face,height)
                and FlagSignature(before.font.flags)==FlagSignature(flags)
            if old and old.request and old.request.accepted and old.request.face==face and old.request.height==height
                and old.request.flags==flags and SamePlateFont(before.font,old.after.font) then fontMatches=true end
            -- No new allocation or native font setter when identical.
            -- ApplyFont owns known renderer transitions and accepted fallback.
            local accepted=fontMatches
            if not fontMatches or (not old and ExplicitOrdinary("plates",true)) then
                local ok,result=pcall(Fonts.ApplyFont,obj,face,height,flags,"plates",true)
                accepted=ok and result==true
            elseif desiredShadow and not SameWorldShadow(before.shadow,desiredShadow) then
                WorldSetShadow(obj,desiredShadow)
            end
            local after=PlateRead(obj)
            if after then
                plateFontReceipts[obj]={before=orig,after=after,request={face=face,height=height,flags=flags,accepted=accepted and SameFontGeometry(after.font,face,height)}}
            elseif old then
                plateFontReceipts[obj]=old
            end
        end
        end
    end
    for obj in pairs(records) do
        if not present[obj] and RestorePlateOne(obj) then records[obj]=nil end
    end
    return true
end

-- Selecting the implicit default again should clear the pending indicator.
local defaults = {primary="DockExtended", scale=100, share=true, ui="default", objective="interface"}
for key in pairs(native) do
    if key ~= "ui" then defaults[key] = "interface" end
end
for _, key in ipairs({"dock","actions","frames","chat","tips","tracker","meter","party","menu"}) do
    defaults[key] = "match"
end

function Fonts.Pending(settings)
    local prefs = settings.fonts or {}
    for key, value in pairs(active) do
        local selected = prefs[key]
        if selected == nil then selected = defaults[key] end
        if Fonts.FramePreference(key,selected) ~= Fonts.FramePreference(key,value) then return true end
    end
    for key, value in pairs(prefs) do
        if active[key] == nil and Fonts.FramePreference(key,defaults[key]) ~= Fonts.FramePreference(key,value) then return true end
    end
    return false
end
