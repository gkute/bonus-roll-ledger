local _, ns = ...

-- Loot lists come from the Adventure Guide (Encounter Journal), filtered by
-- class and loot specialization. The journal has one global selection, so each
-- read saves it, reads, and puts it back, and nothing is read while the player
-- has the guide open.

local Journal = {}
ns.Journal = Journal

local IsSecret = ns.IsSecret

-- Items the Adventure Guide lists for a dungeon but the bonus roll never gives
-- (known from the KeystoneLoot addon's data). The player can change any of these.
local EXCLUDED_DEFAULT = {
    [151299] = true,
    [260235] = true,
    [258045] = true,
    [281227] = true,
    [275937] = true,
    [275938] = true,
}

function Journal:IsExcluded(itemID)
    local override = ns.db and ns.db.excluded[itemID]
    if override ~= nil then return override end
    return EXCLUDED_DEFAULT[itemID] or false
end

function Journal:SetExcluded(itemID, excluded)
    ns.db.excluded[itemID] = excluded and true or false
    ns.Fire("POOL_CHANGED")
end

-- Bonus rolls give gear (and tier tokens), never mounts, pets or recipes.
local function IsCoinItem(itemID)
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if not classID then return true end
    if classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor then return true end
    local token = Enum.ItemReagentSubclass and Enum.ItemReagentSubclass.ContextToken
    return classID == Enum.ItemClass.Reagent and token ~= nil and subClassID == token
end

local function GuideOpen()
    return EncounterJournal ~= nil and EncounterJournal:IsShown()
end

local function SaveState()
    local classID, specID = EJ_GetLootFilter()
    return {
        tier = EJ_GetCurrentTier and EJ_GetCurrentTier(),
        diff = EJ_GetDifficulty and EJ_GetDifficulty(),
        classID = classID,
        specID = specID,
        slot = C_EncounterJournal.GetSlotFilter and C_EncounterJournal.GetSlotFilter(),
        inst = EncounterJournal and EncounterJournal.instanceID,
        enc = EncounterJournal and EncounterJournal.encounterID,
    }
end

local function RestoreState(saved)
    pcall(function()
        if saved.tier then EJ_SelectTier(saved.tier) end
        if saved.inst then
            EJ_SelectInstance(saved.inst)
            if saved.enc then EJ_SelectEncounter(saved.enc) end
        end
        if saved.diff and saved.diff ~= 0
            and (not EJ_IsValidInstanceDifficulty or EJ_IsValidInstanceDifficulty(saved.diff)) then
            EJ_SetDifficulty(saved.diff)
        end
        EJ_SetLootFilter(saved.classID or 0, saved.specID or 0)
        if saved.slot and C_EncounterJournal.SetSlotFilter then
            C_EncounterJournal.SetSlotFilter(saved.slot)
        end
    end)
end

-- One read of a loot list. Returns items, outOfDate — or nil and a reason.
local function ReadLoot(inst, enc, diff, classID, specID)
    if not EJ_SelectInstance or not C_EncounterJournal then return nil, "noapi" end
    if GuideOpen() then return nil, "guide" end

    local saved = SaveState()
    local items, outOfDate
    local ok, err = pcall(function()
        EJ_SelectInstance(inst)
        if diff and EJ_IsValidInstanceDifficulty then
            if EJ_IsValidInstanceDifficulty(diff) then
                EJ_SetDifficulty(diff)
            elseif diff == 23 and EJ_IsValidInstanceDifficulty(ns.MYTHIC_KEYSTONE) then
                EJ_SetDifficulty(ns.MYTHIC_KEYSTONE)
            end
        end
        if enc and enc ~= 0 then EJ_SelectEncounter(enc) end
        EJ_SetLootFilter(classID or 0, specID or 0)
        if C_EncounterJournal.ResetSlotFilter then C_EncounterJournal.ResetSlotFilter() end

        items = {}
        for index = 1, (EJ_GetNumLoot() or 0) do
            local info = C_EncounterJournal.GetLootInfoByIndex(index)
            if info and info.itemID
                and (not enc or enc == 0 or not info.encounterID or info.encounterID == enc) then
                items[#items + 1] = {
                    id = info.itemID,
                    link = info.link,
                    name = info.name,
                    icon = info.icon,
                    slot = info.slot,
                    order = info.filterType,
                }
            end
        end
        outOfDate = EJ_IsLootListOutOfDate and EJ_IsLootListOutOfDate() or false
    end)
    RestoreState(saved)

    if not ok then return nil, err end
    return items, outOfDate
end

-- ── Loot lists, read until they stop changing ────────────────────────────────
-- The guide fills a filtered list in over a moment, so a list only counts as
-- final after three reads in a row agree. Final lists are saved for next time.

local lists = {}
local POLL_INTERVAL, MAX_TRIES, GUIDE_WAIT = 0.4, 15, 2

local function SameItems(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i].id ~= b[i].id then return false end
    end
    return true
end

local Poll
Poll = function(key)
    local entry = lists[key]
    if not entry or not entry.polling then return end

    local items, outOfDate = ReadLoot(entry.inst, entry.enc, entry.diff, entry.classID, entry.specID)
    if not items then
        -- The guide is open (or the read failed): wait without using up a try.
        entry.waits = (entry.waits or 0) + 1
        if entry.waits > 60 then
            entry.polling = false
            entry.gaveUp = GetTime()
            return
        end
        C_Timer.After(GUIDE_WAIT, function() Poll(key) end)
        return
    end

    local probe = entry.probe
    probe.tries = probe.tries + 1
    if probe.last and SameItems(probe.last, items) then
        probe.same = probe.same + 1
    else
        probe.same = 0
    end
    probe.last = items

    local changed = not SameItems(entry.items, items)
    if not entry.stable and changed then
        entry.items = items -- show what we have so far
        ns.Fire("LIST_UPDATED", key)
    end

    if probe.same >= 2 and not outOfDate and #items > 0 then
        entry.items = items
        entry.polling = false
        local wasStable = entry.stable
        local filled = entry.fromSaved
        entry.fromSaved = nil
        entry.stable = true
        local ids = {}
        for i = 1, #items do ids[i] = items[i].id end
        ns.db.lootCache.lists[key] = ids
        if changed or not wasStable or filled then ns.Fire("LIST_READY", key) end
        return
    end

    if probe.tries >= MAX_TRIES then
        entry.polling = false
        entry.gaveUp = GetTime()
        if not entry.stable and #entry.items > 0 then
            entry.stable = true -- usable for this session, but not saved
            ns.Fire("LIST_READY", key)
        end
        return
    end
    C_Timer.After(POLL_INTERVAL, function() Poll(key) end)
end

local function StartPoll(key)
    local entry = lists[key]
    entry.polling = true
    entry.waits = 0
    entry.probe = { tries = 0, same = 0 }
    C_Timer.After(0, function() Poll(key) end)
end

-- Item data arriving means a list may still be filling in: start counting again.
ns.On("EJ_LOOT_DATA_RECIEVED", function()
    for _, entry in pairs(lists) do
        if entry.polling and entry.probe then entry.probe.same = 0 end
    end
end)

local function JournalDifficulty(src)
    if src.kind == "raid" then return src.diff end
    if src.kind == "mplus" then return 23 end -- season dungeon loot is listed under Mythic
    return nil
end

-- Returns the unfiltered journal list for a class and specialization:
-- items (may still be filling in), whether it is final, and its cache key.
function Journal:GetList(src, classID, specID)
    local diff = JournalDifficulty(src)
    if not diff or not src.inst or src.inst == 0 or not ns.db then return nil, false end
    if src.kind == "raid" and src.enc == 0 then return nil, false end

    local enc = src.kind == "raid" and src.enc or 0
    local key = table.concat({ src.inst, enc, diff, classID or 0, specID or 0 }, ":")
    local entry = lists[key]
    if not entry then
        entry = { inst = src.inst, enc = enc, diff = diff, classID = classID, specID = specID,
            items = {}, stable = false }
        lists[key] = entry
        local cached = ns.db.lootCache.lists[key]
        if type(cached) == "table" and #cached > 0 then
            for i = 1, #cached do entry.items[i] = { id = cached[i] } end
            entry.stable = true
            entry.fromSaved = true -- IDs only until the first read of this session
        end
        StartPoll(key) -- also re-checks a saved list once per session and fills in item links
    elseif not entry.stable and not entry.polling and GetTime() - (entry.gaveUp or 0) > 30 then
        StartPoll(key)
    end
    return entry.items, entry.stable, key
end

-- The bonus roll pool for one of the player's loot specializations: the journal
-- list without non-gear and without items marked "not in the bonus pool".
-- With includeExcluded the excluded items are returned too (flagged).
function Journal:GetPool(src, specID, includeExcluded, classID)
    classID = classID or ns.PlayerClass()
    local items, stable = self:GetList(src, classID, specID)
    if not items then return nil, false end
    local pool = {}
    for i = 1, #items do
        local item = items[i]
        if IsCoinItem(item.id) then
            local excluded = self:IsExcluded(item.id)
            if not excluded then
                pool[#pool + 1] = item
            elseif includeExcluded then
                pool[#pool + 1] = { id = item.id, link = item.link, name = item.name, icon = item.icon,
                    slot = item.slot, order = item.order, excluded = true }
            end
        end
    end
    return pool, stable
end

function Journal:ClearCache()
    lists = {}
    if ns.db then
        local _, build = GetBuildInfo()
        ns.db.lootCache = { build = build, lists = {} }
    end
    self.season = nil
    ns.Fire("LIST_READY")
end

-- ── This season's dungeons and raid bosses, for the loot browser ──────────────

local function SeasonDungeons()
    local dungeons = {}
    local maps = C_ChallengeMode and C_ChallengeMode.GetMapTable and C_ChallengeMode.GetMapTable() or {}
    for _, challengeMapID in ipairs(maps) do
        local name, _, _, texture, _, mapID = C_ChallengeMode.GetMapUIInfo(challengeMapID)
        local inst = mapID and C_EncounterJournal.GetInstanceForGameMap
            and C_EncounterJournal.GetInstanceForGameMap(mapID)
        if inst and inst ~= 0 then
            dungeons[#dungeons + 1] = { kind = "mplus", inst = inst, name = name, icon = texture }
        end
    end
    table.sort(dungeons, function(a, b) return (a.name or "") < (b.name or "") end)
    return dungeons
end

local function TierRaids(tier)
    local raids = {}
    EJ_SelectTier(tier)
    for index = 1, 30 do
        local inst, name = EJ_GetInstanceByIndex(index, true)
        if not inst then break end
        local raid = { inst = inst, name = name, bosses = {} }
        for bossIndex = 1, 30 do
            local bossName, _, enc = EJ_GetEncounterInfoByIndex(bossIndex, inst)
            if not enc then break end
            raid.bosses[#raid.bosses + 1] = { kind = "raid", inst = inst, enc = enc, name = bossName, instName = name }
        end
        if #raid.bosses > 0 then raids[#raids + 1] = raid end
    end
    return raids
end

-- Returns { dungeons = {...}, raids = { { name, bosses = {...} } } }.
-- complete is false while the raid list could not be read yet.
function Journal:GetSeason()
    local season = self.season
    if season and season.complete and #season.dungeons > 0 then return season end
    season = season or { dungeons = {}, raids = {}, complete = false }
    self.season = season

    if #season.dungeons == 0 then
        local ok, dungeons = pcall(SeasonDungeons)
        if ok then season.dungeons = dungeons end
    end

    if not season.complete and EJ_GetNumTiers and not GuideOpen() then
        local saved = SaveState()
        local ok, raids = pcall(function()
            -- The last tier is "Current Season"; fall back to the one before it.
            local tiers = EJ_GetNumTiers()
            local found = TierRaids(tiers)
            if #found == 0 and tiers > 1 then found = TierRaids(tiers - 1) end
            return found
        end)
        RestoreState(saved)
        if ok and raids then
            season.raids = raids
            season.complete = true
        end
    end
    return season
end

-- ── The Nebulous Voidcache tooltip ───────────────────────────────────────────
-- Hovering the chest on the bonus roll window shows the items the current loot
-- specialization can still receive. Returns the tooltip's lines as a set of
-- cleaned strings, and how many there were.

local function CleanLine(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    text = text:gsub("^%s+", ""):gsub("^%-%s*", ""):gsub("^\226\128\162%s*", "")
    return (text:gsub("%s+$", ""))
end

function Journal:ReadVoidcache(displayItemID, itemContext, keyLevel)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    if not displayItemID or displayItemID == 0 then return nil end
    local level = (keyLevel and keyLevel > 0) and keyLevel or nil
    local ok, data = pcall(C_TooltipInfo.GetItemByID, displayItemID, nil, itemContext, level)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end

    local set, count = {}, 0
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and not IsSecret(text) then
            local clean = CleanLine(text)
            if clean ~= "" then
                set[clean] = true
                count = count + 1
            end
        end
    end
    return set, count
end
