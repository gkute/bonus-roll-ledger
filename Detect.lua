local _, ns = ...

-- Watches the bonus roll window. Nothing here touches Blizzard's frame: the
-- prompt is read through a secure post-hook and events, so the Roll and Pass
-- buttons keep working untainted.
--
--   BonusRollFrame_StartBonusRoll -> which boss/dungeon, difficulty, key level
--   BONUS_ROLL_STARTED            -> the loot specialization when Roll was pressed
--   BONUS_ROLL_RESULT             -> the item

local Detect = {}
ns.Detect = Detect

local L = ns.L
local IsSecret = ns.IsSecret

local lastKill      -- last boss defeated: { id = dungeonEncounterID, t = GetTime() }
local lastKeyLevel  -- level of the keystone run in progress or just finished

local function Plain(value)
    if IsSecret(value) then return nil end
    return value
end

-- The journal encounter for the boss that was just killed, when the prompt
-- itself does not name one.
local function LastKillJournalID(inst)
    if not lastKill or GetTime() - lastKill.t > 600 or not inst or inst == 0 then return nil end
    return ns.Journal:EncounterFor(inst, lastKill.id)
end

function Detect:BuildSource(spellID, difficultyID, displayItemID, itemContext, keyLevel)
    local inst, enc
    if spellID and GetJournalInfoForSpellConfirmation then
        local ok, a, b = pcall(GetJournalInfoForSpellConfirmation, spellID)
        if ok then inst, enc = Plain(a), Plain(b) end
    end
    inst, enc = tonumber(inst) or 0, tonumber(enc) or 0

    local instanceName, _, instanceDifficulty, _, _, _, _, instanceMapID = GetInstanceInfo()
    local diff = tonumber(Plain(difficultyID)) or 0
    if diff == 0 then diff = tonumber(Plain(instanceDifficulty)) or 0 end

    if inst == 0 and instanceMapID and C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap then
        inst = tonumber(C_EncounterJournal.GetInstanceForGameMap(instanceMapID)) or 0
    end

    local src = {
        inst = inst,
        enc = enc,
        diff = diff,
        display = tonumber(Plain(displayItemID)) or 0,
        ctx = tonumber(Plain(itemContext)),
        name = Plain(instanceName),
    }

    if diff == ns.MYTHIC_KEYSTONE and inst ~= 0 then
        src.kind = "mplus"
        src.enc = 0
        local level = tonumber(Plain(keyLevel)) or 0
        if level == 0 then level = lastKeyLevel or 0 end
        src.level = level
    elseif ns.RAID_DIFFICULTIES[diff] and inst ~= 0 then
        if src.enc == 0 then src.enc = LastKillJournalID(inst) or 0 end
        src.kind = src.enc ~= 0 and "raid" or "other"
    else
        src.kind = "other"
    end
    return ns.MakeSource(src)
end

local function NewPrompt(spellID, currencyID, cost, difficultyID, displayItemID, itemContext, keyLevel)
    local src = Detect:BuildSource(spellID, difficultyID, displayItemID, itemContext, keyLevel)
    local prompt = {
        spellID = Plain(spellID),
        currency = (tonumber(Plain(currencyID)) or 0) ~= 0 and currencyID or ns.CURRENCY_FALLBACK,
        cost = tonumber(Plain(cost)),
        src = src,
    }
    if ns.db and prompt.cost and prompt.cost > 0 and tonumber(Plain(currencyID)) == ns.CURRENCY_FALLBACK then
        ns.db.rollCost = prompt.cost
    end
    -- Remember how to ask the game about this list later (loot browser).
    if ns.db and src.kind ~= "other" and src.display ~= 0 then
        ns.db.sources[src.key] = { display = src.display, ctx = src.ctx, level = src.level }
    end
    return prompt
end

-- The prompt on screen, rebuilt from Blizzard's frame when we did not see it
-- open (after a /reload, for example). Returns nil when there is none.
function Detect:ActivePrompt()
    local frame = BonusRollFrame
    local spellID = frame and Plain(frame.spellID)
    if self.prompt and (not spellID or self.prompt.spellID == spellID) then
        return self.prompt
    end
    if not frame or not spellID or not frame.state then return nil end
    local button = frame.PromptFrame and frame.PromptFrame.EncounterJournalLinkButton
    local counter = frame.CurrentCountFrame
    self.prompt = NewPrompt(spellID, counter and counter.currencyID, nil, frame.difficultyID,
        button and button.displayItemID, button and button.itemContext, button and button.treasureContextLevel)
    return self.prompt
end

-- Called a few times per second: remembers which prompt is on screen, so a
-- repeated announcement of it can be told from a new one.
function Detect:Track()
    local frame = BonusRollFrame
    self.onScreen = frame and frame:IsShown() and Plain(frame.spellID) or nil
end

-- Reads the loot lists of every specialization of the class now, so the panel
-- has them at once when the loot specialization is changed.
local function Prefetch(src)
    if src.kind == "other" then return end
    local classID = ns.PlayerClass()
    for _, spec in ipairs(ns.ClassSpecs(classID)) do
        ns.Journal:GetList(src, classID, spec.id)
    end
end

local function OnStartBonusRoll(spellID, _, _, currencyID, currencyCost, difficultyID, displayItemID,
        itemContext, treasureContextLevel)
    if not ns.db then return end
    -- The game can announce the prompt that is already on screen again (the
    -- bonus roll window ignores that too). What is known about it is kept: the
    -- boss it was read for, and the loot specialization Roll was pressed with.
    local old, shown = Detect.prompt, Plain(spellID)
    if old and shown ~= nil and old.spellID == shown and Detect.onScreen == shown then
        local cost = tonumber(Plain(currencyCost))
        if cost and cost > 0 then old.cost = cost end
        return
    end
    Detect.prompt = NewPrompt(spellID, currencyID, currencyCost, difficultyID, displayItemID,
        itemContext, treasureContextLevel)
    Detect.onScreen = shown
    pcall(Prefetch, Detect.prompt.src)
    ns.Fire("PROMPT")
end

local hooked = false
local function Hook()
    if hooked or type(BonusRollFrame_StartBonusRoll) ~= "function" then return end
    hooked = true
    hooksecurefunc("BonusRollFrame_StartBonusRoll", function(...)
        local ok, err = pcall(OnStartBonusRoll, ...)
        if not ok then ns.Print(L["Could not read the bonus roll prompt: %s"]:format(tostring(err))) end
    end)
end
Hook()
ns.Listen("READY", Hook)

ns.On("BONUS_ROLL_STARTED", function()
    local prompt = Detect:ActivePrompt()
    if prompt then prompt.pressSpec = ns.LootSpecID() end
end)

-- A roll that did not go through was not made with any loot specialization.
ns.On("BONUS_ROLL_FAILED", function()
    if Detect.prompt then Detect.prompt.pressSpec = nil end
end)

ns.On("BONUS_ROLL_RESULT", function(rewardType, link, _, specID, _, _, _, isSecondaryResult)
    if not ns.char then return end
    if IsSecret(rewardType) or IsSecret(link) then
        ns.Print(L["The game hid the result of this bonus roll from addons. Add it by hand in /brl."])
        return
    end
    if rewardType ~= "item" or type(link) ~= "string" or Plain(isSecondaryResult) == true then return end
    local itemID = tonumber(link:match("|Hitem:(%d+)"))
    if not itemID then return end

    local prompt = Detect:ActivePrompt()
    local src = prompt and prompt.src or Detect:BuildSource(nil, nil, nil, nil, nil)

    -- The event names the loot specialization the reward was made for. Fall
    -- back to the one that was active when Roll was pressed.
    local spec = tonumber(Plain(specID)) or 0
    if spec == 0 then spec = (prompt and prompt.pressSpec) or ns.LootSpecID() end

    local ok, err = pcall(ns.Data.RecordRoll, ns.Data, src, itemID, link, spec, prompt)
    if not ok then ns.Print(L["Could not record the bonus roll: %s"]:format(tostring(err))) end
    Detect.prompt = nil
end)

ns.On("ENCOUNTER_END", function(encounterID, _, _, _, success)
    if Plain(success) == 1 and Plain(encounterID) then
        lastKill = { id = encounterID, t = GetTime() }
    end
end)

local function ReadKeyLevel()
    local level
    if C_ChallengeMode then
        if C_ChallengeMode.GetChallengeCompletionInfo then
            local ok, info = pcall(C_ChallengeMode.GetChallengeCompletionInfo)
            if ok and type(info) == "table" then level = tonumber(Plain(info.level)) end
        end
        if (not level or level == 0) and C_ChallengeMode.GetActiveKeystoneInfo then
            local ok, active = pcall(C_ChallengeMode.GetActiveKeystoneInfo)
            if ok then level = tonumber(Plain(active)) end
        end
    end
    if level and level > 0 then lastKeyLevel = level end
end
ns.On("CHALLENGE_MODE_START", ReadKeyLevel)
ns.On("CHALLENGE_MODE_COMPLETED", ReadKeyLevel)

function Detect:PrintDebug()
    local frame = BonusRollFrame
    ns.Print("version", ns.version, "| loot spec", ns.LootSpecID(), "| hooked", tostring(hooked))
    ns.Print("frame", frame and (frame:IsShown() and "shown" or "hidden") or "missing",
        "| state", tostring(frame and frame.state), "| key level", tostring(lastKeyLevel))
    local prompt = self:ActivePrompt()
    if not prompt then
        ns.Print("no bonus roll prompt")
        return
    end
    local src = prompt.src
    local title, sub = ns.DescribeSource(src)
    ns.Print("source", title, "/", sub, "| pool", src.key)
    ns.Print("instance", src.inst, "| encounter", src.enc, "| difficulty", src.diff,
        "| voidcache item", tostring(src.display), "| context", tostring(src.ctx), "| level", tostring(src.level))
end
