local _, ns = ...

-- A small flat widget kit, drawn with plain textures so the addon needs no
-- libraries and no XML. Everything shares one palette (W.C).

local W = {}
ns.W = W

local C = {
    bg     = { 0.055, 0.055, 0.075, 0.97 },
    panel  = { 0.090, 0.090, 0.120, 1 },
    raised = { 0.130, 0.130, 0.175, 1 },
    hover  = { 1, 1, 1, 0.06 },
    select = { 0.655, 0.545, 0.980, 0.16 },
    border = { 0.200, 0.200, 0.270, 1 },
    accent = { 0.655, 0.545, 0.980, 1 },
    text   = { 0.930, 0.930, 0.960, 1 },
    muted  = { 0.600, 0.610, 0.680, 1 },
    faint  = { 0.420, 0.430, 0.500, 1 },
    good   = { 0.290, 0.870, 0.500, 1 },
    warn   = { 0.980, 0.750, 0.140, 1 },
    bad    = { 0.970, 0.440, 0.440, 1 },
}
W.C = C

-- The client's own font file, so every locale (including CJK) renders.
local FONT = (GameFontNormal and GameFontNormal:GetFont()) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Paint(texture, color)
    texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
end
W.Paint = Paint

function W.Text(parent, size, color, justify)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(FONT, size or 12, "")
    text:SetShadowColor(0, 0, 0, 0.7)
    text:SetShadowOffset(1, -1)
    color = color or C.text
    text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    return text
end

function W.SetTextColor(text, color)
    text:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

-- The width a text needs when nothing cuts it short. Translations differ a lot
-- in length, so buttons and tabs size themselves with this.
function W.TextWidth(text)
    local width = text.GetUnboundedStringWidth and text:GetUnboundedStringWidth()
    return math.ceil(width or text:GetStringWidth() or 0)
end

-- Flat background with a one pixel border.
function W.Skin(frame, background, border)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints()
    Paint(frame.bg, background or C.bg)
    if border == false then return end
    local edges = {}
    for i = 1, 4 do
        edges[i] = frame:CreateTexture(nil, "BORDER")
        Paint(edges[i], border or C.border)
    end
    edges[1]:SetPoint("TOPLEFT")
    edges[1]:SetPoint("TOPRIGHT")
    edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT")
    edges[2]:SetPoint("BOTTOMRIGHT")
    edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT")
    edges[3]:SetPoint("BOTTOMLEFT")
    edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT")
    edges[4]:SetPoint("BOTTOMRIGHT")
    edges[4]:SetWidth(1)
    frame.edges = edges
end

function W.SetBorder(frame, color)
    if not frame.edges then return end
    for i = 1, 4 do Paint(frame.edges[i], color) end
end

function W.Tip(owner, title, body, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    if body then GameTooltip:AddLine(body, C.muted[1], C.muted[2], C.muted[3], true) end
    GameTooltip:Show()
end

local function ClickSound()
    if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
end

-- ── Button ───────────────────────────────────────────────────────────────────

local function ButtonPaint(self)
    local label = self.locked and C.faint or C.text
    if self.active then
        Paint(self.bg, C.select)
        W.SetBorder(self, C.accent)
    elseif self.over and not self.locked then
        Paint(self.bg, C.raised)
        W.SetBorder(self, C.accent)
    else
        Paint(self.bg, C.panel)
        W.SetBorder(self, C.border)
    end
    W.SetTextColor(self.label, label)
end

-- width is the least the button is wide; it grows to fit its text.
function W.Button(parent, text, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button.minWidth = width or 110
    button:SetSize(button.minWidth, height or 24)
    W.Skin(button, C.panel)
    button.label = W.Text(button, 12, C.text, "CENTER")
    button.label:SetPoint("LEFT", 6, 0)
    button.label:SetPoint("RIGHT", -6, 0)

    function button:SetLabel(value)
        self.label:SetText(value or "")
        self:SetWidth(math.max(self.minWidth, W.TextWidth(self.label) + 20))
    end
    button:SetLabel(text)

    function button:SetActive(active)
        self.active = active and true or false
        ButtonPaint(self)
    end
    function button:SetLocked(locked)
        self.locked = locked and true or false
        ButtonPaint(self)
    end

    button:SetScript("OnEnter", function(self)
        self.over = true
        ButtonPaint(self)
        if self.tipTitle then W.Tip(self, self.tipTitle, self.tipBody) end
    end)
    button:SetScript("OnLeave", function(self)
        self.over = false
        ButtonPaint(self)
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if self.locked then return end
        ClickSound()
        if onClick then onClick(self, mouseButton) end
    end)
    return button
end

-- ── Segmented control: one of several options ────────────────────────────────
-- options = { { value = ..., text = ..., tip = ... }, ... }

function W.Segment(parent, options, width, onPick)
    local holder = CreateFrame("Frame", nil, parent)
    holder.buttons = {}
    holder:SetHeight(24)

    function holder:SetOptions(list, each)
        each = each or width or 90
        for i = 1, #list do
            if not self.buttons[i] then
                self.buttons[i] = W.Button(self, "", 20, 24, function(clicked)
                    self:SetValue(clicked.value)
                    if onPick then onPick(clicked.value) end
                end)
            end
            -- every option is as wide as the longest text needs
            self.buttons[i].label:SetText(list[i].text)
            each = math.max(each, W.TextWidth(self.buttons[i].label) + 20)
        end
        for i = 1, math.max(#list, #self.buttons) do
            local button = self.buttons[i]
            local option = list[i]
            if option then
                button:SetWidth(each)
                button:ClearAllPoints()
                button:SetPoint("LEFT", (i - 1) * (each - 1), 0)
                button.label:SetText(option.text)
                button.value = option.value
                button.tipTitle, button.tipBody = option.tip and option.text or nil, option.tip
                button:Show()
            elseif button then
                button:Hide()
            end
        end
        self:SetWidth(math.max(1, #list * (each - 1) + 1))
        self:SetValue(self.value)
    end

    function holder:SetValue(value)
        self.value = value
        for _, button in ipairs(self.buttons) do
            button:SetActive(button:IsShown() and button.value == value)
        end
    end

    holder:SetOptions(options or {})
    return holder
end

-- ── Checkbox ─────────────────────────────────────────────────────────────────

function W.Check(parent, text, tip, getValue, setValue)
    local check = CreateFrame("Button", nil, parent)
    check:SetHeight(20)
    check.box = CreateFrame("Frame", nil, check)
    check.box:SetSize(16, 16)
    check.box:SetPoint("LEFT")
    W.Skin(check.box, C.panel)
    check.mark = check.box:CreateTexture(nil, "ARTWORK")
    check.mark:SetPoint("TOPLEFT", 3, -3)
    check.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    Paint(check.mark, C.accent)
    check.label = W.Text(check, 12, C.text)
    check.label:SetPoint("LEFT", check.box, "RIGHT", 8, 0)
    check.label:SetText(text)
    check:SetWidth(30 + check.label:GetStringWidth())

    function check:Refresh()
        self.mark:SetShown(getValue() and true or false)
    end
    check:SetScript("OnClick", function(self)
        ClickSound()
        setValue(not getValue())
        self:Refresh()
    end)
    check:SetScript("OnEnter", function(self)
        W.SetBorder(self.box, C.accent)
        if tip then W.Tip(self, text, tip) end
    end)
    check:SetScript("OnLeave", function(self)
        W.SetBorder(self.box, C.border)
        GameTooltip:Hide()
    end)
    check:Refresh()
    return check
end

-- ── Row of specialization icons ──────────────────────────────────────────────

function W.SpecRow(parent, size, onClick, tipFor)
    local holder = CreateFrame("Frame", nil, parent)
    holder.buttons = {}
    holder:SetHeight(size)

    -- classID: whose specializations to show (the player's own when left out)
    function holder:Update(activeSpecID, classID)
        local specs = ns.ClassSpecs(classID)
        for i, spec in ipairs(specs) do
            local button = self.buttons[i]
            if not button then
                button = CreateFrame("Button", nil, self)
                button:SetSize(size, size)
                button:SetPoint("LEFT", (i - 1) * (size + 5), 0)
                W.Skin(button, C.panel)
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetPoint("TOPLEFT", 1, -1)
                button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
                button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                button:SetScript("OnClick", function(clicked)
                    ClickSound()
                    if onClick then onClick(clicked.specID) end
                end)
                button:SetScript("OnEnter", function(hovered)
                    local body = tipFor and tipFor(hovered.specID) or nil
                    W.Tip(hovered, hovered.specName or "", body, "ANCHOR_TOP")
                end)
                button:SetScript("OnLeave", function() GameTooltip:Hide() end)
                self.buttons[i] = button
            end
            button.specID, button.specName = spec.id, spec.name
            button.icon:SetTexture(spec.icon or 134400)
            local active = spec.id == activeSpecID
            button.icon:SetDesaturated(not active)
            button.icon:SetAlpha(active and 1 or 0.55)
            W.SetBorder(button, active and C.accent or C.border)
            button:Show()
        end
        for i = #specs + 1, #self.buttons do self.buttons[i]:Hide() end
        self:SetWidth(math.max(1, #specs * (size + 5) - 5))
    end
    return holder
end

-- ── Drop-down menu ───────────────────────────────────────────────────────────
-- One menu at a time. items = { { text, right, checked, header, onClick }, ... }
-- Clicking anywhere else closes it; clicking the owner again closes it too.

local menu
local MENU_ROW = 24

function W.CloseMenu()
    if menu then menu:Hide() end
end

function W.Menu(owner, items, minWidth)
    if menu and menu:IsShown() and menu.owner == owner then
        menu:Hide()
        return nil
    end
    if not menu then
        menu = CreateFrame("Frame", nil, UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        W.Skin(menu, C.bg, C.accent)
        menu.rows = {}
        -- an invisible sheet behind the menu that catches the click "elsewhere"
        menu.catcher = CreateFrame("Button", nil, UIParent)
        menu.catcher:SetAllPoints(UIParent)
        menu.catcher:SetFrameStrata("FULLSCREEN")
        menu.catcher:RegisterForClicks("AnyUp")
        menu.catcher:SetScript("OnClick", function() menu:Hide() end)
        menu.catcher:Hide()
        menu:SetScript("OnHide", function() menu.catcher:Hide() end)
        menu:Hide()
    end

    local width = minWidth or 160
    for i, item in ipairs(items) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(MENU_ROW)
            row:SetPoint("TOPLEFT", 1, -4 - (i - 1) * MENU_ROW)
            row:SetPoint("TOPRIGHT", -1, -4 - (i - 1) * MENU_ROW)
            row.hover = row:CreateTexture(nil, "BACKGROUND")
            row.hover:SetAllPoints()
            Paint(row.hover, C.hover)
            row.hover:Hide()
            row.mark = row:CreateTexture(nil, "ARTWORK")
            row.mark:SetSize(6, 6)
            row.mark:SetPoint("LEFT", 9, 0)
            Paint(row.mark, C.accent)
            row.text = W.Text(row, 12, C.text)
            row.text:SetPoint("LEFT", 24, 0)
            row.right = W.Text(row, 11, C.muted, "RIGHT")
            row.right:SetPoint("RIGHT", -10, 0)
            row:SetScript("OnEnter", function(self) if self.item and self.item.onClick then self.hover:Show() end end)
            row:SetScript("OnLeave", function(self) self.hover:Hide() end)
            row:SetScript("OnClick", function(self)
                local picked = self.item
                if not (picked and picked.onClick) then return end
                ClickSound()
                menu:Hide()
                picked.onClick()
            end)
            menu.rows[i] = row
        end
        row.item = item
        row.text:SetText(item.header and item.text:upper() or item.text)
        row.text:SetFont(FONT, item.header and 10 or 12, "")
        W.SetTextColor(row.text, item.header and C.accent or C.text)
        row.right:SetText(item.right or "")
        row.mark:SetShown(item.checked and true or false)
        row.hover:Hide()
        row:Show()
        width = math.max(width, 24 + W.TextWidth(row.text) + 24 + W.TextWidth(row.right) + 10)
    end
    for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end

    menu.owner = owner
    menu:SetSize(width, #items * MENU_ROW + 8)
    menu:ClearAllPoints()
    menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    menu.catcher:Show()
    menu:Show()
    return menu
end

-- ── Scrolling list ───────────────────────────────────────────────────────────
-- Draws only the rows that fit. newRow(list) builds a row frame, drawRow(row,
-- entry, index) fills it. The mouse wheel scrolls three rows at a time.

function W.List(parent, rowHeight, newRow, drawRow)
    local list = CreateFrame("Frame", nil, parent)
    list.rows, list.data, list.offset, list.rowHeight = {}, {}, 0, rowHeight

    list.thumb = list:CreateTexture(nil, "OVERLAY")
    list.thumb:SetWidth(3)
    Paint(list.thumb, C.border)
    list.thumb:Hide()

    function list:VisibleRows()
        return math.max(0, math.floor((self:GetHeight() + 0.5) / self.rowHeight))
    end

    function list:Refresh()
        local visible = self:VisibleRows()
        local total = #self.data
        local maxOffset = math.max(0, total - visible)
        if self.offset > maxOffset then self.offset = maxOffset end
        if self.offset < 0 then self.offset = 0 end

        for i = 1, visible do
            local row = self.rows[i]
            if not row then
                row = newRow(self)
                row:SetHeight(self.rowHeight)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowHeight)
                row:SetPoint("TOPRIGHT", -6, -(i - 1) * self.rowHeight)
                self.rows[i] = row
            end
            local entry = self.data[self.offset + i]
            if entry then
                drawRow(row, entry, self.offset + i)
                row:Show()
            else
                row:Hide()
            end
        end
        for i = visible + 1, #self.rows do self.rows[i]:Hide() end

        if total > visible and visible > 0 then
            local height = self:GetHeight()
            local size = math.max(16, height * visible / total)
            local travel = height - size
            self.thumb:SetHeight(size)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", -1, -(maxOffset > 0 and travel * self.offset / maxOffset or 0))
            self.thumb:Show()
        else
            self.thumb:Hide()
        end
    end

    function list:SetData(data)
        self.data = data or {}
        self:Refresh()
    end

    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta * 3
        self:Refresh()
    end)
    list:SetScript("OnSizeChanged", function(self) self:Refresh() end)
    return list
end

-- ── Item rows (shared by the roll panel and the loot browser) ─────────────────

local READY_CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"

function W.NewItemRow(parent, onClick, describe)
    local row = CreateFrame("Button", nil, parent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints()
    Paint(row.hover, C.hover)
    row.hover:Hide()

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 6, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(14, 14)
    row.check:SetPoint("RIGHT", -6, 0)
    row.check:SetTexture(READY_CHECK)

    row.status = W.Text(row, 11, C.muted, "RIGHT")
    row.status:SetPoint("RIGHT", -26, 0)

    row.name = W.Text(row, 12, C.text)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.status, "LEFT", -8, 0)

    row:SetScript("OnEnter", function(self)
        self.hover:Show()
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local rewardLink, reward = ns.Reward:Tooltip(self.state and self.state.src, self.item)
        if not (rewardLink and pcall(GameTooltip.SetHyperlink, GameTooltip, rewardLink)) then
            if self.link then
                GameTooltip:SetHyperlink(self.link)
            else
                GameTooltip:SetItemByID(self.itemID)
            end
        end
        if reward then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(ns.L["Bonus roll reward: %s"]:format(ns.Reward:Text(reward)), C.accent[1], C.accent[2], C.accent[3])
        end
        if describe then describe(self, GameTooltip) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self, mouseButton)
        if self.link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick
            and HandleModifiedItemClick(self.link) then
            return
        end
        if onClick then onClick(self, mouseButton) end
    end)
    return row
end

-- state = { rolled = bool, excluded = bool, diff = "available" | "gone" | nil, src = source }
function W.DrawItemRow(row, item, state)
    local L = ns.L
    local id = item.id
    row.itemID, row.link, row.item, row.state = id, item.link, item, state

    local _, _, _, equipLoc, icon = C_Item.GetItemInfoInstant(id)
    row.icon:SetTexture(icon or item.icon or 134400)

    local name = C_Item.GetItemNameByID(id) or item.name
    if not name then
        name = "..."
        -- Ask once per row for the item to load, then draw again.
        if row.loading ~= id and Item and Item.CreateFromItemID then
            row.loading = id
            local object = Item:CreateFromItemID(id)
            if not object:IsItemEmpty() then
                object:ContinueOnItemLoad(function()
                    if row.itemID == id and row:IsShown() then W.DrawItemRow(row, row.item, row.state) end
                end)
            end
        end
    end
    row.name:SetText(name)

    local quality = C_Item.GetItemQualityByID(id) or 4
    local r, g, b = 0.64, 0.21, 0.93
    if C_Item.GetItemQualityColor then
        r, g, b = C_Item.GetItemQualityColor(quality)
    end

    local slot = (equipLoc and equipLoc ~= "" and _G[equipLoc]) or item.slot or ""
    local dim = state.rolled or state.excluded
    row.name:SetTextColor(r, g, b, dim and 0.45 or 1)
    row.icon:SetDesaturated(dim and true or false)
    row.icon:SetAlpha(dim and 0.5 or 1)
    row.check:SetShown(state.rolled and not state.excluded)

    if state.excluded then
        row.status:SetText(L["Not in pool"])
        W.SetTextColor(row.status, C.faint)
    elseif state.diff == "available" then
        row.status:SetText(L["Game: still available"])
        W.SetTextColor(row.status, C.warn)
    elseif state.diff == "gone" then
        row.status:SetText(L["Game: not available"])
        W.SetTextColor(row.status, C.warn)
    elseif state.rolled then
        row.status:SetText(L["Rolled"])
        W.SetTextColor(row.status, C.good)
    else
        row.status:SetText(slot)
        W.SetTextColor(row.status, C.muted)
    end
end

-- Orders a pool for display: items still left first, in slot order.
function W.SortPool(entries)
    table.sort(entries, function(a, b)
        local ra = (a.state.excluded and 2) or (a.state.rolled and 1) or 0
        local rb = (b.state.excluded and 2) or (b.state.rolled and 1) or 0
        if ra ~= rb then return ra < rb end
        local oa, ob = a.item.order or 99, b.item.order or 99
        if oa ~= ob then return oa < ob end
        return a.item.id < b.item.id
    end)
    return entries
end
