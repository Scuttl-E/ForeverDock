local _, Dock = ...

local Destination = {}
Dock.ChatDestination = Destination

local active, hooked = {}, {}
local rosterEvents
local isSecret = issecretvalue or function() return false end
local types = {
    SAY = true, YELL = true, EMOTE = true, PARTY = true, RAID = true,
    RAID_WARNING = true, INSTANCE_CHAT = true, GUILD = true, OFFICER = true,
    WHISPER = "tellTarget", BN_WHISPER = "tellTarget", CHANNEL = "channelTarget",
}

-- A restricted whisper must stay visible and keep its destination.
function Destination.InputActive(box)
    local focused = box:HasFocus()
    return isSecret(focused) or focused
end

local function Ordinary(box)
    local frame = active[box]
    return frame and not frame.isTemporary and not box.isGM
        and not (IsVoiceTranscription and IsVoiceTranscription(frame))
end

local function ResetPartyBox(box)
    local sticky, current = box:GetStickyType(), box:GetChatType()
    if not isSecret(sticky) and sticky == "PARTY" then box:SetStickyType("SAY") end
    if isSecret(current) or current ~= "PARTY" then return end
    if Destination.InputActive(box) then
        -- A draft addressed to the party must never become a public message mid-sentence.
        local text = box:GetText()
        if isSecret(text) or text ~= "" then return end
    end
    box:SetChatType("SAY")
    box:UpdateHeader()
end

local function CheckPartyMembership()
    if not next(active) or IsInGroup(LE_PARTY_CATEGORY_HOME) then return end
    local saved = ForeverDockChatDestination
    if type(saved) == "table" and saved.kind == "PARTY" then
        ForeverDockChatDestination = { kind = "SAY" }
    end
    for box in pairs(active) do
        if Ordinary(box) then ResetPartyBox(box) end
    end
end

local function Apply(box, saved)
    local targetKey = types[saved.kind]
    if not targetKey then return end
    if targetKey ~= true then
        if type(saved.target) ~= "string" or saved.target == "" then return end
        box:SetAttribute(targetKey, saved.target)
    end
    box:SetStickyType(saved.kind)
    box:SetChatType(saved.kind)
    box:UpdateHeader()
end

local function Remember(box)
    if not Ordinary(box) then return end
    local kind = box:GetChatType()
    if isSecret(kind) or not types[kind] then return end
    if kind == "PARTY" and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        -- Let WoW handle an explicit /p while solo without remembering it.
        return
    end
    local target
    if types[kind] ~= true then
        target = box:GetAttribute(types[kind])
        if isSecret(target) or not target then return end
        if kind == "CHANNEL" then
            -- Channel numbers can be reassigned after a reload.
            local id, name = GetChannelName(target)
            if not id or id == 0 then return end
            target = name
        end
        if isSecret(target) or type(target) ~= "string" or target == "" then return end
    end
    box:SetStickyType(kind)
    local saved = ForeverDockChatDestination
    if type(saved) == "table" and saved.kind == kind and saved.target == target then return end
    saved = { kind = kind, target = target }
    ForeverDockChatDestination = saved
    for other in pairs(active) do
        if other ~= box and Ordinary(other) and not Destination.InputActive(other) then Apply(other, saved) end
    end
end

function Destination:Attach(box, frame)
    if not box or not box.ProcessChatType or not box.SetStickyType then return end
    active[box] = frame
    if not rosterEvents then
        rosterEvents = CreateFrame("Frame")
        rosterEvents:RegisterEvent("GROUP_ROSTER_UPDATE")
        rosterEvents:SetScript("OnEvent", CheckPartyMembership)
    end
    CheckPartyMembership()
    if not hooked[box] then
        -- Slash selection takes effect as soon as WoW accepts the destination.
        hooksecurefunc(box, "ProcessChatType", function(input, _, requested)
            local kind = input:GetChatType()
            if isSecret(kind) or isSecret(requested) then return end
            if kind == requested or ((requested == "REPLY" or requested == "SMART_WHISPER" or requested == "WHISPER")
                and (kind == "WHISPER" or kind == "BN_WHISPER")) then Remember(input) end
        end)
        hooksecurefunc(box, "HandleChatType", function(input, _, command)
            if not isSecret(command) and command and command:match("^/%d+$") then Remember(input) end
        end)
        -- Also capture destinations chosen via the chat menu or a reply binding.
        hooksecurefunc(box, "OnPreSendText", function(input)
            local message = input:GetText()
            if not isSecret(message) and message ~= "" then Remember(input) end
        end)
        hooksecurefunc(box, "ResetChatType", function(input)
            if not Ordinary(input) then return end
            CheckPartyMembership()
            local saved = ForeverDockChatDestination
            local kind = input:GetChatType()
            local sticky = input:GetStickyType()
            if type(saved) == "table" and not isSecret(kind) and not isSecret(sticky)
                and kind == "SAY" and sticky == saved.kind and sticky ~= "SAY" then
                -- Preserve the destination if group membership changed. WoW handles send errors.
                Apply(input, saved)
            end
        end)
        hooked[box] = true
    end
    if Ordinary(box) and not Destination.InputActive(box) and type(ForeverDockChatDestination) == "table" then
        Apply(box, ForeverDockChatDestination)
    end
end

function Destination:Detach(box)
    if box then active[box] = nil end
end
