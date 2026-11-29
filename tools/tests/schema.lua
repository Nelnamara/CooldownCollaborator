-- The raid lead view's schema lane (docs/RAID_LEAD_BUILD_PLAN.md, part 0): new saved settings filled on an
-- upgrade without sharing a table with the defaults, plans with a boss on the wire and as the active plan per
-- boss, the encounter being fought, the boss times learned from the bars, the night's pulls kept, the panel's
-- parts per role, and profiles carrying the new settings.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/schema.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[schema %s %s]", HARNESS_TOCFILE, FLAVOR))

-- a save from 2.0.0: none of the new settings, a trimmed buff list, a plan and its active mark
CooldownCollaboratorDB = {
	essentialsBuffCounts = { "flask" },
	plans = { Old = { rows = { { at = 30, player = "Bram", spellID = 740 } }, at = 1 } },
	activePlan = "Old",
	panel = { mode = "separate", open = { boss = false } },
}
LoadTOC(HARNESS_TOCFILE)
Login()
local db = CC.db

---------------------------------------------------------------- the upgrade
check("upgrade: a trimmed list stays trimmed", #db.essentialsBuffCounts == 1 and db.essentialsBuffCounts[1] == "flask",
	table.concat(db.essentialsBuffCounts, ","))
check("upgrade: a new table setting is a copy, not the default's own table",
	type(db.board) == "table" and db.board ~= CC.DEFAULTS.board and type(db.teams) == "table" and db.teams ~= CC.DEFAULTS.teams)
check("upgrade: the saved panel keeps its mode", db.panel.mode == "separate", db.panel.mode)
check("upgrade: the saved panel gains the settings it lacked", db.panel.width == "normal" and db.panel.edge == "left"
	and type(db.panel.sets) == "table" and type(db.panel.loose) == "table" and db.panel.folded == false
	and db.panel.foldedFrom == nil and db.panel.orb == nil, tostring(db.panel.width))
check("upgrade: a part folded shut stays shut, the others get their default", db.panel.open.boss == false
	and db.panel.open.main == true, tostring(db.panel.open.boss))
check("upgrade: the nested default is never shared", db.panel.open ~= CC.DEFAULTS.panel.open)
check("upgrade: the old plan and its active mark are kept", db.plans.Old ~= nil and db.activePlan == "Old")
check("upgrade: boss part and learned data start empty and on", db.bossPart.abilities == true
	and db.bossPart.attemptsFrom == "dbm" and next(db.bossTimes) == nil and #db.pulls == 0)

---------------------------------------------------------------- plans on the wire
local plan = { rows = { { timer = "Soul Tide (2)", player = "Kaelra", spellID = 98008 }, { at = 45, player = "Liora", spellID = 31821 } },
	boss = 2902, difficulty = 15, bossName = "Vexmora; the Hollow" }
local text = CC:EncodePlan("Vex, Heroic", plan)
check("encode: boss, difficulty and boss name travel", text:find(";b=2902;", 1, true) and text:find(";d=15;", 1, true)
	and text:find(";bn=Vexmora%3B the Hollow;", 1, true), text)
local name, back = CC:DecodePlan(text)
check("decode: the same plan comes back", name == "Vex, Heroic" and back.boss == 2902 and back.difficulty == 15
	and back.bossName == "Vexmora; the Hollow" and #back.rows == 2 and back.rows[1].timer == "Soul Tide (2)")
local _, plain = CC:DecodePlan(CC:EncodePlan("Plain", { rows = plan.rows }))
check("decode: a plan with no boss has none", plain and plain.boss == nil and plain.difficulty == nil and plain.bossName == nil)
check("encode: a plan with no boss sends no b, d or bn", not CC:EncodePlan("Plain", { rows = plan.rows }):find(";b=", 1, true))
local _, odd = CC:DecodePlan("1;k=plan;n=X;zz=9;b=abc;d=4;r=a,10,Bram,740")
check("decode: unknown keys skipped, a bad boss ignored, no difficulty without a boss", odd and #odd.rows == 1
	and odd.boss == nil and odd.difficulty == nil)
local _, neg = CC:DecodePlan("1;k=plan;n=X;b=-3;r=a,10,Bram,740")
check("decode: a negative boss is ignored", neg and neg.boss == nil)

---------------------------------------------------------------- the active plan per boss
db.plans.A = { rows = { { at = 10, player = "Bram", spellID = 740 } } }
db.plans.B = { rows = { { at = 20, player = "Bram", spellID = 740 } }, boss = 100, difficulty = 16 }
db.plans.C = { rows = { { at = 30, player = "Bram", spellID = 740 } }, boss = 100 }
CC:SetActivePlan("A")
check("active: a plan with no boss is the one active plan", db.activePlan == "A" and CC:ActivePlanName() == "A")
CC:SetActivePlan("B")
check("active: a boss plan goes under its boss and difficulty", db.activePlans[CC:PlanKey(100, 16)] == "B"
	and db.activePlan == "A")
check("active: that boss on that difficulty gets it", CC:ActivePlanName(100, 16) == "B")
check("active: that boss on another difficulty falls back to the plan with no boss", CC:ActivePlanName(100, 15) == "A")
CC:SetActivePlan("C")
check("active: a boss plan for any difficulty covers the rest", CC:ActivePlanName(100, 15) == "C"
	and CC:ActivePlanName(100, 16) == "B")
check("active: another boss gets the plan with no boss", CC:ActivePlanName(200, 16) == "A")
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
check("active: in the fight, the fought boss's plan", CC.encounterNow and CC.encounterNow.id == 100
	and CC:ActivePlanName() == "B", tostring(CC:ActivePlanName()))
local armed
for _, p in pairs(CC.planPending) do if p.row == db.plans.B.rows[1] then armed = true end end
check("active: the encounter arms the fought boss's rows", armed)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
check("active: after the fight, the plan with no boss again", CC.encounterNow == nil and CC:ActivePlanName() == "A")
CC.nextBoss = { id = 100, difficulty = 16 }
check("active: before a pull, the boss about to be pulled", CC:ActivePlanName() == "B")
CC.nextBoss = nil
CC:ClearActivePlan("B")
check("active: a cleared plan stops being active for its boss", CC:ActivePlanName(100, 16) == "C")
CC:ClearActivePlan("A")
check("active: clearing the plan with no boss", db.activePlan == false and CC:ActivePlanName(200, 1) == nil)
db.activePlans[CC:PlanKey(300, nil)] = "Gone"
check("active: a name with no saved plan is skipped", CC:ActivePlanName(300, 1) == nil)

---------------------------------------------------------------- hidden values
check("plain IDs: a whole number passes", CC:PlainID(2902) == 2902)
check("plain IDs: negative, fraction and a value that fails a sum are nil", CC:PlainID(-1) == nil and CC:PlainID(1.5) == nil
	and CC:PlainID(setmetatable({}, {})) == nil)
FireEvent("ENCOUNTER_START", setmetatable({}, {}), "Hidden", 16, 20)
check("a hidden encounter ID sets no encounter", CC.encounterNow == nil and #ERRORS == 0, ERRORS[1])
FireEvent("ENCOUNTER_END", 0, "Hidden", 16, 20, 0)

---------------------------------------------------------------- boss times learned
CC:LearnBossTimes(100, 16, { ["Soul Tide"] = { 120, 195 } })
CC:LearnBossTimes(100, 16, { ["Soul Tide"] = { 124, 199, 270 }, [""] = { 5 }, X = { -5, 0 / 0, "a" } })
local known = CC:BossTimes(100, 16)
local tide = known and known.abilities["Soul Tide"]
check("boss times: two pulls counted", known and known.pulls == 2)
check("boss times: each cast's time is the mean of its pulls", tide and tide.at[1] == 122 and tide.at[2] == 197
	and tide.at[3] == 270, tide and table.concat(tide.at, ","))
check("boss times: how many pulls saw each cast", tide and tide.seen[1] == 2 and tide.seen[3] == 1)
check("boss times: an empty name and bad times are skipped", known.abilities[""] == nil
	and known.abilities.X and #known.abilities.X.at == 0)
check("boss times: another difficulty is apart", CC:BossTimes(100, 15) == nil)

check("timer text: a cast number splits off", select(2, CC:SplitTimerText("Soul Tide (2)")) == 2
	and CC:SplitTimerText(" Soul Tide (2) ") == "Soul Tide" and select(2, CC:SplitTimerText("Soul Tide")) == nil)
local list = CC:BossCastList(100, 16)
check("cast list: in fight order with labels", #list == 3 and list[1].label == "Soul Tide (1)" and list[3].t == 270,
	#list)
check("row time: its own time, a cast's learned time, the first cast for a row on every cast, nil unseen",
	CC:PlanRowTime({ at = 12 }, 100, 16) == 12 and CC:PlanRowTime({ timer = "Soul Tide (2)" }, 100, 16) == 197
	and CC:PlanRowTime({ timer = "Soul Tide" }, 100, 16) == 122 and CC:PlanRowTime({ timer = "Hush (1)" }, 100, 16) == nil)
check("part builders: the registry is there", type(CC.PART_BUILDERS) == "table")

---------------------------------------------------------------- the night's pulls
local before, before100 = #db.pulls, #CC:PullsFor(100, 16)
FireEvent("PLAYER_REGEN_DISABLED")
FireEvent("PLAYER_REGEN_ENABLED")
check("pulls: a trash fight isn't kept", #db.pulls == before)
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
local anyID
for id, d in pairs(CC.SpellData) do if not d.consumable then anyID = id; break end end
CC:NotePullUse("Bram", anyID)
Advance(30)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
local last = db.pulls[#db.pulls]
check("pulls: a boss pull is kept with its boss and difficulty", #db.pulls == before + 1 and last.encounter == 100
	and last.difficulty == 16 and last.success == false and last.boss == "Vexmora", last and tostring(last.encounter))
check("pulls: with its cooldowns and length", last and #last.entries >= 1 and last.length and last.length >= 29)
check("pulls: PullsFor finds it", #CC:PullsFor(100, 16) == before100 + 1 and #CC:PullsFor(100) == before100 + 1
	and #CC:PullsFor(101) == 0, #CC:PullsFor(100, 16))
table.insert(db.pulls, 1, { at = time() - 13 * 3600, encounter = 1 })
CC:TrimPulls()
check("pulls: older than 12 hours go", #CC:PullsFor(1) == 0)
for i = 1, 70 do db.pulls[#db.pulls + 1] = { at = time(), encounter = 5, n = i } end
CC:TrimPulls()
check("pulls: at most 60, the newest kept", #db.pulls == 60 and db.pulls[60].n == 70)

---------------------------------------------------------------- the panel's parts
check("parts: every window has a part", (function()
	for _, w in ipairs(CC.WINDOWS) do if not CC:PanelPart(w.key) then return false end end
	return true
end)())
check("parts: a window's part takes the window's name", CC:PanelPartLabel("main") == CC.WINDOWS[1].label)
check("parts: leader parts only for a leader", CC:PanelPartOn("lead", "lead") and not CC:PanelPartOn("lead", "member"))
check("parts: each role starts with its set", CC:PanelPartOn("externals", "member") and not CC:PanelPartOn("externals", "lead")
	and CC:PanelPartOn("main", "lead"))
db.panel.sets.lead = { externals = true, main = false }
check("parts: the player's own set wins", CC:PanelPartOn("externals", "lead") and not CC:PanelPartOn("main", "lead")
	and CC:PanelPartOn("dead", "lead"))

---------------------------------------------------------------- profiles
local inProfile = {}
for _, k in ipairs(CC.PROFILE_KEYS) do inProfile[k] = true end
check("profiles: the new settings are in a profile", inProfile.panel and inProfile.board and inProfile.bossPart and inProfile.activePlans)
check("profiles: learned data and pulls are not", not inProfile.bossTimes and not inProfile.pulls)
CC:ApplyProfile({ panel = { mode = "panel" } })
check("profiles: a profile from before a nested setting gets its default", db.panel.mode == "panel" and db.panel.width == "normal"
	and db.board.state == "docked" and db.board ~= CC.DEFAULTS.board)

---------------------------------------------------------------- the Looks (db.look), pass 6
local D = CC.DEFAULTS
check("looks: an upgrade gets the Looks, a copy of the defaults", type(db.look) == "table" and db.look ~= D.look
	and db.look.style == "cdc" and db.look.alpha == 1 and db.look.border == true)
check("looks: the pass 6 keys in DEFAULTS", D.look.style == "cdc" and D.look.accent == "blue" and D.look.edge == 1
	and D.look.text == 1 and D.look.bar == "flat" and D.look.headers == "gold" and D.look.font == "default"
	and D.look.bg == "dark" and D.look.borderColor == nil and type(D.look.accentRGB) == "table"
	and D.look.accentRGB[1] == 0.33 and D.look.accentRGB[2] == 0.64 and D.look.accentRGB[3] == 1)
check("looks: the new keys filled on an upgrade, the custom color a copy", db.look.accent == "blue" and db.look.edge == 1
	and db.look.text == 1 and db.look.bar == "flat" and type(db.look.accentRGB) == "table" and db.look.accentRGB ~= D.look.accentRGB)
check("board: its size in DEFAULTS (1) and filled", D.board.scale == 1 and db.board.scale == 1)
check("panel: folding is the default again, no tabsFirst", D.panel.tabs == false and D.panel.tabsFirst == nil)
check("looks: in a profile, like the panel", inProfile.look == true)
db.look.style, db.look.font = "thin", "morpheus"
local snap = CC:SnapshotProfile()
check("looks: a profile saved now holds them", snap.look and snap.look.style == "thin" and snap.look.font == "morpheus"
	and snap.look ~= db.look)
CC:ApplyProfile({ look = { style = "square" } })
local p = CC.onePanel
check("looks: a profile's Looks are applied, the rest filled, the open windows restyled", db.look.style == "square"
	and db.look.font == "default" and db.look.headers == "gold" and db.look.edge == 1 and p and p.cdcLook
	and p.cdcLook.style == "square")
-- a profile saved before pass 6: the game's styles, a border color and a text word; upgraded once, quietly
CC:ApplyProfile({ look = { style = "tooltip", borderColor = "class", text = "small" } })
check("looks: an old profile's Looks are upgraded (tooltip -> cdc, class -> class accent, small -> 0.88)",
	db.look.style == "cdc" and db.look.accent == "class" and db.look.borderColor == nil and db.look.text == 0.88
	and p.cdcLook.style == "cdc")
CC:ApplyProfile({ look = { style = "dialog", borderColor = "gold", text = "large" } })
check("looks: gold -> a custom accent of gold, large -> 1.15", db.look.accent == "custom" and db.look.accentRGB[1] == 1
	and db.look.accentRGB[2] == 0.82 and db.look.accentRGB[3] == 0 and db.look.text == 1.15)
CC:ApplyProfile({})
check("looks: a profile without them is the defaults", db.look.style == "cdc" and db.look ~= D.look)

---------------------------------------------------------------- pass 7: the edges, the board's slide, test mode
check("pass 7: DEFAULTS: the panel on the left, bottomSide left, along and the board's along nil (the default spot, centered)",
	D.panel.edge == "left" and D.panel.bottomSide == "left" and D.panel.along == nil and D.board.along == nil)
check("pass 7: the 2.0.0 save: edge left, bottomSide filled, no along", db.panel.edge == "left" and db.panel.bottomSide == "left"
	and db.panel.along == nil and db.board.along == nil, tostring(db.panel.bottomSide))
local function Upgraded(panel, board)
	local t = { panel = panel, board = board or {} }
	CC:FillDefaults(t, { panel = D.panel, board = D.board })
	CC:CheckEdgeSettings(t)
	return t
end
local up = Upgraded({ edge = "loose", x = 120, y = -300 }, { state = "loose", x = 40, y = -90 })
check("pass 7: an old loose save stays loose where it was, the new keys default", up.panel.edge == "loose" and up.panel.x == 120
	and up.panel.y == -300 and up.panel.bottomSide == "left" and up.panel.along == nil and up.board.state == "loose"
	and up.board.x == 40 and up.board.along == nil)
up = Upgraded({ edge = "left" })
check("pass 7: an old left save stays on the left", up.panel.edge == "left" and up.panel.along == nil)
for _, e in ipairs({ "right", "bottom" }) do
	up = Upgraded({ edge = e, along = 210, bottomSide = "right" }, { along = 300 })
	check("pass 7: " .. e .. " and its spot are kept", up.panel.edge == e and up.panel.along == 210 and up.panel.bottomSide == "right"
		and up.board.along == 300)
end
up = Upgraded({ edge = "top", along = "x", bottomSide = "middle" }, { along = 0 / 0 })
check("pass 7: bad values are the defaults", up.panel.edge == "left" and up.panel.along == nil and up.panel.bottomSide == "left"
	and up.board.along == nil)
check("pass 7: lastEdge in DEFAULTS as nil (the left)", D.panel.lastEdge == nil and db.panel.lastEdge == nil)
for _, e in ipairs({ "left", "right", "bottom" }) do
	up = Upgraded({ edge = "loose", lastEdge = e })
	check("pass 7: lastEdge " .. e .. " is kept", up.panel.lastEdge == e)
end
for _, bad in ipairs({ "loose", "top", 3 }) do
	up = Upgraded({ edge = "loose", lastEdge = bad })
	check("pass 7: a bad lastEdge (" .. tostring(bad) .. ") is nil", up.panel.lastEdge == nil)
end
CC:ApplyProfile({ panel = { mode = "panel", edge = "top", along = "x", bottomSide = "middle", lastEdge = "loose" },
	board = { state = "docked", along = 0 / 0 } })
check("pass 7: a profile's bad edge settings are checked when applied", db.panel.edge == "left" and db.panel.along == nil
	and db.panel.bottomSide == "left" and db.panel.lastEdge == nil and db.board.along == nil)
CC:ApplyProfile({ panel = { mode = "panel", edge = "right", along = 200, bottomSide = "right", lastEdge = "bottom" } })
check("pass 7: a profile's good edge settings are kept", db.panel.edge == "right" and db.panel.along == 200
	and db.panel.bottomSide == "right" and db.panel.lastEdge == "bottom")
CC:ApplyProfile({})
-- test mode's outline (TestMode.lua): state in CC.testMode only, never in the save
check("test mode: off at login, no saved key", CC:TestModeOn() == false and CC.testMode == nil and db.testMode == nil
	and CC:TestModeSize() == nil and CC:TestFightTime() == nil)
check("test mode: starts as Party", CC:StartTestMode() == true and CC:TestModeOn() and CC:TestModeSize() == "party"
	and CC:TestFightTime() == 0)
Advance(50)
local ft = CC:TestFightTime()
check("test mode: the fight clock loops (45 s)", ft and math.abs(ft - 5) < 0.01, ft)
check("test mode: Raid picked while on", CC:StartTestMode("raid") and CC:TestModeSize() == "raid")
local saved = false
for k in pairs(db) do if tostring(k):lower():find("test") then saved = k end end
check("test mode: nothing saved", not saved, saved)
check("test mode: toggle stops it", CC:ToggleTestMode() == false and not CC:TestModeOn() and CC.testMode == nil)
local realICL = InCombatLockdown
InCombatLockdown = function() return true end
check("test mode: refused in combat", CC:StartTestMode("raid") == false and not CC:TestModeOn())
InCombatLockdown = realICL
check("test mode: toggle starts it (Party), a bad size is Party", CC:ToggleTestMode() == true and CC:TestModeSize() == "party")
CC:StopTestMode()
check("test mode: stopped", not CC:TestModeOn())

---------------------------------------------------------------- the plan editor's instance pick (db.planInstance)
check("plan instance: not in DEFAULTS or a profile, an upgrade leaves it nil", CC.DEFAULTS.planInstance == nil
	and not inProfile.planInstance and db.planInstance == nil)
local function Checked(v)
	local t = { planInstance = v }
	CC:CheckPlanInstance(t)
	return t.planInstance
end
check("plan instance: a bad value is nil (Where you are)", Checked("Molten Core") == nil and Checked(0) == nil
	and Checked(-3) == nil and Checked(1.5) == nil and Checked(0 / 0) == nil and Checked({}) == nil)
if type(CC.InstanceInfo) == "table" then
	check("plan instance: a known instance is kept, one this client's list lacks is nil", Checked(389) == 389
		and Checked(987654) == nil)
else
	check("plan instance: a journal instance ID is kept (the editor drops it if the journal stops listing it)",
		Checked(1302) == 1302)
end
db.planInstance = 389
CC:ApplyProfile({})
check("plan instance: a profile leaves it alone", db.planInstance == 389)
db.planInstance = nil

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT schema %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
