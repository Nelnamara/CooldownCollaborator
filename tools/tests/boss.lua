-- The boss part (raid lead view, lane C): the instance's bosses from the Encounter Journal (the journal's
-- encounter mapped onto the ID ENCOUNTER_START gives), killed ones from the lockout, the next boss (and the plan
-- it makes active), the abilities from the journal's section tree with their role marks and clean text, the
-- portrait, the attempts from DBM, BigWigs and CDC's own count (and odd or missing boss-mod tables), the part
-- laid out narrow, normal and wide with each piece switched off, the countdowns, the state, boss health
-- (hidden values on Retail and Forever), the ability tooltip, a client with no journal at all, and the built-in
-- boss list of the clients without one (a fresh dungeon, the no-abilities line, the portrait from the target and
-- boss1, the difficulty rows).
-- node tools/tests/run.js <addon folder> <interface> tools/tests/boss.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[boss %s %s]", HARNESS_TOCFILE, FLAVOR))

---------------------------------------------------------------- the game's instance, lockout and journal
-- Every function below is in Ketho's annotations for Retail, MoP Classic and Classic Era (flavor 0xF); the
-- harness gives them to every client so both paths run on each, and a later scenario takes the journal away.
INSTANCE = nil   -- { name, kind, difficulty, difficultyName, mapID }
function IsInInstance()
	if INSTANCE then return true, INSTANCE.kind end
	return false, "none"
end
function GetInstanceInfo()
	local i = INSTANCE
	if not i then return "Azeroth", "none", 0, "", 5, 0, false, 0, 0, nil end
	return i.name, i.kind, i.difficulty, i.difficultyName, 20, 0, false, i.mapID, 20, nil
end
function GetDifficultyInfo(id)
	local names = { [9] = "40 Player", [14] = "Normal", [15] = "Heroic", [16] = "Mythic" }
	return names[id], "raid", id == 15, false, false, id == 16, nil, false, 10, 30, true
end
function RequestRaidInfo() RAIDINFO_ASKED = (RAIDINFO_ASKED or 0) + 1 end
LOCK = {}        -- the lock we stand in: { { name, killed }, ... }
function GetInstanceLockTimeRemaining() return 3600, false, #LOCK, 0 end
function GetInstanceLockTimeRemainingEncounter(i) local e = LOCK[i]; if e then return e[1], "", e[2], false end end
SAVED = {}       -- { { name, difficulty, mapID, encounters = { { name, killed } } } }
function GetNumSavedInstances() return #SAVED end
function GetSavedInstanceInfo(i)
	local s = SAVED[i]
	if s then return s.name, 1, 3600, s.difficulty, true, false, 0, true, 40, "", #s.encounters, 0, false, s.mapID end
end
function GetSavedInstanceEncounterInfo(i, j)
	local e = SAVED[i] and SAVED[i].encounters[j]
	if e then return e[1], 0, e[2], false end
end
C_Map = C_Map or {}
C_Map.GetBestMapForUnit = function() return 2200 end
C_RaidLocks = { IsEncounterComplete = function(mapID, encounter, difficulty) return RAIDLOCK_DONE[encounter] == true end }
RAIDLOCK_DONE = {}

-- the made-up raid: The Hollow Spire (map 2810, journal instance 1302), three bosses
local EJ_BOSSES = {
	{ name = "Garrosk the Breaker", journal = 2600, encounter = 3001, root = 90 },
	{ name = "Vexmora the Hollow", journal = 2601, encounter = 3002, root = 100 },
	{ name = "The Veiled Choir", journal = 2602, encounter = 3003, root = 200 },
}
EJ_DIFF, EJ_SELECTED, SECTION_READS = 14, 1190, 0   -- the player last browsed another instance (1190) on Normal
local SECTIONS = {
	[90]  = { title = "Breaker's Slam", spellID = 600, headerType = 0, abilityIcon = 7001, description = "Slams." },
	-- Vexmora: a phase header, its abilities under it, then the Overview text, a mythic-only one and a repeat
	[100] = { title = "Phase One: The Hollow", spellID = 0, headerType = 1, firstChildSectionID = 101, siblingSectionID = 103 },
	[101] = { title = "Hollow Wail", spellID = 500, headerType = 0, abilityIcon = 7002, siblingSectionID = 102,
		description = "|cFFFF0000Vexmora|r wails, dealing |Hspell:500|h[Shadow]|h damage$bullet; to all players.$[16 Mythic: more.$]|n" },
	[102] = { title = "Shattering Grasp", spellID = 501, headerType = 0, abilityIcon = 0, description = "Crushes |T123:0|t her target." },
	[103] = { title = "Overview", spellID = 0, headerType = 3, firstChildSectionID = 104, siblingSectionID = 105 },
	[104] = { title = "Healers", spellID = 502, headerType = 0, description = "Heal through the wails." },
	[105] = { title = "Veil of Shadows", spellID = 503, headerType = 0, abilityIcon = 7003, filteredByDifficulty = true,
		siblingSectionID = 106 },
	[106] = { title = "Hollow Wail", spellID = 500, headerType = 0, abilityIcon = 7002 },
	[200] = { title = "Choral Surge", spellID = 700, headerType = 0, abilityIcon = 7004 },
}
local FLAGS = { [101] = { 2 }, [102] = { 0, 4 }, [105] = { 7 } }
-- the journal's tiers (the plan editor's instance picker): the newest, 12, has the raid and two dungeons; the
-- player last browsed tier 3. Selecting a tier may move the selected instance (the harness drops it), so a reader
-- must put both back.
EJ_TIER, TIER_SELECTS = 3, 0
local EJ_TIERS = { [12] = { raid = { { 1302, "The Hollow Spire", 2810 } },
	party = { { 1310, "Ember Vault", 2820 }, { 1311, "The Sunken Choir", 2821 } } } }
local function journalBoss(id)
	for _, b in ipairs(EJ_BOSSES) do if b.journal == id then return b end end
end
local function addJournal()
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
	function EJ_SelectInstance(id) EJ_SELECTED = id end
	-- no ID: the selected instance; its link carries the ID ("|Hjournal:0:<id>:<difficulty>|h")
	function EJ_GetInstanceInfo(id)
		id = id or EJ_SELECTED
		if id then return "Instance " .. id, "", 0, 0, 0, 0, 0, "|cff66bbff|Hjournal:0:" .. id .. ":" .. EJ_DIFF .. "|h[Instance]|h|r", true, 0, 0, true end
	end
	function EJ_GetNumTiers() return 12 end
	function EJ_GetCurrentTier() return EJ_TIER end
	function EJ_SelectTier(t) EJ_TIER, EJ_SELECTED, TIER_SELECTS = t, nil, TIER_SELECTS + 1 end
	function EJ_GetInstanceByIndex(i, raid)
		local tier = EJ_TIERS[EJ_TIER]
		local e = tier and tier[raid and "raid" or "party"][i]
		if e then return e[1], e[2], "", 0, 0, 0, 0, 0, "link", true, e[3], 0, raid end
	end
	function EJ_GetDifficulty() return EJ_DIFF end
	function EJ_SetDifficulty(d) EJ_DIFF = d end
	function EJ_IsValidInstanceDifficulty(d) return d == 14 or d == 15 or d == 16 end
	C_EncounterJournal = {
		GetInstanceForGameMap = function(mapID) return mapID == 2810 and 1302 or nil end,
		GetSectionInfo = function(id)
			SECTION_READS = SECTION_READS + 1
			local s = SECTIONS[id]
			if not s then return nil end
			local copy = {}
			for k, v in pairs(s) do copy[k] = v end
			-- the mythic-only one is filtered on every difficulty but Mythic, as the journal does it
			if id == 105 then copy.filteredByDifficulty = EJ_DIFF ~= 16 end
			return copy
		end,
		GetSectionIconFlags = function(id) return FLAGS[id] end,
	}
end
local function dropJournal()
	EJ_GetEncounterInfoByIndex, EJ_GetEncounterInfo, EJ_GetCreatureInfo, EJ_GetInstanceForMap = nil, nil, nil, nil
	EJ_SelectInstance, EJ_GetDifficulty, EJ_SetDifficulty, EJ_IsValidInstanceDifficulty = nil, nil, nil, nil
	EJ_GetInstanceInfo, EJ_GetNumTiers, EJ_GetCurrentTier, EJ_SelectTier, EJ_GetInstanceByIndex = nil, nil, nil, nil, nil
	C_EncounterJournal = nil
end
addJournal()

-- boss1 and its health (HEALTH = SECRET: Midnight's hidden values)
BOSS_UP, HEALTH, HEALTH_MAX = false, 1000, 1000
local unitExists = UnitExists
function UnitExists(u) if u == "boss1" then return BOSS_UP end return unitExists(u) end
function UnitHealth(u) if u == "boss1" and BOSS_UP then return HEALTH end return 0 end
function UnitHealthMax(u) if u == "boss1" and BOSS_UP then return HEALTH_MAX end return 0 end

-- the tooltip keeps its lines
TIP = {}
rawset(GameTooltip, "SetOwner", function(self) TIP = {} end)
rawset(GameTooltip, "AddLine", function(self, text) TIP[#TIP + 1] = tostring(text) end)
local function tipHas(s)
	for _, l in ipairs(TIP) do if l:find(s, 1, true) then return true end end
	return false
end

LoadTOC(HARNESS_TOCFILE)
Login()
local db = CC.db
check("loads without errors", #ERRORS == 0, ERRORS[1])

---------------------------------------------------------------- outside an instance
check("outside: no bosses", CC:InstanceBosses() == nil and CC.nextBoss == nil)
local part = CC.PART_BUILDERS.boss(UIParent)
local h0 = part:Refresh(300)
check("outside: the part says so and is one line", part.diff:GetText() == "not in an instance" and h0 < 24, h0)

---------------------------------------------------------------- in the raid: bosses, killed, next
INSTANCE = { name = "The Hollow Spire", kind = "raid", difficulty = 15, difficultyName = "Heroic", mapID = 2810 }
LOCK = { { "Garrosk the Breaker", true }, { "Vexmora the Hollow", false } }
FireEvent("PLAYER_ENTERING_WORLD", false, false)
local list = CC:InstanceBosses()
check("instance: name, difficulty and three bosses", list and list.instanceName == "The Hollow Spire"
	and list.difficultyID == 15 and list.difficultyName == "Heroic" and #list.bosses == 3, list and #list.bosses)
check("instance: the journal's 7th value is the encounter ID", list.bosses[2].encounter == 3002
	and list.bosses[2].journal == 2601 and list.bosses[2].name == "Vexmora the Hollow")
check("instance: the lockout marks the dead one", list.bosses[1].killed == true and list.bosses[2].killed == false
	and list.bosses[3].killed == false)
check("instance: the lockout was asked for", (RAIDINFO_ASKED or 0) >= 1)
check("next boss: the first not killed", CC.nextBoss and CC.nextBoss.id == 3002 and CC.nextBoss.difficulty == 15,
	CC.nextBoss and CC.nextBoss.id)
db.plans.Vex = { rows = { { at = 10, player = "Bram", spellID = 740 } }, boss = 3002, difficulty = 15 }
CC:SetActivePlan("Vex")
check("next boss: its plan is the active one", CC:ActivePlanName() == "Vex", tostring(CC:ActivePlanName()))
RAIDLOCK_DONE[3002] = true
FireEvent("UPDATE_INSTANCE_INFO")
check("lockout update: C_RaidLocks says the second is done, the third is next", CC.nextBoss and CC.nextBoss.id == 3003)
RAIDLOCK_DONE[3002] = nil
FireEvent("UPDATE_INSTANCE_INFO")
check("lockout update: back to the second", CC.nextBoss and CC.nextBoss.id == 3002)

---------------------------------------------------------------- abilities, portrait
local abil = CC:BossAbilities(3002)
local names = {}
for _, a in ipairs(abil or {}) do names[#names + 1] = a.name end
check("abilities: the section tree in order, overview, mythic-only and repeats left out",
	table.concat(names, ",") == "Hollow Wail,Shattering Grasp", table.concat(names, ","))
check("abilities: spell IDs and icons", abil[1].spellID == 500 and abil[1].icon == 7002 and abil[2].spellID == 501)
check("abilities: role marks from the icon flags", abil[1].flags.healer and not abil[1].flags.tank
	and abil[2].flags.tank and abil[2].flags.deadly)
check("abilities: the journal's markup cleaned", abil[1].description == "Vexmora wails, dealing Shadow damage- to all players.Mythic: more.",
	abil[1].description)
check("abilities: an icon in the text is dropped", abil[2].description == "Crushes her target.", abil[2].description)
check("abilities: read on the instance's difficulty, the journal's own instance and difficulty put back",
	EJ_SELECTED == 1190 and EJ_DIFF == 14, tostring(EJ_SELECTED) .. " " .. tostring(EJ_DIFF))
local reads = SECTION_READS
check("abilities: kept per boss", CC:BossAbilities(3002) == abil and SECTION_READS == reads)
check("abilities: nil for a boss the journal doesn't know", CC:BossAbilities(9999) == nil)
-- the Adventure Guide open: it answers for what the player browses, so the read is used but never kept
EncounterJournal = { IsShown = function() return true end }
local readsOpen = SECTION_READS
local open1 = CC:BossAbilities(3003)
local open2 = CC:BossAbilities(3003)
check("abilities: with the Adventure Guide open, read but not kept, its selection untouched",
	open1 and open1[1].name == "Choral Surge" and open2 ~= open1 and SECTION_READS >= readsOpen + 2
	and EJ_SELECTED == 1190 and EJ_DIFF == 14, SECTION_READS - readsOpen)
EncounterJournal = nil
local closed1 = CC:BossAbilities(3003)
check("abilities: kept again once it is closed", closed1 and CC:BossAbilities(3003) == closed1)
check("portrait: the journal's creature picture", CC:BossPortrait(3002) == 8000 + 2601, CC:BossPortrait(3002))

---------------------------------------------------------------- attempts
local a = CC:BossAttempts(3002, 15, "cdc")
check("attempts cdc: nothing yet", a and a.pulls == 0 and a.tonight == 0 and a.longest == nil and a.source == "cdc")
CC:KeepPull({ encounter = 3002, difficulty = 15, boss = "Vexmora the Hollow", success = false, length = 100, entries = {} })
CC:KeepPull({ encounter = 3002, difficulty = 15, boss = "Vexmora the Hollow", success = false, length = 192, entries = {} })
CC:KeepPull({ encounter = 3002, difficulty = 16, boss = "Vexmora the Hollow", success = true, length = 300, entries = {} })
a = CC:BossAttempts(3002, 15, "cdc")
check("attempts cdc: the night's pulls on this difficulty", a.pulls == 2 and a.wipes == 2 and a.kills == 0
	and a.tonight == 2 and a.longest == 192 and a.bestKill == nil, a.pulls)
local none, why = CC:BossAttempts(3002, 15, "dbm")
check("attempts dbm: not loaded", none == nil and why == "missing")
DBM = { Mods = {
	"not a mod", { combatInfo = 5, stats = "x" }, { engageId = { 1, 2 }, stats = {} },
	{ combatInfo = { eId = 3002 }, stats = { heroicPulls = 6, heroicKills = 1, heroicBestTime = 250, mythicPulls = 2 } },
} }
a = CC:BossAttempts(3002, 15, "dbm")
check("attempts dbm: the mod whose combat info has the encounter, on this difficulty", a and a.pulls == 6 and a.kills == 1
	and a.wipes == 5 and a.bestKill == 250 and a.tonight == 2 and a.longest == 192 and a.source == "dbm", a and a.pulls)
DBM.Mods[5] = { engageId = "9,3003", stats = { heroicPulls = 3, heroicKills = 0 } }
a = CC:BossAttempts(3003, 15, "dbm")
check("attempts dbm: an engage ID list as text", a and a.pulls == 3 and a.bestKill == nil)
none, why = CC:BossAttempts(3001, 15, "dbm")
check("attempts dbm: no mod for that boss", none == nil and why == "none")
none, why = CC:BossAttempts(3002, 15, "bigwigs")
check("attempts bigwigs: not loaded", none == nil and why == "missing")
BigWigsStatsDB = { [1] = "odd", [2810] = { [2601] = { heroic = { kills = 2, wipes = 7, best = 240 }, normal = 5 } } }
a = CC:BossAttempts(3002, 15, "bigwigs")
check("attempts bigwigs: the stats under the journal ID", a and a.pulls == 9 and a.wipes == 7 and a.kills == 2
	and a.bestKill == 240 and a.source == "bigwigs", a and a.pulls)
none, why = CC:BossAttempts(3002, 14, "bigwigs")
check("attempts bigwigs: a difficulty that isn't a table", none == nil and why == "none")
BigWigs = { IterateBossModules = function() return pairs({ x = { engageId = 3003, instanceId = 2810, journalId = 2602 } }) end }
BigWigsStatsDB[2810][2602] = { heroic = { kills = 1, wipes = 0 } }
a = CC:BossAttempts(3003, 15, "bigwigs")
check("attempts bigwigs: the module's own keys", a and a.pulls == 1 and a.kills == 1)
BigWigs = { IterateBossModules = function() error("boom") end }
a = CC:BossAttempts(3002, 15, "bigwigs")
check("attempts bigwigs: a core that errors falls back to the journal ID", a and a.pulls == 9)
check("attempts: no Lua errors from odd tables", #ERRORS == 0, ERRORS[1])

---------------------------------------------------------------- the part, out of a fight
CC:LearnBossTimes(3002, 15, { ["Hollow Wail"] = { 45, 105 } })
db.bossPart.attemptsFrom = "dbm"
part = CC.PART_BUILDERS.boss(UIParent)
local h = part:Refresh(300)
local function rowsShown()
	local n = 0
	for _, r in ipairs(part.rows) do if r:IsShown() then n = n + 1 end end
	return n
end
local function x(f) return f.__anchors[1][4] end
check("part: name, difficulty, not pulled", part.name:GetText() == "Vexmora the Hollow" and part.diff:GetText() == "Heroic"
	and part.state:GetText() == "not pulled", part.state:GetText())
check("part: two ability rows in one column on the right", rowsShown() == 2 and part.rows[1]:GetWidth() == 124
	and x(part.rows[1]) == x(part.rows[2]) and x(part.rows[1]) == 300 - 124)
check("part: the first learned time out of a fight", part.rows[1].time:GetText() == "0:45" and part.rows[2].time:GetText() == "",
	part.rows[1].time:GetText())
check("part: a short health bar beside the portrait", part.bar:IsShown() and part.bar:GetWidth() <= 230
	and x(part.bar) == 49 and part.pct:GetText() == "100%", part.bar:GetWidth())
check("part: the health bar's track rounded (corner 7) inside a rounded black outline", part.bar.track
	and part.bar.track.shape.pieces.TL:GetTexture() == CC.MEDIA .. "disc-7" and part.bar.track.shape.pieces.C.__vertex[1] == 0.11
	and part.bar.edge.shape.pieces.TL:GetTexture() == CC.MEDIA .. "disc-8" and part.bar.edge.__anchors[1][4] == -1)
check("part: the portrait", part.portrait:IsShown() and part.portrait:GetTexture() == 8000 + 2601)
check("part: DBM's attempts line", (part.attempts:GetText() or ""):find("from DBM", 1, true) ~= nil
	and part.attempts:GetText():find("6", 1, true) ~= nil, part.attempts:GetText())
check("part: the height covers the portrait", h >= 16 + 4 + 40, h)
local hw = part:Refresh(700)
check("part: wide, the abilities take two columns", rowsShown() == 2 and x(part.rows[2]) > x(part.rows[1])
	and part.rows[1].__anchors[1][5] == part.rows[2].__anchors[1][5] and part.bar:GetWidth() == 230, x(part.rows[2]))
local hn = part:Refresh(250)
check("part: narrow, the abilities go under, full width", rowsShown() == 2 and x(part.rows[1]) == 0
	and part.rows[1]:GetWidth() == 250 and hn > hw, hn)
db.bossPart.attemptsFrom = "bigwigs"
part:Refresh(300)
check("part: BigWigs' attempts line", (part.attempts:GetText() or ""):find("from BigWigs", 1, true) ~= nil, part.attempts:GetText())
db.bossPart.attemptsFrom = "cdc"
part:Refresh(300)
check("part: CDC's own count", (part.attempts:GetText() or ""):find("CDC's own count", 1, true) ~= nil
	and part.attempts:GetText():find("pull 2", 1, true) ~= nil, part.attempts:GetText())
db.bossPart.abilities = false
part:Refresh(300)
check("part: abilities off", rowsShown() == 0 and part.bar:GetWidth() == 230)
db.bossPart.portrait, db.bossPart.health, db.bossPart.attempts = false, false, false
local hoff = part:Refresh(300)
check("part: every piece off leaves the top line", not part.portrait:IsShown() and not part.bar:IsShown()
	and not part.attempts:IsShown() and hoff < 24, hoff)
db.bossPart.portrait, db.bossPart.health, db.bossPart.attempts, db.bossPart.abilities = true, true, true, true
part:Refresh(300)

---------------------------------------------------------------- tooltips out of a fight
part.rows[1].__scripts.OnEnter(part.rows[1])
check("tooltip: name, role tags, the journal's text", tipHas("Hollow Wail") and tipHas("Healer")
	and tipHas("Vexmora wails") and tipHas("Text from the Adventure Guide"), table.concat(TIP, " | "))
check("tooltip: the learned times", tipHas("Cast at 0:45, 1:45, from DBM's bars on your last pulls."), table.concat(TIP, " | "))
part.rows[2].__scripts.OnEnter(part.rows[2])
check("tooltip: tank and deadly; no timer", tipHas("Tank") and tipHas("Deadly") and tipHas("No boss-mod timer for this one."),
	table.concat(TIP, " | "))

---------------------------------------------------------------- in the fight
BOSS_UP, HEALTH, HEALTH_MAX = true, 600, 1000
FireEvent("ENCOUNTER_START", 3002, "Vexmora the Hollow", 15, 20)
CC.bossBars = { ["Hollow Wail (2)"] = { due = NOW + 4 }, ["Something Else"] = { due = NOW + 2 }, ["Old (1)"] = { due = NOW - 3 } }
part:Refresh(300)
check("fight: the clock", part.state:GetText() == "0:00", part.state:GetText())
check("fight: the next cast from the bars, gold under 5 s", part.rows[1].time:GetText() == "0:04"
	and part.rows[1].time.__textColor[2] == 0.82 and part.rows[2].time:GetText() == "", part.rows[1].time:GetText())
check("fight: boss1's health in the bar and as %", part.bar:GetValue() == 600 and part.pct:GetText() == "60%", part.pct:GetText())
part.rows[1].__scripts.OnEnter(part.rows[1])
check("tooltip in the fight: the next cast", tipHas("Next in 0:04 (Hollow Wail (2))"), table.concat(TIP, " | "))
Advance(65)
CC.bossStage = 2
part:Update()
check("fight: phase and clock", part.state:GetText() == "Phase 2 · 1:05", part.state:GetText())
check("fight: past its bar the row is empty again", part.rows[1].time:GetText() == "")
part.rows[1].__scripts.OnEnter(part.rows[1])
check("tooltip in the fight: no more casts", tipHas("No more casts on DBM's timers."), table.concat(TIP, " | "))
a = CC:BossAttempts(3002, 15, "cdc")
check("attempts cdc: the pull going on counts tonight", a.tonight == 3 and a.pulls == 2, a.tonight)
-- Midnight: boss health is hidden
HEALTH, HEALTH_MAX = SECRET, SECRET
local errs = #ERRORS
part:Update()
check("fight: hidden health goes into the bar, no % text, no error", part.bar:GetValue() == SECRET
	and part.pct:GetText() == "" and #ERRORS == errs)
check("fight: hidden health reads as no percent", CC:BossHealthPercent("boss1") == nil)
HEALTH, HEALTH_MAX = 340, 1000
Advance(1)
FireEvent("ENCOUNTER_END", 3002, "Vexmora the Hollow", 15, 20, 0)
BOSS_UP = false
part:Refresh(300)
check("wipe: the state says where", part.state:GetText() == "wipe at 34%", part.state:GetText())
check("wipe: the bar shows it", part.bar:GetValue() == 34 and part.pct:GetText() == "34%")
check("wipe: still the next boss", CC.nextBoss and CC.nextBoss.id == 3002)
a = CC:BossAttempts(3002, 15, "cdc")
check("wipe: kept as a pull of the night", a.pulls == 3 and a.longest == 192, a.pulls)
-- a wipe whose health was hidden says only wipe
BOSS_UP, HEALTH, HEALTH_MAX = true, SECRET, SECRET
FireEvent("ENCOUNTER_START", 3002, "Vexmora the Hollow", 15, 20)
Advance(3)
FireEvent("ENCOUNTER_END", 3002, "Vexmora the Hollow", 15, 20, 0)
part:Update()
check("wipe with hidden health: no %", part.state:GetText() == "wipe", part.state:GetText())
-- the kill
HEALTH, HEALTH_MAX = 1000, 1000
FireEvent("ENCOUNTER_START", 3002, "Vexmora the Hollow", 15, 20)
Advance(200)
FireEvent("ENCOUNTER_END", 3002, "Vexmora the Hollow", 15, 20, 1)
BOSS_UP = false
check("kill: the next boss moves on", CC.nextBoss and CC.nextBoss.id == 3003, CC.nextBoss and CC.nextBoss.id)
check("kill: the list marks it", CC:InstanceBosses().bosses[2].killed == true)
part:Refresh(300)
check("kill: the part says defeated for a while", part.name:GetText() == "Vexmora the Hollow" and part.state:GetText() == "defeated"
	and part.pct:GetText() == "0%")
local resized
part.onResize = function(_, nh) resized = nh end
part:Refresh(250)
Advance(61)
part.__scripts.OnUpdate(part, 0.3)
check("kill: then the next boss", part.name:GetText() == "The Veiled Choir" and part.state:GetText() == "not pulled"
	and resized ~= nil, part.name:GetText())
check("kill: the next boss's abilities", rowsShown() == 1 and part.rows[1].name:GetText() == "Choral Surge")
CC:LearnBossTimes(3003, 15, { ["Choral Surge"] = { 20, 80 } })
part.__scripts.OnUpdate(part, 0.3)
check("learned: a pull that teaches times redraws the part", part.rows[1].time:GetText() == "0:20", part.rows[1].time:GetText())
CC.bossBars = nil
check("in a fight: no Lua errors", #ERRORS == 0, ERRORS[1])

---------------------------------------------------------------- the journal erroring
local good = EJ_GetEncounterInfoByIndex
EJ_GetEncounterInfoByIndex = function() error("journal not ready") end
CC.bossListDirty = true
list = CC:InstanceBosses()
check("journal error: the lockout's bosses instead, no error", list and #list.bosses == 2 and list.fromJournal == false
	and #ERRORS == 0, list and #list.bosses)
EJ_GetEncounterInfoByIndex = good

---------------------------------------------------------------- leaving, and a new visit
INSTANCE = nil
FireEvent("ZONE_CHANGED_NEW_AREA")
check("leaving: no bosses, no next boss", CC:InstanceBosses() == nil and CC.nextBoss == nil)
part:Refresh(300)
check("leaving: the part says so", part.diff:GetText() == "not in an instance")

---------------------------------------------------------------- the plan editor's picker on a journal client (Retail, MoP)
if CC.InstanceInfo == nil then
	CC.planInstances = nil
	EncounterJournal = { IsShown = function() return true end }
	local selects = TIER_SELECTS
	local none = CC:PlanInstances()
	check("picker, journal: with the Adventure Guide open on another tier, nothing read and its tier untouched",
		#none == 0 and TIER_SELECTS == selects and EJ_TIER == 3 and EJ_SELECTED == 1190, #none)
	EncounterJournal = nil
	local insts = CC:PlanInstances()
	local names = {}
	for _, inst in ipairs(insts) do names[#names + 1] = inst.name .. (inst.raid and "*" or "") end
	check("picker, journal: the newest tier's raids, then its dungeons, in the journal's order",
		table.concat(names, ",") == "The Hollow Spire*,Ember Vault,The Sunken Choir" and insts[1].id == 1302
		and insts[1].mapID == 2810, table.concat(names, ","))
	check("picker, journal: the tier and instance the player had are put back", EJ_TIER == 3 and EJ_SELECTED == 1190,
		tostring(EJ_TIER) .. " " .. tostring(EJ_SELECTED))
	selects = TIER_SELECTS
	check("picker, journal: kept once read", CC:PlanInstances() == insts and TIER_SELECTS == selects)
	CC.bossJournal = {}
	local picked = CC:PlanInstanceBosses(1302)
	check("picker, journal: a picked raid's bosses in order, none killed, from anywhere", picked and picked.picked
		and #picked.bosses == 3 and picked.bosses[1].encounter == 3001 and picked.bosses[3].name == "The Veiled Choir"
		and not picked.bosses[1].killed and picked.instanceName == "The Hollow Spire", picked and #picked.bosses)
	check("picker, journal: its bosses' journal IDs are known", CC.bossJournal[3002] == 2601 and CC.bossJournal[3003] == 2602)
	check("picker, journal: an instance the list lacks has no bosses", CC:PlanInstanceBosses(4444) == nil)
	local away = CC:BossAbilities(3002)
	check("picker, journal: the abilities read away from the instance", away and away[1] and away[1].name == "Hollow Wail"
		and EJ_TIER == 3 and EJ_SELECTED == 1190, away and #away)
	local eds = CC:PlanEditorBosses(1302)
	check("picker, journal: the plan editor lists them for any difficulty", #eds == 3 and eds[1].id == 3001
		and eds[1].anyDifficulty and eds[1].difficulty == nil and CC:PlanEditorDifficulty(eds[1]) == nil, #eds)
	CC.planInstances = nil
end

---------------------------------------------------------------- a client with no journal (TBC Anniversary and Forever aren't in Ketho's lists)
dropJournal()
-- first an instance the built-in boss list doesn't carry (Retail and MoP have none): the lockout's path
local BUILTIN = CC.InstanceBossList
CC.InstanceBossList = nil
C_RaidLocks = nil
INSTANCE = { name = "Molten Core", kind = "raid", difficulty = 9, difficultyName = "40 Player", mapID = 409 }
LOCK = {}
SAVED = { { name = "Molten Core", difficulty = 9, mapID = 409, encounters = { { "Lucifron", true }, { "Magmadar", false }, { "Gehennas", false } } } }
FireEvent("PLAYER_ENTERING_WORLD", false, false)
list = CC:InstanceBosses()
check("no journal: the saved lockout's bosses", list and #list.bosses == 3 and list.bosses[1].killed and not list.bosses[2].killed
	and list.bosses[2].encounter == nil, list and #list.bosses)
check("no journal: no next boss without an encounter ID", CC.nextBoss == nil)
check("no journal: no abilities, no portrait", CC:BossAbilities(664) == nil and CC:BossPortrait(664) == nil)
FireEvent("ENCOUNTER_START", 664, "Magmadar", 9, 40)
Advance(30)
FireEvent("ENCOUNTER_END", 664, "Magmadar", 9, 40, 0)
list = CC:InstanceBosses()
check("no journal: ENCOUNTER_START names the boss's ID", list.bosses[2].encounter == 664 and CC.nextBoss and CC.nextBoss.id == 664,
	list.bosses[2].encounter)
db.plans.Geh = { rows = {}, boss = 665, bossName = "Gehennas", difficulty = 9 }
CC.bossListDirty = true
list = CC:InstanceBosses()
check("no journal: a plan of the same name gives its ID", list.bosses[3].encounter == 665)
CC:LearnBossTimes(664, 9, { ["Panic"] = { 30, 60 }, ["Frenzy"] = { 12 } })
part:Refresh(300)
check("no journal: the part lists the learned casts", part.name:GetText() == "Magmadar" and rowsShown() == 2
	and part.rows[1].name:GetText() == "Frenzy" and part.rows[1].time:GetText() == "0:12" and part.rows[2].name:GetText() == "Panic",
	part.rows[1].name:GetText())
check("no journal: the portrait falls back", part.portrait:IsShown() and part.portrait:GetTexture() ~= nil)
part.rows[2].__scripts.OnEnter(part.rows[2])
check("no journal: the tooltip has the times, not the Adventure Guide", tipHas("Cast at 0:30, 1:00") and not tipHas("Adventure Guide"),
	table.concat(TIP, " | "))
FireEvent("ENCOUNTER_START", 664, "Magmadar", 9, 40)
Advance(100)
FireEvent("ENCOUNTER_END", 664, "Magmadar", 9, 40, 1)
check("no journal: a kill moves the next boss on", CC.nextBoss and CC.nextBoss.id == 665)
-- a fresh visit (a /reload: the session's pulls are gone) still finds the kill in the night's pulls
CC.bossKills, CC.bossSeen = {}, {}
CC.bossListDirty = true
list = CC:InstanceBosses()
check("no journal: the night's kill keeps the boss dead", list.bosses[2].killed == true and list.bosses[2].encounter == 664)

---------------------------------------------------------------- a hidden encounter name
local errsName = #ERRORS
FireEvent("ENCOUNTER_START", 664, SECRET, 9, 40)
check("hidden name: the known name stands in, no error", CC.bossFight and CC.bossFight.name == "Magmadar" and #ERRORS == errsName,
	CC.bossFight and tostring(CC.bossFight.name))
FireEvent("ENCOUNTER_END", 664, SECRET, 9, 40, 0)
check("hidden name: the pull's too", CC.bossLast and CC.bossLast.name == "Magmadar" and #ERRORS == errsName,
	CC.bossLast and tostring(CC.bossLast.name))

---------------------------------------------------------------- no journal, the built-in boss list (Data_<client>.lua)
CC.InstanceBossList = BUILTIN
if FLAVOR == "era" or FLAVOR == "tbc" or FLAVOR == "forever" then
	local rfc = BUILTIN and BUILTIN[389]
	check("built-in list: this client carries one, Ragefire Chasm's four bosses from the game data",
		type(rfc) == "table" and #rfc == 4 and rfc[1].name == "Oggleflint" and type(rfc[1].id) == "number", rfc and #rfc)
	check("built-in list: Molten Core too", type(BUILTIN[409]) == "table" and #BUILTIN[409] >= 10)
else
	check("built-in list: none on a client with the journal", BUILTIN == nil)
	-- the same rows as the Forever list, so the path runs on every client
	CC.InstanceBossList = { [389] = { { id = 2732, name = "Oggleflint" }, { id = 2733, name = "Taragaman the Hungerer" },
		{ id = 2734, name = "Jergosh the Invoker" }, { id = 2735, name = "Bazzalan" } } }
end
local RFC = CC.InstanceBossList[389]
local SKULL = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
local errsList = #ERRORS
-- a fresh Ragefire Chasm on Normal: nobody pulled, no lockout, no night's pulls
db.pulls, db.bossTimes, db.plans = {}, {}, {}
CC.bossKills, CC.bossSeen, CC.bossLast = {}, {}, nil
INSTANCE = { name = "Ragefire Chasm", kind = "party", difficulty = 1, difficultyName = "Normal", mapID = 389 }
LOCK, SAVED = {}, {}
FireEvent("PLAYER_ENTERING_WORLD", false, false)
list = CC:InstanceBosses()
check("built-in list: a fresh dungeon lists its bosses in order, with their IDs", list and #list.bosses == 4
	and list.fromList == true and list.fromJournal == false and list.bosses[1].encounter == RFC[1].id
	and list.bosses[4].name == RFC[4].name, list and #list.bosses)
check("built-in list: the next boss is the first", CC.nextBoss and CC.nextBoss.id == RFC[1].id and CC.nextBoss.name == RFC[1].name)
local eds = CC:PlanEditorBosses()
check("built-in list: the plan editor lists them, not No boss alone", #eds == 4 and eds[1].id == RFC[1].id and not eds[1].none, #eds)
-- the part: no abilities known yet, so the line saying where they come from; the skull for a portrait
local PORTRAITS = {}
function SetPortraitTexture(tex, unit) PORTRAITS[#PORTRAITS + 1] = unit; tex:SetTexture("portrait:" .. unit) end
TARGET_NAME = nil
local unitExists2, unitName = UnitExists, UnitName
function UnitExists(u) if u == "target" then return TARGET_NAME ~= nil end return unitExists2(u) end
function UnitName(u) if u == "target" then return TARGET_NAME end return unitName(u) end
part:Refresh(300)
check("built-in list: the part names the boss", part.name:GetText() == RFC[1].name and part.state:GetText() == "not pulled",
	part.name:GetText())
check("built-in list: no abilities, one line saying where they come from", rowsShown() == 0 and part.hint:IsShown()
	and part.hint:GetText() == "Abilities show after a pull with DBM or BigWigs", part.hint:GetText())
check("built-in list: a skull for a portrait, kept round", part.portrait:IsShown() and part.ring:IsShown()
	and part.portrait:GetTexture() == SKULL, part.portrait:GetTexture())
-- targeting the boss shows its face; another target doesn't; a hidden name is never the boss
TARGET_NAME = "Some Trogg"
part:Update()
check("portrait: another target, still the skull", #PORTRAITS == 0 and part.portrait:GetTexture() == SKULL)
TARGET_NAME = RFC[1].name
part:Update()
check("portrait: the boss targeted, its face", PORTRAITS[#PORTRAITS] == "target" and part.portrait:GetTexture() == "portrait:target")
part:Update()
check("portrait: drawn once while it stays the target", #PORTRAITS == 1, #PORTRAITS)
TARGET_NAME = SECRET
part:Update()
check("portrait: a hidden target name, back to the skull, no error", #ERRORS == errsList
	and part.portrait:GetTexture() == SKULL, part.portrait:GetTexture())
TARGET_NAME = nil
-- the fight: boss1's face
FireEvent("ENCOUNTER_START", RFC[1].id, RFC[1].name, 1, 5)
BOSS_UP = true
part.__scripts.OnUpdate(part, 0.3)
part:Update()
check("portrait: in the fight, boss1's face", PORTRAITS[#PORTRAITS] == "boss1", PORTRAITS[#PORTRAITS])
Advance(40)
FireEvent("ENCOUNTER_END", RFC[1].id, RFC[1].name, 1, 5, 1)
BOSS_UP = false
check("built-in list: a kill moves the next boss on", CC.nextBoss and CC.nextBoss.id == RFC[2].id, CC.nextBoss and CC.nextBoss.id)
check("built-in list: the list marks it", CC:InstanceBosses().bosses[1].killed == true)
-- learned casts take the line's place
CC:LearnBossTimes(RFC[2].id, 1, { ["Fire Nova"] = { 8, 20 } })
CC.bossLast = nil
part:Refresh(300)
check("built-in list: learned casts list as abilities, the line goes", part.name:GetText() == RFC[2].name and rowsShown() == 1
	and part.rows[1].name:GetText() == "Fire Nova" and not part.hint:IsShown(), part.name:GetText())
-- a name ENCOUNTER_START gave (another language) stands in for the list's English one
FireEvent("ENCOUNTER_START", RFC[3].id, "Jergosh der Beschwoerer", 1, 5)
FireEvent("ENCOUNTER_END", RFC[3].id, "Jergosh der Beschwoerer", 1, 5, 0)
CC.bossListDirty = true
list = CC:InstanceBosses()
check("built-in list: the client's own name once seen, no extra boss", #list.bosses == 4
	and list.bosses[3].name == "Jergosh der Beschwoerer", list.bosses[3].name)
-- difficulties: a row for this difficulty takes the place of the every-difficulty one of the same name
CC.InstanceBossList[99001] = { { id = 1, name = "Alpha" }, { id = 2, name = "Beta" }, { id = 3, name = "Beta", difficulty = 2 },
	{ id = 4, name = "Gamma", difficulty = 2 } }
CC.InstanceBossList[99002] = { { id = 11, name = "Delta", difficulty = 1 }, { id = 12, name = "Delta", difficulty = 2 } }
INSTANCE = { name = "Test Keep", kind = "party", difficulty = 1, difficultyName = "Normal", mapID = 99001 }
FireEvent("ZONE_CHANGED_NEW_AREA")
list = CC:InstanceBosses()
check("difficulty: Normal gets the every-difficulty rows", #list.bosses == 2 and list.bosses[2].encounter == 2)
INSTANCE.difficulty = 2
CC.bossListDirty = true
list = CC:InstanceBosses()
check("difficulty: Heroic, its own rows in their place", #list.bosses == 3 and list.bosses[2].encounter == 3
	and list.bosses[3].encounter == 4)
INSTANCE = { name = "Odd Keep", kind = "party", difficulty = 9, difficultyName = "", mapID = 99002 }
FireEvent("ZONE_CHANGED_NEW_AREA")
list = CC:InstanceBosses()
check("difficulty: none of its own, the lowest difficulty's", #list.bosses == 1 and list.bosses[1].encounter == 11)
-- the plan editor's picker (no journal): CC.InstanceInfo's raids, then its dungeons, each by name; a picked
-- instance's bosses for no difficulty: the every-difficulty rows, else the lowest difficulty's (run on every
-- client: a journal client gets the list for this part)
local INFO = CC.InstanceInfo
if FLAVOR == "era" or FLAVOR == "tbc" or FLAVOR == "forever" then
	local n = 0
	for id in pairs(INFO) do if BUILTIN[id] then n = n + 1 end end
	CC.planInstances = nil
	local insts = CC:PlanInstances()
	local order, lastRaid = true, nil
	for i, inst in ipairs(insts) do
		if i > 1 then
			local p = insts[i - 1]
			if (p.raid == inst.raid and p.name > inst.name) or (not p.raid and inst.raid) then order = false end
		end
		if inst.raid then lastRaid = i end
	end
	check("picker, list: every instance of this client's list, raids first, each by name", #insts == n and n > 20 and order
		and insts[1].raid and not insts[#insts].raid, #insts)
	check("picker, list: names and kinds from the game data", INFO[409].name == "Molten Core" and INFO[409].raid == true
		and INFO[389].name == "Ragefire Chasm" and INFO[389].raid == nil)
	if FLAVOR == "forever" then
		check("picker, list: Forever's raids Hyjal Summit (13 bosses) and The Barrow Deeps (9)",
			INFO[2981] and INFO[2981].name == "Hyjal Summit" and INFO[2981].raid == true and #BUILTIN[2981] == 13
			and INFO[3052] and INFO[3052].name == "The Barrow Deeps" and INFO[3052].raid == true and #BUILTIN[3052] == 9)
	end
	OUT(string.format("  picker, list: %d raids, %d dungeons", lastRaid or 0, #insts - (lastRaid or 0)))
else
	CC.InstanceInfo = { [389] = { name = "Ragefire Chasm" }, [409] = { name = "Molten Core", raid = true } }
	CC.InstanceBossList[409] = { { id = 663, name = "Lucifron" } }
end
CC.InstanceInfo[99001], CC.InstanceInfo[99002] = { name = "Test Keep" }, { name = "Odd Keep" }
-- the client's own name where GetRealZoneText reads one for the map; one that answers with where we stand is not it
local realZone = GetRealZoneText
GetRealZoneText = function(id) if id == 389 then return "Flammenschlund" end return "Durotar" end
CC.planInstances = nil
local byID = {}
for _, inst in ipairs(CC:PlanInstances()) do byID[inst.id] = inst end
check("picker, list: the client's own name when it reads one, else the English one", byID[389].name == "Flammenschlund"
	and byID[409].name == "Molten Core" and byID[99001].name == "Test Keep", byID[389].name .. " " .. byID[409].name)
check("picker, list: a raid before a dungeon", (function()
	local insts = CC:PlanInstances()
	for i, inst in ipairs(insts) do if inst.id == 409 then return insts[1].raid end end
end)())
GetRealZoneText = realZone
local pk = CC:PlanInstanceBosses(99001)
check("picker, list: no difficulty, the every-difficulty rows", pk and pk.picked and #pk.bosses == 2 and pk.bosses[1].encounter == 1
	and pk.bosses[2].encounter == 2 and not pk.bosses[2].killed, pk and #pk.bosses)
pk = CC:PlanInstanceBosses(99002)
check("picker, list: none for every difficulty, the lowest difficulty's", pk and #pk.bosses == 1 and pk.bosses[1].encounter == 11)
pk = CC:PlanInstanceBosses(389)
check("picker, list: a dungeon's bosses in the game's order, none marked killed", pk and #pk.bosses == 4
	and pk.bosses[1].encounter == RFC[1].id and pk.bosses[4].encounter == RFC[4].id and not pk.bosses[1].killed, pk and #pk.bosses)
check("picker, list: an instance not listed has no bosses", CC:PlanInstanceBosses(555555) == nil)
CC.InstanceInfo[99001], CC.InstanceInfo[99002] = nil, nil
if not (FLAVOR == "era" or FLAVOR == "tbc" or FLAVOR == "forever") then CC.InstanceInfo, CC.InstanceBossList[409] = INFO, nil end
CC.planInstances = nil
CC.InstanceBossList[99001], CC.InstanceBossList[99002] = nil, nil
check("built-in list: no Lua errors", #ERRORS == errsList, ERRORS[errsList + 1])
UnitExists, UnitName, SetPortraitTexture = unitExists2, unitName, nil

---------------------------------------------------------------- no instance API at all (the other harnesses' stub)
IsInInstance = nil
check("no IsInInstance: nil, no error", CC:InstanceBosses() == nil and #ERRORS == 0)
part:Refresh(300)
check("no IsInInstance: the part still draws", part.diff:GetText() == "not in an instance")

-- the health bar takes the Looks' bar texture and keeps its color (pass 6, element 17)
do
	part = CC.PART_BUILDERS.boss(UIParent)
	local flat = CC:BarTexture()
	check("bar texture: the health bar starts on the Looks' texture", part.bar.__barTex == flat, tostring(part.bar.__barTex))
	CC.db.look = CC.db.look or {}
	local o = CC.db.look
	o.bar = "blizzard"
	CC.RefreshBars()
	check("bar texture: a texture change repaints the health bar", part.bar.__barTex == CC:BarTexture() and part.bar.__barTex ~= flat,
		tostring(part.bar.__barTex))
	o.bar = "flat"
	CC.RefreshBars()
end

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT boss %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
