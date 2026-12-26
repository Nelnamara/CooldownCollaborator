-- The plan editor on the Plans tab (PlanEditor.lua, raid lead lane E): the boss list (the instance's, or the
-- bosses CDC knows, and No boss), each boss's plans, a line per boss cast, three suggestions and more..., Skip,
-- filling moving on, Fill it for me with locks and Fill again, the late check, From your best pull, Last
-- week's plan fixed for tonight, Take turns, Bring in a note (pasted and from the addon), Save, Make active,
-- Share, the timeline hook, and CC:OpenPlanEditor (Settings on this tab; in a fight it waits for the end).
-- node tools/tests/run.js <addon folder> <interface> tools/tests/planeditor.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[planeditor %s %s]", HARNESS_TOCFILE, FLAVOR))

LoadTOC(HARNESS_TOCFILE)
Login()
local db = CC.db
check("load and login: no Lua errors", #ERRORS == 0, ERRORS[1])

local function full(n) return n .. "-Realm" end
local function Raid(list)
	GROUP = {}
	STUB_IN_RAID = #list >= 5
	for i, m in ipairs(list) do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = m[1], realm = "Realm", class = m[2],
			guid = string.format("Player-1-8%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
end

-- a made-up raid's spells (every client), and a boss with learned casts
local function Spell(id, name, class, kind, cd) CC.SpellData[id] = { name = name, class = class, kind = kind, duration = cd, icon = 134400 } end
Spell(990001, "Spirit Link", "SHAMAN", "raid", 180)
Spell(990002, "Aura Mastery", "PALADIN", "raid", 180)
Spell(990003, "Rally", "WARRIOR", "raid", 180)
Spell(990005, "Darkness", "WARLOCK", "raid", 300)
Spell(990011, "Pain Supp", "PRIEST", "external", 180)
Spell(990012, "Sacrifice", "PALADIN", "external", 120)
Spell(990021, "Lust", "SHAMAN", "lust", 600)
local SLT, AM, RALLY, DARK, PS, SAC, LUST = 990001, 990002, 990003, 990005, 990011, 990012, 990021
-- only the made-up spells, so the lists are the same on every client
for id, d in pairs(CC.SpellData) do
	if id < 990000 and (d.kind == "raid" or d.kind == "external" or d.kind == "lust") then db.disabledSpells[id] = true end
end
Raid({ { "Kaelra", "SHAMAN" }, { "Liora", "PALADIN" }, { "Brakka", "WARRIOR" }, { "Vexis", "WARLOCK" }, { "Seraphine", "PRIEST" } })
local BOSS, HC = 2902, 15
CC:LearnBossTimes(BOSS, HC, { ["Hollow Wail"] = { 45, 105, 165, 225 }, ["Shattering Grasp"] = { 90, 170 }, ["Soul Tide"] = { 120 } })
CC.BossAbilities = function(_, boss)
	if boss == BOSS then
		return { { name = "Hollow Wail", tags = { "Healer" } }, { name = "Shattering Grasp", tags = { "Tank" } },
			{ name = "Soul Tide", tags = { "Healer", "Deadly" } } }
	end
end

---------------------------------------------------------------- the boss list
local list, picked = CC:PlanEditorBosses()
check("bosses: a boss known only from its learned times, and No boss", #list == 2 and list[1].name == "Boss 2902"
	and list[2].none and picked == 1, #list)
db.plans = { ["Vex old"] = { rows = { { timer = "Hollow Wail (1)", player = full("Liora"), spellID = AM } }, boss = BOSS,
	difficulty = HC, bossName = "Vexmora", at = 100 } }
db.pulls = { { at = time(), encounter = 3001, difficulty = HC, boss = "Garrosk", entries = {} } }
CC.nextBoss = { id = BOSS, difficulty = HC }
list, picked = CC:PlanEditorBosses()
check("bosses: from saved plans and pulls, by name, and No boss", #list == 3 and list[1].name == "Garrosk"
	and list[2].name == "Vexmora" and list[3].none, #list)
check("bosses: the boss about to be pulled is picked", picked == 2)
check("difficulty: the boss about to be pulled", CC:PlanEditorDifficulty(list[2]) == HC)
CC.InstanceBosses = function()
	return { { id = 3001, name = "Garrosk", killed = true }, { id = BOSS, name = "Vexmora" }, { id = 3003, name = "The Choir" } }
end
list, picked = CC:PlanEditorBosses()
check("bosses: the instance's, starting on the next one not killed; no No boss without a plan for none",
	#list == 3 and list[1].killed and picked == 2 and not list[3].none, #list)
db.plans.Loose = { rows = { { at = 30, player = full("Brakka"), spellID = RALLY } }, at = 50 }
list = CC:PlanEditorBosses()
check("bosses: No boss after them when a plan has none", #list == 4 and list[4].none)
-- Boss.lua's own shape: the instance, its difficulty and its bosses by encounter
CC.InstanceBosses = function()
	return { instanceName = "Hollow Spire", difficultyID = HC, difficultyName = "Heroic", bosses = {
		{ encounter = 3001, journal = 11, name = "Garrosk", killed = true }, { encounter = BOSS, journal = 12, name = "Vexmora" },
		{ encounter = 3003, journal = 13, name = "The Choir" }, { journal = 14, name = "No encounter yet" } } }
end
local info
list, picked, info = CC:PlanEditorBosses()
check("bosses: the instance list with its bosses by encounter, its difficulty for each, and its name",
	#list == 4 and picked == 2 and list[2].id == BOSS and list[2].difficulty == HC and list[1].killed
	and list[4].none and info.instanceName == "Hollow Spire" and info.difficultyName == "Heroic", #list)

---------------------------------------------------------------- opening it
CC:OpenOptions()
local ed = CC.planEditor
check("the editor is on the Plans tab", ed ~= nil and #ERRORS == 0, ERRORS[1])
check("the boss list is headed with the instance and difficulty", ed.bossHead:GetText() == "Hollow Spire, Heroic",
	ed.bossHead:GetText())
CC.optionsFrame:Hide()
FireEvent("PLAYER_REGEN_DISABLED")
local before = #PRINTS
check("in a fight: it says the editor opens after the fight", CC:OpenPlanEditor() == false and #PRINTS == before + 1
	and PRINTS[#PRINTS]:find("after the fight", 1, true) and not CC.optionsFrame:IsShown())
FireEvent("PLAYER_REGEN_ENABLED")
check("the fight over: it opens on the Plans tab with the next boss", CC.optionsFrame:IsShown() and CC.optionsFrame.page == 5
	and ed:Boss().id == BOSS and ed.name == "Vex old", tostring(ed.name))
check("  and opens once (no second wait)", #ERRORS == 0, ERRORS[1])
CC.optionsFrame:Hide()
check("out of a fight it opens at once", CC:OpenPlanEditor() == true and CC.optionsFrame:IsShown() and CC.optionsFrame.page == 5)

-- The picker's row (label, when box, < > Set, more..., Skip): the shown controls left to right, none on another,
-- all inside the editor's main column. Returns nil when so, else what is wrong.
local function pickRowFault()
	local items = { { "label", ed.pickLabel }, { "when", ed.whenBox.field }, { "<", ed.prevCast }, { ">", ed.nextCast },
		{ "Set", ed.setWhen }, { "more...", ed.moreBtn }, { "Skip", ed.skipBtn } }
	local rects = {}
	for _, it in ipairs(items) do
		if it[2]:IsShown() then
			local r = STUB_RECT(it[2])
			if not r then return it[1] .. " has no place" end
			rects[#rects + 1] = { it[1], r[1], r[3] }
		end
	end
	table.sort(rects, function(x, y) return x[2] < y[2] end)
	for i = 2, #rects do
		if rects[i][2] < rects[i - 1][3] - 0.5 then
			return string.format("%s [%.0f..%.0f] on %s [%.0f..%.0f]", rects[i][1], rects[i][2], rects[i][3], rects[i - 1][1],
				rects[i - 1][2], rects[i - 1][3])
		end
	end
	local edr = STUB_RECT(ed)
	if rects[#rects] and rects[#rects][3] > edr[3] + 0.5 then return rects[#rects][1] .. " past the editor's edge" end
end

---------------------------------------------------------------- the list
local function lineOf(label, nth)
	nth = nth or 1
	for i, it in ipairs(ed.items) do
		local s = it.slot and ed.slots[it.slot]
		if s and s.label == label then
			nth = nth - 1
			if nth == 0 then
				ed.offset = math.max(0, i - 1)
				ed:Refresh()
				return i - ed.offset, it
			end
		end
	end
end
check("lines: one per boss cast and the pull", #ed.slots == 8 and #ed.items == 8, #ed.items)
local first = ed.lines[1]
check("lines: the pull first, then the casts with their time and role marks", first:IsShown()
	and ed.lines[2].time:GetText() == "0:45" and ed.lines[2].ability:GetText():find("Hollow Wail (1)", 1, true)
	and ed.lines[2].ability:GetText():find("Healer", 1, true), ed.lines[2].ability:GetText())
check("lines: a filled slot shows the call", ed.lines[2].call:GetText():find("Aura Mastery", 1, true))
check("lines: the first empty slot is being filled (the pull)", ed.cur == 1 and ed.lines[1].call:GetText():find("pick one below", 1, true))
check("picker: a slot picked: the label, more... and Skip on one row, none on another",
	ed.skipBtn:IsShown() and not ed.whenBox.field:IsShown() and pickRowFault() == nil, pickRowFault())
check("picker: a suggestion's text stays inside its button (cut to it), its whole text in the tooltip", (function()
	for _, b in ipairs(ed.sugButtons) do
		if b:IsShown() and (b.label:GetWidth() > b:GetWidth() - 16 + 0.5 or not b.tip or b.tip[1] ~= b:GetText()) then return false end
	end
	ed.sugButtons[1]:SetText("Tranquility · Marykatherin")
	local held = ed.sugButtons[1].label:GetWidth() <= ed.sugButtons[1]:GetWidth() - 16 + 0.5
		and ed.sugButtons[1].label:GetStringWidth() > ed.sugButtons[1].label:GetWidth()
	ed:Refresh()
	return held
end)())
check("picker: the pull offers the lust", ed.sugButtons[1]:IsShown() and ed.sugButtons[1]:GetText():find("Lust", 1, true)
	and not ed.sugButtons[2]:IsShown())
ed:Do("suggest", 1)
check("picking a suggestion fills the slot and moves to the next empty one", ed.plan.rows[2] and ed.plan.rows[2].spellID == LUST
	and ed.plan.rows[2].at == 0 and ed.curSlot and ed.curSlot.label == "Shattering Grasp (1)", ed.curSlot and ed.curSlot.label)
check("picker: a Tank hit offers externals, with why", ed.sugButtons[1]:GetText():find("Pain Supp", 1, true)
	and ed.sugButtons[2]:GetText():find("Sacrifice", 1, true) and ed.sugButtons[1].why:GetText() == "not used yet")
ed:Do("skip")
check("Skip moves on and marks the slot", ed.curSlot.label == "Hollow Wail (2)" and ed.skip["Shattering Grasp (1)"])
local li = lineOf("Shattering Grasp (1)")
check("  the skipped line says so, and its x takes the skip back", ed.lines[li].call:GetText():find("skipped", 1, true)
	and ed.lines[li].clear:IsShown())
ed:Do("clear", li)
check("  skip cleared", not ed.skip["Shattering Grasp (1)"])
ed.offset = 0
ed:Refresh()
li = lineOf("Soul Tide (1)")
ed:Do("line", li)
check("clicking a line picks it; a Deadly cast offers the big one first", ed.curSlot.label == "Soul Tide (1)"
	and ed.sugButtons[1]:GetText():find("Darkness", 1, true) and ed.sugButtons[1].why:GetText() == "big heal")
ed:Do("more")
check("more...: every spell that fits", ed.mode == "more" and #ed.items == 4, #ed.items)
ed:Do("line", 2)
check("  picking one there fills the slot and comes back", ed.mode == "rows" and (function()
	for _, r in ipairs(ed.plan.rows) do if r.timer == "Soul Tide (1)" then return true end end
end)())

---------------------------------------------------------------- the late check
ed.plan.rows[#ed.plan.rows + 1] = { timer = "Hollow Wail (2)", player = full("Liora"), spellID = AM }
ed:Refresh()
check("late: a call that won't be back is counted in the footer", ed.footer:GetText():find("1 call won't be back", 1, true),
	ed.footer:GetText())
li = lineOf("Hollow Wail (2)")
check("  and its line is red, with a tip", ed.lines[li].call:GetText():find("|cFFFF4444Aura Mastery", 1, true)
	and ed.lines[li].tip ~= nil)
ed:Do("clear", li)
check("clearing it: none late", not ed.footer:GetText():find("won't be back", 1, true), ed.footer:GetText())

---------------------------------------------------------------- Fill it for me
ed:Do("fill")
local _, nLate = CC:PlanLateRows(ed.plan, ed.slots)
check("Fill it for me: every slot with something back, none late", #ed.plan.rows >= 7 and nLate == 0
	and ed.footer:GetText():find("Every call is back in time", 1, true), ed.footer:GetText())
local keepAt
for i, r in ipairs(ed.plan.rows) do if r.timer == "Hollow Wail (3)" then keepAt = i end end
local keptRow = ed.plan.rows[keepAt]
local lockLine
for i, it in ipairs(ed.items) do
	if it.row == keepAt then lockLine = i - ed.offset end
end
ed:Do("lock", lockLine)
check("lock: the line shows it kept", ed.locks[keepAt] and ed.lines[lockLine].lock.text:GetText():find("kept", 1, true))
ed:Do("again")
local still
for _, r in ipairs(ed.plan.rows) do
	if r.timer == "Hollow Wail (3)" then still = r.spellID == keptRow.spellID and r.player == keptRow.player end
end
check("Fill again keeps the locked call and stays locked", still and next(ed.locks) ~= nil and ed.footer:GetText():find("1 kept", 1, true),
	ed.footer:GetText())

---------------------------------------------------------------- save, make active, share
ed.nameBox:SetText("Vex HC")
ed:Do("save")
local saved = db.plans["Vex HC"]
check("Save: under the name, with boss, boss name and difficulty", saved and saved.boss == BOSS and saved.bossName == "Vexmora"
	and saved.difficulty == HC and #saved.rows == #ed.plan.rows and ed.status:GetText():find("Saved", 1, true))
check("  and it is listed under the boss", ed.planButtons[1].text:GetText():find("Vex HC", 1, true))
ed:Do("active")
check("Make active: the boss's active plan", db.activePlans[CC:PlanKey(BOSS, HC)] == "Vex HC"
	and ed.planButtons[1].text:GetText():find("active", 1, true))
local sentBefore = #SENT
ed:Do("share")
local sharedP = false
for i = sentBefore + 1, #SENT do if SENT[i].msg:match("^P:2:") then sharedP = true end end
RunTimers(); Advance(5)
for i = sentBefore + 1, #SENT do if SENT[i].msg:match("^P:2:") then sharedP = true end end
check("Share: the plan goes to the group", sharedP)
ed.nameBox:SetText("")
ed:Do("save")
check("Save with no name says so", ed.status:GetText():find("name first", 1, true))

---------------------------------------------------------------- from your best pull
db.pulls[#db.pulls + 1] = { at = time(), encounter = BOSS, difficulty = HC, boss = "Vexmora", success = false, length = 240, entries = {
	{ t = 2, owner = full("Kaelra"), spellID = LUST }, { t = 46, owner = full("Liora"), spellID = AM },
	{ t = 92, owner = full("Seraphine"), spellID = PS }, { t = 200, owner = full("Brakka"), spellID = RALLY } } }
ed:Do("frompull")
check("From your best pull: the pull's cooldowns, each with the cast it lands on", ed.mode == "pull" and #ed.items == 4
	and ed.lines[2].ability:GetText():find("Hollow Wail (1)", 1, true) and ed.lines[4].ability:GetText():find("no boss cast near", 1, true))
ed:Do("lock", 3)
check("  unticking one", ed.pullOff[3] and ed.sugButtons[1]:GetText():find("(3)", 1, true), ed.sugButtons[1]:GetText())
ed:Do("suggest", 1)
check("  making the plan: on the casts, the rest said", ed.mode == "rows" and #ed.plan.rows == 2 and ed.name == nil
	and ed.status:GetText():find("1 left out", 1, true), ed.status:GetText())

---------------------------------------------------------------- last week's plan, fixed for tonight
db.plans["Vex last week"] = { rows = { { timer = "Hollow Wail (1)", player = full("Juniper"), spellID = AM },
	{ timer = "Hollow Wail (2)", player = full("Kaelra"), spellID = SLT } }, boss = BOSS, difficulty = HC, at = time() + 10 }
ed:Do("lastweek")
check("Last week's plan: the newest one, with an absent player's call swapped", ed.name == "Vex last week"
	and ed.plan.rows[1].player ~= full("Juniper") and ed.swaps[1] ~= nil and ed.status:GetText():find("1 call changed", 1, true),
	ed.status:GetText())
li = lineOf("Hollow Wail (1)")
check("  the swapped line is marked, its tip says who it was for", ed.lines[li].call:GetText():find("|cFFF2C14E", 1, true)
	and ed.lines[li].tip and ed.lines[li].tip[2]:find("Juniper", 1, true))
check("  last week's saved plan isn't changed until Save", db.plans["Vex last week"].rows[1].player == full("Juniper"))

---------------------------------------------------------------- take turns
ed:Do("turns")
check("Take turns: the first ability and its spells", ed.mode == "turns" and #ed.items == 4
	and ed.modeButtons[1]:GetText():find("Hollow Wail", 1, true))
ed:Do("line", 1); ed:Do("line", 2)
check("  two spells take turns, numbered", #ed.turnOrder == 2 and ed.lines[1].time:GetText():find("1", 1, true)
	and ed.footer:GetText() ~= "")
ed:Do("suggest", 1)
local wails = 0
for _, r in ipairs(ed.plan.rows) do if r.timer and r.timer:find("Hollow Wail", 1, true) then wails = wails + 1 end end
check("  used for every Hollow Wail", ed.mode == "rows" and wails >= 3, wails)

---------------------------------------------------------------- bring in a note
ed:Do("note")
check("Bring in a note: the text box and the two kinds", ed.mode == "note" and ed.noteScroll:IsShown()
	and ed.modeButtons[1]:IsShown() and ed.modeButtons[2]:IsShown())
ed:Do("notekind", "aa")
ed.noteBox:SetText("{skull} On pull: Kaelra {spell 990021}\nHollow Wail 2: Liora {spell 990002}\nJuniper {spell 990001}")
ed:Do("noteread")
check("  Read it: the calls read and what was left out", #ed.noteRows == 2 and #ed.noteNotes == 1 and #ed.items == 3
	and ed.footer:GetText():find("2 calls read, 1 left out", 1, true), ed.footer:GetText())
check("  Read from the addon: off without the addon", not ed.modeButtons[3]:IsEnabled())
ed:Do("suggest", 1)
check("  Replace the plan", ed.mode == "rows" and #ed.plan.rows == 2 and ed.status:GetText():find("Angry Assignments", 1, true))
VMRT = { Note = { Text1 = "{time:1:45}Liora {spell:990002}" } }
ed:Do("note")
ed:Do("notekind", "mrt")
check("  MRT: the addon's note is there to read", ed.noteBox:GetText() == VMRT.Note.Text1 and ed.modeButtons[3]:IsEnabled())
ed:Do("notelive")
ed:Do("suggest", 2)
check("  Add to the plan", #ed.plan.rows == 3 and ed.plan.rows[3].at == 105)
VMRT = nil

---------------------------------------------------------------- + Add call
local lastT = 0
for _, t in pairs(CC:PlanRowTimes(ed.plan, ed.slots)) do if t > lastT then lastT = t end end
local nRows = #ed.plan.rows
ed:Do("add")
local added = ed.plan.rows[nRows + 1]
check("+ Add call: a new call 30 s after the last, a raid cooldown, picked", added and added.at == math.floor(lastT + 30)
	and CC.SpellData[added.spellID].kind == "raid" and ed.curRow == nRows + 1 and ed.whenBox:IsShown()
	and ed.whenBox:GetText() == CC:LookClock(added.at), added and added.at)
check("  it is listed (the list scrolled to it) and highlighted", (function()
	for i = 1, #ed.lines do
		local it = ed.items[ed.offset + i]
		if it and it.row == nRows + 1 then return ed.lines[i]:IsShown() and ed.lines[i].band:IsShown() end
	end
end)())
check("  three suggestions for it and more...", ed.sugButtons[1]:IsShown() and ed.moreBtn:IsShown() and not ed.skipBtn:IsShown())
check("  the picker row: the label, the when box, < > Set and more... side by side, none on another",
	ed.setWhen:IsShown() and pickRowFault() == nil, pickRowFault())
ed.whenBox:SetText("1:30")
ed:Do("when")
check("a typed time hangs it there", added.at == 90 and added.timer == nil)
ed:Do("cast", 1)
check("the next boss cast after its time", added.timer == "Hollow Wail (2)" and added.at == nil
	and ed.curSlot and ed.curSlot.label == "Hollow Wail (2)" and ed.cur ~= nil)
ed:Do("cast", 1)
check("  and the one after", added.timer == "Soul Tide (1)" and ed.whenBox:GetText() == "Soul Tide (1)")
ed:Do("cast", -1)
check("  and back", added.timer == "Hollow Wail (2)")
ed.whenBox:SetText("Big Wave (2)")
ed:Do("when")
local header
for i, it in ipairs(ed.items) do if it.header then header = i end end
check("a typed boss timer no pull has shown: under Needs a time, after the casts", added.timer == "Big Wave (2)" and header
	and ed.items[header + 1].row == nRows + 1 and (function()
		local seenFree = false
		for i = 1, header - 1 do
			local it = ed.items[i]
			if it.free then seenFree = true; if it.t == nil then return false end
			elseif seenFree then return false end
		end
		return true
	end)(), header)
ed.offset = header - 1
ed:Refresh()
check("  the group's line says so", ed.lines[header - ed.offset].ability:GetText():find("Needs a time", 1, true))
ed:Do("more")
local kinds = {}
for _, it in ipairs(ed.items) do kinds[CC.SpellData[it.cand.spellID].kind] = true end
check("more... for a call on no cast: every spell of the group", ed.mode == "more" and kinds.raid and kinds.external and kinds.lust)
local extAt
for i, it in ipairs(ed.items) do if it.cand.spellID == SAC then extAt = i end end
ed.offset = extAt - 1
ed:Refresh()
ed:Do("line", extAt - ed.offset)
check("  picking one changes the spell and keeps its hook", ed.mode == "rows" and ed.plan.rows[nRows + 1].spellID == SAC
	and ed.plan.rows[nRows + 1].timer == "Big Wave (2)")
ed.curRow = nRows + 1
ed:Rehang()
ed:Refresh()
ed.whenBox:SetText("   ")
ed:Do("when")
check("an empty hook says what to type, and the call keeps its own", ed.status:GetText():find("Type a time", 1, true)
	and ed.plan.rows[nRows + 1].timer == "Big Wave (2)")
for i, it in ipairs(ed.items) do
	if it.row == nRows + 1 then ed.offset = i - 1; ed:Refresh(); ed:Do("clear", i - ed.offset); break end
end
check("its x removes it", #ed.plan.rows == nRows)

---------------------------------------------------------------- the timeline hook, other bosses, keeping work
check("no timeline button without the timeline view", not ed.timelineBtn:IsShown())
local opened
CC.OpenPlanTimeline = function(_, plan) opened = plan end
ed:Refresh()
ed:Do("timeline")
check("the timeline button calls CC:OpenPlanTimeline with the plan", ed.timelineBtn:IsShown() and opened == ed.plan)
CC.OpenPlanTimeline = nil
local rowsNow = #ed.plan.rows
CC.optionsFrame:Hide(); CC.optionsFrame:Show()
CC.planEditor:Reload()
check("switching away and back keeps the plan being made", #ed.plan.rows == rowsNow and ed:Boss().id == BOSS)
ed:Do("boss", 1)
check("a killed boss with no plan: a new plan named for it", ed:Boss().id == 3001 and ed.name == nil
	and ed.nameBox:GetText() == "Garrosk" and #ed.slots == 1)
ed:Do("boss", 4)
check("No boss: its plans, the calls at their time", ed:Boss().none and ed.name == "Loose" and #ed.items == 2
	and ed.lines[2].time:GetText() == "0:30", #ed.items)
ed:Do("new")
check("New plan: empty, its own name", ed.name == nil and #ed.plan.rows == 0 and ed.nameBox:GetText() == "Raid plan")
ed:Do("boss", 2)
ed.nameBox:SetText("Vex HC")
ed:Do("delete")
check("Delete: gone, and no longer active", db.plans["Vex HC"] == nil and db.activePlans[CC:PlanKey(BOSS, HC)] == nil)

---------------------------------------------------------------- a fresh dungeon on a client with no journal
-- Boss.lua's built-in list (Forever's Ragefire Chasm): bosses by encounter, no abilities, nothing learned
CC.InstanceBosses = function()
	return { instanceName = "Ragefire Chasm", difficultyID = 1, difficultyName = "Normal", fromList = true, bosses = {
		{ encounter = 2732, name = "Oggleflint" }, { encounter = 2733, name = "Taragaman the Hungerer" } } }
end
CC.nextBoss = { id = 2732, difficulty = 1, name = "Oggleflint" }
CC.planEditor:Reload(true)
check("no journal, nothing learned: the boss's plan opens", ed:Boss().id == 2732 and ed.plan.boss == 2732
	and ed.nameBox:GetText() == "Oggleflint" and #ERRORS == 0, ed.nameBox:GetText())
check("  with the one line under the list saying no casts are known and times come from a pull with DBM or BigWigs"
	.. ", and the top line not saying it again", (ed.info:GetText() or "") == "" and ed.noCasts:IsShown()
	and (ed.noCasts:GetText() or ""):find("DBM or BigWigs", 1, true) ~= nil, ed.info:GetText())
local callsBefore = #ed.plan.rows
ed:Do("add")
check("  and calls can still go on it, by time", #ed.plan.rows == callsBefore + 1 and #ERRORS == 0, #ed.plan.rows)

---------------------------------------------------------------- the instance picker: plan any raid or dungeon from anywhere
-- Forever, Era and TBC: Data_<client>.lua's CC.InstanceInfo (Ragefire Chasm is on all three). Retail and MoP: the
-- journal's newest tier; this harness has no journal, so it gets the functions every journal client has.
local listClient = type(CC.InstanceInfo) == "table"
local PICK, PICK_BOSSES
if listClient then
	PICK = 389
	PICK_BOSSES = {}
	for _, r in ipairs(CC.InstanceBossList[389]) do if r.difficulty == nil then PICK_BOSSES[#PICK_BOSSES + 1] = r end end
else
	EJ_TIER, EJ_SELECTED = 2, 77
	local TIER = { raid = { { 501, "Spire of Tests", 2901 } }, party = { { 502, "Cellar of Tests", 2902 } } }
	local BOSSES = { [501] = { { "Warden One", 4101, 4001 }, { "Warden Two", 4102, 4002 } }, [502] = { { "Rat King", 4103, 4003 } } }
	function EJ_GetNumTiers() return 5 end
	function EJ_GetCurrentTier() return EJ_TIER end
	function EJ_SelectTier(t) EJ_TIER, EJ_SELECTED = t, nil end
	function EJ_GetInstanceByIndex(i, raid)
		local e = EJ_TIER == 5 and TIER[raid and "raid" or "party"][i]
		if e then return e[1], e[2], "", 0, 0, 0, 0, 0, "link", true, e[3], 0, raid end
	end
	function EJ_GetEncounterInfoByIndex(i, instance)
		local b = BOSSES[instance] and BOSSES[instance][i]
		if b then return b[1], "", b[2], 0, "link", instance, b[3], 0 end
	end
	function EJ_SelectInstance(id) EJ_SELECTED = id end
	function EJ_GetInstanceInfo(id)
		id = id or EJ_SELECTED
		if id then return "Instance " .. id, "", 0, 0, 0, 0, 0, "|Hjournal:0:" .. id .. ":14|h[Instance]|h", true, 0, 0, true end
	end
	CC.planInstances = nil
	PICK, PICK_BOSSES = 501, { { id = 4001, name = "Warden One" }, { id = 4002, name = "Warden Two" } }
end
db.planInstance = nil
ed:Opened(true)
local items = ed:InstanceItems()
local nRaids, inOrder = 0, true
for i = 2, #items do
	local inst = CC:PlanInstanceInfo(items[i][1])
	if inst and inst.raid then nRaids = nRaids + 1; if i > 2 and not CC:PlanInstanceInfo(items[i - 1][1]).raid then inOrder = false end end
end
local want = 1
if listClient then
	for id in pairs(CC.InstanceInfo) do if CC.InstanceBossList[id] then want = want + 1 end end
else
	want = 3
end
check("picker: Where you are, then every raid and dungeon, raids first", items[1][1] == "here" and items[1][2] == "Where you are"
	and #items == want and nRaids > 0 and inOrder and CC:PlanInstanceInfo(items[2][1]).raid, #items)
if not listClient then
	check("picker: the journal's tier and instance put back after reading", EJ_TIER == 2 and EJ_SELECTED == 77,
		tostring(EJ_TIER) .. " " .. tostring(EJ_SELECTED))
end
check("picker: Where you are is today's list, the button reads the instance's name", ed:InstancePick() == nil
	and ed:Boss().id == 2732 and ed.instanceDrop.text:GetText() == "Ragefire Chasm" and ed.bossHead:GetText() == "Ragefire Chasm, Normal",
	ed.instanceDrop.text:GetText())
check("picker: it sits over the boss list, the editor's height unchanged", ed.instanceDrop:GetWidth() == 128
	and CC.PLAN_EDITOR_H == 452 and ed:GetHeight() == 452)
ed:Do("instance", PICK)
local names = {}
for _, b in ipairs(ed.bosses) do names[#names + 1] = b.name end
check("picking one: its bosses in the game's order, none killed, the first picked, No boss after (a plan has none)",
	#ed.bosses == #PICK_BOSSES + 1 and ed.bosses[1].id == PICK_BOSSES[1].id
	and ed.bosses[#PICK_BOSSES].name == PICK_BOSSES[#PICK_BOSSES].name and not ed.bosses[1].killed and ed.bossIndex == 1
	and ed.bosses[#ed.bosses].none, table.concat(names, ","))
check("  saved as the pick, the button reads its name, the bosses for any difficulty", db.planInstance == PICK
	and ed.instanceDrop.text:GetText() == CC:PlanInstanceInfo(PICK).name and ed.bossHead:GetText() == "Bosses, any difficulty"
	and ed.difficulty == nil and ed.plan.boss == PICK_BOSSES[1].id and ed.plan.difficulty == nil, ed.instanceDrop.text:GetText())
check("  no killed or next marks", not ed.bossButtons[1].text:GetText():find("killed", 1, true)
	and not ed.bossButtons[1].text:GetText():find("next", 1, true))
-- a raid with more bosses than rows (Naxxramas, Hyjal Summit): the wheel reaches the last one
do
	local long = FLAVOR == "forever" and 2981 or ((FLAVOR == "era") and 533) or nil
	if long then
		ed:Do("instance", long)
		local all, last = CC.InstanceBossList[long], ed.bossButtons[#ed.bossButtons]
		check("a long raid: the first 12 rows, the bar shows, the wheel is on", #all > 12 and last.text:GetText() == all[12].name
			and ed.bossBar:IsShown(), last.text:GetText())
		for _ = 1, 20 do last:GetScript("OnMouseWheel")(last, -1) end
		check("  wheel down: the last row is the last boss, and no further", last:IsShown() and last.text:GetText():find(ed.bosses[#ed.bosses].name, 1, true) ~= nil
			and last.arg == #ed.bosses, last.text:GetText())
		ed:Do("boss", #all)
		check("  picking the last boss opens its plan, still in view", ed:Boss().id == all[#all].id and ed.plan.boss == all[#all].id
			and ed.bossOffset >= #all - 12, tostring(ed.bossOffset))
		for _ = 1, 20 do last:GetScript("OnMouseWheel")(last, 1) end
		check("  wheel up: back to the first", ed.bossButtons[1].text:GetText() == all[1].name and ed.bossOffset == 0)
		ed:Do("instance", PICK)
		check("  a short one: no bar, the first boss on the first row", not ed.bossBar:IsShown() and ed.bossOffset == 0
			and ed.bossButtons[1].arg == 1)
	end
end
-- no casts known (no learned times, no journal abilities): the line says calls go on a time
check("no casts known: one dim line under the list", ed.noCasts:IsShown() and ed.noCasts:GetText()
	== "No casts known for this boss yet. Add calls at a time into the fight; casts show here after a pull with DBM or BigWigs.")
-- a plan made here is for the boss and no difficulty, so it is the active one inside on any difficulty
ed:Do("add")
ed.nameBox:SetText("Before the raid")
ed:Do("active")
local away = db.plans["Before the raid"]
check("a plan made away: the boss, no difficulty, active for boss:any", away and away.boss == PICK_BOSSES[1].id
	and away.difficulty == nil and #away.rows == 1 and db.activePlans[CC:PlanKey(PICK_BOSSES[1].id, nil)] == "Before the raid")
CC.encounterNow = nil
CC.nextBoss = { id = PICK_BOSSES[1].id, difficulty = 16 }
check("  inside on Mythic it is the active plan", CC:ActivePlanName() == "Before the raid"
	and CC:ActivePlanName(PICK_BOSSES[1].id, 14) == "Before the raid", tostring(CC:ActivePlanName()))
check("  Share sends it the same way", (function()
	local n = #SENT
	ed:Do("share")
	RunTimers(); Advance(5)
	for i = n + 1, #SENT do if SENT[i].msg:match("^P:2:") then return true end end
end)())
CC.nextBoss = { id = 2732, difficulty = 1, name = "Oggleflint" }
CC:LearnBossTimes(PICK_BOSSES[1].id, nil, { ["Molten Spray"] = { 20, 50 } })
ed:Reload()
check("  casts learned (from any pull on no difficulty): the line goes", not ed.noCasts:IsShown())
CC:LearnBossTimes(PICK_BOSSES[2].id, 14, { ["Grave Chill"] = { 30 } })
ed:Do("boss", 2)
check("  casts learned on a difficulty show in the picked view too", not ed.noCasts:IsShown() and #(ed.slots or {}) > 0,
	tostring(ed.slots and #ed.slots))
ed:Do("boss", 1)
-- in an instance, the board's Edit plan and opening the Plans tab show Where you are; the saved pick stays
CC.optionsFrame:Hide()
CC:OpenPlanEditor()
check("in an instance, Edit plan opens on Where you are, the pick kept", ed:InstancePick() == nil and ed:Boss().id == 2732
	and db.planInstance == PICK and ed.instanceDrop.text:GetText() == "Ragefire Chasm", ed:Boss().name)
CC.optionsFrame:Hide()
CC.optionsFrame:Show()
check("  and so does opening Settings on the Plans tab", ed:InstancePick() == nil and ed:Boss().id == 2732)
local inside = CC.InstanceBosses
CC.InstanceBosses = function() return nil end
CC.nextBoss = nil
CC.optionsFrame:Hide()
CC:OpenPlanEditor()
check("out of an instance, the saved pick shows", ed:InstancePick() == PICK and ed:Boss().id == PICK_BOSSES[1].id
	and ed.name == "Before the raid", tostring(ed.name))
ed:Do("instance", "here")
check("picking Where you are: saved as nil, today's list (the bosses CDC knows)", db.planInstance == nil and ed:InstancePick() == nil
	and ed.instanceDrop.text:GetText() == "Where you are" and ed.bossHead:GetText() == "Bosses", ed.bossHead:GetText())
-- a saved pick the list doesn't have is Where you are
db.planInstance = 987654
ed:Reload()
check("a saved pick the list lacks: dropped, Where you are", db.planInstance == nil and ed:InstancePick() == nil)
CC.InstanceBosses = inside
if not listClient then
	EJ_GetNumTiers, EJ_GetCurrentTier, EJ_SelectTier, EJ_GetInstanceByIndex = nil, nil, nil, nil
	EJ_GetEncounterInfoByIndex, EJ_SelectInstance, EJ_GetInstanceInfo = nil, nil, nil
	CC.planInstances = nil
end
check("the picker: no Lua errors", #ERRORS == 0, ERRORS[1])

-- no game template or game chrome: every control is the CDC kit's or drawn by PlanEditor.lua
local made, realCreate = {}, CreateFrame
CreateFrame = function(otype, name, parent, template)
	if template ~= nil then made[#made + 1] = tostring(template) end
	return realCreate(otype, name, parent, template)
end
local fresh = CC:BuildPlanEditor(UIParent, 600)
CreateFrame = realCreate
check("a fresh plan editor builds and asks the game for no frame template", fresh and #made == 0, made[1])
local src = io.open and io.open("PlanEditor.lua", "rb")
if src then
	local text = src:read("*a")
	src:close()
	local bad
	for _, w in ipairs({ "UIPanelButtonTemplate", "InputBoxTemplate", "UIPanelScrollFrameTemplate", "NewGameButton",
		"NewCloseButton", "SetGameButtonArt", "UIDropDownMenu", "OptionsSliderTemplate", "CheckButtonTemplate" }) do
		if text:find(w, 1, true) then bad = bad or w end
	end
	check("PlanEditor.lua names no game template or game button art", bad == nil, bad)
end
check("the editor's buttons are the kit's (a label, no game button parts)", ed.saveBtn.label ~= nil and ed.saveBtn.box ~= nil
	and ed.noteScroll.thumb ~= nil)
check("the editor's text boxes are the kit's edit box in its field", ed.nameBox.field and ed.nameBox:GetParent() == ed.nameBox.field
	and ed.noteBox.field and ed.whenBox.field and ed.nameBox.field.box ~= nil)
check("the rows' hover and picked fills are the kit's rounded fills (corner 8), the remove mark's red (corner 6)",
	ed.lines[1].band.shape.pieces.TL:GetTexture() == CC.MEDIA .. "disc-8"
	and ed.lines[1].glow.shape.pieces.TL:GetTexture() == CC.MEDIA .. "disc-8"
	and ed.lines[1].clear.glow.shape.pieces.TL:GetTexture() == CC.MEDIA .. "disc-6"
	and ed.lines[1].clear.glow.shape.pieces.C.__vertex[1] == 1)

CC.InstanceBosses, CC.BossAbilities, CC.nextBoss = nil, nil, nil
check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT planeditor %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
