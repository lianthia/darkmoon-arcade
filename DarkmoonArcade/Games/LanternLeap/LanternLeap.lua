-- Lantern Leap: a little whelp leaps from lantern to lantern into the night sky. All year over the
-- Moonglade; in the Winter Veil season (Dec 1 - Jan 6) in a snowy valley with ornaments and
-- gifts. The theme can also be chosen in the menu and the options.

local _, ns = ...

local LL = ns.LanternLeap
local Game = LL.Game
local Arcade, Widgets, Scores, Media, L = ns.Arcade, ns.Widgets, ns.Scores, ns.Media, ns.L
local Achievements = ns.Achievements

local W, H = Game.WIDTH, Game.HEIGHT

local WHELP_DISPLAY = 497 -- a whelp, also flying past in Goblin Bridge Architect
local model = { size = 76, anim = 5, groundAnim = 0 }
local JUMP_KEYS = { SPACE = true, W = true, UP = true }
local LEFT_KEYS, RIGHT_KEYS = { A = true, LEFT = true }, { D = true, RIGHT = true }
local PARTICLES = 34
local ORNAMENT_COLORS = { { 1, 0.3, 0.3 }, { 1, 0.82, 0.3 }, { 0.4, 1, 0.5 }, { 0.45, 0.65, 1 }, { 0.95, 0.95, 1 } }

local function Tex(name) return Media.Tex("lantern/" .. name) end
local function Sound(name) Media.Play("lantern/" .. name) end

local Module = {
    id = "lanternleap",
    -- In Darkmoon Deck's place: in the navigation and among the games to discover.
    rank = 2,
    updated = "1.2.0",
    nameKey = "LL_NAME",
    genreKey = "GENRE_ARCADE",
    taglineKey = "LL_CARD_TEXT",
    descKey = "LL_DESC",
    helpKey = "LL_HELP",
    tile = "tiles/lanternleap",
    thumb = "launcher/thumb_lanternleap",
    defaults = { theme = "auto", lanterns = 0, bestHeight = 0 },
}

-- Moonglade all year, Winter Veil from December 1 to January 6 (both included).
local THEMES = {
    moon = {
        sky = "sky_moon", hills = "hills_moon", ground = "ground_moon", object = "lantern", bonus = "rocket",
        glow = { 1, 0.62, 0.25 }, particle = "fireflies",
    },
    winter = {
        sky = "sky_winter", hills = "hills_winter", ground = "ground_winter", object = "ornament", bonus = "gift",
        glow = { 0.8, 0.9, 1 }, particle = "snow",
    },
}
local THEME_CHOICES = { "auto", "moon", "winter" }

function Module.IsWinterVeil(t)
    return ns.IsWinterVeil(t)
end

local function Settings() return Arcade.Settings(Module) end

function Module:ThemeKey()
    local choice = Settings().theme
    if choice == "moon" or choice == "winter" then return choice end
    return Module.IsWinterVeil() and "winter" or "moon"
end

Achievements.Register("lanternleap", {
    { id = "ll_first", nameKey = "LL_ACH_FIRST", descKey = "LL_ACH_FIRST_DESC", icon = Tex("lantern") },
    { id = "ll_run50", nameKey = "LL_ACH_RUN50", descKey = "LL_ACH_RUN50_DESC", icon = Tex("lantern") },
    { id = "ll_run150", nameKey = "LL_ACH_RUN150", descKey = "LL_ACH_RUN150_DESC", icon = Tex("lantern") },
    { id = "ll_score10k", nameKey = "LL_ACH_SCORE10K", descKey = "LL_ACH_SCORE10K_DESC", icon = Media.Tex("portrait") },
    { id = "ll_score100k", nameKey = "LL_ACH_SCORE100K", descKey = "LL_ACH_SCORE100K_DESC", icon = Media.Tex("portrait") },
    { id = "ll_score1m", nameKey = "LL_ACH_SCORE1M", descKey = "LL_ACH_SCORE1M_DESC", icon = Media.Tex("portrait") },
    { id = "ll_height", nameKey = "LL_ACH_HEIGHT", descKey = "LL_ACH_HEIGHT_DESC", icon = Tex("ornament") },
    { id = "ll_bonus", nameKey = "LL_ACH_BONUS", descKey = "LL_ACH_BONUS_DESC", icon = Tex("rocket") },
    { id = "ll_bonus3", nameKey = "LL_ACH_BONUS3", descKey = "LL_ACH_BONUS3_DESC", icon = Tex("rocket") },
    { id = "ll_total", nameKey = "LL_ACH_TOTAL", descKey = "LL_ACH_TOTAL_DESC", icon = Tex("lantern") },
    { id = "ll_winterveil", nameKey = "LL_ACH_WINTERVEIL", descKey = "LL_ACH_WINTERVEIL_DESC", icon = Tex("gift") },
    { id = "ll_flight", nameKey = "LL_ACH_FLIGHT", descKey = "LL_ACH_FLIGHT_DESC", icon = Tex("lantern") },
})
local GOALS = { run50 = 50, run150 = 150, score10k = 10000, score100k = 100000, score1m = 1000000, height = 1000,
    bonus3 = 3, total = 2000, flight = 50 }
LL.GOALS = GOALS

local function Place(region, x, y)
    region:ClearAllPoints()
    region:SetPoint("CENTER", region:GetParent(), "TOPLEFT", x, -y)
end

local function ShareMessage(entry)
    return L.LL_SHARE:format(ns.FormatNumber(entry.score))
end

function Module:BestScore()
    return Scores.Best(self.id, "default")
end

-- Scenery ---------------------------------------------------------------------------------

function Module:BuildScenery(world)
    self.sky = world:CreateTexture(nil, "BACKGROUND", nil, 0)
    self.sky:SetAllPoints(world)
    self.stars = world:CreateTexture(nil, "BACKGROUND", nil, 1)
    self.stars:SetAllPoints(world)
    self.stars:SetTexture(Tex("stars"), "REPEAT", "REPEAT")
    self.stars:SetBlendMode("ADD")
    self.moon = world:CreateTexture(nil, "BACKGROUND", nil, 2)
    self.moon:SetTexture(Media.Tex("bridge/moon"))
    self.moon:SetSize(110, 110)
    self.hills = world:CreateTexture(nil, "BACKGROUND", nil, 3)
    self.hills:SetSize(W, 160)
    self.ground = world:CreateTexture(nil, "ARTWORK", nil, 0)
    self.ground:SetSize(W, 64)
end

function Module:ApplyTheme()
    local key = self:ThemeKey()
    self.themeKey = key
    local theme = THEMES[key]
    self.sky:SetTexture(Tex(theme.sky))
    self.hills:SetTexture(Tex(theme.hills), "REPEAT", "CLAMP")
    self.ground:SetTexture(Tex(theme.ground), "REPEAT", "CLAMP")
    for _, v in pairs(self.visuals or {}) do self:SkinVisual(v) end
    for _, p in ipairs(self.particles or {}) do self:ResetParticle(p, true) end
end

-- Lanterns ---------------------------------------------------------------------------------

function Module:CreateVisual()
    local layer = self.objectLayer
    local v = {
        glow = layer:CreateTexture(nil, "ARTWORK", nil, 0),
        sprite = layer:CreateTexture(nil, "ARTWORK", nil, 1),
    }
    v.glow:SetTexture(Media.Tex("glow"))
    v.glow:SetBlendMode("ADD")
    return v
end

local function HideVisual(v)
    v.glow:Hide()
    v.sprite:Hide()
    v.lantern = nil
end

function Module:SkinVisual(v)
    local l = v.lantern
    if not l then return end
    local theme = THEMES[self.themeKey or "moon"]
    local bonus = l.kind == "bonus"
    v.sprite:SetTexture(Tex(bonus and theme.bonus or theme.object))
    local c = theme.glow
    if bonus then
        c = { 1, 0.85, 0.35 }
        v.sprite:SetVertexColor(1, 1, 1)
    elseif self.themeKey == "winter" then
        c = ORNAMENT_COLORS[(l.index or 1) % #ORNAMENT_COLORS + 1]
        v.sprite:SetVertexColor(c[1], c[2], c[3])
    else
        v.sprite:SetVertexColor(1, 1, 1)
    end
    v.glow:SetVertexColor(c[1], c[2], c[3])
    v.color = c
end

function Module:DrawLantern(l, v)
    local y = self.game:ScreenY(l.y)
    if y < -60 or y > H + 60 then
        v.sprite:Hide()
        v.glow:Hide()
        return
    end
    local t = self.game.time
    local bob = math.sin(t * 2 + l.phase) * 2.5
    local size = l.r * 2.6
    local bonus = l.kind == "bonus"
    if bonus then size = size * 1.25 end
    v.sprite:SetSize(size, size)
    v.sprite:SetRotation(bonus and math.sin(t * 3) * 0.25 or math.sin(t * 1.3 + l.phase) * 0.08)
    Place(v.sprite, l.x, y + bob)
    local g = size * (bonus and 3.2 or 2.6)
    v.glow:SetSize(g, g)
    v.glow:SetAlpha(0.55 + 0.2 * math.sin(t * 3 + l.phase))
    Place(v.glow, l.x, y + bob)
    v.sprite:Show()
    v.glow:Show()
end

-- Particles: fireflies over the Moonglade, snow in the winter valley (screen space).

function Module:ResetParticle(p, anywhere)
    local snow = THEMES[self.themeKey or "moon"].particle == "snow"
    p.snow = snow
    p.x = math.random() * W
    p.y = anywhere and math.random() * H or (snow and -10 or math.random() * H)
    p.vx = snow and (math.random() - 0.5) * 20 or (math.random() - 0.5) * 16
    p.vy = snow and (20 + math.random() * 30) or (math.random() - 0.5) * 12
    p.size = snow and (3 + math.random() * 4) or (5 + math.random() * 5)
    p.phase = math.random() * 6
    p.tex:SetTexture(snow and Media.Tex("bridge/flake") or Media.Tex("glow"))
    p.tex:SetBlendMode(snow and "BLEND" or "ADD")
    if snow then p.tex:SetVertexColor(1, 1, 1) else p.tex:SetVertexColor(0.75, 1, 0.55) end
    p.tex:SetSize(p.size, p.size)
end

function Module:UpdateParticles(dt, camDelta)
    for _, p in ipairs(self.particles) do
        p.x = p.x + p.vx * dt + (p.snow and math.sin(self.game.time + p.phase) * 8 * dt or 0)
        -- A rising camera lets the particles slide down a little (depth).
        p.y = p.y + p.vy * dt + camDelta * 0.5
        if p.y > H + 12 or p.x < -12 or p.x > W + 12 or (not p.snow and p.y < -12) then
            self:ResetParticle(p, not p.snow)
            if not p.snow and camDelta > 0 then p.y = -8 end
        end
        local a = p.snow and 0.85 or (0.35 + 0.65 * math.max(0, math.sin(self.game.time * 2.5 + p.phase)))
        p.tex:SetAlpha(a)
        Place(p.tex, p.x, p.y)
    end
end

-- Effects ---------------------------------------------------------------------------------

function Module:AddEffect(update)
    self.effects[#self.effects + 1] = { t = 0, update = update }
end

-- Effects live at a height in the world (wy) and slide down with the rising camera.
function Module:Burst(x, wy, color, count)
    for _ = 1, count do
        local tex = self.fxPool.Acquire()
        tex:SetTexture(Media.Tex(math.random() < 0.6 and "spark" or "dot"))
        tex:SetBlendMode("ADD")
        tex:SetVertexColor(color[1], color[2], color[3])
        tex:Show()
        local a = math.random() * math.pi * 2
        local speed = 60 + math.random() * 110
        local vx, vy = math.cos(a) * speed, math.sin(a) * speed
        local px, py = x, 0
        local life = 0.45 + math.random() * 0.35
        self:AddEffect(function(e, dt)
            local p = e.t / life
            if p >= 1 then
                self.fxPool.Release(tex)
                return false
            end
            vy = vy + 120 * dt
            px, py = px + vx * dt, py + vy * dt
            Place(tex, px, self.game:ScreenY(wy) + py)
            local s = 12 * (1 - p * 0.6)
            tex:SetSize(s, s)
            tex:SetAlpha(1 - p)
            return true
        end)
    end
end

function Module:SpawnText(x, wy, text, size, color)
    local fs = self.textPool.Acquire()
    fs:SetFont(Media.FontFile(), size, "OUTLINE")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetText(text)
    fs:Show()
    self:AddEffect(function(e)
        local p = e.t / 0.9
        if p >= 1 then
            self.textPool.Release(fs)
            return false
        end
        Place(fs, x, self.game:ScreenY(wy) - 12 - 28 * (1 - (1 - p) ^ 3))
        fs:SetAlpha(p < 0.6 and 1 or (1 - (p - 0.6) / 0.4))
        return true
    end)
end

-- Build -----------------------------------------------------------------------------------

function Module:Build(container)
    self.container = container
    self.effects, self.visuals, self.particles = {}, {}, {}
    self.keysHeld = {}

    local world = CreateFrame("Frame", nil, container)
    world:SetSize(W, H)
    world:SetPoint("TOPLEFT")
    world:SetClipsChildren(true)
    self.world = world
    self:BuildScenery(world)

    local particleLayer = CreateFrame("Frame", nil, world)
    particleLayer:SetAllPoints()
    particleLayer:SetFrameLevel(world:GetFrameLevel() + 1)
    for _ = 1, PARTICLES do
        self.particles[#self.particles + 1] = { tex = particleLayer:CreateTexture(nil, "ARTWORK") }
    end

    local objectLayer = CreateFrame("Frame", nil, world)
    objectLayer:SetAllPoints()
    objectLayer:SetFrameLevel(world:GetFrameLevel() + 2)
    self.objectLayer = objectLayer
    self.visualPool = Media.Pool(function() return self:CreateVisual() end, HideVisual)

    local whelp = CreateFrame("PlayerModel", nil, world)
    whelp:SetSize(model.size, model.size)
    whelp:SetFrameLevel(world:GetFrameLevel() + 4)
    pcall(whelp.SetDisplayInfo, whelp, WHELP_DISPLAY)
    pcall(whelp.SetFacing, whelp, 0)
    pcall(whelp.SetAnimation, whelp, model.groundAnim)
    self.whelp = whelp

    local fx = CreateFrame("Frame", nil, world)
    fx:SetAllPoints()
    fx:SetFrameLevel(world:GetFrameLevel() + 6)
    self.fxPool = Media.Pool(function() return fx:CreateTexture(nil, "OVERLAY") end, function(tex) tex:Hide() end)
    self.textPool = Media.Pool(function()
        local fs = fx:CreateFontString(nil, "OVERLAY")
        fs:SetFont(Media.FontFile(), 16, "OUTLINE")
        return fs
    end, function(fs) fs:Hide() end)

    self.bigScore = fx:CreateFontString(nil, "OVERLAY")
    self.bigScore:SetFont(Media.FontFile(), 36, "THICKOUTLINE")
    self.bigScore:SetPoint("TOP", container, "TOP", 0, -18)
    self.heightText = fx:CreateFontString(nil, "OVERLAY")
    self.heightText:SetFont(Media.FontFile(), 13, "OUTLINE")
    self.heightText:SetTextColor(0.8, 0.88, 1)
    self.heightText:SetPoint("TOP", self.bigScore, "BOTTOM", 0, -2)
    self.hint = Widgets.LocalizedText(fx, 14, "white", "LL_TAP")
    self.hint:SetPoint("TOP", container, "TOP", 0, -150)

    container:EnableMouse(true)
    container:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and not self.overlay.current then self.game:Jump() end
    end)

    local game = Game.New()
    game.onEvent = function(name, data) self:OnGameEvent(name, data) end
    self.game = game

    self.overlay = Widgets.NewOverlay(container)
    self:CreatePages()
    Widgets.ScoresPage(self.overlay, W, {
        gameId = self.id,
        detail = function(entry) return self:ScoreDetail(entry) end,
        shareMessage = ShareMessage,
        onBack = function() self.overlay:Show("menu") end,
    })
    Widgets.AchievementsPage(self.overlay, W, self.id, function() Widgets.BackFromSubPage(self) end)
    Widgets.HelpPage(self.overlay, W, "LL_RULES", "LL_HELP", function() Widgets.BackFromSubPage(self) end)
    self:ApplyTheme()
    self:ResetRun()
    self.overlay:Show("menu")
end

function Module:CreatePages()
    local menu = self.overlay:AddPage("menu")
    local title = Widgets.PageTitle(menu, "LL_NAME", -60)
    local tagline = Widgets.LocalizedText(menu, 14, "blue", "LL_TAGLINE")
    tagline:SetPoint("TOP", title, "BOTTOM", 0, -6)
    local festive = Widgets.LocalizedText(menu, 12, "gold", "LL_FESTIVE")
    festive:SetPoint("TOP", tagline, "BOTTOM", 0, -6)
    local themeLabel = Widgets.LocalizedText(menu, 11, "gray", "LL_THEME")
    themeLabel:SetPoint("TOP", 0, -142)
    local theme = Widgets.Cycler(menu, 200, function(dir)
        local settings = Settings()
        settings.theme = Widgets.Cycle(THEME_CHOICES, settings.theme or "auto", dir)
        self:ApplyTheme()
        menu.refresh()
    end)
    theme:SetPoint("TOP", themeLabel, "BOTTOM", 0, -2)
    local play = Widgets.Button(menu, 200, 26, "NEW_GAME", function() self:NewRun() end)
    local scores = Widgets.Button(menu, 200, 26, "HIGHSCORES", function() self.overlay:Show("scores") end)
    Widgets.Stack(menu, { play, scores }, -204)
    local best = Widgets.Text(menu, 12, "gray")
    best:SetPoint("TOP", 0, -278)
    menu.refresh = function()
        local choice = Settings().theme or "auto"
        theme.label:SetText(L["LL_THEME_" .. choice:upper()])
        festive:SetShown(Module.IsWinterVeil())
        local h = Settings().bestHeight or 0
        best:SetText(h > 0 and L.LL_BEST_HEIGHT:format(ns.FormatNumber(h)) or "")
    end

    local pause = self.overlay:AddPage("pause")
    local pauseTitle = Widgets.PageTitle(pause, "PAUSED", -100)
    local landed = Widgets.Text(pause, 14, "blue")
    landed:SetPoint("TOP", pauseTitle, "BOTTOM", 0, -8)
    local resume = Widgets.Button(pause, 200, 26, "RESUME", function() self:Resume() end)
    local pauseMenu = Widgets.Button(pause, 200, 26, "MENU", function()
        self:ResetRun()
        self.overlay:Show("menu")
    end)
    Widgets.Stack(pause, { resume, pauseMenu }, -190)
    pause.refresh = function(data) landed:SetText((data and data.landed) and L.LANDED or "") end

    local over = self.overlay:AddPage("over")
    local overTitle = Widgets.PageTitle(over, "GAME_OVER", -50)
    local final = Widgets.Text(over, 20, "white")
    final:SetPoint("TOP", overTitle, "BOTTOM", 0, -12)
    local detail = Widgets.Text(over, 13, "blue")
    detail:SetPoint("TOP", final, "BOTTOM", 0, -8)
    local record = Widgets.Text(over, 14, "gold")
    record:SetPoint("TOP", detail, "BOTTOM", 0, -10)
    local share = Widgets.ShareRow(over, function()
        return self.lastScore and self.lastScore > 0 and ShareMessage({ score = self.lastScore })
    end)
    share:SetPoint("TOP", 0, -250)
    local again = Widgets.Button(over, 200, 26, "AGAIN", function() self:NewRun() end)
    local overMenu = Widgets.Button(over, 200, 26, "MENU", function()
        self:ResetRun()
        self.overlay:Show("menu")
    end)
    Widgets.Stack(over, { again, overMenu }, -290)
    over.refresh = function(data)
        if not data then return end
        final:SetText(L.LL_POINTS:format(ns.FormatNumber(data.score)))
        detail:SetText(L.LL_LANTERNS:format(data.count) .. "  ·  " .. L.LL_HEIGHT:format(ns.FormatNumber(data.height)))
        record:SetText(data.rank == 1 and L.NEW_RECORD or "")
    end
end

-- Game flow ---------------------------------------------------------------------------------

function Module:ResetRun()
    for l, v in pairs(self.visuals) do
        self.visualPool.Release(v)
        self.visuals[l] = nil
    end
    self.game:Reset()
    if self.themeKey ~= self:ThemeKey() then self:ApplyTheme() end
    self:UpdateHud()
end

function Module:NewRun()
    self:ResetRun()
    self.overlay:Hide()
end

function Module:Resume()
    self.game:Resume()
    self.overlay:Hide()
end

function Module:Pause(info)
    local game = self.game
    if not game then return end
    if game.state == "PLAYING" or (game.state == "READY" and not self.overlay.current) then
        game:Pause()
        self.overlay:Show("pause", info)
    elseif info.landed and game.state == "PAUSED" then
        self.overlay:Show("pause", info)
    end
end

function Module:Sidebar()
    local game = self.game
    local info = L.LL_HEIGHT:format(ns.FormatNumber(math.floor(game.maxY / Game.METER)))
    local best = Settings().bestHeight or 0
    if best > 0 then info = info .. "\n" .. L.LL_BEST_HEIGHT:format(ns.FormatNumber(best)) end
    return { score = game.score, bucket = "default", info = info }
end

function Module:ScoreDetail(entry)
    if entry.height then return L.LL_HEIGHT:format(ns.FormatNumber(entry.height)) end
    return date(L.DATE_FORMAT, entry.time)
end

function Module:UpdateHud()
    ns.Window:UpdateSidebar()
end

function Module:OnGameEvent(name, data)
    if name == "start" then
        self.runBonuses = 0
        if self.themeKey == "winter" then Achievements.Unlock("ll_winterveil") end
    elseif name == "jump" then
        Sound("jump")
    elseif name == "spawn" then
        data.index = self.game.made
        local v = self.visualPool.Acquire()
        v.lantern = data
        self:SkinVisual(v)
        self.visuals[data] = v
    elseif name == "despawn" then
        local v = self.visuals[data]
        if v then
            self.visualPool.Release(v)
            self.visuals[data] = nil
        end
    elseif name == "bounce" then
        local l = data.lantern
        local v = self.visuals[l]
        local color = v and v.color or { 1, 0.8, 0.4 }
        if v then
            self.visualPool.Release(v)
            self.visuals[l] = nil
        end
        if l.kind == "bonus" then
            Sound("bonus")
            self:Burst(l.x, l.y, { 1, 0.85, 0.35 }, 26)
            self:SpawnText(l.x, l.y + 4, L.LL_DOUBLE, 18, { 1, 0.85, 0.35 })
            self.runBonuses = (self.runBonuses or 0) + 1
            Achievements.Unlock("ll_bonus")
            if self.runBonuses >= GOALS.bonus3 then Achievements.Unlock("ll_bonus3") end
        else
            Sound("chime" .. ((data.count - 1) % 8 + 1))
            self:Burst(l.x, l.y, color, 10)
            self:SpawnText(l.x, l.y, "+" .. ns.FormatNumber(data.value), 15, { 1, 0.95, 0.75 })
        end
        local settings = Settings()
        settings.lanterns = (settings.lanterns or 0) + 1
        Achievements.Unlock("ll_first")
        if data.count >= GOALS.run50 then Achievements.Unlock("ll_run50") end
        if data.count >= GOALS.run150 then Achievements.Unlock("ll_run150") end
        if data.count >= GOALS.flight and ns.Flight.current then Achievements.Unlock("ll_flight") end
        if settings.lanterns >= GOALS.total then Achievements.Unlock("ll_total") end
        for key, goal in pairs({ ll_score10k = GOALS.score10k, ll_score100k = GOALS.score100k, ll_score1m = GOALS.score1m }) do
            if data.score >= goal then Achievements.Unlock(key) end
        end
        self:UpdateHud()
    elseif name == "over" then
        Sound("over")
        self.lastScore = data.score
        local settings = Settings()
        if data.height > (settings.bestHeight or 0) then settings.bestHeight = data.height end
        if data.height >= GOALS.height then Achievements.Unlock("ll_height") end
        local rank
        if data.score > 0 then rank = Scores.Record(self.id, "default", { score = data.score, height = data.height }) end
        self:UpdateHud()
        C_Timer.After(0.8, function()
            if self.game.state ~= "OVER" then return end
            self.overlay:Show("over", { score = data.score, count = data.count, height = data.height, rank = rank })
        end)
    end
end

-- Arcade hooks ------------------------------------------------------------------------------

function Module:ShowAchievements()
    Widgets.ShowSubPage(self, "achievements")
end

function Module:ShowHelp()
    Widgets.ShowSubPage(self, "help")
end

function Module:Enter()
    if self.themeKey ~= self:ThemeKey() and self.game.state ~= "PLAYING" then self:ApplyTheme() end
    self:UpdateHud()
    self.overlay:Refresh()
end

-- Logging out or reloading mid-run: the run so far still counts towards the highscores.
function Module:SaveOpenRun()
    local game = self.game
    local state = game and game.state
    if game and game.score > 0 and (state == "PLAYING" or state == "PAUSED") then
        Scores.Record(self.id, "default", { score = game.score, height = math.floor(game.maxY / Game.METER) })
    end
end

function Module:Leave()
    self:Pause({})
    wipe(self.keysHeld)
end

function Module:RefreshTexts()
    self.overlay:Refresh()
    self:UpdateHud()
end

function Module:OnKey(key)
    local game = self.game
    if key == "P" and (game.state == "PLAYING" or (game.state == "PAUSED" and self.overlay.current == "pause")) then
        if game.state == "PLAYING" then self:Pause({}) else self:Resume() end
        return true
    end
    if self.overlay.current then return false end
    if JUMP_KEYS[key] and game.state == "READY" then
        game:Jump()
        return true
    end
    if LEFT_KEYS[key] or RIGHT_KEYS[key] then
        self.keysHeld[key] = true
        self.mouseSteer = false
        return true
    end
    return false
end

function Module:OnKeyUp(key)
    self.keysHeld[key] = nil
end

function Module:Steer()
    local game = self.game
    local dir = 0
    for key in pairs(self.keysHeld) do
        if LEFT_KEYS[key] then dir = dir - 1 elseif RIGHT_KEYS[key] then dir = dir + 1 end
    end
    if dir ~= 0 then
        game:SetSteer(dir)
        return
    end
    game:SetSteer(0)
    -- The mouse steers once it moves over the field.
    local field = self.world
    local cx, cy = GetCursorPosition()
    if cx ~= self.lastCursorX or cy ~= self.lastCursorY then
        self.lastCursorX, self.lastCursorY = cx, cy
        if field:IsMouseOver() then self.mouseSteer = true end
    end
    if self.mouseSteer and field:GetLeft() then
        local scale = field:GetEffectiveScale()
        game:SetTarget(cx / scale - field:GetLeft())
    elseif not self.mouseSteer then
        game:SetTarget(nil)
    end
end

function Module:OnUpdate(dt)
    local game = self.game
    if game.state ~= "PAUSED" and game.state ~= "OVER" and not self.overlay.current then self:Steer() end
    local before = game.cam
    if not self.overlay.current or game.state == "OVER" then game:Update(dt) end
    local camDelta = game.cam - before

    -- Scenery: the sky and its stars barely move, the hills slowly, the ground with the camera.
    local cam = game.cam
    self.stars:SetTexCoord(0, W / 256, -cam * 0.04 / 256, (H - cam * 0.04) / 256)
    self.stars:SetAlpha(math.min(1, 0.45 + cam / 4000))
    self.moon:ClearAllPoints()
    self.moon:SetPoint("CENTER", self.world, "TOPLEFT", W - 78, -(70 + math.min(160, cam * 0.03)))
    local hillsTop = H - Game.GROUND - 150 + cam * 0.35
    self.hills:ClearAllPoints()
    self.hills:SetPoint("TOPLEFT", self.world, "TOPLEFT", 0, -hillsTop)
    self.hills:SetShown(hillsTop < H)
    local groundTop = game:ScreenY(0) - 10
    self.ground:ClearAllPoints()
    self.ground:SetPoint("TOPLEFT", self.world, "TOPLEFT", 0, -groundTop)
    self.ground:SetShown(groundTop < H)

    for l, v in pairs(self.visuals) do self:DrawLantern(l, v) end
    self:UpdateParticles(dt, camDelta)

    local sy = game:ScreenY(game.y) - 18
    Place(self.whelp, game.x, sy)
    local dx = game.x - (self.lastX or game.x)
    self.lastX = game.x
    if math.abs(dx) > 0.3 then self.facing = dx > 0 and math.pi / 2 or -math.pi / 2 end
    pcall(self.whelp.SetFacing, self.whelp, self.facing or 0)
    local flying = game.y > 0
    if flying ~= self.wasFlying then
        self.wasFlying = flying
        pcall(self.whelp.SetAnimation, self.whelp, flying and model.anim or model.groundAnim)
    end

    local playing = game.state == "PLAYING" or game.state == "OVER"
    local scoreText = playing and ns.FormatNumber(game.score) or ""
    if scoreText ~= self.shownScore then
        self.shownScore = scoreText
        self.bigScore:SetText(scoreText)
    end
    local heightText = playing and L.LL_HEIGHT:format(ns.FormatNumber(game:Height())) or ""
    if heightText ~= self.shownHeight then
        self.shownHeight = heightText
        self.heightText:SetText(heightText)
    end
    self.hint:SetShown(game.state == "READY" and not self.overlay.current)

    for i = #self.effects, 1, -1 do
        local e = self.effects[i]
        e.t = e.t + dt
        if not e.update(e, dt) then table.remove(self.effects, i) end
    end
end

function Module:DecorateTile(tile, art)
end

function Module:Options()
    return {
        { kind = "choice", tbl = Settings(), key = "theme", label = "LL_OPT_THEME", tip = "LL_OPT_THEME_TIP", default = "auto",
            choices = function()
                return { { "auto", L.LL_THEME_AUTO }, { "moon", L.LL_THEME_MOON }, { "winter", L.LL_THEME_WINTER } }
            end,
            onChange = function() if self.sky and self.game.state ~= "PLAYING" then self:ApplyTheme() end end },
    }
end

function Module:StatLines()
    local settings = Settings()
    return {
        { L.LL_STAT_LANTERNS, ns.FormatNumber(settings.lanterns or 0) },
        { L.LL_STAT_HEIGHT, L.LL_HEIGHT:format(ns.FormatNumber(settings.bestHeight or 0)) },
    }
end

LL.Module = Module
Arcade.RegisterGame(Module)
