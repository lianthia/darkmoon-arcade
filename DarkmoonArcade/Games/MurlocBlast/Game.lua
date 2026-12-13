-- Game state and physics (pure logic, no WoW API).
-- Field coordinates: (0, 0) is the top-left corner of the playfield, y grows downwards.

local _, ns = ...

local MB = ns.MurlocBlast or {}
ns.MurlocBlast = MB

local Grid, Levels = MB.Grid, MB.Levels

local Game = {}
Game.__index = Game
MB.Game = Game

Game.COLS = 12
Game.RADIUS = 18
Game.VISIBLE_ROWS = 12
Game.WIDTH = Game.COLS * Game.RADIUS * 2
Game.DEATH_Y = Game.RADIUS * 2 + (Game.VISIBLE_ROWS - 1) * Game.RADIUS * math.sqrt(3)
Game.LAUNCH_Y = math.floor(Game.DEATH_Y + 44)
Game.HEIGHT = Game.LAUNCH_Y + 40
Game.SHOT_SPEED = 900
Game.BOMB_REACH = 1.6
Game.BOMB_EVERY = 3
Game.MIN_ANGLE = math.rad(8)
Game.HIT_FACTOR = 0.82
Game.MAX_COMBO = 5
-- Fair colours: a colour that would complete a group somewhere the player can shoot comes far more
-- often than one only buried out of reach; after PITY_AFTER shots without a pop, the bubble to shoot
-- is one that can pop (when the board has one). FAIR off gives the old even pick (for comparison).
Game.FAIR = true
Game.PITY_AFTER = 2
Game.AIM_SAMPLES = 72
Game.WEIGHT = { pop = 6, touch = 2, buried = 1 }

function Game.New(random)
    local g = setmetatable({}, Game)
    g.random = random or math.random
    g.grid = Grid.New(Game.COLS, Game.VISIBLE_ROWS + 1, Game.RADIUS)
    g.grid.maxColor = Levels.MAX_COLORS
    g.rowHeight = g.grid.rowHeight
    g.deathY = Game.DEATH_Y
    g.difficulty = "normal"
    g.guideLength = 900
    g.launchX = Game.WIDTH / 2
    g.launchY = Game.LAUNCH_Y
    g.angle = math.pi / 2
    g.state = "READY"
    g.score = 0
    g.level = 1
    g.drops = 0
    g.shotsUntilDrop = 0
    g.onEvent = function() end
    g.dry = 0
    return g
end

function Game:Emit(name, data)
    self.onEvent(name, data)
end

function Game:CeilingY()
    return self.drops * self.rowHeight
end

function Game:CellPosition(r, c)
    local x, y = self.grid:CellCenter(r, c)
    return x, y + self:CeilingY()
end

-- Where a shot can end up: the empty cells a shot lands in, over AIM_SAMPLES angles (cached until
-- the board changes).
function Game:LandingCells()
    if self.landingCache and self.landingCacheFor == self.boardVersion then return self.landingCache end
    local cells, seen = {}, {}
    local grid = self.grid
    local h = Game.RADIUS * 0.4
    for i = 0, Game.AIM_SAMPLES - 1 do
        local angle = Game.MIN_ANGLE + (math.pi - 2 * Game.MIN_ANGLE) * i / (Game.AIM_SAMPLES - 1)
        local body = { x = self.launchX, y = self.launchY, vx = math.cos(angle), vy = -math.sin(angle) }
        for _ = 1, 2000 do
            if self:Step(body, h) == "hit" then
                local r, c = grid:NearestEmpty(body.x, body.y - self:CeilingY())
                if r then
                    local k = r * 100 + c
                    if not seen[k] then
                        seen[k] = true
                        cells[#cells + 1] = { r, c, angle = angle }
                    end
                end
                break
            end
        end
    end
    self.landingCache, self.landingCacheFor = cells, self.boardVersion
    return cells
end

-- What each colour on the board can do from the reachable cells: "pop" (completes a group of three
-- or more), "touch" (lands next to its colour) or "buried" (only out of reach).
function Game:ColorOutlook()
    local grid = self.grid
    local out = {}
    for _, color in ipairs(grid:ColorsPresent()) do out[color] = "buried" end
    for _, cell in ipairs(self:LandingCells()) do
        local r, c = cell[1], cell[2]
        for _, n in ipairs(grid:Neighbors(r, c)) do
            local color = grid:Get(n[1], n[2])
            if out[color] == "buried" then out[color] = "touch" end
        end
        for color, state in pairs(out) do
            if state ~= "pop" then
                grid:Set(r, c, color)
                if #grid:FindGroup(r, c) >= 3 then out[color] = "pop" end
                grid:Set(r, c, nil)
            end
        end
    end
    return out
end

-- The next bubble's colour: weighted by what it can do on this board (see Game.FAIR).
function Game:PickColor()
    local colors = self.grid:ColorsPresent()
    if #colors == 0 then return 1 end
    if not Game.FAIR then return colors[self.random(#colors)] end
    local outlook = self:ColorOutlook()
    local total = 0
    for _, color in ipairs(colors) do total = total + Game.WEIGHT[outlook[color]] end
    local roll = self.random(total)
    for _, color in ipairs(colors) do
        roll = roll - Game.WEIGHT[outlook[color]]
        if roll <= 0 then return color end
    end
    return colors[#colors]
end

-- Bad-luck protection: after PITY_AFTER shots without a pop, the bubble to shoot can pop.
function Game:Pity()
    if not Game.FAIR or self.dry < Game.PITY_AFTER then return end
    local outlook = self:ColorOutlook()
    if outlook[self.current] == "pop" or outlook[self.next] == "pop" or self.current == Levels.BOMB then return end
    local popping = {}
    for _, color in ipairs(self.grid:ColorsPresent()) do
        if outlook[color] == "pop" then popping[#popping + 1] = color end
    end
    if #popping > 0 then self.current = popping[self.random(#popping)] end
end

function Game:StartLevel(level, keepScore)
    self.level = level
    if not keepScore then self.score = 0 end
    local meta = Levels.Load(self.grid, level, self.difficulty)
    self.guideLength = meta.guide
    self.dropInterval = meta.drop
    self.shotsUntilDrop = meta.drop
    self.drops = 0
    self.shots = 0
    self.combo = 0
    self.dry = 0
    self.shot = nil
    self.boardVersion = (self.boardVersion or 0) + 1
    self.current = self:PickColor()
    self.next = self:PickColor()
    self.state = "PLAYING"
    self:Emit("level", { level = level })
    self:Emit("board")
end

function Game:SetAim(angle)
    if angle < Game.MIN_ANGLE then angle = Game.MIN_ANGLE end
    if angle > math.pi - Game.MIN_ANGLE then angle = math.pi - Game.MIN_ANGLE end
    self.angle = angle
end

function Game:AimAt(x, y)
    local dx, dy = x - self.launchX, self.launchY - y
    if dy < 1 then dy = 1 end
    self:SetAim(math.atan2(dy, dx))
end

function Game:Swap()
    if self.state ~= "PLAYING" or self.shot then return end
    self.current, self.next = self.next, self.current
    self:Emit("swap")
end

function Game:Shoot()
    if self.state ~= "PLAYING" or self.shot then return end
    self.shot = {
        x = self.launchX,
        y = self.launchY,
        vx = math.cos(self.angle) * Game.SHOT_SPEED,
        vy = -math.sin(self.angle) * Game.SHOT_SPEED,
        color = self.current,
    }
    self.current = self.next
    self.next = self:PickColor()
    self.shots = self.shots + 1
    self:Emit("shoot", self.shot)
end

-- Advances a body by one substep. Returns "wall", "hit" or nil.
function Game:Step(body, h)
    local r = Game.RADIUS
    body.x = body.x + body.vx * h
    body.y = body.y + body.vy * h
    local bounced
    if body.x < r then
        body.x = 2 * r - body.x
        body.vx = -body.vx
        bounced = true
    elseif body.x > Game.WIDTH - r then
        body.x = 2 * (Game.WIDTH - r) - body.x
        body.vx = -body.vx
        bounced = true
    end
    if self:Collides(body.x, body.y) then return "hit" end
    if bounced then return "wall" end
end

function Game:Collides(x, y)
    local ceil = self:CeilingY()
    local localY = y - ceil
    if localY <= Game.RADIUS then return true end
    local grid = self.grid
    local limit = (grid.diameter * Game.HIT_FACTOR) ^ 2
    local approxRow = math.floor((localY - grid.radius) / grid.rowHeight + 0.5)
    for r = approxRow - 1, approxRow + 1 do
        if r >= 0 and r < grid.rows then
            local row = grid.cells[r]
            for c = 0, grid:RowWidth(r) - 1 do
                if row[c] then
                    local cx, cy = grid:CellCenter(r, c)
                    if (cx - x) ^ 2 + (cy - localY) ^ 2 < limit then return true end
                end
            end
        end
    end
    return false
end

function Game:Update(dt)
    if self.state ~= "PLAYING" or not self.shot then return end
    local shot = self.shot
    local distance = Game.SHOT_SPEED * dt
    local steps = math.max(1, math.ceil(distance / (Game.RADIUS * 0.4)))
    local h = dt / steps
    for _ = 1, steps do
        local result = self:Step(shot, h)
        if result == "wall" then
            self:Emit("bounce", shot)
        elseif result == "hit" then
            self:Land(shot)
            return
        end
    end
end

-- Polyline for the aim guide: start, wall bounces, end point.
function Game:Trace(maxLength)
    local body = {
        x = self.launchX,
        y = self.launchY,
        vx = math.cos(self.angle),
        vy = -math.sin(self.angle),
    }
    local points = { { body.x, body.y } }
    local h = Game.RADIUS * 0.4
    local travelled = 0
    while travelled < maxLength do
        local result = self:Step(body, h)
        travelled = travelled + h
        if result == "wall" then
            points[#points + 1] = { body.x, body.y }
        elseif result == "hit" then
            break
        end
    end
    points[#points + 1] = { body.x, body.y }
    return points
end

local function cellsToPayload(game, cells, colors)
    local payload = {}
    for i = 1, #cells do
        local x, y = game:CellPosition(cells[i][1], cells[i][2])
        payload[i] = { x = x, y = y, color = colors[i] }
    end
    return payload
end

function Game:RemoveCells(cells)
    local colors = {}
    for i = 1, #cells do
        colors[i] = self.grid:Get(cells[i][1], cells[i][2])
    end
    local payload = cellsToPayload(self, cells, colors)
    for i = 1, #cells do
        self.grid:Set(cells[i][1], cells[i][2], nil)
    end
    self.boardVersion = (self.boardVersion or 0) + 1
    return payload
end

function Game:CellsInReach(x, y, reach)
    local cells = {}
    local limit = reach * reach
    self.grid:Each(function(r, c)
        local cx, cy = self:CellPosition(r, c)
        if (cx - x) ^ 2 + (cy - y) ^ 2 <= limit then cells[#cells + 1] = { r, c } end
    end)
    return cells
end

function Game:AddScore(points)
    self.score = self.score + points
    self:Emit("score", { score = self.score, points = points })
end

function Game:Land(shot)
    self.shot = nil
    local grid = self.grid
    local r, c = grid:NearestEmpty(shot.x, shot.y - self:CeilingY())
    if not r then
        self:GameOver()
        return
    end
    grid:Set(r, c, shot.color)
    self.boardVersion = (self.boardVersion or 0) + 1
    local lx, ly = self:CellPosition(r, c)
    self:Emit("land", { r = r, c = c, x = lx, y = ly, color = shot.color })

    local cleared
    if shot.color == Levels.BOMB then
        cleared = self:CellsInReach(lx, ly, Game.BOMB_REACH * grid.diameter)
        self:Emit("explode", { x = lx, y = ly })
    elseif Levels.IsColor(shot.color) then
        cleared = grid:FindGroup(r, c)
        if #cleared < 3 then cleared = nil end
    end

    if cleared then
        self.dry = 0
        self.combo = math.min(self.combo + 1, Game.MAX_COMBO)
        local popped = self:RemoveCells(cleared)
        local popPoints = #popped * 10 * self.combo
        self:Emit("pop", { cells = popped, points = popPoints, combo = self.combo })
        local dropped = self:RemoveCells(grid:FindFloating())
        local dropPoints = 0
        if #dropped > 0 then
            dropPoints = 10 * 2 ^ math.min(#dropped, 10) * self.combo
            self:Emit("drop", { cells = dropped, points = dropPoints })
        end
        self:AddScore(popPoints + dropPoints)
        if self.combo % Game.BOMB_EVERY == 0 then
            self.next = Levels.BOMB
            self:Emit("bombReady")
        end
    else
        self.combo = 0
        self.dry = self.dry + 1
    end

    if #grid:ColorsPresent() == 0 then
        local leftovers = {}
        grid:Each(function(cr, cc) leftovers[#leftovers + 1] = { cr, cc } end)
        local stonePoints = 0
        if #leftovers > 0 then
            stonePoints = #leftovers * 50
            self:Emit("drop", { cells = self:RemoveCells(leftovers), points = stonePoints })
        end
        local par = 10 + self.level * 2
        local bonus = 500 + math.max(0, par - self.shots) * 100
        self:AddScore(bonus + stonePoints)
        self.state = "CLEAR"
        self:Emit("clear", { bonus = bonus, level = self.level })
        return
    end

    self.shotsUntilDrop = self.shotsUntilDrop - 1
    if self.shotsUntilDrop <= 0 then
        self.drops = self.drops + 1
        self.boardVersion = self.boardVersion + 1
        self.shotsUntilDrop = self.dropInterval
        self:Emit("ceiling", { drops = self.drops })
    elseif self.shotsUntilDrop <= 2 then
        self:Emit("warn", { shotsLeft = self.shotsUntilDrop })
    end

    if self:IsOverflowing() then
        self:GameOver()
        return
    end

    -- Never hand out a color that no longer exists on the board.
    local present = {}
    for _, color in ipairs(grid:ColorsPresent()) do present[color] = true end
    if not present[self.current] and self.current ~= Levels.BOMB then self.current = self:PickColor() end
    if not present[self.next] and self.next ~= Levels.BOMB then self.next = self:PickColor() end
    self:Pity()
    self:Emit("board")
end

function Game:IsOverflowing()
    return self.grid:LowestRow() + self.drops >= Game.VISIBLE_ROWS
end

function Game:GameOver()
    self.state = "OVER"
    self:Emit("over", { score = self.score, level = self.level })
end

function Game:Pause()
    if self.state == "PLAYING" then
        self.state = "PAUSED"
        self:Emit("pause")
    end
end

function Game:Resume()
    if self.state == "PAUSED" then
        self.state = "PLAYING"
        self:Emit("resume")
    end
end
