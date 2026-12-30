local _, ns = ...

-- Optional confirmation before a bonus roll is used.
--
-- The game does not let an addon press the Roll button: the roll only works
-- when the player's own click reaches Blizzard's button. So instead of rolling
-- for the player, this puts a guard over the Roll button. The first press lands
-- on the guard and opens a summary of the roll (cost, loot specialization, what
-- is left on the list). The guard then steps aside for a few seconds, and the
-- second press reaches the real button.
--
-- If anything here fails, the guard is taken away: a broken confirmation must
-- never stand between the player and the roll.

local Confirm = {}
ns.RollConfirm = Confirm

local L = ns.L
local W = ns.W
local C = W.C

local UNLOCK_DELAY = 0.4 -- so a double click is not taken for the second press
local SPEC_DELAY = 1     -- after the loot specialization changed under the summary
local UNLOCK_TIME = 15   -- then the Roll button is guarded again
local WIDTH, GAP = 300, 8

local guards = {}
Confirm.guards = guards

-- What is being guarded: the Roll button, the window it belongs to, the prompt
-- and the loot list. The preview stand-in counts too, so the option can be
-- tried without a bonus roll.
local function Target()
    local panel = ns.Panel
    if panel and panel.preview and panel.placeholder and panel.placeholder.roll then
        return panel.placeholder.roll, panel.placeholder, panel.previewSrc, nil, panel.placeholder
    end
    local roll = BonusRollFrame
    local button = roll and roll.PromptFrame and roll.PromptFrame.RollButton
    if not (button and roll:IsShown() and roll.state == "prompt") then return nil end
    local prompt = ns.Detect:ActivePrompt()
    return button, roll, prompt and prompt.src, prompt, prompt or roll
end

local function Guard(button)
    local guard = guards[button]
    if guard then return guard end
    -- A child of the Roll button, so it is shown, hidden and layered with it.
    guard = CreateFrame("Button", nil, button)
    guard:SetAllPoints(button)
    guard:SetFrameLevel((button:GetFrameLevel() or 1) + 5)
    guard:RegisterForClicks("AnyUp")
    W.Skin(guard, { 0, 0, 0, 0 }, C.accent)
    guard:SetScript("OnClick", function()
        local ok = pcall(Confirm.Review, Confirm)
        if not ok then Confirm:Fail() end
    end)
    guard:SetScript("OnEnter", function(self)
        W.Tip(self, ROLL or L["Roll"], L["Bonus Roll Ledger asks before a bonus roll is used. Press to see what this roll would use, then press Roll again."])
    end)
    guard:SetScript("OnLeave", function() GameTooltip:Hide() end)
    guard:Hide()
    guards[button] = guard
    return guard
end

local function Line(box, label)
    local row = {}
    row.label = W.Text(box, 11, C.muted)
    row.label:SetText(label)
    row.value = W.Text(box, 12, C.text, "RIGHT")
    return row
end

function Confirm:Build()
    if self.box then return self.box end
    local box = CreateFrame("Frame", "BonusRollLedgerConfirm", UIParent)
    box:SetFrameStrata("DIALOG")
    box:SetClampedToScreen(true)
    box:SetWidth(WIDTH)
    box:EnableMouse(true)
    box:Hide()
    W.Skin(box, C.bg, C.accent)

    box.heading = W.Text(box, 10, C.accent)
    box.heading:SetPoint("TOPLEFT", 12, -12)
    box.heading:SetText(L["Use a bonus roll?"]:upper())

    box.title = W.Text(box, 14, C.text)
    box.title:SetPoint("TOPLEFT", 12, -28)
    box.title:SetPoint("TOPRIGHT", -12, -28)

    box.sub = W.Text(box, 11, C.muted)
    box.sub:SetPoint("TOPLEFT", 12, -46)
    box.sub:SetPoint("TOPRIGHT", -12, -46)

    box.rows = {
        spec = Line(box, L["Loot specialization"]),
        cost = Line(box, L["Cost"]),
        left = Line(box, L["Left on this list"]),
        reward = Line(box, L["Reward"]),
    }

    box.warning = W.Text(box, 11, C.warn)
    box.warning:SetWordWrap(true)
    box.warning:SetWidth(WIDTH - 24)
    box.warning:SetSpacing(2)

    box.status = W.Text(box, 12, C.accent)
    box.status:SetWordWrap(true)
    box.status:SetWidth(WIDTH - 24)

    box.cancel = W.Button(box, CANCEL or L["Cancel"], 90, 22, function() self:Lock() end)
    box.cancel:SetPoint("BOTTOMRIGHT", -10, 10)

    self.box = box
    return box
end

local function CurrencyText(prompt)
    local id = prompt and prompt.currency or ns.CURRENCY_FALLBACK
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(id)
    local name = info and info.name
    if type(name) ~= "string" or ns.IsSecret(name) then name = nil end
    local icon = info and info.iconFileID and ("|T" .. info.iconFileID .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
    local cost = prompt and prompt.cost
    local text
    if cost and cost > 0 and name then
        text = ("%d x %s%s"):format(cost, icon, name)
    elseif name then
        text = icon .. name
    elseif cost and cost > 0 then
        text = tostring(cost)
    end
    local have = info and info.quantity
    if text and type(have) == "number" and not ns.IsSecret(have) then
        text = text .. "  |cff999cad" .. L["(you have %d)"]:format(have) .. "|r"
    end
    return text
end

-- Fills the summary and sizes the box around what there is to say.
function Confirm:Fill(src, prompt)
    local box = self.box
    local title, sub = L["Bonus roll"], ""
    if src then title, sub = ns.DescribeSource(src) end
    box.title:SetText(title)
    box.sub:SetText(sub)

    local spec = ns.LootSpecID()
    local specName, specIcon = ns.SpecInfo(spec)
    local values = {}
    values.spec = (specIcon and ("|T" .. specIcon .. ":14:14:0:0:64:64:5:59:5:59|t ") or "") .. (specName or "?")
    values.cost = CurrencyText(prompt)

    local warning
    local remaining, total, stable
    if src then remaining, total, stable = ns.Data:Counts(src, spec) end
    if remaining and total and total > 0 then
        values.left = L["%d of %d"]:format(remaining, total)
        if remaining == 0 and stable then
            warning = L["Every item on this list is already marked as rolled for this loot specialization."]
        end
    end
    local reward = ns.Reward:For(src)
    if reward then values.reward = ns.Reward:Text(reward) end
    if not warning and spec ~= ns.CurrentSpecID() then
        warning = L["Your loot specialization is not the specialization you are playing."]
    end

    local y = -70
    for _, key in ipairs({ "spec", "cost", "left", "reward" }) do
        local row = box.rows[key]
        local value = values[key]
        row.label:SetShown(value ~= nil)
        row.value:SetShown(value ~= nil)
        if value then
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", 12, y)
            row.value:ClearAllPoints()
            row.value:SetPoint("TOPLEFT", 12 + W.TextWidth(row.label) + 8, y)
            row.value:SetPoint("TOPRIGHT", -12, y)
            row.value:SetText(value)
            if key == "left" then W.SetTextColor(row.value, remaining == 0 and C.warn or C.text) end
            y = y - 20
        end
    end

    box.warning:SetShown(warning ~= nil)
    if warning then
        y = y - 4
        box.warning:SetText(warning)
        box.warning:ClearAllPoints()
        box.warning:SetPoint("TOPLEFT", 12, y)
        y = y - math.max(14, box.warning:GetStringHeight() or 14) - 4
    end

    y = y - 6
    box.status:SetText(L["Press Roll again to use the bonus roll."])
    box.status:ClearAllPoints()
    box.status:SetPoint("TOPLEFT", 12, y)
    y = y - math.max(14, box.status:GetStringHeight() or 14)

    box:SetHeight(-y + 44)
end

-- First press: show the summary and let the next press through.
function Confirm:Review()
    local button, anchor, src, prompt, id = Target()
    if not button then return end
    local box = self:Build()
    self:Fill(src, prompt)

    -- Above the bonus roll window, or below it when the loot panel sits above.
    local panel = ns.db.settings.panel
    box:ClearAllPoints()
    if panel.enabled and panel.side == "ABOVE" then
        box:SetPoint("TOP", anchor, "BOTTOM", 0, -GAP)
    else
        box:SetPoint("BOTTOM", anchor, "TOP", 0, GAP)
    end
    box:Show()

    self.id = id
    self.unlockAt = GetTime() + UNLOCK_DELAY
    self.unlockedUntil = nil
end

-- Back to guarded, summary closed.
function Confirm:Lock()
    self.unlockAt, self.unlockedUntil = nil, nil
    if self.box then self.box:Hide() end
end

function Confirm:Unlocked()
    return self.unlockedUntil ~= nil
end

local function HideGuards(except)
    for _, guard in pairs(guards) do
        if guard ~= except then guard:Hide() end
    end
end

function Confirm:Fail()
    self.failed = true
    self:Lock()
    HideGuards()
    ns.Print(L["The bonus roll confirmation ran into an error and was switched off until the next reload."])
end

-- Called many times per second: puts the guard where it belongs.
function Confirm:Sync()
    if self.failed or not ns.db then return end
    local button, _, _, _, id
    if ns.db.settings.confirmRoll then
        button, _, _, _, id = Target()
    end
    if not button then
        if self.id then
            self.id = nil
            self:Lock()
        end
        HideGuards()
        return
    end
    if self.id ~= id then -- a different bonus roll than the one that was reviewed
        self:Lock()
        self.id = id
    end

    local now = GetTime()
    if self.unlockAt and now >= self.unlockAt then
        self.unlockAt = nil
        self.unlockedUntil = now + UNLOCK_TIME
    elseif self.unlockedUntil and now >= self.unlockedUntil then
        self:Lock()
    end

    local guard = Guard(button)
    HideGuards(guard)
    guard:SetShown(not self.unlockedUntil)
end

local driver = CreateFrame("Frame")
local elapsedTotal = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.05 then return end
    elapsedTotal = 0
    if not pcall(Confirm.Sync, Confirm) then Confirm:Fail() end
end)

-- Fills the summary on screen again. With rearm the Roll button is guarded
-- again for a moment, so the changed summary is seen before the next press.
function Confirm:Update(rearm)
    local box = self.box
    if not (box and box:IsShown()) then
        if rearm then self:Lock() end
        return
    end
    local ok = pcall(function()
        local button, _, src, prompt = Target()
        if not button then
            self:Lock()
            return
        end
        self:Fill(src, prompt)
        if rearm then
            self.unlockedUntil = nil
            self.unlockAt = GetTime() + SPEC_DELAY
        end
    end)
    if not ok then self:Fail() end
end

-- A summary made for one loot specialization does not confirm another: it is
-- written again for the new one, and the next press has to wait a moment.
ns.Listen("SPEC_CHANGED", function() Confirm:Update(true) end)
-- The list of the new loot specialization may arrive a moment later.
for _, message in ipairs({ "LIST_READY", "LIST_UPDATED", "POOL_CHANGED" }) do
    ns.Listen(message, function() Confirm:Update(false) end)
end
ns.Listen("PROMPT", function()
    Confirm.id = nil
    Confirm:Lock()
    if not pcall(Confirm.Sync, Confirm) then Confirm:Fail() end
end)
