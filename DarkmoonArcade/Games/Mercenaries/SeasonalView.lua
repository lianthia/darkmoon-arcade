-- The seasonal bounty in the camp: during Winter Veil the camp gets garlands, a decorated tree by the
-- path and falling snow; the tree opens the Winter Veil bounty's page (Seasonal.lua).

local _, ns = ...

local MC = ns.Mercenaries
local Module = MC.Module
local Bounty, Seasonal, Kit = MC.Bounty, MC.Seasonal, MC.Kit
local Widgets, Media, L = ns.Widgets, ns.Media, ns.L

local W = MC.W
local SNOW_FLAKES = 40
-- Where the tree stands in the camp (camp units, 920 x 560): the open ground left of the path.
local TREE = { x = 150, y = 418, w = 124, h = 155 }

function Module:BuildSeasonal()
    local view = self.views.camp
    local deco = CreateFrame("Frame", nil, view)
    deco:SetAllPoints()
    deco:SetFrameLevel(view:GetFrameLevel() + 15)
    deco:Hide()
    self.seasonDeco = deco

    -- Garlands with snow along the top of the camp.
    for i, x in ipairs({ 140, 460, 780 }) do
        local g = deco:CreateTexture(nil, "ARTWORK")
        Kit.Atlas(g, i == 2 and "perks-theme-winterveil-tp-topbig" or "perks-theme-winterveil-tp-topsmall")
        g:SetSize(i == 2 and 320 or 260, i == 2 and 70 or 56)
        g:SetPoint("TOP", view, "TOPLEFT", x, 6)
    end

    -- The tree: the bounty's door (tools/gen_mercenaries_winterveil.py).
    local spot = CreateFrame("Button", nil, deco)
    spot:SetSize(TREE.w, TREE.h)
    spot:SetPoint("CENTER", view, "TOPLEFT", TREE.x, -TREE.y)
    spot.glow = spot:CreateTexture(nil, "BACKGROUND")
    spot.glow:SetPoint("CENTER")
    spot.glow:SetSize(TREE.w * 1.5, TREE.h * 1.3)
    spot.glow:SetTexture(MC.Tex("soft_spot"))
    spot.glow:SetBlendMode("ADD")
    spot.glow:SetVertexColor(0.7, 0.85, 1)
    spot.glow:SetAlpha(0.25)
    spot.art = spot:CreateTexture(nil, "ARTWORK")
    spot.art:SetTexture(MC.Tex("winterveil_tree"))
    spot.art:SetTexCoord(0, 1, 0, 320 / 512)
    spot.art:SetAllPoints()
    spot.plaque = Kit.Plaque(deco, 190, "MC_WV_TITLE", 14)
    spot.plaque:SetPoint("CENTER", spot, "CENTER", 40, 92)
    spot.sub = Kit.Ink(spot.plaque, 11, { 1, 0.95, 0.85 }, "OUTLINE")
    spot.sub:SetPoint("TOP", spot.plaque, "BOTTOM", 0, 8)
    spot.sub:SetWidth(220)
    spot:SetScript("OnEnter", function() spot.over = true end)
    spot:SetScript("OnLeave", function() spot.over = false end)
    spot:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        self.overlay:Show("winterveil")
    end)
    spot:SetScript("OnUpdate", function()
        local pulse = 0.25 + 0.15 * math.sin(GetTime() * 2.5)
        spot.glow:SetAlpha(spot.over and 0.6 or pulse)
    end)
    self.seasonSpot = spot

    -- Snow drifting over the camp.
    self.snow = {}
    for i = 1, SNOW_FLAKES do
        local t = deco:CreateTexture(nil, "OVERLAY")
        t:SetTexture(Media.Tex("bridge/flake"))
        local flake = { tex = t }
        self:ResetFlake(flake, true)
        self.snow[i] = flake
    end
    deco:SetScript("OnUpdate", function(_, dt) self:UpdateSnow(math.min(dt, 0.05)) end)

    self:BuildSeasonalPage()
end

function Module:ResetFlake(flake, anywhere)
    flake.x = math.random() * MC.W
    flake.y = anywhere and math.random() * MC.H or -8
    flake.vy = 18 + math.random() * 26
    flake.phase = math.random() * 6
    local s = 4 + math.random() * 5
    flake.tex:SetSize(s, s)
    flake.tex:SetAlpha(0.55 + math.random() * 0.35)
end

function Module:UpdateSnow(dt)
    local t = GetTime()
    for _, f in ipairs(self.snow) do
        f.y = f.y + f.vy * dt
        f.x = f.x + math.sin(t * 0.8 + f.phase) * 10 * dt
        if f.y > MC.H + 8 then self:ResetFlake(f, false) end
        f.tex:ClearAllPoints()
        f.tex:SetPoint("CENTER", self.seasonDeco, "TOPLEFT", f.x, -f.y)
    end
end

-- Shown with the camp: the decorations and the snowman only in season.
function Module:RefreshSeasonal()
    if not self.seasonDeco then return end
    local open = Seasonal.Current() ~= nil
    self.seasonDeco:SetShown(open)
    if open then
        local run = self:Store().run
        self.seasonSpot.sub:SetText(run and run.zone == "winterveil" and L.MC_WV_RUNNING or L.MC_WV_SUB)
    end
end

-- The bounty's page: the story, the levels it brings, how long it stays.
function Module:BuildSeasonalPage()
    local page = self.overlay:AddPage("winterveil")
    local bg = page:CreateTexture(nil, "BACKGROUND", nil, 2)
    bg:SetPoint("TOPLEFT", 60, -40)
    bg:SetPoint("BOTTOMRIGHT", -60, 40)
    Kit.Atlas(bg, "shop-bg-environment-snow")
    bg:SetAlpha(0.88)
    local garland = page:CreateTexture(nil, "ARTWORK")
    Kit.Atlas(garland, "perks-theme-winterveil-tp-topbig")
    garland:SetSize(420, 92)
    garland:SetPoint("TOP", 0, -24)
    Widgets.PageTitle(page, "MC_WV_TITLE", -96)
    local text = Widgets.LocalizedText(page, 14, "white", "MC_WV_TEXT")
    text:SetPoint("TOP", 0, -150)
    text:SetWidth(W - 240)
    local levels = Widgets.Text(page, 14, "gold")
    levels:SetPoint("TOP", text, "BOTTOM", 0, -16)
    local untilText = Widgets.LocalizedText(page, 12, "blue", "MC_WV_UNTIL")
    untilText:SetPoint("TOP", levels, "BOTTOM", 0, -8)
    local busy = Widgets.LocalizedText(page, 12, "gray", "MC_WV_BUSY")
    busy:SetPoint("TOP", untilText, "BOTTOM", 0, -12)
    local go = Kit.Button(page, 200, 30, "MC_WV_START", function() self:StartSeasonal() end, "green")
    go:SetPoint("BOTTOM", 110, 70)
    local back = Kit.Button(page, 200, 30, "BACK", function() self:Route() end)
    back:SetPoint("BOTTOM", -110, 70)
    self.seasonStart = go
    page.refresh = function()
        local store = self:Store()
        local zone = MC.Zones.winterveil
        local run = store.run
        if not (run and run.zone == "winterveil") then Seasonal.Scale(store, zone) end
        levels:SetText(L.MC_WV_LEVELS:format(zone.min, zone.max))
        local free = run == nil
        go:SetEnabled(free and Seasonal.IsOpen("winterveil"))
        busy:SetShown(not free)
    end
end

function Module:StartSeasonal()
    local id = Seasonal.Current()
    if not id or self:Store().run then return end
    self:StartBounty(id, false)
end
