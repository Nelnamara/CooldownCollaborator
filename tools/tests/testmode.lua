-- Test mode (TestMode.lua, pass 7): start, stop and toggle (/cdc test, Getting Started); refused in combat and
-- stopped by it; the made-up fight's moments (pull countdown, the clock, the boss, the death at 18, the Rebirth
-- at 24, back at 26, the ask at 30, the kill at 40, the loop); Party (5) and Raid (20); nothing sent (the send
-- queue's guard, chat, asks, rez calls, posts); nothing kept (the saved settings are the same after); the strip's
-- parts and its place under the board; the look-alike party and raid frames, their place and their hiding under
-- Edit Mode's own samples; Edit Mode closed on stop only when the strip opened it; a client without Edit Mode.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/testmode.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[testmode %s %s]", HARNESS_TOCFILE, FLAVOR))

local combat = false
function InCombatLockdown() return combat end

-- Edit Mode as Blizzard's EditModeManager.lua has it on every client (Shared): ShowUIPanel shows the frame and its
-- OnShow enters Edit Mode; HideUIPanel hides it and leaves. The two account settings are the player's ticks.
SHOW_PARTY, SHOW_RAID = false, false
local panelCalls = {}
function ShowUIPanel(f)
	panelCalls[#panelCalls + 1] = "show"
	f:Show()
	if f.OnShowEnter then f:OnShowEnter() end
end
function HideUIPanel(f)
	panelCalls[#panelCalls + 1] = "hide"
	f:Hide()
	if f.OnHideExit then f:OnHideExit() end
end
local function MakeEditMode()
	local emf = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
	emf.editModeActive = false
	function emf.OnShowEnter(s) s.editModeActive = true end
	function emf.OnHideExit(s) s.editModeActive = false end
	function emf.CanEnterEditMode() return true end
	function emf.IsEditModeActive(s) return s.editModeActive end
	function emf.ArePartyFramesForcedShown(s) return s:IsEditModeActive() and SHOW_PARTY end
	function emf.AreRaidFramesForcedShown(s) return s:IsEditModeActive() and SHOW_RAID end
	emf:Hide()
	EditModeManagerFrame = emf
	return emf
end
local emf = MakeEditMode()
-- SetPortraitTexture (every client): the unit's face, kept as a made-up file name
function SetPortraitTexture(tex, unit) tex:SetTexture("portrait:" .. unit) end
-- Edit Mode's enums as the clients have them (Blizzard_APIDocumentation), so the settings read below are told apart
Enum.EditModeSystem = { UnitFrame = 3 }
Enum.EditModeUnitFrameSystemIndices = { Party = 4, Raid = 5 }
Enum.EditModeUnitFrameSetting = { UseRaidStylePartyFrames = 4, UseHorizontalGroups = 6, FrameWidth = 10, FrameHeight = 11,
	DisplayBorder = 12, RaidGroupDisplayType = 13, SortPlayersBy = 14, RowSize = 15, AuraOrganizationType = 18 }
Enum.RaidGroupDisplayType = { SeparateGroupsVertical = 0, SeparateGroupsHorizontal = 1, CombineGroupsVertical = 2,
	CombineGroupsHorizontal = 3 }
Enum.SortPlayersBy = { Role = 0, Group = 1, Alphabetical = 2 }
Enum.RaidAuraOrganizationType = { Legacy = 0, BuffsTopDebuffsBottom = 1, BuffsRightDebuffsLeft = 2 }

LoadTOC(HARNESS_TOCFILE)
for id, d in pairs(CC.SpellData) do
	SPELLINFO[id] = { d.name, d.icon }
	for _, r in ipairs(d.ranks or {}) do SPELLINFO[r] = { d.name, d.icon } end
end
Login()
RunTimers()
CC.db.tourDone = true
check("loads: no Lua errors", #ERRORS == 0, ERRORS[1])
check("the API is there", type(CC.StartTestMode) == "function" and type(CC.StopTestMode) == "function"
	and type(CC.ToggleTestMode) == "function" and type(CC.TestFightTime) == "function" and CC.TEST_LOOP == 45)

-- the saved settings as text (sorted keys), to see that test mode keeps nothing
local function Dump(v, seen)
	seen = seen or {}
	if type(v) ~= "table" then return tostring(v) end
	if seen[v] then return "<cycle>" end
	seen[v] = true
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do
		if type(v[k]) ~= "function" then out[#out + 1] = tostring(k) .. "=" .. Dump(v[k], seen) end
	end
	return "{" .. table.concat(out, ",") .. "}"
end
local function Plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Last(list) return list[#list] or "" end
local function InSample(fn) return CC:WithSample(fn) end
local function T() return CC:TestFightTime() end
-- the clock moves to loop second s (from where it is), the test ticker running on the way
local function To(s)
	local t = T()
	local dt = s - t
	if dt < 0 then dt = dt + CC.TEST_LOOP end
	Advance(dt)
end

-- a group of two real players, so a send has a channel
GROUP = { { unit = "party1", name = "Real", realm = "Realm", class = "WARRIOR", guid = "Player-1-0000099" } }
FireEvent("GROUP_ROSTER_UPDATE")
RunTimers()
local before = Dump(CC.db)
local origRefresh = CC.RefreshRows
local origRequestRez = CC.RequestRez

---------------------------------------------------------------- refused in combat
combat = true
local nPrints = #PRINTS
check("start: refused in combat", CC:StartTestMode() == false and CC.testMode == nil)
check("start: the refusal says so in chat", #PRINTS > nPrints and Last(PRINTS):find("out of combat") ~= nil, Last(PRINTS))
combat = false

---------------------------------------------------------------- start (party)
check("start: on out of combat", CC:StartTestMode() == true and CC:TestModeOn() and CC:TestModeSize() == "party")
check("start: no saved key holds it", CC.db.testMode == nil and Dump(CC.db) == before)
check("start: built on the sample path (CC.sample.test)", CC.sample ~= nil and CC.sample.test == true and CC.sample.window == nil)
local names = InSample(function() return CC:GetActiveGroupNames() end)
local n = 0
for _ in pairs(names) do n = n + 1 end
local me = CC:FullName("player")
check("party: 5 players, you among them", n == 5 and names[me] == true, n)
local strip = CC.testStrip
check("strip: shown", strip ~= nil and strip:IsShown())
check("strip: its parts", Plain(strip.title:GetText()) == "Test mode" and strip.text:GetText():find("nothing is sent") ~= nil
	and #strip.size.choices == 2 and strip.stop:IsShown() and strip.stop:GetText() == "Stop", strip.text:GetText())
check("strip: Edit Mode where the client has it", strip.edit:IsShown() and strip.edit:GetText() == "Edit Mode")
check("strip: the clock counts to the pull", strip.clock:GetText() == "pull in 5", strip.clock:GetText())
check("strip: the size row says Party", strip.size.buttons[1].on == true and strip.size.buttons[2].on ~= true)
check("strip: 26 tall, top center", strip:GetHeight() == 26 and strip.top == 6, strip.top)
check("strip: drawn 1.5 times its size (the owner's 29 Nov: too small to notice)",
	CC.TEST_STRIP_SCALE == 1.5 and strip:GetScale() == 1.5, strip:GetScale())
do -- 6 down from the screen's top in UIParent units, at the larger size
	local k = strip:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local down = UIParent:GetHeight() - strip:GetTop() * k
	check("strip: its top 6 down on the screen at 1.5 times", math.abs(down - 6) < 0.5, down)
	check("strip: 39 tall on the screen", math.abs(strip:GetHeight() * k - 39) < 0.5, strip:GetHeight() * k)
end
do -- a panel docked on the left where the strip would sit: the strip moves beside it (1024 wide, 29 Nov)
	local realPanel, realTab = CC.onePanel, CC.panelEdgeTab
	CC:PlaceTestStrip()
	local was = { strip:GetScale(), strip.top, strip.left }
	local p = CreateFrame("Frame", nil, UIParent)
	p:SetSize(360, 400)
	p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -2)
	CC.onePanel, CC.panelEdgeTab = p, nil
	CC:PlaceTestStrip()
	local k = strip:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, right = strip:GetLeft() * k, strip:GetRight() * k
	check("strip: beside a panel on the left, clear of it", left >= 360 + 8 - 0.5, left)
	check("strip: inside the screen there", right <= UIParent:GetWidth() + 0.5, right)
	check("strip: never below its own size", strip:GetScale() >= 1, strip:GetScale())
	p:Hide()
	CC.onePanel, CC.panelEdgeTab = realPanel, realTab
	CC:PlaceTestStrip()
	check("strip: back where it was with that panel gone", strip:GetScale() == was[1] and strip.top == was[2]
		and strip.left == was[3], strip.top .. " " .. was[2])
end
check("the one panel shows it, solo", CC:OnePanelMode() and CC.onePanel ~= nil and CC.onePanel:IsShown())
local frames = CC.testFrames
check("look-alikes: party frames shown, labeled", frames:IsShown() and frames.kind == "party"
	and frames.label:GetText() == "Test mode sample")
local shownParty, shownRaid = 0, 0
for _, f in ipairs(frames.party) do if f:IsShown() then shownParty = shownParty + 1 end end
for _, f in ipairs(frames.raid) do if f:IsShown() then shownRaid = shownRaid + 1 end end
check("look-alikes: 4 party frames (the game's never show the player), no raid frames", shownParty == 4 and shownRaid == 0,
	shownParty .. "/" .. shownRaid)
-- the client's own party frame look: the modern art on Forever and Retail, the Classic art on Era, TBC and MoP
local modern = FLAVOR == "retail" or FLAVOR == "forever"
local p1, p2 = frames.party[1], frames.party[2]
local function Top(f) local r = STUB_RECT(f); return r and r[4] end
check("look-alikes: 4 of the game's size, 10 apart, PartyFrame's 2 under", p1:GetWidth() == (modern and 120 or 128) and p1:GetHeight() == 53
	and math.abs(Top(p1) - Top(p2) - 63) < 0.01 and frames:GetWidth() == p1:GetWidth() and frames:GetHeight() == 244,
	p1:GetWidth() .. "x" .. p1:GetHeight())
if modern then
	check("look-alikes: the modern party art", p1.look == "modern" and frames.look == "modern"
		and p1.art.__atlas == "UI-HUD-UnitFrame-Party-PortraitOn" and p1.health.tex.__atlas == "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health"
		and p1.health:GetWidth() == 70 and p1.health:GetHeight() == 10
		and p1.power.tex.__atlas:find("^UI%-HUD%-UnitFrame%-Player%-PortraitOn%-Bar%-") ~= nil
		and p1.mask ~= nil and p1.mask.__atlas == "CircleMask" and p1.portrait:GetWidth() == 37, p1.look)
else
	check("look-alikes: the Classic party art", p1.look == "classic" and frames.look == "classic"
		and p1.art.__tex == "Interface\\TargetingFrame\\UI-PartyFrame" and p1.health.tex.__tex == "Interface\\TargetingFrame\\UI-StatusBar"
		and p1.health:GetWidth() == 70 and p1.health:GetHeight() == 8 and p1.health.__barColor[2] == 1
		and p1.mask == nil and p1.portrait:GetWidth() == 37, p1.look)
end
local youFrame, circles, partyNames = nil, 0, {}
for _, f in ipairs(frames.party) do
	if f:IsShown() then
		partyNames[#partyNames + 1] = f.name:GetText()
		if f.name:GetText() == CC:ShortName(me) then youFrame = f end
		if f.portrait.__tex == "Interface\\TargetingFrame\\UI-Classes-Circles" and #f.portrait.__coords == 4 then circles = circles + 1 end
	end
end
check("look-alikes: the four others in the party's order, class circles, never you", youFrame == nil and circles == 4
	and table.concat(partyNames, ",") == "Brakka,Lunastra,Brightmane,Torvald", table.concat(partyNames, ","))

---------------------------------------------------------------- the moments
Advance(1)
local banner = InSample(function() return CC.essentialsBanner end)
check("0..5: the pull countdown on the Essentials banner", banner ~= nil and banner.pull == true and banner.known == true
	and math.ceil(banner.endsAt - GetTime()) == 4, banner and (banner.endsAt - GetTime()))
check("0..5: no fight clock yet", InSample(function() return CC:FightTime() end) == nil)
To(7)
local ft = InSample(function() return CC:FightTime() end)
check("from 5: the fight clock runs from the pull", ft ~= nil and math.abs(ft - 2) < 0.6, ft)
check("from 5: in the encounter, the strip's clock", InSample(function() return CC.inEncounter end) == true
	and strip.clock:GetText() == "0:02", strip.clock:GetText())
local fight = InSample(function() return CC.bossFight end)
check("the boss Rethilgore, health draining", fight ~= nil and fight.name == "Rethilgore" and fight.pct < 100 and fight.pct > 90,
	fight and fight.pct)
check("nothing real: outside a refresh the group's tables are its own", CC.bossFight == nil and CC.inEncounter ~= true
	and CC.essentialsBanner == nil)
check("the toast said Pull", CC.testToast ~= nil and CC.testToast.head:GetText() == "Pull")
-- the boss part: its own tick reads the made-up boss
local part = CC.PART_BUILDERS.boss(UIParent)
part:Show()
part.__scripts.OnUpdate(part, 0.3)
check("boss part: its own tick shows Rethilgore", part.name:GetText() == "Rethilgore", part.name:GetText())
check("boss part: the health bar has the made-up percent", part.bar.__max == 100 and part.bar.__value == fight.pct,
	tostring(part.bar.__value))
-- Shield Wall at 8
local swID = 871
To(9)
local sw = InSample(function()
	for name, e in pairs(CC.state) do if e.spells[swID] and CC:ShortName(name) == "Brakka" then return CC:GetRemaining(name, swID) end end
end)
check("8: Brakka's Shield Wall used, counting down", sw ~= nil and sw > 0, sw)
local rows = InSample(function() return CC:BuildRowData() end)
local cooling = 0
for _, r in ipairs(rows) do if r.remaining > 0 then cooling = cooling + 1 end end
check("the main panel's rows: something cooling", cooling >= 1, cooling)

To(19)
local dead = InSample(function() return CC:DeadList() end)
check("18: Torvald dead (Dead list)", #dead == 1 and CC:ShortName(dead[1].name) == "Torvald", #dead)
check("18: the dead count the panel's badges read", InSample(function() return CC:PanelPartBadge("dead") end) == 1)
local torvald = dead[1] and dead[1].name
check("18: his rows grey (dead)", InSample(function() return CC:OwnerState(torvald) end) == "dead")
local torvaldFrame
for _, f in ipairs(frames.party) do if f.name:GetText() == "Torvald" then torvaldFrame = f end end
check("18: his look-alike grey, Dead", torvaldFrame ~= nil and torvaldFrame.isDead == true and torvaldFrame.dead:IsShown()
	and torvaldFrame.portrait.__vertex[1] == 0.35 and torvaldFrame.health:GetValue() == 0 and torvaldFrame.dead:GetText() == "Dead")
check("18: the toast says so", CC.testToast.head:GetText() == "Torvald has died", CC.testToast.head:GetText())
check("nothing real: CC.deaths outside a refresh is the group's", next(CC.deaths or {}) == nil)

To(25)
local rebirth = InSample(function()
	for name, e in pairs(CC.state) do if CC:ShortName(name) == "Lunastra" and e.spells[20484] then return CC:GetRemaining(name, 20484) end end
end)
check("24: Lunastra's Rebirth used", rebirth ~= nil and rebirth > 0, rebirth)
if (CC.tocversion or 0) >= 50000 then
	check("24: Battle Rez to 0 ready", InSample(function() return (CC:RezPool()) end) == 0)
else
	local ready = InSample(function()
		local r = 0
		for _, e in ipairs(CC:GetCapabilityStatus("BATTLEREZ")) do if e.ready and e.alive ~= false then r = r + 1 end end
		return r
	end)
	check("24: Battle Rez to 0 ready (no pool: nobody ready)", ready == 0, ready)
end
check("24: the toast names the Rebirth", CC.testToast.head:GetText():find("Lunastra casts") ~= nil, CC.testToast.head:GetText())
To(27)
check("26: Torvald back", #InSample(function() return CC:DeadList() end) == 0 and not torvaldFrame.isDead)
To(31)
check("30: the ask", CC.testToast.head:GetText():find("Brightmane asks for") ~= nil, CC.testToast.head:GetText())
To(41)
local last = InSample(function() return CC.bossLast end)
check("40: the kill", last ~= nil and last.success == true and InSample(function() return CC.inEncounter end) == false
	and strip.clock:GetText() == "defeated", strip.clock:GetText())
check("40: Rethilgore defeated", CC.testToast.head:GetText() == "Rethilgore defeated", CC.testToast.head:GetText())
To(1)
check("45: it starts over (a second pull, cooldowns ready again)", CC.testMode.loops == 2 and T() < 5
	and InSample(function()
		for name, e in pairs(CC.state) do if CC:ShortName(name) == "Brakka" and e.spells[swID] then return CC:GetRemaining(name, swID) end end
		return 0
	end) == 0)
check("the plan: the made-up plan is active inside a refresh only", InSample(function() return CC:ActivePlanName() end) == "Test mode"
	and CC:ActivePlanName() ~= "Test mode")

---------------------------------------------------------------- nothing sent
local nSent, nChat = #SENT, #CHATSENT
CC:QueueSend(CC.PREFIX, "H:2:test", {})
RunTimers()
Advance(1)
check("send guard: the send queue drops addon messages", #SENT == nSent, #SENT - nSent)
local ok, why = CC:SendChat("hi", "PARTY")
check("send guard: chat dropped, said once", ok == false and why == "test" and #CHATSENT == nChat
	and Last(PRINTS):find("nothing was sent") ~= nil)
CC:RequestRez()
CC:AskForCooldown({ name = "Real-Realm", spellID = swID })
CC:AskForMana()
check("asks and rez calls send nothing", #CHATSENT == nChat and #SENT == nSent and Last(PRINTS):find("nothing was sent") ~= nil)
-- Post ready goes through CC:SendChat (no wrap of its own): in a group its lines are dropped, said once
do
	local gc, pl = CC.GroupChannel, CC.PostLines
	CC.GroupChannel = function() return "PARTY" end
	CC.PostLines = function() return { "line one", "line two" } end
	local nPrints = #PRINTS
	local posted = CC:PostReady()
	local said = 0
	for i = nPrints + 1, #PRINTS do if tostring(PRINTS[i]):find("nothing was sent") then said = said + 1 end end
	check("Post ready in a group: nothing sent, said once", posted == false and #CHATSENT == nChat and said == 1, said)
	CC.GroupChannel, CC.PostLines = gc, pl
end
do
	-- a real plan notice made while test mode is on waits: nothing goes, and the list is still there afterwards
	local keep = CC.planNotices
	CC.planNotices = { { target = "Brakka", boss = "Rethilgore", rows = {} } }
	local nSent2 = #SENT
	CC:SendPlanNotices()
	check("plan notices wait while test mode is on (kept, not sent)", #CC.planNotices == 1 and #SENT == nSent2
		and #CHATSENT == nChat)
	CC.planNotices = keep
end

---------------------------------------------------------------- Raid
check("raid: the size changes while on", CC:StartTestMode("raid") == true and CC:TestModeSize() == "raid")
names = InSample(function() return CC:GetActiveGroupNames() end)
n = 0
for _ in pairs(names) do n = n + 1 end
check("raid: 20 players", n == 20, n)
shownParty, shownRaid = 0, 0
for _, f in ipairs(frames.party) do if f:IsShown() then shownParty = shownParty + 1 end end
for _, f in ipairs(frames.raid) do if f:IsShown() then shownRaid = shownRaid + 1 end end
check("raid: 4 x 5 raid look-alikes of 72 x 36", shownRaid == 20 and shownParty == 0 and frames.raid[1]:GetWidth() == 72
	and frames.raid[1]:GetHeight() == 36, shownParty .. "/" .. shownRaid)
local r1 = frames.raid[1]
check("raid: the game's raid frame art, class colored", r1.background.__atlas == "raidframe-hp-bg-white"
	and r1.health.tex.__atlas == "RaidFrame-Hp-Fill" and r1.power.tex.__atlas == "_RaidFrame-Resource-Fill"
	and r1.powerBack.__atlas == "_RaidFrame-Resource-Background"
	and r1.health.__barColor[1] == CC.ClassColors.WARRIOR[1] and r1.name:GetText() == "Brakka")
check("raid: 4 groups of 5, touching", frames:GetWidth() == 288 and frames:GetHeight() == 180
	and math.abs(Top(frames.raid[1]) - Top(frames.raid[2]) - 36) < 0.01
	and math.abs(STUB_RECT(frames.raid[6])[1] - STUB_RECT(frames.raid[1])[1] - 72) < 0.01, frames:GetWidth() .. "x" .. frames:GetHeight())
check("raid: the size row says Raid", strip.size.buttons[2].on == true)
local hasLust = CC.SpellData[2825] ~= nil
local lustSeen = InSample(function()
	for _, e in pairs(CC.state) do if e.spells and e.spells[2825] then return true end end
	return false
end)
check("raid: Bloodlust only where the client has it", lustSeen == hasLust, tostring(hasLust))
local unknown = InSample(function()
	for _, e in pairs(CC.state) do for id in pairs(e.spells or {}) do if not CC.SpellData[id] then return id end end end
end)
check("every spell shown is this client's own", unknown == nil, unknown)
To(32)
local raidDead = InSample(function() return CC:DeadList() end)
check("raid: Quill dead at 31 too (Torvald back by then)", #raidDead == 1 and CC:ShortName(raidDead[1].name) == "Quill", #raidDead)

---------------------------------------------------------------- the strip under the board
CC:OpenBoard()
CC:RefreshBoard()
CC.TestModeStep()
local bf = CC.boardFrame
if bf and bf:IsShown() then
	local h = UIParent:GetHeight()
	local boardBottom = h - bf:GetBottom()
	check("strip: below the board where it is in the way", strip.top >= boardBottom + 6, strip.top .. " vs " .. boardBottom)
else
	check("strip: the board showed for the check", false)
end

---------------------------------------------------------------- Edit Mode
check("Edit Mode: closed to begin with", not emf:IsEditModeActive())
CC:ToggleTestEditMode()
check("Edit Mode: the strip opens it (ShowUIPanel)", emf:IsEditModeActive() and Last(panelCalls) == "show"
	and strip.edit:GetText() == "Close Edit Mode")
SHOW_PARTY = true
CC.TestModeStep()
check("Edit Mode: Party Frames ticked, the raid look-alikes stay", frames:IsShown() and frames.kind == "raid")
SHOW_RAID = true
CC.TestModeStep()
check("Edit Mode: Raid Frames ticked, the raid look-alikes hide", not frames:IsShown() and frames.hiddenBy == "raid")
CC:StartTestMode("party")
check("Edit Mode: party with Party Frames ticked, hidden", not frames:IsShown() and frames.hiddenBy == "party")
SHOW_PARTY, SHOW_RAID = false, false
CC.TestModeStep()
check("Edit Mode: unticked, the look-alikes come back", frames:IsShown())
local calls = #panelCalls

---------------------------------------------------------------- stop
CC:StopTestMode()
check("stop: off", CC.testMode == nil and not CC:TestModeOn() and CC:TestModeSize() == nil and CC:TestFightTime() == nil)
check("stop: the sample and its wraps are gone", CC.sample == nil and CC.RefreshRows == origRefresh and CC.RequestRez == origRequestRez)
check("stop: strip and look-alikes hidden", not strip:IsShown() and not frames:IsShown())
check("stop: Edit Mode closed, as the strip opened it", not emf:IsEditModeActive() and #panelCalls == calls + 1
	and Last(panelCalls) == "hide")
check("stop: nothing kept (the saved settings are as before)", Dump(CC.db) == before)
check("stop: no made-up plan, boss time or pull saved", CC.db.plans["Test mode"] == nil
	and (CC.db.bossTimes or {})[900045] == nil and #(CC.db.pulls or {}) == 0)
nSent = #SENT
CC:QueueSend(CC.PREFIX, "H:2:after", {})
RunTimers()
check("stop: sends go out again", #SENT == nSent + 1, #SENT - nSent)

-- Edit Mode the player opened: left open
ShowUIPanel(emf)
CC:StartTestMode()
calls = #panelCalls
CC:StopTestMode()
check("stop: Edit Mode the player opened stays open", emf:IsEditModeActive() and #panelCalls == calls)
HideUIPanel(emf)

---------------------------------------------------------------- toggles: /cdc test, Getting Started
check("toggle: on, then off", CC:ToggleTestMode() == true and CC:ToggleTestMode() == false and CC.testMode == nil)
SlashCmdList["COOLDOWNCOLLABORATOR"]("test")
check("/cdc test: on", CC:TestModeOn())
SlashCmdList["COOLDOWNCOLLABORATOR"]("test")
check("/cdc test: again, off", not CC:TestModeOn())
CC:OpenOptions()
local btn = CC.startPage and CC.startPage.testBtn
check("Getting Started: a Test mode button", btn ~= nil and btn:GetText() == "Test mode")
if btn then
	btn.__scripts.OnClick(btn, "LeftButton")
	check("Getting Started: it starts test mode and reads Stop test mode", CC:TestModeOn() and btn:GetText() == "Stop test mode")
	CC.optionsFrame:Hide()
	check("closing Settings leaves test mode on (it isn't a window's sample)", CC:TestModeOn())
	btn.__scripts.OnClick(btn, "LeftButton")
	check("Getting Started: again, off", not CC:TestModeOn() and btn:GetText() == "Test mode")
end

---------------------------------------------------------------- stops in combat
CC:StartTestMode()
combat = true
nPrints = #PRINTS
FireEvent("PLAYER_REGEN_DISABLED")
check("combat: it stops by itself", CC.testMode == nil and CC.sample == nil)
check("combat: says so", #PRINTS > nPrints and Last(PRINTS):find("in combat") ~= nil, Last(PRINTS))
FireEvent("PLAYER_REGEN_ENABLED")
combat = false
-- a sample or the tour replaces it
CC:StartTestMode()
CC:ShowSample("main")
check("a window's sample replaces test mode", CC.testMode == nil and CC.sample ~= nil and not CC.sample.test)
CC:HideSample()

---------------------------------------------------------------- the game's frames' spot
local pf = CreateFrame("Frame", "PartyFrame", UIParent)
pf:SetSize(120, 200)
pf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 140, -220)
pf:Show()
local x, y = CC:TestFramesSpot("party")
check("look-alikes: at the game's party frames' spot", math.abs(x - 140) < 1 and math.abs(y - 220) < 1, x .. "," .. y)
local function Near(a, b) return math.abs(a - b) < 0.01 end
local function TopLeftIs(f, g)
	local a, b = STUB_RECT(f), STUB_RECT(g)
	return a ~= nil and b ~= nil and Near(a[1], b[1]) and Near(a[4], b[4])
end
local function Point(f, i) return { f:GetPoint(i or 1) } end
-- a frame without systemInfo (a client without Edit Mode): the frame's own live point, copied
pf:ClearAllPoints()
pf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 600, 330)   -- the lower half of the screen
pf:Hide()
CC:StartTestMode("party")
frames = CC.testFrames
local pt = Point(frames)
check("placed: no systemInfo: PartyFrame's own live point, hidden as it is", frames:IsShown() and frames.style == "party"
	and frames.placedBy == "live" and frames.pinnedTo == pf and frames:GetNumPoints() == 1 and pt[1] == "BOTTOMLEFT"
	and pt[2] == UIParent and pt[3] == "BOTTOMLEFT" and pt[4] == 600 and pt[5] == 330, frames.placedBy)
check("  its bottom left on PartyFrame's, sized as the game's four (not PartyFrame's own leftover size)",
	Near(STUB_RECT(frames)[1], STUB_RECT(pf)[1]) and Near(STUB_RECT(frames)[2], STUB_RECT(pf)[2]) and frames:GetHeight() == 244)
check("  clamped to the screen", frames:IsClampedToScreen())
pf:ClearAllPoints()
pf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 400, -100)   -- moved: they follow at the next step
CC.TestModeStep()
check("  PartyFrame moved: the look-alikes follow", TopLeftIs(frames, pf) and frames.placedBy == "live")
pf:SetScale(1.5)   -- Edit Mode's Frame Size
CC.TestModeStep()
check("  the party frames' Frame Size scales the look-alikes, still on its spot", math.abs(frames:GetScale() - 1.5) < 0.01
	and TopLeftIs(frames, pf), frames:GetScale())
pf:SetScale(1)
CC.TestModeStep()
check("  back to 1", math.abs(frames:GetScale() - 1) < 0.01)
-- Edit Mode out of its default spot: its saved anchor wins over the live point (the owner's layout, 27 Nov:
-- party TOPLEFT to UIParent's TOPLEFT at 439, -486)
local partyDefault = false
pf.systemInfo = { anchorInfo = { point = "TOPLEFT", relativeTo = "UIParent", relativePoint = "TOPLEFT", offsetX = 439, offsetY = -486 } }
pf.IsInDefaultPosition = function() return partyDefault end
pf:ClearAllPoints()
pf:SetPoint("CENTER", UIParent, "CENTER", 0, 0)   -- not where Edit Mode keeps it
CC.TestModeStep()
x, y = CC:TestFramesSpot("party")
pt = Point(frames)
check("saved: PartyFrame out of its default spot: Edit Mode's anchor, not the live point", frames.placedBy == "saved"
	and pt[1] == "TOPLEFT" and pt[2] == UIParent and pt[3] == "TOPLEFT" and Near(x, 439) and Near(y, 486), x .. "," .. y)
pf.systemInfo.anchorInfo.offsetY = -200   -- the stub's screen is 768 tall: clear of the clamp at Frame Size 125
pf:SetScale(1.25)
CC.TestModeStep()
x, y = CC:TestFramesSpot("party")
check("  offsets divided by the frame's scale (ApplySystemAnchor): the same spot at Frame Size 125",
	frames.placedBy == "saved" and math.abs(frames:GetScale() - 1.25) < 0.01 and Near(x, 439) and Near(y, 200), x .. "," .. y)
pf:SetScale(1)
pf.systemInfo.anchorInfo.offsetY = -486
partyDefault = true
CC.TestModeStep()
check("  in its default spot: the live point again", frames.placedBy == "live" and Point(frames)[1] == "CENTER")
pf.systemInfo.anchorInfo.relativeTo = "NoSuchFrame"
partyDefault = false
CC.TestModeStep()
check("  a saved anchor that can't be read: the live point", frames.placedBy == "live")
pf.systemInfo.anchorInfo.relativeTo = "UIParent"
CC.TestModeStep()
check("  read again", frames.placedBy == "saved")

-- raid-style party frames: CompactPartyFrame is laid out inside PartyFrame, which Edit Mode moves
local RAID_STYLE = true
local S = Enum.EditModeUnitFrameSetting
local SETTINGS = { [4] = { [S.FrameWidth] = 90, [S.FrameHeight] = 40 }, [5] = { [S.FrameWidth] = 98, [S.FrameHeight] = 44 } }
emf.UseRaidStylePartyFrames = function() return RAID_STYLE end
emf.GetSettingValue = function(_, sys, idx, setting) return sys == 3 and SETTINGS[idx] and SETTINGS[idx][setting] or nil end
local cpf = CreateFrame("Frame", "CompactPartyFrame", pf)
cpf:SetSize(72, 199)
cpf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 700, -500)
cpf:Hide()
CC.TestModeStep()
local function Shown(list) local n = 0; for _, f in ipairs(list) do if f:IsShown() then n = n + 1 end end; return n end
local function RaidNames(n)
	local out = {}
	for i = 1, n do out[i] = frames.raid[i].name:GetText() end
	return table.concat(out, ",")
end
x, y = CC:TestFramesSpot("party")
check("compact: raid-style party frames on: PartyFrame's saved anchor", frames:IsShown() and frames.style == "compact"
	and frames.pinnedTo == pf and frames.placedBy == "saved" and Near(x, 439) and Near(y, 486), x .. "," .. y)
local g1 = frames.groups[1]
check("  the player and the four with the raid look in one column, Edit Mode's party size, under the Party title",
	Shown(frames.raid) == 5 and Shown(frames.party) == 0 and frames.raid[1]:GetWidth() == 90 and frames.raid[1]:GetHeight() == 40
	and Near(Top(frames) - Top(frames.raid[1]), 14) and Near(Top(frames.raid[1]) - Top(frames.raid[2]), 40)
	and g1:IsShown() and g1.title:GetText() == "Party", Shown(frames.raid) .. " " .. frames.raid[1]:GetWidth())
check("  2 in from PartyFrame's left, its paddings round it (2, 2, 2 under)", Near(STUB_RECT(frames.raid[1])[1] - STUB_RECT(frames)[1], 2)
	and frames:GetWidth() == 94 and frames:GetHeight() == 216, frames:GetWidth() .. "x" .. frames:GetHeight())
check("  the player first (Sort by Group)", RaidNames(5) == CC:ShortName(me) .. ",Brakka,Lunastra,Brightmane,Torvald", RaidNames(5))
SETTINGS[4][S.SortPlayersBy] = Enum.SortPlayersBy.Role
CC.TestModeStep()
check("  Sort by Role: tank, healers by name, then damage", RaidNames(5):find("^Brakka,") ~= nil
	and RaidNames(5):find(",Torvald$") ~= nil, RaidNames(5))
SETTINGS[4][S.SortPlayersBy] = nil
SETTINGS[4][S.UseHorizontalGroups] = 1
CC.TestModeStep()
check("  Horizontal Groups: one row under the title", Near(Top(frames.raid[1]), Top(frames.raid[5]))
	and Near(STUB_RECT(frames.raid[2])[1] - STUB_RECT(frames.raid[1])[1], 90) and frames:GetWidth() == 454
	and frames:GetHeight() == 56, frames:GetWidth() .. "x" .. frames:GetHeight())
SETTINGS[4][S.UseHorizontalGroups] = nil
pf.systemInfo, pf.IsInDefaultPosition = nil, nil
CC.TestModeStep()
pt = Point(frames)
check("  no systemInfo: CompactPartyFrame's own live point, no paddings", frames.pinnedTo == cpf and frames.placedBy == "live"
	and pt[1] == "TOPLEFT" and pt[4] == 700 and pt[5] == -500 and frames:GetWidth() == 90 and frames:GetHeight() == 214,
	frames:GetWidth() .. "x" .. frames:GetHeight())
CompactPartyFrame = nil
CC.TestModeStep()
check("  raid-style on but no CompactPartyFrame: the fallback spot", frames.pinnedTo == nil and frames.placedBy == "spot"
	and frames:GetPoint(1) == "TOPLEFT" and select(2, frames:GetPoint(1)) == UIParent)
RAID_STYLE = false
CC.TestModeStep()
check("compact off: back on PartyFrame, the party look", frames.style == "party" and frames.pinnedTo == pf and frames.party[1]:IsShown()
	and not frames.groups[1]:IsShown())

-- raid: CompactRaidFrameContainer. The owner's layout: TOPRIGHT to UIParent's TOPRIGHT at -897, -302. Solo its own
-- rect is left over (a huge height, anchored CENTER): the saved anchor wins, the look-alikes grow to the left.
local crc = CreateFrame("Frame", "CompactRaidFrameContainer", UIParent)
crc:SetSize(300, 2000)
crc:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
crc:Hide()
crc.systemInfo = { anchorInfo = { point = "TOPRIGHT", relativeTo = "UIParent", relativePoint = "TOPRIGHT", offsetX = -897, offsetY = -302 } }
crc.IsInDefaultPosition = function() return false end
CC:StartTestMode("raid")
local function RightTop(f)
	local r = STUB_RECT(f)
	local e = UIParent:GetEffectiveScale()
	return r[3] / e, UIParent:GetHeight() - r[4] / e
end
local rr, rt = RightTop(frames)
check("raid: the saved anchor: the right edge 897 in from the screen's, 302 down", frames:IsShown() and frames.style == "raid"
	and frames.pinnedTo == crc and frames.placedBy == "saved" and Near(UIParent:GetWidth() - rr, 897) and Near(rt, 302),
	string.format("%.1f,%.1f", UIParent:GetWidth() - rr, rt))
check("  Edit Mode's raid frame size (98 x 44); no Groups setting read: one flow, columns of 5, touching",
	frames.raid[1]:GetWidth() == 98 and frames.raid[1]:GetHeight() == 44 and frames:GetWidth() == 392 and frames:GetHeight() == 220
	and TopLeftIs(frames.raid[1], frames) and not frames.groups[1]:IsShown(), frames:GetWidth() .. "x" .. frames:GetHeight())
-- the Groups setting (EditModeManager.lua UpdateRaidContainerFlow)
local G = Enum.RaidGroupDisplayType
SETTINGS[5][S.RaidGroupDisplayType] = G.SeparateGroupsVertical
CC.TestModeStep()
rr, rt = RightTop(frames)
check("separate vertical: each group a column of 5 under its Group N title, side by side",
	frames.groups[1]:IsShown() and frames.groups[4]:IsShown() and frames.groups[1].title:GetText() == "Group 1"
	and frames.groups[4].title:GetText() == "Group 4" and Near(Top(frames) - Top(frames.raid[1]), 14)
	and Near(STUB_RECT(frames.raid[6])[1] - STUB_RECT(frames.raid[1])[1], 98) and frames:GetWidth() == 392
	and frames:GetHeight() == 234 and Near(UIParent:GetWidth() - rr, 897), frames:GetWidth() .. "x" .. frames:GetHeight())
check("  the raid's order in its groups", RaidNames(6) == "Brakka,Lunastra," .. CC:ShortName(me) .. ",Brightmane,Torvald,Thalric",
	RaidNames(6))
SETTINGS[5][S.DisplayBorder] = 1
CC.TestModeStep()
local b1 = frames.groups[1].border
check("  Display Border: each group 8 wider and 2 taller, the member 4 in, the border round its 5",
	frames:GetWidth() == 424 and frames:GetHeight() == 236 and Near(STUB_RECT(frames.raid[1])[1] - STUB_RECT(frames)[1], 4)
	and b1:IsShown() and b1.tex.__atlas == "options_frame_child"
	and Near(STUB_RECT(b1)[1], STUB_RECT(frames.raid[1])[1] - 2) and Near(STUB_RECT(b1)[2], STUB_RECT(frames.raid[5])[2] - 3),
	frames:GetWidth() .. "x" .. frames:GetHeight())
check("  Display Border: the power bar 2 under the health", select(5, frames.raid[1].power:GetPoint(1)) == -2)
SETTINGS[5][S.DisplayBorder] = nil
SETTINGS[5][S.RaidGroupDisplayType] = G.SeparateGroupsHorizontal
CC.TestModeStep()
check("separate horizontal: each group a row under its title, stacked", frames.groups[2]:IsShown()
	and Near(Top(frames.raid[1]), Top(frames.raid[5])) and Near(Top(frames.raid[1]) - Top(frames.raid[6]), 58)
	and frames:GetWidth() == 490 and frames:GetHeight() == 232, frames:GetWidth() .. "x" .. frames:GetHeight())
SETTINGS[5][S.RaidGroupDisplayType] = G.CombineGroupsHorizontal
SETTINGS[5][S.RowSize] = 10
CC.TestModeStep()
check("combine horizontal: rows of Row Size (10), no titles", not frames.groups[1]:IsShown() and frames:GetWidth() == 980
	and frames:GetHeight() == 88 and Near(Top(frames.raid[1]), Top(frames.raid[10])), frames:GetWidth() .. "x" .. frames:GetHeight())
SETTINGS[5][S.RaidGroupDisplayType] = G.CombineGroupsVertical
SETTINGS[5][S.RowSize] = nil
SETTINGS[5][S.SortPlayersBy] = Enum.SortPlayersBy.Role
CC.TestModeStep()
check("combine vertical, Sort by Role: tanks first, then healers", RaidNames(3) == "Brakka,Thalric,Fenwyn", RaidNames(3))
SETTINGS[5][S.SortPlayersBy] = nil
-- the unit frame's own settings
local r1 = frames.raid[1]
if FLAVOR == "era" then
	check("role icon: none on Era (no ...-Micro-GroupFinder atlas)", not r1.role:IsShown() and r1.role:GetWidth() == 1)
else
	check("role icon: the tank's, 17 at 3, -2, the name beside it", r1.role:IsShown()
		and r1.role.__atlas == "UI-LFG-RoleIcon-Tank-Micro-GroupFinder" and r1.role:GetWidth() == 17
		and select(2, r1.name:GetPoint(1)) == r1.role)
end
SETTINGS[5][S.AuraOrganizationType] = Enum.RaidAuraOrganizationType.BuffsRightDebuffsLeft
CC.TestModeStep()
check("Aura Organization (buffs right): the role icon top right, the name centered", r1.role:GetPoint(1) == "TOPRIGHT")
SETTINGS[5][S.AuraOrganizationType] = nil
check("power bars: shown by default", r1.power:IsShown() and r1.showPower == true)
STUB_CVARS.raidFramesDisplayPowerBars = "0"
CC.TestModeStep()
check("power bars: Display Power Bars off, none; the health to the bottom", not r1.power:IsShown()
	and select(5, r1.health:GetPoint(2)) == 1)
STUB_CVARS.raidFramesDisplayPowerBars = "1"
STUB_CVARS.raidFramesDisplayOnlyHealerPowerBars = "1"
CC.TestModeStep()
local healerShown, othersShown = false, false
for i, p in ipairs(frames.order) do
	if p.role == "HEALER" and frames.raid[i].power:IsShown() then healerShown = true end
	if p.role ~= "HEALER" and frames.raid[i].power:IsShown() then othersShown = true end
end
check("power bars: healers only", healerShown and not othersShown)
STUB_CVARS.raidFramesDisplayPowerBars, STUB_CVARS.raidFramesDisplayOnlyHealerPowerBars = nil, nil
check("class colors: by default", r1.health.__barColor[1] == CC.ClassColors.WARRIOR[1])
STUB_CVARS.raidFramesDisplayClassColor = "0"
STUB_CVARS.raidFramesHealthBarColor = "ff336699"
CC.TestModeStep()
check("class colors off: the health color set", Near(r1.health.__barColor[1], 0x33 / 255) and Near(r1.health.__barColor[3], 0x99 / 255))
STUB_CVARS.raidFramesHealthBarColor = nil
CC.TestModeStep()
check("class colors off, no color set: green", r1.health.__barColor[1] == 0 and r1.health.__barColor[2] == 1)
STUB_CVARS.raidFramesDisplayClassColor = nil
SETTINGS[5] = { [S.FrameWidth] = 50, [S.FrameHeight] = 20 }   -- below the game's least: the game's 72 x 36
CC.TestModeStep()
check("  a size below 72 x 36 reads as 72 x 36", frames.raid[1]:GetWidth() == 72 and frames.raid[1]:GetHeight() == 36)
emf.GetSettingValue = function() error("hidden value") end
CC.TestModeStep()
check("  a setting that errors on read: 72 x 36, no error", frames.raid[1]:GetWidth() == 72 and #ERRORS == 0)
crc.IsInDefaultPosition = function() error("hidden value") end
CC.TestModeStep()
check("  a default-spot read that errors: the live point, no error", frames.placedBy == "live" and #ERRORS == 0)
emf.GetSettingValue, emf.UseRaidStylePartyFrames = nil, nil
-- the fallback: no game frame of the kind
CompactRaidFrameContainer = nil
CC.TestModeStep()
local fx, fy = STUB_RECT(frames)[1], UIParent:GetHeight() - STUB_RECT(frames)[4]
check("fallback: no CompactRaidFrameContainer: the default spot", frames.pinnedTo == nil and frames.placedBy == "spot"
	and math.abs(fx - 30) < 0.01 and math.abs(fy - 160) < 0.01, fx .. "," .. fy)
CC:StopTestMode()
check("stop: the look-alikes let go of the game's frame", frames:GetNumPoints() == 0 and frames.pinnedTo == nil)
PartyFrame = nil
local rx, ry = CC:TestFramesSpot("raid")
check("look-alikes: the default spot without the game's frames", rx == 30 and ry == 160, rx .. "," .. ry)

---------------------------------------------------------------- the game's own party / raid frames with real people
-- the look-alikes draw only while the game shows none of its own party or raid frames with real people in them
local function GameFrame(name, parent)
	local f = CreateFrame("Frame", name, parent or UIParent)
	f:SetSize(120, 40)
	f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 140, -220)
	f:Show()
	return f
end
local groupBefore = GROUP
GROUP = {}   -- solo
local partyF = GameFrame("PartyFrame")
-- Blizzard_UnitFrame Shared/PartyFrame.lua: the pool's member frames, parent keys MemberFrame1..4, hidden until shown
for i = 1, 4 do
	partyF["MemberFrame" .. i] = GameFrame(nil, partyF)
	partyF["MemberFrame" .. i]:Hide()
end
CC:StartTestMode("party")
frames = CC.testFrames
check("game frames: solo, the look-alikes draw", frames:IsShown() and frames.hiddenBy == nil)
partyF.MemberFrame1:Show()
CC.TestModeStep()
check("game frames: solo, a shown member frame is Edit Mode's sample, not a person: they still draw", frames:IsShown())
GROUP = { { unit = "party1", name = "Gerra", realm = "Realm", class = "WARRIOR", guid = "Player-1-00000001" },
	{ unit = "party2", name = "Ilsa", realm = "Realm", class = "PRIEST", guid = "Player-1-00000002" } }
CC.TestModeStep()
check("game frames: in a party, the game's party frames shown: no look-alikes", not frames:IsShown() and frames.hiddenBy == "game")
partyF.MemberFrame1:Hide()
CC.TestModeStep()
check("game frames: the player's party frames hidden: the look-alikes draw", frames:IsShown() and frames.hiddenBy == nil)
local compactP = GameFrame("CompactPartyFrame")
CC.TestModeStep()
check("game frames: raid-style party frames (CompactPartyFrame) shown: no look-alikes", not frames:IsShown() and frames.hiddenBy == "game")
compactP:Hide()
CC:StartTestMode("raid")
check("game frames: Raid picked, nothing of the game's shown: the raid look-alikes draw", frames:IsShown() and frames.kind == "raid")
STUB_IN_RAID = true
local container = GameFrame("CompactRaidFrameContainer")
CC.TestModeStep()
check("game frames: in a raid, the game's raid frames shown: no look-alikes", not frames:IsShown() and frames.hiddenBy == "game")
container:Hide()
CC.TestModeStep()
check("  hidden by the player: they draw", frames:IsShown())
partyF.MemberFrame2:Show()
partyF.MemberFrame2.IsVisible = function() error("hidden value") end
CC.TestModeStep()
check("game frames: a frame that errors on read is no error (drawn)", frames:IsShown() and #ERRORS == 0)
partyF.MemberFrame2.IsVisible = nil
GROUP, STUB_IN_RAID = groupBefore, false
CC:StopTestMode()
PartyFrame, CompactPartyFrame, CompactRaidFrameContainer = nil, nil, nil

---------------------------------------------------------------- a client without Edit Mode
EditModeManagerFrame = nil
CC:StartTestMode()
check("no Edit Mode: the strip has no Edit Mode button", not CC.testStrip.edit:IsShown())
check("no Edit Mode: its button does nothing", CC:ToggleTestEditMode() == false)
check("no Edit Mode: the look-alikes show", CC.testFrames:IsShown())
CC:StopTestMode()

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT testmode %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
