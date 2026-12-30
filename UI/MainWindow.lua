local _, ns = ...

-- The main window: a loot browser (also used to add rolls made before the addon
-- was installed), the roll history, the list of characters, and the settings.
-- The loot browser and the history show one character at a time: the one being
-- played, or any other picked from the menu in the title bar.

local Window = {}
ns.Window = Window

local L = ns.L
local W = ns.W
local C = W.C

local WIDTH, HEIGHT = 880, 648

StaticPopupDialogs["BONUSROLLLEDGER_CONFIRM"] = {
    text = "%s",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, callback)
        if type(callback) == "function" then callback() end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

local function Confirm(text, callback)
    StaticPopup_Show("BONUSROLLLEDGER_CONFIRM", text, nil, callback)
end

local function Heading(parent, text)
    local heading = W.Text(parent, 11, C.accent)
    heading:SetText(text:upper())
    return heading
end

local function Paragraph(parent, text, width)
    local paragraph = W.Text(parent, 11, C.muted)
    paragraph:SetWordWrap(true)
    paragraph:SetWidth(width)
    paragraph:SetSpacing(2)
    paragraph:SetText(text)
    return paragraph
end

-- ── The character on show ────────────────────────────────────────────────────

-- Returns the character the window shows, its key, and whether it is the one
-- being played. It starts as the character being played and stays on whatever
-- the player picks until the interface is loaded again; the pick is not saved.
function Window:Char()
    local char = self.charKey and ns.db.chars[self.charKey]
    if not char then
        self.charKey, char = ns.charKey, ns.char
    end
    return char, self.charKey, self.charKey == ns.charKey
end

function Window:SetChar(key)
    if not ns.db.chars[key] then return end
    self.charKey = key
    local char, _, own = self:Char()
    self.specByChar = self.specByChar or {}
    local spec = own and ns.LootSpecID() or self.specByChar[key]
    if not spec then
        local first = ns.ClassSpecs(char.classID)[1]
        spec = first and first.id or 0
    end
    self.spec = spec
    self:UpdateCharButton()
    self.dirty = true
end

function Window:UpdateCharButton()
    local button = self.charButton
    if not button then return end
    local char, key = self:Char()
    button:SetLabel(ns.CharName(char, key, true))
    button:SetWidth(button:GetWidth() + 14) -- room for the arrow
end

function Window:CharMenu(owner)
    local items = { { header = true, text = L["Characters"] } }
    local _, shown = self:Char()
    for _, entry in ipairs(ns.Characters()) do
        local key = entry.key
        items[#items + 1] = {
            text = ns.CharName(entry.char, key, true),
            right = L["%d rolls"]:format(#(entry.char.history or {})),
            checked = key == shown,
            onClick = function() self:SetChar(key) end,
        }
    end
    return W.Menu(owner, items, 240)
end

-- ── Loot browser ─────────────────────────────────────────────────────────────

local RAID_OPTIONS = {
    { value = 17, text = L["LFR"] },
    { value = 14, text = PLAYER_DIFFICULTY1 or L["Normal"] },
    { value = 15, text = PLAYER_DIFFICULTY2 or L["Heroic"] },
    { value = 16, text = PLAYER_DIFFICULTY6 or L["Mythic"] },
}
local KEY_OPTIONS = {
    { value = "H", text = L["+10 and above"] },
    { value = "L", text = L["+9 and below"] },
}

function Window:CurrentSource()
    local sel = self.sel
    if not sel then return nil end
    local key
    if sel.kind == "mplus" then
        key = "M:" .. sel.inst .. ":" .. self.tier
    else
        key = "R:" .. sel.enc .. ":" .. self.raidDiff
    end
    if not self.src or self.src.key ~= key then
        if sel.kind == "mplus" then
            self.src = ns.MakeSource({ kind = "mplus", inst = sel.inst, diff = ns.MYTHIC_KEYSTONE,
                tier = self.tier, name = sel.name })
        else
            self.src = ns.MakeSource({ kind = "raid", inst = sel.inst, enc = sel.enc, diff = self.raidDiff,
                name = sel.name })
        end
    end
    return self.src
end

local function RolledCount(poolKey, specID)
    local pool = Window:Char().pools[poolKey]
    local spec = pool and pool[specID]
    local count = 0
    if spec then
        for _ in pairs(spec) do count = count + 1 end
    end
    return count
end

function Window:BuildLootPage(page)
    local left = CreateFrame("Frame", nil, page)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(250)
    W.Skin(left, C.panel)

    self.sourceList = W.List(left, 24, function(list)
        local row = CreateFrame("Button", nil, list)
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        row.fill:Hide()
        row.text = W.Text(row, 12, C.text)
        row.text:SetPoint("LEFT", 10, 0)
        row.text:SetPoint("RIGHT", -34, 0)
        row.count = W.Text(row, 11, C.good, "RIGHT")
        row.count:SetPoint("RIGHT", -8, 0)
        row:SetScript("OnEnter", function(self)
            if self.entry and not self.entry.header and self.entry ~= Window.sel then
                W.Paint(self.fill, C.hover)
                self.fill:Show()
            end
        end)
        row:SetScript("OnLeave", function(self)
            if self.entry ~= Window.sel then self.fill:Hide() end
        end)
        row:SetScript("OnClick", function(self)
            if not self.entry or self.entry.header then return end
            Window.sel = self.entry
            Window:RefreshLoot()
        end)
        return row
    end, function(row, entry)
        row.entry = entry
        if entry.header then
            row.text:SetText(entry.header:upper())
            row.text:SetFont(row.text:GetFont(), 10, "")
            W.SetTextColor(row.text, C.accent)
            row.count:SetText("")
            row.fill:Hide()
            return
        end
        row.text:SetFont(row.text:GetFont(), 12, "")
        row.text:SetText(entry.name or "?")
        local selected = entry == Window.sel
        W.SetTextColor(row.text, selected and C.text or C.muted)
        W.Paint(row.fill, C.select)
        row.fill:SetShown(selected)
        local key = entry.kind == "mplus" and ("M:" .. entry.inst .. ":" .. Window.tier)
            or ("R:" .. entry.enc .. ":" .. Window.raidDiff)
        local count = RolledCount(key, Window.spec)
        row.count:SetText(count > 0 and tostring(count) or "")
    end)
    self.sourceList:SetPoint("TOPLEFT", 1, -5)
    self.sourceList:SetPoint("BOTTOMRIGHT", -1, 5)

    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
    right:SetPoint("BOTTOMRIGHT")
    W.Skin(right, C.panel)
    self.lootRight = right

    right.title = W.Text(right, 15, C.text)
    right.title:SetPoint("TOPLEFT", 14, -14)
    right.title:SetPoint("TOPRIGHT", -150, -14)

    right.count = W.Text(right, 12, C.text, "RIGHT")
    right.count:SetPoint("TOPRIGHT", -14, -16)

    self.diffPicker = W.Segment(right, RAID_OPTIONS, 80, function(value)
        if self.sel and self.sel.kind == "mplus" then
            self.tier = value
        else
            self.raidDiff = value
        end
        self:RefreshLoot()
    end)
    self.diffPicker:SetPoint("TOPLEFT", 14, -42)

    self.specPicker = W.SpecRow(right, 24, function(specID)
        self.spec = specID
        local _, key = self:Char()
        self.specByChar = self.specByChar or {}
        self.specByChar[key] = specID
        self:RefreshLoot()
    end, function(specID)
        local _, _, own = self:Char()
        if own and specID == ns.LootSpecID() then return L["Your current loot specialization."] end
        return L["Show the list of this loot specialization."]
    end)
    self.specPicker:SetPoint("TOPRIGHT", -14, -42)

    -- Between the two pickers; cut short rather than drawn over them.
    right.specLabel = W.Text(right, 11, C.muted, "RIGHT")
    right.specLabel:SetPoint("RIGHT", self.specPicker, "LEFT", -8, 0)
    right.specLabel:SetPoint("LEFT", self.diffPicker, "RIGHT", 8, 0)

    -- Adding rolls made before the addon was installed happens right here.
    right.hint = Paragraph(right, "", WIDTH - 320)
    right.hint:SetPoint("TOPLEFT", 14, -76)

    local line = right:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -112)
    line:SetPoint("TOPRIGHT", -1, -112)
    line:SetHeight(1)
    W.Paint(line, C.border)

    self.itemList = W.List(right, 28, function(list)
        return W.NewItemRow(list, function(row, mouseButton)
            local src = Window:CurrentSource()
            if not src or not row.itemID then return end
            if mouseButton == "RightButton" then
                ns.Journal:SetExcluded(row.itemID, not row.state.excluded)
            elseif not row.state.excluded then
                ns.Data:SetManual(src, Window.spec, row.itemID, not row.state.rolled, Window:Char())
            end
        end, function(row, tooltip)
            local state = row.state
            if state.excluded then
                tooltip:AddLine(L["Right-click: put back into the bonus pool"], C.muted[1], C.muted[2], C.muted[3])
            elseif state.rolled then
                tooltip:AddLine(L["Click: mark as not rolled"], C.muted[1], C.muted[2], C.muted[3])
            else
                tooltip:AddLine(L["Click: mark as already bonus rolled"], C.good[1], C.good[2], C.good[3])
                tooltip:AddLine(L["Right-click: not in the bonus pool"], C.muted[1], C.muted[2], C.muted[3])
            end
        end)
    end, function(row, entry)
        W.DrawItemRow(row, entry.item, entry.state)
    end)
    self.itemList:SetPoint("TOPLEFT", 1, -113)
    self.itemList:SetPoint("BOTTOMRIGHT", -1, 44)

    right.empty = W.Text(right, 12, C.muted, "CENTER")
    right.empty:SetPoint("TOPLEFT", 20, -150)
    right.empty:SetPoint("TOPRIGHT", -20, -150)
    right.empty:SetWordWrap(true)

    local footer = right:CreateTexture(nil, "ARTWORK")
    footer:SetPoint("BOTTOMLEFT", 1, 43)
    footer:SetPoint("BOTTOMRIGHT", -1, 43)
    footer:SetHeight(1)
    W.Paint(footer, C.border)

    right.clearSpec = W.Button(right, L["Clear this loot spec"], 150, 24, function()
        local src = self:CurrentSource()
        if not src then return end
        Confirm(L["Clear every mark of this loot specialization on this list? The roll history is kept."], function()
            ns.Data:ResetPool(src.key, self.spec, self:Char())
        end)
    end)
    right.clearSpec:SetPoint("BOTTOMLEFT", 10, 10)

    right.clearAll = W.Button(right, L["Clear all loot specs"], 150, 24, function()
        local src = self:CurrentSource()
        if not src then return end
        Confirm(L["Clear the marks of every loot specialization on this list? The roll history is kept."], function()
            ns.Data:ResetPool(src.key, nil, self:Char())
        end)
    end)
    right.clearAll:SetPoint("LEFT", right.clearSpec, "RIGHT", 8, 0)

    right.check = W.Button(right, L["Use game list"], 130, 24, function()
        local src = self:CurrentSource()
        local _, _, own = self:Char()
        if src and own then ns.Check:Apply(src, self.spec) end
    end)
    right.check:SetPoint("BOTTOMRIGHT", -10, 10)
    right.check.tipTitle = L["Use game list"]
    right.check.tipBody = L["Change the marks so they match what the game says this loot specialization can still receive. Available after you have seen a bonus roll window for this list, and only for your current loot specialization."]

    right.checkNote = W.Text(right, 11, C.muted, "RIGHT")
    right.checkNote:SetPoint("RIGHT", right.check, "LEFT", -10, 0)
    right.checkNote:SetPoint("LEFT", right.clearAll, "RIGHT", 10, 0)
end

function Window:RefreshSources()
    local season = ns.Journal:GetSeason()
    local rows = {}
    if #season.dungeons > 0 then
        rows[#rows + 1] = { header = L["Mythic+ dungeons"] }
        for _, dungeon in ipairs(season.dungeons) do rows[#rows + 1] = dungeon end
    end
    for _, raid in ipairs(season.raids) do
        rows[#rows + 1] = { header = raid.name or L["Raid"] }
        for _, boss in ipairs(raid.bosses) do rows[#rows + 1] = boss end
    end
    self.seasonComplete = season.complete and #season.dungeons > 0
    self.seasonRaids = season.raids
    -- The rows are new tables when the season was read again: keep the selection.
    local sel = self.sel
    if sel then
        self.sel = nil
        for _, row in ipairs(rows) do
            if not row.header and row.kind == sel.kind and row.inst == sel.inst and row.enc == sel.enc then
                self.sel = row
                break
            end
        end
    end
    if not self.sel then
        for _, row in ipairs(rows) do
            if not row.header then
                self.sel = row
                break
            end
        end
    end
    self.sourceList:SetData(rows)
end

function Window:RefreshLoot()
    self.dirty = false
    -- Also after the season was read again ("Reload loot tables").
    if not self.seasonComplete or ns.Journal:GetSeason().raids ~= self.seasonRaids then
        self:RefreshSources()
    else
        self.sourceList:Refresh()
    end

    local right = self.lootRight
    local src = self:CurrentSource()
    local char, charKey, own = self:Char()
    local isKey = self.sel and self.sel.kind == "mplus"
    self.diffPicker:SetOptions(isKey and KEY_OPTIONS or RAID_OPTIONS, isKey and 110 or 80)
    self.diffPicker:SetValue(isKey and self.tier or self.raidDiff)
    self.specPicker:Update(self.spec, char.classID)
    right.specLabel:SetText(L["Loot spec: %s"]:format(ns.SpecInfo(self.spec) or "?"))
    if own then
        right.hint:SetText(L["Add past rolls: click every item you already bonus rolled with this loot specialization. Click again to undo. Right-click an item the bonus roll can never give to take it out of the list."])
    else
        right.hint:SetText(L["You are looking at %s. Click every item that character already bonus rolled with this loot specialization. Click again to undo."]:format(ns.CharName(char, charKey)))
    end

    if not src then
        right.title:SetText(ns.TITLE)
        right.count:SetText("")
        right.empty:SetText(L["Reading this season's dungeons and raids. If the Adventure Guide is open, close it first."])
        right.empty:Show()
        self.itemList:SetData({})
        return
    end

    local title, sub = ns.DescribeSource(src)
    right.title:SetText(title .. "  |cff999cad" .. sub .. "|r")

    local pool, stable = ns.Journal:GetPool(src, self.spec, true, char.classID)
    -- The game's own list can only be read for the character being played.
    local canCheck = own and ns.Check:CanCheck(src) and self.spec == ns.LootSpecID()
        and ns.db.settings.gameCheck ~= "OFF"
    if canCheck then ns.Check:Request(src, self.spec) end
    local diffs, diffCount
    if own then diffs, diffCount = ns.Check:Differences(src, self.spec, pool) end

    local entries, remaining, total = {}, 0, 0
    for i = 1, pool and #pool or 0 do
        local item = pool[i]
        local rolled = ns.Data:IsRolled(src.key, self.spec, item.id, char)
        if not item.excluded then
            total = total + 1
            if not rolled then remaining = remaining + 1 end
        end
        entries[#entries + 1] = { item = item,
            state = { rolled = rolled, excluded = item.excluded, diff = diffs and diffs[item.id], src = src } }
    end
    W.SortPool(entries)
    self.itemList:SetData(entries)

    if #entries == 0 then
        right.count:SetText("")
        right.empty:SetText(stable and L["No loot found for this loot specialization."] or L["Reading the loot list..."])
        right.empty:Show()
    else
        right.empty:Hide()
        right.count:SetText(L["%d of %d left"]:format(remaining, total))
        W.SetTextColor(right.count, remaining > 0 and C.text or C.good)
    end

    right.check:SetLocked(not (diffCount and diffCount > 0))
    if diffCount and diffCount > 0 then
        right.checkNote:SetText(L["%d item(s) differ from the game's list"]:format(diffCount))
        W.SetTextColor(right.checkNote, C.warn)
    elseif own and ns.Check:Get(src.key, self.spec) then
        right.checkNote:SetText(L["Matches the game's list"])
        W.SetTextColor(right.checkNote, C.good)
    else
        right.checkNote:SetText("")
    end
end

-- ── History ──────────────────────────────────────────────────────────────────

function Window:BuildHistoryPage(page)
    W.Skin(page, C.panel)

    page.summary = W.Text(page, 12, C.text)
    page.summary:SetPoint("TOPLEFT", 14, -14)

    page.hint = W.Text(page, 11, C.muted, "RIGHT")
    page.hint:SetPoint("TOPRIGHT", -14, -15)
    page.hint:SetText(L["Shift-click an item to link it. Right-click a row to delete it."])

    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -38)
    line:SetPoint("TOPRIGHT", -1, -38)
    line:SetHeight(1)
    W.Paint(line, C.border)

    self.historyList = W.List(page, 28, function(list)
        local row = CreateFrame("Button", nil, list)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetAllPoints()
        W.Paint(row.hover, C.hover)
        row.hover:Hide()

        row.date = W.Text(row, 11, C.muted)
        row.date:SetPoint("LEFT", 12, 0)
        row.date:SetWidth(100)

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 116, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        row.specName = W.Text(row, 11, C.muted)
        row.specName:SetPoint("RIGHT", -8, 0)
        row.specName:SetWidth(96)

        row.specIcon = row:CreateTexture(nil, "ARTWORK")
        row.specIcon:SetSize(18, 18)
        row.specIcon:SetPoint("RIGHT", row.specName, "LEFT", -6, 0)
        row.specIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        row.source = W.Text(row, 11, C.muted)
        row.source:SetPoint("RIGHT", row.specIcon, "LEFT", -12, 0)
        row.source:SetWidth(250)

        row.item = W.Text(row, 12, C.text)
        row.item:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.item:SetPoint("RIGHT", row.source, "LEFT", -10, 0)

        row:SetScript("OnEnter", function(self)
            self.hover:Show()
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if entry.link then
                GameTooltip:SetHyperlink(entry.link)
            else
                GameTooltip:SetItemByID(entry.item)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine((entry.title or "?") .. " - " .. (entry.sub or ""), 1, 1, 1)
            if entry.manual then
                GameTooltip:AddLine(L["Added by hand."], C.muted[1], C.muted[2], C.muted[3])
            elseif entry.cost and entry.cost > 0 then
                GameTooltip:AddLine(L["Cost: %d"]:format(entry.cost), C.muted[1], C.muted[2], C.muted[3])
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self)
            self.hover:Hide()
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", function(self, mouseButton)
            local entry = self.entry
            if not entry then return end
            if mouseButton == "RightButton" then
                Confirm(L["Delete this roll from the history? If its item is still marked as rolled, the mark is cleared too."], function()
                    ns.Data:DeleteHistory(entry, Window:Char())
                end)
            elseif entry.link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
                HandleModifiedItemClick(entry.link)
            end
        end)
        return row
    end, function(row, entry)
        row.entry = entry
        row.date:SetText(date(L["%m/%d  %H:%M"], entry.t))
        local _, _, _, _, icon = C_Item.GetItemInfoInstant(entry.item)
        row.icon:SetTexture(icon or 134400)
        local name = C_Item.GetItemNameByID(entry.item) or (entry.link and entry.link:match("%[(.-)%]")) or L["item %d"]:format(entry.item)
        row.item:SetText(name)
        local quality = C_Item.GetItemQualityByID(entry.item) or 4
        if C_Item.GetItemQualityColor then
            local r, g, b = C_Item.GetItemQualityColor(quality)
            row.item:SetTextColor(r, g, b, 1)
        end
        row.source:SetText((entry.title or "?") .. "  |cff6b6e80" .. (entry.sub or "") .. "|r")
        local specName, specIcon = ns.SpecInfo(entry.spec)
        row.specName:SetText((specName or "?") .. (entry.manual and " *" or ""))
        row.specIcon:SetTexture(specIcon or 134400)
    end)
    self.historyList:SetPoint("TOPLEFT", 1, -39)
    self.historyList:SetPoint("BOTTOMRIGHT", -1, 5)

    page.empty = W.Text(page, 12, C.muted, "CENTER")
    page.empty:SetPoint("TOPLEFT", 20, -90)
    page.empty:SetPoint("TOPRIGHT", -20, -90)
    page.empty:SetWordWrap(true)
    page.empty:SetText(L["No bonus rolls recorded yet. They appear here as you roll. Rolls from before the addon was installed can be added on the Loot tables tab."])
end

function Window:RefreshHistory()
    self.dirty = false
    local page = self.pages.history
    local history = self:Char().history
    local rows, manual = {}, 0
    for index = #history, 1, -1 do
        rows[#rows + 1] = history[index]
        if history[index].manual then manual = manual + 1 end
    end
    self.historyList:SetData(rows)
    page.empty:SetShown(#rows == 0)
    if manual > 0 then
        page.summary:SetText(L["%d bonus rolls (%d added by hand, marked *)"]:format(#rows, manual))
    else
        page.summary:SetText(L["%d bonus rolls"]:format(#rows))
    end
end

-- ── Characters ───────────────────────────────────────────────────────────────

function Window:BuildCharsPage(page)
    W.Skin(page, C.panel)

    page.hint = Paragraph(page, L["Click a character to see its loot tables and history. Right-click for more. Characters appear here after they have logged in with the addon."], WIDTH - 60)
    page.hint:SetPoint("TOPLEFT", 14, -12)

    local function Column(text, justify)
        local label = W.Text(page, 10, C.accent, justify)
        label:SetText(text:upper())
        return label
    end
    local headName, headRolls = Column(L["Character"]), Column(L["Rolls available"], "RIGHT")
    local headLast, headSeen = Column(L["Last bonus roll"]), Column(L["Last played"], "RIGHT")
    headName:SetPoint("TOPLEFT", 14, -50)
    headRolls:SetPoint("TOPLEFT", 230, -50)
    headRolls:SetWidth(140)
    headLast:SetPoint("TOPLEFT", 400, -50)
    headSeen:SetPoint("TOPRIGHT", -20, -50)

    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -68)
    line:SetPoint("TOPRIGHT", -1, -68)
    line:SetHeight(1)
    W.Paint(line, C.border)

    self.charList = W.List(page, 30, function(list)
        local row = CreateFrame("Button", nil, list)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetAllPoints()
        W.Paint(row.hover, C.hover)
        row.hover:Hide()
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        W.Paint(row.fill, C.select)

        row.name = W.Text(row, 12, C.text)
        row.name:SetPoint("LEFT", 13, 0)
        row.name:SetWidth(215)
        row.rolls = W.Text(row, 12, C.text, "RIGHT")
        row.rolls:SetPoint("LEFT", 229, 0)
        row.rolls:SetWidth(140)
        row.seen = W.Text(row, 11, C.muted, "RIGHT")
        row.seen:SetPoint("RIGHT", -13, 0)
        row.seen:SetWidth(110)
        row.last = W.Text(row, 11, C.muted)
        row.last:SetPoint("LEFT", 399, 0)
        row.last:SetPoint("RIGHT", row.seen, "LEFT", -10, 0)

        row:SetScript("OnEnter", function(self)
            self.hover:Show()
            local entry = self.entry
            if not entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
            GameTooltip:SetText(ns.CharName(entry.char, entry.key, true))
            local _, coins = ns.RollsAvailable(entry.char)
            if coins then
                local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, ns.CURRENCY_FALLBACK)
                local name = ok and type(info) == "table" and info.name or L["Rolls available"]
                GameTooltip:AddDoubleLine(name, tostring(coins), 1, 1, 1, 1, 1, 1)
            else
                GameTooltip:AddLine(L["Rolls available: not known yet. Log in on this character once."], C.muted[1], C.muted[2], C.muted[3], true)
            end
            GameTooltip:AddLine(L["Bonus rolls recorded on this character: %d"]:format(#(entry.char.history or {})), C.muted[1], C.muted[2], C.muted[3])
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self) self.hover:Hide(); GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self, mouseButton)
            local entry = self.entry
            if not entry then return end
            GameTooltip:Hide()
            if mouseButton ~= "RightButton" then
                Window:SetChar(entry.key)
                Window:Show("loot")
                return
            end
            local name = ns.CharName(entry.char, entry.key, true)
            local items = {
                { text = L["Show loot tables"], onClick = function() Window:SetChar(entry.key); Window:Show("loot") end },
                { text = L["Show history"], onClick = function() Window:SetChar(entry.key); Window:Show("history") end },
                { text = L["Erase bonus roll data"], onClick = function()
                    Confirm(L["Erase every recorded bonus roll and every mark of %s? This cannot be undone."]:format(name), function()
                        ns.Data:WipeCharacter(entry.char)
                    end)
                end },
            }
            if entry.key ~= ns.charKey then
                items[#items + 1] = { text = L["Remove from this list"], onClick = function()
                    Confirm(L["Remove %s and everything recorded for it? This cannot be undone."]:format(name), function()
                        ns.Data:RemoveCharacter(entry.key)
                    end)
                end }
            end
            W.Menu(self, items, 200)
        end)
        return row
    end, function(row, entry)
        row.entry = entry
        local char = entry.char
        local _, shown = Window:Char()
        row.fill:SetShown(entry.key == shown)
        local name = ns.CharName(char, entry.key, true)
        if entry.key == ns.charKey then name = name .. "  |cff6b6e80" .. L["(playing)"] .. "|r" end
        row.name:SetText(name)

        local history = char.history or {}
        local available = ns.RollsAvailable(char)
        row.rolls:SetText(available and tostring(available) or "-")
        W.SetTextColor(row.rolls, (available or 0) > 0 and C.text or C.muted)
        local last = history[#history]
        for index = #history - 1, 1, -1 do
            if history[index].t > last.t then last = history[index] end
        end
        if last then
            local item = C_Item.GetItemNameByID(last.item) or (last.link and last.link:match("%[(.-)%]")) or L["item %d"]:format(last.item)
            row.last:SetText(date(L["%m/%d  %H:%M"], last.t) .. "   " .. item)
        else
            row.last:SetText(L["No bonus rolls yet"])
        end
        row.seen:SetText(char.lastSeen and date(L["%m/%d/%Y"], char.lastSeen) or "")
    end)
    self.charList:SetPoint("TOPLEFT", 1, -69)
    self.charList:SetPoint("BOTTOMRIGHT", -1, 5)
end

function Window:RefreshChars()
    self.dirty = false
    self.charList:SetData(ns.Characters())
end

-- ── Settings ─────────────────────────────────────────────────────────────────

function Window:BuildSettingsPage(page)
    W.Skin(page, C.panel)
    local settings = ns.db.settings
    local controls = {}
    local function Changed()
        ns.Fire("SETTINGS")
    end

    local y = -16
    local function Place(widget, x, height)
        widget:SetPoint("TOPLEFT", x or 16, y)
        y = y - (height or 28)
        return widget
    end
    -- Labelled rows: every label is measured first so the controls line up
    -- behind the longest one, whatever the language.
    local labelled, column = {}, 130
    local function Row(text, widget, height)
        local label = W.Text(page, 12, C.text)
        label:SetText(text)
        label:SetPoint("TOPLEFT", 16, y - 5)
        column = math.max(column, 16 + W.TextWidth(label) + 16)
        labelled[#labelled + 1] = { widget = widget, y = y }
        y = y - (height or 32)
        return widget
    end

    Place(Heading(page, L["Loot panel"]), 16, 22)
    controls[#controls + 1] = Place(W.Check(page, L["Show the loot panel next to the bonus roll window"], nil,
        function() return settings.panel.enabled end,
        function(value) settings.panel.enabled = value; Changed() end))

    local side = Row(L["Position"], W.Segment(page, {
        { value = "LEFT", text = L["Left"] },
        { value = "RIGHT", text = L["Right"] },
        { value = "ABOVE", text = L["Above"] },
        { value = "BELOW", text = L["Below"] },
    }, 80, function(value) settings.panel.side = value; Changed() end))
    side:SetValue(settings.panel.side)

    local scale = Row(L["Size"], W.Segment(page, {
        { value = 0.8, text = "80%" },
        { value = 0.9, text = "90%" },
        { value = 1, text = "100%" },
        { value = 1.15, text = "115%" },
        { value = 1.3, text = "130%" },
    }, 64, function(value) settings.panel.scale = value; Changed() end))
    scale:SetValue(settings.panel.scale)

    local rows = Row(L["Rows shown"], W.Segment(page, {
        { value = 8, text = "8" },
        { value = 12, text = "12" },
        { value = 16, text = "16" },
        { value = 20, text = "20" },
    }, 64, function(value) settings.panel.maxRows = value; Changed() end))
    rows:SetValue(settings.panel.maxRows)

    for _, entry in ipairs(labelled) do
        entry.widget:SetPoint("TOPLEFT", column, entry.y)
    end

    controls[#controls + 1] = Place(W.Check(page, L["Also list items that were already rolled"], nil,
        function() return settings.panel.showRolled end,
        function(value) settings.panel.showRolled = value; Changed() end))

    local preview = Place(W.Button(page, L["Preview the panel"], 150, 24, function()
        ns.Panel:TogglePreview()
    end), 16, 38)
    preview.tipTitle = L["Preview the panel"]
    preview.tipBody = L["Shows the loot panel next to a stand-in for the bonus roll window. Nothing is rolled or spent."]

    Place(Heading(page, L["Bonus roll window"]), 16, 22)
    controls[#controls + 1] = Place(W.Check(page, L["Ask before a bonus roll is used"],
        L["Guards the Roll button. The first press only shows what the roll costs, your loot specialization and what is left on the list. Pressing Roll again uses the bonus roll."],
        function() return settings.confirmRoll end,
        function(value) settings.confirmRoll = value; Changed() end), 16, 34)

    Place(Heading(page, L["When a loot specialization finishes its list"]), 16, 22)
    local rule = Place(W.Segment(page, {
        { value = "ALL", text = L["Every loot spec starts over"],
            tip = L["Rolling the last item of one loot specialization's list starts the list over for all of them. This is how Blizzard support describes it."] },
        { value = "SPEC", text = L["Only that loot spec starts over"],
            tip = L["Only the loot specialization that finished its list starts over. Some players have reported this instead."] },
    }, 220, function(value) settings.resetRule = value; Changed() end), 16, 36)
    rule:SetValue(settings.resetRule)

    Place(Heading(page, L["Check the ledger against the game"]), 16, 22)
    local checkTip = L["The chest on the bonus roll window lists what your current loot specialization can still receive. The addon can compare that with its own record whenever a bonus roll window is up."]
    local check = Place(W.Segment(page, {
        { value = "OFF", text = L["Off"], tip = checkTip },
        { value = "SHOW", text = L["Show differences"], tip = checkTip },
        { value = "AUTO", text = L["Correct automatically"], tip = checkTip },
    }, 160, function(value) settings.gameCheck = value; Changed() end), 16, 36)
    check:SetValue(settings.gameCheck)

    Place(Heading(page, L["Other"]), 16, 22)
    controls[#controls + 1] = Place(W.Check(page, L["Show a button on the minimap"], nil,
        function() return settings.minimap.show end,
        function(value) settings.minimap.show = value; Changed() end))
    controls[#controls + 1] = Place(W.Check(page, L["Say in chat when a bonus roll is recorded"], nil,
        function() return settings.announce end,
        function(value) settings.announce = value; Changed() end))
    controls[#controls + 1] = Place(W.Check(page, L["Show items at the level a bonus roll gives (for example Myth 6/6)"],
        L["Item tooltips in the loot panel and the loot browser show the item as a bonus roll would award it, instead of the boss's normal drop."],
        function() return settings.rewardTooltips end,
        function(value) settings.rewardTooltips = value; Changed() end), 16, 34)

    local reread = W.Button(page, L["Read loot tables again"], 170, 24, function()
        ns.Journal:ClearCache()
        ns.Print(L["Loot tables cleared. They are read again from the Adventure Guide when needed."])
    end)
    reread:SetPoint("TOPLEFT", 16, y)

    local wipe = W.Button(page, L["Erase this character's data"], 200, 24, function()
        Confirm(L["Erase every recorded bonus roll and every mark of this character? This cannot be undone."], function()
            ns.Data:WipeCharacter()
        end)
    end)
    wipe:SetPoint("LEFT", reread, "RIGHT", 8, 0)

    page.controls = controls
end

-- ── Frame and tabs ───────────────────────────────────────────────────────────

local TABS = {
    { value = "loot", text = L["Loot tables"] },
    { value = "history", text = L["History"] },
    { value = "chars", text = L["Characters"] },
    { value = "settings", text = L["Settings"] },
}

function Window:Build()
    if self.frame then return self.frame end
    local frame = CreateFrame("Frame", "BonusRollLedgerWindow", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:Hide()
    W.Skin(frame, C.bg)
    table.insert(UISpecialFrames, "BonusRollLedgerWindow") -- Escape closes it

    local saved = ns.db.settings.window
    if saved and saved.point then
        frame:SetPoint(saved.point, UIParent, saved.point, saved.x or 0, saved.y or 0)
    else
        frame:SetPoint("CENTER")
    end

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(44)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, _, x, y = frame:GetPoint(1)
        ns.db.settings.window = { point = point, x = x, y = y }
    end)

    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("TOPRIGHT", -1, -1)
    stripe:SetHeight(2)
    W.Paint(stripe, C.accent)

    local icon = bar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 14, -2)
    icon:SetTexture(ns.ICON)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)

    local title = W.Text(bar, 15, C.text)
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(ns.TITLE)

    local version = W.Text(bar, 11, C.faint)
    version:SetPoint("LEFT", title, "RIGHT", 8, -1)
    version:SetText(ns.version)

    local close = W.Button(bar, "X", 26, 24, function() frame:Hide() end)
    close:SetPoint("RIGHT", -10, -2)

    -- Which character the loot tables and the history show.
    local pick = W.Button(bar, "", 120, 24, function(button) self:CharMenu(button) end)
    pick:SetPoint("RIGHT", close, "LEFT", -8, 0)
    pick.label:SetPoint("RIGHT", -20, 0)
    pick.arrow = pick:CreateTexture(nil, "OVERLAY")
    pick.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    pick.arrow:SetSize(10, 10)
    pick.arrow:SetPoint("RIGHT", -7, 0)
    pick.arrow:SetRotation(-math.pi / 2) -- the arrow art points right; turn it down
    pick.tipTitle = L["Character"]
    pick.tipBody = L["Pick the character whose loot tables and history are shown. Characters appear here after they have logged in with the addon."]
    self.charButton = pick
    self:UpdateCharButton()

    self.tabs = W.Segment(frame, TABS, 120, function(value) self:Show(value) end)
    self.tabs:SetPoint("TOPLEFT", 12, -48)

    self.pages = {}
    for _, tab in ipairs(TABS) do
        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", 12, -82)
        page:SetPoint("BOTTOMRIGHT", -12, 12)
        page:Hide()
        self.pages[tab.value] = page
    end
    self:BuildLootPage(self.pages.loot)
    self:BuildHistoryPage(self.pages.history)
    self:BuildCharsPage(self.pages.chars)
    self:BuildSettingsPage(self.pages.settings)

    -- Redraw at most once per frame, and only while the window is open.
    frame:SetScript("OnUpdate", function()
        if self.dirty then self:Refresh() end
    end)
    frame:SetScript("OnShow", function() self.dirty = true end)
    frame:SetScript("OnHide", function() W.CloseMenu() end)

    self.frame = frame
    return frame
end

function Window:Refresh()
    self.dirty = false
    self:UpdateCharButton()
    if self.tab == "settings" then
        for _, control in ipairs(self.pages.settings.controls) do control:Refresh() end
    elseif self.tab == "history" then
        self:RefreshHistory()
    elseif self.tab == "chars" then
        self:RefreshChars()
    elseif self.tab == "loot" then
        self:RefreshLoot()
    end
end

function Window:Show(tab)
    if not ns.char then return end
    self.raidDiff = self.raidDiff or 15
    self.tier = self.tier or "H"
    self.spec = self.spec or ns.LootSpecID()
    local frame = self:Build()
    self.tab = tab or self.tab or "loot"
    W.CloseMenu()
    for name, page in pairs(self.pages) do
        page:SetShown(name == self.tab)
    end
    self.tabs:SetValue(self.tab)
    frame:Show()
    self:Refresh()
end

function Window:Open(tab)
    self:Show(tab)
end

function Window:Toggle()
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
    else
        self:Show()
    end
end

local function MarkDirty()
    Window.dirty = true
end
for _, message in ipairs({ "POOL_CHANGED", "HISTORY_CHANGED", "CHARS_CHANGED", "LIST_READY", "LIST_UPDATED", "GAMECHECK", "SETTINGS" }) do
    ns.Listen(message, MarkDirty)
end

-- The window starts on the loot specialization a roll would use and follows it
-- whenever it really changes in the game, open or closed. A specialization
-- picked in the window stays until then (or until the interface is loaded
-- again). Another character's tables are left alone.
ns.Listen("READY", function() Window.gameSpec = ns.LootSpecID() end)
ns.Listen("SPEC_CHANGED", function()
    local now = ns.LootSpecID()
    local changed = now ~= 0 and now ~= Window.gameSpec
    Window.gameSpec = now
    if changed and (not Window.charKey or Window.charKey == ns.charKey) then
        Window.spec = now
    end
    Window.dirty = true
end)

-- An entry in the game's own Options > AddOns list that opens the window.
ns.Listen("READY", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    canvas.OnCommit, canvas.OnDefault, canvas.OnRefresh = function() end, function() end, function() end
    local text = W.Text(canvas, 12, C.text)
    text:SetPoint("TOPLEFT", 16, -16)
    text:SetText(L["Bonus Roll Ledger has its own window. Type /brl or use the button below."])
    local open = W.Button(canvas, L["Open Bonus Roll Ledger"], 200, 26, function()
        Window:Open("settings")
    end)
    open:SetPoint("TOPLEFT", 16, -44)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, canvas, ns.TITLE)
    if ok and category then pcall(Settings.RegisterAddOnCategory, category) end
end)
