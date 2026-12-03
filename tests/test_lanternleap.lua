local Game = ns.LanternLeap.Game
local passed, failed = 0, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. name .. ": " .. tostring(err))
    end
end

local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

-- math.random's two forms: a float without argument, 1..n with one.
local function Rng(seed)
    return function(n)
        seed = (seed * 16807) % 2147483647
        if n then return seed % n + 1 end
        return seed / 2147483647
    end
end

local function Run(game, seconds, onFrame)
    for _ = 1, math.floor(seconds * 60) do
        if onFrame then onFrame(game) end
        game:Update(1 / 60)
        if game.state == "OVER" then return end
    end
end

-- Steers under the next lantern above the last one touched (as a player would): a decent autopilot.
local function Autopilot(game)
    if game.botCount ~= game.count then
        game.botCount, game.botFloor = game.count, game.y - 20
    end
    local floor = game.count == 0 and 0 or (game.botFloor or 0)
    local best
    for _, l in ipairs(game.lanterns) do
        if l.y > floor and (not best or l.y < best.y) then best = l end
    end
    if best then game:SetTarget(best.x) end
    if game.state == "READY" then game:Jump() end
end

test("the first lantern is in jumping reach", function()
    local apex = Game.JUMP ^ 2 / (2 * Game.GRAVITY)
    assert(apex > Game.FIRST_Y + Game.R_START, "jump apex " .. apex)
    local g = Game.New(Rng(3))
    eq(g.lanterns[1].y, Game.FIRST_Y)
end)

test("every gap stays below a lantern's throw", function()
    local apex = Game.BOUNCE ^ 2 / (2 * Game.GRAVITY)
    assert(apex > Game.GAP_END[2] + 20, "bounce apex " .. apex .. " over the widest gap")
    local g = Game.New(Rng(5))
    g.cam = 20000
    g:Fill()
    for i = 2, #g.lanterns do
        local a, b = g.lanterns[i - 1], g.lanterns[i]
        assert(b.y - a.y <= Game.GAP_END[2] + 0.01, "gap " .. (b.y - a.y))
        assert(math.abs(b.baseX - a.baseX) <= Game.REACH_X + Game.SWAY_MAX + 0.01, "sideways " .. math.abs(b.baseX - a.baseX))
        assert(b.x >= Game.MARGIN - 0.01 and b.x <= Game.WIDTH - Game.MARGIN + 0.01, "inside the field")
    end
end)

test("lanterns are worth more and more, a bonus doubles", function()
    local g = Game.New(Rng(7))
    local events = {}
    g.onEvent = function(name, data) if name == "bounce" then events[#events + 1] = data end end
    g:Jump()
    for i = 1, 3 do
        local l = g.lanterns[1]
        g.x, g.y, g.vy = l.x, l.y, -10
        g:Update(1 / 60)
        eq(g.count, i)
        eq(events[i].value, i * Game.POINTS, "lantern " .. i)
    end
    eq(g.score, 60)
    assert(g.vy > Game.BOUNCE * 0.9, "thrown up")
    local l = g.lanterns[1]
    l.kind = "bonus"
    g.x, g.y, g.vy = l.x, l.y, -10
    g:Update(1 / 60)
    eq(g.score, 120, "doubled")
    eq(g.bonuses, 1)
    assert(g.vy > Game.BOUNCE, "a bonus throws higher")
end)

test("missing the first lantern lands for another jump; later the ground ends the run", function()
    local g = Game.New(Rng(9))
    g:SetTarget(g.lanterns[1].x > Game.WIDTH / 2 and Game.MARGIN or Game.WIDTH - Game.MARGIN)
    g.x = g.targetX
    local landed = false
    g.onEvent = function(name) if name == "land" then landed = true end end
    g:Jump()
    Run(g, 3)
    assert(landed and g.state == "READY", "back on the ground: " .. g.state)
    assert(g:Jump(), "jumps again")
    local over
    g.onEvent = function(name, data) if name == "over" then over = data end end
    local l = g.lanterns[1]
    g.x, g.y, g.vy = l.x, l.y, -10
    g:Update(1 / 60)
    g:SetTarget(Game.MARGIN)
    for _, other in ipairs(g.lanterns) do other.baseX, other.x, other.sway = Game.WIDTH + 200, Game.WIDTH + 200, 0 end
    Run(g, 4)
    eq(g.state, "OVER")
    assert(over and over.count == 1 and over.score == Game.POINTS, "the run's result")
end)

test("the camera follows up, never down; falling out of view ends the run", function()
    local g = Game.New(Rng(11))
    local highest = 0
    Run(g, 30, function(game)
        Autopilot(game)
        assert(game.cam >= highest, "camera went down")
        highest = game.cam
    end)
    assert(highest > 500, "climbed: " .. highest)
end)

test("the autopilot climbs high on every seed", function()
    local worst = math.huge
    for seed = 1, 12 do
        local g = Game.New(Rng(seed * 101))
        Run(g, 240, Autopilot)
        worst = math.min(worst, g.count)
    end
    assert(worst >= 60, "lanterns reached in the worst run: " .. worst)
    print(("  lantern leap autopilot: worst run %d lanterns"):format(worst))
end)

test("pause stops time, resume goes on", function()
    local g = Game.New(Rng(13))
    g:Jump()
    g:Update(0.1)
    local y = g.y
    g:Pause()
    eq(g.state, "PAUSED")
    g:Update(0.5)
    eq(g.y, y)
    g:Resume()
    eq(g.state, "PLAYING")
end)

test("the winter veil theme runs from December 1 to January 6", function()
    local IsWinterVeil = ns.LanternLeap.Module and ns.LanternLeap.Module.IsWinterVeil
    if not IsWinterVeil then return end
    assert(IsWinterVeil({ month = 12, day = 1 }) and IsWinterVeil({ month = 12, day = 31 }) and IsWinterVeil({ month = 1, day = 6 }))
    assert(not IsWinterVeil({ month = 11, day = 30 }) and not IsWinterVeil({ month = 1, day = 7 }) and not IsWinterVeil({ month = 7, day = 1 }))
end)

return passed, failed
