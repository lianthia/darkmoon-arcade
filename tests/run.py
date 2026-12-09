"""Runs the Lua tests on LuaJIT (Lua 5.1 semantics like WoW): python tests/run.py"""
import pathlib
import sys

from lupa import luajit21 as lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "DarkmoonArcade"


def main() -> int:
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    # Texts are not needed by the logic tests.
    lua.execute("ns = { AddStrings = function() end }")
    loader = lua.eval(
        "function(code, name) local f, err = loadstring(code, name); if not f then error(err) end; f('DarkmoonArcade', ns) end"
    )
    for rel in (
        "Games/MurlocBlast/Grid.lua",
        "Games/MurlocBlast/Levels.lua",
        "Games/MurlocBlast/Game.lua",
        "Games/FlappyGriffin/Game.lua",
        "Games/LanternLeap/Game.lua",
        "Games/JewelsOfUldum/Game.lua",
        "Games/GoblinSlots/Game.lua",
        "Games/Spellbounce/Maps.lua",
        "Games/Spellbounce/Talents.lua",
        "Games/Spellbounce/Game.lua",
        "Games/DarkmoonDeck/Game.lua",
        "Games/Mercenaries/Combat.lua",
        "Games/Mercenaries/Abilities.lua",
        "Games/Mercenaries/Mercs.lua",
        "Games/Mercenaries/Treasures.lua",
        "Games/Mercenaries/Enemies.lua",
        "Games/Mercenaries/Zones.lua",
        "Games/Mercenaries/Bounty.lua",
        "Games/Mercenaries/ItemData.lua",
        "Games/Mercenaries/Items.lua",
        "Games/Mercenaries/Enchanting.lua",
        "Games/Mercenaries/Quests.lua",
        "Games/Mercenaries/Dungeons.lua",
        "Games/Mercenaries/Seasonal.lua",
        "Games/BridgeArchitect/Physics.lua",
        "Games/BridgeArchitect/Levels.lua",
    ):
        loader((ADDON / rel).read_text(encoding="utf-8"), "@" + rel)

    # The cheapest known bridges, for the three star test of Goblin Bridge Architect.
    lua.execute("BRIDGE_BEST = (function() " + (ROOT / "tests" / "bridge_best.lua").read_text(encoding="utf-8") + " end)()")
    failures = 0
    for test_file in sorted((ROOT / "tests").glob("test_*.lua")):
        result = lua.execute(test_file.read_text(encoding="utf-8"))
        passed, failed = result
        failures += failed
        print(f"{test_file.name}: {passed} passed, {failed} failed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
