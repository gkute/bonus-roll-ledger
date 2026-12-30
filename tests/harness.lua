-- Fake WoW client for smoke-testing BonusRollLedger outside the game.
local ADDON_DIR, FILES = ...
unpack = table.unpack or unpack

local printed = {}
local realPrint = print
print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    printed[#printed + 1] = table.concat(parts, " ")
end

-- ── clock and timers ──
local now = 1000
function GetTime() return now end
function GetServerTime() return 1800000000 + math.floor(now) end
local timers = {}
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end }

-- ── frames ──
local frames = {}
local methods = {}
local function newObj(kind)
    local o = { __kind = kind, __shown = true, __scripts = {}, __w = 400, __h = 400, __text = "" }
    return setmetatable(o, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and k:match("^%u") then
            if k:match("^Create") then return function() return newObj(k) end end
            return function() end
        end
        return nil
    end })
end
function methods:SetScript(name, fn) self.__scripts[name] = fn end
function methods:GetScript(name) return self.__scripts[name] end
function methods:HookScript(name, fn) self.__scripts[name] = fn end
function methods:Show() self.__shown = true end
function methods:Hide() self.__shown = false end
function methods:SetShown(v) self.__shown = v and true or false end
function methods:IsShown() return self.__shown end
function methods:IsVisible() return self.__shown end
function methods:SetHeight(h) assert(type(h) == "number", "SetHeight needs number") self.__h = h; if self.__scripts.OnSizeChanged then self.__scripts.OnSizeChanged(self) end end
function methods:SetWidth(w) assert(type(w) == "number", "SetWidth needs number") self.__w = w end
function methods:SetSize(w, h) assert(type(w) == "number" and type(h) == "number") self.__w, self.__h = w, h end
function methods:GetHeight() return self.__h end
function methods:GetWidth() return self.__w end
function methods:SetText(t) assert(t == nil or type(t) == "string" or type(t) == "number", "SetText needs string, got " .. type(t)) self.__text = tostring(t or "") end
function methods:GetText() return self.__text end
function methods:GetStringWidth() return #self.__text * 6 end
function methods:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function methods:SetFont(file, size) assert(type(file) == "string" and type(size) == "number", "SetFont args") end
function methods:CreateTexture() return newObj("Texture") end
function methods:CreateFontString() return newObj("FontString") end
function methods:IsEnabled() return true end
function methods:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function methods:SetPoint(point, ...) assert(type(point) == "string", "SetPoint point") self.__point = { point, ... } end
function methods:SetColorTexture(r, g, b, a) assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetColorTexture args") end
function methods:SetTextColor(r, g, b, a) assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "SetTextColor args") end
function methods:RegisterEvent(e) self.__events = self.__events or {}; self.__events[e] = true end
function methods:IsItemEmpty() return false end
function methods:ContinueOnItemLoad(fn) fn() end
function methods:AddLine(t) assert(type(t) == "string", "AddLine text") end
function methods:GetID() return 1 end

function CreateFrame(kind, name, parent)
    local f = newObj(kind)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = newObj("Frame")
GameTooltip = newObj("GameTooltip")
Minimap = newObj("Frame")
Minimap.__w, Minimap.__h = 140, 140
function methods:GetCenter() return 400, 300 end
function methods:GetEffectiveScale() return 1 end
T_CURSOR = { 500, 300 }
function GetCursorPosition() return T_CURSOR[1], T_CURSOR[2] end
GameFontNormal = newObj("Font")
Item = { CreateFromItemID = function(_, id) return newObj("Item") end }
UISpecialFrames, SlashCmdList, StaticPopupDialogs = {}, {}, {}
YES, NO = "Yes", "No"
INVTYPE_HEAD = "Head"
SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1 }
function PlaySound() end
function IsModifiedClick() return false end
function HandleModifiedItemClick() return true end
function CopyTable(t) local c = {}; for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
date = os.date
function issecretvalue() return false end
function StaticPopup_Show(name, text, _, data) StaticPopupDialogs[name].OnAccept(nil, data) end
Settings = { RegisterCanvasLayoutCategory = function() return newObj("cat") end, RegisterAddOnCategory = function() end }
C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
C_MythicPlus = { RequestMapInfo = function() end }

-- ── player ──
function UnitClass() return "Death Knight", "DEATHKNIGHT", 6 end
function UnitFullName() return "Tester", "Realm" end
function GetRealmName() return "Realm" end
function GetBuildInfo() return "12.1.7", "71586" end
local SPECS = { { 250, "Blood" }, { 251, "Frost" }, { 252, "Unholy" } }
local DRUID = { { 102, "Balance" }, { 103, "Feral" }, { 104, "Guardian" }, { 105, "Restoration" } }
local function classSpecs(classID) return classID == 11 and DRUID or SPECS end
RAID_CLASS_COLORS = { DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23 }, DRUID = { r = 1, g = 0.49, b = 0.04 } }
ROLL, CANCEL = "Roll", "Cancel"
C_CurrencyInfo = { GetCurrencyInfo = function(id) return { name = "Nebulous Voidcore", quantity = T_COINS or 5, iconFileID = 1234 } end }
function GetLocale() return T_LOCALE or "enUS" end
local lootSpec = 0
T = { fire = nil }
function GetLootSpecialization() return lootSpec end
function SetLootSpecialization(id) lootSpec = id; T.fire("PLAYER_LOOT_SPEC_UPDATED") end
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function(i) local s = SPECS[i]; if s then return s[1], s[2], "", 100 + i end end,
    GetNumSpecializationsForClassID = function(classID) return #classSpecs(classID) end,
}
function GetSpecializationInfoForClassID(classID, i) local s = classSpecs(classID)[i]; if s then return s[1], s[2], "", 100 + i end end
function GetSpecializationInfoByID(id)
    for _, list in ipairs({ SPECS, DRUID }) do
        for i, s in ipairs(list) do if s[1] == id then return id, s[2], "", 100 + i end end
    end
end
function GetDifficultyInfo(d) return ({ [14] = "Normal", [15] = "Heroic", [16] = "Mythic", [17] = "LFR", [8] = "Mythic Keystone", [23] = "Mythic" })[d] end

-- ── journal ──
-- loot[sourceKey][specID] = { itemIDs }; sourceKey = encounter id for raids, instance id for dungeons
local LOOT = {
    [2001] = { [250] = { 3001, 3002, 3003 }, [251] = { 3002, 3003, 3004 }, [252] = { 3002, 3003, 3004 }, [104] = { 3001, 3004 }, [0] = { 3001, 3002, 3003, 3004, 3999 } },
    [2002] = { [253] = { 3103, 3997, 3996 }, [250] = { 3101, 3102 }, [251] = { 3102, 3103 }, [252] = { 3103 }, [0] = { 3101, 3102, 3103 } },
    [1100] = { [250] = { 4001, 4002, 4003, 4004 }, [251] = { 4003, 4004, 4005 }, [252] = { 4005 }, [0] = { 4001, 4002, 4003, 4004, 4005 } },
}
-- Like a character that never opened the guide: a dungeon difficulty, no instance.
local EJ = { tier = 3, inst = nil, enc = nil, diff = 1, classID = 0, specID = 0, slot = 0 }
T.EJ = EJ
T.ejReads = 0
function EJ_GetNumTiers() return 3 end
function EJ_GetCurrentTier() return EJ.tier end
function EJ_SelectTier(t) EJ.tier = t end
function EJ_GetDifficulty() return EJ.diff end
function EJ_SetDifficulty(d) EJ.diff = d end
function EJ_IsValidInstanceDifficulty(d) if EJ.inst == 1100 then return d == 23 or d == 8 end return d >= 14 and d <= 17 end
function EJ_GetLootFilter() return EJ.classID, EJ.specID end
function EJ_SetLootFilter(c, s) EJ.classID, EJ.specID = c, s end
-- Two ways a selection can fail to take, leaving the old one (boss included):
-- the dungeon is only selectable from tier 3, or nothing is selectable at all.
function EJ_SelectInstance(i)
    if T.ejStuck or (i == 1100 and T.ejTiered and EJ.tier ~= 3) then return end
    EJ.inst = i; EJ.enc = nil
end
function EJ_SelectEncounter(e) EJ.enc = e end
function EJ_IsLootListOutOfDate() return false end
local function currentLoot()
    local key = EJ.enc or EJ.inst
    local bySpec = LOOT[key]
    if not bySpec then return {} end
    return bySpec[EJ.classID == 0 and 0 or EJ.specID] or {}
end
function EJ_GetNumLoot() T.ejReads = T.ejReads + 1 return #currentLoot() end
function EJ_GetInstanceByIndex(i, isRaid) if EJ.tier == 3 and isRaid and i == 1 then return 1001, "Test Raid" end end
function EJ_GetEncounterInfoByIndex(i, inst)
    if inst == 1001 then
        if i == 1 then return "Boss One", "", 2001, 0, "", 1001, 9101, 8001 end
        -- Like the game: the full boss list needs the raid selected with a raid difficulty.
        local full = not T.ejShort and EJ.inst == 1001 and EJ.diff >= 14 and EJ.diff <= 17
        if i == 2 and full then return "Boss Two", "", 2002, 0, "", 1001, 9102, 8001 end
    end
end
function EJ_GetEncounterInfo(e)
    if e == 2001 then return "Boss One", "", 2001, 0, "", 1001, 9101, 8001 end
    if e == 2002 then return "Boss Two", "", 2002, 0, "", 1001, 9102, 8001 end
    if e == 2100 then return "Dungeon Boss", "", 2100, 0, "", 1100, 9200, 9001 end
end
function EJ_GetInstanceInfo(i)
    i = i or EJ.inst
    if i == 1001 then return "Test Raid", "", 0, 0, 0, 0, 0, "", true, 8001 end
    if i == 1100 then return "Test Dungeon", "", 0, 0, 0, 0, 0, "", true, 9001 end
end
C_EncounterJournal = {
    GetSlotFilter = function() return EJ.slot end,
    SetSlotFilter = function(s) EJ.slot = s end,
    ResetSlotFilter = function() EJ.slot = 0 end,
    GetLootInfoByIndex = function(i)
        local id = currentLoot()[i]
        if not id then return nil end
        return { itemID = id, encounterID = EJ.enc or (EJ.inst == 1100 and 2100 or 2001), name = "Item " .. id, icon = 134400, slot = "Head", filterType = id % 5,
            link = "|cffa335ee|Hitem:" .. id .. "::::::::80:::::|h[Item " .. id .. "]|h|r" }
    end,
    GetInstanceForGameMap = function(mapID) if mapID == 9001 then return 1100 elseif mapID == 8001 then return 1001 end return 0 end,
}
C_ChallengeMode = {
    GetMapTable = function() return { 500 } end,
    GetMapUIInfo = function(id) return "Test Dungeon", 500, 1800, 1, 2, 9001 end,
    GetActiveKeystoneInfo = function() return 12 end,
}
Enum = { ItemClass = { Weapon = 2, Armor = 4, Reagent = 5 }, ItemReagentSubclass = { ContextToken = 2 } }
T.unnamed = {}
UnitLevel = function() return 90 end
C_Item = {
    GetItemInfoInstant = function(id)
        if id == 3999 then return id, "Misc", "Mount", "", 134400, 15, 5 end
        if id == 3997 then return id, "Misc", "Junk", "", 134400, 15, 0 end            -- a tier token
        if id == 3996 then return id, "Reagent", "Context Token", "", 134400, 5, 2 end -- the curio
        if id == 3998 then return id, "Armor", "Miscellaneous", "INVTYPE_FINGER", 134400, 4, 0 end
        return id, "Armor", "Plate", "INVTYPE_HEAD", 134400, 4, 4
    end,
    GetItemNameByID = function(id) if T.unnamed[id] then return nil end return "Item " .. id end,
    GetItemQualityByID = function() return 4 end,
    GetItemQualityColor = function() return 0.64, 0.21, 0.93, "ffa335ee" end,
    RequestLoadItemDataByID = function() end,
}
-- the "server": what the Voidcache tooltip lists, per loot spec
T.voidcache = nil
T.lastHyperlink = nil
function methods:SetHyperlink(link) assert(type(link) == "string", "SetHyperlink link") T.lastHyperlink = link end
C_TooltipInfo = { GetHyperlink = function(link)
    local lines = { { leftText = "Item" } }
    local id = tonumber(link:match("item:(%d+)"))
    local rebuilt = link:find(":13335:", 1, true) or link:find(":13334:", 1, true)
    if id == 3003 and (not rebuilt or link:find(":13708:", 1, true)) then lines[#lines + 1] = { leftText = "|cff00ff00Equip: Does a thing.|r" } end
    if id == 3002 and not rebuilt then lines[#lines + 1] = { leftText = "Use: Only on the journal link." } end
    return { lines = lines }
end, GetItemByID = function(display, _, ctx, level)
    local lines = { { leftText = "|cffa335eeNebulous Voidcache|r" }, { leftText = "Contains one of:" } }
    local list = T.voidcache and T.voidcache(display, GetLootSpecialization()) or {}
    for _, id in ipairs(list) do lines[#lines + 1] = { leftText = "|T134400:0|t |cffa335eeItem " .. id .. "|r" } end
    return { lines = lines }
end }

-- ── instance / bonus roll ──
T.instance = { "Test Raid", "raid", 15, "Heroic", 20, 0, false, 8001 }
function GetInstanceInfo() return unpack(T.instance) end
T.journalFor = { [555] = { 1001, 2001 }, [556] = { 1001, 2002 }, [600] = { 1100, 0 }, [700] = { 0, 0 } }
function GetJournalInfoForSpellConfirmation(spellID) local j = T.journalFor[spellID] or { 0, 0 } return j[1], j[2] end
BonusRollFrame = newObj("Frame")
BonusRollFrame.__shown = false
BonusRollFrame.PromptFrame = { EncounterJournalLinkButton = {}, RollButton = newObj("Button") }
BonusRollFrame.CurrentCountFrame = {}
function BonusRollFrame_StartBonusRoll(spellID, text, duration, currencyID, currencyCost, difficultyID, displayItemID, itemContext, treasureContextLevel)
    local f = BonusRollFrame
    if f.__shown and f.spellID == spellID then return end -- like the game: already on screen
    f.state, f.spellID, f.difficultyID = "prompt", spellID, difficultyID
    f.CurrentCountFrame.currencyID = currencyID
    local b = f.PromptFrame.EncounterJournalLinkButton
    b.displayItemID, b.itemContext, b.treasureContextLevel = displayItemID, itemContext, treasureContextLevel
    f.__shown = true
end
function hooksecurefunc(name, hook)
    local original = _G[name]
    _G[name] = function(...) original(...) hook(...) end
end

-- ── load the addon ──
local ns = {}
T.ns = ns
local files = {}
for file in FILES:gmatch("[^;]+") do files[#files + 1] = file end
for _, file in ipairs(files) do
    local chunk, err = loadfile(ADDON_DIR .. "/" .. file)
    if not chunk then error("load " .. file .. ": " .. tostring(err)) end
    chunk("BonusRollLedger", ns)
end

function T.fire(event, ...)
    for _, f in ipairs(frames) do
        if f.__events and f.__events[event] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
    end
end
function T.tick(seconds)
    local steps = math.floor(seconds / 0.05 + 0.5)
    for _ = 1, steps do
        now = now + 0.05
        local due = {}
        for i = #timers, 1, -1 do
            if timers[i].at <= now then due[#due + 1] = table.remove(timers, i) end
        end
        table.sort(due, function(a, b) return a.at < b.at end)
        for _, t in ipairs(due) do t.fn() end
        for _, f in ipairs(frames) do
            if f.__shown and f.__scripts.OnUpdate then f.__scripts.OnUpdate(f, 0.05) end
        end
    end
end
function T.click(frame, button) frame.__scripts.OnClick(frame, button or "LeftButton") end
function T.hover(frame) if frame.__scripts.OnEnter then frame.__scripts.OnEnter(frame) end if frame.__scripts.OnLeave then frame.__scripts.OnLeave(frame) end end
T.printed, T.frames, T.realPrint = printed, frames, realPrint
T.setLootSpec = function(id) SetLootSpecialization(id) end
return T
