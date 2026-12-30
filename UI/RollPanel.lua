local _, ns = ...

-- The panel that sits next to the bonus roll window and lists what the current
-- loot specialization can still receive from this boss or dungeon.
--
-- It is our own frame, only anchored to Blizzard's BonusRollFrame. Whether it
-- should be visible is polled a few times per second instead of hooking the
-- frame's scripts, which would taint the loot roll container.

local Panel = {}
ns.Panel = Panel

local L = ns.L
local W = ns.W
local C = W.C

local WIDTH, ROW, HEADER, FOOTER, GAP = 300, 26, 74, 30, 8

local ANCHORS = {
    RIGHT = { "BOTTOMLEFT", "BOTTOMRIGHT", GAP, 0 },
    LEFT  = { "BOTTOMRIGHT", "BOTTOMLEFT", -GAP, 0 },
    ABOVE = { "BOTTOM", "TOP", 0, GAP },
    BELOW = { "TOP", "BOTTOM", 0, -GAP },
}

local function Settings()
    return ns.db.settings.panel
end

function Panel:Build()
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "BonusRollLedgerPanel", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetWidth(WIDTH)
    frame:Hide()
    W.Skin(frame, C.bg)

    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("TOPRIGHT", -1, -1)
    stripe:SetHeight(2)
    W.Paint(stripe, C.accent)

    frame.title = W.Text(frame, 13, C.text)
    frame.title:SetPoint("TOPLEFT", 10, -11)
    frame.title:SetPoint("TOPRIGHT", -10, -11)

    frame.sub = W.Text(frame, 11, C.muted)
    frame.sub:SetPoint("TOPLEFT", 10, -28)
    frame.sub:SetPoint("TOPRIGHT", -10, -28)

    frame.specs = W.SpecRow(frame, 22, function(specID)
        if ns.LootSpecID() ~= specID and SetLootSpecialization then
            SetLootSpecialization(specID)
        end
    end, function(specID)
        if specID == ns.LootSpecID() then return L["Your loot specialization."] end
        return L["Click to make this your loot specialization."]
    end)
    frame.specs:SetPoint("TOPLEFT", 10, -45)

    frame.count = W.Text(frame, 12, C.text, "RIGHT")
    frame.count:SetPoint("TOPRIGHT", -10, -50)

    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -(HEADER - 1))
    line:SetPoint("TOPRIGHT", -1, -(HEADER - 1))
    line:SetHeight(1)
    W.Paint(line, C.border)

    frame.list = W.List(frame, ROW, function(list)
        return W.NewItemRow(list, nil, function(row, tooltip)
            local state = row.state
            if state.diff == "available" then
                tooltip:AddLine(L["The ledger says you rolled this, but the game still lists it."], C.warn[1], C.warn[2], C.warn[3], true)
            elseif state.diff == "gone" then
                tooltip:AddLine(L["The ledger says this is still left, but the game no longer lists it."], C.warn[1], C.warn[2], C.warn[3], true)
            elseif state.rolled then
                tooltip:AddLine(L["Already bonus rolled with this loot specialization."], C.good[1], C.good[2], C.good[3], true)
            end
        end)
    end, function(row, entry)
        W.DrawItemRow(row, entry.item, entry.state)
    end)
    frame.list:SetPoint("TOPLEFT", 1, -HEADER)
    frame.list:SetPoint("TOPRIGHT", -1, -HEADER)

    frame.empty = W.Text(frame, 12, C.muted, "CENTER")
    frame.empty:SetPoint("TOPLEFT", 12, -(HEADER + 12))
    frame.empty:SetPoint("TOPRIGHT", -12, -(HEADER + 12))
    frame.empty:SetWordWrap(true)

    frame.note = W.Text(frame, 10, C.faint)
    frame.note:SetPoint("BOTTOMLEFT", 10, 10)
    frame.note:SetPoint("BOTTOMRIGHT", -96, 10)

    frame.apply = W.Button(frame, L["Use game list"], 84, 20, function()
        if self.src then ns.Check:Apply(self.src, self:Spec()) end
    end)
    frame.apply:SetPoint("BOTTOMRIGHT", -8, 5)
    frame.apply.tipTitle = L["Use game list"]
    frame.apply.tipBody = L["Change the ledger for this loot specialization so it matches the list the game shows on the bonus roll window."]
    frame.apply:Hide()

    self.frame = frame
    return frame
end

-- The loot specialization the panel is about: the current one, or, once Roll
-- has been pressed, the one the roll was made with (changing the loot
-- specialization during the roll does not change the roll).
function Panel:Spec()
    if not self.preview then
        local prompt, roll = ns.Detect.prompt, BonusRollFrame
        if prompt and prompt.pressSpec and prompt.src == self.src
            and roll and (roll.state == "rolling" or roll.state == "slowing") then
            return prompt.pressSpec
        end
    end
    return ns.LootSpecID()
end

function Panel:Refresh()
    local frame, src = self.frame, self.src
    if not frame or not src then return end
    self.dirty = false

    local spec = self:Spec()
    local specName = ns.SpecInfo(spec) or "?"
    local title, sub = ns.DescribeSource(src)
    frame.title:SetText(title)
    frame.sub:SetText(sub)
    frame.specs:Update(spec)

    local pool, stable = ns.Journal:GetPool(src, spec)
    local diffs, diffCount = ns.Check:Differences(src, spec, pool)
    local entries, remaining = {}, 0
    if pool then
        local showRolled = Settings().showRolled
        for i = 1, #pool do
            local item = pool[i]
            local rolled = ns.Data:IsRolled(src.key, spec, item.id)
            if not rolled then remaining = remaining + 1 end
            if showRolled or not rolled then
                entries[#entries + 1] = { item = item, state = { rolled = rolled, diff = diffs and diffs[item.id], src = src } }
            end
        end
        W.SortPool(entries)
    end

    local rows = math.min(#entries, Settings().maxRows)
    local listHeight = rows * ROW
    frame.list:SetHeight(math.max(1, listHeight))
    frame.list:SetShown(rows > 0)
    frame.list:SetData(entries)

    if rows > 0 then
        frame.empty:Hide()
        frame.count:SetText(L["%d of %d left"]:format(remaining, #pool))
        W.SetTextColor(frame.count, remaining > 0 and C.text or C.good)
    else
        frame.count:SetText("")
        if not pool then
            frame.empty:SetText(L["No loot list for this activity. The roll is still recorded."])
        elseif #pool == 0 then
            frame.empty:SetText(stable and L["No loot found for this loot specialization."] or L["Reading the loot list..."])
        else
            frame.empty:SetText(L["Everything on this list has been rolled."])
        end
        frame.empty:Show()
        listHeight = 44
    end

    -- The note ends where the button begins, however wide a language makes it.
    local differs = diffCount and diffCount > 0
    frame.note:ClearAllPoints()
    frame.note:SetPoint("BOTTOMLEFT", 10, 10)
    if differs then
        frame.note:SetPoint("BOTTOMRIGHT", frame.apply, "BOTTOMLEFT", -6, 5)
    else
        frame.note:SetPoint("BOTTOMRIGHT", -10, 10)
    end

    local result = ns.Check:Get(src.key, spec)
    if diffCount and diffCount > 0 then
        frame.note:SetText(L["%d item(s) differ from the game's list"]:format(diffCount))
        W.SetTextColor(frame.note, C.warn)
        frame.apply:Show()
    else
        frame.apply:Hide()
        if result then
            frame.note:SetText(L["%s - matches the game's list"]:format(specName))
            W.SetTextColor(frame.note, C.good)
        else
            frame.note:SetText(L["Loot spec: %s"]:format(specName))
            W.SetTextColor(frame.note, C.faint)
        end
    end

    frame:SetHeight(HEADER + listHeight + FOOTER)
    ns.Check:Request(src, spec)
end

function Panel:Place(anchor)
    local frame = self.frame
    local side = Settings().side
    local scale = Settings().scale
    if self.anchor == anchor and self.side == side and self.scale == scale then return end
    self.anchor, self.side, self.scale = anchor, side, scale
    local point = ANCHORS[side] or ANCHORS.RIGHT
    frame:SetScale(scale)
    frame:ClearAllPoints()
    -- Our frame is scaled, the anchor is not: offsets are divided to stay 8 px apart.
    frame:SetPoint(point[1], anchor, point[2], point[3] / scale, point[4] / scale)
end

-- Called a few times per second: decides whether the panel belongs on screen.
function Panel:Sync()
    ns.Detect:Track()
    if not ns.db or not ns.char then return end
    local anchor, src
    if self.preview then
        anchor, src = self.placeholder, self.previewSrc
    elseif Settings().enabled then
        local roll = BonusRollFrame
        if roll and roll:IsShown() and (roll.state == "prompt" or roll.state == "rolling" or roll.state == "slowing") then
            local prompt = ns.Detect:ActivePrompt()
            if prompt then anchor, src = roll, prompt.src end
        end
    end

    if not anchor or not src then
        if self.frame and self.frame:IsShown() then self.frame:Hide() end
        self.src = nil
        return
    end

    local frame = self:Build()
    self:Place(anchor)
    if self.src ~= src then
        self.src = src
        self.dirty = true
    end
    if not frame:IsShown() then
        frame:Show()
        self.dirty = true
    end
    if self.dirty then self:Refresh() end
end

local driver = CreateFrame("Frame")
local elapsedTotal = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.1 then return end
    elapsedTotal = 0
    local ok, err = pcall(Panel.Sync, Panel)
    if not ok and not Panel.reported then
        Panel.reported = true
        ns.Print(L["The loot panel ran into an error: %s"]:format(tostring(err)))
    end
end)

local function MarkDirty()
    Panel.dirty = true
end
for _, message in ipairs({ "POOL_CHANGED", "LIST_READY", "LIST_UPDATED", "GAMECHECK", "SPEC_CHANGED", "SETTINGS", "PROMPT" }) do
    ns.Listen(message, MarkDirty)
end

-- ── Preview: try the panel without spending a bonus roll ──────────────────────

local function PreviewSource()
    -- The last thing rolled on, else the first dungeon or boss of the season.
    local history = ns.char.history
    for index = #history, 1, -1 do
        local entry = history[index]
        if entry.kind == "raid" or entry.kind == "mplus" then
            return ns.MakeSource({ kind = entry.kind, inst = entry.inst, enc = entry.enc, diff = entry.diff,
                level = entry.level, tier = entry.tier })
        end
    end
    local season = ns.Journal:GetSeason()
    local dungeon = season.dungeons[1]
    if dungeon then
        return ns.MakeSource({ kind = "mplus", inst = dungeon.inst, diff = ns.MYTHIC_KEYSTONE, tier = "H" })
    end
    local raid = season.raids[1]
    local boss = raid and raid.bosses[1]
    if boss then
        return ns.MakeSource({ kind = "raid", inst = boss.inst, enc = boss.enc, diff = 15 })
    end
    return nil
end

function Panel:TogglePreview()
    if self.preview then
        self.preview = false
        if self.placeholder then self.placeholder:Hide() end
        return
    end
    if not ns.char then return end
    local src = PreviewSource()
    if not src then
        ns.Print(L["No dungeon or raid data yet. Try again in a moment."])
        return
    end

    if not self.placeholder then
        -- Stands in for the bonus roll window; drag it to see the panel follow.
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetSize(276, 78)
        holder:SetPoint("CENTER", 0, -120)
        holder:SetFrameStrata("HIGH")
        holder:SetMovable(true)
        holder:EnableMouse(true)
        holder:SetClampedToScreen(true)
        holder:RegisterForDrag("LeftButton")
        holder:SetScript("OnDragStart", holder.StartMoving)
        holder:SetScript("OnDragStop", holder.StopMovingOrSizing)
        W.Skin(holder, C.panel, C.accent)
        local text = W.Text(holder, 12, C.text, "CENTER")
        text:SetPoint("TOPLEFT", 8, -14)
        text:SetPoint("TOPRIGHT", -8, -14)
        text:SetText(L["Bonus roll window (preview)"])
        local hint = W.Text(holder, 10, C.muted, "CENTER")
        hint:SetPoint("TOPLEFT", 8, -32)
        hint:SetPoint("TOPRIGHT", -8, -32)
        hint:SetText(L["Drag me. Nothing is rolled or spent."])
        local close = W.Button(holder, L["Close preview"], 110, 20, function() self:TogglePreview() end)
        close:SetPoint("BOTTOMRIGHT", -8, 8)
        -- Stands in for the Roll button, so the confirmation can be tried too.
        holder.roll = W.Button(holder, ROLL or L["Roll"], 70, 20, function()
            ns.Print(L["Preview: nothing was rolled."])
            ns.RollConfirm:Lock()
        end)
        holder.roll:SetPoint("BOTTOMLEFT", 8, 8)
        self.placeholder = holder
    end
    self.previewSrc = src
    self.preview = true
    self.placeholder:Show()
end
