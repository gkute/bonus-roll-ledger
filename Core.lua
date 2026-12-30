local ADDON, ns = ...

-- Every user-facing string goes through L. The key is the English text; the
-- files in Locales/ fill in other languages, and a missing translation falls
-- back to the key.
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L
ns.TITLE = "Bonus Roll Ledger"
ns.ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Icon"

local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
if type(version) ~= "string" or version == "" or version:find("@", 1, true) then
    version = "dev" -- the packager replaces @project-version@ on release
end
ns.version = version

-- Nebulous Voidcore. Only a fallback: the real currency comes from the prompt.
ns.CURRENCY_FALLBACK = 3418
ns.LOOT_CACHE_REV = 2 -- raise to throw away every saved loot list once

-- Midnight can hand addons "secret" values inside instances. Comparing or
-- indexing one raises an error, so anything read from an event is checked first.
function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

function ns.Print(...)
    print("|cffa78bfa" .. ns.TITLE .. "|r:", ...)
end

-- ── Game events ──────────────────────────────────────────────────────────────

local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then
            handlers[event] = nil
            return
        end
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end)

-- ── Internal messages (modules talk through these, never directly to the UI) ──

local listeners = {}

function ns.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Fire(message, ...)
    local list = listeners[message]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end

-- ── Class and specialization helpers ─────────────────────────────────────────

function ns.PlayerClass()
    local _, classFile, classID = UnitClass("player")
    return classID, classFile
end

function ns.CurrentSpecID()
    local getIndex = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
    local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
    local index = getIndex and getIndex()
    if not index or not getInfo then return 0 end
    local id = getInfo(index)
    return type(id) == "number" and id or 0
end

-- The loot specialization that a roll would use right now. The game stores 0
-- for "follow my current specialization", which is resolved here.
function ns.LootSpecID()
    local id = GetLootSpecialization and GetLootSpecialization() or 0
    if type(id) ~= "number" or id == 0 then
        id = ns.CurrentSpecID()
    end
    return id or 0
end

function ns.SpecInfo(specID)
    if not specID or specID == 0 or not GetSpecializationInfoByID then return nil end
    local _, name, _, icon = GetSpecializationInfoByID(specID)
    return name, icon
end

-- The specializations of a class (the player's own when no class is given).
local classSpecs = {}
function ns.ClassSpecs(classID)
    classID = classID or ns.PlayerClass()
    if not classID then return {} end
    local cached = classSpecs[classID]
    if cached and #cached > 0 then return cached end
    local list = {}
    local count
    if C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID then
        count = C_SpecializationInfo.GetNumSpecializationsForClassID(classID)
    elseif GetNumSpecializationsForClassID then
        count = GetNumSpecializationsForClassID(classID)
    end
    count = tonumber(count) or 4
    for i = 1, count do
        local id, name, icon
        if GetSpecializationInfoForClassID then
            local ok, a, b, _, d = pcall(GetSpecializationInfoForClassID, classID, i)
            if ok then id, name, icon = a, b, d end
        end
        if type(id) == "number" and id > 0 then
            list[#list + 1] = { id = id, name = name or "?", icon = icon }
        end
    end
    classSpecs[classID] = list
    return list
end

-- ── Characters ───────────────────────────────────────────────────────────────
-- Every character that has logged in with the addon has its own ledger. ns.char
-- is the one being played; the main window can look at any of them.

function ns.CharName(char, key, withRealm)
    local name = char and char.name or (key and key:match("^(.-)%-")) or key or "?"
    if withRealm then
        local realm = char and char.realm or (key and key:match("%-(.+)$"))
        if realm and realm ~= "" then name = name .. " - " .. realm end
    end
    local color = char and char.classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.classFile]
    if color and color.r then
        local function byte(value) return math.floor(value * 255 + 0.5) end
        return ("|cff%02x%02x%02x%s|r"):format(byte(color.r), byte(color.g), byte(color.b), name)
    end
    return name
end

-- All characters with a ledger: the one being played first, then by name.
function ns.Characters()
    local list = {}
    for key, char in pairs(ns.db and ns.db.chars or {}) do
        list[#list + 1] = { key = key, char = char }
    end
    table.sort(list, function(a, b)
        if (a.key == ns.charKey) ~= (b.key == ns.charKey) then return a.key == ns.charKey end
        return a.key < b.key
    end)
    return list
end

-- ── Bonus roll currency ──────────────────────────────────────────────────────
-- The game only tells an addon about the currency of the character being
-- played, so the amount is written down for each one as it is seen.

local function ReadCurrency()
    local char = ns.char
    if not char or not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, ns.CURRENCY_FALLBACK)
    local count = ok and type(info) == "table" and info.quantity
    if not count or ns.IsSecret(count) or type(count) ~= "number" then return end
    if char.coins ~= count then
        char.coins = count
        ns.Fire("CHARS_CHANGED")
    end
end
ns.Listen("READY", ReadCurrency)
ns.On("CURRENCY_DISPLAY_UPDATE", ReadCurrency)

-- What one bonus roll costs: the last cost a real roll window reported.
function ns.RollCost()
    local cost = ns.db and ns.db.rollCost
    return (type(cost) == "number" and cost > 0) and cost or 1
end

-- How many bonus rolls a character can pay for, and the currency it holds;
-- nil when the character has not been played since the addon learned to look.
function ns.RollsAvailable(char)
    local coins = char and char.coins
    if type(coins) ~= "number" then return nil end
    return math.floor(coins / ns.RollCost()), coins
end

-- ── Sources ──────────────────────────────────────────────────────────────────
-- A "source" is one bonus roll loot list: a raid boss on one difficulty, or a
-- Mythic+ dungeon in one key bracket. src.key identifies its pool in the saved data.
--   raid : R:<journalEncounterID>:<difficultyID>
--   mplus: M:<journalInstanceID>:<H|L>   H = key level 10 and above, L = below 10
--   other: O:<displayItemID>:<difficultyID>   (delves, prey: recorded, no loot list)

ns.RAID_DIFFICULTIES = { [17] = true, [14] = true, [15] = true, [16] = true }
ns.MYTHIC_KEYSTONE = 8

function ns.MakeSource(src)
    src.inst = tonumber(src.inst) or 0
    src.enc = tonumber(src.enc) or 0
    src.diff = tonumber(src.diff) or 0
    if src.kind == "mplus" then
        src.level = tonumber(src.level) or 0
        if not src.tier then
            src.tier = (src.level > 0 and src.level < 10) and "L" or "H"
        end
        src.key = "M:" .. src.inst .. ":" .. src.tier
    elseif src.kind == "raid" then
        src.key = "R:" .. src.enc .. ":" .. src.diff
    else
        src.kind = "other"
        src.key = "O:" .. (tonumber(src.display) or 0) .. ":" .. src.diff
    end
    return src
end

local function DifficultyName(diff)
    local name = diff and diff ~= 0 and GetDifficultyInfo and GetDifficultyInfo(diff)
    return name or L["Unknown difficulty"]
end
ns.DifficultyName = DifficultyName

-- Returns title, subtitle, difficulty label for a source.
function ns.DescribeSource(src)
    local instName = src.inst ~= 0 and EJ_GetInstanceInfo and EJ_GetInstanceInfo(src.inst) or nil
    if src.kind == "raid" then
        local boss = src.enc ~= 0 and EJ_GetEncounterInfo and EJ_GetEncounterInfo(src.enc) or nil
        local diff = DifficultyName(src.diff)
        return boss or src.name or L["Unknown boss"], diff .. (instName and (" - " .. instName) or ""), diff
    elseif src.kind == "mplus" then
        local label
        if src.level and src.level > 0 then
            label = L["Mythic+"] .. " " .. src.level
        elseif src.tier == "L" then
            label = L["Mythic+ 9 and below"]
        else
            label = L["Mythic+ 10 and above"]
        end
        return instName or src.name or L["Unknown dungeon"], label, label
    end
    local name = src.name
    if not name and src.display and src.display ~= 0 and C_Item and C_Item.GetItemNameByID then
        name = C_Item.GetItemNameByID(src.display)
    end
    local diff = DifficultyName(src.diff)
    return name or instName or L["Other activity"], diff, diff
end

-- ── Saved data ───────────────────────────────────────────────────────────────

local DEFAULTS = {
    panel = {
        enabled = true,
        side = "RIGHT", -- RIGHT, LEFT, ABOVE, BELOW (relative to the bonus roll window)
        scale = 1,
        maxRows = 12,
        showRolled = true,
    },
    -- What happens when a loot specialization has rolled its whole list:
    --   ALL  = the list starts over for every loot specialization
    --   SPEC = only the finished loot specialization starts over
    resetRule = "ALL",
    -- Comparing the ledger with the list the game shows on the bonus roll window:
    --   OFF, SHOW (mark differences), AUTO (correct the ledger)
    gameCheck = "SHOW",
    announce = true,
    -- Guard the Roll button: it has to be pressed twice, with a summary of the
    -- roll shown in between.
    confirmRoll = false,
    -- Item tooltips show the item at the level a bonus roll gives (Myth 6/6 ...).
    rewardTooltips = true,
    -- The button on the minimap; angle is where on the rim it sits, in degrees.
    minimap = { show = true, angle = 215 },
}

local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            ApplyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    BonusRollLedgerDB = BonusRollLedgerDB or {}
    local db = BonusRollLedgerDB
    db.version = db.version or 1
    db.settings = db.settings or {}
    ApplyDefaults(db.settings, DEFAULTS)
    db.chars = db.chars or {}
    db.sources = db.sources or {}   -- what the game told us about each pool (Voidcache item, context)
    db.excluded = db.excluded or {} -- items marked "not in the bonus pool", account-wide

    -- Loot lists read from the Adventure Guide are kept between sessions and
    -- thrown away whenever the game build changes, or when an addon version
    -- may have saved wrong ones.
    local _, build = GetBuildInfo()
    if type(db.lootCache) ~= "table" or db.lootCache.build ~= build
        or db.lootCache.rev ~= ns.LOOT_CACHE_REV then
        db.lootCache = { build = build, rev = ns.LOOT_CACHE_REV, lists = {} }
    end
    db.lootCache.lists = db.lootCache.lists or {}
    ns.db = db
end)

ns.On("PLAYER_LOGIN", function()
    local db = ns.db
    if not db then return end
    local name, realm = UnitFullName("player")
    if not realm or realm == "" then realm = GetRealmName() end
    local key = (name or "?") .. "-" .. (realm or "?")
    local classID, classFile = ns.PlayerClass()

    local char = db.chars[key] or {}
    char.name, char.realm, char.classID, char.classFile = name, realm, classID, classFile
    char.history = char.history or {} -- every roll, oldest first
    char.pools = char.pools or {}     -- [poolKey][specID][itemID] = time rolled
    char.cycles = char.cycles or {}   -- [poolKey] = how many times the list started over
    char.lastSeen = GetServerTime()
    db.chars[key] = char
    ns.char, ns.charKey = char, key

    if C_MythicPlus and C_MythicPlus.RequestMapInfo then
        C_MythicPlus.RequestMapInfo() -- fills the list of this season's dungeons
    end
    ns.Fire("READY")
end)

ns.lastSpecChange = 0
local function SpecChanged()
    ns.lastSpecChange = GetTime()
    ns.Fire("SPEC_CHANGED")
end
ns.On("PLAYER_LOOT_SPEC_UPDATED", SpecChanged)
ns.On("PLAYER_SPECIALIZATION_CHANGED", function(unit)
    if unit == nil or unit == "player" then SpecChanged() end
end)

-- ── Slash commands and the addon compartment (minimap dropdown) ───────────────

SLASH_BONUSROLLLEDGER1 = "/brl"
SLASH_BONUSROLLLEDGER2 = "/bonusrollledger"
SlashCmdList.BONUSROLLLEDGER = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)")
    if command == "test" or command == "preview" then
        ns.Panel:TogglePreview()
    elseif command == "history" then
        ns.Window:Open("history")
    elseif command == "config" or command == "settings" or command == "options" then
        ns.Window:Open("settings")
    elseif command == "refresh" then
        ns.Journal:ClearCache()
        ns.Print(L["Loot tables cleared. They are read again from the Adventure Guide when needed."])
    elseif command == "minimap" then
        ns.MinimapButton:Toggle()
    elseif command == "undo" then
        ns.Data:UndoReset()
    elseif command == "debug" then
        ns.Detect:PrintDebug()
    elseif command == "help" or command == "?" then
        ns.Print(L["/brl - open the window"])
        ns.Print(L["/brl test - preview the loot panel without spending a bonus roll"])
        ns.Print(L["/brl history - open the roll history"])
        ns.Print(L["/brl config - open the settings"])
        ns.Print(L["/brl refresh - read the loot tables again"])
        ns.Print(L["/brl minimap - show or hide the minimap button"])
        ns.Print(L["/brl undo - take back the last time a list started over"])
        ns.Print(L["/brl debug - show what the addon knows about the current bonus roll"])
    else
        ns.Window:Toggle()
    end
end

function BonusRollLedger_OnAddonCompartmentClick()
    ns.Window:Toggle()
end

function BonusRollLedger_OnAddonCompartmentEnter(_, button)
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.TITLE)
    local count = ns.char and #ns.char.history or 0
    GameTooltip:AddLine(L["Bonus rolls recorded on this character: %d"]:format(count), 1, 1, 1)
    GameTooltip:AddLine(L["Click to open."], 0.6, 0.6, 0.68)
    GameTooltip:Show()
end

function BonusRollLedger_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
