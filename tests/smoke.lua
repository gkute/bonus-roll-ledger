-- Runs the addon once in another language: every window, the preview, the
-- confirmation and a full set of rolls, so a broken translation (a bad format
-- string, for example) fails here instead of in the game.
local ADDON_DIR, HARNESS, FILES, LOCALE = ...
T_LOCALE = LOCALE
local T = loadfile(HARNESS)(ADDON_DIR, FILES)
local ns = T.ns
local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::80:::::|h[Item " .. id .. "]|h|r" end

-- Saved data from earlier sessions: two other characters, one sorting before
-- the played one, one after, both played more recently and with rolls.
BonusRollLedgerDB = { chars = {
    ["Alt-Realm"] = { name = "Alt", realm = "Realm", classID = 11, classFile = "DRUID", pools = {}, cycles = {}, lastSeen = 1900000000,
        history = { { t = 1900000000, item = 3001, spec = 104, key = "R:2001:16" } } },
    ["Zed-Realm"] = { name = "Zed", realm = "Realm", classID = 11, classFile = "DRUID", pools = {}, cycles = {}, lastSeen = 1900000001, history = {} },
} }
T.fire("ADDON_LOADED", "BonusRollLedger")
T.fire("PLAYER_LOGIN")
SlashCmdList.BONUSROLLLEDGER("")
T.tick(3)
local W = ns.Window
do
    local _, shown, own = W:Char()
    assert(own and shown == ns.charKey and ns.charKey == "Tester-Realm", "a fresh load must show the character being played, got " .. tostring(shown))
    assert(W.charButton.label:GetText():find("Tester"), "the picker must name the character being played: " .. tostring(W.charButton.label:GetText()))
    local menu = W:CharMenu(W.charButton)
    assert(menu.rows[2].item.checked and menu.rows[2].item.text:find("Tester"), "the menu must tick the character being played")
    ns.W.CloseMenu()
end
for i = 1, 4 do T.click(W.tabs.buttons[i]); T.tick(0.3) end
for _, control in ipairs(W.pages.settings.controls) do T.hover(control) end
T.click(W.tabs.buttons[1]); T.tick(0.5)
for _, row in ipairs(W.itemList.rows) do if row:IsShown() then T.hover(row) end end
T.click(W.itemList.rows[1]); T.tick(0.3)
for _, row in ipairs(W.itemList.rows) do if row:IsShown() then T.hover(row) end end
T.click(W.itemList.rows[2], "RightButton"); T.tick(0.3)
for _, row in ipairs(W.itemList.rows) do if row:IsShown() then T.hover(row); if row.state.excluded then T.click(row, "RightButton") end end end
T.click(W.tabs.buttons[2]); T.tick(0.3)
for _, row in ipairs(W.historyList.rows) do if row:IsShown() then T.hover(row) end end
ns.db.chars["Alt-Realm"] = { name = "Alt", realm = "Realm", classID = 11, classFile = "DRUID", history = {}, pools = {}, cycles = {} }
T.click(W.tabs.buttons[3]); T.tick(0.3)
local menu = W:CharMenu(W.charButton)
T.click(menu.rows[3]); T.tick(1)
T.click(W.tabs.buttons[1]); T.tick(1)
W:SetChar(ns.charKey); T.tick(0.5)
T.click(W.charList.rows[2], "RightButton")
ns.W.CloseMenu()

ns.db.settings.confirmRoll = true
SlashCmdList.BONUSROLLLEDGER("test"); T.tick(0.5)
local guard = ns.RollConfirm.guards[ns.Panel.placeholder.roll]
T.hover(guard); T.click(guard); T.tick(0.6)
T.click(ns.Panel.placeholder.roll)
SlashCmdList.BONUSROLLLEDGER("test"); T.tick(0.3)
for _, command in ipairs({ "help", "debug", "history", "config", "refresh", "undo" }) do SlashCmdList.BONUSROLLLEDGER(command) end

-- a boss: roll the whole list under both rules, so every chat message is built
T.voidcache = function(display, spec)
    spec = spec == 0 and 250 or spec
    return ({ [250] = { 3001, 3002, 3003 }, [251] = { 3002, 3003, 3004 }, [252] = { 3002, 3003, 3004 } })[spec]
end
for _, rule in ipairs({ "ALL", "SPEC" }) do
    ns.db.settings.resetRule = rule
    for _, id in ipairs({ 3001, 3002, 3003 }) do
        BonusRollFrame_StartBonusRoll(555, "Bonus roll", 180, 3418, 2, 15, 268459, 95, 0)
        T.tick(1)
        for _, row in ipairs(ns.Panel.frame.list.rows) do if row:IsShown() then T.hover(row) end end
        local realGuard = ns.RollConfirm.guards[BonusRollFrame.PromptFrame.RollButton]
        T.click(realGuard); T.tick(0.6)
        T.fire("BONUS_ROLL_STARTED"); BonusRollFrame.state = "rolling"
        T.fire("BONUS_ROLL_RESULT", "item", link(id), 1, 250, 0, false, 3418, false, false)
        T.tick(0.5)
        BonusRollFrame.state = "finishing"; BonusRollFrame.__shown = false
        T.tick(3)
    end
    ns.Data:UndoReset()
    ns.Data:WipeCharacter()
end
BonusRollLedger_OnAddonCompartmentEnter(nil, CreateFrame("Button"))
T.hover(ns.MinimapButton.frame)
SlashCmdList.BONUSROLLLEDGER("minimap"); SlashCmdList.BONUSROLLLEDGER("minimap")

assert(not ns.RollConfirm.failed, "the confirmation reported an error")
assert(not ns.Panel.reported, "the loot panel reported an error")
local translated = 0
for key, value in pairs(ns.L) do if key ~= value then translated = translated + 1 end end
return translated, #T.printed
