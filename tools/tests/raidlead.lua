-- The raid lead build put together (the integrator's harness): the REAL parts (the boss part, Raid lead, Before
-- the pull, the fight timeline) and the seven hosted windows in the one panel, and the same in the Separate
-- style, at 5, 20 and 40 players. Each size: they build, the panel lays them out top down with nothing
-- overlapping and inside its width (folding sections and tabs), the board holds its own boss part, the panel
-- and the board re-stack when the boss part changes its height by itself (a kill, then the next boss), the
-- Separate windows don't run into each other, and switching panel / separate / panel keeps every part working.
-- Also: /cdc lead, panel, separate and join in the one /cdc handler; the panel's gear with the boss part's
-- options; the one fight clock (CC:FightTime from CC.encounterStart) on the board, the boss part and the
-- timeline; a DBM bar's spell ID; a kept pull's instance; the CDTL3 boss marks' icons from the Adventure Guide;
-- Getting Started's ticks and Reset for a held window; the tour through the panel's parts and the board.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/raidlead.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[raidlead %s %s]", HARNESS_TOCFILE, FLAVOR))

---------------------------------------------------------------- the game's instance and journal (as boss.lua stubs them)
-- These are the harness's world, given to every client so the same raid runs on each (boss.lua tests a client
-- without a journal).
INSTANCE = nil
function IsInInstance()
	if INSTANCE then return true, INSTANCE.kind end
	return false, "none"
end
function GetInstanceInfo()
	local i = INSTANCE
	if not i then return "Azeroth", "none", 0, "", 5, 0, false, 0, 0, nil end
	return i.name, i.kind, i.difficulty, i.difficultyName, 20, 0, false, i.mapID, 20, nil
end
function GetDifficultyInfo(id) return ({ [14] = "Normal" })[id], "raid", false, false, false, false, nil, false, 10, 30, true end
function RequestRaidInfo() end
function GetInstanceLockTimeRemaining() return 0, false, 0, 0 end
function GetInstanceLockTimeRemainingEncounter() end
function GetNumSavedInstances() return 0 end
-- the made-up raid (map 2810, journal instance 1302): Garrosk with one ability, Vexmora with six
local EJ_BOSSES = {
	{ name = "Garrosk the Breaker", journal = 2600, encounter = 3001, root = 90 },
	{ name = "Vexmora the Hollow", journal = 2601, encounter = 3002, root = 100 },
}
local SECTIONS = {
	[90]  = { title = "Breaker's Slam", spellID = 600, headerType = 0, abilityIcon = 7001 },
	[100] = { title = "Hollow Wail", spellID = 500, headerType = 0, abilityIcon = 7002, siblingSectionID = 101 },
	[101] = { title = "Shattering Grasp", spellID = 501, headerType = 0, abilityIcon = 7003, siblingSectionID = 102 },
	[102] = { title = "Veil of Shadows", spellID = 502, headerType = 0, abilityIcon = 7004, siblingSectionID = 103 },
	[103] = { title = "Soul Tide", spellID = 503, headerType = 0, abilityIcon = 7005, siblingSectionID = 104 },
	[104] = { title = "Grasping Dark", spellID = 504, headerType = 0, abilityIcon = 7006, siblingSectionID = 105 },
	[105] = { title = "Hush", spellID = 505, headerType = 0, abilityIcon = 7007 },
}
local function journalBoss(id)
	for _, b in ipairs(EJ_BOSSES) do if b.journal == id then return b end end
end
function EJ_GetEncounterInfoByIndex(i, instance)
	local b = instance == 1302 and EJ_BOSSES[i]
	if b then return b.name, "", b.journal, b.root, "link", 1302, b.encounter, 2810 end
end
function EJ_GetEncounterInfo(id)
	local b = journalBoss(id)
	if b then return b.name, "", b.journal, b.root, "link", 1302, b.encounter, 2810 end
end
function EJ_GetCreatureInfo(i, id)
	local b = journalBoss(id)
	if b and i == 1 then return 1, b.name, "", 9000 + b.journal, 8000 + b.journal, 0 end
end
function EJ_GetInstanceForMap() return 1302 end
function EJ_SelectInstance() end
function EJ_GetDifficulty() return 14 end
function EJ_SetDifficulty() end
function EJ_IsValidInstanceDifficulty(d) return d == 14 end
C_EncounterJournal = {
	GetInstanceForGameMap = function(mapID) return mapID == 2810 and 1302 or nil end,
	GetSectionInfo = function(id)
		local s = SECTIONS[id]
		if not s then return nil end
		local copy = {}
		for k, v in pairs(s) do copy[k] = v end
		return copy
	end,
	GetSectionIconFlags = function() return nil end,
}
C_Map = C_Map or {}
C_Map.GetBestMapForUnit = function() return 2200 end

LoadTOC(HARNESS_TOCFILE)
for id, d in pairs(CC.SpellData) do
	SPELLINFO[id] = { d.name, d.icon }
	for _, r in ipairs(d.ranks or {}) do SPELLINFO[r] = { d.name, d.icon } end
end
Login()
CC.db.tourDone = true
local db = CC.db
check("loads with every lane's file: no Lua errors", #ERRORS == 0, ERRORS[1])
for _, k in ipairs({ "boss", "lead", "check", "timeline" }) do
	check("the real " .. k .. " part is registered", type(CC.PART_BUILDERS[k]) == "function")
end

local function Plain(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function Printed(text)
	for _, line in ipairs(PRINTS) do
		if Plain(line):find(text, 1, true) then return true end
	end
	return false
end

-- the raid cooldowns this client has, and the classes that own them (the group cycles through those)
local raid, classes, seen = {}, {}, {}
for id, d in pairs(CC.SpellData) do
	if d.kind == "raid" and not d.consumable and not d.spec then raid[#raid + 1] = id end
end
table.sort(raid)
for _, id in ipairs(raid) do
	local c = CC.SpellData[id].class
	if not seen[c] then seen[c] = true; classes[#classes + 1] = c end
end
for _, c in ipairs({ "PRIEST", "DRUID", "PALADIN", "WARRIOR", "MAGE", "WARLOCK" }) do
	if not seen[c] then seen[c] = true; classes[#classes + 1] = c end
end
check("the client has raid cooldowns to show", #raid > 0, #raid)

local function Group(n)
	GROUP = {}
	STUB_IN_RAID = n > 5
	for i = 1, n - 1 do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = "M" .. i, realm = "Realm",
			class = classes[(i - 1) % #classes + 1], guid = string.format("Player-1-5%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
	RunTimers()
	-- half the raid's cooldowns are running
	for i, m in ipairs(GROUP) do
		for _, id in ipairs(raid) do
			if CC.SpellData[id].class == m.class and i % 2 == 0 then
				CC:SetRemoteCooldown(m.name .. "-Realm", id, GetTime() - 30, m.class)
			end
		end
	end
	Advance(1)
end

local function R(f) return STUB_RECT(f) end

-- The panel's shown pieces, each { label, l, b, r, t } in screen units; a held window's title band (it sits
-- under its header) is taken off its top.
local function PanelItems()
	local p, items = CC.onePanel, {}
	local function add(f, label, cut)
		if f and f:IsVisible() then
			local r = R(f)
			if r then items[#items + 1] = { label = label, l = r[1], b = r[2], r = r[3], t = r[4] - (cut or 0) } end
		end
	end
	for key, h in pairs(p.heads) do add(h, "head " .. key) end
	for key, g in pairs(p.groups) do add(g, "group " .. key) end
	add(p.strip, "tabs")
	add(p.empty, "empty")
	for key, b in pairs(CC.panelBuilt) do if b:GetParent() == p.clip then add(b, "part " .. key) end end
	for key, n in pairs(CC.panelNotes) do if n:GetParent() == p.clip then add(n, "note " .. key) end end
	for _, w in ipairs(CC.WINDOWS) do
		local f = CC[w.frame]
		if CC.hostedBy[w.key] == p.clip then add(f, "window " .. w.key, (f.ccChromeH or 0) * f:GetScale()) end
	end
	table.sort(items, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.label < b.label end)
	return items
end

-- Top down with no two overlapping, each inside the panel's inside width: nil, or what is wrong.
local function PanelProblem()
	local items = PanelItems()
	local clip = R(CC.onePanel.clip)
	if #items == 0 then return "nothing shown" end
	for i, it in ipairs(items) do
		if it.l < clip[1] - 0.5 or it.r > clip[3] + 0.5 then
			return string.format("%s outside the width (%.1f..%.1f in %.1f..%.1f)", it.label, it.l, it.r, clip[1], clip[3])
		end
		local prev = items[i - 1]
		if prev and it.t > prev.b + 0.5 then
			return string.format("%s (top %.1f) runs into %s (bottom %.1f)", it.label, it.t, prev.label, prev.b)
		end
	end
	return nil
end

-- Separate: the raid lead parts' windows and today's shown windows, none overlapping another.
local function SeparateProblem()
	local list = {}
	for key, lw in pairs(CC.looseWindows) do
		if lw:IsVisible() then list[#list + 1] = { label = "part " .. key, r = R(lw) } end
	end
	for _, w in ipairs(CC.WINDOWS) do
		local f = CC[w.frame]
		if f:IsVisible() and f:GetParent() == UIParent then list[#list + 1] = { label = "window " .. w.key, r = R(f) } end
	end
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i].r, list[j].r
			if a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 and a[2] < b[4] - 0.5 and b[2] < a[4] - 0.5 then
				return list[i].label .. " overlaps " .. list[j].label
			end
		end
	end
	return nil
end

local function OpenEverything()
	for _, part in ipairs(CC.PANEL_PARTS) do db.panel.open[part.key] = true end
	CC:RefreshOnePanel(true)
	RunTimers()
end

-- the boss part's own tick (an OnUpdate, which the stub never runs by itself)
local function BossTick(part) part:GetScript("OnUpdate")(part, 1) end

-- the raid, the plan, and what CDC learned of the bosses
INSTANCE = { name = "The Hollow Spire", kind = "raid", difficulty = 14, difficultyName = "Normal", mapID = 2810 }
FireEvent("PLAYER_ENTERING_WORLD", false, false)
RunTimers()
db.bossTimes[3002] = { [14] = { pulls = 2, abilities = {
	["Hollow Wail"] = { at = { 12, 52 }, seen = { 2, 2 } },
	["Soul Tide"] = { at = { 30 }, seen = { 2 } },
	["Unnamed Thing"] = { at = { 40 }, seen = { 2 } },
} } }
db.plans.Vex = { rows = { { at = 20, player = "M2", spellID = raid[1] }, { timer = "Hollow Wail (1)", player = "M4", spellID = raid[1] } },
	boss = 3002, difficulty = 14 }
CC:SetActivePlan("Vex")
check("the raid: two bosses from the journal, the first is next", CC.nextBoss and CC.nextBoss.id == 3001, CC.nextBoss and CC.nextBoss.id)

---------------------------------------------------------------- the one /cdc handler
local slash = SlashCmdList["COOLDOWNCOLLABORATOR"]
check("slash: one /cdc handler, nothing wrapped round it", type(slash) == "function" and debug.getinfo
	and debug.getinfo(slash, "S").source:find("CooldownCollaborator.lua", 1, true) ~= nil,
	debug.getinfo and debug.getinfo(slash, "S").source)

---------------------------------------------------------------- each size
local p = CC.onePanel
local fightSeconds = 0
for _, n in ipairs({ 5, 20, 40 }) do
	local tag = n .. " players: "
	local e0 = #ERRORS
	STUB_IS_LEADER = true
	Group(n)
	if db.panel.mode ~= "panel" then CC:SetPanelMode("panel") end
	CC:SetPanelPartOn("boss", true)
	CC:SetPanelTabs(false)
	OpenEverything()

	check(tag .. "the panel shows, as the leader's", p:IsShown() and CC:PanelRole() == "lead")
	local built = 0
	for _, k in ipairs({ "boss", "lead", "check", "timeline" }) do
		local part = CC.panelBuilt[k]
		if part and part:IsVisible() and part:GetParent() == p.clip and part:GetHeight() > 1 then built = built + 1 end
	end
	check(tag .. "the four raid lead parts are built and shown in the panel", built == 4, built)
	local held = 0
	for _, w in ipairs(CC.WINDOWS) do if CC.hostedBy[w.key] == p.clip then held = held + 1 end end
	check(tag .. "the panel holds all seven windows", held == #CC.WINDOWS, held)
	local why = PanelProblem()
	check(tag .. "folding sections: top down, nothing overlapping, inside the width", why == nil, why)
	check(tag .. "the timeline has a row per raid cooldown owner (16 at most)", CC.panelBuilt.timeline.count >= 1
		and CC.panelBuilt.timeline.count <= 16, CC.panelBuilt.timeline.count)

	CC:SetPanelTabs(true)
	RunTimers()
	why = PanelProblem()
	check(tag .. "tabs: the strip and the chosen part, nothing overlapping", why == nil and p.strip:IsShown(), why)
	for _, k in ipairs({ "boss", "timeline", "check" }) do
		p.tabs[k]:GetScript("OnClick")(p.tabs[k])
		RunTimers()
		why = PanelProblem()
		check(tag .. "tabs: " .. k .. " shows alone under the strip", why == nil and CC.panelBuilt[k]:IsVisible()
			and not CC.frame:IsVisible(), why)
	end
	CC:SetPanelTabs(false)
	OpenEverything()

	-- the board, with its own boss part
	check(tag .. "/cdc lead opens the board", (function() slash("lead"); return CC.boardFrame and CC.boardFrame:IsShown() end)())
	local bf = CC.boardFrame
	check(tag .. "the board holds its own boss part, the panel's is another", bf.boss and bf.boss ~= CC.panelBuilt.boss
		and bf.boss:IsVisible() and type(bf.boss.onResize) == "function" and type(CC.panelBuilt.boss.onResize) == "function")
	local bossBottom = R(bf.boss)[2]
	local headTop = R(bf.heads[1])[4]
	check(tag .. "the board's columns start under its boss part", headTop <= bossBottom + 0.5,
		string.format("%.1f under %.1f", headTop, bossBottom))

	-- a kill: a minute on, the boss part moves to the next boss by itself and grows; both hosts re-stack
	FireEvent("ENCOUNTER_START", 3001, "Garrosk the Breaker", 14, n)
	Advance(5)
	fightSeconds = CC:FightTime()
	check(tag .. "the one fight clock: CC:FightTime counts from the encounter's start", fightSeconds and math.abs(fightSeconds - 5) < 0.01,
		fightSeconds)
	CC:RefreshBoard()
	check(tag .. "  the board's title line shows it", Plain(bf.sub:GetText()):find("0:05", 1, true) ~= nil, bf.sub:GetText())
	check(tag .. "  so does the timeline", Plain(CC.panelBuilt.timeline.header:GetText()):find("0:05", 1, true) ~= nil,
		CC.panelBuilt.timeline.header:GetText())
	BossTick(CC.panelBuilt.boss)
	check(tag .. "  and the boss part", Plain(CC.panelBuilt.boss.state:GetText()):find("0:05", 1, true) ~= nil,
		CC.panelBuilt.boss.state:GetText())
	FireEvent("ENCOUNTER_END", 3001, "Garrosk the Breaker", 14, n, 1)
	RunTimers()
	check(tag .. "the kept pull has its instance", db.pulls[#db.pulls] and db.pulls[#db.pulls].instance == 2810,
		db.pulls[#db.pulls] and tostring(db.pulls[#db.pulls].instance))
	check(tag .. "after the fight there is no fight time", CC:FightTime() == nil)
	CC:RefreshOnePanel(true)
	CC:RefreshBoard()
	RunTimers()
	local part, bpart = CC.panelBuilt.boss, bf.boss
	local before, boardBefore = part:GetHeight(), bpart:GetHeight()
	CC.bossLast.at = GetTime() - 61            -- the minute the kill stays, gone without a host's refresh
	local dirty, boardRuns = 0, 0
	local realDirty, realBoard = CC.PanelDirty, CC.RefreshBoard
	CC.PanelDirty = function(self) dirty = dirty + 1; return realDirty(self) end
	CC.RefreshBoard = function(self) boardRuns = boardRuns + 1; return realBoard(self) end
	BossTick(part)
	BossTick(bpart)
	RunTimers()
	CC.PanelDirty, CC.RefreshBoard = realDirty, realBoard
	check(tag .. "the boss part moved to the next boss and grew by itself", part.encounter == 3002 and part:GetHeight() > before + 1
		and bpart:GetHeight() > boardBefore, string.format("%s %.1f -> %.1f", tostring(part.encounter), before, part:GetHeight()))
	check(tag .. "  its onResize asked both hosts to lay out again", dirty >= 1 and boardRuns >= 1, dirty .. " " .. boardRuns)
	why = PanelProblem()
	check(tag .. "  the panel re-stacked under it", why == nil, why)
	check(tag .. "  the board's columns moved down under it", R(bf.heads[1])[4] <= R(bpart)[2] + 0.5)

	-- Separate, and back
	slash("separate")
	RunTimers()
	CC:RefreshOnePanel(true)
	RunTimers()
	check(tag .. "separate: the windows are their own, the panel hidden", db.panel.mode == "separate" and not p:IsShown()
		and CC.frame:GetParent() == UIParent and next(CC.hostedBy) == nil)
	local apart = 0
	for _, k in ipairs({ "boss", "lead", "check", "timeline" }) do
		local lw = CC.looseWindows[k]
		if lw and lw:IsShown() and CC.panelBuilt[k]:GetParent() == lw.body and CC.panelBuilt[k]:IsVisible() then apart = apart + 1 end
	end
	check(tag .. "separate: each raid lead part in its own window", apart == 4, apart)
	why = SeparateProblem()
	check(tag .. "separate: no window runs into another", why == nil, why)
	-- a part that grows in Separate pushes the ones under it down
	db.panel.open.timeline = true
	CC:RefreshOnePanel(true)
	why = SeparateProblem()
	check(tag .. "separate: still apart after a refresh", why == nil, why)

	slash("panel")
	RunTimers()
	OpenEverything()
	check(tag .. "back in the panel: every window and part held again", CC.hostedBy.main == p.clip and CC.panelBuilt.boss:GetParent() == p.clip
		and next(CC.looseWindows) == nil and p:IsShown())
	why = PanelProblem()
	check(tag .. "  laid out with nothing overlapping", why == nil, why)
	slash("separate"); RunTimers(); slash("panel"); RunTimers(); OpenEverything()
	why = PanelProblem()
	check(tag .. "  and again after a second round trip", why == nil, why)

	-- a part pulled out, then /cdc join
	CC:PullPanelPart("timeline", false)
	RunTimers()
	check(tag .. "a part pulled out is its own window", CC.looseWindows.timeline and CC.looseWindows.timeline:IsShown())
	PRINTS = {}
	slash("join")
	RunTimers()
	check(tag .. "/cdc join puts it back", CC.looseWindows.timeline == nil and Printed("1 part is back in the panel."))
	why = PanelProblem()
	check(tag .. "  and the panel lays out with it", why == nil, why)

	-- a raid member's panel at this size: the leader's parts go, the boss and timeline stay where switched on
	STUB_IS_LEADER = false
	CC:SetPanelPartOn("boss", true)
	OpenEverything()
	why = PanelProblem()
	check(tag .. "a member's panel: no Raid lead or Before the pull, laid out cleanly", why == nil and not CC.panelBuilt.lead:IsVisible()
		and not CC.panelBuilt.check:IsVisible() and CC.panelBuilt.boss:IsVisible(), why)
	STUB_IS_LEADER = true
	OpenEverything()

	-- the next size starts from the first boss again
	CC.bossKills[3001] = nil
	CC.bossLast = nil
	CC.bossListDirty = true
	CC:UpdateNextBoss()
	check(tag .. "nothing raised a Lua error", #ERRORS == e0, ERRORS[e0 + 1])
end

---------------------------------------------------------------- the panel's gear: the boss part's options
local e1 = #ERRORS
CC:TogglePanelSettings()
local s = CC.panelSettings
check("gear: the boss part's four options and the three attempt sources (the kit's checks and choice row)", s:IsShown()
	and #s.bossBoxes == 4 and #s.sources.choices == 3)
local box
for _, cb in ipairs(s.bossBoxes) do if cb.key == "portrait" then box = cb end end
check("gear: the boxes show db.bossPart", box and box.mark:IsShown())
local h0 = CC.panelBuilt.boss:GetHeight()
box:GetScript("OnClick")(box)
RunTimers()
check("gear: Boss portrait off is saved and the boss part loses its picture", db.bossPart.portrait == false
	and not CC.panelBuilt.boss.portrait:IsShown() and not CC.boardFrame.boss.portrait:IsShown())
check("  the panel still lays out cleanly", PanelProblem() == nil, PanelProblem())
box:GetScript("OnClick")(box)
local cdc
for _, b in ipairs(s.sources.buttons) do if b.value == "cdc" then cdc = b end end
cdc:GetScript("OnClick")(cdc)
check("gear: an attempts source is saved, lit and explained", db.bossPart.attemptsFrom == "cdc" and cdc.on
	and s.sourceHint:GetText() == CC.BOSS_ATTEMPT_HINTS.cdc and db.bossPart.portrait == true, s.sourceHint:GetText())
check("  the board's gear shows the same", (function()
	CC:ToggleBoardPop()
	local ok = CC.boardPop:IsShown() and CC.boardPop.hint:GetText() == CC.BOSS_ATTEMPT_HINTS.cdc
	CC:ToggleBoardPop()
	return ok
end)())
db.bossPart.attemptsFrom = "dbm"
s:Hide()
check("gear: no Lua errors", #ERRORS == e1, ERRORS[e1 + 1])
check("  (the boss part kept its height through the round trip)", math.abs(CC.panelBuilt.boss:GetHeight() - h0) < 0.5)

---------------------------------------------------------------- learning and the CDTL3 marks
FireEvent("ENCOUNTER_START", 3002, "Vexmora the Hollow", 14, 20)
CC:OnBossBar("dbm", "t1", "Hollow Wail (1)", 30, "cd", 500)
CC:OnBossBar("dbm", "t2", "Soul Tide (1)", 40, "cd", "ej1234")
check("DBM bar: a plain spell ID is kept on the live bar", CC.bossBars["Hollow Wail (1)"] and CC.bossBars["Hollow Wail (1)"].spellID == 500)
check("  one that isn't a number is left out", CC.bossBars["Soul Tide (1)"] and CC.bossBars["Soul Tide (1)"].spellID == nil)
CC:OnBossBar("dbm", "t3", "Hush (1)", 20, "cd", SECRET)
check("  a hidden one too", CC.bossBars["Hush (1)"] and CC.bossBars["Hush (1)"].spellID == nil)
FireEvent("ENCOUNTER_END", 3002, "Vexmora the Hollow", 14, 20, 0)
RunTimers()
local marks = CC:BuildFightMarks()
local icon = {}
for _, m in ipairs(marks) do if m.kind == "boss" then icon[m.label] = m.icon end end
check("CDTL3 marks: a learned cast takes its Adventure Guide icon by name", icon["Hollow Wail (1)"] == 7002 and icon["Soul Tide (1)"] == 7005,
	tostring(icon["Hollow Wail (1)"]))
check("  a cast the journal doesn't name keeps the question mark", icon["Unnamed Thing (1)"] == "Interface\\Icons\\INV_Misc_QuestionMark",
	tostring(icon["Unnamed Thing (1)"]))

---------------------------------------------------------------- Getting Started knows the held windows
local e2 = #ERRORS
local lanes = CC:WindowEntry("lanes")
CC:SetWindowOn(lanes, true)
RunTimers()
check("Getting Started: On for a held window switches its part on in the panel", CC:PanelPartOn("lanes", "lead") and CC:WindowIsOn(lanes)
	and p.heads.lanes and p.heads.lanes:IsShown())
CC:SetWindowOn(lanes, false)
check("  and Off takes it out of the panel", not CC:PanelPartOn("lanes", "lead") and not CC:WindowIsOn(lanes) and not p.heads.lanes:IsShown())
slash("lanes")
check("  /cdc lanes in the one panel switches its part on", CC:PanelPartOn("lanes", "lead") and p.heads.lanes:IsShown())
slash("lanes")
check("  and off", not CC:PanelPartOn("lanes", "lead") and not p.heads.lanes:IsShown())
local main = CC:WindowEntry("main")
CC:SetWindowOn(main, false)
check("  the main panel too: its part goes, the main frame isn't closed behind the panel's back", not CC:WindowIsOn(main)
	and db.panelClosed == false and not CC.frame:IsShown())
CC:SetWindowOn(main, true)
OpenEverything()
check("  and comes back in the panel", CC:WindowIsOn(main) and CC.frame:IsShown() and CC.frame:GetParent() == p.clip)
CC:PullPanelPart("dead", false)
RunTimers()
CC:ResetWindow(CC:WindowEntry("dead"))
RunTimers()
check("Reset on a part pulled out puts it back in the panel", CC.looseWindows.dead == nil and CC.hostedBy.dead == p.clip)
CC:ResetWindow(main)
RunTimers()
check("Reset on a held window keeps it in its place in the panel", CC.hostedBy.main == p.clip and CC.frame:GetParent() == p.clip
	and PanelProblem() == nil, PanelProblem())
CC:OpenOptions()
CC.startPage.refresh()
local rowsOk = true
for _, row in ipairs(CC.startPage.rows) do
	if row.on:GetChecked() ~= CC:PanelPartOn(row.window.key, "lead") then rowsOk = false end
end
check("Getting Started's ticks are the panel's parts", rowsOk)
CC.optionsFrame:Hide()
check("Settings: ShowPage is there for other files", type(CC.optionsFrame.ShowPage) == "function")
check("Getting Started: no Lua errors", #ERRORS == e2, ERRORS[e2 + 1])

---------------------------------------------------------------- the tour walks the panel's parts and the board
local e3 = #ERRORS
db.board.state = "closed"
CC:RefreshBoard()
check("tour: starts in the one panel", CC:StartTour(true) and CC.tour ~= nil)
local steps = CC.tour.steps
local keys = {}
for i, st in ipairs(steps) do keys[i] = st.key end
check("tour: the panel's parts in its order, then the board", table.concat(keys, ",")
	== "boss,lead,check,timeline,essentials,main,lanes,dead,externals,mana,burst,board", table.concat(keys, ","))
local f = CC.tourFrame
local walked, bad = 0, nil
for i, st in ipairs(steps) do
	local target
	if st.board then target = CC.boardFrame
	elseif st.part then target = CC.panelBuilt[st.key]
	else target = CC[st.frame] end
	local okStep = f:IsShown() and f.edge:IsShown() and target and target:IsVisible()
		and Plain(f.head:GetText()) == string.format("%d of %d \194\183 %s", i, #steps, st.label)
		and f.body:GetText():find(CC.WINDOW_HELP[st.key].line, 1, true) == 1
	if not st.board then okStep = okStep and p:IsShown() and (st.part or CC.hostedBy[st.key] == p.clip) end
	if okStep then walked = walked + 1 elseif not bad then bad = i .. " " .. st.key end
	if i < #steps then f.next:GetScript("OnClick")(f.next) end
end
check("tour: each step shows its part open in the panel (or the board), the gold edge and its line", walked == #steps, bad)
check("tour: an off part shows for its step, with where to switch it on", (function()
	CC:TourStep(7)   -- the Lane view, off in the leader's set
	return CC.tourFrame.body:GetText():find("panel's gear", 1, true) ~= nil and CC.frame ~= nil and CC.laneFrame:IsVisible()
end)())
check("tour: the last step is the board, shown though it was put away, with Lock in place", (function()
	CC:TourStep(#steps)
	return CC.boardFrame:IsShown() and f.lock:IsShown() and db.board.state == "closed"
end)())
CC:EndTour()
RunTimers()
check("tour: at the end nothing it showed stays (the board put away again, the Lane view out of the panel)",
	CC.panelShowing == nil and CC.tourBoard == nil and not CC.boardFrame:IsShown() and not (p.heads.lanes and p.heads.lanes:IsShown())
	and not CC:PanelPartOn("lanes", "lead"))
check("tour: no Lua errors", #ERRORS == e3, ERRORS[e3 + 1])
db.board.state = "docked"

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT raidlead %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
