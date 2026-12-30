local _, ns = ...

-- Compares the ledger with the game's own list. The chest on the bonus roll
-- window (the Nebulous Voidcache) has a tooltip naming the items the CURRENT
-- loot specialization can still receive. Reading it tells us whether our
-- record agrees with the server, whatever the exact reset rules turn out to be.
--
-- The client can briefly return the tooltip of the previous loot
-- specialization, so a read only counts when:
--   * two reads in a row give the same answer,
--   * the loot specialization did not change in the last moments,
--   * it names no item that this specialization cannot loot at all,
--   * it is not word for word the list another loot specialization just had,
--     unless it still is after a longer wait (two specializations that share
--     their loot give the previous list nothing to be caught by).

local Check = {}
ns.Check = Check

local L = ns.L

local results = {}  -- [poolKey][specID] = { available = { [itemID] = true }, t = GetTime() }
local suppress = {} -- [poolKey] = GetTime() until which the tooltip is not trusted
local running = {}
local reads = {}    -- [poolKey][specID] = the tooltip lines last read with that loot specialization

local SPEC_SETTLE, SPEC_SETTLE_SAME, STEP, MAX_STEPS, MAX_AGE = 1.5, 6, 0.7, 25, 600

local function SameSet(a, b)
    for id in pairs(a) do if not b[id] then return false end end
    for id in pairs(b) do if not a[id] then return false end end
    return true
end

-- Right after a roll the tooltip still shows the old list.
function Check:Suppress(poolKey)
    suppress[poolKey] = GetTime() + 30
    results[poolKey] = nil
    reads[poolKey] = nil
end

function Check:Get(poolKey, specID)
    local result = results[poolKey] and results[poolKey][specID]
    if result and GetTime() - result.t < MAX_AGE then return result end
    return nil
end

-- What the game told us to use for the tooltip of this source, now or earlier.
local function TooltipArgs(src)
    if src.display and src.display ~= 0 then
        return src.display, src.ctx, src.level
    end
    local saved = ns.db.sources[src.key]
    if saved and saved.display and saved.display ~= 0 then
        return saved.display, saved.ctx, saved.level
    end
    return nil
end

function Check:CanCheck(src)
    return TooltipArgs(src) ~= nil
end

local function Evaluate(src, specID)
    local display, ctx, level = TooltipArgs(src)
    if not display then return nil, "unknown" end

    local classID = ns.PlayerClass()
    local specItems, specStable = ns.Journal:GetList(src, classID, specID)
    local allItems, allStable = ns.Journal:GetList(src, 0, 0)
    if not (specItems and allItems and specStable and allStable) then return nil, "loading" end

    local lines, count = ns.Journal:ReadVoidcache(display, ctx, level)
    if not lines or count == 0 then return nil, "tooltip" end

    local inSpec = {}
    for i = 1, #specItems do inSpec[specItems[i].id] = true end

    local available, matched, foreign, unnamed = {}, 0, 0, 0
    for i = 1, #allItems do
        local item = allItems[i]
        local name = C_Item.GetItemNameByID(item.id) or item.name
        if not name then
            unnamed = unnamed + 1
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item.id) end
        elseif lines[name] then
            if inSpec[item.id] then
                available[item.id] = true
                matched = matched + 1
            else
                foreign = foreign + 1
            end
        end
    end
    if unnamed > 0 then return nil, "names" end
    if matched == 0 then return nil, "nomatch" end
    if foreign > 0 then return nil, "stale" end

    -- The same lines as another loot specialization had: maybe still its list.
    local seen = reads[src.key] or {}
    reads[src.key] = seen
    local lookalike = false
    for other, otherLines in pairs(seen) do
        if other ~= specID and SameSet(otherLines, lines) then lookalike = true end
    end
    seen[specID] = lines
    return available, nil, lookalike
end

-- Starts reading the game's list for a source and loot specialization. Only the
-- current loot specialization can be read. Fires GAMECHECK when it has an answer.
function Check:Request(src, specID)
    if not ns.db or ns.db.settings.gameCheck == "OFF" then return end
    if not self:CanCheck(src) or src.kind == "other" then return end
    if self:Get(src.key, specID) then return end -- already answered; a roll clears it
    local id = src.key .. ":" .. specID
    if running[id] then return end
    running[id] = true

    local steps, last = 0, nil
    local function Step()
        steps = steps + 1
        if specID ~= ns.LootSpecID() or ns.db.settings.gameCheck == "OFF" then
            running[id] = nil
            return
        end
        local now = GetTime()
        if now >= (suppress[src.key] or 0) and now - ns.lastSpecChange >= SPEC_SETTLE then
            local available, _, lookalike = Evaluate(src, specID)
            if available and lookalike and now - ns.lastSpecChange < SPEC_SETTLE_SAME then
                available = nil -- wait: it may still be the previous specialization's list
            end
            if available and last and SameSet(last, available) then
                running[id] = nil
                results[src.key] = results[src.key] or {}
                results[src.key][specID] = { available = available, t = now }
                if ns.db.settings.gameCheck == "AUTO" then
                    self:Apply(src, specID, true)
                end
                ns.Fire("GAMECHECK", src.key, specID)
                return
            end
            last = available
        else
            last = nil
        end
        if steps >= MAX_STEPS then
            running[id] = nil
            return
        end
        C_Timer.After(STEP, Step)
    end
    Step()
end

-- Items where the ledger and the game disagree: [itemID] = "available" (the
-- game still offers an item we marked as rolled) or "gone" (the game no longer
-- offers an item we think is still left).
function Check:Differences(src, specID, pool)
    local result = self:Get(src.key, specID)
    if not result or not pool then return nil, 0 end
    local diffs, count = {}, 0
    for i = 1, #pool do
        local id = pool[i].id
        if not pool[i].excluded then
            local rolled = ns.Data:IsRolled(src.key, specID, id)
            if result.available[id] and rolled then
                diffs[id] = "available"
                count = count + 1
            elseif not result.available[id] and not rolled then
                diffs[id] = "gone"
                count = count + 1
            end
        end
    end
    return diffs, count
end

-- Makes the ledger match the game's list for this source and specialization.
function Check:Apply(src, specID, quiet)
    local pool = ns.Journal:GetPool(src, specID)
    local diffs, count = self:Differences(src, specID, pool)
    if not diffs or count == 0 then return 0 end
    for id, kind in pairs(diffs) do
        if kind == "available" then
            ns.Data:SetRolled(src.key, specID, id, nil)
        else
            ns.Data:SetRolled(src.key, specID, id, GetServerTime())
        end
    end
    if not quiet or ns.db.settings.announce then
        local title = ns.DescribeSource(src)
        ns.Print(L["Matched the ledger to the game's list for %s: %d item(s) changed."]:format(title, count))
    end
    ns.Fire("POOL_CHANGED", src.key)
    return count
end
