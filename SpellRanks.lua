local _, Dock = ...

local Ranks = {}
Dock.SpellRanks = Ranks

-- Match localized rank labels without mistaking a different spell qualifier
-- for a rank. Keep the words on both sides of the number as part of the key.
local function RankKey(name, subtext)
    if type(name) ~= "string" or name == "" or type(subtext) ~= "string" then return end
    local prefix, digits, suffix = subtext:match("^(%D*)(%d+)(%D*)$")
    if digits then return name .. "\031" .. prefix .. "\031" .. suffix, tonumber(digits) end
end

local function LearnedRanks()
    local highest, families, ambiguous, byID = {}, {}, {}, {}
    local bank = Enum.SpellBookSpellBank.Player
    local lines = C_SpellBook.GetNumSpellBookSkillLines()
    if type(lines) ~= "number" or lines < 1 then return end
    for line = 1, lines do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if not info or type(info.itemIndexOffset) ~= "number" or type(info.numSpellBookItems) ~= "number" then return end
        for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
            local spell = C_SpellBook.GetSpellBookItemInfo(slot, bank)
            if not spell then return end
            local id = spell.spellID or spell.actionID
            if type(id) == "number" and spell.itemType == Enum.SpellBookItemType.Spell
                and not spell.isPassive and not spell.isOffSpec then
                local name = spell.name or C_Spell.GetSpellName(id)
                local label = spell.subName
                if not label or label == "" then label = C_Spell.GetSpellSubtext(id) end
                local key, rank = RankKey(name, label)
                if key then
                    local ids = families[key] or {}
                    families[key] = ids
                    if ids[rank] and ids[rank] ~= id then ambiguous[key] = true end
                    ids[rank] = id
                    byID[id] = {key = key, label = label, rank = rank}
                    if not highest[key] or highest[key].rank < rank then
                        highest[key] = {id = id, name = name, rank = rank, label = label}
                    end
                end
            end
        end
    end
    for key in pairs(ambiguous) do highest[key] = nil end
    return highest, families, byID
end

local function Replace(slot, oldID, newID, place)
    -- Start with an empty cursor. Only clear a spell picked up by this operation.
    if InCombatLockdown() or GetCursorInfo() then return false end
    local picked = pcall(C_Spell.PickupSpell, newID)
    local kind, _, _, cursorID = GetCursorInfo()
    if not picked or kind ~= "spell" or cursorID ~= newID then
        if kind == "spell" then ClearCursor() end
        return false
    end
    local currentKind, currentID = GetActionInfo(slot)
    if currentKind ~= "spell" or currentID ~= oldID or InCombatLockdown() then
        ClearCursor()
        return false
    end
    pcall(place, slot)
    local afterKind, afterID = GetActionInfo(slot)
    local cursorKind, _, _, leftover = GetCursorInfo()
    if cursorKind == "spell" and (leftover == oldID or leftover == newID) then ClearCursor() end
    return afterKind == "spell" and afterID == newID
end

function Ranks.Upgrade(slots, report)
    local function stop(reason)
        report(reason)
        return reason
    end
    if InCombatLockdown() then return stop("Upgrade spell ranks after combat.") end
    if GetCursorInfo() then return stop("Put down what you’re holding, then click Upgrade spell ranks again.") end
    local place = PlaceAction or (C_ActionBar and C_ActionBar.PutActionInSlot)
    if not (Enum and Enum.SpellBookSpellBank and Enum.SpellBookItemType and C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo
        and C_SpellBook.GetSpellBookItemInfo and C_Spell and C_Spell.GetSpellSubtext
        and C_Spell.GetSpellName and C_Spell.PickupSpell and GetActionInfo and place) then
        return stop("Spell rank upgrades are unavailable on this client.")
    end
    local highest, families, byID = LearnedRanks()
    if not highest then return stop("The spellbook is still loading. Click Upgrade spell ranks again in a moment.") end
    local changes, interrupted = {}, nil
    for _, button in ipairs(slots) do
        local kind, id = GetActionInfo(button.slot)
        if kind == "spell" and type(id) == "number" then
            local entry = byID[id]
            local key, rank, label
            if entry then
                key, rank, label = entry.key, entry.rank, entry.label
            else
                label = C_Spell.GetSpellSubtext(id)
                key, rank = RankKey(C_Spell.GetSpellName(id), label)
            end
            local best = highest[key]
            -- Older ranks may be collapsed in the book but still placed on a bar.
            if best and rank < best.rank and (not families[key][rank] or families[key][rank] == id) then
                local where = ("%s, button %d"):format(button.label, button.index)
                if not Replace(button.slot, id, best.id, place) then interrupted = where break end
                changes[#changes + 1] = ("%s: %s (%s → %s)"):format(where, best.name, label, best.label)
            end
        end
    end
    if #changes > 0 then
        report(("Upgraded %d spell button%s."):format(#changes, #changes == 1 and "" or "s"))
        for _, change in ipairs(changes) do report(change) end
    elseif not interrupted then
        report("No spell rank upgrades found on your bars.")
    end
    if interrupted then return stop("Stopped at " .. interrupted .. ". WoW could not confirm the upgrade.") end
    if #changes == 0 then return "Done. All checked buttons are up to date." end
    return ("Done. Upgraded %d spell button%s. See chat for details."):format(#changes, #changes == 1 and "" or "s")
end
