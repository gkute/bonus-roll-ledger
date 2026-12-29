local _, ns = ...

-- The ledger itself. Two things are kept per character:
--   history: every roll, never changed by the game rules (a plain log)
--   pools:   which items are currently "used up" for each loot list and loot
--            specialization; this is what starts over when a list is finished
-- Functions take the character as their last argument; without it they work on
-- the character being played.

local Data = {}
ns.Data = Data

local L = ns.L

function Data:IsRolled(poolKey, specID, itemID, char)
    char = char or ns.char
    local pool = char and char.pools[poolKey]
    local spec = pool and pool[specID]
    return spec ~= nil and spec[itemID] ~= nil
end

function Data:SetRolled(poolKey, specID, itemID, value, char)
    local pools = (char or ns.char).pools
    if value then
        pools[poolKey] = pools[poolKey] or {}
        pools[poolKey][specID] = pools[poolKey][specID] or {}
        pools[poolKey][specID][itemID] = value
    else
        local spec = pools[poolKey] and pools[poolKey][specID]
        if spec then
            spec[itemID] = nil
            if next(spec) == nil then pools[poolKey][specID] = nil end
            if next(pools[poolKey]) == nil then pools[poolKey] = nil end
        end
    end
end

-- How many items a loot specialization can still roll from a source.
-- Returns remaining, total, and whether the loot list is final.
function Data:Counts(src, specID, char)
    char = char or ns.char
    local pool, stable = ns.Journal:GetPool(src, specID, false, char and char.classID)
    if not pool then return nil, nil, false end
    local remaining = 0
    for i = 1, #pool do
        if not self:IsRolled(src.key, specID, pool[i].id, char) then remaining = remaining + 1 end
    end
    return remaining, #pool, stable
end

local function NewEntry(src, itemID, link, specID)
    local title, sub = ns.DescribeSource(src)
    return {
        t = GetServerTime(),
        item = itemID,
        link = link,
        spec = specID,
        pool = src.key,
        kind = src.kind,
        inst = src.inst,
        enc = src.enc,
        diff = src.diff,
        level = src.level,
        tier = src.tier,
        title = title,
        sub = sub,
        display = src.display,
        ctx = src.ctx,
    }
end

-- A real bonus roll that just happened.
function Data:RecordRoll(src, itemID, link, specID, prompt)
    if not ns.char then return end
    local entry = NewEntry(src, itemID, link, specID)
    if prompt then
        entry.pressSpec = prompt.pressSpec
        entry.cost = prompt.cost
        entry.currency = prompt.currency
    end
    table.insert(ns.char.history, entry)
    self:SetRolled(src.key, specID, itemID, entry.t)
    ns.Check:Suppress(src.key)

    if ns.db.settings.announce then
        local specName = ns.SpecInfo(specID) or "?"
        ns.Print(L["Recorded %s from %s (%s) as %s."]:format(link or L["item %d"]:format(itemID), entry.title, entry.sub, specName))
    end

    ns.Fire("HISTORY_CHANGED")
    ns.Fire("POOL_CHANGED", src.key)
    self:CheckCycle(src, specID, 0)
end

-- A roll made before the addon was installed, added (or removed) by hand in the
-- loot browser. It is saved like a real roll and flagged so the history can say so.
function Data:SetManual(src, specID, itemID, rolled, char)
    char = char or ns.char
    if not char then return end
    local history = char.history
    if rolled then
        if self:IsRolled(src.key, specID, itemID, char) then return end
        local entry = NewEntry(src, itemID, nil, specID)
        entry.manual = true
        table.insert(history, entry)
        self:SetRolled(src.key, specID, itemID, entry.t, char)
    else
        -- Remove the hand-made entry, if that is where the mark came from. A
        -- real roll stays in the history; only its mark is cleared.
        for index = #history, 1, -1 do
            local entry = history[index]
            if entry.manual and entry.pool == src.key and entry.spec == specID and entry.item == itemID then
                table.remove(history, index)
                break
            end
        end
        self:SetRolled(src.key, specID, itemID, nil, char)
    end
    ns.Fire("HISTORY_CHANGED")
    ns.Fire("POOL_CHANGED", src.key)
end

-- After a real roll: if the loot specialization now has every item of the list,
-- the list starts over. The loot list may still be loading, so this retries.
function Data:CheckCycle(src, specID, attempt)
    local pool, stable = ns.Journal:GetPool(src, specID)
    if not pool then return end
    if not stable then
        if attempt < 30 then
            C_Timer.After(1, function() self:CheckCycle(src, specID, attempt + 1) end)
        end
        return
    end
    if #pool == 0 then return end
    for i = 1, #pool do
        if not self:IsRolled(src.key, specID, pool[i].id) then return end
    end

    local pools = ns.char.pools
    self.undo = { key = src.key, snapshot = CopyTable(pools[src.key] or {}) }
    local specName = ns.SpecInfo(specID) or "?"
    local title = ns.DescribeSource(src)
    if ns.db.settings.resetRule == "SPEC" then
        if pools[src.key] then pools[src.key][specID] = nil end
        ns.Print(L["%s finished the bonus roll list of %s. That list starts over for %s. Type /brl undo to take this back."]:format(specName, title, specName))
    else
        pools[src.key] = nil
        ns.Print(L["%s finished the bonus roll list of %s. The list starts over for every loot specialization. Type /brl undo to take this back."]:format(specName, title))
    end
    ns.char.cycles[src.key] = (ns.char.cycles[src.key] or 0) + 1
    ns.Fire("POOL_CHANGED", src.key)
end

function Data:UndoReset()
    local undo = self.undo
    if not undo or not ns.char then
        ns.Print(L["Nothing to undo."])
        return
    end
    ns.char.pools[undo.key] = undo.snapshot
    ns.char.cycles[undo.key] = math.max(0, (ns.char.cycles[undo.key] or 1) - 1)
    self.undo = nil
    ns.Print(L["The list is back to how it was before it started over."])
    ns.Fire("POOL_CHANGED", undo.key)
end

-- Clears the marks of one loot list: for one loot specialization, or for all.
function Data:ResetPool(poolKey, specID, char)
    local pools = (char or ns.char).pools
    if not pools[poolKey] then return end
    if specID then
        pools[poolKey][specID] = nil
        if next(pools[poolKey]) == nil then pools[poolKey] = nil end
    else
        pools[poolKey] = nil
    end
    ns.Fire("POOL_CHANGED", poolKey)
end

function Data:DeleteHistory(entry, char)
    char = char or ns.char
    local history = char.history
    for index = #history, 1, -1 do
        if history[index] == entry then
            table.remove(history, index)
            -- Clear the mark only if it came from this roll.
            local pool = char.pools[entry.pool]
            local spec = pool and pool[entry.spec]
            if spec and spec[entry.item] == entry.t then
                self:SetRolled(entry.pool, entry.spec, entry.item, nil, char)
            end
            break
        end
    end
    ns.Fire("HISTORY_CHANGED")
    ns.Fire("POOL_CHANGED", entry.pool)
end

function Data:WipeCharacter(char)
    char = char or ns.char
    char.history = {}
    char.pools = {}
    char.cycles = {}
    if char == ns.char then self.undo = nil end
    ns.Fire("HISTORY_CHANGED")
    ns.Fire("POOL_CHANGED")
end

-- Forgets another character entirely. The one being played always stays.
function Data:RemoveCharacter(key)
    if not key or key == ns.charKey or not ns.db.chars[key] then return false end
    ns.db.chars[key] = nil
    ns.Fire("CHARS_CHANGED")
    ns.Fire("HISTORY_CHANGED")
    ns.Fire("POOL_CHANGED")
    return true
end
