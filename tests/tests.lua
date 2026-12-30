local ADDON_DIR, HARNESS, FILES = ...
local T = loadfile(HARNESS)(ADDON_DIR, FILES)
local ns = T.ns
local out = T.realPrint
local passed, failed = 0, 0
local function check(label, cond, detail)
    if cond then passed = passed + 1 else failed = failed + 1; out("FAIL: " .. label .. (detail and ("  -> " .. tostring(detail)) or "")) end
end
local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::80:::::|h[Item " .. id .. "]|h|r" end
local function ids(list) local t = {} for _, e in ipairs(list) do t[#t + 1] = e.item and e.item.id or e.id end return table.concat(t, ",") end
local function ejState() local e = T.EJ return table.concat({ tostring(e.tier), tostring(e.classID), tostring(e.specID), tostring(e.slot) }, "|") end

-- login
T.fire("ADDON_LOADED", "SomethingElse")
T.fire("ADDON_LOADED", "BonusRollLedger")
T.fire("PLAYER_LOGIN")
check("db created", BonusRollLedgerDB and ns.db and ns.char)
check("version falls back to dev", ns.version == "dev", ns.version)
check("loot spec resolves 0 to current spec", ns.LootSpecID() == 250, ns.LootSpecID())
check("class specs", #ns.ClassSpecs() == 3)
local ejBefore = ejState()

-- main window, loot tab
SlashCmdList.BONUSROLLLEDGER("")
local W = ns.Window
check("window open", W.frame and W.frame:IsShown())
T.tick(3)
check("season dungeons+raid listed", #W.sourceList.data == 5, #W.sourceList.data) -- header, dungeon, header, 2 bosses
check("first source selected is the dungeon", W.sel and W.sel.kind == "mplus")
check("dungeon pool for Blood", ids(W.itemList.data) == "4001,4002,4003,4004" or #W.itemList.data == 4, ids(W.itemList.data))
check("EJ state restored after reads", ejState() == ejBefore, ejState() .. " vs " .. ejBefore)
check("list persisted to cache", ns.db.lootCache.lists["1100:0:23:6:250"] ~= nil)

-- add past rolls by hand
local row = W.itemList.rows[1]
local firstID = row.itemID
T.hover(row)
T.click(row)
T.tick(0.2)
check("manual mark stored", ns.Data:IsRolled("M:1100:H", 250, firstID))
check("manual history entry", #ns.char.history == 1 and ns.char.history[1].manual == true)
check("manual mark is per spec", not ns.Data:IsRolled("M:1100:H", 251, firstID))
-- the row moved to the bottom (rolled items sort last); find and unmark it
local found
for _, r in ipairs(W.itemList.rows) do if r:IsShown() and r.itemID == firstID then found = r end end
check("rolled row drawn as rolled", found and found.state.rolled)
T.click(found)
T.tick(0.2)
check("manual unmark", not ns.Data:IsRolled("M:1100:H", 250, firstID) and #ns.char.history == 0)
-- marking everything by hand must NOT start the list over
for _, id in ipairs({ 4001, 4002, 4003, 4004 }) do ns.Data:SetManual(W:CurrentSource(), 250, id, true) end
T.tick(2)
check("manual full list does not reset", ns.Data:IsRolled("M:1100:H", 250, 4001) and ns.Data:IsRolled("M:1100:H", 250, 4004))
ns.Data:ResetPool("M:1100:H", nil)
ns.char.history = {}

-- exclude / include via right-click
row = W.itemList.rows[1]
local exID = row.itemID
T.click(row, "RightButton")
T.tick(0.2)
check("excluded item leaves pool", ns.Journal:IsExcluded(exID) and #ns.Journal:GetPool(W:CurrentSource(), 250) == 3)
ns.Journal:SetExcluded(exID, false)

-- pick a raid boss, change difficulty and spec
for _, r in ipairs(W.sourceList.rows) do if r.entry and r.entry.enc == 2001 then T.click(r) end end
T.tick(3)
check("boss selected", W:CurrentSource().key == "R:2001:15", W:CurrentSource().key)
check("boss pool Blood excludes non-gear", ids(W.itemList.data):find("3999") == nil and #W.itemList.data == 3, ids(W.itemList.data))
T.click(W.diffPicker.buttons[4])
T.tick(3)
check("mythic difficulty", W:CurrentSource().key == "R:2001:16")
T.click(W.specPicker.buttons[2])
T.tick(3)
check("frost pool", W.spec == 251 and #W.itemList.data == 3)
T.click(W.diffPicker.buttons[3]); T.click(W.specPicker.buttons[1]); T.tick(1)

-- tabs
T.click(W.tabs.buttons[2]); T.tick(0.2)
check("history tab", W.tab == "history" and W.pages.history:IsShown())
T.click(W.tabs.buttons[3]); T.tick(0.2)
check("characters tab", W.tab == "chars" and #W.charList.data == 1)
T.click(W.tabs.buttons[4]); T.tick(0.2)
check("settings tab", W.tab == "settings")
for _, c in ipairs(W.pages.settings.controls) do T.hover(c); T.click(c); T.click(c) end
T.click(W.tabs.buttons[1]); T.tick(0.2)

-- preview
SlashCmdList.BONUSROLLLEDGER("test")
T.tick(1)
check("preview panel shown", ns.Panel.frame and ns.Panel.frame:IsShown())
check("preview has rows", #ns.Panel.frame.list.data > 0, #ns.Panel.frame.list.data)
for _, side in ipairs({ "LEFT", "ABOVE", "BELOW", "RIGHT" }) do ns.db.settings.panel.side = side; ns.Fire("SETTINGS"); T.tick(0.3) end
SlashCmdList.BONUSROLLLEDGER("test")
T.tick(0.5)
check("preview closed", not ns.Panel.frame:IsShown())

-- a real prompt: Heroic Boss One, Blood
T.voidcache = function(display, spec)
    spec = spec == 0 and 250 or spec
    if display == 268459 then return ({ [250] = { 3001, 3002, 3003 }, [251] = { 3002, 3003, 3004 }, [252] = { 3002, 3003, 3004 } })[spec] end
end
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0)
T.tick(0.5)
local P = ns.Panel
check("panel shown on prompt", P.frame:IsShown())
check("panel source is the boss", P.src and P.src.key == "R:2001:15", P.src and P.src.key)
check("panel lists 3 items", #P.frame.list.data == 3, #P.frame.list.data)
check("source remembered for later checks", ns.db.sources["R:2001:15"] and ns.db.sources["R:2001:15"].display == 268459)
T.tick(5)
check("game check agrees", ns.Check:Get("R:2001:15", 250) ~= nil)
check("no differences", select(2, ns.Check:Differences(P.src, 250, ns.Journal:GetPool(P.src, 250))) == 0)

-- roll: press, result
T.fire("BONUS_ROLL_STARTED")
BonusRollFrame.state = "rolling"
T.fire("BONUS_ROLL_RESULT", "item", link(3002), 1, 250, 0, false, 3418, false, false)
BonusRollFrame.state = "slowing"
T.tick(0.5)
local h = ns.char.history[#ns.char.history]
check("roll recorded", h and h.item == 3002 and h.spec == 250 and h.pool == "R:2001:15" and h.diff == 15 and h.pressSpec == 250 and h.cost == 2, h and h.pool)
check("roll names boss and difficulty", h and h.title == "Boss One" and h.sub:find("Heroic"), h and (h.title .. "/" .. h.sub))
check("item marked for Blood only", ns.Data:IsRolled("R:2001:15", 250, 3002) and not ns.Data:IsRolled("R:2001:15", 251, 3002))
check("other difficulty untouched", not ns.Data:IsRolled("R:2001:16", 250, 3002))
check("panel still up during animation", P.frame:IsShown())
BonusRollFrame.state = "finishing"; BonusRollFrame.__shown = false
T.tick(0.5)
check("panel hidden after roll", not P.frame:IsShown())

-- Frost rolls one, then Blood finishes: ALL rule clears Frost too
local src = ns.MakeSource({ kind = "raid", inst = 1001, enc = 2001, diff = 15 })
ns.Data:RecordRoll(src, 3004, link(3004), 251, nil)
ns.Data:RecordRoll(src, 3001, link(3001), 250, nil)
T.tick(2)
check("not reset before list is complete", ns.Data:IsRolled("R:2001:15", 250, 3001))
ns.Data:RecordRoll(src, 3003, link(3003), 250, nil)
T.tick(3)
check("ALL rule: Blood list starts over", not ns.Data:IsRolled("R:2001:15", 250, 3001))
check("ALL rule: Frost list starts over too", not ns.Data:IsRolled("R:2001:15", 251, 3004))
check("cycle counted", ns.char.cycles["R:2001:15"] == 1)
check("history untouched by reset", #ns.char.history == 4, #ns.char.history)
SlashCmdList.BONUSROLLLEDGER("undo")
check("undo restores marks", ns.Data:IsRolled("R:2001:15", 250, 3001) and ns.Data:IsRolled("R:2001:15", 251, 3004))

-- SPEC rule
ns.db.settings.resetRule = "SPEC"
ns.Data:CheckCycle(src, 250, 0)
T.tick(1)
check("SPEC rule: Blood starts over", not ns.Data:IsRolled("R:2001:15", 250, 3001))
check("SPEC rule: Frost keeps its mark", ns.Data:IsRolled("R:2001:15", 251, 3004))
ns.db.settings.resetRule = "ALL"

-- delete history entry clears its mark
local frostEntry
for _, e in ipairs(ns.char.history) do if e.spec == 251 then frostEntry = e end end
ns.Data:DeleteHistory(frostEntry)
check("delete history clears mark", not ns.Data:IsRolled("R:2001:15", 251, 3004) and #ns.char.history == 3)

-- loot spec swap while a prompt is up; game list disagrees with ledger
T.tick(40) -- past the post-roll suppression
ns.Data:SetRolled("R:2001:15", 251, 3002, 12345)           -- ledger thinks Frost rolled 3002
T.voidcache = function(display, spec)                       -- game: Frost can still get 3002 and 3003, not 3004
    spec = spec == 0 and 250 or spec
    return ({ [250] = { 3001, 3002, 3003 }, [251] = { 3002, 3003 }, [252] = { 3002, 3003, 3004 } })[spec]
end
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0)
T.tick(0.5)
T.click(P.frame.specs.buttons[2]) -- switch loot spec to Frost from the panel
check("loot spec switched from panel", GetLootSpecialization() == 251)
T.tick(0.5)
check("panel follows loot spec", ids(P.frame.list.data):find("3004") ~= nil, ids(P.frame.list.data))
T.tick(6)
local diffs, n = ns.Check:Differences(P.src, 251, ns.Journal:GetPool(P.src, 251))
check("differences found", n == 2 and diffs[3002] == "available" and diffs[3004] == "gone", n)
check("apply button offered", P.frame.apply:IsShown())
T.click(P.frame.apply)
T.tick(0.5)
check("apply: 3002 unmarked, 3004 marked", not ns.Data:IsRolled("R:2001:15", 251, 3002) and ns.Data:IsRolled("R:2001:15", 251, 3004))

-- stale tooltip (lists an item Frost cannot loot) is rejected
ns.Check:Suppress("R:2001:15"); T.tick(31)
T.voidcache = function() return { 3001, 3002 } end -- 3001 is Blood-only: looks like the previous spec's list
ns.Fire("SPEC_CHANGED"); T.tick(8)
check("stale tooltip rejected", ns.Check:Get("R:2001:15", 251) == nil)

-- AUTO mode corrects by itself
ns.db.settings.gameCheck = "AUTO"
T.voidcache = function() return { 3002 } end
ns.Fire("SPEC_CHANGED"); T.tick(8)
check("auto: ledger matches game", not ns.Data:IsRolled("R:2001:15", 251, 3002) and ns.Data:IsRolled("R:2001:15", 251, 3003) and ns.Data:IsRolled("R:2001:15", 251, 3004))
ns.db.settings.gameCheck = "SHOW"
BonusRollFrame.__shown = false; T.tick(0.5)
SetLootSpecialization(0)

-- Mythic+ prompt, key level 12
T.instance = { "Test Dungeon", "party", 8, "Mythic Keystone", 5, 0, false, 9001 }
T.fire("CHALLENGE_MODE_COMPLETED")
BonusRollFrame_StartBonusRoll(600, "Bonus roll", 180, 3418, 1, 8, 268470, 190, 12)
T.tick(1)
check("m+ source", P.src and P.src.key == "M:1100:H" and P.src.level == 12, P.src and P.src.key)
check("m+ panel lists dungeon loot", #P.frame.list.data == 4, #P.frame.list.data)
T.fire("BONUS_ROLL_STARTED")
T.fire("BONUS_ROLL_RESULT", "item", link(4002), 1, 0, 0, false, 3418, false, false) -- specID 0: falls back to press spec
h = ns.char.history[#ns.char.history]
check("m+ roll recorded with key level", h.item == 4002 and h.kind == "mplus" and h.level == 12 and h.spec == 250 and h.sub == "Mythic+ 12", h.sub)
BonusRollFrame.__shown = false; T.tick(0.5)
-- low key goes to the other list
BonusRollFrame_StartBonusRoll(600, "Bonus roll", 180, 3418, 1, 8, 268470, 190, 7)
T.tick(0.5)
check("m+ low key bracket", P.src.key == "M:1100:L", P.src.key)
BonusRollFrame.__shown = false; T.tick(0.5)

-- unknown activity (delve): recorded, no loot list
T.instance = { "Some Delve", "scenario", 208, "Delve", 5, 0, false, 7777 }
BonusRollFrame_StartBonusRoll(700, "Bonus roll", 180, 3418, 1, 208, 270000, 50, 0)
T.tick(0.5)
check("other source", P.src.kind == "other" and P.src.key == "O:270000:208", P.src.key)
check("other shows message", P.frame.empty:IsShown() and #P.frame.list.data == 0)
T.fire("BONUS_ROLL_RESULT", "item", link(5001), 1, 250)
check("other roll recorded", ns.char.history[#ns.char.history].item == 5001)
T.fire("BONUS_ROLL_RESULT", "money", nil, 100, 0) -- non-item result ignored
T.fire("BONUS_ROLL_RESULT", "item", link(5002), 1, 250, 0, false, 0, true) -- secondary result ignored
check("non-item and secondary ignored", ns.char.history[#ns.char.history].item == 5001)
BonusRollFrame.__shown = false; T.tick(0.5)

-- raid prompt without an encounter id falls back to the last kill
T.instance = { "Test Raid", "raid", 16, "Mythic", 20, 0, false, 8001 }
T.journalFor[556] = { 1001, 0 }
T.fire("ENCOUNTER_END", 9102, "Boss Two", 16, 20, 1)
BonusRollFrame_StartBonusRoll(556, "Bonus roll", 180, 3418, 2, 0, 268460, 96, 0)
T.tick(0.5)
check("last kill fallback + instance difficulty", P.src.key == "R:2002:16", P.src.key)
BonusRollFrame.__shown = false; T.tick(0.5)

-- unloaded item names do not recurse forever
T.unnamed[3101] = true
for _, r in ipairs(W.sourceList.rows) do if r.entry and r.entry.enc == 2002 then T.click(r) end end
T.tick(3)
check("unnamed item row drawn", #W.itemList.data == 2)
T.unnamed = {}

-- history tab with data, delete through the popup
T.click(W.tabs.buttons[2]); T.tick(0.3)
local count = #ns.char.history
check("history rows", #W.historyList.data == count and count > 0, count)
T.hover(W.historyList.rows[1])
T.click(W.historyList.rows[1], "RightButton")
T.tick(0.3)
check("history delete via popup", #ns.char.history == count - 1)

-- guide open: nothing is read, state untouched
EncounterJournal = CreateFrame("Frame"); EncounterJournal.instanceID = 1001
local before, reads = ejState(), T.ejReads
ns.Journal:ClearCache()
local items = ns.Journal:GetList(ns.MakeSource({ kind = "raid", inst = 1001, enc = 2002, diff = 14 }), 6, 250)
T.tick(5)
check("guide open: no reads", T.ejReads == reads and ejState() == before)
EncounterJournal:Hide()
T.tick(5)
items = ns.Journal:GetList(ns.MakeSource({ kind = "raid", inst = 1001, enc = 2002, diff = 14 }), 6, 250)
check("guide closed: list arrives", #items == 2, #items)
check("guide selection restored", T.EJ.inst == 1001, tostring(T.EJ.inst))

-- season list: a short first read is corrected, and the selection survives it
T.ejShort = true
W.frame:Hide(); W:Show("loot")
ns.Journal:ClearCache()
T.tick(0.2)
check("short read: one boss shown for now", #W.sourceList.data == 4, #W.sourceList.data)
check("short read: not final", not ns.Journal.season.complete)
for _, entry in ipairs(W.sourceList.data) do
    if entry.enc == 2001 then W.sel = entry end
end
T.ejShort = false
T.tick(2)
check("season read again: both bosses listed", #W.sourceList.data == 5, #W.sourceList.data)
local selShown = false
for _, entry in ipairs(W.sourceList.data) do
    if entry == W.sel then selShown = true end
end
check("season read again: selection kept", selShown and W.sel.enc == 2001, tostring(W.sel and W.sel.enc))
T.tick(6)
check("season list final after agreeing reads", ns.Journal.season.complete and ns.Journal.season.reads <= 5,
    tostring(ns.Journal.season.reads))
local seasonReads = ns.Journal.season.reads
T.tick(5)
check("final season list is not read again", ns.Journal.season.reads == seasonReads)
check("journal state restored after the season reads", ejState() == before, ejState())

-- a dungeon read never returns the loot of a raid boss the guide is still on
local function idList(list)
    local out = {}
    for i = 1, #list do out[i] = list[i].id end
    return table.concat(out, ",")
end
local dungeonSrc = ns.MakeSource({ kind = "mplus", inst = 1100, diff = ns.MYTHIC_KEYSTONE, tier = "H" })
W.frame:Hide()
EJ_SelectInstance(1001); EJ_SelectEncounter(2001)
EncounterJournal.instanceID, EncounterJournal.encounterID = 1001, 2001
T.EJ.tier = 2; T.ejTiered = true
ns.Journal:ClearCache()
ns.Journal:GetList(dungeonSrc, 6, 250)
T.tick(3)
local dungeonItems, dungeonStable = ns.Journal:GetList(dungeonSrc, 6, 250)
check("dungeon outside the guide's tier: its own loot", dungeonStable and idList(dungeonItems) == "4001,4002,4003,4004",
    idList(dungeonItems))
check("guide tier and boss put back", T.EJ.tier == 2 and T.EJ.inst == 1001 and T.EJ.enc == 2001,
    T.EJ.tier .. " " .. tostring(T.EJ.inst) .. " " .. tostring(T.EJ.enc))
T.ejTiered = false; T.ejStuck = true
ns.Journal:ClearCache()
ns.Journal:GetList(dungeonSrc, 6, 250)
T.tick(5)
dungeonItems, dungeonStable = ns.Journal:GetList(dungeonSrc, 6, 250)
check("guide stuck on a raid boss: no raid loot shown for the dungeon", #dungeonItems == 0 and not dungeonStable,
    idList(dungeonItems))
check("guide stuck on a raid boss: nothing saved", ns.db.lootCache.lists["1100:0:23:6:250"] == nil)
T.ejStuck = false
T.tick(4)
dungeonItems, dungeonStable = ns.Journal:GetList(dungeonSrc, 6, 250)
check("guide free again: the dungeon list arrives", dungeonStable and idList(dungeonItems) == "4001,4002,4003,4004",
    idList(dungeonItems))
-- tier tokens are in the pool, the curio is not
local tokenSrc = ns.MakeSource({ kind = "raid", inst = 1001, enc = 2002, diff = 15 })
ns.Journal:GetPool(tokenSrc, 253, false, 3)
T.tick(3)
local tokenPool = ns.Journal:GetPool(tokenSrc, 253, false, 3)
check("tier token in the pool, curio left out", idList(tokenPool) == "3103,3997", idList(tokenPool))
check("saved lists carry the revision", ns.db.lootCache.rev == ns.LOOT_CACHE_REV and ns.LOOT_CACHE_REV == 2)
T.EJ.tier = 3
EncounterJournal.encounterID = nil
W:Show("loot"); T.tick(0.3)


-- reward level in tooltips (links as the game writes real bonus roll rewards)
local R = ns.Reward
local function src(diff, enc) return ns.MakeSource({ kind = "raid", inst = 1001, enc = enc or 2001, diff = diff }) end
local function item(id) return { id = id, link = link(id) } end
local l, info = R:Tooltip(src(16), item(3001))
check("mythic boss: Myth 6/6 link", info.label == "Myth 6/6" and l == "item:3001::::::::90:::96:2:13335:12854", l)
l, info = R:Tooltip(src(15), item(3001))
check("heroic boss: Heroic tag, Myth 1/6", info.label == "Myth 1/6" and l == "item:3001::::::::90:::95:2:13334:12849", l)
l, info = R:Tooltip(src(14), item(3001))
check("normal boss: Normal tag, Hero 1/6", info.label == "Hero 1/6" and l == "item:3001::::::::90:::93:2:13333:12841", l)
l, info = R:Tooltip(src(16, 2895), item(3001))
check("last boss mythic: 9/6", info.label == "Myth 9/6" and l == "item:3001::::::::90:::96:2:13335:13848", l)
check("reward text has the item level", R:Text(info) == "Myth 9/6 (item level 344)", R:Text(info))
l, info = R:Tooltip(src(15, 2895), item(3001))
check("last boss heroic is Myth 1/6", info.label == "Myth 1/6" and l:find(":95:2:13334:12849$") ~= nil, l)
l = R:Tooltip(src(16, 2895), item(268265))
check("neck: socket and its own effect, mythic", l == "item:268265::::::::90:::96:4:13668:13335:13848:13987", l)
l = R:Tooltip(src(15, 2895), item(271875))
check("leather head: its own effect, heroic", l == "item:271875::::::::90:::95:3:13334:12849:13847", l)
l = R:Tooltip(src(16, 2895), item(271878))
check("plate legs: its own effect, mythic", l == "item:271878::::::::90:::96:3:13335:13848:13708", l)
l = R:Tooltip(src(16), item(3998))
check("ring: socket", l == "item:3998::::::::90:::96:3:13668:13335:12854", l)
l, info = R:Tooltip(src(17), item(3001))
check("LFR: unknown reward, plain tooltip", l == nil and info == nil)
l, info = R:Tooltip(ns.MakeSource({ kind = "mplus", inst = 1100, level = 12 }), item(4001))
check("m+ 12: Myth 1/6 link without a tag", l == "item:4001::::::::90:::190:1:12849" and info.label == "Myth 1/6" and info.ilvl == 318, tostring(l))
l, info = R:Tooltip(ns.MakeSource({ kind = "mplus", inst = 1100, level = 10 }), item(3998))
check("m+ 10 ring: socket", l == "item:3998::::::::90:::190:2:13668:12849", tostring(l))
l, info = R:Tooltip(ns.MakeSource({ kind = "mplus", inst = 1100, tier = "H" }), item(4001))
check("m+ list for +10 and above: Myth 1/6", l == "item:4001::::::::90:::190:1:12849" and info.label == "Myth 1/6", tostring(l))
l, info = R:Tooltip(ns.MakeSource({ kind = "mplus", inst = 1100, level = 7 }), item(4001))
check("m+ 7: no reward level claimed", l == nil and info == nil)
l, info = R:Tooltip(ns.MakeSource({ kind = "mplus", inst = 1100, tier = "L" }), item(4001))
check("m+ list for +9 and below: no reward level claimed", l == nil and info == nil)
l, info = R:Tooltip(src(16), { id = 3001 })
check("works before the journal link has arrived", l == "item:3001::::::::90:::96:2:13335:12854", tostring(l))
-- through the UI: hovering a row in the loot browser on Mythic
T.click(W.tabs.buttons[1]); T.tick(0.3)
for _, r in ipairs(W.sourceList.rows) do if r.entry and r.entry.enc == 2001 then T.click(r) end end
T.click(W.diffPicker.buttons[4]); T.tick(3)
local hovered
for _, r in ipairs(W.itemList.rows) do if r:IsShown() and r.itemID == 3001 then hovered = r end end
T.lastHyperlink = nil
T.hover(hovered)
check("hover shows the reward link", T.lastHyperlink == "item:3001::::::::90:::96:2:13335:12854", tostring(T.lastHyperlink))
ns.db.settings.rewardTooltips = false
T.hover(hovered)
check("setting off: journal link", T.lastHyperlink == link(3001), tostring(T.lastHyperlink))
ns.db.settings.rewardTooltips = true

-- other characters: an alt of another class
local alt = { name = "Alt", realm = "Realm", classID = 11, classFile = "DRUID", history = {}, pools = {}, cycles = {}, lastSeen = 1800000000 }
ns.db.chars["Alt-Realm"] = alt
local chars = ns.Characters()
check("two characters, the played one first", #chars == 2 and chars[1].key == ns.charKey and chars[2].key == "Alt-Realm")
check("character name carries the class colour", ns.CharName(alt, "Alt-Realm", true) == "|cffff7d0aAlt - Realm|r", ns.CharName(alt, "Alt-Realm", true))
local menu = W:CharMenu(W.charButton)
check("menu: heading and both characters", menu and menu:IsShown() and menu.rows[1].item.header and menu.rows[3].item.text:find("Alt") ~= nil)
check("menu marks the character on show", menu.rows[2].item.checked and not menu.rows[3].item.checked)
T.click(menu.rows[3]); T.tick(3)
check("menu closes on pick", not menu:IsShown())
local _, shownKey, own = W:Char()
check("window shows the alt", shownKey == "Alt-Realm" and not own and W.spec == 102, tostring(shownKey) .. " " .. tostring(W.spec))
check("button names the alt", W.charButton.label:GetText():find("Alt") ~= nil)
local shownSpecs = 0
for _, b in ipairs(W.specPicker.buttons) do if b:IsShown() then shownSpecs = shownSpecs + 1 end end
check("the alt's four specs are offered", shownSpecs == 4, shownSpecs)
T.click(W.specPicker.buttons[3]); T.tick(3)
check("alt list read for its own class and spec", W.spec == 104 and ids(W.itemList.data) == "3001,3004", ids(W.itemList.data))
check("alt list cached under its class", ns.db.lootCache.lists["1001:2001:16:11:104"] ~= nil)
local before = #ns.char.history
T.click(W.itemList.rows[1]); T.tick(0.3)
check("mark saved for the alt only", ns.Data:IsRolled("R:2001:16", 104, 3001, alt) and not ns.Data:IsRolled("R:2001:16", 104, 3001))
check("history entry belongs to the alt", #alt.history == 1 and alt.history[1].manual and #ns.char.history == before)
check("counts for the alt", select(1, ns.Data:Counts(W:CurrentSource(), 104, alt)) == 1)
T.click(W.tabs.buttons[2]); T.tick(0.3)
check("history tab shows the alt's rolls", #W.historyList.data == 1)
T.click(W.tabs.buttons[3]); T.tick(0.3)
check("characters tab lists both", #W.charList.data == 2)
local altRow
for _, r in ipairs(W.charList.rows) do if r:IsShown() and r.entry.key == "Alt-Realm" then altRow = r end end
local ownRow
for _, r in ipairs(W.charList.rows) do if r:IsShown() and r.entry.key == ns.charKey then ownRow = r end end
ns.db.rollCost = nil
W:RefreshChars()
check("played character: rolls it can pay for", ns.char.coins == 5 and ownRow.rolls:GetText() == "5", tostring(ns.char.coins) .. " " .. tostring(ownRow.rolls:GetText()))
check("alt not played yet: unknown", ns.RollsAvailable(alt) == nil and altRow.rolls:GetText() == "-", tostring(altRow.rolls:GetText()))
T_COINS = 7
T.fire("CURRENCY_DISPLAY_UPDATE", 3418); T.tick(0.3)
check("currency change is picked up", ns.char.coins == 7 and ownRow.rolls:GetText() == "7", tostring(ownRow.rolls:GetText()))
ns.db.rollCost = 2
check("a dearer roll: fewer rolls", ns.RollsAvailable(ns.char) == 3 and select(2, ns.RollsAvailable(ns.char)) == 7)
ns.db.rollCost = nil
alt.coins = 0
W:RefreshChars()
check("alt with no currency shows 0", altRow.rolls:GetText() == "0")
T_COINS = nil
T.fire("CURRENCY_DISPLAY_UPDATE", 3418); T.tick(0.3)
T.hover(ownRow)
T.hover(altRow)
T.click(altRow, "RightButton")
menu = ns.W.Menu(altRow, {}, 10) or menu -- same owner: closes it again; reopen to read the rows
T.click(altRow, "RightButton")
local labels = {}
for _, r in ipairs(menu.rows) do if r:IsShown() then labels[#labels + 1] = r.item.text end end
check("row menu offers erase and remove", #labels == 4, table.concat(labels, "|"))
T.click(menu.rows[3]); T.tick(0.3) -- erase (the test popup accepts at once)
check("erase clears the alt's data, keeps the alt", #alt.history == 0 and next(alt.pools) == nil and ns.db.chars["Alt-Realm"] ~= nil)
T.click(altRow, "RightButton")
T.click(menu.rows[4]); T.tick(0.3) -- remove
check("alt removed", ns.db.chars["Alt-Realm"] == nil and #W.charList.data == 1)
check("window falls back to the played character", select(2, W:Char()) == ns.charKey)
check("the played character cannot be removed", ns.Data:RemoveCharacter(ns.charKey) == false)
T.click(W.charList.rows[1]); T.tick(0.5)
check("clicking a character opens its loot tables", W.tab == "loot")
ns.db.chars["Alt-Realm"] = alt
W:SetChar("Alt-Realm")
check("an open window keeps the picked character", select(2, W:Char()) == "Alt-Realm")
W.frame:Hide()
W:Show(); T.tick(0.3)
check("closing and reopening keeps the picked character", select(2, W:Char()) == "Alt-Realm" and W.charButton.label:GetText():find("Alt") ~= nil)
ns.Data:RemoveCharacter("Alt-Realm"); T.tick(0.3)
check("removing the picked character goes back to the played one", select(2, W:Char()) == ns.charKey)

-- confirmation before a bonus roll
local RC = ns.RollConfirm
local rollButton = BonusRollFrame.PromptFrame.RollButton
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0)
T.tick(0.3)
check("option off: Roll button is not guarded", RC.guards[rollButton] == nil or not RC.guards[rollButton]:IsShown())
ns.db.settings.confirmRoll = true
T.tick(0.2)
local guard = RC.guards[rollButton]
check("option on: Roll button is guarded", guard and guard:IsShown())
T.hover(guard)
T.click(guard)
check("first press opens the summary", RC.box and RC.box:IsShown())
check("summary names the boss", RC.box.title:GetText() == "Boss One", RC.box.title:GetText())
check("summary shows the cost", RC.box.rows.cost.value:GetText():find("2 x") and RC.box.rows.cost.value:GetText():find("Nebulous Voidcore") and RC.box.rows.cost.value:GetText():find("you have 5"), RC.box.rows.cost.value:GetText())
check("summary shows what is left", RC.box.rows.left.value:IsShown() and RC.box.rows.left.value:GetText():find(" of 3"), RC.box.rows.left.value:GetText())
check("summary shows the reward", RC.box.rows.reward.value:GetText() == "Myth 1/6 (item level 318)", RC.box.rows.reward.value:GetText())
check("a double click does not get through", guard:IsShown())
T.tick(0.6)
check("then the Roll button is free", not guard:IsShown() and RC:Unlocked())
T.tick(16)
check("guard returns when Roll is not pressed", guard:IsShown() and not RC.box:IsShown())
T.click(guard); T.tick(0.6)
T.click(RC.box.cancel); T.tick(0.2)
check("cancel guards the button again", guard:IsShown() and not RC.box:IsShown())
T.click(guard); T.tick(0.6)
T.setLootSpec(251); T.tick(0.2)
check("changing loot spec rewrites the open summary", RC.box:IsShown()
    and RC.box.rows.spec.value:GetText():find(ns.SpecInfo(251), 1, true) ~= nil, RC.box.rows.spec.value:GetText())
check("changing loot spec guards the button again for a moment", guard:IsShown() and not RC:Unlocked())
T.tick(1.2)
check("then the next press goes through", not guard:IsShown() and RC:Unlocked())
-- the game announcing the prompt that is already up changes nothing
local samePrompt = ns.Detect.prompt
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0); T.tick(0.2)
check("a repeated prompt keeps the prompt and the summary", ns.Detect.prompt == samePrompt and RC.box:IsShown() and RC:Unlocked())
T.click(RC.box.cancel); T.tick(0.2)
T.setLootSpec(250); T.tick(0.2)
check("loot spec change with no summary open: still guarded", guard:IsShown() and not RC.box:IsShown())
T.setLootSpec(251); T.tick(0.2)
T.click(guard); T.tick(0.6)
check("warns when the loot spec is not the played spec", RC.box.warning:IsShown())
T.setLootSpec(0)
T.click(guard); T.tick(0.6)
T.fire("BONUS_ROLL_STARTED"); BonusRollFrame.state = "rolling"
T.tick(0.2)
check("summary closes once the roll starts", not RC.box:IsShown() and not guard:IsShown())
BonusRollFrame.state = "finishing"; BonusRollFrame.__shown = false
T.tick(0.3)
-- the preview has a stand-in Roll button
SlashCmdList.BONUSROLLLEDGER("test"); T.tick(0.3)
local fake = ns.Panel.placeholder.roll
check("preview Roll button is guarded", RC.guards[fake] and RC.guards[fake]:IsShown())
T.click(RC.guards[fake]); T.tick(0.6)
check("preview summary", RC.box:IsShown() and not RC.guards[fake]:IsShown())
T.click(fake); T.tick(0.2)
check("preview roll closes the summary", not RC.box:IsShown() and RC.guards[fake]:IsShown())
SlashCmdList.BONUSROLLLEDGER("test"); T.tick(0.3)
check("guard leaves with the preview", not RC.guards[fake]:IsShown())
ns.db.settings.confirmRoll = false

-- loot spec changed while the roll is in flight: the panel stays on the roll's spec
T.setLootSpec(250); T.tick(0.3)
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0); T.tick(0.5)
T.fire("BONUS_ROLL_STARTED"); BonusRollFrame.state = "rolling"; T.tick(0.2)
local listBefore = ids(P.frame.list.data)
T.setLootSpec(251); T.tick(0.5)
check("panel stays on the spec the roll was pressed with", P:Spec() == 250 and ids(P.frame.list.data) == listBefore,
    ids(P.frame.list.data))
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0)
check("a repeated prompt during the roll keeps the pressed spec", ns.Detect.prompt.pressSpec == 250)
T.fire("BONUS_ROLL_FAILED")
check("a failed roll forgets the pressed spec", ns.Detect.prompt.pressSpec == nil)
BonusRollFrame.state = "finishing"; BonusRollFrame.__shown = false; T.tick(0.5)

-- the game's list after a loot spec change: the same list as the previous spec
-- had is only trusted after a longer wait, a different one at once
T.setLootSpec(250); T.tick(0.3)
ns.Check:Suppress("R:2001:15"); T.tick(31)
T.voidcache = function() return { 3002, 3003 } end -- fits Blood and Frost alike
BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0); T.tick(6)
check("game list read for the first spec", ns.Check:Get("R:2001:15", 250) ~= nil)
T.setLootSpec(251); T.tick(4)
check("same list as the previous spec: not trusted yet", ns.Check:Get("R:2001:15", 251) == nil)
T.tick(5)
check("same list as the previous spec: trusted after the wait", ns.Check:Get("R:2001:15", 251) ~= nil)
T.voidcache = function(_, spec) return spec == 252 and { 3002, 3003, 3004 } or { 3002, 3003 } end
T.setLootSpec(252); T.tick(4)
check("a list that differs is trusted at once", ns.Check:Get("R:2001:15", 252) ~= nil)
BonusRollFrame.__shown = false; T.tick(0.5)
T.setLootSpec(0); T.tick(0.3)

-- the window and the loot specialization
do
    local was = GetLootSpecialization()
    W.frame:Hide(); W:Show("loot"); T.tick(0.3)
    SetLootSpecialization(250); T.tick(0.3)
    check("window on the loot spec", W.spec == 250 and select(3, W:Char()))
    SetLootSpecialization(251); T.tick(0.3)
    check("open window follows a loot spec change", W.spec == 251 and W.lootRight.specLabel:GetText():find(ns.SpecInfo(251), 1, true) ~= nil, tostring(W.spec))
    T.click(W.specPicker.buttons[3]); T.tick(0.3)
    check("a spec picked in the window is shown", W.spec == 252 and GetLootSpecialization() == 251)
    W.frame:Hide(); W:Show(); T.tick(0.3)
    check("the pick survives closing the window", W.spec == 252)
    T.fire("PLAYER_SPECIALIZATION_CHANGED", "player"); T.tick(0.3)
    check("an event without a real change keeps the pick", W.spec == 252)
    W.frame:Hide()
    SetLootSpecialization(250); T.tick(0.3)
    W:Show(); T.tick(0.3)
    check("a real change while closed moves the window", W.spec == 250)
    ns.db.chars["Alt-Realm"] = { name = "Alt", realm = "Realm", classID = 11, classFile = "DRUID", history = {}, pools = {}, cycles = {} }
    W:SetChar("Alt-Realm"); T.tick(0.3)
    local altSpec = W.spec
    SetLootSpecialization(251); T.tick(0.3)
    check("another character's tables ignore my loot spec", W.spec == altSpec and altSpec ~= 251, tostring(W.spec))
    W:SetChar(ns.charKey); T.tick(0.3)
    check("back on my character: my loot spec", W.spec == 251)
    ns.Data:RemoveCharacter("Alt-Realm")
    SetLootSpecialization(was); T.tick(0.3)
end

-- minimap button
local MB = ns.MinimapButton
check("minimap button shown by default", MB.frame and MB.frame:IsShown() and BonusRollLedgerMinimapButton == MB.frame)
local function at() return math.floor(MB.frame.__point[4] + 0.5), math.floor(MB.frame.__point[5] + 0.5) end
local bx, by = at()
check("button sits on the rim at its saved angle", bx == math.floor(math.cos(math.rad(215)) * 75 + 0.5) and by == math.floor(math.sin(math.rad(215)) * 75 + 0.5), bx .. "," .. by)
T.hover(MB.frame)
W.frame:Hide()
T.click(MB.frame); T.tick(0.2)
check("left-click opens the window", W.frame:IsShown())
T.click(MB.frame); T.tick(0.2)
check("left-click again closes it", not W.frame:IsShown())
T.click(MB.frame, "RightButton"); T.tick(0.2)
check("right-click opens the settings", W.frame:IsShown() and W.tab == "settings")
MB.frame.__scripts.OnDragStart(MB.frame)
T_CURSOR = { 400, 500 } -- straight above the middle of the map
T.tick(0.1)
MB.frame.__scripts.OnDragStop(MB.frame)
bx, by = at()
check("dragging moves it around the map and is saved", math.floor(ns.db.settings.minimap.angle + 0.5) == 90 and bx == 0 and by == 75, ns.db.settings.minimap.angle)
GetMinimapShape = function() return "SQUARE" end
ns.db.settings.minimap.angle = 45; MB:Place()
bx, by = at()
check("square minimap: the button goes to the corner", bx == 75 and by == 75, bx .. "," .. by)
GetMinimapShape = nil
local minimapCheck
for _, c in ipairs(W.pages.settings.controls) do if c.label:GetText() == "Show a button on the minimap" then minimapCheck = c end end
T.click(minimapCheck); T.tick(0.2)
check("setting hides the button", not MB.frame:IsShown() and ns.db.settings.minimap.show == false)
SlashCmdList.BONUSROLLLEDGER("minimap"); T.tick(0.2)
check("/brl minimap shows it again", MB.frame:IsShown() and minimapCheck.mark:IsShown())
T.click(W.tabs.buttons[1]); T.tick(0.3)

-- compartment, misc commands, wipe
BonusRollLedger_OnAddonCompartmentEnter(nil, CreateFrame("Button"))
BonusRollLedger_OnAddonCompartmentLeave()
BonusRollLedger_OnAddonCompartmentClick(); BonusRollLedger_OnAddonCompartmentClick()
for _, cmd in ipairs({ "help", "debug", "history", "config", "refresh", "undo" }) do SlashCmdList.BONUSROLLLEDGER(cmd) end
T.tick(1)
ns.Data:WipeCharacter()
T.tick(0.5)
check("wipe", #ns.char.history == 0 and next(ns.char.pools) == nil)

local errors = 0
for _, line in ipairs(T.printed) do
    if line:find("error") or line:find("Could not") then errors = errors + 1; out("ADDON MESSAGE: " .. line) end
end
check("no error messages printed by the addon", errors == 0)
out(("passed %d, failed %d"):format(passed, failed))
if failed > 0 then error("tests failed") end
