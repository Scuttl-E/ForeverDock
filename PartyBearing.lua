local _, Dock = ...

local PartyBearing = {}
Dock.PartyBearing = PartyBearing

local metersPerYard = 0.9144
local fullTurn = 2 * math.pi
local classicContinents = { [0] = "Eastern Kingdoms", [1] = "Kalimdor" }
local isSecret = issecretvalue or function() return false end

local function IsNumber(value)
    return not isSecret(value) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end

local function Position(unit)
    if not UnitPosition then return end
    local ok, north, west, _, map = pcall(UnitPosition, unit)
    if ok and IsNumber(map) and map >= 0 then
        if IsNumber(north) and IsNumber(west) then return north, west, map end
        return nil, nil, map
    end
end

local function MapName(info)
    local name = info.name
    if not isSecret(name) and type(name) == "string" and name ~= "" then return name end
end

-- Location data can arrive on different native update paths. The instance
-- map from UnitPosition is not a reliable substitute for UI-map ancestry
-- when party members cross an instance portal.
local mapCache, mapCacheSize = {}, 0
local function MapContextForID(map)
    if not IsNumber(map) or map <= 0 then return end
    local cached = mapCache[map]
    if cached then return cached end
    local mapTypes = Enum and Enum.UIMapType
    if not (mapTypes and C_Map and C_Map.GetMapInfo) then return end
    local context = {}
    local first, complete = map, false
    local seen = {}
    for _ = 1, 8 do
        if not IsNumber(map) or map <= 0 or seen[map] then break end
        seen[map] = true
        local read, info = pcall(C_Map.GetMapInfo, map)
        if not read or not Dock.IsReadableTable(info) then break end
        local mapType = info.mapType
        if not IsNumber(mapType) then break end
        if mapType == mapTypes.Continent then
            context.continent, context.continentName = map, MapName(info)
            complete = true
            break
        end
        if mapType == mapTypes.Dungeon then
            context.dungeonLeaf = context.dungeonLeaf or map
            context.dungeon = map
        elseif mapType == mapTypes.Zone and not context.zone then
            context.zone = MapName(info)
        end
        local parent = info.parentMapID
        if not IsNumber(parent) or parent == map then break end
        if parent == 0 then
            complete = true
            break
        end
        map = parent
    end
    -- Micro maps (shops, caves, transport interiors) are not inherently
    -- instances. Only actual Dungeon ancestry marks a separate UI space.
    local dungeon = context.dungeon
    if dungeon and C_Map.GetMapGroupID then
        local got, group = pcall(C_Map.GetMapGroupID, context.dungeonLeaf)
        if got and not isSecret(group) and (group == nil or IsNumber(group)) then
            if (not group or group == 0) and dungeon ~= context.dungeonLeaf then
                got, group = pcall(C_Map.GetMapGroupID, dungeon)
            end
            if got and not isSecret(group) and (group == nil or IsNumber(group)) then
                context.group = group or 0 -- known ungrouped, not a getter failure
            end
        end
    end
    context.world = complete and not dungeon and context.continent ~= nil
    -- Only cache resolved, static public metadata; never a unit's live map,
    -- failed reads or ambiguous ancestry. Bound even long play sessions.
    if complete and (context.world or (dungeon and context.group ~= nil)) then
        if mapCacheSize >= 256 then mapCache, mapCacheSize = {}, 0 end
        mapCache[first], mapCacheSize = context, mapCacheSize + 1
    end
    return context
end

local function BestMap(unit)
    if not (C_Map and C_Map.GetBestMapForUnit) then return end
    local ok, map = pcall(C_Map.GetBestMapForUnit, unit)
    if ok and IsNumber(map) and map > 0 then return map end
    -- Native documentation guarantees party units. The tracker uses raidN
    -- for the player's raid subgroup; try an identified party alias when the
    -- native raid lookup is absent. Never assume roster indices coincide.
    if unit:match("^raid%d+$") and UnitIsUnit then
        for i = 1, 4 do
            local party = "party" .. i
            local matched, same = pcall(UnitIsUnit, unit, party)
            if matched and not isSecret(same) and same == true then
                local got, aliasMap = pcall(C_Map.GetBestMapForUnit, party)
                if got and IsNumber(aliasMap) and aliasMap > 0 then return aliasMap end
                break
            end
        end
    end
end

local function MapContext(unit)
    return MapContextForID(BestMap(unit))
end

local function SameDungeon(a, b)
    if not (a and a.dungeon and b and b.dungeon) then return end
    if a.dungeon == b.dungeon then return true end
    if a.group == nil or b.group == nil then return end
    return a.group > 0 and a.group == b.group
end

local function KnownWorld(unitContext)
    return unitContext and unitContext.world == true
end

local function LocalInstance()
    if type(IsInInstance) == "function" then
        local ok, inside = pcall(IsInInstance)
        if ok and not isSecret(inside) and type(inside) == "boolean" then return inside end
    end
end

local function Visible(unit)
    -- Public native presence can corroborate a missing UI map in the same
    -- space (e.g. a nearby subgroup member). Out of sight does not prove
    -- separation, nor does it justify inferring the missing location.
    if type(UnitIsVisible) == "function" then
        local ok, visible = pcall(UnitIsVisible, unit)
        return ok and not isSecret(visible) and visible == true
    end
    return false
end

function PartyBearing:GetZone(unit)
    if isSecret(unit) or type(unit) ~= "string" then return end
    local context = MapContext(unit)
    return context and context.zone
end

local function ToMeters(squaredYards)
    return math.floor(math.sqrt(squaredYards) * metersPerYard + 0.5)
end

-- Returns distance, bearing, or the confirmed destination continent.
function PartyBearing:Read(unit)
    if isSecret(unit) or type(unit) ~= "string" then return end
    local playerNorth, playerWest, playerMap = Position("player")
    local north, west, map = Position(unit)
    local differentMap = playerMap and map and map ~= playerMap
    local localContext, memberContext = MapContext("player"), MapContext(unit)
    local localInstance = LocalInstance()
    if localInstance == nil then
        if localContext and localContext.dungeon then localInstance = true
        elseif KnownWorld(localContext) then localInstance = false end
    end
    local memberDungeon = memberContext and memberContext.dungeon
    local memberWorld = KnownWorld(memberContext)
    local sameDungeon = SameDungeon(localContext, memberContext)
    -- Positive evidence of separate instance contexts forbids BOTH distance
    -- sources and the continent ship icon. Neither matching raw map IDs nor
    -- a checked squared-distance API result can override that evidence.
    if (localInstance == false and memberDungeon and sameDungeon ~= true) or
        (localInstance == true and memberWorld) or
        (localInstance == true and memberDungeon and sameDungeon == false) then return end

    -- Preserve confirmed cross-continent travel before distance checks.
    -- Unknown remote UI maps still permit the original explicit pair of
    -- classic world continent IDs, but never an identified dungeon.
    local worldTravel = localInstance ~= true and not memberDungeon
    if worldTravel and differentMap and classicContinents[playerMap] and classicContinents[map] then
        return nil, nil, classicContinents[map]
    end
    if worldTravel and localContext and memberWorld and localContext.continent and
        memberContext.continent ~= localContext.continent then
        return nil, nil, memberContext.continentName or true
    end

    -- Until native data establishes shared space, show an unavailable
    -- distance instead of treating leftover coordinates as a real route.
    -- Nearby visible members can still be tracked if metadata is absent.
    local shared = localInstance == false and memberWorld
        or localInstance == true and sameDungeon == true
    if not shared and not Visible(unit) then return end
    if playerNorth and north and not differentMap then
        north, west = north - playerNorth, west - playerWest
        local squaredYards = north * north + west * west
        local meters = ToMeters(squaredYards)
        if squaredYards == 0 or not GetPlayerFacing then return meters end
        local ok, facing = pcall(GetPlayerFacing)
        if ok and IsNumber(facing) then
            -- WoW's world axes increase north and west. Its facing increases
            -- counterclockwise from north, opposite to the display bearing.
            return meters, (facing - math.atan2(west, north)) % fullTurn
        end
        return meters
    end

    if not differentMap and UnitDistanceSquared then
        local ok, distance, checked = pcall(UnitDistanceSquared, unit)
        if ok and not isSecret(checked) and checked == true and IsNumber(distance) and distance >= 0 then
            return ToMeters(distance)
        end
    end
end
