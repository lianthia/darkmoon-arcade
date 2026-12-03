-- Lantern Leap game state and physics (pure logic, no WoW API).
-- A little whelp jumps from the ground; every lantern it touches throws it higher and is worth
-- more than the one before. Heights grow upwards from the ground (y = 0); the camera follows the
-- whelp up and never down: falling out of view, or back onto the ground after the first lantern,
-- ends the run.

local _, ns = ...

local LL = ns.LanternLeap or {}
ns.LanternLeap = LL

local Game = {}
Game.__index = Game
LL.Game = Game

Game.WIDTH, Game.HEIGHT = 432, 462
Game.GROUND = 40            -- the ground strip at the bottom of the field while the camera is down
Game.GRAVITY = 980
Game.JUMP = 470             -- the jump from the ground (apex ~113)
Game.BOUNCE = 560           -- a lantern's throw (apex ~160)
Game.BONUS_BOUNCE = 760     -- the bonus throws higher
Game.PLAYER_R = 13
Game.MOVE_SPEED = 380       -- sideways, towards the steering target
Game.KEY_SPEED = 330        -- sideways with the keys
Game.MARGIN = 26
Game.FIRST_Y = 92           -- the lowest lantern
Game.GAP_START, Game.GAP_END = { 62, 92 }, { 96, 128 }  -- vertical gap, at the start and from GAP_HEIGHT on
Game.GAP_HEIGHT = 9000
Game.R_START, Game.R_MIN = 15, 10
Game.REACH_X = 190          -- the farthest a lantern lies sideways from the one below
Game.SWAY_HEIGHT = 2500     -- lanterns start to sway from here, up to SWAY_MAX
Game.SWAY_MAX = 46
Game.BONUS_AFTER, Game.BONUS_CHANCE = 20, 4  -- from the 20th lantern, 4 % of the new ones are a bonus
Game.FALL_OUT = 40          -- below the camera's bottom edge: lost
Game.CAMERA_AT = 0.5        -- the whelp is kept at this share of the field's height while rising
Game.POINTS = 10            -- the n-th lantern of a run is worth n * POINTS
Game.METER = 10             -- pixels per metre

function Game.New(random)
    local g = setmetatable({}, Game)
    g.random = random or math.random
    g.onEvent = function() end
    g:Reset()
    return g
end

function Game:Emit(name, data)
    self.onEvent(name, data)
end

function Game:Reset()
    self.state, self.started = "READY", false
    self.x, self.y, self.vy = Game.WIDTH / 2, 0, 0
    self.targetX, self.steer = nil, 0
    self.cam = 0
    self.time = 0
    self.score, self.count, self.bonuses = 0, 0, 0
    self.maxY = 0
    self.lanterns = {}
    self.topY, self.topX = Game.FIRST_Y - 70, Game.WIDTH / 2
    self.made = 0
    self.lastBonus = -10
    self:Fill()
end

local function Lerp(a, b, t) return a + (b - a) * math.max(0, math.min(1, t)) end

function Game:Rand(a, b)
    return a + (b - a) * self.random()
end

-- Adds lanterns above the highest one until the view (and a little more) is filled.
function Game:Fill()
    while self.topY < self.cam + Game.HEIGHT + 120 do
        local y
        if self.made == 0 then
            y = Game.FIRST_Y
        else
            local t = self.topY / Game.GAP_HEIGHT
            y = self.topY + self:Rand(Lerp(Game.GAP_START[1], Game.GAP_END[1], t), Lerp(Game.GAP_START[2], Game.GAP_END[2], t))
        end
        local lo = math.max(Game.MARGIN, self.topX - Game.REACH_X)
        local hi = math.min(Game.WIDTH - Game.MARGIN, self.topX + Game.REACH_X)
        local x = self:Rand(lo, hi)
        self.made = self.made + 1
        local bonus = self.made >= Game.BONUS_AFTER and self.made - self.lastBonus > 6
            and self.random(100) <= Game.BONUS_CHANCE
        if bonus then self.lastBonus = self.made end
        local sway = math.max(0, math.min(1, (y - Game.SWAY_HEIGHT) / Game.SWAY_HEIGHT)) * Game.SWAY_MAX
        local lantern = {
            baseX = x, x = x, y = y,
            r = Lerp(Game.R_START, Game.R_MIN, y / Game.GAP_HEIGHT),
            kind = bonus and "bonus" or "lantern",
            sway = sway, speed = self:Rand(0.8, 1.6), phase = self:Rand(0, math.pi * 2),
        }
        -- Swaying lanterns stay inside the field.
        lantern.baseX = math.max(Game.MARGIN + sway, math.min(Game.WIDTH - Game.MARGIN - sway, x))
        self.lanterns[#self.lanterns + 1] = lantern
        self.topY, self.topX = y, lantern.baseX
        self:Emit("spawn", lantern)
    end
end

-- Steering: a target x (the mouse) or a direction (-1, 0, 1: the keys); the last one given wins.
function Game:SetTarget(x)
    self.targetX = x and math.max(Game.MARGIN, math.min(Game.WIDTH - Game.MARGIN, x)) or nil
end

function Game:SetSteer(dir)
    self.steer = dir or 0
    if self.steer ~= 0 then self.targetX = nil end
end

function Game:Jump()
    if self.state ~= "READY" or self.y > 0 then return false end
    self.vy = Game.JUMP
    self.state = "PLAYING"
    if not self.started then
        self.started = true
        self:Emit("start")
    end
    self:Emit("jump")
    return true
end

function Game:Pause()
    if self.state == "PLAYING" or self.state == "READY" then
        self.paused, self.state = self.state, "PAUSED"
    end
end

function Game:Resume()
    if self.state == "PAUSED" then self.state, self.paused = self.paused or "PLAYING", nil end
end

function Game:Over(reason)
    self.state = "OVER"
    self:Emit("over", { score = self.score, count = self.count, height = math.floor(self.maxY / Game.METER), reason = reason })
end

function Game:MoveSideways(dt)
    local speed
    if self.steer ~= 0 then
        self.x = self.x + self.steer * Game.KEY_SPEED * dt
    elseif self.targetX then
        local d = self.targetX - self.x
        speed = Game.MOVE_SPEED * dt
        self.x = self.x + math.max(-speed, math.min(speed, d))
    end
    self.x = math.max(Game.MARGIN, math.min(Game.WIDTH - Game.MARGIN, self.x))
end

function Game:Update(dt)
    if self.state == "PAUSED" or self.state == "OVER" then return end
    self.time = self.time + dt
    for _, l in ipairs(self.lanterns) do
        l.x = l.baseX + l.sway * math.sin(self.time * l.speed + l.phase)
    end
    self:MoveSideways(dt)
    if self.state == "READY" then return end

    self.vy = self.vy - Game.GRAVITY * dt
    self.y = self.y + self.vy * dt
    self.maxY = math.max(self.maxY, self.y)

    for i = #self.lanterns, 1, -1 do
        local l = self.lanterns[i]
        local dx, dy = l.x - self.x, l.y - self.y
        local reach = l.r + Game.PLAYER_R
        if dx * dx + dy * dy <= reach * reach then
            table.remove(self.lanterns, i)
            self.count = self.count + 1
            local value
            if l.kind == "bonus" then
                self.bonuses = self.bonuses + 1
                value = self.score
                self.score = self.score * 2
                self.vy = Game.BONUS_BOUNCE
            else
                value = self.count * Game.POINTS
                self.score = self.score + value
                self.vy = Game.BOUNCE
            end
            self:Emit("bounce", { lantern = l, value = value, score = self.score, count = self.count })
            break
        end
    end

    -- The camera rises with the whelp and stays up.
    self.cam = math.max(self.cam, self.y - Game.HEIGHT * Game.CAMERA_AT + Game.GROUND)
    self:Fill()
    for i = #self.lanterns, 1, -1 do
        local l = self.lanterns[i]
        if l.y < self.cam - 60 then
            table.remove(self.lanterns, i)
            self:Emit("despawn", l)
        end
    end

    if self.y <= 0 then
        self.y, self.vy = 0, 0
        if self.count == 0 then
            -- Missed the first lantern: back on the ground, jump again.
            self.state = "READY"
            self:Emit("land")
        else
            self:Over("ground")
        end
    elseif self.cam > 0 and self.y < self.cam - Game.FALL_OUT then
        self:Over("fall")
    end
end

-- Screen position of a height (0 = top of the field).
function Game:ScreenY(y)
    return Game.HEIGHT - Game.GROUND - (y - self.cam)
end

function Game:Height()
    return math.floor(self.y / Game.METER)
end
