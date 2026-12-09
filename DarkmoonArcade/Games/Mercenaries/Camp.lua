-- Between bounties: the village (party and the buildings to go to), the travel point (a map of
-- Azeroth that zooms into its regions, with the chosen zone's boss on the right), the collection
-- book and a mercenary's own page.

local _, ns = ...
local MC = ns.Mercenaries
local Combat, Bounty, Describe, Kit = MC.Combat, MC.Bounty, MC.Describe, MC.Kit
local Widgets, L = ns.Widgets, ns.L
local Module = MC.Module
local W, H = MC.W, MC.H

local INK = { 0.24, 0.14, 0.06 }
local ROLES = { "protector", "fighter", "caster" }
local ROMAN = { "I", "II", "III", "IV", "V" }

-- What the travel point shows of each zone: a starting-zone picture, a dungeon loading screen
-- (cropped to its painting) or, failing both, the zone's own map.
local ZONE_ART = {
    elwynn = { atlas = "charactercreate-startingzone-human" },
    dunmorogh = { atlas = "charactercreate-startingzone-dwarf" },
    tirisfal = { atlas = "charactercreate-startingzone-undead" },
    teldrassil = { atlas = "charactercreate-startingzone-nightelf" },
    durotar = { atlas = "charactercreate-startingzone-orc" },
    mulgore = { atlas = "charactercreate-startingzone-tauren" },
    westfall = { file = 131833 },
    silverpine = { file = 131869 },
    barrens = { file = 131882 },
    ashenvale = { file = 131823 },
}

-- Boss portraits from the client's dungeon journal; other zones get a fitting icon.
local BOSS_ART = {
    hogger = 607646, vancleef = 5875507, thermaplugg = 607714, whitemane = 607643, akumai = 607532,
}
-- "Level 55-60", or "Level 60" for a zone of one level (the raid).
local function LevelRange(zone)
    return zone.min == zone.max and L.MC_LEVEL_ONE:format(zone.min) or L.MC_LEVEL_RANGE:format(zone.min, zone.max)
end

local BOSS_ICON = {
    melenas = "Spell_Shadow_Metamorphosis", zalazane = "INV_Misc_Head_Troll_01", arrachea = "Ability_Mount_Kodo_01",
    lorthuna = "Spell_Nature_CallStorm", galgosh = "Ability_Warrior_PunishingBlow", arugal = "Spell_Shadow_ShadowWordDominate",
    murkdeep = "INV_Misc_Head_Murloc_01", kodobane = "INV_Spear_02", gathilzogg = "INV_Misc_Head_Orc_01",
    gerenzo = "INV_Misc_Bomb_08", stitches = "Spell_Shadow_RaiseDead", nekrosh = "INV_Misc_Head_Dragon_Black",
    burnside = "Spell_Holy_SealOfWisdom",
    arnak = "INV_Misc_Head_Tauren_01", perenolde = "INV_Misc_Bag_11", myzrael = "Spell_Nature_Earthquake",
    theradras = "INV_Misc_Root_01", necrokhan = "Spell_Shadow_RaiseDead", clugfist = "INV_Mace_01",
    bangalash = "Ability_Hunter_Pet_Cat", archaedas = "INV_Misc_StoneTablet_04", eranikus = "INV_Misc_Head_Dragon_Green",
    onyxia = "INV_Misc_Head_Dragon_01", gordok = "INV_Crown_02", gahzrilla = "Spell_Frost_Glacier",
    hexx = "Spell_Shadow_ShadowWordPain", thaurissan = "Spell_Fire_FlameShock", azuregos = "INV_Misc_Head_Dragon_Blue",
    kazzak = "Spell_Shadow_SummonFelGuard", banehollow = "Spell_Shadow_CarrionSwarm", mosh = "Ability_Hunter_Pet_Raptor",
    rend = "INV_Misc_Head_Orc_01", gandling = "Spell_Arcane_StarFire", rivendare = "Spell_Shadow_DeathPact",
    winterfall = "Spell_Frost_FrostShock", cthun = "INV_Misc_Eye_01", archimonde = "Spell_Shadow_CurseOfAchimonde",
}
MC.BOSS_ART, MC.BOSS_ICON = BOSS_ART, BOSS_ICON
-- A dungeon's entrance on the travel map: a portal (as on WoW's maps).
local DUNGEON_ICON = "Spell_Arcane_PortalStormWind"
-- A portal that also leads into a raid (Blackrock Mountain) shows a black dragon instead.
local RAID_ICON = "INV_Misc_Head_Dragon_Black"

local function HasRaid(zone)
    for _, did in ipairs(MC.Dungeons.Wings(zone.id)) do
        if MC.Zones[did].raid then return true end
    end
    return false
end

-- Regions of each continent the travel point zooms into.
local REGIONS = {
    ek = {
        { key = "lordaeron", zones = { "tirisfal", "silverpine", "hillsbrad", "alterac", "arathi", "hinterlands", "westernplaguelands", "easternplaguelands" } },
        { key = "khazmodan", zones = { "dunmorogh", "lochmodan", "wetlands", "badlands", "searinggorge" } },
        { key = "azeroth", zones = { "elwynn", "westfall", "redridge", "duskwood", "burningsteppes", "riverglades" } },
        { key = "southlands", zones = { "stranglethorn", "swampofsorrows", "blastedlands" } },
    },
    kal = {
        { key = "northkal", zones = { "teldrassil", "darkshore", "ashenvale", "felwood", "azshara", "winterspring", "hyjal" } },
        { key = "centralkal", zones = { "stonetalon", "barrens", "durotar", "mulgore", "desolace", "shendralas", "dustwallow", "thousandneedles" } },
        { key = "southkal", zones = { "feralas", "tanaris", "ungoro", "silithus" } },
    },
    zephras = {
        { key = "zephras", zones = { "zephras" } },
    },
}

-- The map takes the width left of the 238-wide boss panel.
local MAP_W, MAP_H = W - 274, 468

-- The part of a map (u0, u1, v0, v1) that shows a rectangle with a margin at the canvas' aspect.
local function FitView(l, r, t, b, margin)
    local cu, cv = (l + r) / 2, (t + b) / 2
    local mapAspect, aspect = 1002 / 668, MAP_W / MAP_H
    local hu, hv = (r - l) / 2 + margin, (b - t) / 2 + margin
    -- Widen whichever side is short so the view keeps the canvas' aspect.
    if hu * mapAspect / hv > aspect then
        hv = hu * mapAspect / aspect
    else
        hu = hv * aspect / mapAspect
    end
    return cu - hu, cu + hu, cv - hv, cv + hv
end

local function RegionBounds(region)
    local l, r, t, b = 1, 0, 1, 0
    for _, zid in ipairs(region.zones) do
        local rect = MC.ZoneMaps[zid].rect
        l, r, t, b = math.min(l, rect[1]), math.max(r, rect[2]), math.min(t, rect[3]), math.max(b, rect[4])
    end
    return l, r, t, b
end

local function RegionView(region)
    if region.key == "zephras" then return 0.05, 0.95, 0.03, 0.97 end
    local l, r, t, b = RegionBounds(region)
    return FitView(l, r, t, b, 0.03)
end

-- The whole continent: every zone of it with a little room round.
local function ContinentView(continent)
    if continent == "zephras" then return 0.05, 0.95, 0.03, 0.97 end
    local l, r, t, b = 1, 0, 1, 0
    for _, region in ipairs(REGIONS[continent]) do
        local rl, rr, rt, rb = RegionBounds(region)
        l, r, t, b = math.min(l, rl), math.max(r, rr), math.min(t, rt), math.max(b, rb)
    end
    return FitView(l, r, t, b, 0.02)
end

-- What the collection shows of a mercenary: its level, equipment and ranks applied.
function MC.PreviewUnit(store, id, entry)
    local def = MC.Mercs[id]
    entry = entry or store.mercs[id] or Bounty.NewEntry(false)
    local mods = {}
    local gear = def.gear[entry.gear or 1]
    if gear then Bounty.AddMods(mods, gear.mods) end
    local abilities = {}
    for i = 1, 3 do abilities[i] = { id = def.abilities[i], rank = entry.ranks[i] or 1, cd = 0 } end
    local factor = Combat.LevelFactor(entry.level)
    return {
        kind = "merc", id = id, side = "ally", role = def.role, level = entry.level, mods = mods, abilities = abilities,
        atk = math.floor(def.atk * factor * (1 + (mods.atkPct or 0)) + 0.5),
        hp = math.floor(def.hp * factor * (1 + (mods.hpPct or 0)) + 0.5),
    }
end

local function CardExtra(store, id)
    local entry = store.mercs[id] or Bounty.NewEntry(false)
    local xp = entry.level < MC.MAX_LEVEL and entry.xp / Bounty.XPNeeded(entry.level) or 1
    return { xp = xp, coins = entry.coins, locked = not entry.owned }
end

-- A "!" badge above something worth a look: big, lit by a pulsing golden glow and gently floating up and
-- down, on its own frame well above its neighbours (cards and plates never cover it). It works like a
-- texture for its users: SetPoint, SetSize, SetShown, SetAlpha.
local MARKER_SIZE, MARKER_FLOAT, MARKER_SPEED = 42, 4, 3
local function Marker(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(MARKER_SIZE, MARKER_SIZE)
    f:SetFrameLevel(parent:GetFrameLevel() + 60)
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(MC.Tex("soft_spot"))
    f.glow:SetBlendMode("ADD")
    f.glow:SetVertexColor(1, 0.8, 0.25)
    f.icon = f:CreateTexture(nil, "OVERLAY")
    -- Ben's badge (art/mercenaries_new.png, tools/import_art.py).
    f.icon:SetTexture(MC.Tex("new"))
    local size = MARKER_SIZE
    local function Layout(y)
        f.icon:ClearAllPoints()
        f.icon:SetPoint("CENTER", 0, y)
        f.icon:SetSize(size, size)
        f.glow:ClearAllPoints()
        f.glow:SetPoint("CENTER", 0, y)
        f.glow:SetSize(size * 1.9, size * 1.9)
    end
    Layout(0)
    local setSize = f.SetSize
    function f:SetSize(w, h)
        size = math.max(w, h)
        setSize(self, w, h)
        Layout(0)
    end
    local t = math.random() * 6
    f:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed * MARKER_SPEED
        Layout(math.sin(t) * MARKER_FLOAT)
        f.glow:SetAlpha(0.35 + 0.2 * math.sin(t * 1.3))
    end)
    return f
end

-- Village -------------------------------------------------------------------------------------------

-- The camp painting (media/mercs/camp: 1682x1024 of a 2048x1024 texture, tools/import_art.py) fills
-- the view. Its things are the camp's places; each lights up under the mouse with its name.
-- The places follow Hearthstone's camp: the tavern wagon holds the mercenaries, the training ground is
-- the travel point, the fighting pit the highscores, the mailbox the announcements (roadmap), the
-- task board by the campfire the tasks, the book the handbook (help).
-- The workshop table holds the material bag and the formulas (Workshop.lua); the merchant cart waits
-- for later.
-- x, y: centre, w, h: size, all in camp units (920x560); label (and lx): where its name sits, from
-- the centre (names near the edges move inwards).
local SPOTS = {
    collection = { x = 160, y = 100, w = 160, h = 110, label = 66 },          -- the tavern wagon
    travel = { x = 453, y = 83, w = 208, h = 119, label = 56 },               -- the training ground
    scores = { x = 736, y = 112, w = 236, h = 160, label = 86 },              -- the fighting pit
    roadmap = { x = 668, y = 486, w = 104, h = 150, label = 88, lx = -20 },   -- the mailbox
    achievements = { x = 424, y = 238, w = 128, h = 100, label = 64 },        -- the task board
    help = { x = 862, y = 470, w = 150, h = 130, label = 78, lx = -40 },      -- the book
    workshop = { x = 100, y = 290, w = 120, h = 110, label = 70, lx = 30 },   -- the map table
}
-- How long every place shows its name when the camp opens, so a newcomer sees what is where.
local REVEAL = 2.5

-- The party round the fire in a flat hexagon: two behind it, two at its sides, two in front, with the
-- fire itself left in view.
local RING = { { 335, 420 }, { 275, 366 }, { 345, 312 }, { 521, 312 }, { 591, 366 }, { 531, 420 } }
local TOKEN_SCALE = 0.62

local function Spot(parent, labels, def, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(def.w, def.h)
    b:SetPoint("CENTER", parent, "TOPLEFT", def.x, -def.y)
    b.glow = b:CreateTexture(nil, "ARTWORK")
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(def.w * 1.25, def.h * 1.25)
    b.glow:SetTexture(MC.Tex("soft_spot"))
    b.glow:SetBlendMode("ADD")
    b.glow:SetVertexColor(1, 0.8, 0.45)
    b.glow:SetAlpha(0)
    -- The name on a layer over the party, so it never hides behind them.
    b.plaque = Kit.Plaque(labels, 168, nil, 14)
    b.plaque:SetPoint("CENTER", b, "CENTER", def.lx or 0, def.label)
    b.plaque:SetAlpha(0)
    b.sub = Kit.Ink(b.plaque, 11, { 1, 0.95, 0.85 }, "OUTLINE")
    b.sub:SetPoint("TOP", b.plaque, "BOTTOM", 0, 8)
    b.sub:SetWidth(180)
    b.marker = Marker(b)
    b.marker:SetPoint("CENTER", b, "CENTER", 0, def.label - 4)
    b.marker:Hide()
    b.hover = 0
    b:SetScript("OnEnter", function()
        b.over = true
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
    b:SetScript("OnLeave", function() b.over = false end)
    b.reveal = 0
    -- Fades its light and name in and out; shown for a moment when the camp opens.
    b:SetScript("OnUpdate", function(_, elapsed)
        b.reveal = math.max(0, b.reveal - elapsed)
        local target = (b.over or b.reveal > 0) and 1 or 0
        if b.hover ~= target then
            b.hover = target > b.hover and math.min(1, b.hover + elapsed * 6) or math.max(0, b.hover - elapsed * 6)
            b.glow:SetAlpha(b.hover * (b.over and 0.45 or 0.2))
            b.plaque:SetAlpha(b.hover)
            b.marker:SetAlpha(1 - b.hover)
        end
    end)
    b:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        onClick()
    end)
    return b
end

-- A party member's details (level, role, attack, health, name) show only under the mouse.
local function ShowDetails(slot, shown)
    local alpha = shown and 1 or 0
    local token = slot.token
    for _, part in ipairs({ token.attack, token.health, token.level, token.roleIcon }) do part:SetAlpha(alpha) end
    slot.plate:SetAlpha(alpha)
end

function Module:BuildCamp()
    local view = self:AddView("camp", CreateFrame("Frame", nil, self.container))
    local art = view:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MC.Tex("camp"))
    art:SetTexCoord(0, 1682 / 2048, 0, 1)

    -- Places first, the party above them, the places' names on top.
    local stage = CreateFrame("Frame", nil, view)
    stage:SetAllPoints()
    stage:SetFrameLevel(view:GetFrameLevel() + 20)
    local plates = CreateFrame("Frame", nil, view)
    plates:SetAllPoints()
    plates:SetFrameLevel(stage:GetFrameLevel() + 30)
    local labels = CreateFrame("Frame", nil, view)
    labels:SetAllPoints()
    labels:SetFrameLevel(plates:GetFrameLevel() + 10)
    view.travel = Spot(view, labels, SPOTS.travel, function()
        if self:Store().run then self:Route() else self:ShowView("travel") end
    end)
    view.collection = Spot(view, labels, SPOTS.collection, function() self:ShowView("collection") end)
    view.roadmap = Spot(view, labels, SPOTS.roadmap, function() self:ShowView("roadmap") end)
    view.scores = Spot(view, labels, SPOTS.scores, function() self.overlay:Show("scores") end)
    -- The task board: the tasks (the achievements are in the game's sidebar).
    view.achievements = Spot(view, labels, SPOTS.achievements, function() self:ShowView("quests") end)
    view.help = Spot(view, labels, SPOTS.help, function() self:ShowHelp() end)
    view.workshop = Spot(view, labels, SPOTS.workshop, function() self:ShowView("workshop") end)

    self.campSlots = {}
    for i = 1, Bounty.PARTY_SIZE do
        local x, y = RING[i][1], RING[i][2]
        local token = MC.CreateToken(stage)
        token.name:Hide()
        -- Those further front stand over those behind.
        token:SetFrameLevel(stage:GetFrameLevel() + math.floor(y / 20))
        rawset(token, "glowTex", token.glow)
        token.glow:Show()
        token.glow:SetAlpha(0)
        local slot
        token:SetScript("OnClick", function()
            local id = self:Store().party[i]
            if id then
                self.mercShown = id
                self:ShowView("merc")
            end
        end)
        Kit.Hover(token, { grow = 1.08, lift = 4 })
        token:HookScript("OnEnter", function() ShowDetails(slot, true) end)
        token:HookScript("OnLeave", function() ShowDetails(slot, false) end)
        Kit.SetBaseScale(token, TOKEN_SCALE)
        Kit.Place(token, x, y)
        local plate = Kit.Banner(plates, 132, 30, 12)
        plate:SetPoint("TOP", view, "TOPLEFT", x, -(y + MC.TOKEN_H * TOKEN_SCALE / 2 - 2))
        slot = { token = token, plate = plate }
        ShowDetails(slot, false)
        self.campSlots[i] = slot
    end

    -- Every place shows its name for a moment when the camp opens; they fade out one after another.
    view.spots = { view.collection, view.travel, view.scores, view.roadmap, view.achievements, view.help, view.workshop }
    view:HookScript("OnShow", function()
        for i, spot in ipairs(view.spots) do spot.reveal = REVEAL + (i - 1) * 0.15 end
    end)

    view.refresh = function() self:RefreshCamp() end
end

function Module:RefreshCamp()
    local store = self:Store()
    local view = self.views.camp
    local run = store.run
    self:SetScene(nil)
    for i, slot in ipairs(self.campSlots) do
        local id = store.party[i]
        slot.token:SetShown(id ~= nil)
        slot.plate:SetShown(id ~= nil)
        if id then
            local unit = MC.PreviewUnit(store, id)
            unit.side = "ally"
            slot.token:SetData(unit)
            Kit.FitText(slot.plate.text, Describe.MercName(id), 132 * 0.78 - 2, 12, 9)
        end
    end
    view.travel.plaque.text:SetText(run and L.MC_CONTINUE_RUN or L.MC_TRAVEL_POINT)
    view.travel.sub:SetText(run and (Describe.ZoneName(run.zone) .. (run.heroic and (" (" .. L.MC_HEROIC .. ")") or "")) or L.MC_BOUNTIES_SUB)
    view.travel.marker:SetShown(run ~= nil)
    local owned, recruitable = 0, false
    for id, entry in pairs(store.mercs) do
        if MC.Mercs[id] then
            if entry.owned then owned = owned + 1 end
            if Bounty.CanImprove(store, id) then recruitable = true end
        end
    end
    view.collection.plaque.text:SetText(L.MC_COLLECTION)
    view.collection.sub:SetText(L.MC_COLLECTION_SUB:format(owned, #MC.MERC_ORDER))
    view.collection.marker:SetShown(recruitable)
    view.scores.plaque.text:SetText(L.HIGHSCORES)
    local best = ns.Scores.Best(self.id, "default")
    view.scores.sub:SetText(best > 0 and L.BEST:format(ns.FormatNumber(best)) or "")
    view.roadmap.plaque.text:SetText(L.MC_ROADMAP)
    view.roadmap.sub:SetText("")
    local ready = MC.Quests.ReadyCount(store)
    view.achievements.plaque.text:SetText(L.MC_QUESTS)
    view.achievements.sub:SetText(ready > 0 and L.MC_QUEST_READY_SUB:format(ready) or "")
    view.achievements.marker:SetShown(ready > 0)
    view.help.plaque.text:SetText(L.HELP)
    view.help.sub:SetText("")
    view.workshop.plaque.text:SetText(L.MC_WORKSHOP)
    view.workshop.sub:SetText(L.MC_WORKSHOP_SUB)
    self:RefreshSeasonal()
    self:CheckPendingItems()
end

-- Travel point ------------------------------------------------------------------------------------

function Module:BuildTravel()
    local view = self:AddView("travel", CreateFrame("Frame", nil, self.container))
    local wood = Kit.Wood(view, W, H, true)
    wood:SetPoint("TOPLEFT")
    self.travelContinent = "ek"

    -- Continent tabs above the map.
    view.tabs = {}
    for i, c in ipairs({ "ek", "kal", "zephras" }) do
        local tab = Kit.Button(view, 150, 26, "MC_CONTINENT_" .. c:upper(), function()
            self.travelContinent = c
            self.travelRegion = c == "zephras" and 1 or nil
            self.travelZone = c == "zephras" and "zephras" or nil
            self.travelZoom = nil
            self:RefreshTravel(true)
        end)
        Kit.Place(tab, 14 + MAP_W / 2 + (i - 2) * 172, 30)
        view.tabs[c] = tab
    end

    local map = MC.CreateMapCanvas(view, MAP_W, MAP_H)
    map:SetPoint("TOPLEFT", 14, -56)
    Widgets.Rim(view, map)
    view.map = map
    local layer = CreateFrame("Frame", nil, view)
    layer:SetAllPoints(map)
    layer:SetFrameLevel(map:GetFrameLevel() + 5)
    view.layer = layer
    -- Right-click anywhere on a zoomed map goes back to the continent, as on the world map.
    local function ZoomOut(_, button)
        if button == "RightButton" and self.travelRegion and self.travelContinent ~= "zephras" then
            PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
            self:ZoomToRegion(nil)
        end
    end
    layer:EnableMouse(true)
    layer:SetScript("OnMouseUp", ZoomOut)
    self.travelZoomOut = ZoomOut

    -- Region labels on the continent; a click zooms in.
    view.regions = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, layer)
        b:SetSize(220, 52)
        local bg = b:CreateTexture(nil, "ARTWORK")
        bg:SetAllPoints()
        Kit.Atlas(bg, "ui-frame-neutral-ribbon", MC.Tex("ribbon"))
        b.glowTex = b:CreateTexture(nil, "OVERLAY")
        b.glowTex:SetAllPoints()
        Kit.Atlas(b.glowTex, "ui-frame-neutral-ribbon", MC.Tex("ribbon"))
        b.glowTex:SetBlendMode("ADD")
        b.glowTex:SetAlpha(0)
        b.text = Kit.Ink(b, 13, INK)
        b.text:SetPoint("CENTER", 0, 2)
        b:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
            self:ZoomToRegion(b.index)
        end)
        Kit.Hover(b, { grow = 1.08 })
        b:Hide()
        view.regions[i] = b
    end

    -- Zone coins.
    view.pins = {}
    for i = 1, 24 do
        local pin = Kit.Coin(layer, 50)
        pin.plate = Kit.Banner(pin, 128, 26, 10)
        pin.plate:SetPoint("TOP", pin, "BOTTOM", 0, 6)
        pin.label = pin.plate.text
        pin:SetScript("OnClick", function()
            MC.Sound("select")
            if not self.travelRegion then
                self:ZoomToRegion(pin.region, pin.zone)
            else
                self.travelZone = pin.zone
                self:RefreshTravel()
            end
        end)
        pin:HookScript("OnEnter", function()
            local zone = MC.Zones[pin.zone]
            GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
            GameTooltip:SetText(Describe.ZoneName(pin.zone), 1, 0.82, 0)
            GameTooltip:AddLine(LevelRange(zone), 1, 1, 1)
            GameTooltip:AddLine(L["MC_E_" .. zone.boss], 0.8, 0.8, 0.8)
            if zone.dungeon then
                local raid = HasRaid(zone)
                GameTooltip:AddLine(raid and L.MC_DUNGEON_AND_RAID or L.MC_DUNGEON, raid and 1 or 0.4, raid and 0.5 or 0.7, raid and 0.2 or 1)
            end
            GameTooltip:Show()
        end)
        pin:HookScript("OnLeave", GameTooltip_Hide)
        pin:HookScript("OnMouseUp", function(_, button) self.travelZoomOut(nil, button) end)
        Kit.Hover(pin, { grow = 1.18, sound = false })
        pin:Hide()
        view.pins[i] = pin
    end
    -- Zooming out sits on the map itself (bottom left), so the window's foot keeps "Back" on the left.
    view.overview = Kit.Button(view, 170, 26, "MC_OVERVIEW", function() self:ZoomToRegion(nil) end)
    view.overview:SetFrameLevel(layer:GetFrameLevel() + 20)
    Kit.Place(view.overview, 14 + 8 + 85, 56 + MAP_H - 8 - 13)

    self:BuildBossPanel(view)
    local back = Kit.Button(view, 120, 28, "BACK", function() self:ShowView("camp") end, "red")
    Kit.Place(back, 76, H - 18)
    view.refresh = function() self:RefreshTravel(true) end
end

-- The right column: picture of the zone, the boss, its story, difficulty and "Choose".
function Module:BuildBossPanel(view)
    local panel = CreateFrame("Frame", nil, view)
    panel:SetPoint("TOPLEFT", W - 246, -8)
    panel:SetPoint("BOTTOMRIGHT", -8, 40)
    local back = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    back:SetAllPoints()
    back:SetColorTexture(0.08, 0.05, 0.03, 0.75)
    Widgets.Rim(panel, panel)
    view.boss = panel
    panel.title = Kit.Plaque(panel, 220, "MC_BOSS_INFO", 15)
    panel.title:SetPoint("TOP", 0, 4)

    local frame = CreateFrame("Frame", nil, panel)
    frame:SetSize(214, 118)
    frame:SetPoint("TOP", 0, -50)
    panel.pictureFrame = frame
    panel.picture = frame:CreateTexture(nil, "ARTWORK")
    panel.picture:SetAllPoints()
    panel.pictureMap = MC.CreateMapCanvas(frame, 214, 118)
    panel.pictureMap:SetPoint("TOPLEFT")
    Widgets.Rim(frame, frame)

    panel.token = Kit.Coin(panel, 96)
    panel.token:SetPoint("CENTER", frame, "BOTTOM", 0, -4)
    panel.token:SetFrameLevel(frame:GetFrameLevel() + 4)
    panel.token:EnableMouse(false)
    panel.level = MC.Badge(panel.token, "level", 28, 12)
    panel.level:SetPoint("CENTER", panel.token, "TOP", 0, -4)
    panel.name = Kit.Banner(panel, 210, 36, 14)
    panel.name:SetPoint("TOP", panel.token, "BOTTOM", 0, 6)
    panel.levels = Widgets.Text(panel, 11, "white")
    panel.levels:SetPoint("TOP", panel.name, "BOTTOM", 0, -2)
    -- The wings of a group (the Scarlet Monastery): arrows beside the line page through them.
    local function Wing(step)
        local wings = MC.Dungeons.Wings(self.travelZone)
        for i, did in ipairs(wings) do
            if did == self.travelZone then
                self.travelZone = wings[(i - 1 + step) % #wings + 1]
                break
            end
        end
        self:RefreshTravel()
    end
    panel.wingPrev = Kit.Arrow(panel, -1, function() Wing(-1) end)
    panel.wingPrev:SetSize(26, 26)
    panel.wingPrev:SetPoint("CENTER", panel.levels, "CENTER", -106, 0)
    panel.wingNext = Kit.Arrow(panel, 1, function() Wing(1) end)
    panel.wingNext:SetSize(26, 26)
    panel.wingNext:SetPoint("CENTER", panel.levels, "CENTER", 106, 0)

    local note = CreateFrame("Frame", nil, panel)
    note:SetSize(214, 92)
    note:SetPoint("TOP", panel.levels, "BOTTOM", 0, -8)
    Kit.Parchment(note)
    Widgets.Rim(note, note)
    panel.story = Kit.Ink(note, 11, INK)
    panel.story:SetPoint("TOPLEFT", 10, -8)
    panel.story:SetPoint("BOTTOMRIGHT", -10, 8)
    panel.story:SetJustifyV("MIDDLE")
    panel.story:SetSpacing(2)
    panel.note = note

    panel.normal = Kit.Button(panel, 104, 26, "MC_NORMAL", function()
        self.travelHeroic = false
        self:RefreshBossPanel()
    end)
    panel.normal:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -8)
    panel.heroic = Kit.Button(panel, 104, 26, "MC_HEROIC", function()
        self.travelHeroic = true
        self:RefreshBossPanel()
    end)
    panel.heroic:SetPoint("TOPRIGHT", note, "BOTTOMRIGHT", 0, -8)
    panel.heroic:HookScript("OnEnter", function(b)
        if not b:IsEnabled() then
            local zone = MC.Zones[self.travelZone or ""]
            GameTooltip:SetOwner(b, "ANCHOR_TOP")
            GameTooltip:SetText(L.MC_HEROIC_LOCKED, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    panel.heroic:HookScript("OnLeave", GameTooltip_Hide)
    -- A plain warning when the party is below the zone: the zone stays open, but it will hurt.
    panel.warning = Kit.Ink(panel, 11, { 1, 0.4, 0.3 }, "OUTLINE")
    panel.warning:SetPoint("TOP", panel.normal, "BOTTOMRIGHT", 7, -6)
    panel.warning:SetWidth(214)
    panel.choose = Kit.BigButton(panel, 82, "MC_CHOOSE", function()
        -- A raid first gathers its ten.
        local zone = MC.Zones[self.travelZone or ""]
        if zone and zone.raid then
            self.raidHeroic = self.travelHeroic or false
            self:ShowView("raid", self.travelZone)
            return
        end
        self:StartBounty(self.travelZone, self.travelHeroic or false)
    end)
    Kit.Place(panel.choose, 119, 466, panel)
    -- A dungeon's adventure guide, below the map.
    panel.guide = Kit.Button(view, 190, 26, "MC_JOURNAL", function() self:OpenJournal(self.travelZone) end, "blue")
    Kit.Place(panel.guide, 14 + MAP_W - 100, H - 16)
    -- Dev copy in debug mode: opens a locked dungeon and reveals its hidden bosses, for testing.
    panel.devUnlock = Kit.Button(view, 170, 26, "MC_DEV_UNLOCK", function()
        local zone = MC.Zones[self.travelZone]
        if not (zone and zone.dungeon) then return end
        local store = self:Store()
        store.unlocks = store.unlocks or {}
        if zone.requires then store.unlocks[zone.requires] = true end
        for _, enc in ipairs(zone.encounters) do
            if enc.hidden then store.unlocks[enc.hidden] = true end
        end
        PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
        self:RefreshTravel()
    end)
    Kit.Place(panel.devUnlock, 14 + MAP_W - 300, H - 16)
    panel.hint = Kit.Ink(panel, 13, { 1, 0.9, 0.7 }, "OUTLINE")
    panel.hint:SetPoint("CENTER", 0, 0)
    panel.hint:SetWidth(190)
end

function Module:ZoomToRegion(index, zone)
    local continent = self.travelContinent
    local from = { unpack(self.views.travel.map.view) }
    local to
    if index then
        to = { RegionView(REGIONS[continent][index]) }
    else
        to = { ContinentView(continent) }
        self.travelZone = nil
    end
    self.travelRegion = index
    if zone then self.travelZone = zone end
    self.travelZoom = { from = from, to = to, t = 0 }
    self:RefreshTravel()
end

-- Eases the map from one view to the next; pins follow every frame.
function Module:UpdateTravel(dt)
    local zoom = self.travelZoom
    if not zoom then return end
    zoom.t = math.min(1, zoom.t + dt / 0.45)
    local p = zoom.t * zoom.t * (3 - 2 * zoom.t)
    local v = {}
    for i = 1, 4 do v[i] = zoom.from[i] + (zoom.to[i] - zoom.from[i]) * p end
    self.views.travel.map:SetMap(self.travelContinent, v[1], v[2], v[3], v[4])
    self:PlacePins()
    if zoom.t >= 1 then self.travelZoom = nil end
end

-- A pin with its name plate takes about this much room; closer pins are pushed apart.
local PIN_ROOM_X, PIN_ROOM_Y = 134, 74

function Module:PlacePins()
    local view = self.views.travel
    local spots = {}
    for _, pin in ipairs(view.pins) do
        if pin:IsShown() then
            local zone = MC.Zones[pin.zone]
            local r = MC.ZoneMaps[zone.region or pin.zone].rect
            local fx, fy = 0.5, 0.5
            if zone.spot then fx, fy = zone.spot[1], zone.spot[2] end
            local x, y = view.map:Point(r[1] + (r[2] - r[1]) * fx, r[3] + (r[4] - r[3]) * fy)
            spots[#spots + 1] = { pin = pin, x = x, y = y }
        end
    end
    for _ = 1, 12 do
        for i = 1, #spots do
            for j = i + 1, #spots do
                local a, b = spots[i], spots[j]
                local dx, dy = b.x - a.x, b.y - a.y
                local ox, oy = PIN_ROOM_X - math.abs(dx), PIN_ROOM_Y - math.abs(dy)
                if ox > 0 and oy > 0 then
                    -- Push along the axis that needs the shorter way.
                    if ox * PIN_ROOM_Y < oy * PIN_ROOM_X then
                        local push = ox / 2 * (dx < 0 and -1 or 1)
                        a.x, b.x = a.x - push, b.x + push
                    else
                        local push = oy / 2 * (dy < 0 and -1 or 1)
                        a.y, b.y = a.y - push, b.y + push
                    end
                end
            end
        end
    end
    for _, spot in ipairs(spots) do
        local x = math.max(40, math.min(MAP_W - 40, spot.x))
        local y = math.max(30, math.min(MAP_H - 50, spot.y))
        Kit.Place(spot.pin, x, y, view.layer)
    end
    for _, b in ipairs(view.regions) do
        if b:IsShown() then
            local l, r, t, bt = RegionBounds(REGIONS[self.travelContinent][b.index])
            local x, y = view.map:Point((l + r) / 2, (t + bt) / 2)
            Kit.Place(b, x, y, view.layer)
        end
    end
end

function Module:RefreshTravel(resetView)
    local store = self:Store()
    local view = self.views.travel
    self:SetScene(nil)
    local continent = self.travelContinent
    -- The shown continent's tab is gold (selected), the others lead there.
    for c, tab in pairs(view.tabs) do Kit.SetSelected(tab, c == continent) end
    if resetView and not self.travelZoom then
        local v = self.travelRegion and { RegionView(REGIONS[continent][self.travelRegion]) } or { ContinentView(continent) }
        view.map:SetMap(continent, v[1], v[2], v[3], v[4])
    end
    local zoomed = self.travelRegion ~= nil
    view.overview:SetShown(zoomed and continent ~= "zephras")

    local regions = REGIONS[continent]
    for i, b in ipairs(view.regions) do
        local region = regions[i]
        b:SetShown(region ~= nil and not zoomed)
        if region then
            b.index = i
            local done = 0
            for _, zid in ipairs(region.zones) do
                if MC.Zones[zid] and Bounty.ZoneState(store, zid).normal > 0 then done = done + 1 end
            end
            Kit.FitText(b.text, L["MC_REGION_" .. region.key:upper()] .. "  |cff6a4a20" .. done .. "/" .. #region.zones .. "|r", 170, 13, 10)
        end
    end

    local used = 0
    for ri, region in ipairs(regions) do
        for _, zid in ipairs(region.zones) do
            if MC.Zones[zid] and zoomed and ri == self.travelRegion then
                used = used + 1
                local pin = view.pins[used]
                pin.zone, pin.region = zid, ri
                local state = Bounty.ZoneState(store, zid)
                local boss = MC.Zones[zid].boss
                if not pin:SetCreature(MC.Enemies[boss].display) then
                    pin:SetIcon("Interface\\Icons\\" .. (BOSS_ICON[boss] or "INV_Misc_Bone_HumanSkull_01"))
                end
                pin:SetMetal(state.heroic > 0 and "gold" or (state.normal > 0 and "silver" or "bronze"))
                pin.check:SetShown(state.normal > 0)
                pin.label:SetText(Describe.ZoneName(zid))
                Kit.SetSelected(pin, self.travelZone == zid, true)
                pin:Show()
            end
        end
    end
    -- Dungeon entrances: a portal in the zone that holds them; the wings of a group share one (it
    -- stands for the wing picked last).
    local groups = {}
    local picked = self.travelZone and MC.Zones[self.travelZone]
    for _, did in ipairs(MC.DUNGEON_ORDER) do
        local dungeon = MC.Zones[did]
        local region = regions[self.travelRegion or 0]
        local here = false
        for _, zid in ipairs(region and region.zones or {}) do
            if zid == dungeon.region then here = true end
        end
        if dungeon.group then
            if groups[dungeon.group] then here = false end
            groups[dungeon.group] = true
            if picked and picked.group == dungeon.group then did, dungeon = self.travelZone, picked end
        end
        if zoomed and here and used < #view.pins then
            used = used + 1
            local pin = view.pins[used]
            pin.zone, pin.region = did, self.travelRegion
            local state = Bounty.ZoneState(store, did)
            pin:SetIcon("Interface\\Icons\\" .. (HasRaid(dungeon) and RAID_ICON or DUNGEON_ICON))
            pin.icon:SetDesaturated(false)
            pin:SetMetal(state.heroic > 0 and "gold" or (state.normal > 0 and "silver" or "bronze"))
            pin.check:SetShown(state.normal > 0)
            pin.label:SetText(dungeon.group and L["MC_ZG_" .. dungeon.group] or Describe.ZoneName(did))
            Kit.SetSelected(pin, self.travelZone == did, true)
            pin:Show()
        end
    end
    for i = used + 1, #view.pins do view.pins[i]:Hide() end
    self:PlacePins()
    self:RefreshBossPanel()
end

function Module:RefreshBossPanel()
    local store = self:Store()
    local panel = self.views.travel.boss
    local zid = self.travelZone
    local zone = zid and MC.Zones[zid]
    for _, region in ipairs({ panel.pictureFrame, panel.token, panel.name, panel.levels, panel.note, panel.normal, panel.heroic, panel.choose }) do
        region:SetShown(zone ~= nil)
    end
    panel.hint:SetShown(zone == nil)
    panel.hint:SetText(L.MC_PICK_ZONE)
    panel.guide:SetShown(zone ~= nil and zone.dungeon == true)
    panel.wingPrev:SetShown(zone ~= nil and zone.group ~= nil)
    panel.wingNext:SetShown(zone ~= nil and zone.group ~= nil)
    panel.devUnlock:SetShown(zone ~= nil and zone.dungeon == true and MC.AutoBattleAllowed()
        and not (MC.Dungeons.IsOpen(store, zid) and #MC.Dungeons.Encounters(store, zid) == #zone.encounters))
    panel.title.text:SetText((zone and zone.raid) and L.MC_RAID or (zone and zone.dungeon) and L.MC_DUNGEON or L.MC_BOSS_INFO)
    if not zone then return end
    local art = ZONE_ART[zid]
    panel.picture:SetShown(art ~= nil)
    panel.pictureMap:SetShown(art == nil)
    if art and art.atlas then
        Kit.Atlas(panel.picture, art.atlas, nil)
        panel.picture:SetTexCoord(0.1, 0.9, 0.12, 0.88)
    elseif art then
        panel.picture:SetTexture(art.file)
        -- Classic loading screens: the painting sits between the logo band and the bottom band.
        panel.picture:SetTexCoord(0.15, 0.85, 0.26, 0.74)
    else
        panel.pictureMap:SetMap(zone.region or zid, MC.ZoneView(214 / 118))
    end
    local def = MC.Enemies[zone.boss]
    local bossLevel = Bounty.BossLevel(zone, self.travelHeroic)
    if not panel.token:SetCreature(def.display) then
        panel.token:SetIcon("Interface\\Icons\\" .. (BOSS_ICON[zone.boss] or "INV_Misc_Bone_HumanSkull_01"))
    end
    panel.token:SetMetal(self.travelHeroic and "gold" or "silver")
    local reference = math.floor(Bounty.PartyLevel(store) + 0.5)
    panel.level.text:SetText(MC.LevelText(bossLevel, reference))
    panel.level.text:SetTextColor(MC.ConColor(bossLevel, reference))
    panel.name.text:SetText(L["MC_E_" .. zone.boss])
    Kit.FitText(panel.levels, Describe.ZoneName(zid) .. "  ·  " .. LevelRange(zone), 220, 11, 8)
    local story = L["MC_ZD_" .. zid]
    if story:find("%s", 1, true) then story = story:format(L["MC_E_" .. zone.boss]) end
    panel.story:SetText(story)
    local unlocked = Bounty.HeroicUnlocked(store, zid)
    if not unlocked then self.travelHeroic = false end
    panel.heroic:SetEnabled(unlocked)
    Kit.SetSelected(panel.normal, not self.travelHeroic)
    Kit.SetSelected(panel.heroic, self.travelHeroic or false)
    -- A raid opens with its general task; until then the panel says which.
    local open = not zone.dungeon or MC.Dungeons.IsOpen(store, zid)
    panel.choose:SetEnabled(store.run == nil and open)
    local partyLevel = math.floor(Bounty.PartyLevel(store))
    local needed = self.travelHeroic and Bounty.HEROIC_LEVEL or zone.min
    panel.warning:SetText(not open and L.MC_RAID_LOCKED or partyLevel < needed and L.MC_WARN_LEVEL:format(partyLevel, needed) or "")
    if zone.dungeon then
        panel.name.text:SetText(zone.group and L["MC_ZG_" .. zone.group] or Describe.ZoneName(zid))
        -- Between the wing arrows the line has to fit 180 pixels.
        Kit.FitText(panel.levels, (zone.group and L["MC_ZW_" .. zid] or zone.raid and L.MC_RAID or L.MC_DUNGEON) .. "  ·  "
            .. LevelRange(zone), zone.group and 180 or 220, 11, 8)
    end
end

-- Collection --------------------------------------------------------------------------------------

-- The book takes the width left of the 234-wide party panel.
local PAGE_X, PAGE_Y, PAGE_W, PAGE_H = 14, 54, W - 268, 470
local CARD_SCALE = 0.86

function Module:BuildCollection()
    local view = self:AddView("collection", CreateFrame("Frame", nil, self.container))
    local wood = Kit.Wood(view, W, H, true)
    wood:SetPoint("TOPLEFT")
    self.collectionRole, self.collectionPage = "protector", 1

    -- Role tabs above the book: the role's gem (shield, arrowhead, orb), framed under the mouse and
    -- framed and lit for the chosen role (media/mercs/roletab_*, from Figma).
    view.tabs = {}
    for i, role in ipairs(ROLES) do
        local tab = CreateFrame("Button", nil, view)
        tab:SetSize(46, 46)
        tab.icon = tab:CreateTexture(nil, "ARTWORK")
        tab.icon:SetPoint("CENTER")
        tab.icon:SetSize(96, 96)
        tab.role, tab.hover = role, false
        tab:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
            self.collectionRole, self.collectionPage = role, 1
            self:RefreshCollection()
        end)
        tab:SetScript("OnEnter", function()
            tab.hover = true
            self:PaintRoleTab(tab)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            GameTooltip:SetOwner(tab, "ANCHOR_BOTTOM")
            local color = MC.RoleColor(role)
            GameTooltip:SetText(Describe.RoleName(role), color[1], color[2], color[3])
            GameTooltip:AddLine(Describe.RoleCircle(role), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        tab:SetScript("OnLeave", function()
            tab.hover = false
            self:PaintRoleTab(tab)
            GameTooltip:Hide()
        end)
        Kit.Place(tab, 40 + (i - 1) * 60, 30)
        tab.marker = Marker(tab)
        tab.marker:SetSize(34, 34)
        tab.marker:SetPoint("CENTER", tab, "BOTTOMRIGHT", -2, 6)
        view.tabs[role] = tab
    end

    local page = CreateFrame("Frame", nil, view)
    page:SetPoint("TOPLEFT", PAGE_X, -PAGE_Y)
    page:SetSize(PAGE_W, PAGE_H)
    Kit.Parchment(page)
    view.page = page
    view.pageTitle = Kit.Plaque(page, 230, nil, 17)
    view.pageTitle:SetPoint("TOP", 0, 2)

    view.cards = {}
    for i = 1, 6 do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local card = Kit.MercCard(page)
        Kit.SetBaseScale(card, CARD_SCALE)
        Kit.Place(card, PAGE_W / 2 + (col - 1) * 156, 150 + row * 212)
        card:SetScript("OnClick", function() self:CollectionClicked(card.merc) end)
        card.marker = Marker(card)
        card.marker:SetSize(54, 54)
        card.marker:SetPoint("CENTER", card, "TOP", 0, -4)
        view.cards[i] = card
    end
    view.prev = Kit.Arrow(page, -1, function(dir) self:TurnCollectionPage(dir) end)
    Kit.Place(view.prev, 28, PAGE_H / 2)
    view.next = Kit.Arrow(page, 1, function(dir) self:TurnCollectionPage(dir) end)
    Kit.Place(view.next, PAGE_W - 28, PAGE_H / 2)
    view.pageNumber = Kit.Ink(page, 12, INK)
    view.pageNumber:SetPoint("TOP", view.next, "BOTTOM", 0, -2)

    -- The party on the right, one garrison follower button per slot.
    local panel = CreateFrame("Frame", nil, view)
    panel:SetPoint("TOPLEFT", W - 244, -54)
    panel:SetPoint("BOTTOMRIGHT", -10, 44)
    local fill = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    fill:SetAllPoints()
    fill:SetColorTexture(0.08, 0.05, 0.03, 0.75)
    Widgets.Rim(panel, panel)
    local partyTitle = Kit.Plaque(panel, 210, "MC_PARTY", 15)
    partyTitle:SetPoint("TOP", 0, 6)
    view.slots = {}
    for i = 1, Bounty.PARTY_SIZE do
        local b = CreateFrame("Button", nil, panel)
        b:SetSize(216, 52)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        Kit.Atlas(bg, "GarrMission_FollowerListButton", MC.Tex("plate"))
        b.glowTex = b:CreateTexture(nil, "OVERLAY")
        b.glowTex:SetAllPoints()
        Kit.Atlas(b.glowTex, "GarrMission_FollowerListButton-Select", MC.Tex("plate"))
        b.glowTex:SetAlpha(0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        Kit.Atlas(hl, "GarrMission_FollowerListButton-Highlight")
        b.level = MC.Badge(b, "level", 30, 12)
        b.level:SetPoint("LEFT", 6, 0)
        b.role = b:CreateTexture(nil, "ARTWORK")
        b.role:SetSize(20, 20)
        b.role:SetPoint("RIGHT", -10, 0)
        b.name = Widgets.Text(b, 12, "white")
        b.name:SetPoint("LEFT", b.level, "RIGHT", 6, 0)
        b.name:SetWidth(140)
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(false)
        b:SetScript("OnClick", function()
            if self:Store().run then return end
            self.partySlot = self.partySlot ~= i and i or nil
            MC.Sound("select")
            self:RefreshCollection()
        end)
        Kit.Place(b, 113, 58 + (i - 1) * 56, panel)
        Kit.Hover(b, { grow = 1.03, sound = false })
        view.slots[i] = b
    end
    view.hint = Widgets.Text(panel, 10, "gray")
    view.hint:SetPoint("BOTTOM", 0, 8)
    view.hint:SetWidth(204)

    local back = Kit.Button(view, 120, 28, "BACK", function()
        self.partySlot = nil
        self:ShowView("camp")
    end, "red")
    Kit.Place(back, 76, H - 18)

    self:BuildMercView()
    view.refresh = function() self:RefreshCollection() end
end

function Module:PaintRoleTab(tab)
    local state = tab.role == self.collectionRole and "active" or (tab.hover and "hover" or "regular")
    local cb = MC.ColorBlind() and MC.ROLE_COLORS_CB[tab.role] and "_cb" or ""
    tab.icon:SetTexture(MC.Tex("roletab_" .. tab.role .. cb .. "_" .. state))
end

function Module:CollectionMercs()
    local list = {}
    for _, id in ipairs(MC.MERC_ORDER) do
        if MC.Mercs[id].role == self.collectionRole then list[#list + 1] = id end
    end
    return list
end

function Module:TurnCollectionPage(dir)
    local pages = math.max(1, math.ceil(#self:CollectionMercs() / 6))
    local page = self.collectionPage + dir
    if page < 1 or page > pages then
        -- Past the last page of a role the book turns to the next role.
        local index = 1
        for i, role in ipairs(ROLES) do
            if role == self.collectionRole then index = i end
        end
        self.collectionRole = ROLES[(index - 1 + dir) % #ROLES + 1]
        self.collectionPage = dir > 0 and 1 or math.max(1, math.ceil(#self:CollectionMercs() / 6))
    else
        self.collectionPage = page
    end
    self:RefreshCollection()
end

function Module:CollectionClicked(id)
    if not id then return end
    local store = self:Store()
    local entry = store.mercs[id]
    if self.partySlot and entry and entry.owned then
        if Bounty.SetPartySlot(store, self.partySlot, id) then MC.Sound("select") end
        self.partySlot = nil
        self:RefreshCollection()
        return
    end
    self.mercShown = id
    self:ShowView("merc")
end

function Module:RefreshCollection()
    local store = self:Store()
    local view = self.views.collection
    self:SetScene(nil)
    local locked = store.run ~= nil
    if locked then self.partySlot = nil end
    -- A "!" where a mercenary can be recruited or ranked up.
    local improve = {}
    for _, id in ipairs(MC.MERC_ORDER) do
        if Bounty.CanImprove(store, id) then improve[MC.Mercs[id].role] = true end
    end
    for role, tab in pairs(view.tabs) do
        self:PaintRoleTab(tab)
        tab.marker:SetShown(improve[role] == true)
    end
    view.pageTitle.text:SetText(Describe.RoleName(self.collectionRole))
    local inParty = {}
    for i, b in ipairs(view.slots) do
        local id = store.party[i]
        if id then inParty[id] = true end
        b.role:SetTexture(id and MC.RoleTex("role_", MC.Mercs[id].role) or nil)
        b.name:SetText(id and Describe.MercName(id) or "")
        b.level.text:SetText(id and store.mercs[id].level or "")
        Kit.SetSelected(b, self.partySlot == i)
    end
    view.hint:SetText(locked and L.MC_PARTY_LOCKED or (self.partySlot and L.MC_PARTY_PICK or L.MC_PARTY_HINT))
    local list = self:CollectionMercs()
    local pages = math.max(1, math.ceil(#list / 6))
    self.collectionPage = math.min(self.collectionPage, pages)
    view.pageNumber:SetText(L.MC_PAGE:format(self.collectionPage))
    for i, card in ipairs(view.cards) do
        local id = list[(self.collectionPage - 1) * 6 + i]
        card:SetShown(id ~= nil)
        card.marker:SetShown(id ~= nil and Bounty.CanImprove(store, id))
        if id then
            local unit = MC.PreviewUnit(store, id)
            local extra = CardExtra(store, id)
            extra.member = inParty[id] or false
            card:SetMerc(unit, extra)
            Kit.SetSelected(card, (self.partySlot ~= nil and store.mercs[id] and store.mercs[id].owned) and true or false)
        end
    end
end

-- A mercenary's page -------------------------------------------------------------------------------

function Module:BuildMercView()
    local view = self:AddView("merc", CreateFrame("Frame", nil, self.container))
    local wood = Kit.Wood(view, W, H, true)
    wood:SetPoint("TOPLEFT")
    view.card = Kit.MercCard(view)
    Kit.SetBaseScale(view.card, 1.35)
    Kit.Place(view.card, 128, 196)
    Kit.NoHover(view.card)
    view.recruit = Kit.Button(view, 200, 32, nil, function()
        local store = self:Store()
        if Bounty.Recruit(store, self.mercShown) then
            PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
            self:CheckLevels()
            self:RefreshMercView()
        end
    end, "green")
    Kit.Place(view.recruit, 128, 440)
    view.levelText = Widgets.Text(view, 12, "gold")
    view.levelText:SetPoint("TOP", view, "TOPLEFT", 128, -470)

    local sheet = CreateFrame("Frame", nil, view)
    sheet:SetPoint("TOPLEFT", 252, -14)
    sheet:SetPoint("BOTTOMRIGHT", -12, 46)
    Kit.Parchment(sheet)
    view.sheet = sheet
    local abilities = Kit.Plaque(sheet, 220, "MC_ABILITIES", 16)
    abilities:SetPoint("TOP", 0, 4)
    view.cards, view.ups = {}, {}
    for i = 1, 3 do
        local x = 104 + (i - 1) * 182
        local card = Kit.AbilityCard(sheet)
        Kit.SetBaseScale(card, 1.18)
        Kit.Place(card, x, 168, sheet)
        card:HookScript("OnEnter", function(c)
            if not c.abilityId then return end
            local unit = MC.PreviewUnit(self:Store(), self.mercShown)
            GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
            GameTooltip:SetText(Describe.AbilityName(c.abilityId), 1, 0.82, 0)
            GameTooltip:AddLine(Describe.AbilityStats(c.abilityId, unit, i), 0.7, 0.7, 0.7)
            GameTooltip:AddLine(Describe.Ability(c.abilityId, unit, i), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        card:HookScript("OnLeave", GameTooltip_Hide)
        view.cards[i] = card
        local up = Kit.Button(sheet, 130, 28, nil, function()
            if Bounty.RankUp(self:Store(), self.mercShown, i) then
                PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
                self:CheckLevels()
                self:RefreshMercView()
            end
        end, "green")
        Kit.Place(up, x, 292, sheet)
        -- Rank IV and V also need a dungeon (V: the raid) cleared with this mercenary: the tooltip names it.
        up:HookScript("OnEnter", function(b)
            local entry = self:Store().mercs[self.mercShown]
            local rank = entry and (entry.ranks[i] or 1) + 1
            local dungeon = rank and Bounty.RankNeeds(self.mercShown, rank)
            if not dungeon then return end
            local done = entry.dungeons and entry.dungeons[dungeon]
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetText(L.MC_RANK_UP:format(ROMAN[rank], Bounty.RANK_COST[rank]), 1, 0.82, 0)
            GameTooltip:AddLine(L.MC_RANK4_NEEDS:format(Describe.ZoneName(dungeon), Describe.MercName(self.mercShown)),
                done and 0.3 or 1, done and 1 or 0.3, done and 0.3 or 0.3, true)
            GameTooltip:Show()
        end)
        up:HookScript("OnLeave", GameTooltip_Hide)
        view.ups[i] = up
    end

    local gearTitle = Kit.Plaque(sheet, 220, "MC_EQUIPMENT", 16)
    gearTitle:SetPoint("TOP", 0, -314)
    view.gear = {}
    for i = 1, 3 do
        local b = Kit.Medallion(sheet, 64, true)
        b:SetScript("OnClick", function()
            if Bounty.SetGear(self:Store(), self.mercShown, i) then
                MC.Sound("select")
                self:RefreshMercView()
            end
        end)
        b:HookScript("OnEnter", function() self:GearTooltip(b, self.mercShown, i) end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        Kit.Hover(b, { grow = 1.1 })
        Kit.Place(b, 104 + (i - 1) * 182, 400, sheet)
        b.name = Kit.Ink(b, 10, INK)
        b.name:SetPoint("TOP", b, "BOTTOM", 0, -2)
        b.name:SetWidth(160)
        view.gear[i] = b
    end
    view.gearDesc = Kit.Ink(sheet, 11, INK)
    view.gearDesc:SetPoint("BOTTOM", 0, 14)
    view.gearDesc:SetWidth(520)

    local done = Kit.Button(view, 140, 30, "MC_DONE", function() self:ShowView("collection") end, "red")
    Kit.Place(done, 86, H - 20)
    self:BuildMercItems(view)
    view.refresh = function() self:RefreshMercView() end
end

function Module:RefreshMercView()
    local store = self:Store()
    local view = self.views.merc
    local id = self.mercShown
    if not id then return end
    self:SetScene(nil)
    local def = MC.Mercs[id]
    local entry = store.mercs[id] or Bounty.NewEntry(false)
    local unit = MC.PreviewUnit(store, id)
    view.card:SetMerc(unit, CardExtra(store, id))
    view.recruit:SetShown(not entry.owned)
    view.recruit:SetEnabled(Bounty.CanRecruit(store, id))
    view.recruit:SetText(L.MC_RECRUIT_COST:format(Bounty.RECRUIT_COST))
    if entry.level < MC.MAX_LEVEL then
        view.levelText:SetText(L.MC_XP:format(ns.FormatNumber(entry.xp), ns.FormatNumber(Bounty.XPNeeded(entry.level))))
    else
        view.levelText:SetText(L.MC_MAX_LEVEL)
    end
    for i, card in ipairs(view.cards) do
        local unlocked = entry.level >= MC.ABILITY_LEVELS[i]
        card:SetAbility(def.abilities[i], unit, i, nil, def.role)
        card:SetLocked(not unlocked and MC.ABILITY_LEVELS[i] or nil)
        local cost = Bounty.RankCost(entry, i)
        view.ups[i]:SetShown(entry.owned and cost ~= nil)
        if cost then view.ups[i]:SetText(L.MC_RANK_UP:format(ROMAN[entry.ranks[i] + 1], cost)) end
        view.ups[i]:SetEnabled(Bounty.CanRankUp(store, id, i))
    end
    for i, b in ipairs(view.gear) do
        b.icon:SetTexture(def.gear[i].icon)
        b.icon:SetDesaturated(not entry.gears[i])
        b.icon:SetAlpha(entry.gears[i] and 1 or 0.5)
        b.name:SetText(L["MC_G_" .. id .. "_" .. i])
        Kit.SetSelected(b, entry.gear == i)
    end
    local gear = entry.gear or 1
    view.gearDesc:SetText(Describe.Mods(def.gear[gear].mods, def.abilities))
    if self.itemSelMerc ~= id then
        self.itemSelMerc, self.itemSel, self.itemPicking, self.itemSure = id, nil, false, false
    end
    self:RefreshMercItems()
    view.sheet:SetShown(not view.itemSheet:IsShown())
end

-- Where a piece of equipment drops, for the tooltip of a locked one.
function Module:GearSource(mercId, slot)
    local key = slot == 2 and "normal" or "heroic"
    for _, zid in ipairs(MC.ZONE_ORDER) do
        if MC.Zones[zid].gear[key] == mercId then return zid, key end
    end
end

function Module:GearTooltip(owner, mercId, slot)
    local store = self:Store()
    local def, entry = MC.Mercs[mercId], store.mercs[mercId] or Bounty.NewEntry(false)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["MC_G_" .. mercId .. "_" .. slot], 1, 0.82, 0)
    GameTooltip:AddLine(Describe.Mods(def.gear[slot].mods, def.abilities), 1, 1, 1, true)
    if not entry.gears[slot] then
        local zid, key = self:GearSource(mercId, slot)
        if zid then
            GameTooltip:AddLine(L.MC_GEAR_FROM:format(L["MC_E_" .. MC.Zones[zid].boss], Describe.ZoneName(zid),
                key == "heroic" and L.MC_HEROIC or L.MC_NORMAL), 1, 0.4, 0.3, true)
        end
    end
    GameTooltip:Show()
end
