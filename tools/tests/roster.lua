-- Roster changes against the active plan (PlanRoster.lua, raid lead lane F): the pull checklist's row ("N plan
-- calls have nobody" with Fix, singular, every call has someone, no plan), Fix swapping and saving with the calls
-- nobody can take kept, the swap marks and the plan editor's Undo and Swap, the auto swap on a roster change (out
-- of combat; queued in combat and in an encounter), and the swapped-in players told: the A kind for a copy that
-- reads it, a whisper otherwise, only for players who gained calls, nothing sent in combat, nothing on Undo; and
-- the A kind shown only on its target's copy and only from a leader or an assist.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/roster.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[roster %s %s]", HARNESS_TOCFILE, FLAVOR))

local combat = false
function InCombatLockdown() return combat end

LoadTOC(HARNESS_TOCFILE)
-- Boss.lua works the next boss out again from the instance at an encounter's end; the stub client is in none
CC.UpdateNextBoss = function(self) return self.nextBoss end
Login()
CC.db.tourDone = true
local db = CC.db
check("load and login: no Lua errors", #ERRORS == 0, ERRORS[1])

local function full(n) return n .. "-Realm" end
local function Raid(list)
	GROUP = {}
	STUB_IN_RAID = #list >= 5
	for i, m in ipairs(list) do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = m[1], realm = "Realm", class = m[2],
			guid = string.format("Player-1-7%05d", i), leader = m.leader }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
end
local function Hello(name)
	FireEvent("CHAT_MSG_ADDON", "CDCOLLAB", "H:2:" .. CC.version .. ":" .. CC:ClientTag(), "RAID", full(name))
end

-- a made-up raid's spells (every client)
local function Spell(id, name, class, kind, cd) CC.SpellData[id] = { name = name, class = class, kind = kind, duration = cd, icon = 134400 } end
Spell(990001, "Spirit Link", "SHAMAN", "raid", 180)
Spell(990002, "Aura Mastery", "PALADIN", "raid", 180)
Spell(990003, "Rally", "WARRIOR", "raid", 180)
Spell(990005, "Darkness", "WARLOCK", "raid", 300)
Spell(990011, "Pain Supp", "PRIEST", "external", 180)
Spell(990021, "Lust", "SHAMAN", "lust", 600)
local SLT, AM, RALLY, DARK, PS, LUST = 990001, 990002, 990003, 990005, 990011, 990021
for id, d in pairs(CC.SpellData) do
	if id < 990000 and (d.kind == "raid" or d.kind == "external" or d.kind == "lust") then db.disabledSpells[id] = true end
end
db.disabledSpells[LUST] = true   -- nobody here can take a lust call

local RAID = { { "Kaelra", "SHAMAN" }, { "Liora", "PALADIN" }, { "Brakka", "WARRIOR" }, { "Vexis", "WARLOCK" },
	{ "Seraphine", "PRIEST" } }
Raid(RAID)
Hello("Kaelra"); Hello("Liora"); Hello("Brakka")   -- Vexis and Seraphine run no copy
if CC.isForever then CC.chatNames[full("Vexis")] = "Vexis Nyx" end
local vexisWhisper = CC.isForever and "Vexis Nyx" or full("Vexis")
local BOSS, HC = 2902, 15
CC:LearnBossTimes(BOSS, HC, { ["Hollow Wail"] = { 45, 105, 165, 225 }, ["Soul Tide"] = { 120 } })
CC.nextBoss = { id = BOSS, difficulty = HC }
local function Plan()
	return { boss = BOSS, difficulty = HC, bossName = "Vexmora", at = time(), rows = {
		{ timer = "Hollow Wail (1)", player = full("Kaelra"), spellID = SLT },
		{ timer = "Hollow Wail (2)", player = full("Liora"), spellID = AM },
		{ timer = "Soul Tide (1)", player = full("Oskun"), spellID = DARK },
		{ timer = "Hollow Wail (3)", player = full("Juniper"), spellID = AM },
		{ timer = "Hollow Wail (4)", player = full("Juniper"), spellID = LUST },
	} }
end
db.plans = { Vex = Plan() }
CC:SetActivePlan("Vex")

-- our own row in the checklist
local rowFn
for _, fn in ipairs(CC.CHECK_ROWS) do rowFn = fn end
local function Row() return rowFn and rowFn() end
local function Since(list, mark, pattern, field)
	local out = {}
	for i = mark + 1, #list do
		local v = list[i][field or "msg"]
		if not pattern or (type(v) == "string" and v:find(pattern)) then out[#out + 1] = list[i] end
	end
	return out
end
local function Notices(mark) return Since(SENT, mark, "^A:2:") end
local function Whispers(mark)
	local out = {}
	for i = mark + 1, #CHATSENT do if CHATSENT[i].chan == "WHISPER" then out[#out + 1] = CHATSENT[i] end end
	return out
end

---------------------------------------------------------------- the checklist's row
local r = Row()
check("checklist: our row is registered, and counts the calls whose player isn't here",
	r ~= nil and r.ok == false and r.text == "3 plan calls have nobody", r and r.text)
check("  with Fix for whoever can share plans", r and r.button and r.button.label == "Fix"
	and type(r.button.onClick) == "function")
STUB_IS_LEADER = false
GROUP[1].leader = true
r = Row()
check("  a raid member sees the row without Fix", r and r.ok == false and r.button == nil)
STUB_IS_LEADER = true
GROUP[1].leader = nil
-- through the board's real checklist
local part = CC.PART_BUILDERS.check and CC.PART_BUILDERS.check(UIParent)
if part then
	part:Refresh(230)
	local seen = false
	for i = 1, part.col.used do
		local row = part.col.rows[i]
		if tostring(row.text:GetText()):find("3 plan calls have nobody", 1, true) and row.btn:IsShown()
			and row.btn:GetText() == "Fix" then seen = true end
	end
	check("  the board's Before the pull checklist draws it, with Fix", seen)
end
db.plans.One = { rows = { { at = 30, player = full("Oskun"), spellID = RALLY }, { at = 60, player = full("Kaelra"), spellID = SLT } } }
db.plans.All = { rows = { { at = 30, player = full("Brakka"), spellID = RALLY } } }
db.activePlan = "One"
CC.nextBoss = nil
r = Row()
check("  one call: singular", r and r.text == "1 plan call has nobody", r and r.text)
db.activePlan = "All"
r = Row()
check("  none: an ok row, every call has someone", r and r.ok == true and r.text == "Every plan call has someone"
	and r.button == nil, r and r.text)
db.activePlan = false
check("  no active plan: no row", Row() == nil)
db.plans.One, db.plans.All = nil, nil
CC.nextBoss = { id = BOSS, difficulty = HC }

---------------------------------------------------------------- Fix
local s0, c0, p0 = #SENT, #CHATSENT, #PRINTS
r = Row()
r.button.onClick()
local plan = db.plans.Vex
local rows = plan.rows
check("Fix: the calls of players who aren't here go to players who are, saved in the plan",
	rows[3].player == full("Vexis") and rows[3].spellID == DARK and rows[4].player == full("Brakka")
	and rows[4].spellID == RALLY and rows[4].timer == "Hollow Wail (3)",
	rows[3].player .. " " .. rows[3].spellID .. " / " .. rows[4].player .. " " .. rows[4].spellID)
check("  a call nobody here can take keeps its old player", rows[5].player == full("Juniper") and rows[5].spellID == LUST)
check("  the others are untouched", rows[1].player == full("Kaelra") and rows[2].player == full("Liora"))
check("  the swap is marked with who it was for", plan.swapped and plan.swapped[3] and plan.swapped[3].old.player == full("Oskun")
	and plan.swapped[4].old.player == full("Juniper") and plan.swapped[5] == nil and plan.swapped[1] == nil)
check("  the checklist now counts the one left", Row().text == "1 plan call has nobody", Row().text)
check("  it says what it did", tostring(PRINTS[p0 + 1]):find("Swapped 2 plan calls", 1, true)
	and tostring(PRINTS[p0 + 1]):find("1 call has nobody back in time", 1, true), PRINTS[p0 + 1])
Advance(3)
check("  the changed plan is posted to the group, as the board's Post does", #Since(SENT, s0, "^P:2:Vex:") >= 1
	and CC:BoardPlanSent("Vex", plan))
local n, w = Notices(s0), Whispers(c0)
check("notify: Brakka (runs CDC) gets one A message naming him, with his call",
	#n == 1 and n[1].msg:find("^A:2:Brakka%-Realm:Vexmora:") and n[1].msg:find(RALLY .. ",t,Hollow Wail (3)", 1, true),
	n[1] and n[1].msg)
check("  Vexis (no copy) gets one whisper with his call" .. (CC.isForever and ", to his full name" or ""),
	#w == 1 and w[1].target == vexisWhisper and w[1].msg:find("Darkness on Soul Tide (1)", 1, true)
	and w[1].msg:find("Vexmora", 1, true), w[1] and (tostring(w[1].target) .. ": " .. w[1].msg))
check("  nobody who gained nothing is told", #n == 1 and #w == 1)

---------------------------------------------------------------- the editor: marks, Undo, Swap
CC:OpenOptions()
local ed = CC.planEditor
ed:OpenPlan("Vex")
ed:Refresh()
local function UndoLines()
	local out = {}
	for i, line in ipairs(ed.lines) do
		if line:IsShown() and line.undo:IsShown() then out[#out + 1] = i end
	end
	return out
end
local function Plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local u = UndoLines()
check("editor: the swapped calls are marked, each with Undo", #u == 2 and Plain(ed.lines[u[1]].undo.text:GetText()) == "Undo"
	and ed.swaps[3] and ed.swaps[4] and ed.lines[u[1]].call:GetText():find("|cFFF2C14E", 1, true), #u)
check("  the footer counts them", Plain(ed.footer:GetText()):find("2 calls swapped", 1, true), Plain(ed.footer:GetText()))
s0, c0 = #SENT, #CHATSENT
local undoLine
for _, i in ipairs(u) do
	if ed.items[ed.offset + i] and ed.items[ed.offset + i].row == 4 then undoLine = i end
end
ed:Do("undo", undoLine)
check("  Undo puts the old call back", ed.plan.rows[4].player == full("Juniper") and ed.plan.rows[4].spellID == AM
	and Plain(ed.lines[undoLine].undo.text:GetText()) == "Swap", ed.plan.rows[4].player)
check("  and the footer counts one", Plain(ed.footer:GetText()):find("1 call swapped", 1, true), Plain(ed.footer:GetText()))
ed:Do("save")
check("  saved: the plan has the old call, its mark says put back", db.plans.Vex.rows[4].player == full("Juniper")
	and db.plans.Vex.swapped[4].undone == true and db.plans.Vex.swapped[3].undone == nil)
ed:OpenPlan("Vex")
ed:Refresh()
local sw, un = CC:RosterSwapMarks("Vex")
check("  opened again: still marked, Swap to do it again", sw[4] and un[4] and un[4].player == full("Brakka") and ed.undone[4] ~= nil)
Advance(3)
check("  Undo tells nobody", #Notices(s0) == 0 and #Whispers(c0) == 0)

---------------------------------------------------------------- auto swap on a roster change
db.planAutoSwap = true
s0, c0 = #SENT, #CHATSENT
table.remove(RAID, 2)   -- Liora leaves
Raid(RAID)
Advance(20)
rows = db.plans.Vex.rows
check("auto swap: a roster change swaps the calls of the player who left", rows[2].player ~= full("Liora")
	and CC.roster[rows[2].player] ~= nil and db.plans.Vex.swapped[2].old.player == full("Liora"), rows[2].player)
check("  a call put back with Undo stays put back", rows[4].player == full("Juniper") and db.plans.Vex.swapped[4].undone == true)
local gain = CC:ShortName(rows[2].player)
n, w = Notices(s0), Whispers(c0)
local told = 0
for _, x in ipairs(n) do if x.msg:find("^A:2:" .. gain .. "%-Realm:") then told = told + 1 end end
for _, x in ipairs(w) do if CC:ShortName(x.target) == gain or x.target:find("^" .. gain) then told = told + 1 end end
check("  the swapped-in player is told once", told == 1 and #n + #w == 1, gain .. " " .. #n .. "/" .. #w)

-- in combat it waits (a plan whose one call someone here can take)
db.plans.Vex = { boss = BOSS, difficulty = HC, bossName = "Vexmora", rows = {
	{ timer = "Hollow Wail (1)", player = full("Kaelra"), spellID = SLT } } }
rows = db.plans.Vex.rows
combat = true
FireEvent("PLAYER_REGEN_DISABLED")
s0, c0 = #SENT, #CHATSENT
local before = rows[1].player
table.remove(RAID, 1)   -- Kaelra leaves
Raid(RAID)
Advance(20)
check("in combat: no swap and nothing sent", db.plans.Vex.rows[1].player == before and #Notices(s0) == 0
	and #Whispers(c0) == 0)
combat = false
FireEvent("PLAYER_REGEN_ENABLED")
Advance(3)
check("  the fight over: the queued swap runs and its player is told", db.plans.Vex.rows[1].player ~= full("Kaelra")
	and #Notices(s0) + #Whispers(c0) == 1, db.plans.Vex.rows[1].player)

-- an encounter too
CC.inEncounter = true
FireEvent("ENCOUNTER_START", BOSS, "Vexmora", HC, 20)
CC.inEncounter = true
s0, c0 = #SENT, #CHATSENT
db.plans.Vex.rows[1] = { timer = "Hollow Wail (1)", player = full("Brakka"), spellID = RALLY }
db.plans.Vex.swapped = nil
local hold = {}
for i, row in ipairs(db.plans.Vex.rows) do hold[i] = row.player end
local gone = CC:ShortName(db.plans.Vex.rows[1].player)
for i, m in ipairs(RAID) do if m[1] == gone then table.remove(RAID, i) break end end
Raid(RAID)
Advance(20)
check("in an encounter: no swap", db.plans.Vex.rows[1].player == hold[1] and #Notices(s0) + #Whispers(c0) == 0)
CC.inEncounter = false
FireEvent("ENCOUNTER_END", BOSS, "Vexmora", HC, 20, 0)
CC.inEncounter = false
Advance(3)
check("  after it: swapped", db.plans.Vex.rows[1].player ~= hold[1], db.plans.Vex.rows[1].player)

-- Fix in combat: the swap is made, the whisper and the message wait for the end
db.planAutoSwap = false
db.plans.Vex = Plan()
db.plans.Vex.rows[1].player = full("Vexis")
db.plans.Vex.rows[1].spellID = DARK
RAID = { { "Brakka", "WARRIOR" }, { "Vexis", "WARLOCK" }, { "Seraphine", "PRIEST" }, { "Kaelra", "SHAMAN" } }
Raid(RAID)
Hello("Brakka"); Hello("Kaelra")
Advance(3)
combat = true
FireEvent("PLAYER_REGEN_DISABLED")
s0, c0 = #SENT, #CHATSENT
local nSwap = CC:FixPlanRoster()
Advance(5)
check("Fix in combat: the calls are swapped", nSwap and nSwap > 0, nSwap)
check("  nothing whispered, no notice sent in combat", #Whispers(c0) == 0 and #Notices(s0) == 0)
combat = false
FireEvent("PLAYER_REGEN_ENABLED")
Advance(3)
check("  out of combat they go", #Whispers(c0) + #Notices(s0) >= 1, #Whispers(c0) .. "/" .. #Notices(s0))

---------------------------------------------------------------- the A kind heard
STUB_IS_LEADER = false
GROUP[1].leader = true   -- Brakka leads
local me = CC:FullName("player")
p0 = #PRINTS
FireEvent("CHAT_MSG_ADDON", "CDCOLLAB", "A:2:" .. me .. ":Vexmora:" .. SLT .. ",t,Soul Tide (2);" .. RALLY .. ",a,90", "RAID", full("Brakka"))
local said = PRINTS[p0 + 1]
check("heard: our own notice from the leader is shown", said ~= nil and said:find("Brakka put you in the raid plan for Vexmora", 1, true)
	and said:find("Spirit Link on Soul Tide (2)", 1, true) and said:find("Rally at 1:30", 1, true), said)
p0 = #PRINTS
FireEvent("CHAT_MSG_ADDON", "CDCOLLAB", "A:2:" .. full("Kaelra") .. ":Vexmora:" .. SLT .. ",a,30", "RAID", full("Brakka"))
check("  one naming someone else isn't shown here", #PRINTS == p0)
FireEvent("CHAT_MSG_ADDON", "CDCOLLAB", "A:2:" .. me .. ":Vexmora:" .. SLT .. ",a,30", "RAID", full("Kaelra"))
check("  one from a player who doesn't lead or assist is dropped", #PRINTS == p0)

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT roster %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
