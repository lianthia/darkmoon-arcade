-- Seasonal bounties: open only in their season, for every level. The Winter Veil bounty (December 1
-- to January 6) leads through the snowy Alterac Mountains to the Abominable Greench. Its foes are
-- levelled to the party when the bounty starts; there is no heroic mode, no gear unlock, and it is
-- not in MC.ZONE_ORDER, so zone counts and their achievements leave it out.

local _, ns = ...
ns.Mercenaries = ns.Mercenaries or {}
local MC = ns.Mercenaries
local Bounty = MC.Bounty

local Seasonal = {}
MC.Seasonal = Seasonal

MC.Zones.winterveil = {
    id = "winterveil", continent = "ek", min = 1, max = 10, boss = "greench",
    pool = { "alterac_yeti", "cave_yeti", "wendigo", "winter_wolf", "ice_claw_bear", "frostmane_seer" },
    adds = { "cave_yeti", "alterac_yeti", "winter_wolf" },
    loot = { "magni", "jaina", "thrall" }, gear = {},
    seasonal = "winterveil", power = 0.45, heroicPower = 0,
}
Seasonal.ORDER = { "winterveil" }

-- Below and above the party's level: the first foes a little lower, the boss a little higher.
Seasonal.BELOW, Seasonal.ABOVE = 2, 4

function Seasonal.IsOpen(zoneId, t)
    local zone = MC.Zones[zoneId]
    if not (zone and zone.seasonal) then return false end
    if zone.seasonal == "winterveil" then return ns.IsWinterVeil ~= nil and ns.IsWinterVeil(t) end
    return false
end

-- The open seasonal bounty, if any.
function Seasonal.Current(t)
    for _, id in ipairs(Seasonal.ORDER) do
        if Seasonal.IsOpen(id, t) then return id end
    end
end

-- Sets the zone's level range from the party (or from a saved run, so a run keeps its levels).
function Seasonal.Scale(store, zone, run)
    if run and run.scale then
        zone.min, zone.max = run.scale[1], run.scale[2]
        return
    end
    local level = math.floor(Bounty.PartyLevel(store) + 0.5)
    zone.min = math.max(1, level - Seasonal.BELOW)
    zone.max = math.min(MC.MAX_LEVEL, math.max(zone.min + Seasonal.ABOVE, level + Seasonal.ABOVE))
end

-- A saved run in a seasonal zone gets its levels back (after a /reload, the zone's table is new).
function Seasonal.Restore(store)
    local run = store.run
    local zone = run and MC.Zones[run.zone]
    if zone and zone.seasonal and run.scale then Seasonal.Scale(store, zone, run) end
end

-- Bounty.NewRun with the seasonal rules: only in season, never heroic, levelled to the party.
local NewRun = Bounty.NewRun
function Bounty.NewRun(store, zoneId, heroic, seed)
    local zone = MC.Zones[zoneId]
    if zone and zone.seasonal then
        if heroic or not Seasonal.IsOpen(zoneId) then return nil end
        Seasonal.Scale(store, zone)
        local run = NewRun(store, zoneId, false, seed)
        if run then run.scale = { zone.min, zone.max } end
        return run
    end
    return NewRun(store, zoneId, heroic, seed)
end

-- Winter Veil loot ----------------------------------------------------------------------------------

local Random = MC.Combat.Random

-- Real Winter Veil items of Classic, dropped by the Greench: the first win of every season always
-- brings one, every later win sometimes. Their bonuses are festive: experience, coins.
MC.Items[21524] = { rarity = "rare", kind = "armor", slot = "head", level = 1, icon = "Interface\\Icons\\inv_helmet_67",
    points = { xpPct = 3, hpPct = 3 }, seasonal = "winterveil" }  -- Red Winter Hat
MC.Items[21525] = { rarity = "rare", kind = "armor", slot = "head", level = 1, icon = "Interface\\Icons\\inv_helmet_68",
    points = { coinPct = 3, hpPct = 3 }, seasonal = "winterveil" }  -- Green Winter Hat
MC.Items[21328] = { rarity = "rare", kind = "weapon", slot = "ranged", level = 1, icon = "Interface\\Icons\\inv_wand_02",
    points = { spellPct = 3, coinPct = 3 }, seasonal = "winterveil" }  -- Wand of Holiday Cheer
Seasonal.LOOT = { 21524, 21525, 21328 }
Seasonal.LOOT_CHANCE = 0.35

-- The season a date belongs to: its December's year (January counts to the December before).
function Seasonal.SeasonKey(t)
    t = t or (date or os.date)("*t")
    return t.month == 1 and t.year - 1 or t.year
end

-- The Greench fell: maybe one of the festive items (queued like dungeon loot, shown on the result).
function Seasonal.Loot(store, run)
    store.seasonLoot = store.seasonLoot or {}
    local key = Seasonal.SeasonKey()
    if not store.seasonLoot[key] or Random(run) < Seasonal.LOOT_CHANCE then
        store.seasonLoot[key] = true
        local id = Seasonal.LOOT[Random(run, #Seasonal.LOOT)]
        Bounty.QueueItem(store, id)
        run.itemsFound = run.itemsFound or {}
        run.itemsFound[#run.itemsFound + 1] = id
    end
end

-- The Winter Veil gift: a treasure offered only in the Winter Veil bounty. What is inside shows when it
-- is chosen: one of four festive treats.
local function T(id, icon, mods, extra)
    local t = { id = id, rarity = "rare", icon = "Interface\\Icons\\" .. icon, mods = mods, zone = "winterveil" }
    for k, v in pairs(extra or {}) do t[k] = v end
    MC.Treasures[id] = t
end
T("wv_gift", "INV_Holiday_Christmas_Present_03", {}, { surprise = true })
T("wv_cookie", "INV_Misc_Food_62", { hpPct = 0.25, regenPct = 0.04 })
T("wv_cider", "INV_Drink_04", { speed = -1, dmgPct = 0.1 })
T("wv_ale", "INV_Drink_08", { atkPct = 0.25, critChance = 0.1 })
T("wv_mistletoe", "INV_Misc_Herb_09", { healPct = 0.3, takenPct = -0.1 })
Seasonal.GIFTS = { "wv_cookie", "wv_cider", "wv_ale", "wv_mistletoe" }
Seasonal.GIFT_CHANCE = 0.5

-- In the Winter Veil bounty, half of the treasure offers hold a gift in their last place.
local RollTreasures = Bounty.RollTreasures
function Bounty.RollTreasures(store, run, memberIdx, elite, count)
    local out = RollTreasures(store, run, memberIdx, elite, count)
    if run.zone == "winterveil" and #out > 0 and Random(run) < Seasonal.GIFT_CHANCE then out[#out] = "wv_gift" end
    return out
end

-- Choosing the gift unwraps it: the mercenary gets one of the treats (run.giftOpened names it).
local ChooseTreasure = Bounty.ChooseTreasure
function Bounty.ChooseTreasure(store, run, choice)
    local offer = run.offer
    run.giftOpened = nil
    if choice and offer and offer.options and offer.options[choice] == "wv_gift" and run.phase == "treasure" then
        local treat = Seasonal.GIFTS[Random(run, #Seasonal.GIFTS)]
        offer.options[choice] = treat
        run.giftOpened = treat
    end
    return ChooseTreasure(store, run, choice)
end
