local _, ns = ...

-- A button on the edge of the minimap: left-click opens the window, right-click
-- the settings, dragging moves it around the map. Built without libraries; it
-- is an ordinary child of the Minimap with the usual round look, so addons that
-- collect or restyle minimap buttons pick it up like any other.

local Button = {}
ns.MinimapButton = Button

local L = ns.L

local function Settings()
    return ns.db.settings.minimap
end

-- Puts the button on the rim of the map at an angle (degrees, 0 = east,
-- counter-clockwise). Square minimaps get the button on their outline instead.
function Button:Place()
    local frame = self.frame
    if not frame then return end
    local angle = math.rad(Settings().angle or 215)
    local x, y = math.cos(angle), math.sin(angle)
    local w = ((Minimap:GetWidth() or 140) / 2) + 5
    local h = ((Minimap:GetHeight() or 140) / 2) + 5
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "ROUND" then
        x, y = x * w, y * h
    else
        local reach = math.sqrt(2)
        x = math.max(-w, math.min(x * w * reach, w))
        y = math.max(-h, math.min(y * h * reach, h))
    end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function FollowCursor()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    if not (mx and my and px and py) then return end
    local angle = math.deg((math.atan2 or math.atan)(py / scale - my, px / scale - mx)) % 360
    Settings().angle = angle
    Button:Place()
end

function Button:Build()
    if self.frame then return self.frame end
    if not Minimap then return nil end
    local frame = CreateFrame("Button", "BonusRollLedgerMinimapButton", Minimap)
    frame:SetSize(31, 31)
    frame:SetFrameStrata("MEDIUM")
    frame:SetFrameLevel(8)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:RegisterForDrag("LeftButton")
    frame:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(ns.ICON)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    -- Round the square icon off so it sits inside the ring.
    if icon.SetMask then pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    frame.icon = icon

    local ring = frame:CreateTexture(nil, "OVERLAY")
    ring:SetSize(50, 50)
    ring:SetPoint("TOPLEFT")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    frame:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ns.Window:Open("settings")
        else
            ns.Window:Toggle()
        end
    end)
    frame:SetScript("OnDragStart", function(self)
        GameTooltip:Hide()
        self.dragging = true
        self:SetScript("OnUpdate", FollowCursor)
    end)
    frame:SetScript("OnDragStop", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)
    frame:SetScript("OnEnter", function(self)
        if self.dragging then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        Button.Tooltip(GameTooltip)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.frame = frame
    return frame
end

function Button.Tooltip(tooltip)
    tooltip:SetText(ns.TITLE)
    local count = ns.char and #ns.char.history or 0
    tooltip:AddLine(L["Bonus rolls recorded on this character: %d"]:format(count), 1, 1, 1)
    tooltip:AddLine(L["Left-click: open the window"], 0.6, 0.6, 0.68)
    tooltip:AddLine(L["Right-click: open the settings"], 0.6, 0.6, 0.68)
    tooltip:AddLine(L["Drag: move this button"], 0.6, 0.6, 0.68)
end

-- Shows or hides the button to match the setting.
function Button:Update()
    if not ns.db then return end
    if not Settings().show then
        if self.frame then self.frame:Hide() end
        return
    end
    local frame = self:Build()
    if not frame then return end
    self:Place()
    frame:Show()
end

function Button:Toggle()
    Settings().show = not Settings().show
    self:Update()
    ns.Fire("SETTINGS")
end

ns.Listen("READY", function()
    local ok = pcall(Button.Update, Button)
    if not ok and Button.frame then Button.frame:Hide() end

    -- Also offered to "data broker" bars (Titan Panel, ElvUI and the like)
    -- when one of them has brought the library along.
    local broker = LibStub and LibStub("LibDataBroker-1.1", true)
    if broker then
        pcall(broker.NewDataObject, broker, "BonusRollLedger", {
            type = "launcher",
            text = ns.TITLE,
            icon = ns.ICON,
            OnClick = function(_, mouseButton)
                if mouseButton == "RightButton" then ns.Window:Open("settings") else ns.Window:Toggle() end
            end,
            OnTooltipShow = function(tooltip) Button.Tooltip(tooltip) end,
        })
    end
end)
ns.Listen("SETTINGS", function() pcall(Button.Update, Button) end)
