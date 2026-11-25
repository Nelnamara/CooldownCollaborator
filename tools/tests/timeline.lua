-- The fight timeline part and its feed to CDTL3's marks (raid lead build plan, lane G1): one row per raid
-- cooldown in the group with its cooling and ready bars, a diamond at each upcoming plan call (gold, red when
-- the spell won't be back or its owner is dead), the axis and header before the pull and in a fight, the
-- legend, rows made once; and CDTL3:SetFightMarks("cdc", marks) with the plan's rows and the boss's learned
-- casts, resent only on a change, cleared when there is nothing, and silent with the feed switched off.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/timeline.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[timeline %s %s]", HARNESS_TOCFILE, FLAVOR))

-- a stub CDTL3 with the marks API, there before CooldownCollaborator loads
local feed = { sets = {}, clears = {} }
CDTL3 = {
	RegisterTimerType = function() return true end,
	StartTimer = function() end,
	StopTimer = function() end,
	SetFightMarks = function(self, source, marks) feed.sets[#feed.sets + 1] = { source = source, marks = marks } end,
	ClearFightMarks = function(self, source) feed.clears[#feed.clears + 1] = source end,
}
LoadTOC(HARNESS_TOCFILE)
for id, d in pairs(CC.SpellData) do
	SPELLINFO[id] = { d.name, d.icon }
	for _, r in ipairs(d.ranks or {}) do SPELLINFO[r] = { d.name, d.icon } end
end
-- Boss.lua owns CC.nextBoss and works it out again from the instance at every encounter end; the stub client is in
-- no instance, so this harness keeps the next boss it sets by hand (boss.lua tests the real one)
CC.UpdateNextBoss = function(self) return self.nextBoss end
Login()
CC.db.tourDone = true
local db = CC.db
check("loads with Timeline.lua: no Lua errors", #ERRORS == 0, ERRORS[1])
check("the part is registered", type(CC.PART_BUILDERS.timeline) == "function")

local function full(name) return name .. "-Realm" end
-- a raid spell and the class that owns it, a second one of another class
local raid = {}
for id, d in pairs(CC.SpellData) do
	if d.kind == "raid" and not d.consumable and not d.spec then raid[#raid + 1] = id end
end
table.sort(raid)
local A = raid[1]
local classA = CC.SpellData[A].class
local B, classB
for _, id in ipairs(raid) do
	if CC.SpellData[id].class ~= classA then B, classB = id, CC.SpellData[id].class break end
end
check("the client has raid cooldowns to show", A ~= nil and B ~= nil, #raid)

local function Group(n, classOf)
	GROUP = {}
	STUB_IN_RAID = n > 5
	for i = 1, n - 1 do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = "M" .. i, realm = "Realm",
			class = classOf(i), guid = string.format("Player-1-5%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
end
local function Use(i, id, ago)
	CC:SetRemoteCooldown(full(GROUP[i].name), id, GetTime() - (ago or 0), GROUP[i].class)
end

-- M1 owns A, M2 owns B, M3 is a second owner of A when it can be (same class)
Group(4, function(i) if i == 2 then return classB end return classA end)
local host = CreateFrame("Frame", nil, UIParent)
local part = CC.PART_BUILDERS.timeline(host)
check("the builder returns a frame with Refresh", type(part) == "table" and type(part.Refresh) == "function")
local WIDTH = 300
local trackW = WIDTH - 112 - 12
local x0 = 6 + 112
local function Rows()
	local out = {}
	for i, r in ipairs(part.rows) do
		if r.name.__shown then out[#out + 1] = r end
	end
	return out
end
local function Owners(id)
	local n = 0
	for _, o in ipairs(CC:SpellOwners(id)) do n = n + 1 end
	return n
end
Use(1, A, CC.SpellData[A].duration - 60)   -- 60 s left
local h = part:Refresh(WIDTH)
local expected = 0
for _, id in ipairs(CC:SpellsOfKind("raid")) do expected = expected + Owners(id) end
check("one row per raid cooldown owner", #Rows() == math.min(expected, 16) and expected >= 2, #Rows() .. " of " .. expected)
check("the height is the head, axis, rows and legend", h == 14 + 12 + 2 + expected * 16 + 4 + 26 and part.__h == h, h)
check("before the pull: header and axis", part.header.__text == "before the pull" and part.axis[1].__text == "pull"
	and part.axis[2].__text == "+1:00" and part.axis[3].__text == "+2:00" and part.axis[4].__text == "+3:00")
local legend = {}
for _, it in ipairs(part.legend) do legend[#legend + 1] = it.text.__text end
check("the legend names the four colours", table.concat(legend, "/") == "cooling/ready/plan calls it/won't be back",
	table.concat(legend, "/"))

-- find the row for an owner and spell
local function RowFor(owner, id)
	local data = CC.SpellData[id]
	for i = 1, #part.rows do
		local r = part.rows[i]
		if r.name.__shown and r.name.__text == CC:ShortName(full(owner)) and r.icon.__tex == data.icon then return r end
	end
end
local r1 = RowFor("M1", A)
check("the owner's row is there with the spell's icon", r1 ~= nil)
local c = CC.ClassColors[classA] or CC.ClassColors.UNKNOWN
check("the owner's name is in class colour", r1 and r1.name.__textColor and r1.name.__textColor[1] == c[1]
	and r1.name.__textColor[2] == c[2] and r1.name.__textColor[3] == c[3])
local coolW = 60 / 180 * trackW
check("cooling bar runs from now to when it's back", r1 and math.abs(r1.cool.__w - coolW) < 0.5 and r1.cool.__shown, r1 and r1.cool.__w)
check("ready bar runs from there to the end", r1 and r1.ready.__shown and math.abs(r1.ready.__w - (trackW - coolW)) < 0.5
	and math.abs(r1.ready.__points[1][4] - (x0 + coolW)) < 0.5)
local r2 = RowFor("M2", B)
check("a ready spell has no cooling bar and a full ready bar", r2 and not r2.cool.__shown and math.abs(r2.ready.__w - trackW) < 0.5)
check("no plan: no diamonds", r1 and not r1.marks[1].__shown)

---------------------------------------------------------------- plan diamonds
db.plans.Vex = { rows = {
	{ at = 30, player = "M1", spellID = A },     -- 30 s in, back at 60: late
	{ at = 100, player = "M1", spellID = A },    -- back by then
	{ at = 100, player = "M2", spellID = B },
	{ at = 400, player = "M1", spellID = A },    -- past the three minutes
	{ timer = "Soul Tide (2)", player = "M1", spellID = A },   -- no time known yet
} }
CC:SetActivePlan("Vex")
part:Refresh(WIDTH)
r1, r2 = RowFor("M1", A), RowFor("M2", B)
local function ShownMarks(r)
	local out = {}
	for _, m in ipairs(r.marks) do if m.__shown then out[#out + 1] = m end end
	return out
end
local m1 = ShownMarks(r1)
check("diamonds: one per upcoming call with a known time inside three minutes", #m1 == 2, #m1)
check("diamonds sit at the call's time on the track", #m1 == 2 and math.abs(m1[1].__points[1][4] - (x0 + 30 / 180 * trackW)) < 0.5
	and math.abs(m1[2].__points[1][4] - (x0 + 100 / 180 * trackW)) < 0.5)
local function IsRed(m) return m.__color and m.__color[1] > 0.9 and m.__color[2] < 0.4 end
local function IsGold(m) return m.__color and m.__color[1] == 1 and m.__color[2] > 0.8 end
check("a call before the spell is back is red, a call after it gold", #m1 == 2 and IsRed(m1[1]) and IsGold(m1[2]))
check("a spell that is ready is gold", #ShownMarks(r2) == 1 and IsGold(ShownMarks(r2)[1]))
GROUP[2].dead = true
part:Refresh(WIDTH)
r2 = RowFor("M2", B)
check("a dead owner's diamond is red and their row greyed", #ShownMarks(r2) == 1 and IsRed(ShownMarks(r2)[1])
	and r2.name.__textColor[1] == 0.5)
GROUP[2].dead = false

---------------------------------------------------------------- in a fight
db.plans.Vex.boss, db.plans.Vex.difficulty = 100, 16
db.plans.Vex.rows[5].at = nil
CC:LearnBossTimes(100, 16, { ["Soul Tide"] = { 45, 135 }, ["Void Rift"] = { 20 } })
CC:SetActivePlan("Vex")
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
Advance(0)
Advance(20)
h = part:Refresh(WIDTH)
check("in a fight: the header says the time in", part.header.__text == "0:20 in" and part.axis[1].__text == "now", part.header.__text)
r1 = RowFor("M1", A)
m1 = ShownMarks(r1)
-- 20 s in: the 30 s call is 10 s away, the 100 s call 80 s, "Soul Tide (2)" at 135 s is 115 s away; 400 s is out
check("in a fight: calls are placed from now", #m1 == 3 and math.abs(m1[1].__points[1][4] - (x0 + 10 / 180 * trackW)) < 0.5
	and math.abs(m1[2].__points[1][4] - (x0 + 80 / 180 * trackW)) < 0.5, #m1)
Advance(15)
part:Refresh(WIDTH)
check("a call that has gone by drops off", #ShownMarks(RowFor("M1", A)) == 2)
check("the ticker keeps a shown part current", (function()
	host:Show(); part:Show()
	Advance(1)
	return part.header.__text == "0:36 in"
end)(), part.header.__text)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
Advance(1)
part:Refresh(WIDTH)
check("after the fight: before the pull again", part.header.__text == "before the pull" and part.axis[1].__text == "pull")

---------------------------------------------------------------- rows are made once; narrow and wide
local shownBefore = #Rows()
local kidsBefore = #(part.__regions or {})
part:Refresh(220)
local trackNarrow = 220 - 112 - 12
r1 = RowFor("M1", A)
check("a narrower width re-lays the tracks", math.abs(r1.track.__w - trackNarrow) < 0.5 and #Rows() == shownBefore)
check("a refresh makes no new regions", #(part.__regions or {}) == kidsBefore)
Group(20, function(i) return (i % 2 == 0) and classB or classA end)
for i = 1, 19 do Use(i, (i % 2 == 0) and B or A, i) end
h = part:Refresh(WIDTH)
check("a big raid is capped at 16 rows", #Rows() == 16 and h == 14 + 12 + 2 + 16 * 16 + 4 + 26, #Rows())
Group(4, function(i) if i == 2 then return classB end return classA end)
db.disabledSpells = { [A] = true }
part:Refresh(WIDTH)
local aShown = false
for _, r in ipairs(Rows()) do if r.icon.__tex == CC.SpellData[A].icon then aShown = true end end
check("a spell unticked under Default Spells is not shown", not aShown)
db.disabledSpells = {}
GROUP = {}
STUB_IN_RAID = false
FireEvent("GROUP_ROSTER_UPDATE")
part:Refresh(WIDTH)
check("solo: no rows, the reason shown", #Rows() <= 1 and (#Rows() == 1 or part.empty.__shown))

---------------------------------------------------------------- the feed to CDTL3
CC.nextBoss = { id = 100, difficulty = 16 }
Group(4, function(i) if i == 2 then return classB end return classA end)
CC:SetShowOnCDTL3(false)
feed.sets, feed.clears = {}, {}
CC:SetShowOnCDTL3(true)
Advance(1)
local last = feed.sets[#feed.sets]
check("marks: sent as source cdc", last and last.source == "cdc", #feed.sets)
local plan, boss = {}, {}
for _, m in ipairs(last and last.marks or {}) do
	if m.kind == "plan" then plan[#plan + 1] = m elseif m.kind == "boss" then boss[#boss + 1] = m end
end
check("marks: a plan mark for each row with a known time", #plan == 5, #plan)
local first
for _, m in ipairs(plan) do if m.at == 30 then first = m end end
check("marks: icon is the spell's, label is Spell and Player",
	first and first.icon == CC.SpellData[A].icon and first.label == CC.SpellData[A].name .. " \194\183 M1", first and first.label)
local timesOK = false
for _, m in ipairs(plan) do if m.at == 135 then timesOK = true end end
check("marks: a row hung on a learned cast takes its time", timesOK)
check("marks: a boss mark for each learned cast, labelled with its number", #boss == 3 and boss[1].at == 20 and boss[1].label == "Void Rift (1)"
	and boss[2].label == "Soul Tide (1)" and boss[3].label == "Soul Tide (2)" and boss[3].at == 135 and boss[1].icon ~= nil, #boss)
local n = #feed.sets
Advance(3)
check("marks: nothing resent while nothing changes", #feed.sets == n)
CC:LearnBossTimes(100, 16, { ["Void Rift"] = { 20, 90 } })
Advance(1)
check("marks: a learned time resends them", #feed.sets == n + 1)
db.plans.Vex.rows[1].at = 31
Advance(1)
check("marks: an edited plan resends them", #feed.sets == n + 2)
FireEvent("ENCOUNTER_START", 100, "Vexmora", 16, 20)
Advance(0)
check("marks: the plan and boss stay put on an encounter start (same marks, nothing resent)", #feed.sets == n + 2)
FireEvent("ENCOUNTER_END", 100, "Vexmora", 16, 20, 0)
Advance(0)
CC:ClearActivePlan("Vex")
db.activePlan = false
Advance(1)
check("marks: no plan, but the boss about to be pulled keeps its casts", #feed.clears == 0 and #feed.sets[#feed.sets].marks == 4)
CC.nextBoss = nil
db.bossTimes = {}
Advance(1)
check("marks: no plan and no boss clears them", #feed.clears == 1 and feed.clears[1] == "cdc", #feed.clears)
Advance(3)
check("  and says so once", #feed.clears == 1)
CC.nextBoss = { id = 100, difficulty = 16 }
CC:SetActivePlan("Vex")
Advance(1)
local s2 = #feed.sets
check("marks: a plan with no learned times sends only its timed rows", feed.sets[s2] and #feed.sets[s2].marks == 4, s2)
CC:SetShowOnCDTL3(false)
check("marks: switching the CDTL3 feed off clears them", feed.clears[#feed.clears] == "cdc" and #feed.clears == 2)
local sets = #feed.sets
db.plans.Vex.rows[1].at = 40
Advance(2)
check("marks: with the feed off nothing is sent", #feed.sets == sets and #feed.clears == 2)
CC:SetShowOnCDTL3(true)
check("marks: switching it on sends them again", #feed.sets == sets + 1)

-- an older CDTL3 with no marks API, and none at all
local oldAPI = CDTL3.SetFightMarks
CDTL3.SetFightMarks = nil
db.plans.Vex.rows[1].at = 41
Advance(2)
check("an older CDTL3 without the marks API is left alone", #ERRORS == 0, ERRORS[1])
CDTL3.SetFightMarks = oldAPI
local savedC = CDTL3
CDTL3 = nil
Advance(2)
check("no CDTL3 at all: no errors", #ERRORS == 0, ERRORS[1])
CDTL3 = savedC
CDTL3.SetFightMarks = function() error("boom") end
db.plans.Vex.rows[1].at = 42
Advance(2)
check("a failing SetFightMarks is caught", #ERRORS == 0, ERRORS[1])

local function near(a, b) return type(a) == "number" and math.abs(a - b) < 0.01 end
-- the bars take the Looks' bar texture (pass 6, element 17): the cooling and ready fills repaint, colours kept
do
	local r = Rows()[1]
	local flat = CC:BarTexture()
	check("bars: the fills start on the Looks' texture", r.cool.__tex == flat and r.ready.__tex == flat, tostring(r.cool.__tex))
	CC.db.look = CC.db.look or {}
	local o = CC.db.look
	o.bar = "blizzard"
	CC.RefreshBars()
	local blz = CC:BarTexture()
	check("bars: a texture change repaints the cooling and ready fills", blz ~= flat and r.cool.__tex == blz and r.ready.__tex == blz,
		tostring(r.cool.__tex))
	part:Refresh(WIDTH)
	local v = r.cool.__vertex
	check("bars: the colours are kept (vertex colour, not a colour texture)", v and near(v[1], 0.35) and near(v[3], 0.43)
		and r.ready.__vertex and near(r.ready.__vertex[1], 0.25) and near(r.ready.__vertex[4], 0.32))
	check("bars: the track is the mockup's 11 tall", r.track:GetHeight() == 11, r.track:GetHeight())
	check("bars: the track is the kit's rounded fill (corner 6, fitted to its 11: 5), white 0.06",
		r.track.shape and r.track.shape.pieces.C:GetTexture() == CC.MEDIA .. "disc-5"
		and near(r.track.shape.pieces.C.__vertex[4], 0.06), r.track.shape and r.track.shape.pieces.C:GetTexture())
	o.bar = "flat"
	CC.RefreshBars()
end

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT timeline %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
