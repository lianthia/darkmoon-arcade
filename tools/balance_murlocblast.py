"""Murloc Blast: how much do the bubble colours decide? A decent autopilot plays levels 1..N on every
difficulty with many seeds, once with the old even colour pick and once with the fair one (Game.FAIR).

    python tools/balance_murlocblast.py [levels] [seeds]
"""
import pathlib
import sys

from lupa import luajit21 as lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "DarkmoonArcade"

BOT = r"""
local Game, Levels = ns.MurlocBlast.Game, ns.MurlocBlast.Levels

-- Value of shooting `color` into landing cell (r, c): popping groups first (bigger, and what falls
-- with them), else next to its own colour, high up rather than low.
local function Value(game, color, r, c)
    local grid = game.grid
    grid:Set(r, c, color)
    local group = #grid:FindGroup(r, c)
    local value
    if color == Levels.BOMB then
        value = 200
    elseif group >= 3 then
        local saved = {}
        for _, cell in ipairs(grid:FindGroup(r, c)) do
            saved[#saved + 1] = cell
            grid:Set(cell[1], cell[2], nil)
        end
        local falling = #grid:FindFloating()
        for _, cell in ipairs(saved) do grid:Set(cell[1], cell[2], color) end
        value = 100 + group * 10 + falling * 15
    else
        value = group * 8 - r * 2
    end
    grid:Set(r, c, nil)
    return value
end

local function Best(game, color)
    local best, bestAngle
    for _, cell in ipairs(game:LandingCells()) do
        local v = Value(game, color, cell[1], cell[2])
        if not best or v > best then best, bestAngle = v, cell.angle end
    end
    return best or -1e9, bestAngle or math.pi / 2
end

function PlayLevel(level, difficulty, seed, fair)
    Game.FAIR = fair
    local s = seed
    local rng = function(n)
        s = (s * 16807) % 2147483647
        if n then return (s % n) + 1 end
        return s / 2147483647
    end
    local game = Game.New(rng)
    game.difficulty = difficulty
    game:StartLevel(level)
    local shots = 0
    while game.state == "PLAYING" and shots < 300 do
        local v1, a1 = Best(game, game.current)
        local v2, a2 = Best(game, game.next)
        if v2 > v1 + 5 then
            game:Swap()
            a1 = a2
        end
        game:SetAim(a1)
        game:Shoot()
        shots = shots + 1
        local ticks = 0
        while game.shot and ticks < 2000 do game:Update(1 / 60); ticks = ticks + 1 end
    end
    return game.state == "CLEAR", shots
end
"""


def main():
    levels = int(sys.argv[1]) if len(sys.argv) > 1 else 20
    seeds = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("ns = { AddStrings = function() end }")
    loader = lua.eval("function(code, name) local f, err = loadstring(code, name); if not f then error(err) end; f('DarkmoonArcade', ns) end")
    for rel in ("Games/MurlocBlast/Grid.lua", "Games/MurlocBlast/Levels.lua", "Games/MurlocBlast/Game.lua"):
        loader((ADDON / rel).read_text(encoding="utf-8"), "@" + rel)
    lua.execute(BOT)
    play = lua.globals().PlayLevel
    print(f"levels 1-{levels}, {seeds} seeds each: share of levels cleared (spread between seeds)")
    for difficulty in ("easy", "normal", "hard"):
        for fair in (False, True):
            wins, per_level = 0, []
            for level in range(1, levels + 1):
                won = sum(1 for seed in range(1, seeds + 1) if play(level, difficulty, seed * 7919 + level, fair)[0])
                per_level.append(won / seeds)
                wins += won
            # How much luck decides: levels where some seeds win and others lose.
            coin = sum(1 for p in per_level if 0 < p < 1)
            hardest = sorted(range(levels), key=lambda i: per_level[i])[:3]
            print(f"  {difficulty:6s} {'fair' if fair else 'old ':4s}  cleared {wins / (levels * seeds):5.1%}  "
                  f"luck-decided levels {coin:2d}/{levels}  hardest: "
                  + ", ".join(f"L{i + 1} {per_level[i]:.0%}" for i in hardest))
    return 0


if __name__ == "__main__":
    sys.exit(main())
