"""Rebuilds the built-in boss lists (CC.InstanceBossList) in Data_Era.lua, Data_Forever.lua and Data_TBC.lua
from the game data on wago.tools, for the clients with no Encounter Journal to read the bosses from.

    python3 tools/gen-bosses.py              (from the addon folder; downloads what isn't cached)
    python3 tools/gen-bosses.py --offline    (only the cached tables)
    python3 tools/gen-bosses.py --refresh    (download the tables again)

The builds are cdtl3-dev's (tools/spell-list-check/builds.json, beside this repo); the tables are cached in that
folder's cache/<build>/ (git-ignored), as its check.js does. Per client: every DungeonEncounter row whose map
(Map.InstanceType 1 = 5-player dungeon, 2 = raid) is an instance, keyed by its MapID (GetInstanceInfo's 8th
return), in OrderIndex order: { id = DungeonEncounter.ID (ENCOUNTER_START's ID), name = Name_lang, difficulty =
DifficultyID when it isn't 0 (0 = every difficulty) }; and, for the plan editor's instance picker, CC.InstanceInfo[map
ID] = { name = Map.MapName_lang, raid = true when Map.InstanceType is 2 }. The block between the "boss list begin" and
"boss list end" comments of each Data file is replaced; nothing else in the file is touched.
MoP Classic has the journal (its build has JournalEncounter), so it gets no list; Retail neither.
"""
import csv
import io
import json
import os
import sys
import time
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CHECK = os.path.abspath(os.path.join(ROOT, "..", "cdtl3-dev", "tools", "spell-list-check"))
if not os.path.isdir(CHECK):
    CHECK = "/Users/gwilkins/Source/cdtl3-dev/tools/spell-list-check"
CLIENTS = {"era": "Data_Era.lua", "forever": "Data_Forever.lua", "tbc": "Data_TBC.lua"}
TABLES = ["DungeonEncounter", "Map"]
SKIP_MAPS = {13}   # "Test Dungeon"
BEGIN = "-- boss list begin (tools/gen-bosses.py writes this block; edit the script, not the block)"
END = "-- boss list end"
MAX_AGE = 24 * 3600


def table_text(build, name, offline, refresh):
    folder = os.path.join(CHECK, "cache", build)
    path = os.path.join(folder, name + ".csv")
    fresh = os.path.exists(path) and time.time() - os.path.getmtime(path) < MAX_AGE
    if os.path.exists(path) and (offline or (fresh and not refresh)):
        with open(path, encoding="utf-8") as f:
            return f.read()
    if offline:
        sys.exit("no cached %s for %s (run without --offline)" % (name, build))
    url = "https://wago.tools/db2/%s/csv?build=%s" % (name, build)
    req = urllib.request.Request(url, headers={"User-Agent": "gen-bosses"})
    with urllib.request.urlopen(req, timeout=60) as res:
        text = res.read().decode("utf-8")
    os.makedirs(folder, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    return text


def rows(text):
    return list(csv.DictReader(io.StringIO(text)))


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def block(client, build, offline, refresh):
    maps = {int(r["ID"]): r for r in rows(table_text(build, "Map", offline, refresh))}
    by_map = {}
    for e in rows(table_text(build, "DungeonEncounter", offline, refresh)):
        mid = int(e["MapID"])
        m = maps.get(mid)
        if mid in SKIP_MAPS or not m or m["InstanceType"] not in ("1", "2"):
            continue
        by_map.setdefault(mid, []).append(e)
    lines = [BEGIN,
             "-- The bosses of each dungeon and raid of %s (no Encounter Journal), from build %s's DungeonEncounter" % (client["name"], build),
             "-- and Map tables: CC.InstanceBossList[instance map ID] = { { id = encounter ID, name, difficulty }, ... } in",
             "-- the game's order; a row with no difficulty is on every difficulty (Boss.lua picks the instance's).",
             "CC.InstanceBossList = {"]
    for mid in sorted(by_map):
        es = sorted(by_map[mid], key=lambda e: (int(e["OrderIndex"]), int(e["ID"])))
        lines.append("    [%d] = { -- %s" % (mid, maps[mid]["MapName_lang"]))
        for e in es:
            diff = int(e["DifficultyID"])
            extra = (", difficulty = %d" % diff) if diff else ""
            lines.append("        { id = %d, name = %s%s }," % (int(e["ID"]), lua_string(e["Name_lang"]), extra))
        lines.append("    },")
    lines.append("}")
    lines.append("-- Each of those instances' English name (Map.MapName_lang) and raid = true for a raid (Map.InstanceType 2): the plan")
    lines.append("-- editor's instance picker (PlanEditor.lua, Boss.lua CC:PlanInstances).")
    lines.append("CC.InstanceInfo = {")
    for mid in sorted(by_map):
        raid = ", raid = true" if maps[mid]["InstanceType"] == "2" else ""
        lines.append("    [%d] = { name = %s%s }," % (mid, lua_string(maps[mid]["MapName_lang"]), raid))
    lines.append("}")
    lines.append(END)
    return "\n".join(lines) + "\n", len(by_map), sum(len(v) for v in by_map.values())


def main():
    offline, refresh = "--offline" in sys.argv, "--refresh" in sys.argv
    with open(os.path.join(CHECK, "builds.json"), encoding="utf-8") as f:
        builds = {c["key"]: c for c in json.load(f)["clients"]}
    for key, fname in CLIENTS.items():
        client = builds[key]
        text, nmaps, nbosses = block(client, client["build"], offline, refresh)
        path = os.path.join(ROOT, fname)
        with open(path, encoding="utf-8", newline="") as f:
            src = f.read()
        if BEGIN in src and END in src:
            head, rest = src.split(BEGIN, 1)
            tail = rest.split(END, 1)[1].lstrip("\r\n")
            src = head + text + tail
        else:
            src = src.rstrip("\n") + "\n\n" + text
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(src)
        print("%s: %d instances, %d bosses (build %s)" % (fname, nmaps, nbosses, client["build"]))


if __name__ == "__main__":
    main()
