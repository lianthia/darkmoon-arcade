-- Loads the whole addon against a permissive WoW API mock and drives it through the UI:
-- every button gets clicked, rounds are played, a flight starts and lands.
-- Catches nil errors and typos in UI code; it does not verify rendering.

local frames, timers, now = {}, {}, 0
local cursorX, cursorY = 300, 300
local onTaxi = false
local isGhost = false
local chat = {}

local NUMBER_GETTERS = {
    GetLeft = 100, GetTop = 600, GetEffectiveScale = 1, GetScale = 1, GetFrameLevel = 1,
    GetWidth = 100, GetHeight = 100, GetAlpha = 1, GetStringWidth = 50, GetStringHeight = 12,
}

-- tools/check_client.py runs this script with ASSET_LOG set: every texture, atlas, model and sound the
-- addon asks for is recorded, to check them against a client.
local function Log(kind, value)
    if ASSET_LOG and value ~= nil and value ~= "" then ASSET_LOG[#ASSET_LOG + 1] = kind .. "	" .. tostring(value) end
end
local function LogTexture(_, value) Log("texture", value) end

local methods = {
    SetTexture = LogTexture,
    SetNormalTexture = LogTexture,
    SetPushedTexture = LogTexture,
    SetHighlightTexture = LogTexture,
    SetDisabledTexture = LogTexture,
    SetCheckedTexture = LogTexture,
    SetAtlas = function(_, name) Log("atlas", name) end,
    SetDisplayInfo = function(_, id) Log("display", id) end,
    SetModel = function(_, file) Log("model", file) end,
    SetModelByFileID = function(_, file) Log("model", file) end,
    GetParent = function(self) return rawget(self, "_parent") end,
    SetParent = function(self, parent) self._parent = parent end,
    SetSize = function(self, w, h) self._w, self._h = w, h end,
    SetWidth = function(self, w) self._w = w end,
    SetScale = function(self, scale) self._scale = scale end,
    SetScript = function(self, name, fn) self._scripts[name] = fn end,
    GetScript = function(self, name) return self._scripts[name] end,
    IsShown = function(self) return self._shown end,
    Show = function(self)
        if not self._shown then
            self._shown = true
            if self._scripts.OnShow then self._scripts.OnShow(self) end
        end
    end,
    Hide = function(self)
        if self._shown then
            self._shown = false
            if self._scripts.OnHide then self._scripts.OnHide(self) end
        end
    end,
    SetShown = function(self, shown)
        if shown then self:Show() else self:Hide() end
    end,
    IsMouseOver = function() return true end,
    GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
    GetCenter = function() return 500, 500 end,
    SetText = function(self, text) self._text = text end,
    SetChecked = function(self, v) self._checked = v end,
    GetChecked = function(self) return self._checked end,
    SetFont = function() return true end,
    SetupMenu = function(self, fn) self._menu = fn end,
}

local function Wrap(o)
    o._scripts = o._scripts or {}
    if o._shown == nil then o._shown = true end
    return setmetatable(o, {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            if NUMBER_GETTERS[k] then return function() return NUMBER_GETTERS[k] end end
            if k:match("^Create") then
                return function(self) return Wrap({ _parent = self }) end
            end
            return function() end
        end,
    })
end

UIParent = Wrap({})
Minimap = Wrap({})
GameTooltip = Wrap({})
function GameTooltip_Hide() end
function CreateFrame(_, name, parent)
    local f = Wrap({ _parent = parent })
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
function CreateFont() return Wrap({}) end

UISpecialFrames = {}
tinsert = table.insert
SlashCmdList = {}
SOUNDKIT = setmetatable({}, { __index = function() return 1 end })
function GetMinimapShape() return "ROUND" end
MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
function CreateSettingsListSectionHeaderInitializer() return {} end
local settingCallbacks, dropdownOptions = {}, {}
-- Like the client's secure delegate: a refused setting (taken name) hands back the previous result.
local registeredSettings, lastSettingResult = {}, nil
Settings = {
    VarType = { Boolean = "boolean", Number = "number", String = "string" },
    RegisterVerticalLayoutCategory = function()
        lastSettingResult = { GetID = function() return 1 end }
        return lastSettingResult, { AddInitializer = function() end }
    end,
    RegisterAddOnSetting = function(_, variable, key, tbl, varType, _, default)
        if registeredSettings[variable] then return lastSettingResult end
        registeredSettings[variable] = true
        if tbl[key] == nil then tbl[key] = default end
        lastSettingResult = { variable = variable, key = key, tbl = tbl, GetVariableType = function() return varType end }
        return lastSettingResult
    end,
    CreateCheckbox = function() end,
    CreateDropdown = function(_, setting, options) dropdownOptions[setting.variable] = { setting = setting, options = options } end,
    CreateControlTextContainer = function()
        local data = {}
        return { Add = function(_, value, label) data[#data + 1] = { value = value, label = label } end, GetData = function() return data end }
    end,
    CreateSliderOptions = function() return { SetLabelFormatter = function(_, _, fn) fn(1.15) end } end,
    CreateSlider = function() end,
    SetOnValueChangedCallback = function(variable, fn) settingCallbacks[variable] = fn end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}
LE_PARTY_CATEGORY_INSTANCE = 2
Enum = { UIMapType = { Continent = 2 } }
C_Timer = {
    After = function(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end,
    NewTicker = function(interval, fn)
        local ticker = { cancelled = false }
        local function Schedule()
            timers[#timers + 1] = { at = now + interval, fn = function()
                if ticker.cancelled then return end
                fn()
                Schedule()
            end }
        end
        Schedule()
        function ticker:Cancel() self.cancelled = true end
        return ticker
    end,
}
local playerX, playerY = 0.40, 0.70
C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function() return { GetXY = function() return playerX, playerY end } end,
    GetMapInfo = function(id) return { mapType = id == 13 and 2 or 3, parentMapID = 13 } end,
    GetWorldPosFromMapPos = function(_, v)
        return 0, { GetXY = function() return v.x * 20000, v.y * 30000 end }
    end,
}
function CreateVector2D(x, y) return { x = x, y = y } end
function GetLocale() return "deDE" end
-- SMOKE_RETAIL runs the addon as on retail (tests/smoke.py runs both).
function GetBuildInfo() return "1.60.1", "70205", "Oct 1 2026", SMOKE_RETAIL and 120105 or 16001 end
local knownTemplates = { SimplePanelTemplate = true, WowStyle1DropdownTemplate = true, TabSystemTemplate = true }
TabSystemMixin = { OnLoad = function() end }
TabSystemOwnerMixin = {
    OnLoad = function() end,
    SetTabSystem = function() end,
    AddNamedTab = function(self) rawset(self, "_tabs", (rawget(self, "_tabs") or 0) + 1); return rawget(self, "_tabs") end,
    SetTab = function() end,
}
function Mixin(target, source) for k, v in pairs(source) do rawset(target, k, v) end return target end
C_XMLUtil = { GetTemplateInfo = function(name) if knownTemplates[name] then return { type = "Frame" } end end }
function GetTime() return now end
function time() return 1760000000 + math.floor(now) end
date = os.date
function GetCursorPosition() return cursorX, cursorY end
function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
function InCombatLockdown() return false end
function UnitOnTaxi() return onTaxi end
function UnitIsGhost() return isGhost end
function IsInGroup() return true end
function IsInRaid() return false end
function IsInGuild() return true end
local addonMessages = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    SendAddonMessage = function(prefix, text, channel) addonMessages[#addonMessages + 1] = text end,
}
function Ambiguate(name) return (name:gsub("%-.*", "")) end
function UnitName() return "Berthold" end
function strsplit(sep, text)
    local parts = {}
    for part in (text .. sep):gmatch("(.-)" .. sep) do parts[#parts + 1] = part end
    return unpack(parts)
end
function SendChatMessage(msg, channel, _, target)
    chat[#chat + 1] = channel .. ": " .. msg .. (target and (" > " .. target) or "")
end
StaticPopupDialogs = {}
local popupText
-- Shows the dialog like Blizzard's StaticPopup and accepts it with whatever name was typed.
function StaticPopup_Show(which, _, _, data)
    local dialog = StaticPopupDialogs[which]
    local box = Wrap({})
    box.SetText = function(self, text) popupText = text end
    box.GetText = function() return popupText ~= "" and popupText or "Guildie" end
    local popup = Wrap({ editBox = box, data = data })
    box._parent = popup
    if dialog.OnShow then dialog.OnShow(popup) end
    if dialog.EditBoxOnEnterPressed then dialog.EditBoxOnEnterPressed(box) else dialog.OnAccept(popup, data) end
end
function UnitIsPlayer() return true end
function UnitIsUnit() return false end
function GetUnitName() return "Target-Realm" end
function PlaySound() end
function PlaySoundFile(file) Log("sound", file) end
function SetPortraitTextureFromCreatureDisplayID(_, id) Log("display", id) end
if ASSET_LOG then
    C_Texture = { GetAtlasInfo = function(name) Log("atlas", name); return { width = 64, height = 64 } end }
end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function hooksecurefunc(name, hook)
    local original = _G[name]
    _G[name] = function(...)
        original(...)
        hook(...)
    end
end
local printed = {}
print = function(msg) printed[#printed + 1] = msg end

-- Taxi API: node 1 is the current node, node 2 the destination via two hops.
function TakeTaxiNode() end
function NumTaxiNodes() return 2 end
function TaxiNodeGetType(i) return i == 1 and "CURRENT" or "REACHABLE" end
function TaxiNodeName(i) return i == 1 and "Goldhain" or "Sturmwind" end
function GetNumRoutes() return 2 end
function TaxiGetSrcX(_, hop) return 0.40 + hop * 0.01 end
function TaxiGetSrcY(_, hop) return 0.70 - hop * 0.02 end
function TaxiGetDestX(_, hop) return 0.41 + hop * 0.01 end
function TaxiGetDestY(_, hop) return 0.68 - hop * 0.02 end

local ns = {}
for _, file in ipairs(ADDON_FILES) do
    local fn = assert(loadstring(ADDON_SOURCES[file], "@" .. file))
    fn("DarkmoonArcade", ns)
end
ADDON_NS = ns

local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end

local function Tick(seconds)
    local steps = math.floor(seconds * 60)
    for _ = 1, steps do
        now = now + 1 / 60
        for i = #timers, 1, -1 do
            if timers[i] and timers[i].at <= now then
                local t = table.remove(timers, i)
                t.fn()
            end
        end
        for _, f in ipairs(frames) do
            if f._scripts.OnUpdate and f._shown then f._scripts.OnUpdate(f, 1 / 60) end
        end
    end
end

local function IsVisible(f)
    while f do
        if not rawget(f, "_shown") then return false end
        f = rawget(f, "_parent")
    end
    return true
end

local function ClickVisibleButtons(rnd)
    local clicked = 0
    for _, f in ipairs(frames) do
        if f._scripts.OnClick and IsVisible(f) and rnd(3) == 0 then
            f._scripts.OnClick(f, "LeftButton")
            clicked = clicked + 1
        end
    end
    return clicked
end

DarkmoonArcadeDB = nil
Fire("ADDON_LOADED", "DarkmoonArcade")
Fire("PLAYER_LOGIN")
assert(DarkmoonArcadeDB.flightGame == "murlocblast", "defaults")
-- The release copy steps aside while the dev copy is enabled (both would share one save).
assert(not ns.standingDown and not ns.DevCopyActive(), "no dev copy: the release copy runs")
C_AddOns = {
    GetAddOnEnableState = function(name) return name == "DarkmoonArcade_Dev" and 2 or 0 end,
    IsAddOnLoadable = function() return true end,
}
assert(ns.DevCopyActive(), "release copy sees the enabled dev copy")
C_AddOns.IsAddOnLoadable = function() return false end
assert(not ns.DevCopyActive(), "a dev copy that cannot load does not count")
C_AddOns.GetAddOnEnableState = function() return 0 end
C_AddOns.IsAddOnLoadable = function() return true end
assert(not ns.DevCopyActive(), "disabled dev copy does not count")
C_AddOns = nil

local Window, Arcade = ns.Window, ns.Arcade
assert(#Arcade.order == 9, "nine games registered")
assert(Arcade.order[1] == "mercenaries", "Mercenaries first")
assert(Arcade.order[2] == "bridgearchitect", "then the newest game")
assert(Arcade.order[3] == "spellbounce", "then the most popular game")
assert(Arcade.Featured().id == "bridgearchitect", "the newest game in the spotlight")

-- Every version of the news, in every language, has the texts of its rows; newest first.
local function NewsText(key, what)
    local text = ns.L[key]
    assert(type(text) == "string" and text ~= "" and not text:find("^NEWS_"), "news text " .. key .. " " .. what)
end
for _, language in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    ns.SetLanguage(language)
    for i, v in ipairs(ns.News.VERSIONS) do
        local newsKeys = {}
        for _, item in ipairs(v.items) do
            assert(item.key and not newsKeys[item.key], "news rows need distinct keys: " .. v.version)
            newsKeys[item.key] = true
            NewsText(ns.News.Key(v, item.key .. "_TITLE"), language)
            NewsText(ns.News.Key(v, item.key .. "_TEXT"), language)
        end
        if v.thanks then NewsText(ns.News.Key(v, "THANKS"), language) end
        if v.headline then NewsText(ns.News.Key(v, "HEADLINE"), language) end
    end
end
ns.SetLanguage(DarkmoonArcadeDB.language)
-- A player back from 1.3.1 missed 1.3.2 (and nothing older).
local missed = ns.News.Missed("v1.3.1")
assert(missed["1.3.2"] and not missed["1.3.1"] and not missed["1.3.0"], "missed versions")
assert(next(ns.News.Missed(nil)) == nil and next(ns.News.Missed("dev")) == nil, "nothing missed on a fresh install")
-- After login (a fresh install) the window opens on the news tab, once per version.
local News = ns.News
assert(not Window.frame._shown, "news wait for the loading screen")
Tick(4)
assert(Window.frame._shown and News.frame._shown and Window.tab == "news", "news tab after a fresh install")
assert(DarkmoonArcadeDB.newsSeen == ns.Version(), "the tab counts the news as seen")
Window.frame:Hide()
News:ShowIfNew()
assert(not Window.frame._shown, "news only once per version")

SlashCmdList.DARKMOONARCADE("")
assert(Window.frame._shown, "window should be shown")
-- The header: home, news and statistics; options sit at the navigation's foot.
for _, id in ipairs({ "home", "news", "stats" }) do
    assert(Window.tabButtons[id]._shown, id .. " tab")
end
local Nav = ns.Nav
assert(Window.page == "news", "the window opens on the page it showed last")
Window:OpenHub()
assert(Window.page == "discover" and Window.tab == "home" and Nav.wide, "the launcher opens on discover, navigation wide")
local registeredHighlights = 0
for _, id in ipairs(Nav.HIGHLIGHTED) do
    if Arcade.games[id] then registeredHighlights = registeredHighlights + 1 end
end
assert(#Nav.games == registeredHighlights, "the highlighted games in the navigation")
-- A game: the games tab stays active, the navigation shrinks to its icons and marks the game.
SlashCmdList.DARKMOONARCADE("mercenaries")
assert(Window.tab == "home" and not Nav.wide and Nav.width == ns.Arcade.NAV_COLLAPSED, "game: narrow navigation")
-- The mouse resting on it opens it (IsMouseOver is always true here) - unless the option keeps it narrow.
DarkmoonArcadeDB.navHover = false
Nav:OnUpdate(1)
assert(Nav.width == ns.Arcade.NAV_COLLAPSED, "navigation stays narrow with the option")
Nav.discover._scripts.OnEnter(Nav.discover)
Nav.discover._scripts.OnLeave(Nav.discover)
DarkmoonArcadeDB.navHover = true
Nav:OnUpdate(0.2)
Nav:OnUpdate(0.2)
assert(Nav.width > ns.Arcade.NAV_COLLAPSED, "navigation opens on mouseover by default")
Nav:SetWide(false)
assert(math.abs(Window.content._w * Window.content._scale - ns.Arcade.FULL_W) < 1, "Mercenaries fills the area")
assert(not Window.sidebar._shown and Window.frame._w == 1082, "no sidebar, the window keeps its size")
-- A minigame outside the highlighted ones gets its own entry while it is open; the window narrows.
SlashCmdList.DARKMOONARCADE("goblinslots")
assert(Nav.openExtra == Nav.extra.goblinslots and Nav.extra.goblinslots._shown, "the open game's own entry")
assert(Window.sidebar._shown and Window.frame._w < 1082 and Window.content._scale > 1, "minigame scaled, window narrower")
SlashCmdList.DARKMOONARCADE("darkmoondeck")
assert(Window.frame._w <= 1082 + 1e-6, "a wide minigame never makes the window wider than the launcher")
Nav.discover._scripts.OnClick(Nav.discover)
assert(Window.page == "discover" and not Window.activeGame and Nav.openExtra == nil, "back to discover")
Window.tabButtons.home._scripts.OnClick(Window.tabButtons.home)
assert(Window.hubPages.discover._shown and Window.tab == "home", "home tab shows discover")
Window.frame:Hide()
DarkmoonArcadeDB.newsSeen = "1.0.0"
News:ShowIfNew()
assert(Window.frame._shown and News.frame._shown, "news after an update")
Window.tabButtons.home._scripts.OnClick(Window.tabButtons.home)
assert(Window.hubPages.discover._shown and not News.frame._shown, "back to discover")
-- Discover: the spotlight game with the player's progress, the recently updated games below.
assert(Window.featured.id == "bridgearchitect", "Goblin Bridge Architect in the spotlight")
assert(Window.metrics[1].value._text ~= nil and Window.metrics[4].label._text ~= nil, "progress figures")
assert(Window.spotPlay.label._text == ns.L.HUB_PLAY_GAME:format(ns.L.GBA_NAME), "play the spotlight game")
local recent = ns.Arcade.RecentlyUpdated()
assert(#recent == #ns.Arcade.order - 1 and recent[1] ~= Window.featured, "explore: all but the spotlight game")
local shownCards = 0
for _, card in pairs(Window.cards) do
    if card._shown and card:GetParent() == Window.hubPages.discover then shownCards = shownCards + 1 end
end
assert(shownCards == math.min(5, #recent), "explore shows one row of cards")
-- Favorites: the star adds a game, a second click removes it; the page lists them.
local star
for _, b in ipairs(Window.stars) do
    if b.game.id == "spellbounce" then star = b end
end
DarkmoonArcadeDB.favorites = {}
star._scripts.OnClick(star)
assert(ns.Arcade.IsFavorite("spellbounce"), "the star marks a favorite")
Nav.favorites._scripts.OnClick(Nav.favorites)
assert(Window.page == "favorites" and Window.cards.spellbounce._shown and not Window.favoritesEmpty._shown, "favorites page")
star._scripts.OnClick(star)
assert(not ns.Arcade.IsFavorite("spellbounce") and Window.favoritesEmpty._shown, "a second click removes it")
Nav.all._scripts.OnClick(Nav.all)
for id, card in pairs(Window.cards) do assert(card._shown, "all games lists " .. id) end
-- The bell: gold while an achievement is new, plain once the list was opened.
DarkmoonArcadeDB.achievementsSeen = 0
DarkmoonArcadeDB.achievements.mb_first = DarkmoonArcadeDB.achievements.mb_first or 1
assert(ns.Bell:HasNew(), "a new achievement")
ns.Bell:Update()
assert(ns.Bell.button.badge._shown and ns.Bell.button.badge.text._text == tostring(ns.Bell:NewCount()), "the badge counts them")
ns.Bell.button._scripts.OnClick(ns.Bell.button)
assert(ns.Bell.panel._shown and not ns.Bell:HasNew(), "opened: seen")
assert(not ns.Bell.button.badge._shown, "no badge once seen")
assert(ns.Bell.rows[1]._shown, "the list shows it")
ns.Bell.catcher._scripts.OnClick(ns.Bell.catcher)
assert(not ns.Bell.panel._shown, "a click elsewhere closes it")
-- Flights can open the favorites or the last game played.
DarkmoonArcadeDB.flightGame = "favorites"
Window:OpenForFlight()
assert(Window.page == "favorites", "flights: favorites page")
DarkmoonArcadeDB.lastGame, DarkmoonArcadeDB.flightGame = "jewelsofuldum", "last"
Window:OpenForFlight()
assert(Window.activeGame and Window.activeGame.id == "jewelsofuldum", "flights: the last game played")
DarkmoonArcadeDB.flightGame = "murlocblast"
Window:OpenHub()
-- See-through while moving, but not under the mouse and not while standing.
DarkmoonArcadeDB.fadeMoving, DarkmoonArcadeDB.fadeAlpha = true, 0.3
Window.moving = true
local away = setmetatable({ IsMouseOver = function() return false end }, { __index = Window.frame })
assert(math.abs(Window:FadeTarget(away) - 0.3) < 1e-6, "fades while moving")
assert(Window:FadeTarget(Window.frame) == 1, "stays visible under the mouse")
Window.moving = false
assert(Window:FadeTarget(away) == 1, "fully visible when standing")
DarkmoonArcadeDB.fadeMoving = false
-- The news tab: the versions on the left, a returning player sees what was missed.
DarkmoonArcadeDB.newsSeen = "v1.3.1"
Window.tabButtons.news._scripts.OnClick(Window.tabButtons.news)
assert(News.frame._shown and News.selected == 1, "newest version first")
-- Back from 1.3.1: everything between was missed (the newest is the one being shown), 1.3.1 itself not.
local seenAt
for i, v in ipairs(ns.News.VERSIONS) do if v.version == "1.3.1" then seenAt = i end end
for i = 2, seenAt - 1 do assert(News.tabs[i].mark._shown, "missed versions are marked") end
assert(not News.tabs[seenAt].mark._shown, "the last seen version is not marked")
News.tabs[#ns.News.VERSIONS]._scripts.OnClick(News.tabs[#ns.News.VERSIONS])
assert(News.selected == #ns.News.VERSIONS, "a version on the left opens it")
-- The option keeps the tab from opening by itself; the check box on the tab is the same switch.
News.neverCheck._checked = true
News.neverCheck._scripts.OnClick(News.neverCheck)
assert(DarkmoonArcadeDB.newsNever, "never again from the tab")
Window.frame:Hide()
DarkmoonArcadeDB.newsSeen = "1.0.0"
News:ShowIfNew()
assert(not Window.frame._shown, "never show the news automatically")
DarkmoonArcadeDB.newsNever = false
SlashCmdList.DARKMOONARCADE("")
Window:OpenHub()

local results = { murloc = 0, flappy = 0, jewels = 0, slots = 0, spell = 0, deck = 0, clicks = 0, best = 0 }
local seed = 42
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n end

-- Flight start opens the configured game.
TakeTaxiNode(2)
onTaxi = true
Fire("PLAYER_CONTROL_LOST")
for _ = 1, 8 do
    playerX, playerY = playerX + 0.0015, playerY - 0.003
    Tick(0.5)
end
local _, remaining, _, isEstimate = ns.Flight:Status()
assert(isEstimate and remaining > 0, "live flight estimate")
assert(Window.activeGame and Window.activeGame.id == "murlocblast", "flight opens murloc blast")
assert(Window.flightText._text and Window.flightText._text:find("Sturmwind"), "flight text")
Window.activeGame:StartGame(1)

for step = 1, 900 do
    local game = Window.activeGame
    local state = game and game.game and game.game.state
    if game and game.id == "murlocblast" and state == "PLAYING" then
        cursorX, cursorY = 100 + rnd(432), 600 - rnd(380)
        Tick(0.05)
        game.field._scripts.OnMouseDown(game.field, "LeftButton")
        if rnd(5) == 0 then game.field._scripts.OnMouseDown(game.field, "RightButton") end
        Window.frame._scripts.OnKeyDown(Window.frame, "LEFT")
        Tick(0.1)
        Window.frame._scripts.OnKeyUp(Window.frame, "LEFT")
        Tick(0.5)
        results.murloc = results.murloc + 1
    elseif game and game.id == "goblinslots" and game.phase ~= "over" and state ~= "READY" and state ~= "OVER" then
        if game.phase == "idle" and state == "SPIN" then
            game.overlay:Hide()
            Window.frame._scripts.OnKeyDown(Window.frame, "SPACE")
        elseif game.phase == "offer" then
            game:Pick(game.game.offer[(step % 4) + 1])
        elseif game.phase == "rent" then
            game.overlay:Hide()
            game.phase = "idle"
            if step % 3 == 0 and #game.game.inventory > 0 then game.game:Remove(1) end
        end
        Tick(1.6)
        results.slots = results.slots + 1
    elseif game and game.id == "spellbounce" and state == "PLAYING" then
        cursorX, cursorY = 100 + rnd(432), 600 - rnd(400)
        Tick(0.05)
        if rnd(2) == 0 then
            game.field._scripts.OnMouseDown(game.field, "LeftButton")
        else
            Window.frame._scripts.OnKeyDown(Window.frame, "RIGHT")
            Tick(0.1)
            Window.frame._scripts.OnKeyUp(Window.frame, "RIGHT")
            Window.frame._scripts.OnKeyDown(Window.frame, "SPACE")
        end
        Tick(2.5)
        results.spell = results.spell + 1
    elseif game and game.id == "darkmoondeck" and state == "PLAYING" and game.busy <= 0 then
        local indexes = game.game:BestPlay()
        for _, i in ipairs(indexes) do game:ToggleCard(game.game.hand[i]) end
        if rnd(4) == 0 and game.game.discards > 0 then game:Discard() else Window.frame._scripts.OnKeyDown(Window.frame, "SPACE") end
        Tick(3)
        results.deck = results.deck + 1
    elseif game and game.id == "darkmoondeck" and state == "SHOP" and game.overlay.current == "shop" then
        game.game.gold = game.game.gold + 10
        game.shop.offers[1].buy._scripts.OnClick(game.shop.offers[1].buy)
        game:NextRound()
        Tick(0.5)
    elseif game and game.id == "jewelsofuldum" and state == "PLAYING" then
        local move = game.game:FindMove()
        if move then game:TrySwap(move[1], move[2], move[3], move[4]) end
        game.gemLayer._scripts.OnMouseDown(game.gemLayer, "LeftButton")
        Tick(1.2)
        results.jewels = results.jewels + 1
    elseif game and game.id == "flappygriffin" and (state == "PLAYING" or (state == "READY" and not game.overlay.current)) then
        if rnd(3) == 0 then game.container._scripts.OnMouseDown(game.container, "LeftButton") end
        if rnd(4) == 0 then Window.frame._scripts.OnKeyDown(Window.frame, "SPACE") end
        Tick(0.15)
        results.flappy = results.flappy + 1
        results.best = math.max(results.best, game.game.score)
    else
        Tick(1.2)
        results.clicks = results.clicks + ClickVisibleButtons(rnd)
        if not Window.frame._shown then SlashCmdList.DARKMOONARCADE("") end
    end
    -- Every game comes up at least once; random clicks (the header's tabs too) may leave it early.
    if step % 75 == 0 then
        local ids = { "murlocblast", "flappygriffin", "jewelsofuldum", "goblinslots", "spellbounce", "darkmoondeck", "mercenaries" }
        SlashCmdList.DARKMOONARCADE(ids[(step / 75) % 7 + 1])
        if Window.activeGame and Window.activeGame.id == "darkmoondeck" then Window.activeGame:NewRun() end
        if Window.activeGame and Window.activeGame.id == "flappygriffin" then Window.activeGame:NewRun() end
        if Window.activeGame and Window.activeGame.id == "murlocblast" then Window.activeGame:StartGame(1) end
        if Window.activeGame and Window.activeGame.id == "spellbounce" then Window.activeGame:StartGame(1) end
        if Window.activeGame and Window.activeGame.id == "goblinslots" then Window.activeGame:NewGame() end
        if Window.activeGame and Window.activeGame.id == "jewelsofuldum" then Window.activeGame:NewGame() end
    end
    if rnd(60) == 0 then Window.frame._scripts.OnKeyDown(Window.frame, "P") end
end
assert(results.murloc > 0 and results.flappy > 0 and results.jewels > 0 and results.slots > 0 and results.spell > 0 and results.deck > 0,
    ("all games were played: %d %d %d %d %d %d"):format(results.murloc, results.flappy, results.jewels, results.slots, results.spell, results.deck))

-- Lantern Leap: jump, a few lanterns, a bonus, out; the theme by date and by choice.
do
    SlashCmdList.DARKMOONARCADE("lanternleap")
    local ll = Window.activeGame
    -- Random clicks earlier may have left it on another page.
    ll:ResetRun()
    ll.overlay:Show("menu")
    assert(ll and ll.id == "lanternleap" and ll.overlay.current == "menu", "lantern leap: the menu")
    local settings = ns.Arcade.Settings(ll)
    settings.theme = "winter"
    ll:ApplyTheme()
    assert(ll.themeKey == "winter", "lantern leap: winter veil theme")
    ll:NewRun()
    local g = ll.game
    Window.frame._scripts.OnKeyDown(Window.frame, "SPACE")
    assert(g.state == "PLAYING", "lantern leap: jumped")
    for i = 1, 25 do
        local l = g.lanterns[1]
        if i == 22 then l.kind = "bonus" end
        g.x, g.y, g.vy = l.x, l.y, -10
        Tick(1 / 60)
    end
    assert(g.count >= 25 and g.bonuses >= 1, "lantern leap: lanterns and a bonus " .. g.count)
    assert(ns.Achievements.IsDone("ll_first") and ns.Achievements.IsDone("ll_bonus") and ns.Achievements.IsDone("ll_winterveil"),
        "lantern leap: achievements")
    -- Steering with the keys, then the mouse; pause and resume.
    Window.frame._scripts.OnKeyDown(Window.frame, "D")
    Tick(0.2)
    Window.frame._scripts.OnKeyUp(Window.frame, "D")
    Window.frame._scripts.OnKeyDown(Window.frame, "P")
    assert(g.state == "PAUSED" and ll.overlay.current == "pause", "lantern leap: paused")
    Window.frame._scripts.OnKeyDown(Window.frame, "P")
    assert(g.state == "PLAYING", "lantern leap: resumed")
    -- Nothing left to catch: the run ends and the result shows.
    for _, l in ipairs(g.lanterns) do l.baseX, l.x, l.sway = -500, -500, 0 end
    g.lanterns = {}
    g.topY = 1e9
    Tick(8)
    assert(g.state == "OVER" and ll.overlay.current == "over", "lantern leap: game over page")
    assert(ns.Scores.Best("lanternleap", "default") == g.score and settings.bestHeight > 0, "lantern leap: score and height kept")
    local sidebar = ll:Sidebar()
    assert(sidebar.score == g.score and sidebar.info:find("m"), "lantern leap: sidebar")
    -- Theme: automatic follows the calendar.
    settings.theme = "auto"
    assert(ll.IsWinterVeil({ month = 12, day = 1 }) and ll.IsWinterVeil({ month = 1, day = 6 }) and not ll.IsWinterVeil({ month = 1, day = 7 })
        and not ll.IsWinterVeil({ month = 11, day = 30 }), "lantern leap: winter veil dates")
    assert(ns.Nav.HIGHLIGHTED[4] == "lanternleap" and ns.Arcade.order[4] == "lanternleap", "lantern leap in darkmoon deck's place")
    local discover = ns.Arcade.RecentlyUpdated()
    local shown = {}
    for i = 1, 5 do shown[discover[i].id] = true end
    assert(shown.lanternleap and not shown.darkmoondeck, "lantern leap among the games to discover, darkmoon deck not")
    ll:ApplyTheme()
    assert(ll.themeKey == (ll.IsWinterVeil() and "winter" or "moon"), "lantern leap: automatic theme")
    ll:ShowHelp()
    assert(ll.overlay.current == "help", "lantern leap: help")
    ns.Widgets.BackFromSubPage(ll)
    ll:ShowAchievements()
    assert(ll.overlay.current == "achievements", "lantern leap: achievements page")
    ns.Widgets.BackFromSubPage(ll)
    assert(#ll:StatLines() == 2 and #ll:Options() == 1, "lantern leap: stats and options")
end

-- Darkmoon Deck: win an attraction, shop, then run out of plays.
SlashCmdList.DARKMOONARCADE("darkmoondeck")
local deck = Window.activeGame
deck:NewRun()
deck.game.goal = 1
deck:ToggleCard(deck.game.hand[1])
deck:Play()
Tick(4)
assert(deck.overlay.current == "shop", "shop after a won attraction")
deck.game.gold = 50
deck.shop.offers[1].buy._scripts.OnClick(deck.shop.offers[1].buy)
assert(#deck.game.trinkets == 1, "bought a Darkmoon card")
deck.shop.slots[1].sell._scripts.OnClick(deck.shop.slots[1].sell)
deck:NextRound()
deck.game.goal = 10 ^ 9
for _ = 1, 8 do
    if deck.game.state ~= "PLAYING" then break end
    deck:ToggleCard(deck.game.hand[1])
    deck:Play()
    Tick(4)
end
assert(deck.overlay.current == "over", "game over page: " .. tostring(deck.overlay.current))

-- Mercenaries: the camp, the collection, then a whole bounty fought through the board.
SlashCmdList.DARKMOONARCADE("mercenaries")
local mc = Window.activeGame
-- Which spell effects the battles play.
local fxPlayed = {}
local playFx = mc.PlayFx
mc.PlayFx = function(self, id, ...)
    fxPlayed[id] = true
    return playFx(self, id, ...)
end
local MC = ns.Mercenaries
local store = mc:Store()
if store.run then mc:AbandonRun(); mc.resultClose._scripts.OnClick(mc.resultClose) end
assert(mc.view == "camp", "mercenaries open in the camp: " .. tostring(mc.view))
mc:ShowView("collection")
local collection = mc.views.collection
collection.next._scripts.OnClick(collection.next)
collection.prev._scripts.OnClick(collection.prev)
collection.tabs.caster._scripts.OnClick(collection.tabs.caster)
store.mercs.jaina = store.mercs.jaina or MC.Bounty.NewEntry(false)
store.mercs.jaina.coins = 200
mc:CollectionClicked("jaina")
assert(mc.view == "merc", "mercenary page")
local mercView = mc.views.merc
mercView.recruit._scripts.OnClick(mercView.recruit)
assert(store.mercs.jaina.owned, "jaina recruited")
mercView.ups[1]._scripts.OnClick(mercView.ups[1])
mercView.gear[1]._scripts.OnClick(mercView.gear[1])
mc:GearTooltip(mercView.gear[3], "jaina", 3)
mc:ShowView("collection")
collection.slots[1]._scripts.OnClick(collection.slots[1])
mc:CollectionClicked("jaina")
assert(store.party[1] == "jaina", "jaina joined the party")
mc:ShowView("camp")
-- Roadmap: the medallion in the camp opens the milestones; every coin can be chosen.
mc.views.camp.roadmap._scripts.OnClick(mc.views.camp.roadmap)
assert(mc.view == "roadmap", "roadmap from the camp")
for i, coin in ipairs(mc.roadmapNodes) do
    coin._scripts.OnClick(coin)
    assert(mc.roadmapSelection == i, "milestone " .. i .. " chosen")
end
for _, language in ipairs({ "enUS", "deDE", "frFR", "esES", "ruRU", "zhCN" }) do
    ns.SetLanguage(language)
    local keys = {}
    for i, stone in ipairs(ns.Mercenaries.ROADMAP) do
        assert(not keys[stone.key], "milestone key twice: " .. stone.key)
        keys[stone.key] = true
        assert(ns.L["MC_RM_" .. stone.key .. "_TITLE"], language .. " milestone title " .. stone.key)
        assert(ns.L["MC_RM_" .. stone.key .. "_TEXT"]:find("•"), language .. " milestone " .. stone.key)
    end
    -- Every task of every chain has its story and an objective with every name filled in.
    local probe = { mercs = store.mercs, zones = store.zones, quests = { v = 2 } }
    for cid, chain in pairs(ns.Mercenaries.QUEST_CHAINS) do
        for i, task in ipairs(chain.steps) do
            for _, part in ipairs({ "_TITLE", "_TEXT" }) do
                local key = "MC_Q_" .. cid .. "_" .. i .. part
                assert(ns.L[key] ~= key, language .. " " .. key)
            end
            probe.quests[cid] = { step = i, count = 0 }
            local objective = ns.Mercenaries.Quests.Objective(probe, cid)
            assert(objective ~= "" and not objective:find("MC_"), language .. " objective " .. cid .. " " .. i .. ": " .. objective)
            if task.unlock then
                assert(ns.L["MC_QUEST_UNLOCK_" .. task.unlock] ~= "MC_QUEST_UNLOCK_" .. task.unlock, language .. " unlock " .. task.unlock)
            end
        end
    end
end
ns.SetLanguage(DarkmoonArcadeDB.language)
-- Effect gallery (dev copy only): builds, plays every effect, keeps tuning and ratings.
for _, e in ipairs(ns.Mercenaries.FX_LIST) do
    assert(not e.impact or ns.Mercenaries.FX[e.impact], "effect " .. e.id .. " has an unknown impact")
end
mc:BuildFxGallery()
mc:OpenFxGallery()
assert(mc.view == "fxgallery", "effect gallery shown")
for _ = 1, #ns.Mercenaries.FX_LIST do
    mc:StepFx(1)
    for _ = 1, 40 do mc:OnUpdate(0.05) end
end
mc:TuneFx({ "scale", "Scale", 1.15, "mul", 2 }, 1)
mc:TuneFxCamera(5)
for _, key in ipairs({ "fovAxis", "mirror", "pitchSign", "down", "loop" }) do mc:ToggleFxSetting(key) end
mc:RateFx("good")
local fxId = ns.Mercenaries.FX_LIST[mc.fxIndex].id
local fxSaved = DarkmoonArcadeDB.fxGallery.v3[fxId]
assert(fxSaved.rating == "good" and fxSaved.scale > (ns.Mercenaries.FX[fxId].scale or 1), "effect tuning kept")
assert(DarkmoonArcadeDB.fxGallery.cam.ppy == 53 and DarkmoonArcadeDB.fxGallery.cam.mirror, "camera settings kept")
mc:ResetFx()
assert(fxSaved.scale == nil and fxSaved.rating == "good", "reset keeps the rating")
mc:Route()
mc:ShowView("camp")
mc.views.camp.travel._scripts.OnClick(mc.views.camp.travel)
assert(mc.view == "travel", "travel point")
local travel = mc.views.travel
travel.tabs.kal._scripts.OnClick(travel.tabs.kal)
travel.tabs.zephras._scripts.OnClick(travel.tabs.zephras)
for _, id in ipairs(store.party) do store.mercs[id].level = 14 end
travel.tabs.ek._scripts.OnClick(travel.tabs.ek)
travel.regions[1]._scripts.OnClick(travel.regions[1])
Tick(1)
travel.overview._scripts.OnClick(travel.overview)
Tick(1)
travel.regions[3]._scripts.OnClick(travel.regions[3])
Tick(1)
local elwynnPin
for _, pin in ipairs(travel.pins) do
    if pin.zone == "elwynn" then elwynnPin = pin end
end
elwynnPin._scripts.OnClick(elwynnPin)
Tick(1)
assert(mc.travelZone == "elwynn", "elwynn picked on the map")
travel.boss.heroic._scripts.OnClick(travel.boss.heroic)
travel.boss.normal._scripts.OnClick(travel.boss.normal)
travel.boss.choose._scripts.OnClick(travel.boss.choose)
assert(store.run and mc.view == "map", "bounty started on the map")
-- A guest from the recruit mystery rides along to the result page (not in the collection).
assert(MC.Bounty.AddGuest(store, store.run), "guest joined the party")
mc:RefreshMap()
local fights, autoTurns, autoBattle = 0, 0, nil
for _ = 1, 600 do
    local run = store.run
    if not run or mc.overlay.current == "result" then break end
    local current = mc.overlay.current
    if current == "treasure" then
        mc.treasureButtons[1]._scripts.OnClick(mc.treasureButtons[1])
    elseif current == "healer" then
        local b = mc.healerButtons[1]
        if b._shown then b._scripts.OnClick(b) else mc.healerSkip._scripts.OnClick(mc.healerSkip) end
    elseif current == "event" then
        mc.eventContinue._scripts.OnClick(mc.eventContinue)
    elseif current == "stranger" then
        mc.strangerButtons[1]._scripts.OnClick(mc.strangerButtons[1])
    elseif run.phase == "map" then
        local choice = MC.Bounty.Choices(run)[1]
        mc:SelectNode(choice.layer, choice.index, true)
        mc.travelButton._scripts.OnClick(mc.travelButton)
    elseif run.phase == "battle" then
        local b = run.battle
        if mc.autoBattle then
            -- "Play all turns" plays and sends in fresh mercenaries by itself.
            autoTurns = autoTurns + 1
        elseif b.phase == "deploy" or b.phase == "replace" then
            local token = mc.tokens[b.bench.ally[1]]
            token._scripts.OnClick(token, "LeftButton")
            token._scripts.OnEnter(token)
        elseif b.phase == "command" and not mc.playing then
            fights = fights + 1
            if fights == 1 then
                -- Double speed and the log from the header, both while the turn plays.
                mc.speedButton._scripts.OnClick(mc.speedButton)
                assert(ns.Arcade.Settings(mc).fast, "double speed on")
                mc.logButton._scripts.OnClick(mc.logButton)
                assert(mc.logPanel._shown, "battle log open")
            end
            if fights == 3 then
                -- "Play all turns" belongs to the dev copy only; as the dev copy, it plays the battle.
                assert(not MC.DEV and not mc.autoButton._shown, "play all turns hidden in the release copy")
                MC.DEV = true
                mc:RefreshBattle()
                assert(not mc.autoButton._shown, "play all turns needs the debug mode, too")
                DarkmoonArcadeDB.debugMode = true
                mc:RefreshBattle()
                assert(mc.autoButton._shown, "play all turns offered in the dev copy's debug mode")
                -- The sound switch in the header and the choice of battle sounds.
                mc.soundButton._scripts.OnClick(mc.soundButton)
                assert(DarkmoonArcadeDB.sound == false, "sounds muted from the battle")
                mc.soundButton._scripts.OnClick(mc.soundButton)
                assert(DarkmoonArcadeDB.sound == true, "sounds back on")
                assert(ns.Arcade.Settings(mc).sounds == "ingame" and MC.AbilitySound("cairne_1"), "in-game combat sounds by default")
                ns.Arcade.Settings(mc).sounds = "simple"
                assert(not MC.AbilitySound("cairne_1"), "simple sounds leave the ability sounds out")
                ns.Arcade.Settings(mc).sounds = "ingame"
                -- Colour-blind friendly roles: fighters turn gold, the board redraws at once.
                assert(not MC.RoleTex("role_", "fighter"):find("_cb"), "green fighters by default")
                ns.Arcade.Settings(mc).colorblind = true
                assert(MC.RoleTex("otoken_", "fighter"):find("_cb") and not MC.RoleTex("otoken_", "caster"):find("_cb"), "gold fighters")
                mc:RefreshShown()
                ns.Arcade.Settings(mc).colorblind = false
                mc:RefreshShown()
                mc.autoButton._scripts.OnClick(mc.autoButton)
                assert(mc.autoBattle, "automatic battle on")
                autoBattle = b
            elseif fights % 2 == 0 then
                -- Key R: orders for everyone and the turn starts.
                Window.frame._scripts.OnKeyDown(Window.frame, "R")
                assert(mc.playing, "play turn started the turn")
                if fights == 2 then
                    -- The tray turns into the turn's timeline; the first action lights up.
                    Tick(1.3)
                    assert(mc.timeline._shown and #mc.timelineList > 0, "timeline shown while the turn plays")
                    assert(mc.timelineCurrent >= 1, "timeline follows the actions")
                end
            else
                mc:PickAbility(1)
                local enemy = mc.tokens[b.board.enemy[1]]
                if enemy and mc.pending then
                    -- Aiming: the expected damage shows over the foe under the mouse.
                    enemy._scripts.OnEnter(enemy)
                    mc:UpdateAim()
                    assert(mc.preview._shown, "damage preview while aiming")
                    enemy._scripts.OnLeave(enemy)
                end
                if enemy then enemy._scripts.OnClick(enemy, "LeftButton") end
                Window.frame._scripts.OnKeyDown(Window.frame, "A")
                Window.frame._scripts.OnKeyDown(Window.frame, "SPACE")
            end
        end
        Tick(1.5)
    else
        Tick(0.5)
    end
end
assert(fights > 0, "mercenaries fought")
assert(autoTurns > 0, "a battle played by itself")
assert(next(fxPlayed), "battles play spell effects")
for school, set in pairs(MC.SCHOOL_FX) do
    for _, id in pairs(set) do
        assert(MC.FX[id] and not MC.FX[id].unused, school .. " uses a known, wanted effect: " .. id)
    end
end
for id in pairs(MC.Abilities) do assert(MC.AbilityFx(id), id .. " has its look") end
MC.DEV, DarkmoonArcadeDB.debugMode = false, false
assert(not mc.autoBattle or mc.autoBattleFor == autoBattle, "the next battle starts by hand")
assert(not mc.timeline._shown, "timeline gone after the turn")
for id in pairs(MC.Abilities) do
    assert(MC.ABILITY_SOUNDS[MC.AbilitySoundKey(id)], id .. " has a sound")
end
local logged = table.concat(mc.battleLogLines or {}, "\n")
assert(logged:find("|cff8cc8ff", 1, true) and logged:find("|cffff8c7a", 1, true), "battle log names both sides")
assert(logged:find("-%d"), "battle log lists damage")
mc.speedButton._scripts.OnClick(mc.speedButton)
mc.logButton._scripts.OnClick(mc.logButton)
assert(not ns.Arcade.Settings(mc).fast and not mc.logPanel._shown, "speed and log switched back")
if mc.overlay.current ~= "result" then
    local run = store.run
    local errs = DarkmoonArcadeDB.errors and table.concat((function() local t = {} for k, v in pairs(DarkmoonArcadeDB.errors) do t[#t + 1] = tostring(k) .. "=" .. tostring(type(v) == "table" and (v.message or v[1]) or v) end return t end)(), " | ") or "none"
    error(("bounty did not end: overlay %s, run %s, battle %s, playing %s, view %s, errors %s"):format(
        tostring(mc.overlay.current), tostring(run and run.phase), tostring(run and run.battle and run.battle.phase),
        tostring(mc.playing), tostring(mc.view), errs))
end
mc.resultClose._scripts.OnClick(mc.resultClose)
assert(not store.run and mc.view == "camp", "back in camp")

-- Never stuck (CurseForge report): a failing playback event is skipped, a stalled playback ends,
-- every fight can be abandoned, and a broken saved run goes back to the map.
do
    local printedBefore = #printed
    mc:StartBounty("elwynn", false)
    local first = MC.Bounty.Choices(store.run)[1]
    mc:Travel(first.layer, first.index)
    assert(store.run.phase == "battle" and mc.view == "battle", "stuck: in a fight")
    local b = store.run.battle
    while b.phase == "deploy" or b.phase == "replace" do MC.Combat.Deploy(b, b.bench.ally[1]) end
    mc:RefreshBattle()
    assert(mc.abandonButton._shown, "stuck: abandon bounty in the fight's header")
    -- One event throws: reported, skipped, the turn still ends.
    local playEvent, thrown = mc.PlayEvent, 0
    mc.PlayEvent = function(self, e)
        if thrown == 0 then thrown = 1; error("test: broken event") end
        return playEvent(self, e)
    end
    Window.frame._scripts.OnKeyDown(Window.frame, "R")
    assert(mc.playing, "stuck: turn started")
    for _ = 1, 40 do
        if not mc.playing then break end
        Tick(0.5)
    end
    mc.PlayEvent = playEvent
    assert(thrown == 1 and not mc.playing, "stuck: a failing event does not stop the turn")
    assert(DarkmoonArcadeDB.errors and DarkmoonArcadeDB.errors[1].message:find("broken event"), "stuck: the error is kept")
    -- A playback that does not move on (something keeps failing) ends after a few seconds.
    if b.phase == "command" then
        mc.playing, mc.queue, mc.queueIndex, mc.queueWait = true, { { t = "noop" } }, 0, 1e9
        mc.playStallIndex, mc.playStall = 0, 0
        Tick(9)
        assert(not mc.playing, "stuck: a stalled playback ends")
        assert(mc.readyButton._shown or mc.playButton._shown, "stuck: orders again after the stall")
    end
    -- Abandon from the fight, with the question first.
    mc.abandonButton._scripts.OnClick(mc.abandonButton)
    assert(mc.overlay.current == "confirm", "stuck: abandon asks first")
    mc:AbandonRun()
    assert(store.run.phase == "lost" and mc.overlay.current == "result" and not mc.playing, "stuck: fight abandoned")
    mc.resultClose._scripts.OnClick(mc.resultClose)
    assert(not store.run and mc.view == "camp", "stuck: back in camp")
    -- A saved run waiting for a treasure that does not exist (any more) goes back to the map.
    mc:StartBounty("elwynn", false)
    store.run.phase, store.run.offer = "treasure", { kind = "treasure", member = 1, options = { "no_such_treasure" } }
    mc:Enter()
    assert(store.run.phase == "map" and not store.run.offer and mc.view == "map", "stuck: broken offer repaired")
    store.run.phase, store.run.battle = "battle", { units = { x = { abilities = { { id = "no_such_ability", cd = 0 } } } }, board = {} }
    mc:Enter()
    assert(store.run.phase == "map" and not store.run.battle, "stuck: unreadable fight repaired")
    -- From the options: abandon the bounty, then reset Mercenaries (options stay).
    local defs = mc:Options()
    local abandonDef, resetDef
    for _, def in ipairs(defs) do
        if def.label == "MC_OPT_ABANDON" then abandonDef = def end
        if def.label == "MC_OPT_RESET" then resetDef = def end
    end
    assert(abandonDef.enabled(), "stuck: abandon offered while a bounty runs")
    local refreshed = false
    abandonDef.onClick(function() refreshed = true end)
    assert(refreshed and store.run.phase == "lost", "stuck: abandoned from the options")
    mc.resultClose._scripts.OnClick(mc.resultClose)
    assert(not abandonDef.enabled(), "stuck: nothing to abandon without a bounty")
    local function DeepCopy(t)
        if type(t) ~= "table" then return t end
        local c = {}
        for k, v in pairs(t) do c[k] = DeepCopy(v) end
        return c
    end
    local saved = DeepCopy(ns.Arcade.Settings(mc))
    MC.Bounty.Entry(store, MC.STARTERS[1]).level = 7
    ns.Arcade.Settings(mc).effects = false
    resetDef.onClick(function() end)
    store = mc:Store()
    assert(MC.Bounty.Entry(store, MC.STARTERS[1]).level == 1, "stuck: progress reset")
    assert(ns.Arcade.Settings(mc).effects == false, "stuck: options kept after the reset")
    DarkmoonArcadeDB.games.mercenaries = saved
    store = mc:Store()
    mc:Route()
    -- The test's own error is not one of the addon's.
    DarkmoonArcadeDB.errors = nil
    for i = #printed, printedBefore + 1, -1 do table.remove(printed, i) end
end
-- Winter Veil: the camp's decorations and tree only in season; the tree's page starts the bounty.
do
    local season = ns.IsWinterVeil
    ns.IsWinterVeil = function() return false end
    mc:Route()
    assert(mc.view == "camp" and not mc.seasonDeco._shown, "winter veil: no decorations out of season")
    ns.IsWinterVeil = function() return true end
    mc:RefreshCamp()
    assert(mc.seasonDeco._shown and mc.seasonSpot._shown, "winter veil: the festive camp and its tree")
    mc.seasonSpot._scripts.OnClick(mc.seasonSpot)
    assert(mc.overlay.current == "winterveil", "winter veil: the bounty's page")
    mc.seasonStart._scripts.OnClick(mc.seasonStart)
    assert(store.run and store.run.zone == "winterveil" and store.run.scale, "winter veil: the bounty started")
    assert(mc.view == "map", "winter veil: on its map")
    mc:Enter()
    assert(MC.Zones.winterveil.min == store.run.scale[1], "winter veil: levels kept on entering")
    mc:AbandonRun()
    mc.resultClose._scripts.OnClick(mc.resultClose)
    assert(not store.run and mc.view == "camp", "winter veil: back in camp")
    ns.IsWinterVeil = season
    mc:RefreshCamp()
end
-- Elwynn is cleared: Hogger fell. Achievements also come afterwards, from the saved progress.
assert(ns.Achievements.IsDone("mc_hogger"), "hogger achievement")
DarkmoonArcadeDB.achievements.mc_hogger = nil
mc:Enter()
assert(ns.Achievements.IsDone("mc_hogger"), "achievements granted for earlier progress")
-- The raid: Rend falls, the Warchief's Blessing shows, "Continue" leads on to the treasure.
do
    local saved = {}
    for _, id in ipairs(MC.MERC_ORDER) do
        local entry = MC.Bounty.Entry(store, id)
        saved[id] = { entry.owned, entry.level }
        entry.owned, entry.level = true, 60
    end
    store.unlocks = { ubrs_seal = true }
    local pending, recipes = store.pendingItems, store.recipes and MC.Combat.Copy(store.recipes)
    mc:StartBounty("ubrs", false)
    local run = store.run
    assert(run and run.zone == "ubrs", "raid started")
    for l, row in ipairs(run.map.layers) do
        if row[1].boss == "rend" then run.layer, run.index = l, 1 end
    end
    run.phase, run.battle = "battle", { phase = "won", turn = 5, units = {}, board = { ally = {}, enemy = {} }, bench = { ally = {}, enemy = {} } }
    mc:FinishBattle()
    assert(run.blessed and mc.overlay.current == "event", "the blessing shows: " .. tostring(mc.overlay.current))
    mc.eventContinue._scripts.OnClick(mc.eventContinue)
    assert(run.phase == "treasure" and mc.overlay.current == "treasure", "then the treasure: " .. tostring(mc.overlay.current))
    MC.Bounty.Abandon(store, run)
    store.run, store.unlocks = nil, nil
    store.pendingItems, store.recipes = pending, recipes
    mc.overlay:Hide()
    for id, v in pairs(saved) do store.mercs[id].owned, store.mercs[id].level = v[1], v[2] end
end
-- A run survives a reload of the view: start one and route back into it.
mc:StartBounty("dunmorogh", false)
mc:Route()
assert(mc.view == "map", "saved run resumes on the map")
mc.overlay:Show("confirm")
mc:AbandonRun()
mc.resultClose._scripts.OnClick(mc.resultClose)

-- Items (dev copy until the dungeons): a find asks who gets it, the mercenary page wears, enchants and
-- disenchants, the workshop shows the bag.
MC.DEV = true
local Bounty = MC.Bounty
local first, blade = store.party[1], 5191
Bounty.QueueItem(store, blade)
Bounty.QueueItem(store, blade)
mc:ShowView("camp")
assert(mc.overlay.current == "itemfound", "a find asks who gets it")
local takers = mc.itemFoundButtons
assert(takers[1]._shown and takers[1].merc == first, "the party may take it")
takers[1]._scripts.OnClick(takers[1])
assert(Bounty.OwnsItem(store.mercs[first], blade) and store.mercs[first].worn[1] == blade, "worn at once")
assert(mc.overlay.current == "itemfound", "the second find follows")
takers[1]._scripts.OnClick(takers[1])
assert(mc.overlay.current == "event" and next(store.materials), "a duplicate is disenchanted")
assert(not Bounty.PendingItem(store), "nothing waits")
mc.overlay:Hide()
Bounty.GiveItem(store, first, 5443)
Bounty.GiveItem(store, first, 5444)
for _, rid in ipairs(MC.RECIPE_ORDER) do Bounty.LearnRecipe(store, rid) end
for mid in pairs(MC.Materials) do store.materials[mid] = 50 end
mc.mercShown = first
mc:ShowView("merc")
local mv = mc.views.merc
assert(mv.tabItems._shown, "the items tab in the dev copy")
mv.tabItems._scripts.OnClick(mv.tabItems)
assert(mv.itemSheet._shown and not mv.sheet._shown, "the items sheet")
mv.bag[1]._scripts.OnClick(mv.bag[1])
assert(mv.detail._shown and mv.disenchant._shown and mv.wear._shown, "a bag item: wear or disenchant")
mv.wear._scripts.OnClick(mv.wear)
assert(store.mercs[first].worn[2] == 5444, "the cloak worn, the shield back in the bag")
mv.enchant._scripts.OnClick(mv.enchant)
assert(mv.pick._shown and mv.pickRows[1]._shown, "the formulas for a cloak")
mv.pickRows[1]._scripts.OnClick(mv.pickRows[1])
assert(MC.Recipes[Bounty.ItemEnchant(store.mercs[first], 5444)].target == "back", "a cloak formula")
mv.bag[1]._scripts.OnClick(mv.bag[1])
mv.disenchant._scripts.OnClick(mv.disenchant)
assert(Bounty.OwnsItem(store.mercs[first], 5443), "disenchanting asks first")
mv.disenchant._scripts.OnClick(mv.disenchant)
assert(not Bounty.OwnsItem(store.mercs[first], 5443), "disenchanted for good")
mc.overlay:Hide()
mv.tabAbilities._scripts.OnClick(mv.tabAbilities)
assert(mv.sheet._shown and not mv.itemSheet._shown, "back to the abilities")
mc:ShowView("workshop")
Tick(0.2)
mc:ShowView("camp")
-- The task board opens the tasks; Elwynn is cleared, so Bolvar's first task is ready to hand in.
local campView = mc.views.camp
assert(campView.achievements.marker._shown, "the board shows a task to hand in")
campView.achievements._scripts.OnClick(campView.achievements)
assert(mc.view == "quests", "the board opens the tasks")
local qv = mc.views.quests
for _, row in ipairs(qv.rows) do
    if row._shown and row.chain == "bolvar_defias" then row._scripts.OnClick(row) end
end
assert(mc.questShown == "bolvar_defias" and MC.Quests.IsReady(store, "bolvar_defias"), "Bolvar's task can be handed in")
local before = store.mercs.bolvar.coins
qv.turnIn._scripts.OnClick(qv.turnIn)
assert(store.mercs.bolvar.coins == before + MC.Quests.COINS[1], "coins for handing in")
mc:ShowView("camp")

-- The Deadmines (dev copy): the portal in Westfall, the adventure guide, then the whole dungeon with
-- "Play all turns", its loot waiting in the camp afterwards.
-- Debug mode offers to open the locked dungeon (for testing) and reveals its hidden boss, too.
DarkmoonArcadeDB.debugMode = true
mc.views.camp.travel._scripts.OnClick(mc.views.camp.travel)
mc.travelContinent, mc.travelRegion, mc.travelZone = "ek", 3, "deadmines"
mc:RefreshTravel(true)
assert(travel.boss.devUnlock._shown, "test unlock offered")
travel.boss.devUnlock._scripts.OnClick(travel.boss.devUnlock)
assert(MC.Dungeons.IsOpen(store, "deadmines") and MC.Quests.Unlocked(store, "deadmines_johnson"), "opened for testing")
assert(not travel.boss.devUnlock._shown, "nothing left to open")
DarkmoonArcadeDB.debugMode = false
mc.travelZone, mc.travelRegion = nil, nil
mc:ShowView("camp")
store.unlocks = { deadmines = true }
local levels = {}
for _, id in ipairs(store.party) do levels[id], store.mercs[id].level = store.mercs[id].level, MC.MAX_LEVEL end
mc.views.camp.travel._scripts.OnClick(mc.views.camp.travel)
travel.tabs.ek._scripts.OnClick(travel.tabs.ek)
travel.regions[3]._scripts.OnClick(travel.regions[3])
Tick(1)
local portal
for _, pin in ipairs(travel.pins) do
    if pin._shown and pin.zone == "deadmines" then portal = pin end
end
assert(portal, "the Deadmines' portal in Westfall")
portal._scripts.OnClick(portal)
assert(mc.travelZone == "deadmines" and travel.boss.guide._shown, "the dungeon with its adventure guide")
travel.boss.guide._scripts.OnClick(travel.boss.guide)
assert(mc.view == "journal", "the adventure guide")
local jv = mc.views.journal
jv.rows[2]._scripts.OnClick(jv.rows[2])
assert(jv.bossName._text == "???", "Miner Johnson hidden")
jv.rows[1]._scripts.OnClick(jv.rows[1])
assert(jv.loot[1]._shown, "Rhahk'Zor's loot")
mc:ShowView("travel")
mc.travelZone = "deadmines"
mc:RefreshBossPanel()
travel.boss.choose._scripts.OnClick(travel.boss.choose)
assert(store.run and store.run.dungeon == "deadmines" and mc.view == "map", "into the Deadmines")
DarkmoonArcadeDB.debugMode = true
local bossesDown = 0
for _ = 1, 2000 do
    local run = store.run
    if not run or mc.overlay.current == "result" then break end
    local current = mc.overlay.current
    if current == "treasure" then
        bossesDown = bossesDown + 1
        mc.treasureButtons[1]._scripts.OnClick(mc.treasureButtons[1])
    elseif current == "healer" then
        local b = mc.healerButtons[1]
        if b._shown then b._scripts.OnClick(b) else mc.healerSkip._scripts.OnClick(mc.healerSkip) end
    elseif current == "event" then
        mc.eventContinue._scripts.OnClick(mc.eventContinue)
    elseif run.phase == "map" then
        local choice = MC.Bounty.Choices(run)[1]
        mc:SelectNode(choice.layer, choice.index, true)
        mc.travelButton._scripts.OnClick(mc.travelButton)
    elseif run.phase == "battle" then
        local b = run.battle
        if not mc.autoBattle and (b.phase == "command" or b.phase == "deploy") and not mc.playing then
            mc:RefreshBattle()
            mc.autoButton._scripts.OnClick(mc.autoButton)
        end
        Tick(1.5)
    else
        Tick(0.5)
    end
end
assert(mc.overlay.current == "result", "the dungeon ends on the result page")
local dmRun = store.run
assert(dmRun.phase == "complete", "the Deadmines cleared at level 60")
assert(bossesDown >= 6, "a treasure after every boss but the last")
mc.resultClose._scripts.OnClick(mc.resultClose)
assert(not store.run, "back from the dungeon")
-- Its loot waits in the camp. The first find is disenchanted: after its materials, "Continue" brings
-- the next find at once. The others go to the first mercenary (owned ones turn into materials).
mc:ShowView("camp")
assert(mc.overlay.current == "itemfound", "the find page after the dungeon")
assert(mc.itemFoundButtons[1].desc._text ~= nil, "what the mercenary wears in that slot")
-- The waiting finds side by side: the last one is picked and given away first.
local finds = mc.overlay.pages.itemfound.loot
local last = math.min(#store.pendingItems, #finds)
local lastId = store.pendingItems[last]
finds[last]._scripts.OnMouseUp(finds[last])
assert(mc.foundIndex == last, "a find picked from the row")
local before = #store.pendingItems
local firstId = store.pendingItems[1]
mc.itemFoundButtons[2]._scripts.OnClick(mc.itemFoundButtons[2])
local left = store.pendingItems or {}
assert(#left == before - 1 and (before == 1 or left[1] == firstId), "the picked find went out, the first still waits")
assert(MC.Bounty.OwnsItem(store.mercs[mc.itemFoundButtons[2].merc], lastId), "the mercenary has it")
if mc.overlay.current == "event" then mc.eventContinue._scripts.OnClick(mc.eventContinue) end
local waiting = #store.pendingItems
mc.itemFoundAway._scripts.OnClick(mc.itemFoundAway)
assert(mc.overlay.current == "event", "the materials of the disenchanted find")
mc.eventContinue._scripts.OnClick(mc.eventContinue)
if waiting > 1 then assert(mc.overlay.current == "itemfound", "the next find follows at once") end
for _ = 1, 30 do
    if not MC.Bounty.PendingItem(store) then break end
    if mc.overlay.current == "event" then mc.eventContinue._scripts.OnClick(mc.eventContinue) end
    assert(mc.overlay.current == "itemfound", "every find asks in turn")
    mc.itemFoundButtons[1]._scripts.OnClick(mc.itemFoundButtons[1])
end
assert(not MC.Bounty.PendingItem(store), "every find handed out")
mc.overlay:Hide()
for id, level in pairs(levels) do store.mercs[id].level = level end
DarkmoonArcadeDB.debugMode = false
mc.autoBattle = nil
mc:ShowView("camp")
store.quests, store.unlocks, store.pendingItems = nil, nil, nil
store.zones.deadmines = nil
for _, id in ipairs(MC.MERC_ORDER) do
    if store.mercs[id] then store.mercs[id].items, store.mercs[id].worn, store.mercs[id].enchants = nil, nil, nil end
end
store.materials, store.recipes = nil, nil
MC.DEV = false

-- Spellbounce: play a whole map to its fireworks and continue on the next one.
SlashCmdList.DARKMOONARCADE("spellbounce")
local sb = Window.activeGame
sb:StartGame(1)
for _, peg in ipairs(sb.game.pegs) do
    if peg.kind == "target" then peg.lit = true end
end
sb.game.targetsHit = sb.game.targetsTotal - 1
local lastTarget
for _, peg in ipairs(sb.game.pegs) do
    if peg.kind == "target" and not lastTarget then lastTarget = peg; peg.lit = false end
end
sb.game:SetAim(math.atan2(lastTarget.y - 34, lastTarget.x - 216))
sb.game.balls = {}
sb.game:Shoot()
sb.game.balls[1].x, sb.game.balls[1].y, sb.game.balls[1].vx, sb.game.balls[1].vy = lastTarget.x, lastTarget.y - 20, 0, 50
Tick(12)
assert(sb.game.state == "CLEAR", "spellbounce map cleared: " .. sb.game.state)
Tick(4)
assert(sb.overlay.current == "clear", "clear page shown")
sb:NextMap()
assert(sb.game.level == 2 and sb.game.state == "PLAYING", "next map")

-- Talents: earn points, learn along the tree, unlearn, and the run uses them.
DarkmoonArcadeDB.stats.counters.spellbounce = DarkmoonArcadeDB.stats.counters.spellbounce or {}
DarkmoonArcadeDB.stats.counters.spellbounce.class_mage = 30
ns.Arcade.Settings(sb).class = "mage"
wipe(sb:TalentAlloc("mage"))
sb:ShowTalents("menu")
assert(sb.overlay.current == "talents", "talent page")
local order = { "focus", "focus", "focus", "focus", "focus", "well", "well", "well", "well", "well",
    "power1", "power1", "power1", "secondwind", "secondwind", "runes", "power2", "power2", "pockets", "pockets", "gilded" }
local buttons = sb.talentPage.tree.buttons
for _, id in ipairs(order) do buttons[id]._scripts.OnClick(buttons[id], "LeftButton") end
assert(sb:TalentAlloc("mage").gilded == 1, "capstone learned")
buttons.focus._scripts.OnClick(buttons.focus, "RightButton")
assert(sb:TalentAlloc("mage").focus == 5, "cannot unlearn below a deeper talent")
buttons.gilded._scripts.OnClick(buttons.gilded, "RightButton")
assert(not sb:TalentAlloc("mage").gilded, "capstone unlearned")
buttons.focus._scripts.OnEnter(buttons.focus)
ns.Arcade.Settings(sb).class = "mage"
sb:StartGame(1)
assert(sb.game.orbs == 12, "deep pockets applied: " .. sb.game.orbs)

-- A moving map: pegs travel and the guide follows them.
sb:StartGame(12)
assert(sb.game.moving, "map 12 moves")
Tick(1)
sb.overlay:Show("menu")
local settings = ns.Arcade.Settings(sb)
settings.reached = 13
sb.overlay:Refresh()
assert(sb:StartMap() >= 1 and sb:StartMap() <= 13, "start map in range")

-- Shared scores carry the addon name; whispers go to the target.
ns.Widgets.Share("WHISPER", "test")
ns.Widgets.Share("SAY", "test")
assert(chat[#chat - 1] == "WHISPER: [Darkmoon Arcade] test > Target-Realm", "whisper: " .. tostring(chat[#chat - 1]))
assert(chat[#chat] == "SAY: [Darkmoon Arcade] test", "prefix")

-- Jewels of Uldum: a special combo and a few Zen moves.
SlashCmdList.DARKMOONARCADE("jewelsofuldum")
local ju = Window.activeGame
ns.Arcade.Settings(ju).mode = "zen"
ju:NewGame()
ju.game.board[4][4] = { color = 1, special = "star" }
ju.game.board[4][5] = { color = 2, special = "power" }
ju:RebuildBoard()
ju:TrySwap(4, 4, 4, 5)
Tick(4)
for _ = 1, 5 do
    local move = ju.game:FindMove()
    ju:TrySwap(move[1], move[2], move[3], move[4])
    Tick(3)
end
assert(ju.game.state == "PLAYING", "zen keeps going")
-- Help: how to play, then the gems page with every kind of gem; back where help was opened.
ju:ShowHelp()
assert(ju.overlay.current == "help", "jewels help")
ju.overlay:Show("helpgems")
assert(ju.overlay.current == "helpgems", "jewels help: the gems page")
ns.Widgets.BackFromSubPage(ju)
assert(ju.overlay.current ~= "help" and ju.overlay.current ~= "helpgems", "jewels help: back")
ju.overlay:Hide()
ju.game.state = "PLAYING"
ns.Arcade.Settings(ju).mode = "classic"

-- Flappy Griffin as the Horde: desert scenery and the wind rider.
SlashCmdList.DARKMOONARCADE("flappygriffin")
ns.Arcade.Settings(Window.activeGame).faction = "horde"
Window.activeGame:ApplyTheme()
Window.activeGame:NewRun()
Window.activeGame.game:Flap()
Tick(1)
ns.Arcade.Settings(Window.activeGame).faction = "alliance"
Window.activeGame:ApplyTheme()

-- Landing pauses and records the flight.
SlashCmdList.DARKMOONARCADE("flappygriffin")
Window.activeGame:NewRun()
Window.activeGame.game:Flap()
onTaxi = false
Fire("PLAYER_CONTROL_GAINED")
Tick(1)
assert(Window.activeGame.game.state == "PAUSED", "landing should pause")
assert(DarkmoonArcadeDB.flights["Goldhain > Sturmwind"], "flight duration recorded")

-- Corpse runs: off by default; switched on, releasing opens the arcade and the resurrection closes it.
Window.frame:Hide()
assert(DarkmoonArcadeDB.corpseRun == false, "corpse runs: off by default")
isGhost = true
Fire("PLAYER_ALIVE")
Tick(1)
assert(not Window.frame._shown, "corpse runs: nothing opens while the option is off")
isGhost = false
Fire("PLAYER_UNGHOST")
Tick(1)
DarkmoonArcadeDB.corpseRun = true
isGhost = true
Fire("PLAYER_ALIVE")
Tick(1)
assert(Window.frame._shown and Window.activeGame and Window.activeGame.id == "murlocblast", "corpse run opens the flight game")
isGhost = false
Fire("PLAYER_UNGHOST")
Tick(1)
assert(not Window.frame._shown, "the resurrection closes it again")
-- A window the player had open stays open.
Window.frame:Show()
isGhost = true
Fire("PLAYER_ALIVE")
Tick(1)
isGhost = false
Fire("PLAYER_ALIVE")
Tick(1)
assert(Window.frame._shown, "an already open window stays open")
DarkmoonArcadeDB.corpseRun = false

-- Guild leaderboard: a guildmate's record arrives, our own bests were broadcast.
Tick(16)
Fire("CHAT_MSG_ADDON", "DMArcade", "S	flappygriffin	default	42", "GUILD", "Guildie-Realm")
Fire("CHAT_MSG_ADDON", "DMArcade", "R", "GUILD", "Guildie-Realm")
Tick(6)
assert(DarkmoonArcadeDB.guild.flappygriffin.default.Guildie.score == 42, "guild record stored")
assert(#addonMessages > 0, "bests broadcast")
assert(ns.Guild.Top("flappygriffin", "default", 5)[1].name == "Guildie", "guild top list")

-- Achievements unlock once and show a toast.
ns.Achievements.Unlock("fg_first")
ns.Achievements.Unlock("fg_first")
assert(ns.Achievements.IsDone("fg_first"), "achievement stored")
Tick(5)

-- In-window options: every check box toggles, every selector steps both ways.
Window:OpenOptions()
DarkmoonArcadeDB.scale = 1.1
for _, row in ipairs(ns.OptionsView.rows) do
    if row.check then
        row.check._checked = not row.check._checked
        row.check._scripts.OnClick(row.check)
    elseif row.cycler then
        ns.OptionsView:Step(row, 1)
        ns.OptionsView:Step(row, -1)
    end
end
assert(math.abs(DarkmoonArcadeDB.scale - 1.1) < 0.001, "scale stepped back")
-- More addons from us: the last page, the CurseForge link while the other addon is missing.
local morePage = #ns.OptionsView.panels
ns.OptionsView.navButtons[morePage]._scripts.OnClick(ns.OptionsView.navButtons[morePage])
local tile = ns.OptionsView.panels[morePage].tiles[1]
assert(tile and tile.link._shown, "more addons: link to Readycheck")
tile.link._scripts.OnClick(tile.link)
ns.OptionsView:SelectTab(1)
for _, row in ipairs(ns.OptionsView.rows) do
    if row.dropdown then
        local radios = {}
        row.dropdown._menu(row.dropdown, { CreateRadio = function(_, text, isSelected, select)
            radios[#radios + 1] = { isSelected = isSelected, select = select }
        end })
        assert(#radios > 1, "dropdown has choices")
        for _, radio in ipairs(radios) do radio.select(); assert(radio.isSelected(), "radio selected") end
    end
end
DarkmoonArcadeDB.language = "auto"
Window:ApplyLanguage()
Window:OpenHub()

-- Happy New Year: January 1 to 3, once per year; the dev window does not count.
do
    local NY, realDate = ns.NewYear, date
    local today
    date = function(fmt, t)
        if fmt == "*t" and not t then return today end
        return realDate(fmt, t)
    end
    DarkmoonArcadeDB.newYearShown = nil
    today = { year = 2026, month = 12, day = 31, hour = 23, min = 59 }
    NY:Check()
    assert(not (NY.frame and NY.frame._shown), "new year: not on New Year's Eve")
    NY:Show(true)
    assert(NY.frame._shown and DarkmoonArcadeDB.newYearShown == nil, "new year: the test window leaves the year unmarked")
    Tick(3)
    assert(#NY.rockets + #NY.sparks > 0, "new year: fireworks")
    NY.close._scripts.OnClick(NY.close)
    assert(not NY.frame._shown and #NY.sparks == 0, "new year: closed, fireworks cleared")
    today = { year = 2027, month = 1, day = 1, hour = 0, min = 5 }
    NY:Check()
    assert(NY.frame._shown and DarkmoonArcadeDB.newYearShown == 2027, "new year: shown on January 1")
    assert(NY.year._text == "2027" and NY.title._text == ns.L.NEWYEAR_TITLE, "new year: the year and the greeting")
    NY.frame:Hide()
    today = { year = 2027, month = 1, day = 2, hour = 12, min = 0 }
    NY:Check()
    assert(not NY.frame._shown, "new year: only once a year")
    today = { year = 2027, month = 1, day = 4, hour = 12, min = 0 }
    assert(not NY.Due(today), "new year: over after January 3")
    today = { year = 2028, month = 1, day = 3, hour = 22, min = 0 }
    NY:Check()
    assert(NY.frame._shown and DarkmoonArcadeDB.newYearShown == 2028, "new year: again next year")
    NY.frame:Hide()
    InCombatLockdown = function() return true end
    DarkmoonArcadeDB.newYearShown = nil
    NY:Check()
    assert(not NY.frame._shown, "new year: never in combat")
    InCombatLockdown = function() return false end
    date = realDate
    DarkmoonArcadeDB.newYearShown = nil
end

-- Statistics: play time, runs and flights were counted; every game has a block.
Window:OpenStats()
assert(ns.StatsView.view._shown, "statistics shown")
for i = 1, #ns.StatsView.entries do
    ns.StatsView.entries[i]._scripts.OnClick(ns.StatsView.entries[i])
    assert(ns.StatsView.selected == i and ns.StatsView.title._text, "statistics page " .. i)
end
assert(ns.OptionsView.version._text:find(ns.VersionNumber(), 1, true), "the version under the options")
-- A packaged copy carries the tag ("v1.4.0"): shown with exactly one "v".
local savedMeta, savedC = GetAddOnMetadata, C_AddOns
C_AddOns, GetAddOnMetadata = nil, function() return "v1.4.0" end
assert(ns.VersionLabel() == "v1.4.0" and ns.VersionNumber() == "1.4.0", "one v in the version")
C_AddOns, GetAddOnMetadata = savedC, savedMeta
assert(ns.Stats.TotalTime() > 0 and ns.Stats.TotalRuns() > 0, "play time and runs counted")
assert(DarkmoonArcadeDB.stats.flights >= 1, "flight with the arcade counted")
for _, id in ipairs(Arcade.order) do
    if Arcade.games[id].StatLines then assert(#Arcade.games[id]:StatLines() > 0, id .. " stat lines") end
end
Window:OpenHub()

-- Settings callbacks and dropdown contents.
for _, name in ipairs({ "DarkmoonArcade_language", "DarkmoonArcade_scale", "DarkmoonArcade_flightGame",
        "DarkmoonArcade_newsNever", "DarkmoonArcade_mercenaries_fast",
        "DarkmoonArcade_mercenaries_sounds", "DarkmoonArcade_mercenaries_colorblind",
        "DarkmoonArcade_flightTime" }) do
    assert(registeredSettings[name], name .. " registered")
end
assert(not registeredSettings.DarkmoonArcade_debugMode, "no debug mode in the release copy")
assert(ns.SafeCall("Settings again", ns.Settings.Register, ns.Settings), "taken setting names are skipped quietly")
for variable, entry in pairs(dropdownOptions) do
    local data = entry.options()
    assert(#data > 0, variable .. " options")
    for _, option in ipairs(data) do
        entry.setting.tbl[entry.setting.key] = option.value
        if settingCallbacks[variable] then settingCallbacks[variable](nil, nil, option.value) end
    end
end
for variable, fn in pairs(settingCallbacks) do fn(nil, nil, true) end
DarkmoonArcadeDB.language = "auto"
Window:ApplyLanguage()

-- Combat: the window stays only with the option; every key goes to the game then.
DarkmoonArcadeDB.stayInCombat = true
Window.frame:Show()
Fire("PLAYER_REGEN_DISABLED")
assert(Window.frame._shown, "the option keeps the window open in combat")
InCombatLockdown = function() return true end
Window.frame._scripts.OnKeyDown(Window.frame, "SPACE")
InCombatLockdown = function() return false end
DarkmoonArcadeDB.stayInCombat = false
Fire("PLAYER_REGEN_DISABLED")
assert(not Window.frame._shown, "combat should hide the window")
for _, cmd in ipairs({ "options", "minimap", "minimap", "fg anim 4", "fg facing 1.5", "fg nope", "reset", "help" }) do
    SlashCmdList.DARKMOONARCADE(cmd)
end
DarkmoonArcade_OnAddonCompartmentEnter(nil, Wrap({}))
DarkmoonArcade_OnAddonCompartmentClick(nil, "LeftButton")
_G.DarkmoonArcadeMinimapButton._scripts.OnEnter(_G.DarkmoonArcadeMinimapButton)
_G.DarkmoonArcadeMinimapButton._scripts.OnClick(_G.DarkmoonArcadeMinimapButton, "RightButton")
Tick(1)

-- Goblin Bridge Architect: build by dragging, test, win, lose, menus.
do
    local BA = ns.BridgeArchitect
    local P = BA.Physics
    local game = BA.Module
    assert(Arcade.games.bridgearchitect == game, "bridge: registered")
    Window.frame:Show()
    Window:OpenGame("bridgearchitect")
    assert(game.overlay.current == "menu", "bridge: start menu")
    game.overlay.pages.menu.refresh()
    game:StartLevel(1)
    assert(game.level and not game.overlay.current, "bridge: level started")
    -- Field pixels from the cursor: the mock field's top left is at (100, 600).
    local function At(x, y) cursorX, cursorY = x + 100, 600 - y end
    local function Drag(x1, y1, x2, y2)
        At(x1, y1)
        game:OnFieldDown("LeftButton")
        At(x2, y2)
        game:OnUpdate(0.02)
        game:OnFieldUp("LeftButton")
    end
    game.build = P.NewBuild(game.level)
    -- Random clicks earlier may have left the eraser on or another material chosen.
    game.erasing = false
    game:SetMaterial(game.level.materials[1])
    Drag(340, 300, 400, 300)
    assert(#game.build.beams == 1, "bridge: a beam by dragging")
    Drag(400, 300, 520, 300) -- too long: pulled back to 4 m
    assert(#game.build.beams == 2 and game.build.nodes[#game.build.nodes].x == 480, "bridge: long beam shortened")
    game:OnKey("Z")
    assert(#game.build.beams == 1, "bridge: undo")
    game:OnKey("2")
    assert(game.material == "wood", "bridge: material key")
    At(10, 10)
    game:OnFieldDown("LeftButton") -- no joint there: a hint
    At(370, 300)
    game:OnFieldDown("RightButton")
    assert(#game.build.beams == 0, "bridge: right click removes")
    game:Clear()
    -- A real truss, then a test that holds.
    local level = game.level
    local function B(x1, y1, x2, y2, mat)
        assert(P.AddBeam(game.build, level, P.NodeAt(game.build, x1, y1, 1), x2, y2, mat), "bridge: beam")
    end
    for x = 340, 520, 60 do B(x, 300, x + 60, 300, "road") end
    for x = 400, 520, 60 do B(x, 300, x, 260, "wood") end
    B(400, 260, 460, 260, "wood")
    B(460, 260, 520, 260, "wood")
    B(340, 300, 400, 260, "wood")
    B(580, 300, 520, 260, "wood")
    B(400, 260, 460, 300, "wood")
    B(520, 260, 460, 300, "wood")
    game:Changed()
    game:OnKey("SPACE")
    assert(game.sim, "bridge: test started")
    for _ = 1, 60 * 20 do
        game:OnUpdate(1 / 60)
        if game.resultShown then break end
    end
    assert(game.resultShown and game.result and game.result.won, "bridge: the truss holds")
    assert(game:Store().best.gorge, "bridge: best kept")
    assert(ns.Achievements.IsDone("gba_first"), "bridge: first contract achievement")
    assert(not ns.Achievements.IsDone("gba_ch1"), "bridge: chapter not done yet")
    game.resultPanel.next:GetScript("OnClick")(game.resultPanel.next)
    assert(game.level.index == 2 and not game.sim, "bridge: next contract")
    -- An empty bridge: the strider falls (or sticks) and the panel offers building again.
    game:StartTest()
    for _ = 1, 60 * 40 do
        game:OnUpdate(1 / 60)
        if game.resultShown then break end
    end
    assert(game.resultShown and not game.result.won, "bridge: lost without a bridge")
    game:OnKey("ESCAPE")
    assert(not game.sim, "bridge: back to building")
    for i = 1, #BA.LEVELS do
        game:StartLevel(i)
        game:OnUpdate(0.1)
        game:RefreshBars()
    end
    for _, b in ipairs(game.toolBar.mats) do
        b:GetScript("OnEnter")(b)
        b:GetScript("OnClick")(b)
    end
    game.toolBar.erase:GetScript("OnClick")(game.toolBar.erase)
    game.topBar.meter:GetScript("OnEnter")(game.topBar.meter)
    game:OnKey("ESCAPE")
    assert(game.overlay.current == "pause", "bridge: pause")
    game:ShowHelp()
    assert(game.overlay.current == "help", "bridge: help")
    game.overlay.pages.help.refresh()
    game:ShowMenu()
    game.overlay.pages.menu.refresh()
    for _ = 1, 4 do game:MenuChapter(1) end
    game:MenuChapter(-1)
    game:StartLevel(13)
    game:StartTest()
    game:OnKey("F")
    for _ = 1, 60 * 30 do
        game:OnUpdate(1 / 60)
        if game.resultShown then break end
    end
    assert(game.resultShown and game.result.why == "lava", "bridge: into the lava")
    assert(ns.Achievements.IsDone("gba_lava"), "bridge: lava achievement")
    game:ShowAchievements()
    assert(game.overlay.current == "achievements", "bridge: achievements page")
    game.overlay.pages.achievements.refresh()
    game:StopTest()
    game:ShowMenu()
    local info = game:HubInfo()
    assert(#info.stats == 4, "bridge: four numbers under the spotlight")
    assert(ns.Arcade.order[2] == "bridgearchitect" and ns.Arcade.Featured() == game, "bridge: after Mercenaries, in the spotlight")
    game:StatLines()
    game:RefreshTexts()
    game:Leave()
    game:Enter()
    game:ResetProgress()
    SlashCmdList.GOBLINBRIDGE("pitch")
end

for _, line in ipairs(printed) do
    if tostring(line):find("error") then error("captured: " .. tostring(line)) end
end
assert(not DarkmoonArcadeDB.errors, "errors recorded in SavedVariables")

-- Logging out mid-run (CurseForge report): every game enters the run so far in its highscores.
for id, score in pairs({ murlocblast = 4321, jewelsofuldum = 4322, spellbounce = 4323, darkmoondeck = 4324,
        flappygriffin = 43, lanternleap = 4326, goblinslots = 4327 }) do
    local m = ns.Arcade.games[id]
    if not m.game then SlashCmdList.DARKMOONARCADE(id) end
    local g = m.game
    m.finished = false
    if id == "goblinslots" then g.state, g.earned = "SPIN", score else g.state, g.score = "PAUSED", score end
end
Fire("PLAYER_LOGOUT")
for id, score in pairs({ murlocblast = 4321, jewelsofuldum = 4322, spellbounce = 4323, darkmoondeck = 4324,
        flappygriffin = 43, lanternleap = 4326, goblinslots = 4327 }) do
    local m = ns.Arcade.games[id]
    local bucket = (id == "murlocblast" and m.game.difficulty) or (id == "jewelsofuldum" and m.game.mode) or "default"
    local found
    for _, e in ipairs(ns.Scores.List(id, bucket)) do if e.score == score then found = true end end
    assert(found, "open run saved on logout: " .. id)
end

return results.murloc, results.flappy, results.clicks, results.best
