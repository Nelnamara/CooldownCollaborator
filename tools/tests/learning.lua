-- The raid lead view's learning lane: casts noted from the boss-mod bars on each pull, restarts merged,
-- hidden bars skipped, learning across pulls, short pulls ignored, the live bars kept and cleared, the best pull.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/learning.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[learning %s %s]", HARNESS_TOCFILE, FLAVOR))
CooldownCollaboratorDB = {}
LoadTOC(HARNESS_TOCFILE)
Login()
local db = CC.db
local function near(a, b) return a and math.abs(a - b) < 0.2 end

---------------------------------------------------------------- the first pull: 120 s
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
check("start: the encounter's start time is set", CC.encounterStart ~= nil and CC.encounterNow.id == 100)
CC:OnBossBar("bw", "Soul Tide", "Soul Tide", 30, nil)          -- BigWigs: text is the key
CC:OnBossBar("dbm", "id1", "Hush (1)", 45, "next")              -- DBM
Advance(10)
CC:OnBossBar("bw", "Soul Tide", "Soul Tide", 20.5, nil)        -- restarted: same cast (30 vs 30.5)
check("casts: noted per ability from the pull", CC.castsThisPull["Soul Tide"] and CC.castsThisPull["Hush"])
check("casts: a restart within 2 s is the same cast, replaced", #CC.castsThisPull["Soul Tide"] == 1
	and near(CC.castsThisPull["Soul Tide"][1], 30.5), CC.castsThisPull["Soul Tide"] and table.concat(CC.castsThisPull["Soul Tide"], ","))
check("casts: DBM's numbered bar is noted by its base name", near(CC.castsThisPull["Hush"][1], 45))
Advance(5)
CC:OnBossBar("bw", "Soul Tide (2)", "Soul Tide (2)", 70, nil)  -- the next cast: 85 s
check("casts: a later cast of the same ability is added", #CC.castsThisPull["Soul Tide"] == 2
	and near(CC.castsThisPull["Soul Tide"][2], 85))
CC:OnBossBar("bw", "pull", "Pull in", 10, nil)
check("casts: a pull timer is not a cast", CC.castsThisPull["Pull in"] == nil and CC.castsThisPull["Pull"] == nil)
local hidden0 = CC.hiddenBars
CC:OnBossBar("bw", "x", SECRET, 20, nil)
CC:OnBossBar("bw", "y", "Seen", SECRET, nil)
check("hidden: a hidden text or time is skipped and counted", CC.hiddenBars == hidden0 + 2 and CC.castsThisPull["Seen"] == nil
	and #ERRORS == 0, ERRORS[1])
check("bars: live bars are kept as plain numbers", CC.bossBars["Soul Tide"] and type(CC.bossBars["Soul Tide"].due) == "number"
	and CC.bossBars["Hush (1)"] and CC.bossBars["Pull in"] == nil)
Advance(31)   -- 46 s: Soul Tide (30.5) and Hush (45) have run out
CC:OnBossBarStop("bw", "Soul Tide")
check("bars: a stop clears it", CC.bossBars["Soul Tide"] == nil and CC.bossBars["Soul Tide (2)"] ~= nil)
CC:OnBossBarStop("dbm", "id1")
check("bars: DBM's stop by id clears its bar", CC.bossBars["Hush (1)"] == nil)
check("casts: a bar stopped after it ran out keeps its cast", #CC.castsThisPull["Soul Tide"] == 2 and #CC.castsThisPull["Hush"] == 1)
CC:OnBossBar("bw", "Rift", "Rift", 30, nil)                    -- due at 76 s
Advance(4)
CC:OnBossBarStop("bw", "Rift")                                   -- a phase change stops it at 50 s
check("casts: a bar stopped before it ran out takes its cast back", CC.castsThisPull["Rift"] == nil)
Advance(70)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
check("end: casts cleared, bars cleared, start cleared", next(CC.castsThisPull) == nil and next(CC.bossBars) == nil
	and CC.encounterStart == nil and CC.encounterNow == nil)
local known = CC:BossTimes(100, 16)
check("learn: the pull is learned", known and known.pulls == 1 and known.abilities["Soul Tide"] and #known.abilities["Soul Tide"].at == 2
	and near(known.abilities["Soul Tide"].at[1], 30.5) and near(known.abilities["Hush"].at[1], 45))
check("learn: a cast that never came is not learned", known and known.abilities["Rift"] == nil)

---------------------------------------------------------------- the second pull: times differ, learned as the mean
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
CC:OnBossBar("bw", "Soul Tide (2)", "Soul Tide", 50, nil)
Advance(30)
CC:OnBossBar("bw", "Soul Tide (2)", "Soul Tide", 25.5, nil)   -- the same bar started again before it ran out: corrected to 55.5 s
check("casts: a bar corrected before it ran out replaces its cast", #CC.castsThisPull["Soul Tide"] == 1
	and near(CC.castsThisPull["Soul Tide"][1], 55.5), table.concat(CC.castsThisPull["Soul Tide"] or {}, ","))
Advance(26)
CC:OnBossBar("bw", "Soul Tide (3)", "Soul Tide (3)", 30, nil)  -- the next cast: 86 s
Advance(14)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 1)
known = CC:BossTimes(100, 16)
check("learn: two pulls counted", known.pulls == 2)
local a = known.abilities["Soul Tide"]
check("learn: each cast is the mean of the pulls (sorted lists)", a and near(a.at[1], (30.5 + 55.5) / 2) and near(a.at[2], (85 + 86) / 2),
	a and table.concat(a.at, ","))

---------------------------------------------------------------- a short pull
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
CC:OnBossBar("bw", "Reset Bar", "Reset Bar", 5, nil)
Advance(8)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
known = CC:BossTimes(100, 16)
check("short: a pull under 15 s teaches nothing", known.pulls == 2 and known.abilities["Reset Bar"] == nil
	and next(CC.castsThisPull) == nil)

---------------------------------------------------------------- no difficulty asked (a plan for any difficulty, a picked instance)
CC:LearnBossTimes(100, 14, { ["Hush"] = { 40 } })
check("any difficulty: the difficulty with the most pulls", CC:BossTimes(100, nil) == CC:BossTimes(100, 16))
CC.nextBoss = { id = 100, difficulty = 14 }
check("any difficulty: the one about to be pulled first", CC:BossTimes(100, nil) == CC:BossTimes(100, 14))
CC.nextBoss = nil
check("any difficulty: a boss never pulled has none", CC:BossTimes(999, nil) == nil)
CC.db.bossTimes[100][14] = nil

---------------------------------------------------------------- bars outside a fight
CC:OnBossBar("bw", "Out", "Out", 30, nil)
check("outside: no cast noted, the live bar kept", CC.castsThisPull["Out"] == nil and CC.bossBars["Out"] ~= nil)
CC:OnBossBarStop("bw", nil)
check("outside: a mod's stop-all clears its bars", next(CC.bossBars) == nil)

---------------------------------------------------------------- the best pull
db.pulls = {}
local now = time()
local function pull(at, success, length) db.pulls[#db.pulls + 1] = { at = at, encounter = 7, difficulty = 16, success = success, length = length } end
check("best: no pulls, nil", CC:BestPull(7, 16) == nil)
pull(now - 300, false, 100); pull(now - 200, false, 240); pull(now - 100, false, 90)
check("best: no kill, the longest wipe", CC:BestPull(7, 16).length == 240)
pull(now - 60, true, 200); pull(now - 30, true, 180)
check("best: kills beat wipes, the newest kill wins", CC:BestPull(7, 16).length == 180 and CC:BestPull(7, 16).success)
pull(now - 10, false, 400)
check("best: a later longer wipe doesn't beat a kill", CC:BestPull(7, 16).success)
check("best: another boss or difficulty has none", CC:BestPull(8, 16) == nil and CC:BestPull(7, 15) == nil)

---------------------------------------------------------------- /cdc bosstimes
local lines = {}
local oldPrint = print
print = function(...) local t = {}; for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end; lines[#lines + 1] = table.concat(t, " ") end
CC.nextBoss = nil; CC.lastPull = nil
SlashCmdList.COOLDOWNCOLLABORATOR("bosstimes")
local none = #lines
CC.nextBoss = { id = 100, difficulty = 16 }
SlashCmdList.COOLDOWNCOLLABORATOR("bosstimes")
print = oldPrint
check("bosstimes: no boss says so", none == 1)
check("bosstimes: a header with the pulls and one line per cast", #lines == none + 1 + #CC:BossCastList(100, 16)
	and lines[none + 1]:find("2", 1, true) and #CC:BossCastList(100, 16) == 3, #lines)

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT learning %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
