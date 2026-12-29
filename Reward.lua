local _, ns = ...

-- What a bonus roll actually gives. A bonus roll does not drop the item at the
-- boss's own level: a Mythic boss gives a fully upgraded Myth item (6/6), and
-- the last bosses give it above the cap ("9/6", item level 344). The Adventure
-- Guide link shows the normal drop, so for tooltips an item link is built the
-- way the game writes a real bonus roll reward:
--
--   item : id :::::::: level ::: context : n : [item's own] : tag : rank : [item's own]
--
-- (raid rewards have a difficulty tag, Mythic+ rewards have none)
--
-- SEASON DATA: everything below is for Midnight Season 2 (patch 12.1.x) and
-- changes every season. The values were taken from links of real bonus roll
-- rewards and from the game's item data. This is the one place to update.

local Reward = {}
ns.Reward = Reward

-- Per raid difficulty: the link context of a bonus roll reward, the difficulty
-- tag and the upgrade rank. A reward keeps the tag of the difficulty it came
-- from (a Heroic bonus roll is a "Heroic" item on the Myth track).
local RAID = {
    [14] = { label = "Hero 1/6", ilvl = 305, ctx = "93", tag = "13333", rank = "12841" }, -- Normal
    [15] = { label = "Myth 1/6", ilvl = 318, ctx = "95", tag = "13334", rank = "12849" }, -- Heroic
    [16] = { label = "Myth 6/6", ilvl = 334, ctx = "96", tag = "13335", rank = "12854" }, -- Mythic
}

-- Bosses whose reward differs from the rest of their difficulty, by journal
-- encounter ID. The game shows no upgrade track on a 9/6 item, only its level.
local MYTH_9 = { label = "Myth 9/6", ilvl = 344, ctx = "96", tag = "13335", rank = "13848" }
local RAID_BOSS = {
    [16] = {
        [2883] = MYTH_9, -- The Coiled Altar
        [2895] = MYTH_9, -- Ula'tek
    },
}

-- Bonus IDs that belong to the item itself and are on every drop of it:
-- pre = written before the tag (sockets), post = after the rank (effects).
local SOCKET = { "13668" }
local ITEM = {
    -- Ula'tek: every "Venomcursed" item has its own effect
    [268202] = { post = { "13847" } },                 -- Jaw of the Shackled Goddess
    [268207] = { post = { "13708" } },                 -- Caustic Repose Greatbow
    [268215] = { post = { "13846" } },                 -- Abyssal Broodfiend's Bardiche
    [268265] = { pre = SOCKET, post = { "13987" } },   -- Aqirbane Reliquary
    [271874] = { post = { "13846" } },                 -- Venomkeeper's Horrific Cowl
    [271875] = { post = { "13847" } },                 -- Gaze of the Coiled Watcher
    [271876] = { post = { "13846" } },                 -- Awoken Dreadfang Cuirass
    [271878] = { post = { "13708" } },                 -- Chausses of Unbound Rancor
    -- Kith'ix: Void Eruption
    [281235] = { post = { "14049" } },
    [281236] = { post = { "14049" } },
    [281238] = { post = { "14049" } },
    [281239] = { post = { "14049" } },
}
-- Tier tokens carry a marker for their slot.
for first, bonus in pairs({ [270910] = "13691", [270914] = "13692", [270918] = "13693", [270922] = "13694" }) do
    for id = first, first + 3 do ITEM[id] = { post = { bonus } } end
end
-- Necks and rings drop with an extra socket.
local SOCKET_SLOTS = { INVTYPE_NECK = true, INVTYPE_FINGER = true }

-- Mythic+: a bonus roll on a key of level 10 or higher gives the item at
-- Myth 1/6, without the "Mythic+" tag that end-of-run loot and Great Vault
-- items carry. Every real reward seen was this one. Nothing is known about
-- lower keys (it is not even certain the game offers a roll there), so they
-- get no reward level instead of a guessed one.
local KEY_HIGH = { label = "Myth 1/6", ilvl = 318, ctx = "190", rank = "12849" }

-- Returns the reward of a source: { label = "Myth 6/6", ilvl = 334, ... } or
-- nil when it is not known (Raid Finder, Mythic+ keys below 10).
function Reward:For(src)
    if not src then return nil end
    if src.kind == "raid" then
        local boss = RAID_BOSS[src.diff] and RAID_BOSS[src.diff][src.enc]
        return boss or RAID[src.diff]
    elseif src.kind == "mplus" then
        local level = src.level or 0
        if level >= 10 or (level == 0 and src.tier == "H") then return KEY_HIGH end
    end
    return nil
end

-- The upgrade tracks, as the game names them in each language.
local TRACK = { Hero = ns.L["Hero"], Myth = ns.L["Myth"] }

-- "Myth 9/6 (item level 344)", in the player's language. info.label itself
-- stays English: it is an identifier.
function Reward:Text(info)
    local track, rank = info.label:match("^(%a+) (.+)$")
    local label = track and TRACK[track] and (TRACK[track] .. " " .. rank) or info.label
    if info.ilvl then
        return ns.L["%s (item level %d)"]:format(label, info.ilvl)
    end
    return label
end

local function ItemBonuses(itemID)
    local own = ITEM[itemID]
    if own then return own end
    local equipLoc
    if C_Item and C_Item.GetItemInfoInstant then
        equipLoc = select(4, C_Item.GetItemInfoInstant(itemID))
    end
    if equipLoc and SOCKET_SLOTS[equipLoc] then return { pre = SOCKET } end
    return nil
end

-- The item string of a bonus roll reward. It needs only the item ID, so it
-- also works before the Adventure Guide has delivered its own link.
function Reward:Link(info, itemID)
    if not (info and info.rank and itemID) then return nil end
    local own = ItemBonuses(itemID)
    local bonuses = {}
    if own and own.pre then
        for _, id in ipairs(own.pre) do bonuses[#bonuses + 1] = id end
    end
    if info.tag then bonuses[#bonuses + 1] = info.tag end
    bonuses[#bonuses + 1] = info.rank
    if own and own.post then
        for _, id in ipairs(own.post) do bonuses[#bonuses + 1] = id end
    end
    local level = UnitLevel and UnitLevel("player") or ""
    -- Fields: item, id, enchant, 4 gems, suffix, unique, level, loot spec,
    -- modifier mask, context, number of bonus IDs, the bonus IDs.
    return ("item:%d::::::::%s:::%s:%d:%s"):format(itemID, tostring(level), info.ctx, #bonuses,
        table.concat(bonuses, ":"))
end

-- For a tooltip: the link to show for this item when it comes from a bonus
-- roll on this source, and the reward. The link is nil when the item should be
-- shown as the Adventure Guide has it (unknown reward, or the setting is off).
function Reward:Tooltip(src, item)
    local info = self:For(src)
    if not info or not item or not item.id then return nil, info end
    if ns.db and ns.db.settings.rewardTooltips == false then return nil, info end
    return self:Link(info, item.id), info
end
