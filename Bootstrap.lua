local _, Dock = ...

-- A table can be inaccessible to addon code even if the reference itself is public.
local isSecret = issecretvalue or function() return false end
local isSecretTable = issecrettable or function() return false end
local canAccessTable = canaccesstable or function() return true end

function Dock.IsReadableTable(value)
    return not isSecret(value) and type(value) == "table" and not isSecretTable(value) and canAccessTable(value)
end

function Dock.CopyPreferences(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, child in pairs(value) do copy[key] = Dock.CopyPreferences(child) end
    return copy
end

-- Art and layout use the same 1024 design units at every global UI scale.
-- Native windows keep their own scale. Their adapters convert at the boundary.
local canvas = CreateFrame("Frame", "ForeverDockCanvas", UIParent)
canvas:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
canvas:EnableMouse(false)
Dock.Canvas = canvas

local lastWidth, lastHeight, lastScale
function Dock.UpdateCanvas()
    local width, height = UIParent:GetSize()
    local scale = UIParent:GetEffectiveScale()
    if width <= 0 or height <= 0 or scale <= 0 then return end
    if width == lastWidth and height == lastHeight and scale == lastScale then return false end
    local ratio = height / 1024
    canvas:SetScale(ratio)
    canvas:SetSize(width / ratio, 1024)
    lastWidth, lastHeight, lastScale = width, height, scale
    return true
end
