local _, Dock = ...

local isSecret = issecretvalue or function() return false end

local function ReadPoints(region)
    local count = region:GetNumPoints()
    if isSecret(count) or type(count) ~= "number" or count < 0 or count % 1 ~= 0 then return end
    local points = {}
    for i = 1, count do
        local point, relative, edge, x, y = region:GetPoint(i)
        if isSecret(point) or isSecret(relative) or isSecret(edge) or isSecret(x) or isSecret(y)
            or type(point) ~= "string" or type(edge) ~= "string"
            or type(x) ~= "number" or type(y) ~= "number" then return end
        points[i] = {point, relative, edge, x, y}
    end
    return points
end

-- Edit Mode can briefly make a native region's anchors unreadable.
-- An empty table is a valid unanchored frame. Nil means leave it alone.
function Dock.ReadNativePoints(region)
    local ok, points = pcall(ReadPoints, region)
    if ok then return points end
end
