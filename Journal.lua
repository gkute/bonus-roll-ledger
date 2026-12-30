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

-- Bonus rolls give gear and tier tokens, never mounts, pets or recipes.
-- Tier tokens are "Miscellaneous - Junk" items. The curio of the last boss,
-- which turns into any tier slot, is a "Reagent - Context Token" and is not
-- given by a bonus roll.
local MISC_CLASS = Enum.ItemClass.Miscellaneous or 15
local JUNK_SUBCLASS = Enum.ItemMiscellaneousSubclass and Enum.ItemMiscellaneousSubclass.Junk or 0

local function IsCoinItem(itemID)
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if not classID then return true end
    if classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor then return true end
    return classID == MISC_CLASS and subClassID == JUNK_SUBCLASS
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

-- Whether the guide's selected instance is the one asked for (true when that
-- cannot be told).
local function SelectionIs(inst)
    if not EJ_GetInstanceInfo then return true end
    local ok, name, _, _, _, _, _, _, _, _, mapID = pcall(EJ_GetInstanceInfo)
    if not ok or not name then return true end
    local wantName, _, _, _, _, _, _, _, _, wantMap = EJ_GetInstanceInfo(inst)
    if not wantName then return true end
    return name == wantName and mapID == wantMap
end

-- Selects an instance in the guide. When the selection does not take, the
-- instance is looked for in the other tiers (a season dungeon from an older
-- expansion is not in every tier), and the tier that worked is remembered.
local tierOf = {}

local function SelectInstance(inst)
    if tierOf[inst] and EJ_SelectTier then EJ_SelectTier(tierOf[inst]) end
    EJ_SelectInstance(inst)
    if SelectionIs(inst) then return true end
    if not (EJ_SelectTier and EJ_GetNumTiers) then return false end
    for tier = EJ_GetNumTiers(), 1, -1 do
        EJ_SelectTier(tier)
        EJ_SelectInstance(inst)
        if SelectionIs(inst) then
            tierOf[inst] = tier
            return true
        end
    end
    return false
end

-- The instance a journal encounter belongs to (nil when unknown).
local encounterOwner = {}

local function EncounterOwner(enc)
    if not enc or enc == 0 or not EJ_GetEncounterInfo then return nil end
    local owner = encounterOwner[enc]
    if owner == nil then
        local _, _, _, _, _, journalInstanceID = EJ_GetEncounterInfo(enc)
        owner = tonumber(journalInstanceID) or false
        encounterOwner[enc] = owner
    end
    return owner or nil
end

-- One read of a loot list. Returns items, outOfDate — or nil and a reason.
-- A list with an item from another instance is thrown away as a whole: the
-- guide was still showing something else (a raid boss, for a dungeon).
local function ReadLoot(inst, enc, diff, classID, specID)
    if not EJ_SelectInstance or not C_EncounterJournal then return nil, "noapi" end
    if GuideOpen() then return nil, "guide" end

    local saved = SaveState()
    local items, outOfDate, foreign
    local ok, err = pcall(function()
        SelectInstance(inst)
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
            local owner = info and EncounterOwner(info.encounterID)
            if owner and owner ~= inst then foreign = true end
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
    if foreign then return nil, "foreign" end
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
        if entry.probe then entry.probe.same = 0 end
        if entry.waits > 60 then
            entry.polling = false
            entry.gaveUp = GetTime()
            return
        end
        C_Timer.After(outOfDate == "guide" and GUIDE_WAIT or POLL_INTERVAL * 2, function() Poll(key) end)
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
        ns.db.lootCache = { build = build, rev = ns.LOOT_CACHE_REV, lists = {} }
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

-- The guide lists a raid's bosses for the difficulty it is set to, and that is
-- whatever was looked at last: a dungeon difficulty on a character that never
-- opened the guide, which leaves bosses out. So the raid and a raid difficulty
-- are selected first. Mythic comes first because it lists every boss.
local RAID_DIFFS = { 16, 15, 14, 17 }

local function SelectRaid(inst)
    SelectInstance(inst)
    if EJ_IsValidInstanceDifficulty and EJ_SetDifficulty then
        for _, diff in ipairs(RAID_DIFFS) do
            if EJ_IsValidInstanceDifficulty(diff) then
                EJ_SetDifficulty(diff)
                break
            end
        end
    end
end

local function TierRaids(tier)
    EJ_SelectTier(tier)
    local found = {}
    for index = 1, 30 do
        local inst, name = EJ_GetInstanceByIndex(index, true)
        if not inst then break end
        found[#found + 1] = { inst = inst, name = name, bosses = {} }
    end

    local raids = {}
    for _, raid in ipairs(found) do
        tierOf[raid.inst] = tier
        SelectRaid(raid.inst)
        for bossIndex = 1, 30 do
            local bossName, _, enc, _, _, _, dungeonEncounterID = EJ_GetEncounterInfoByIndex(bossIndex, raid.inst)
            if not enc then break end
            raid.bosses[#raid.bosses + 1] = { kind = "raid", inst = raid.inst, enc = enc, name = bossName,
                instName = raid.name, dungeonEnc = dungeonEncounterID }
        end
        if #raid.bosses > 0 then raids[#raids + 1] = raid end
    end
    return raids
end

local function SameRaids(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i].inst ~= b[i].inst or #a[i].bosses ~= #b[i].bosses then return false end
        for j = 1, #a[i].bosses do
            if a[i].bosses[j].enc ~= b[i].bosses[j].enc then return false end
        end
    end
    return true
end

-- The raid list is read again until three reads in a row agree, because the
-- first read after logging in can come back short.
local SEASON_INTERVAL, SEASON_AGREE, SEASON_MAX_READS, SEASON_MAX_CHECKS = 1.5, 2, 10, 40

-- Returns { dungeons = {...}, raids = { { name, bosses = {...} } } }.
-- complete is false while the raid list is not final yet.
function Journal:GetSeason()
    local season = self.season
    if season and season.complete and #season.dungeons > 0 then return season end
    season = season or { dungeons = {}, raids = {}, complete = false, reads = 0, agree = 0, checks = 0 }
    self.season = season

    if #season.dungeons == 0 then
        local ok, dungeons = pcall(SeasonDungeons)
        if ok then season.dungeons = dungeons end
    end

    local now = GetTime()
    if not season.complete and EJ_GetNumTiers and not GuideOpen()
        and (not season.readAt or now - season.readAt >= 1) then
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
            season.readAt = now
            season.reads = season.reads + 1
            local changed = false
            if season.reads > 1 and SameRaids(season.raids, raids) then
                season.agree = season.agree + 1 -- the rows already shown stay as they are
            else
                changed = season.reads > 1
                season.agree = 0
                season.raids = raids
            end
            season.complete = season.agree >= SEASON_AGREE or season.reads >= SEASON_MAX_READS
            if changed then ns.Fire("LIST_READY") end
        end
    end

    -- Check again shortly, also when nothing is asking (the window may be open).
    if not season.complete and not season.timer and season.checks < SEASON_MAX_CHECKS then
        season.timer = true
        season.checks = season.checks + 1
        C_Timer.After(SEASON_INTERVAL, function()
            season.timer = nil
            if Journal.season == season then Journal:GetSeason() end
        end)
    end
    return season
end

-- The journal encounter of a boss, from the encounter ID that ENCOUNTER_END
-- reports. Looks in this season's raids first, then asks the guide.
function Journal:EncounterFor(inst, dungeonEncounterID)
    if not inst or inst == 0 or not dungeonEncounterID then return nil end
    for _, raid in ipairs(self:GetSeason().raids) do
        if raid.inst == inst then
            for _, boss in ipairs(raid.bosses) do
                if boss.dungeonEnc == dungeonEncounterID then return boss.enc end
            end
        end
    end

    local found
    local function Scan()
        for index = 1, 30 do
            local _, _, enc, _, _, _, id = EJ_GetEncounterInfoByIndex(index, inst)
            if not enc then break end
            if id == dungeonEncounterID then
                found = enc
                break
            end
        end
    end
    if GuideOpen() then
        pcall(Scan) -- leave the player's guide alone
    else
        local saved = SaveState()
        pcall(function()
            SelectRaid(inst)
            Scan()
        end)
        RestoreState(saved)
    end
    return found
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
