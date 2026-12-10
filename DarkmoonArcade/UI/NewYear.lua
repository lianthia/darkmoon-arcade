-- "Happy New Year": from January 1 to 3, a window of its own with fireworks greets the player once
-- per year (ns.db.newYearShown holds the year it last showed). The dev copy can show it any time
-- with /arcade newyear, without marking the year as shown.

local _, ns = ...

local Style, Media, L = ns.Style, ns.Media, ns.L
local C = Style.C

local NewYear = { rockets = {}, sparks = {} }
ns.NewYear = NewYear

local W, H = 560, 380
local LAUNCH_EVERY = { 0.25, 0.7 }   -- seconds between two rockets
local SPARKS_PER_BURST = 44
local COLORS = {
    { 1, 0.35, 0.3 }, { 1, 0.82, 0.3 }, { 0.45, 1, 0.5 }, { 0.4, 0.7, 1 }, { 0.85, 0.5, 1 }, { 1, 1, 1 },
}

-- January 1 to 3, by the player's own clock.
function NewYear.IsTime(t)
    t = t or date("*t")
    return t.month == 1 and t.day <= 3
end

-- Due: in the window and not yet shown this year.
function NewYear.Due(t)
    t = t or date("*t")
    return NewYear.IsTime(t) and ns.db and ns.db.newYearShown ~= t.year
end

local function Sound(name)
    if ns.db and ns.db.sound then Media.Play("newyear/" .. name) end
end

function NewYear:Create()
    local f = CreateFrame("Frame", "DarkmoonArcadeNewYear", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()
    tinsert(UISpecialFrames, "DarkmoonArcadeNewYear")
    self.frame = f

    -- A night sky behind the fireworks, on the arcade's rounded plate.
    Style.Rounded(f, f, 12, C.window)
    local sky = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    sky:SetPoint("TOPLEFT", 6, -6)
    sky:SetPoint("BOTTOMRIGHT", -6, 6)
    sky:SetTexture(Media.Tex("lantern/sky_moon"))
    local stars = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    stars:SetAllPoints(sky)
    stars:SetTexture(Media.Tex("lantern/stars"), "REPEAT", "REPEAT")
    stars:SetTexCoord(0, (W - 12) / 256, 0, (H - 12) / 256)
    stars:SetBlendMode("ADD")
    stars:SetAlpha(0.7)
    local town = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    town:SetPoint("BOTTOMLEFT", sky, "BOTTOMLEFT")
    town:SetPoint("BOTTOMRIGHT", sky, "BOTTOMRIGHT")
    town:SetHeight(110)
    town:SetTexture(Media.Tex("lantern/hills_moon"))
    town:SetTexCoord(0, 1, 0.3, 1)

    local fx = CreateFrame("Frame", nil, f)
    fx:SetPoint("TOPLEFT", sky)
    fx:SetPoint("BOTTOMRIGHT", sky)
    fx:SetClipsChildren(true)
    fx:SetFrameLevel(f:GetFrameLevel() + 2)
    self.fx = fx
    self.pool = Media.Pool(function() return fx:CreateTexture(nil, "ARTWORK") end, function(t) t:Hide() end)

    local text = CreateFrame("Frame", nil, f)
    text:SetAllPoints()
    text:SetFrameLevel(f:GetFrameLevel() + 4)
    local logo = text:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(Media.Tex("logo"))
    logo:SetSize(170, 85)
    logo:SetPoint("TOP", 0, -14)
    self.title = text:CreateFontString(nil, "OVERLAY")
    self.title:SetFont(Media.FontFile(), 34, "THICKOUTLINE")
    self.title:SetShadowColor(0, 0, 0, 0.9)
    self.title:SetShadowOffset(2, -2)
    self.title:SetTextColor(1, 0.85, 0.4)
    self.title:SetPoint("TOP", logo, "BOTTOM", 0, -6)
    self.year = text:CreateFontString(nil, "OVERLAY")
    self.year:SetFont(Media.FontFile(), 56, "THICKOUTLINE")
    self.year:SetShadowColor(0, 0, 0, 0.9)
    self.year:SetShadowOffset(2, -2)
    self.year:SetTextColor(1, 1, 1)
    self.year:SetPoint("TOP", self.title, "BOTTOM", 0, -4)
    self.text = Style.Text(text, 13, C.text)
    -- Readable over bursting fireworks: an outline and a soft shadow.
    self.text:SetFont(Media.FontFile(), 14, "OUTLINE")
    self.text:SetShadowColor(0, 0, 0, 1)
    self.text:SetShadowOffset(1.5, -1.5)
    self.text:SetPoint("TOP", self.year, "BOTTOM", 0, -10)
    self.text:SetWidth(W - 100)
    self.text:SetJustifyH("CENTER")
    self.text:SetWordWrap(true)

    local close = CreateFrame("Button", nil, text)
    close:SetSize(220, 36)
    close:SetPoint("BOTTOM", 0, 22)
    close.plate = Style.Rounded(close, close, 4.75, C.gold)
    close.label = Style.Text(close, 13, C.ink)
    close.label:SetPoint("LEFT", 10, 0)
    close.label:SetPoint("RIGHT", -10, 0)
    close.label:SetJustifyH("CENTER")
    close:SetScript("OnEnter", function() close.plate:SetColor(C.goldHover) end)
    close:SetScript("OnLeave", function() close.plate:SetColor(C.gold) end)
    close:SetScript("OnClick", function() f:Hide() end)
    self.close = close

    f:SetScript("OnUpdate", function(_, dt) ns.SafeCall("NewYear", NewYear.Update, NewYear, math.min(dt, 0.05)) end)
    f:SetScript("OnHide", function() NewYear:Clear() end)
end

-- Shows the window. `test` (the dev command) leaves the year unmarked.
function NewYear:Show(test)
    if not self.frame then self:Create() end
    local t = date("*t")
    if not test then ns.db.newYearShown = t.year end
    self.title:SetText(L.NEWYEAR_TITLE)
    self.year:SetText(tostring(t.month == 12 and t.year + 1 or t.year))
    self.text:SetText(L.NEWYEAR_TEXT)
    self.close.label:SetText(L.NEWYEAR_CLOSE)
    self.wait = 0.2
    self.frame:Show()
    PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
end

-- Called after login and every minute: shows the window when it is due (never in combat).
function NewYear:Check()
    if InCombatLockdown() or not NewYear.Due() then return end
    self:Show(false)
end

function NewYear:Init()
    C_Timer.After(4, function() self:Check() end)
    if C_Timer.NewTicker then
        self.ticker = C_Timer.NewTicker(60, function() ns.SafeCall("NewYear", self.Check, self) end)
    end
end

function NewYear:Clear()
    for _, r in ipairs(self.rockets) do self.pool.Release(r.tex) end
    for _, s in ipairs(self.sparks) do self.pool.Release(s.tex) end
    wipe(self.rockets)
    wipe(self.sparks)
end

-- Fireworks ------------------------------------------------------------------------------------------

function NewYear:Launch()
    local fw, fh = W - 12, H - 12
    local tex = self.pool.Acquire()
    tex:SetTexture(Media.Tex("spark"))
    tex:SetBlendMode("ADD")
    local c = COLORS[math.random(#COLORS)]
    tex:SetVertexColor(1, 0.9, 0.7)
    tex:SetSize(10, 10)
    tex:Show()
    self.rockets[#self.rockets + 1] = {
        tex = tex, x = fw * (0.12 + 0.76 * math.random()), y = fh + 6,
        vx = (math.random() - 0.5) * 40, vy = -(260 + math.random() * 110),
        burstY = fh * (0.12 + 0.35 * math.random()), color = c, trail = 0,
    }
    Sound("launch")
end

function NewYear:Spark(x, y, vx, vy, color, life, size)
    local tex = self.pool.Acquire()
    tex:SetTexture(Media.Tex(math.random() < 0.7 and "spark" or "dot"))
    tex:SetBlendMode("ADD")
    tex:SetVertexColor(color[1], color[2], color[3])
    tex:Show()
    self.sparks[#self.sparks + 1] = { tex = tex, x = x, y = y, vx = vx, vy = vy, t = 0, life = life, size = size }
end

function NewYear:Burst(r)
    local ring = math.random() < 0.5
    for i = 1, SPARKS_PER_BURST do
        local a = (i / SPARKS_PER_BURST) * math.pi * 2 + math.random() * 0.2
        local speed = ring and 110 or (40 + math.random() * 100)
        self:Spark(r.x, r.y, math.cos(a) * speed, math.sin(a) * speed, r.color, 1.2 + math.random() * 0.6, 15)
    end
    -- A white flash at the centre.
    self:Spark(r.x, r.y, 0, 0, { 1, 1, 1 }, 0.4, 70)
    Sound("burst")
end

local function Place(tex, parent, x, y)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", parent, "TOPLEFT", x, -y)
end

function NewYear:Update(dt)
    self.wait = (self.wait or 0) - dt
    if self.wait <= 0 then
        self.wait = LAUNCH_EVERY[1] + math.random() * (LAUNCH_EVERY[2] - LAUNCH_EVERY[1])
        self:Launch()
    end
    for i = #self.rockets, 1, -1 do
        local r = self.rockets[i]
        r.vy = r.vy + 120 * dt
        r.x, r.y = r.x + r.vx * dt, r.y + r.vy * dt
        Place(r.tex, self.fx, r.x, r.y)
        r.trail = r.trail - dt
        if r.trail <= 0 then
            r.trail = 0.03
            self:Spark(r.x, r.y + 4, (math.random() - 0.5) * 12, 20, { 1, 0.75, 0.4 }, 0.35, 5)
        end
        if r.y <= r.burstY or r.vy >= 0 then
            self:Burst(r)
            self.pool.Release(r.tex)
            table.remove(self.rockets, i)
        end
    end
    for i = #self.sparks, 1, -1 do
        local s = self.sparks[i]
        s.t = s.t + dt
        local p = s.t / s.life
        if p >= 1 then
            self.pool.Release(s.tex)
            table.remove(self.sparks, i)
        else
            s.vx, s.vy = s.vx * (1 - 1.2 * dt), s.vy * (1 - 1.2 * dt) + 60 * dt
            s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
            Place(s.tex, self.fx, s.x, s.y)
            local size = s.size * (1 - 0.5 * p)
            s.tex:SetSize(size, size)
            -- Sparks twinkle as they fade.
            s.tex:SetAlpha((1 - p) * (0.7 + 0.3 * math.sin(s.t * 30 + i)))
        end
    end
end
