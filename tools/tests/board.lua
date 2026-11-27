-- The command board (Board.lua, raid lead lane B): only for the group's leader or a raid assist, docked at
-- the top centre, pulled off and loose, dropped back on the edge, put away to its edge tab (next call in a
-- fight, the dead count); the boss part from the registry or its space left out; rez and lust, raid
-- cooldowns with click to ask, the plan's next calls (times before the pull and in a fight, late in red,
-- Post plan, Edit plan), the dead with Call; the gear's pop-up and its wait in combat; the size kept in
-- combat; the panel's lead and check parts (pre-pull rows, ready check, lane F's rows, the fight's rows and
-- its end); /cdc lead and the minimap's right-click; hidden values.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/board.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[board %s %s]", HARNESS_TOCFILE, FLAVOR))

-- UnitHealth / UnitHealthMax are on every client (the stub client leaves them out): the boss's health
BOSS_HP = nil   -- { h, m }, or SECRET
function UnitHealth(u) if u == "boss1" and BOSS_HP then return BOSS_HP == SECRET and SECRET or BOSS_HP[1] end return 0 end
function UnitHealthMax(u) if u == "boss1" and BOSS_HP then return BOSS_HP == SECRET and SECRET or BOSS_HP[2] end return 0 end
local realExists = UnitExists
function UnitExists(u) if u == "boss1" then return BOSS_HP ~= nil end return realExists(u) end
local combat = false
function InCombatLockdown() return combat end

LoadTOC(HARNESS_TOCFILE)
for id, d in pairs(CC.SpellData) do
	SPELLINFO[id] = { d.name, d.icon }
	for _, r in ipairs(d.ranks or {}) do SPELLINFO[r] = { d.name, d.icon } end
end
-- the board as host on its own: the real boss part (boss.lua tests it) is left out, a stand-in comes in below
CC.PART_BUILDERS.boss = nil
-- Boss.lua owns CC.nextBoss and works it out again from the instance at every encounter end; the stub client is in
-- no instance, so this harness keeps the next boss it sets by hand (boss.lua tests the real one)
CC.UpdateNextBoss = function(self) return self.nextBoss end
Login()
CC.db.tourDone = true
local db = CC.db
check("loads: no Lua errors", #ERRORS == 0, ERRORS[1])
check("parts: lead and check are registered, the checklist's rows list is there",
	type(CC.PART_BUILDERS.lead) == "function" and type(CC.PART_BUILDERS.check) == "function"
	and type(CC.CHECK_ROWS) == "table")

local function Plain(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end
-- every shown row of a column as one line: time, text, right, buttons
local function Lines(col)
	local out = {}
	for i = 1, col.used do
		local r = col.rows[i]
		local parts = {}
		if r.time:IsShown() then parts[#parts + 1] = r.time:GetText() end
		parts[#parts + 1] = r.text:GetText()
		if r.right:IsShown() then parts[#parts + 1] = r.right:GetText() end
		if r.btn2 and r.btn2:IsShown() then parts[#parts + 1] = "[" .. r.btn2:GetText() .. "]" end
		if r.btn and r.btn:IsShown() then parts[#parts + 1] = "[" .. r.btn:GetText() .. "]" end
		out[#out + 1] = Plain(table.concat(parts, " "))
	end
	return out
end
local function Has(lines, pattern)
	for i, l in ipairs(lines) do if l:find(pattern) then return i, l end end
	return nil
end
local function RowOf(col, pattern)
	for i = 1, col.used do
		local r = col.rows[i]
		if Plain(r.text:GetText()):find(pattern) then return r end
	end
end
local function Click(b) b.__scripts.OnClick(b, "LeftButton") end
local function Tick() Advance(0.5) end

-- the group: us (a druid), a druid, the raid cooldown's owner, a shaman; a raid from 6
local raidID, raidClass
do
	local ids = {}
	for id, d in pairs(CC.SpellData) do if d.kind == "raid" and not d.spec and not d.consumable then ids[#ids + 1] = id end end
	table.sort(ids)
	-- one whose class is none of the others' (the druid rezzes, the shaman lusts)
	for _, id in ipairs(ids) do
		local c = CC.SpellData[id].class
		if c ~= "DRUID" and c ~= "SHAMAN" then raidID = id; break end
	end
	raidID = raidID or ids[1]
	raidClass = raidID and CC.SpellData[raidID].class
end
local lustOn = CC.CAPABILITIES.BLOODLUST ~= nil
local function Group(n)
	GROUP = {}
	STUB_IN_RAID = n > 5
	local classes = { "DRUID", raidClass or "WARRIOR", "SHAMAN", "MAGE", "ROGUE", "ROGUE", "MAGE", "WARLOCK", "HUNTER" }
	for i = 1, n - 1 do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = "M" .. i, realm = "Realm",
			class = classes[(i - 1) % #classes + 1], guid = string.format("Player-1-6%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
end
local function full(i) return GROUP[i].name .. "-Realm" end
local function Hello(i)
	FireEvent("CHAT_MSG_ADDON", "CDCOLLAB", "H:2:" .. CC.version .. ":" .. CC:ClientTag(),
		STUB_IN_RAID and "RAID" or "PARTY", full(i))
end

---------------------------------------------------------------- who and where
Tick()
check("solo: no board", not (CC.boardFrame and CC.boardFrame:IsShown()))
Group(10)
STUB_IS_LEADER = false
GROUP[1].leader = true
Tick()
check("a raid member: no board, no tab", not (CC.boardFrame and CC.boardFrame:IsShown())
	and not (CC.boardTab and CC.boardTab:IsShown()))
local nPrints = #PRINTS
SlashCmdList["COOLDOWNCOLLABORATOR"]("lead")
check("/cdc lead for a member says it's for the leader and assists", #PRINTS == nPrints + 1
	and PRINTS[#PRINTS]:find("leader and assists", 1, true), PRINTS[#PRINTS])
STUB_IS_ASSIST = true
Tick()
check("a raid assist has the board", CC.boardFrame and CC.boardFrame:IsShown())
STUB_IS_ASSIST = false
STUB_IS_LEADER = true
GROUP[1].leader = nil
Tick()
local f, tab = CC.boardFrame, CC.boardTab
local r = STUB_RECT(f)
check("the leader: docked at the top centre", f:IsShown() and db.board.state == "docked"
	and math.abs(r[4] - SCREEN_H) < 0.5 and math.abs((r[1] + r[3]) / 2 - SCREEN_W / 2) < 0.5,
	string.format("%.0f,%.0f", r[4], (r[1] + r[3]) / 2))
local tr = STUB_RECT(tab)
check("docked: the edge tab hangs under it", tab:IsShown() and math.abs(tr[4] - (r[2] + 1)) < 0.5, tr[4] - r[2])
check("title: Raid lead and N of M run CDC", Plain(f.title:GetText()) == "Raid lead"
	and Plain(f.sub:GetText()) == "1 of 10 run CDC", Plain(f.sub:GetText()))
for i = 1, #GROUP do Hello(i) end
Tick()
check("title: the count follows the hellos", Plain(f.sub:GetText()) == "10 of 10 run CDC", Plain(f.sub:GetText()))
check("tab: RAID LEAD, no next call before the pull, no badge", Plain(tab.label:GetText()) == "RAID LEAD"
	and not tab.nextText:IsShown() and not tab.badge:IsShown())
check("tab: the kit's top edge tab, flush on its top, corners 9, 20 tall", tab.side == "top" and tab.cdcLook.flush == "top"
	and tab.cdcLook.r == 9 and tab:GetHeight() == 20 and tab:GetParent() == UIParent)
-- pass 7: before the pull, the pull countdown on the tab (the Essentials banner: a real countdown, or test mode's)
CC:StartEssentialsBanner(true, 5)
Tick()
check("tab: a pull countdown shows pull N", tab.nextText:IsShown() and Plain(tab.nextText:GetText()) == "pull 5",
	Plain(tab.nextText:GetText()))
Advance(2)
check("tab: the countdown counts down", Plain(tab.nextText:GetText()) == "pull 3", Plain(tab.nextText:GetText()))
CC:StopEssentialsBanner(true)
Tick()
check("tab: no countdown, no pull N", not tab.nextText:IsShown(), Plain(tab.nextText:GetText()))
CC:StartEssentialsBanner(true, nil)
Tick()
check("tab: a countdown of unknown length shows no pull N", not tab.nextText:IsShown(), Plain(tab.nextText:GetText()))
CC:StopEssentialsBanner(true)
CC:StartEssentialsBanner(false, 30)
Tick()
check("tab: a ready check shows no pull N", not tab.nextText:IsShown(), Plain(tab.nextText:GetText()))
CC:StopEssentialsBanner(false)
Tick()

Click(f.close)
check("x puts it away: the tab alone, on the top edge", db.board.state == "closed" and not f:IsShown() and tab:IsShown()
	and math.abs(STUB_RECT(tab)[4] - SCREEN_H) < 0.5)
Click(tab)
check("the tab brings it back docked", db.board.state == "docked" and f:IsShown())
Click(f.dock)
r = STUB_RECT(f)
check("the dock button takes it off the edge", db.board.state == "loose" and math.abs(r[4] - (SCREEN_H - 90)) < 0.5
	and not tab:IsShown(), r[4])
check("loose: the button says back on the edge", f.dock.tip == "Put back on the edge")
check("loose: the glyph shows the way back", f.dock.iconKey == "putback")
Click(f.dock)
check("docked: three 18 x 18 title buttons: gear, undock, close", f.close:GetWidth() == 18 and f.close:GetHeight() == 18
	and f.dock:GetWidth() == 18 and f.gear:GetWidth() == 18 and f.gear.iconKey == "gear" and f.dock.iconKey == "undock"
	and f.close.iconKey == "close" and not f.close.cdcArt and not f.dock.cdcArt)
local function TB(b) local r = STUB_RECT(b); return r and r[1] end
check("title buttons: gap 4, gear left of undock left of close, the close 10 from the right", f.gear and TB(f.dock) - (TB(f.gear) + 18) == 4
	and TB(f.close) - (TB(f.dock) + 18) == 4 and math.abs(STUB_RECT(f)[3] - (TB(f.close) + 18) - 10) < 0.5)
check("the board's frame: CDC's own window, no game backdrop", f.__backdrop == nil and f.cdcLook and f.cdcLook.fill.pieces.C:IsShown())
local function ShownP(look, part, name) local p = look[part].pieces[name]; return p and p:IsShown() end
local flushOK, why = true, nil
for _, st in ipairs({ "cdc", "square", "thin" }) do
	CC:SetLook("style", st)
	local fl, tl = f.cdcLook, tab.cdcLook
	local ok = fl.flush == "top" and tl.flush == "top"
	if st == "cdc" then   -- the top edge takes the clear middle of its strip, the top corners the straight strip
		local c = fl.edge.pieces.T.__coords
		ok = ok and c and c[3] > 0.4 and c[4] < 0.6 and fl.fill.pieces.TL.__coords[3] > 0.4
	else
		ok = ok and not ShownP(fl, "edge", "T") and not ShownP(tl, "edge", "T")
	end
	if not ok then flushOK, why = false, st end
end
CC:SetLook("style", "cdc")
check("docked: no curve and no edge on its top (board and tab), in every style", flushOK, why)
check("column headers in gold, no bar", math.abs(f.heads[1].__textColor[2] - 0.82) < 0.01 and not f.headBars[1]:IsShown())
CC:SetLook("headers", "bar")
check("headers on a bar: the game's header strip behind each column header", f.headBars[1]:IsShown()
	and f.headBars[4]:GetTexture() == CC.LOOK_HEADER_BAR)
CC:SetLook("headers", "gold")
check("  and off again", not f.headBars[1]:IsShown())
check("and puts it back on", db.board.state == "docked" and math.abs(STUB_RECT(f)[4] - SCREEN_H) < 0.5)
-- the slide along the top (db.board.along)
check("old save: along nil, centered as before", db.board.along == nil and math.abs((STUB_RECT(f)[1] + STUB_RECT(f)[3]) / 2 - SCREEN_W / 2) < 0.5)
local left0 = STUB_RECT(f)[1]
DragWidget(f.bar, 100, -200)
r = STUB_RECT(f)
check("docked: the title drag moves it sideways only, still docked on top", db.board.state == "docked"
	and math.abs(r[1] - (left0 + 100)) < 0.5 and math.abs(r[4] - SCREEN_H) < 0.5 and math.abs(db.board.along - (left0 + 100)) < 0.6,
	string.format("%s %s", tostring(db.board.along), tostring(r[4])))
tr = STUB_RECT(tab)
check("the tab follows the board", math.abs((tr[1] + tr[3]) / 2 - (r[1] + r[3]) / 2) < 0.5)
Tick()
check("a refresh keeps the slide", math.abs(STUB_RECT(f)[1] - (left0 + 100)) < 0.5)
DragWidget(f.bar, -5000, 0)
check("clamped at the left edge", math.abs(STUB_RECT(f)[1]) < 0.5 and db.board.along == 0, tostring(db.board.along))
DragWidget(f.bar, 9000, 0)
check("clamped at the right edge", math.abs(STUB_RECT(f)[3] - SCREEN_W) < 0.5 and f.dragging == false, STUB_RECT(f)[3])
for _, sc in ipairs({ 0.8, 1.5 }) do
	CC:SetBoardScale(sc)
	Tick()
	DragWidget(f.bar, -9000, 0)
	local lo = STUB_RECT(f)[1]
	DragWidget(f.bar, 9000, 0)
	local rr = STUB_RECT(f)
	check("scale " .. sc .. ": clamped at both ends", math.abs(lo) < 0.5 and math.abs(rr[3] - SCREEN_W) < 0.5 and db.board.state == "docked"
		and math.abs(rr[4] - SCREEN_H) < 0.5, string.format("%.1f %.1f", lo, rr[3]))
end
CC:SetBoardScale(1)
Tick()
-- the board's body takes the drag too (the owner's walk, 26 Nov: his drags landed on the body and did nothing)
db.board.along = nil
Tick()
local leftB = STUB_RECT(f)[1]
DragWidget(f, -150, -40)
r = STUB_RECT(f)
check("docked: a drag on the board's body slides it too, still on top", db.board.state == "docked"
	and math.abs(r[1] - (leftB - 150)) < 0.5 and math.abs(r[4] - SCREEN_H) < 0.5, string.format("%.1f", r[1]))
-- the drag always ends: a mouse-up with no OnDragStop
STUB_MOUSE_UP = false
CURSOR_X, CURSOR_Y = (STUB_RECT(f)[1] + STUB_RECT(f)[3]) / 2, SCREEN_H - 10
f.bar.__scripts.OnDragStart(f.bar)
check("a slide in progress", f.dragging == true and f.sliding == true)
STUB_MOUSE_UP = true
f.__scripts.OnUpdate(f, 0.02)
check("a mouse-up check ends it", f.dragging == false and f.__scripts.OnUpdate == nil)
STUB_MOUSE_UP = false
db.board.along = nil
Tick()
Click(f.dock)
check("undock still takes it off the top", db.board.state == "loose")
DragWidget(f.bar, 120, -110)
r = STUB_RECT(f)
check("dragged by its title: loose where it was dropped, the place saved", db.board.state == "loose"
	and db.board.x == 120 and db.board.y == -200 and math.abs(r[4] - (SCREEN_H - 200)) < 0.5,
	string.format("%s %s %s", db.board.state, tostring(db.board.x), tostring(db.board.y)))
Tick()
check("a refresh keeps it there", math.abs(STUB_RECT(f)[4] - (SCREEN_H - 200)) < 0.5)
DragWidget(f.bar, -120, 188)
check("dropped near the top edge it docks", db.board.state == "docked" and math.abs(STUB_RECT(f)[4] - SCREEN_H) < 0.5)
SlashCmdList["COOLDOWNCOLLABORATOR"]("lead")
check("/cdc lead for the leader: the board", f:IsShown() and db.board.state == "docked")
Click(f.close)
SlashCmdList["COOLDOWNCOLLABORATOR"]("lead")
check("/cdc lead brings a put-away board back", db.board.state == "docked" and f:IsShown())
local before = #PRINTS
SlashCmdList["COOLDOWNCOLLABORATOR"]("lock")
check("other /cdc words still reach the main handler", #PRINTS == before + 1 and PRINTS[#PRINTS]:find("locked", 1, true))
SlashCmdList["COOLDOWNCOLLABORATOR"]("unlock")

---------------------------------------------------------------- the boss part
check("no boss part registered: its space is left out", f.boss == nil and not f.bossLine:IsShown()
	and select(5, f.heads[1]:GetPoint(1)) == -28, select(5, f.heads[1]:GetPoint(1)))
local bossWidth
CC.PART_BUILDERS.boss = function(parent)
	local p = CreateFrame("Frame", nil, parent)
	p.Refresh = function(_, w) bossWidth = w; return db.bossPart.portrait and 50 or 0 end
	return p
end
Tick()
check("the boss part: on the board, at the board's width, above the columns", f.boss and f.boss:IsShown()
	and f.boss:GetParent() == f and bossWidth == 700 - 16 and select(5, f.heads[1]:GetPoint(1)) == -(28 + 50 + 9),
	tostring(bossWidth))

---------------------------------------------------------------- columns
local rezLines = Lines(f.cols[1])
check("rez: Battle Rez with who can rez", Has(rezLines, "^Battle Rez") and Has(rezLines, "M1"), table.concat(rezLines, " | "))
check("lust: the lust line where the client has lust", (Has(rezLines, "^Bloodlust") ~= nil) == lustOn)
CC.rezCharges = { charges = 0, max = 2, nextAt = GetTime() + 125, from = CC:FullName("player"), heardAt = GetTime() }
Tick()
rezLines = Lines(f.cols[1])
check("rez: no charges, in red, and when the next comes", Has(rezLines, "0 charges") and Has(rezLines, "Next charge in 2:05"),
	table.concat(rezLines, " | "))
CC.rezCharges = { charges = 2, max = 2, from = CC:FullName("player"), heardAt = GetTime() }
Tick()
check("rez: the charges", Has(Lines(f.cols[1]), "2 charges"))
CC.rezCharges = nil

if lustOn then
	local shaman = 3
	local lustID = CC.roster[full(shaman)].capabilities.BLOODLUST[1]
	Tick()
	check("lust: ready, with who has it", Has(Lines(f.cols[1]), "^Bloodlust ready") and Has(Lines(f.cols[1]), "M3"),
		table.concat(Lines(f.cols[1]), " | "))
	CC:SetRemoteCooldown(full(shaman), lustID, GetTime() - 75, "SHAMAN")
	Tick()
	local l = Lines(f.cols[1])
	check("lust: used M:SS ago, back for the raid in M:SS", Has(l, "used 1:15 ago") and Has(l, "Back for the raid in 8:45"),
		table.concat(l, " | "))
	CC:RecordReadyFromComm(full(shaman), lustID)
end

local raidCol = f.cols[2]
if raidID then
	local owner = 2
	CC:SetRemoteCooldown(full(owner), raidID, GetTime() - 30, raidClass)
	Tick()
	local l = Lines(raidCol)
	local left = CC:LookClock(math.ceil(CC.SpellData[raidID].duration - 30))
	check("raid cooldowns: owner, spell and time left", Has(l, "M2") and Has(l, left, 1), table.concat(l, " | "))
	local row = RowOf(raidCol, "M2  " .. CC.SpellData[raidID].name:gsub("%p", "%%%0"))
	local sent = #CHATSENT
	Click(row)
	check("raid cooldowns: a click on one cooling asks nobody", #CHATSENT == sent)
	CC:RecordReadyFromComm(full(owner), raidID)
	Tick()
	row = RowOf(raidCol, "M2  " .. CC.SpellData[raidID].name:gsub("%p", "%%%0"))
	check("raid cooldowns: ready", row and Plain(row.right:GetText()) == "ready", table.concat(Lines(raidCol), " | "))
	Click(row)
	local c = CHATSENT[#CHATSENT]
	check("raid cooldowns: a click asks its owner, as the main panel does", #CHATSENT == sent + 1 and c.chan == "WHISPER"
		and tostring(c.target):find("^M2") and c.msg:find(CC.SpellData[raidID].name, 1, true), c and c.msg)
	STUB_SHIFT = true
	Click(row)
	STUB_SHIFT = false
	check("raid cooldowns: Shift asks the group", CHATSENT[#CHATSENT].chan == "RAID")
	GROUP[owner].dead = true
	Tick()
	row = RowOf(raidCol, "M2  " .. CC.SpellData[raidID].name:gsub("%p", "%%%0"))
	check("raid cooldowns: a dead owner says dead", row and Plain(row.right:GetText()) == "dead")
	GROUP[owner].dead = nil
else
	Tick()
	check("raid cooldowns: none on this client says so", Has(Lines(raidCol), "None in the group"))
end

---------------------------------------------------------------- the plan
local planCol = f.cols[3]
Tick()
check("plan: no plan says so, Edit plan still there", Has(Lines(planCol), "No plan for this fight")
	and Has(Lines(planCol), "%[Edit plan%]"))
local sid = raidID or next(CC.SpellData)
db.plans.Vex = { boss = 100, difficulty = 16, rows = {
	{ at = 90, player = "M2", spellID = sid }, { at = 30, player = "M4", spellID = sid },
	{ timer = "Soul Tide (2)", player = "M2", spellID = sid }, { at = 200, player = "M2", spellID = sid },
	{ at = 260, player = "M2", spellID = sid } } }
CC:SetActivePlan("Vex")
CC.nextBoss = { id = 100, difficulty = 16 }
Tick()
local l = Lines(planCol)
check("plan: before the pull, the next 4 in time from the pull, an unlearned cast last",
	l[1]:find("^0:30") and l[2]:find("^1:30") and l[3]:find("^3:20") and l[4]:find("^4:20") and not Has(l, "^%- "),
	table.concat(l, " | "))
CC:LearnBossTimes(100, 16, { ["Soul Tide"] = { 50, 150 } })
Tick()
l = Lines(planCol)
check("plan: a learned cast takes its time", l[3]:find("^2:30"), table.concat(l, " | "))
check("plan: Post plan and Edit plan", Has(l, "%[Post plan%] %[Edit plan%]"), l[#l])
do   -- test mode's made-up dead (CC.sampleDead) count as dead for the plan's calls
	local calls = CC:BoardPlanCalls()
	local owner = calls and calls[1] and calls[1].owner
	check("plan: a call's owner alive before", owner ~= nil and calls[1].dead == false, tostring(owner))
	CC.sampleDead = owner and { [owner] = true } or nil
	calls = CC:BoardPlanCalls()
	check("plan: test mode's sample dead marks the call dead", calls and calls[1].dead == true)
	CC.sampleDead = nil
end

local sentBefore = #SENT
local postRow = planCol.rows[planCol.used]
Click(postRow.btn2)
local posts = 0
for i = sentBefore + 1, #SENT do if SENT[i].msg:find("^P:2:") then posts = posts + 1 end end
check("Post plan shares it with the raid", posts >= 1, posts)
Tick()
check("posted: Sent, no Post button", Has(Lines(planCol), "^Sent %[Edit plan%]"), Lines(planCol)[planCol.used])
local opened
CC.OpenPlanEditor = function() opened = true end
Click(planCol.rows[planCol.used].btn)
check("Edit plan: the plan editor when it is there", opened == true)
CC.OpenPlanEditor = nil
Click(planCol.rows[planCol.used].btn)
check("Edit plan: else Settings", CC.optionsFrame and CC.optionsFrame:IsShown())
CC.optionsFrame:Hide()

-- the fight: time left, late in red, the tab's next call
if raidID then CC:SetRemoteCooldown("M4-Realm", raidID, GetTime() - 1, raidClass) end
FireEvent("PLAYER_REGEN_DISABLED")
combat = true
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 10)
Advance(10)
l = Lines(planCol)
check("plan in a fight: time left", l[1]:find("^0:20") and l[2]:find("^1:20"), table.concat(l, " | "))
local first = planCol.rows[1]
if raidID and CC.SpellData[raidID].duration > 30 then
	check("plan in a fight: a call whose spell won't be back is red", first.time.__textColor[1] == 1
		and first.time.__textColor[2] < 0.5, first.time.__textColor[2])
end
check("tab: next M:SS in a fight", tab.nextText:IsShown() and Plain(tab.nextText:GetText()) == "next 0:20", Plain(tab.nextText:GetText()))
check("title: the fight's time", Plain(f.sub:GetText()):find("10 of 10 run CDC \194\183 0:10", 1, true) ~= nil, Plain(f.sub:GetText()))
Advance(25)
l = Lines(planCol)
check("plan in a fight: a call gone by drops off", l[1]:find("^0:55") and l[1]:find("M2"), l[1])

---------------------------------------------------------------- the dead; the size kept in combat
local held = f:GetHeight()
for i = 1, 9 do GROUP[i].dead = true end
Tick()
local deadCol = f.cols[4]
l = Lines(deadCol)
check("dead: the head counts them", Plain(f.heads[4]:GetText()) == "Dead (9)", Plain(f.heads[4]:GetText()))
check("dead: a Call each", l[1]:find("%[Call%]$"), l[1])
check("in combat the board keeps its size", f:GetHeight() == held, string.format("%s vs %s", f:GetHeight(), held))
check("in combat a long list ends in +N more", Has(l, "^%+%d+ more"), table.concat(l, " | "))
check("tab: the dead count badge", tab.badge:IsShown() == (db.board.state ~= "loose") and Plain(tab.badge.text:GetText()) == "9")
for i = 1, 9 do GROUP[i].dead = nil end
GROUP[2].dead = true
GROUP[4].dead = true
Tick()
l = Lines(deadCol)
check("dead: who would answer under the first", l[2] and l[2]:find("would answer"), table.concat(l, " | "))
sentBefore = #CHATSENT
Click(deadCol.rows[1].btn)
check("Call asks for the rez in the raid, as the dead list does", #CHATSENT > sentBefore
	and CHATSENT[sentBefore + 1].chan == "RAID", CHATSENT[#CHATSENT] and CHATSENT[#CHATSENT].msg)

-- the gear waits for the fight
before = #PRINTS
Click(f.gear)
check("gear in combat: no pop-up, one line", not CC.boardPop:IsShown() and #PRINTS == before + 1, PRINTS[#PRINTS])

---------------------------------------------------------------- the check part in the fight
local checkPart = CC.PART_BUILDERS.check(UIParent)
local h = checkPart:Refresh(230)
l = Lines(checkPart.col)
check("check part in a fight: the first dead with Call", h > 0 and l[1]:find("^Dead +M2 %+1 %[Call%]"), l[1])
check("check part in a fight: Rez and the next rezzer", Has(l, "^Rez %d"), table.concat(l, " | "))
check("check part in a fight: the next plan call", Has(l, "^%d:%d%d "), table.concat(l, " | "))
if lustOn then check("check part in a fight: lust", Has(l, "^Lust")) end
local leadPart = CC.PART_BUILDERS.lead(UIParent)
h = leadPart:Refresh(230)
l = Lines(leadPart.col)
check("lead part: rez, lust, Next in the plan with two calls, N calls", h > 0 and Has(l, "^Battle Rez")
	and Has(l, "Next in the plan") and Has(l, "^5 calls") and (Has(l, "^Bloodlust") ~= nil) == lustOn,
	table.concat(l, " | "))
local nextAt = Has(l, "Next in the plan")
local calls = 0
for i = nextAt + 1, #l do if l[i]:find("^%d:%d%d ") then calls = calls + 1 end end
check("lead part: two calls after its heading, a dead owner said", calls == 2 and l[nextAt + 2]:find("M2 is dead")
	and l[#l]:find("calls"), table.concat(l, " | "))

BOSS_HP = { 37, 100 }
Tick()
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 10, 0)
combat = false
FireEvent("PLAYER_REGEN_ENABLED")
Tick()
checkPart:Refresh(230)
check("the end: Wipe at N%", Has(Lines(checkPart.col), "^Wipe at 37%%"), table.concat(Lines(checkPart.col), " | "))
check("after the fight the gear's pop-up opens", CC.boardPop:IsShown())
check("after the fight the board sizes to its contents again", f.held == nil)
Advance(25)
checkPart:Refresh(230)
check("a while later: the pull checklist again", Has(Lines(checkPart.col), "^CDC %d+ of %d+"))
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 10)
BOSS_HP = SECRET
Tick()
FireEvent("ENCOUNTER_END", SECRET, SECRET, 16, 10, SECRET)
checkPart:Refresh(230)
check("hidden boss health, name and result: Wipe, no error", Has(Lines(checkPart.col), "^Wipe$") and #ERRORS == 0,
	ERRORS[1] or table.concat(Lines(checkPart.col), " | "))
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 10)
BOSS_HP = { 0, 100 }
Tick()
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 10, 1)
checkPart:Refresh(230)
check("a kill: <boss> defeated", Has(Lines(checkPart.col), "^Vexmora defeated"))
BOSS_HP = nil
Advance(25)

---------------------------------------------------------------- the gear's pop-up
local pop = CC.boardPop
pop:Hide()
Click(f.gear)
check("gear: the pop-up, with the boss part's settings", pop:IsShown() and #pop.checks == 4
	and pop.checks[1].mark:IsShown() == true)
Click(pop.checks[1])
check("gear: a box switches its piece", db.bossPart.portrait == false and not f.boss:IsShown() and not pop.checks[1].mark:IsShown())
Click(pop.checks[1])
Click(pop.sources.buttons[2])
check("gear: attempts from BigWigs, with its hint", db.bossPart.attemptsFrom == "bigwigs"
	and pop.hint:GetText():find("BigWigs", 1, true))
Click(pop.sources.buttons[3])
check("gear: attempts from CDC, with its hint", db.bossPart.attemptsFrom == "cdc" and pop.hint:GetText():find("CDC counts", 1, true))
Click(pop.sources.buttons[1])
Click(f.gear)
check("gear again closes it", not pop:IsShown())
check("gear: kit controls, same layout (a pop-up window look, corner 10)", pop.cdcLook and pop.cdcLook.r == 10
	and pop.sources.buttons[1].box and pop.size and pop.size.track and pop.checks[1].square and pop.__backdrop == nil)

---------------------------------------------------------------- the board's size (db.board.scale)
check("size: default 1, the board and its tab at 1", db.board.scale == 1 and f:GetScale() == 1 and tab:GetScale() == 1
	and CC:BoardScale() == 1)
check("size: the gear's slider is the panel's Size look: 80% to 150%", pop.size.min == 0.8 and pop.size.max == 1.5
	and pop.size.step == 0.05 and pop.size.low:GetText() == "80%" and pop.size.high:GetText() == "150%")
CC:SetBoardScale(1.3)
check("size: saved, the board and its edge tab take it", db.board.scale == 1.3 and f:GetScale() == 1.3 and tab:GetScale() == 1.3,
	tostring(db.board.scale))
r = STUB_RECT(f)
check("size: still on the top edge, centred, 1.3 times as wide", math.abs(r[4] - SCREEN_H) < 0.5
	and math.abs((r[1] + r[3]) / 2 - SCREEN_W / 2) < 0.5 and math.abs((r[3] - r[1]) - 700 * 1.3) < 0.5, r[3] - r[1])
tr = STUB_RECT(tab)
check("size: the tab hangs flush under it at the same size", math.abs(tr[4] - (r[2] + 1.3)) < 0.5, tr[4] - r[2])
Click(f.gear)
check("size: the gear's slider shows it", pop.size:GetValue() == 1.3 and pop.size.valueText:GetText() == "130%")
Click(f.gear)
CC:SetBoardScale(9)
check("size: kept within 1.5", db.board.scale == 1.5 and f:GetScale() == 1.5)
CC:SetBoardScale(0.1)
check("size: kept within 0.8", db.board.scale == 0.8 and f:GetScale() == 0.8)
CC:SetBoardScale(1.07)
check("size: on the 0.05 step", math.abs(db.board.scale - 1.05) < 0.0001, db.board.scale)
pop.size:SetValue(1.2, true)
check("size: the gear's slider sets it", db.board.scale == 1.2 and f:GetScale() == 1.2)
CC:SetBoardScale(1.4)
check("size: the slider follows CC:SetBoardScale", pop.size:GetValue() == 1.4)
db.board.x, db.board.y = 0, 0
Click(f.dock)
check("size: loose, the saved place is in screen units", db.board.state == "loose" and math.abs(STUB_RECT(f)[4] - (SCREEN_H - 90)) < 0.5
	and math.abs((STUB_RECT(f)[1] + STUB_RECT(f)[3]) / 2 - SCREEN_W / 2) < 0.5)
DragWidget(f.bar, 100, -50)
check("size: dragged loose at 1.4: the place saved in screen units", db.board.state == "loose" and db.board.x == 100 and db.board.y == -140
	and math.abs(STUB_RECT(f)[4] - (SCREEN_H - 140)) < 0.5, tostring(db.board.x) .. "," .. tostring(db.board.y))
Tick()
check("size: a refresh keeps it there", math.abs(STUB_RECT(f)[4] - (SCREEN_H - 140)) < 0.5)
CC:SetBoardState("docked")
Tick()
combat = true
FireEvent("PLAYER_REGEN_DISABLED")
before = #PRINTS
CC:SetBoardScale(1.1)
Tick()
check("size: in combat it is saved, the board keeps its size, one line", db.board.scale == 1.1 and f:GetScale() == 1.4
	and tab:GetScale() == 1.4 and #PRINTS == before + 1, f:GetScale())
combat = false
FireEvent("PLAYER_REGEN_ENABLED")
Tick()
check("size: after the fight it takes it", f:GetScale() == 1.1 and tab:GetScale() == 1.1)
CC:SetBoardScale(1)

---------------------------------------------------------------- the pull checklist
for i = 1, #GROUP do GROUP[i].dead = nil end
wipe(CC.peers)
Hello(1)
Tick()
checkPart:Refresh(230)
l = Lines(checkPart.col)
check("checklist: CDC N of M with the missing names", l[1] == "CDC 2 of 10" and l[2]:find("M2") and not l[2]:find("M1,"),
	l[1] .. " / " .. tostring(l[2]))
check("checklist: Flask and Food", Has(l, "^Flask %d+ of 10") and Has(l, "^Food %d+ of 10"))
check("checklist: Battle Rez", Has(l, "^Battle Rez"))
check("checklist: lust where the client has it", (Has(l, "^Lust") ~= nil) == lustOn)
check("checklist: ready check status, no Run button", Has(l, "^Ready check not run$"))
check("checklist: the plan, sent, Again", Has(l, "^Plan sent %[Again%]"), table.concat(l, " | "))
db.plans.Vex.rows[1].at = 95
checkPart:Refresh(230)
check("checklist: a changed plan is not sent, with Post", Has(Lines(checkPart.col), "^Plan not sent %[Post%]"))
local fixed
CC.CHECK_ROWS[#CC.CHECK_ROWS + 1] = function()
	return { ok = false, text = "2 plan calls have nobody", button = { label = "Fix", onClick = function() fixed = true end } }
end
CC.CHECK_ROWS[#CC.CHECK_ROWS + 1] = function() error("a broken row") end
local caught, realHandler = 0, geterrorhandler
geterrorhandler = function() return function() caught = caught + 1 end end
checkPart:Refresh(230)
geterrorhandler = realHandler
l = Lines(checkPart.col)
local at = Has(l, "^2 plan calls have nobody %[Fix%]")
check("checklist: lane F's rows after its own", at and at == #l, table.concat(l, " | "))
Click(checkPart.col.rows[at].btn)
check("checklist: their button runs", fixed == true)
check("checklist: a broken row goes to the error handler and is skipped", caught == 1, caught)
CC.CHECK_ROWS[#CC.CHECK_ROWS] = nil
CC.CHECK_ROWS[#CC.CHECK_ROWS] = nil

FireEvent("READY_CHECK", "Tester", 35)
checkPart:Refresh(230)
check("ready check: running, the starter counted", Has(Lines(checkPart.col), "^Ready check running, 1 of 10"))
for i = 1, 9 do FireEvent("READY_CHECK_CONFIRM", GROUP[i].unit, i ~= 4) end
FireEvent("READY_CHECK_FINISHED", false)
checkPart:Refresh(230)
l = Lines(checkPart.col)
check("ready check: done, N of M and who isn't", Has(l, "^Ready 9 of 10") and Has(l, "Not ready: M4"), table.concat(l, " | "))
FireEvent("READY_CHECK_CONFIRM", SECRET, SECRET)
check("ready check: a hidden answer is skipped", #ERRORS == 0, ERRORS[1])

---------------------------------------------------------------- the minimap and leaving
local mm = CC.minimapBtn
db.board.state = "closed"
Tick()
mm.__scripts.OnClick(mm, "RightButton")
check("minimap right-click: the board for the leader", db.board.state == "docked" and f:IsShown())
STUB_SHIFT = true
mm.__scripts.OnClick(mm, "RightButton")
STUB_SHIFT = false
check("minimap Shift-right-click: settings", CC.optionsFrame:IsShown())
CC.optionsFrame:Hide()
STUB_IS_LEADER = false
GROUP[1].leader = true
mm.__scripts.OnClick(mm, "RightButton")
check("minimap right-click for a member: settings", CC.optionsFrame:IsShown())
CC.optionsFrame:Hide()
Tick()
check("no longer leading: board and tab go", not f:IsShown() and not tab:IsShown())
STUB_IS_LEADER = true
GROUP[1].leader = nil
GROUP = {}
STUB_IN_RAID = false
FireEvent("GROUP_ROSTER_UPDATE")
Tick()
check("leaving the group: board and tab go", not f:IsShown() and not tab:IsShown())

---------------------------------------------------------------- solo: you are your own leader (walk 24 Nov)
check("solo: the board is allowed", CC:BoardAllowed() == true)
check("solo: it waits to be opened", not f:IsShown() and not tab:IsShown())
mm.__scripts.OnClick(mm, "RightButton")
check("solo: the minimap's right-click opens it", f:IsShown() and not CC.optionsFrame:IsShown())
local soloOK = true
for i, col in ipairs(f.cols) do
	local l = Lines(col)
	if i ~= 3 and l[1] ~= "No group yet." then soloOK = false end
end
check("solo: rez and lust, raid cooldowns and the dead say no group yet", soloOK, table.concat(Lines(f.cols[1]), " | "))
check("solo: the plan column as it is", Has(Lines(f.cols[3]), "Edit plan") ~= nil, table.concat(Lines(f.cols[3]), " | "))
Click(f.gear)
check("solo: the gear works", CC.boardPop:IsShown())
Click(f.gear)
Click(f.close)
check("solo: x puts it away to its tab", not f:IsShown() and tab:IsShown())
Click(tab)
check("solo: the tab brings it back", f:IsShown())
local leadPart = CC.PART_BUILDERS.lead(UIParent)
leadPart:Refresh(230)
check("solo: the lead part says no group yet", Lines(leadPart.col)[1] == "No group yet.", Lines(leadPart.col)[1])
Group(3)
STUB_IS_LEADER = false
GROUP[1].leader = true
Tick()
check("a party member who doesn't lead: no board", CC:BoardAllowed() == false and not f:IsShown() and not tab:IsShown())
check("  and the panel's role is member", CC:PanelRole() == "member")
GROUP = {}
STUB_IS_LEADER = true
FireEvent("GROUP_ROSTER_UPDATE")
Tick()
check("solo again: the role is lead, the board waits to be opened", CC:PanelRole() == "lead" and not f:IsShown())

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT board %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
