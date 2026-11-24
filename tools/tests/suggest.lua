-- The plan editor's engine (PlanSuggest.lua, raid lead lane E): a boss's casts as slots (learned times, or the
-- Adventure Guide's abilities while none are learned), the group's raid cooldowns, ranked suggestions (back in
-- time, fewest uses, the bigger spell on a Deadly cast), Fill it for me with locks and a seed, Take turns, a plan
-- from a pull, last week's plan fixed for tonight, the late check, the editor's lines, and Angry Assignments and
-- MRT notes read into rows (pasted, and from the addons' own saved text).
-- node tools/tests/run.js <addon folder> <interface> tools/tests/suggest.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[suggest %s %s]", HARNESS_TOCFILE, FLAVOR))

LoadTOC(HARNESS_TOCFILE)
Login()
local db = CC.db
check("load and login: no Lua errors", #ERRORS == 0, ERRORS[1])
check("the engine is there", type(CC.PlanSlots) == "function" and type(CC.SuggestFor) == "function"
	and type(CC.FillPlan) == "function" and type(CC.RematchPlan) == "function" and type(CC.ReadNote) == "function")

local function full(n) return n .. "-Realm" end
local function Raid(list)
	GROUP = {}
	STUB_IN_RAID = #list >= 5
	for i, m in ipairs(list) do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = m[1], realm = "Realm", class = m[2],
			guid = string.format("Player-1-7%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
end
local function Solo() GROUP = {}; STUB_IN_RAID = false; FireEvent("GROUP_ROSTER_UPDATE") end

---------------------------------------------------------------- the group's raid cooldowns, from the real data
local hasLust = false
for _, d in pairs(CC.SpellData) do if d.kind == "lust" then hasLust = true end end
Raid({ { "Kaelra", "SHAMAN" }, { "Liora", "PALADIN" }, { "Brakka", "WARRIOR" }, { "Fenwyn", "DRUID" },
	{ "Seraphine", "PRIEST" }, { "Vexis", "WARLOCK" } })
local real = CC:RaidCooldownPool()
local okKinds, okOwners = true, true
for _, e in ipairs(real) do
	if not (e.kind == "raid" or e.kind == "external" or e.kind == "lust") then okKinds = false end
	local info = CC.roster[e.player]
	if not info or info.class ~= CC.SpellData[e.spellID].class then okOwners = false end
end
check("pool: the group's spells of kinds raid, external and lust", #real > 0 and okKinds, #real)
check("pool: each with an owner in the group of the spell's class", okOwners)
check("pool: in order (kind, spell, player) and numbered", real[1] and real[1].order == 1 and real[#real].order == #real)
local slots0 = CC:PlanSlots(nil)
check("slots: the pull first where this client has a lust, nothing else with no boss",
	(hasLust and #slots0 == 1 and slots0[1].pull and slots0[1].kind == "lust") or (not hasLust and #slots0 == 0), #slots0)

---------------------------------------------------------------- a made-up raid and boss
local function Spell(id, name, class, kind, cd) CC.SpellData[id] = { name = name, class = class, kind = kind, duration = cd, icon = 134400 } end
Spell(990001, "Spirit Link", "SHAMAN", "raid", 180)
Spell(990002, "Aura Mastery", "PALADIN", "raid", 180)
Spell(990003, "Rally", "WARRIOR", "raid", 180)
Spell(990004, "Tranq", "DRUID", "raid", 180)
Spell(990005, "Darkness", "WARLOCK", "raid", 300)
Spell(990011, "Pain Supp", "PRIEST", "external", 180)
Spell(990012, "Sacrifice", "PALADIN", "external", 120)
Spell(990013, "Ironbark", "DRUID", "external", 90)
Spell(990021, "Lust", "SHAMAN", "lust", 600)
Spell(990031, "Shield Wall", "WARRIOR", "personal", 180)
hasLust = true   -- the made-up raid has one on every client
local SLT, AM, RALLY, TRANQ, DARK, PS, SAC, BARK, LUST, WALL = 990001, 990002, 990003, 990004, 990005, 990011, 990012, 990013, 990021, 990031
local POOL = {}
for _, e in ipairs({ { SLT, "Kaelra" }, { AM, "Liora" }, { RALLY, "Brakka" }, { TRANQ, "Fenwyn" }, { DARK, "Vexis" },
	{ PS, "Seraphine" }, { SAC, "Liora" }, { BARK, "Fenwyn" }, { LUST, "Kaelra" } }) do
	local d = CC.SpellData[e[1]]
	POOL[#POOL + 1] = { spellID = e[1], player = full(e[2]), class = d.class, kind = d.kind, duration = d.duration,
		name = d.name, order = #POOL + 1 }
end

local BOSS, HC = 2902, 15
CC:LearnBossTimes(BOSS, HC, { ["Hollow Wail"] = { 45, 105, 165, 225 }, ["Shattering Grasp"] = { 90, 170, 250 },
	["Soul Tide"] = { 120, 195 } })
CC:LearnBossTimes(BOSS, 16, { ["Hollow Wail"] = { 40 } })
CC:LearnBossTimes(BOSS, 16, { ["Hollow Wail"] = { 40 } })

local function find(slots, label) for i, s in ipairs(slots) do if s.label == label then return s, i end end end

---------------------------------------------------------------- slots
local slots = CC:PlanSlots(BOSS, HC)
local labels = {}
for _, s in ipairs(slots) do labels[#labels + 1] = s.label end
check("slots: the pull, then every learned cast in fight order", #slots == 10 and slots[1].pull and slots[2].label == "Hollow Wail (1)"
	and slots[3].label == "Shattering Grasp (1)" and slots[10].label == "Shattering Grasp (3)", table.concat(labels, ", "))
local st1 = find(slots, "Soul Tide (1)")
check("slots: a learned cast carries its time and its timer text", st1 and st1.t == 120 and st1.timer == "Soul Tide (1)"
	and st1.text == "Soul Tide" and st1.n == 1)
check("slots: without the Adventure Guide every cast takes a raid cooldown", slots[3].kind == "raid" and slots[2].kind == "raid")
CC.BossAbilities = function(_, boss)
	if boss == BOSS or boss == 3000 then
		return { { name = "Hollow Wail", tags = { "Healer" } }, { name = "Shattering Grasp", roles = { tank = true } },
			{ name = "Soul Tide", spellID = 1, flags = { healer = true, deadly = true, magic = true } } }
	end
end
slots = CC:PlanSlots(BOSS, HC)
check("slots: with the Adventure Guide, a Tank cast takes an external", find(slots, "Shattering Grasp (2)").kind == "external"
	and find(slots, "Hollow Wail (2)").kind == "raid")
check("slots: role marks read from a list or a set (tags, roles, flags)", find(slots, "Soul Tide (2)").tags.deadly and find(slots, "Soul Tide (2)").tags.healer
	and find(slots, "Hollow Wail (1)").tags.healer and find(slots, "Shattering Grasp (1)").tags.tank)
local fresh = CC:PlanSlots(3000, HC)
check("slots: nothing learned yet: the abilities, each on its first cast, waiting for a pull",
	#fresh == (hasLust and 4 or 3) and fresh[#fresh].label == "Soul Tide" and fresh[#fresh].timer == "Soul Tide (1)"
	and fresh[#fresh].t == nil and fresh[#fresh].waits, #fresh)
local any = CC:PlanSlots(BOSS, nil)
check("slots: a plan for any difficulty uses the difficulty with the most pulls (16: two, 15: one)",
	#any == (hasLust and 2 or 1) and find(any, "Hollow Wail (1)") and find(any, "Hollow Wail (1)").t == 40, #any)

---------------------------------------------------------------- suggestions
local hw1, hw2, tide1, grasp1 = find(slots, "Hollow Wail (1)"), find(slots, "Hollow Wail (2)"), find(slots, "Soul Tide (1)"), find(slots, "Shattering Grasp (1)")
local list = CC:SuggestFor({ rows = {} }, hw1, { pool = POOL, slots = slots })
check("suggest: a Healer cast offers the raid cooldowns only", #list == 5 and list[1].kind == "raid", #list)
check("suggest: none used yet, so the pool's order", list[1].spellID == SLT and list[1].back and list[1].uses == 0
	and list[1].why == "not used yet")
local plan = { rows = { { timer = "Hollow Wail (1)", player = full("Kaelra"), spellID = SLT } }, boss = BOSS, difficulty = HC }
list = CC:SuggestFor(plan, hw2, { pool = POOL, slots = slots })
check("suggest: a spell used 60 s before (cooldown 180) isn't back: last", list[#list].spellID == SLT and not list[#list].back
	and list[#list].why == "not back" and list[1].back)
plan.rows[2] = { at = 300, player = full("Liora"), spellID = AM }
list = CC:SuggestFor(plan, hw2, { pool = POOL, slots = slots })
check("suggest: a spell already used once ranks after the unused ones", list[3].spellID ~= AM and list[4].spellID == AM
	and list[4].uses == 1 and list[4].why == "used 1 time", list[4].spellID)
list = CC:SuggestFor({ rows = {} }, tide1, { pool = POOL, slots = slots })
check("suggest: on a Deadly cast the bigger spell (the longer cooldown) first", list[1].spellID == DARK and list[1].big
	and list[1].why == "big heal" and not list[2].big)
list = CC:SuggestFor({ rows = {} }, grasp1, { pool = POOL, slots = slots })
check("suggest: a Tank cast offers externals", #list == 3 and list[1].kind == "external")
list = CC:SuggestFor({ rows = {} }, hw1, { pool = POOL, slots = slots, absent = { "Kaelra" } })
check("suggest: a player not in the raid is left out (a short name matches)", #list == 4 and list[1].spellID ~= SLT)
list = CC:SuggestFor({ rows = {} }, slots[1], { pool = POOL, slots = slots })
check("suggest: the pull offers the lust", hasLust and (#list == 1 and list[1].spellID == LUST) or not hasLust)
list = CC:SuggestFor(plan, find(slots, "Hollow Wail (1)"), { pool = POOL, slots = slots, skipRow = 1 })
check("suggest: the slot's own call left out of the check when changing it", list[1].spellID == SLT and list[1].uses == 0)

---------------------------------------------------------------- Fill it for me
local filled = CC:FillPlan({ rows = {}, boss = BOSS, difficulty = HC, bossName = "Vexmora" }, slots, { pool = POOL })
local late, nLate = CC:PlanLateRows(filled, slots)
local onPull
for _, r in ipairs(filled.rows) do if r.at == 0 and r.spellID == LUST then onPull = true end end
check("fill: every cast with something back gets a call, none late", #filled.rows >= 9 and nLate == 0, #filled.rows .. " rows, " .. nLate .. " late")
check("fill: the plan keeps its boss, difficulty and name", filled.boss == BOSS and filled.difficulty == HC and filled.bossName == "Vexmora")
check("fill: the lust on the pull", onPull or not hasLust)
local firstWail
for _, r in ipairs(filled.rows) do if r.timer == "Hollow Wail (1)" then firstWail = r end end
check("fill: the Deadly Soul Tide takes the big one", (function()
	for _, r in ipairs(filled.rows) do if r.timer == "Soul Tide (1)" then return r.spellID == DARK end end
end)())
local again = CC:FillPlan(filled, slots, { pool = POOL, seed = 1 })
local againWail
for _, r in ipairs(again.rows) do if r.timer == "Hollow Wail (1)" then againWail = r end end
check("fill again: another seed takes another of the tied spells", firstWail and againWail and firstWail.spellID ~= againWail.spellID,
	tostring(firstWail and firstWail.spellID) .. " / " .. tostring(againWail and againWail.spellID))
local lockAt
for i, r in ipairs(again.rows) do if r.timer == "Soul Tide (2)" then lockAt = i end end
again.rows[lockAt] = { timer = "Soul Tide (2)", player = full("Brakka"), spellID = RALLY }
local kept, keptIndex = CC:FillPlan(again, slots, { pool = POOL, seed = 2, locked = { [lockAt] = true } })
local keptRow
for i in pairs(keptIndex) do keptRow = kept.rows[i] end
check("fill again: a locked call stays, and its new place is given", keptRow and keptRow.timer == "Soul Tide (2)"
	and keptRow.spellID == RALLY and keptRow.player == full("Brakka"))
local rally = 0
for _, r in ipairs(kept.rows) do if r.spellID == RALLY then rally = rally + 1 end end
local _, nLate2 = CC:PlanLateRows(kept, slots)
check("fill again: the rest is redone around the locked call (still none late)", nLate2 == 0 and rally >= 1, nLate2)
local noKael = CC:FillPlan({ rows = {}, boss = BOSS, difficulty = HC }, slots, { pool = POOL, absent = { full("Kaelra") } })
local usesKael = false
for _, r in ipairs(noKael.rows) do if r.player == full("Kaelra") then usesKael = true end end
check("fill: nobody who isn't in the raid", not usesKael)

---------------------------------------------------------------- take turns
local abilities = CC:PlanAbilities(slots)
check("abilities: each once, in fight order, with its count", abilities[1].text == "Hollow Wail" and abilities[1].count == 4
	and abilities[3].text == "Soul Tide" and abilities[3].count == 2)
local turns, gaps = CC:TakeTurns({ rows = { { timer = "Hollow Wail (2)", player = full("Brakka"), spellID = RALLY },
	{ timer = "Soul Tide (1)", player = full("Vexis"), spellID = DARK } }, boss = BOSS, difficulty = HC }, slots, "Hollow Wail",
	{ { spellID = AM, player = full("Liora") }, { spellID = SLT, player = full("Kaelra") } })
local got = {}
for _, r in ipairs(turns.rows) do
	if r.timer and r.timer:find("Hollow Wail", 1, true) then got[r.timer] = CC.SpellData[r.spellID].name end
end
check("take turns: Aura Mastery, Spirit Link, then a gap (neither back), then Aura Mastery",
	got["Hollow Wail (1)"] == "Aura Mastery" and got["Hollow Wail (2)"] == "Spirit Link" and got["Hollow Wail (3)"] == nil
	and got["Hollow Wail (4)"] == "Aura Mastery" and gaps == 1, gaps)
local keptTide = false
for _, r in ipairs(turns.rows) do if r.timer == "Soul Tide (1)" and r.spellID == DARK then keptTide = true end end
check("take turns: the ability's old calls go, the others stay", keptTide and #turns.rows == 4, #turns.rows)

---------------------------------------------------------------- from a pull
local pull = { at = time(), encounter = BOSS, difficulty = HC, boss = "Vexmora", success = false, length = 260, entries = {
	{ t = 3, owner = full("Kaelra"), spellID = LUST }, { t = 44, owner = full("Liora"), spellID = AM },
	{ t = 93, owner = full("Seraphine"), spellID = PS }, { t = 118, owner = full("Fenwyn"), spellID = TRANQ },
	{ t = 124, owner = full("Kaelra"), spellID = SLT }, { t = 300, owner = full("Brakka"), spellID = RALLY },
	{ t = 50, owner = full("Brakka"), spellID = WALL } } }
local fromPull, left = CC:PlanFromPull(pull, slots)
local on = {}
for _, r in ipairs(fromPull.rows) do on[#on + 1] = (r.timer or ("at " .. tostring(r.at))) .. "=" .. CC.SpellData[r.spellID].name end
check("from a pull: each cooldown on the nearest cast of its kind within 8 s; two on one cast both stay",
	#fromPull.rows == (hasLust and 5 or 4) and table.concat(on, ";"):find("Hollow Wail (1)=Aura Mastery", 1, true)
	and table.concat(on, ";"):find("Shattering Grasp (1)=Pain Supp", 1, true)
	and table.concat(on, ";"):find("Soul Tide (1)=Tranq;Soul Tide (1)=Spirit Link", 1, true), table.concat(on, "; "))
check("from a pull: a cooldown with no cast near is left out; a personal one isn't counted",
	#left == (hasLust and 1 or 2) and left[#left].entry.spellID == RALLY, #left)
check("from a pull: the plan is for the pull's boss", fromPull.boss == BOSS and fromPull.difficulty == HC and fromPull.bossName == "Vexmora")
local offPlan = CC:PlanFromPull(pull, slots, { off = { [2] = true } })
check("from a pull: an unticked one stays out", #offPlan.rows == #fromPull.rows - 1)
db.pulls = {}
CC:KeepPull(pull)
local newer = { encounter = BOSS, difficulty = HC, boss = "Vexmora", length = 100, entries = {} }
CC:KeepPull(newer)
local realBest = CC.BestPull
CC.BestPull = nil   -- the fallback, as on a copy without lane D's BestPull
check("the pull to start from: the newest kept one", CC:PlanPull(BOSS, HC) and CC:PlanPull(BOSS, HC).length == 100)
CC.BestPull = function(_, boss) if boss == BOSS then return pull end end
check("the pull to start from: the best pull, when there is a pick", CC:PlanPull(BOSS, HC) == pull)
CC.BestPull = realBest
CC.BestPull = nil

---------------------------------------------------------------- last week's plan, fixed for tonight
local lastWeek = { boss = BOSS, difficulty = HC, rows = {
	{ timer = "Hollow Wail (1)", player = full("Liora"), spellID = AM },
	{ timer = "Hollow Wail (2)", player = full("Kaelra"), spellID = SLT },
	{ timer = "Shattering Grasp (1)", player = full("Seraphine"), spellID = PS },
	{ timer = "Shattering Grasp (2)", player = "Liora", spellID = SAC } } }
local here = { full("Kaelra"), full("Brakka"), full("Fenwyn"), full("Seraphine"), full("Vexis") }
local fixed, swaps, missing = CC:RematchPlan(lastWeek, here, { slots = slots, pool = POOL })
check("rematch: calls of players who are here stay", fixed.rows[2].spellID == SLT and fixed.rows[3].spellID == PS and not swaps[2])
check("rematch: an absent player's call goes to someone here, same kind, back in time",
	swaps[1] and swaps[1].player == full("Liora") and fixed.rows[1].player ~= full("Liora") and fixed.rows[1].spellID ~= SLT
	and CC.SpellData[fixed.rows[1].spellID].kind == "raid" and fixed.rows[1].timer == "Hollow Wail (1)",
	tostring(fixed.rows[1].spellID))
check("rematch: a short name in the plan counts as that player", swaps[4] and fixed.rows[4].spellID == BARK)
check("rematch: the old rows aren't touched", lastWeek.rows[1].player == full("Liora") and next(missing) == nil)
local _, _, none = CC:RematchPlan(lastWeek, { full("Kaelra") }, { slots = slots, pool = POOL })
check("rematch: a call nobody here can take is marked and kept", none[1] and none[3])
db.plans = {
	Old = { rows = {}, boss = BOSS, difficulty = HC, at = 100 },
	Newer = { rows = {}, boss = BOSS, difficulty = HC, at = 200 },
	Other = { rows = {}, boss = 999, at = 300 },
	Mythic = { rows = {}, boss = BOSS, difficulty = 16, at = 400 } }
check("last week's plan: the newest saved for this boss and difficulty", CC:LastPlanFor(BOSS, HC) == "Newer")

---------------------------------------------------------------- the late check and the editor's lines
local twice = { boss = BOSS, difficulty = HC, rows = {
	{ timer = "Hollow Wail (2)", player = full("Liora"), spellID = AM },
	{ timer = "Hollow Wail (1)", player = full("Liora"), spellID = AM },
	{ at = 30, player = full("Brakka"), spellID = RALLY },
	{ timer = "Big Wave (2)", player = full("Fenwyn"), spellID = TRANQ } } }
local lateRows, n = CC:PlanLateRows(twice, slots)
check("late: the later of two uses within the cooldown won't be back", lateRows[1] and not lateRows[2] and n == 1)
local lines = CC:PlanLines(twice, slots)
check("lines: every slot (empty or not) and the calls on no slot", #lines == #slots + 2, #lines)
check("lines: the casts in fight order, then the calls on no cast by time, no time last", lines[1].slot == 1
	and lines[2].slot == 2 and lines[2].row == 2 and lines[#slots + 1].row == 3 and lines[#slots + 1].free
	and lines[#lines].row == 4 and lines[#lines].slot == nil and lines[#lines].t == nil)
local added = CC:NewPlanCall(twice, slots, POOL)
check("a new call: 30 s after the last timed call, the first raid cooldown not used yet", added and added.at == 135
	and added.spellID == SLT and added.player == full("Kaelra"), added and (added.at .. " " .. added.spellID))
local first = CC:NewPlanCall({ rows = {} }, {}, POOL)
check("a new call with none: 0:10", first and first.at == 10 and first.spellID == SLT)
check("a new call with nobody to make it: none", CC:NewPlanCall({ rows = {} }, {}, {}) == nil)
check("next empty: after a slot, skipping the skipped", CC:NextEmptySlot(twice, slots, 2, { ["Shattering Grasp (1)"] = true }) == 5)
check("next empty: from the top when none is after", CC:NextEmptySlot(twice, slots, 10) == 1)
check("save: under a name, with the boss", CC:SaveEditorPlan("  Vex HC ", filled) and db.plans["Vex HC"]
	and db.plans["Vex HC"].boss == BOSS and #db.plans["Vex HC"].rows == #filled.rows and db.plans["Vex HC"].rows[1] ~= filled.rows[1])
check("save: no name, no save", not CC:SaveEditorPlan("  ", filled))

---------------------------------------------------------------- Angry Assignments and MRT
local AA = table.concat({
	"Vexmora - Healer CDs",
	"{skull} On pull: Kaelra {spell 990021}",
	"Hollow Wail 1: Liora {spell 990002}",
	"2:30 Seraphine {spell 990011}",
	"|cffff0000Brakka|r {SPELL 990003} on soul tide 2",
	"Juniper {spell 990004} when it gets bad",
	"Kaelra {spell 12345678} 1:00",
	"Liora || {spell 990012} Shattering Grasp (3)",
}, "\n")
Solo()
local rows, notes = CC:ReadNote("aa", AA, BOSS, { slots = slots })
local text = {}
for _, r in ipairs(rows) do text[#text + 1] = (r.timer or ("at " .. r.at)) .. "=" .. r.player .. ":" .. CC.SpellData[r.spellID].name end
check("AA: a time at the start, an ability and its number, and \"on pull\"", #rows == (hasLust and 5 or 4)
	and table.concat(text, ";"):find("Hollow Wail (1)=Liora:Aura Mastery;at 150=Seraphine:Pain Supp;Soul Tide (2)=Brakka:Rally", 1, true),
	table.concat(text, "; "))
check("AA: on pull is the pull", not hasLust or (rows[1].at == 0 and rows[1].spellID == LUST))
check("AA: colours and a typed pipe don't hide a name", table.concat(text, ";"):find("Shattering Grasp (3)=Liora:Sacrifice", 1, true))
check("AA: no time and an untracked spell are noted", #notes == 2 and notes[1]:find("Juniper", 1, true)
	and notes[2]:find("12345678", 1, true), table.concat(notes, " | "))
local MRT = table.concat({
	"{time:0:03}Kaelra {spell:990021}",
	"{time:1:30}Liora {spell:990002}",
	"{time:0:00,p2}Seraphine {spell:990011}",
	"{time:75} Brakka {spell:990003:16}",
	"just a line",
	"Fenwyn {spell:990004}",
}, "\r\n")
rows, notes = CC:ReadNote("mrt", MRT, BOSS, { slots = slots })
check("MRT: {time:m:ss} and {time:ss}, with {spell:ID}", #rows == 3 and rows[1].at == 3 and rows[2].at == 90 and rows[3].at == 75
	and rows[3].spellID == RALLY and rows[1].timer == nil, #rows)
check("MRT: a time from a phase and a line with no time are noted", #notes == 2 and notes[1]:find("phase 2", 1, true), table.concat(notes, " | "))
Raid({ { "Kaelra", "SHAMAN" }, { "Liora", "PALADIN" }, { "Brakka", "WARRIOR" }, { "Fenwyn", "DRUID" }, { "Seraphine", "PRIEST" } })
rows, notes = CC:ReadNote("aa", "1:00 Juniper {spell 990004}\n1:10 Brakka {spell 990002}\n1:20 Fenwyn {spell 990004}", BOSS, { slots = slots })
check("in a group: someone not in the raid, or without the spell, is noted; a member's name becomes Name-Realm",
	#rows == 1 and rows[1].player == full("Fenwyn") and #notes == 2 and notes[1]:find("Juniper", 1, true)
	and notes[2]:find("Brakka", 1, true), table.concat(notes, " | "))
check("live: nothing without the addons", CC:LiveNoteText("aa") == nil and CC:LiveNoteText("mrt") == nil)
VMRT = { Note = { Text1 = "{time:0:10}Kaelra {spell:990001}" } }
AngryAssign_State = { displayed = "7" }
AngryAssign_Pages = { ["7"] = { Id = "7", Name = "Vex", Contents = "On pull: Kaelra {spell 990021}" }, ["8"] = { Contents = "other" } }
check("live: MRT's note and the page Angry Assignments shows", CC:LiveNoteText("mrt") == VMRT.Note.Text1
	and CC:LiveNoteText("aa") == AngryAssign_Pages["7"].Contents)
AngryAssign_State.displayed = nil
check("live: no page shown, no text", CC:LiveNoteText("aa") == nil)
VMRT, AngryAssign_State, AngryAssign_Pages = nil, nil, nil
CC.BossAbilities = nil

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT suggest %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
