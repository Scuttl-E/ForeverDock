local _, Dock = ...

local PartyBearing = {}
Dock.PartyBearing = PartyBearing

local metersPerYard = 0.9144
local fullTurn = 2 * math.pi
local classicContinents = { [0] = "Eastern Kingdoms", [1] = "Kalimdor" }
local isSecret = issecretvalue or function() return false end
local isSecretTable = issecrettable or function() return false end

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

local function MapContinent(unit, includeZone)
    local mapTypes = Enum and Enum.UIMapType
    if not (mapTypes and C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return end
    local ok, map = pcall(C_Map.GetBestMapForUnit, unit)
    if not ok then return end
    local zone
    for _ = 1, 8 do
        if not IsNumber(map) or map <= 0 then return end
        local read, info = pcall(C_Map.GetMapInfo, map)
        if not read or isSecret(info) or type(info) ~= "table" or isSecretTable(info) then return end
        local mapType = info.mapType
        if not IsNumber(mapType) then return end
        if mapType == mapTypes.Continent then return map, MapName(info), zone end
        if includeZone and not zone and mapType == mapTypes.Zone then zone = MapName(info) end
        local parent = info.parentMapID
        if not IsNumber(parent) or parent == map then return end
        map = parent
    end
end

function PartyBearing:GetZone(unit)
    local _, _, zone = MapContinent(unit, true)
    return zone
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
    if differentMap and classicContinents[playerMap] and classicContinents[map] then
        return nil, nil, classicContinents[map]
    end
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

    local playerContinent = MapContinent("player")
    if playerContinent then
        local continent, name = MapContinent(unit)
        if continent and continent ~= playerContinent then return nil, nil, name or true end
    end

    if not differentMap and UnitDistanceSquared then
        local ok, distance, checked = pcall(UnitDistanceSquared, unit)
        if ok and not isSecret(checked) and checked == true and IsNumber(distance) and distance >= 0 then
            return ToMeters(distance)
        end
    end
end
