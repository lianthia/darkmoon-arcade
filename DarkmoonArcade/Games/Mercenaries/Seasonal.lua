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
