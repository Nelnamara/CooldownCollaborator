-- The one panel (Panel.lua, raid lead view lane A) for one TOC: every window in the panel on the left edge,
-- their own title bars, backdrops and drags gone while it holds them; folding sections and tabs, the folded
-- lines and the dead count; the parts per role (Leader and Everyone for a leader), a built part and the
-- note for one not built yet; width, left edge or loose, dragging the panel and docking it; pulling a part
-- out by its grip (drag or click), dropping it back near the panel, Put them all back; Separate putting
-- today's windows back as they were; /cdc panel, /cdc separate, /cdc join; the close button, putting it
-- away and the edge tab; when it shows (group, showWindows, solo); and combat: the height held, the gear
-- waiting, and the main panel (holding a secure Cast button) never reparented, moved, sized, shown or
-- hidden until PLAYER_REGEN_ENABLED.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/onepanel.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")

local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[onepanel %s %s]", HARNESS_TOCFILE, FLAVOR))

LoadTOC(HARNESS_TOCFILE)
for id, d in pairs(CC.SpellData) do SPELLINFO[id] = { d.name, d.icon } end
-- the host on its own: the other lanes' parts (board.lua, timeline.lua, boss.lua test those) are left out
for _, k in ipairs({ "boss", "lead", "check", "timeline" }) do CC.PART_BUILDERS[k] = nil end
Login()
CC.db.tourDone = true
check("loads: no Lua errors", #ERRORS == 0, ERRORS[1])

local db = CC.db
local p = CC.onePanel
local clip = p and p.clip
local function Plain(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function Printed(text)
	for _, line in ipairs(PRINTS) do
		if Plain(line):find(text, 1, true) then return true end
	end
	return false
end
local function Group(n)
	GROUP = {}
	STUB_IN_RAID = n > 5
	for i = 1, n - 1 do
		GROUP[i] = { unit = (STUB_IN_RAID and "raid" or "party") .. i, name = "M" .. i, realm = "Realm", class = "PRIEST",
			guid = string.format("Player-1-5%05d", i) }
	end
	FireEvent("GROUP_ROSTER_UPDATE")
	RunTimers()
end
local function Layout()
	CC:RefreshOnePanel(true)
	RunTimers()
end
local function Rect(f) return STUB_RECT(f) end

---------------------------------------------------------------- the panel holds every window
check("style: a new install starts with the one panel", db.panel.mode == "panel" and CC:OnePanelMode())
-- walk 24 Nov: tabs are the starting style, and a save from before moves to tabs once
check("style: a new install starts in tabs", db.panel.tabs == true and db.panel.tabsFirst == true)
db.panel.tabs = false   -- this harness walks the folding sections first, then the tabs
check("panel: built, hidden while solo", p ~= nil and not p:IsShown())
local held = 0
for _, w in ipairs(CC.WINDOWS) do
	if CC.hostedBy[w.key] == clip and CC[w.frame]:GetParent() == clip then held = held + 1 end
end
check("panel: holds all seven windows", held == #CC.WINDOWS, held)
check("panel: a held window's title bar and close button are hidden", not CC.titleText:IsShown()
	and not CC.frame.closeBtn:IsShown() and not CC.deadFrame.closeButton:IsShown())
check("panel: a held window's backdrop is off", CC.frame:GetBackdrop() == nil and CC.essentialsFrame:GetBackdrop() == nil
	and not CC.frame.cdcLook.fill.pieces.TL:IsShown() and not CC.frame.cdcLook.edge.pieces.C:IsShown()
	and CC.frame.__backdrop == nil and CC.essentialsFrame.__backdrop == nil)
check("panel: a held window doesn't drag", (function()
	local before = CC.frame.__anchors and CC.frame.__anchors[1]
	CC:StartWindowDrag("main")
	return CC.windowDrag == nil and not MOVING[CC.frame] and (CC.frame.__anchors and CC.frame.__anchors[1]) == before
end)())

Group(5)
check("group: the panel shows", p:IsShown())
local r = Rect(p)
check("group: docked on the left edge, 30% down", r and math.abs(r[1]) < 0.5 and math.abs((SCREEN_H - r[4]) - math.floor(SCREEN_H * 0.3)) < 1.5,
	r and string.format("%.0f,%.0f", r[1], SCREEN_H - r[4]))
check("group: normal width (320 inside)", math.abs(p:GetWidth() - 330) < 0.5, p:GetWidth())
check("group: the title says Collaborator and how many run it", p.title:GetText() == "Collaborator"
	and p.runs:GetText() == CC:RunsCountText() and p.runs:GetText() ~= "", p.runs:GetText())

---------------------------------------------------------------- folding sections
local heads = p.heads
check("fold: leader by default (the stub leads): Leader and Everyone labels", p.groups.lead:IsShown() and p.groups.all:IsShown())
check("fold: the leader's parts are listed", heads.lead and heads.lead:IsShown() and heads.check and heads.check:IsShown())
check("fold: a part with no builder says it isn't built yet", CC.panelNotes.check and CC.panelNotes.check:IsShown()
	and CC.panelNotes.check.text:GetText() == "Not built yet.")
-- walk 24 Nov: every part sits straight on the panel's inside (no part hangs from another), placed under the one above
local function Under(f, above, chromeH)
	local fr, ar = STUB_RECT(f), STUB_RECT(above)
	return fr and ar and math.abs((fr[4] - (chromeH or 0) * f:GetScale()) - (ar[2] - 2)) <= 1, fr and ar and (fr[4] - ar[2])
end
check("fold: the main panel is open, on the panel's inside", CC.frame:IsShown() and CC.frame:GetParent() == clip
	and CC.frame.__anchors[1][2] == clip, CC.frame.__anchors[1] and tostring(CC.frame.__anchors[1][2]))
check("fold: its title band is hidden just under the header", Under(CC.frame, heads.main, CC.frame.ccChromeH))
check("fold: Essentials starts folded, with its line", not CC.essentialsFrame:IsShown() and heads.essentials:IsShown()
	and heads.essentials.sum:GetText() ~= "", heads.essentials.sum:GetText())
check("fold: the dead list is in the set, folded, saying nobody", heads.dead:IsShown() and heads.dead.sum:GetText() == "nobody"
	and not heads.dead.badge:IsShown())
check("fold: lanes are not in the leader's set", not (heads.lanes and heads.lanes:IsShown()))
local sum = heads.main.sum:GetText()
heads.main:GetScript("OnClick")(heads.main)
RunTimers()
check("fold: a click folds it, saved as false", db.panel.open.main == false and not CC.frame:IsShown()
	and heads.main.sum:GetText() ~= "", heads.main.sum:GetText())
heads.main:GetScript("OnClick")(heads.main)
heads.essentials:GetScript("OnClick")(heads.essentials)
RunTimers()
check("fold: Essentials unfolds, placed under its header", db.panel.open.essentials == true and CC.essentialsFrame:IsShown()
	and CC.essentialsFrame.__anchors[1][2] == clip and Under(CC.essentialsFrame, heads.essentials, CC.essentialsFrame.ccChromeH)
	and heads.essentials.sum:GetText() == "")
local ef = CC.essentialsFrame
local er = STUB_RECT(ef)
check("fold: the header under it sits under Essentials' frame", heads.main.__anchors[1][2] == clip
	and math.abs(STUB_RECT(heads.main)[4] - (er[2] - 2)) <= 1, STUB_RECT(heads.main)[4] - er[2])
check("fold: the panel is as tall as its contents", math.abs(p:GetHeight() - (26 + math.min(CC.panelContentH, math.floor(SCREEN_H * 0.62) - 31) + 5)) < 1.5,
	string.format("%.1f for %.1f", p:GetHeight(), CC.panelContentH))

---------------------------------------------------------------- the dead list
GROUP[2].dead = true
CC.inEncounter = true
CC:RefreshDeadList()
CC.inEncounter = false
RunTimers()
Layout()
check("dead: a death in a fight unfolds the dead list", db.panel.open.dead == true and CC.deadFrame:IsShown()
	and CC.deadFrame:GetParent() == clip)
check("dead: its header counts the dead", heads.dead.badge:IsShown() and heads.dead.badge.text:GetText() == "1")
GROUP[2].dead = false
CC:RefreshDeadList()
Layout()
check("dead: nobody dead: a one-line note, the frame hidden", CC.panelNotes.dead and CC.panelNotes.dead:IsShown()
	and CC.panelNotes.dead.text:GetText() == "Nobody is dead." and not CC.deadFrame:IsShown())

---------------------------------------------------------------- parts per role
STUB_IS_LEADER = false
Layout()
check("role: a member has no leader parts and no group labels", not heads.lead:IsShown() and not heads.check:IsShown()
	and not p.groups.lead:IsShown() and not p.groups.all:IsShown())
check("role: a member's set has the externals strip", heads.externals and heads.externals:IsShown())
CC:SetPanelPartOn("lanes", true)
check("role: switched on, it goes in this role's set", db.panel.sets.member.lanes == true and heads.lanes:IsShown())
CC:SetPanelPartOn("externals", false)
check("role: switched off, saved as false", db.panel.sets.member.externals == false and not heads.externals:IsShown())
CC:ResetPanelSet()
check("role: back to the set", db.panel.sets.member == nil and heads.externals:IsShown() and not heads.lanes:IsShown())
STUB_IN_RAID, STUB_IS_ASSIST = true, true
Layout()
check("role: a raid assist is a leader", CC:PanelRole() == "lead" and heads.lead:IsShown())
STUB_IN_RAID, STUB_IS_ASSIST, STUB_IS_LEADER = false, false, true
Layout()

---------------------------------------------------------------- a built part
local refreshed
CC.PART_BUILDERS.timeline = function(parent)
	local f = CreateFrame("Frame", nil, parent)
	function f:Refresh(width) refreshed = width; return 40 end
	function f:Summary() return "on time" end
	function f:Badge() return 2 end
	return f
end
CC.panelNotes.timeline:Hide()
Layout()
local tl = CC.panelBuilt.timeline
check("built: the builder's part sits in the panel, at the panel's width", tl and tl:GetParent() == clip and tl:IsShown()
	and refreshed == 320 and tl:GetHeight() == 40, refreshed)
check("built: its badge on the header", heads.timeline.badge:IsShown() and heads.timeline.badge.text:GetText() == "2")
heads.timeline:GetScript("OnClick")(heads.timeline)
RunTimers()
check("built: folded, its own line", heads.timeline.sum:GetText() == "on time" and not tl:IsShown())
heads.timeline:GetScript("OnClick")(heads.timeline)
RunTimers()

---------------------------------------------------------------- width and where it sits
CC:SetPanelWidth("wide")
check("width: wide", math.abs(p:GetWidth() - 394) < 0.5 and refreshed == 384, p:GetWidth())
CC:SetPanelWidth("narrow")
check("width: narrow scales a wider window to fit", math.abs(p:GetWidth() - 290) < 0.5
	and math.abs(CC.frame:GetScale() - 280 / CC.frame:GetWidth()) < 0.01, CC.frame:GetScale())
CC:SetPanelWidth("normal")
CC:SetPanelEdge("loose")
r = Rect(p)
check("edge: loose, off the edge", db.panel.edge == "loose" and r[1] > 20 and db.panel.x == math.floor(r[1] + 0.5), r[1])
DragWidget(p, 200, -50)
r = Rect(p)
check("edge: dragged by its title, its place kept", db.panel.edge == "loose" and math.abs(r[1] - db.panel.x) < 1
	and math.abs((r[4] - SCREEN_H) - db.panel.y) < 1, string.format("%.0f %s", r[1], tostring(db.panel.x)))
DragWidget(p, -(r[1] - 6), 0)
r = Rect(p)
check("edge: dropped near the left edge, it docks", db.panel.edge == "left" and math.abs(r[1]) < 0.5, r[1])

---------------------------------------------------------------- tabs
CC:SetPanelTabs(true)
local tabs = p.tabs
check("tabs: a strip of tabs, one part showing", p.strip:IsShown() and tabs.main and tabs.main:IsShown()
	and not heads.main:IsShown())
local cur = p.stripGrip.key
check("tabs: the first tab is chosen", cur == "lead", cur)
tabs.essentials:GetScript("OnClick")(tabs.essentials)
RunTimers()
check("tabs: a tab click shows that part only", db.panel.tab == "essentials" and CC.essentialsFrame:IsShown()
	and not CC.frame:IsShown() and p.stripGrip.key == "essentials")
check("tabs: drawn from the game's tab art, the chosen one active", tabs.essentials.on and not tabs.main.on
	and tabs.essentials.art[2]:GetTexture() == "Interface\\OptionsFrame\\UI-OptionsFrame-ActiveTab"
	and tabs.main.art[1]:GetTexture() == "Interface\\OptionsFrame\\UI-OptionsFrame-InActiveTab" and tabs.main:GetHeight() == 22)
-- walk 24 Nov: the strip's grip drags the tab shown out; the grip moves on to the next tab at once, and the drop
-- still reaches the part it pulled out (it stayed stuck to the cursor)
local sg = p.stripGrip
sg:GetScript("OnMouseDown")(sg)
sg:GetScript("OnDragStart")(sg)
RunTimers()
local lwE = CC.looseWindows.essentials
check("tabs: the strip's grip pulls the shown tab out, following the cursor", lwE ~= nil and lwE.dragging == true
	and sg.key ~= "essentials", sg.key)
sg:GetScript("OnDragStop")(sg)
check("  and its drop lets go of that part, though the grip now names another tab", lwE.dragging == nil
	and lwE:GetScript("OnUpdate") == nil)
CC:PutAllPartsBack()
RunTimers()
-- and a pulled-out part whose drag-stop never comes lets go once the mouse button is up
CC:PullPanelPart("essentials", true)
local lwE2 = CC.looseWindows.essentials
STUB_MOUSE_UP = true
lwE2:GetScript("OnUpdate")(lwE2)
STUB_MOUSE_UP = nil
check("tabs: with the mouse button up, a following part lets go by itself", lwE2.dragging == nil
	and lwE2:GetScript("OnUpdate") == nil)
CC:PutAllPartsBack()
RunTimers()
CC:SetPanelTabs(false)
CC:SetLook("headers", "bar")
check("looks: headers on a bar: the game's header strip behind each folding header", heads.main.cdcHeadBar
	and heads.main.cdcHeadBar:IsShown() and heads.main.cdcHeadBar:GetTexture() == CC.LOOK_HEADER_BAR)
CC:SetLook("headers", "gold")
check("looks: gold text: no bar", not heads.main.cdcHeadBar:IsShown())
CC:SetLook("style", "round")
check("looks: the panel takes a new frame style at once", p.__backdrop == nil and p.cdcLook.fill.pieces.C:IsShown())
CC:SetLook("style", "dialog")
check("looks: and back to the game's dialog", p.__backdrop and p.__backdrop.edgeFile == "Interface\\DialogFrame\\UI-DialogBox-Border")
check("tabs: back to folding sections", not p.strip:IsShown() and heads.main:IsShown() and CC.frame:IsShown())

---------------------------------------------------------------- pulling parts out
local grip = heads.essentials.grip
DragWidget(grip, 420, -30)
local lw = CC.looseWindows.essentials
check("pull: dragged out by its grip it is its own window", lw and lw:IsShown() and CC.essentialsFrame:GetParent() == lw.body
	and CC.hostedBy.essentials == lw.body and not heads.essentials:IsShown())
check("pull: its place is saved", type(db.panel.loose.essentials) == "table" and db.panel.loose.essentials[1] > 300,
	db.panel.loose.essentials and db.panel.loose.essentials[1])
check("pull: its title, the put-back button", lw.title:GetText() == "Essentials bar" and lw.back:IsShown())
check("pull: the window is its contents' size", math.abs(lw:GetWidth() - (CC.essentialsFrame:GetWidth() + 10)) < 0.5)
local pr, lr = Rect(p), Rect(lw)
DragWidget(lw, (pr[3] + 6) - lr[1], 0)
check("pull: dropped near the panel it goes back", CC.looseWindows.essentials == nil and db.panel.loose.essentials == nil
	and CC.essentialsFrame:GetParent() == clip and heads.essentials:IsShown() and not lw:IsShown())
heads.dead.grip:GetScript("OnMouseDown")(heads.dead.grip)
heads.dead.grip:GetScript("OnClick")(heads.dead.grip)
lw = CC.looseWindows.dead
pr = Rect(p)
lr = lw and Rect(lw)
check("pull: a click pops it out beside the panel", lw and lw:IsShown() and lr and lr[1] >= pr[3] and lr[1] - pr[3] < 20,
	lr and string.format("%.0f vs %.0f", lr[1], pr[3]))
check("pull: the dead list's note goes with it", CC.panelNotes.dead:GetParent() == lw.body and CC.panelNotes.dead:IsShown())
heads.main.grip:GetScript("OnMouseDown")(heads.main.grip)
heads.main.grip:GetScript("OnClick")(heads.main.grip)
check("pull: two loose", CC.looseWindows.main ~= nil and CC.frame:GetParent() == CC.looseWindows.main.body)
-- the glow while a held part is near
local mainLoose = CC.looseWindows.main
mainLoose:GetScript("OnDragStart")(mainLoose)
pr, lr = Rect(p), Rect(mainLoose)
MoveCursor((pr[3] + 4) - lr[1], 0)
mainLoose:GetScript("OnUpdate")(mainLoose)
check("pull: the panel glows while it would take it back", p.glow:IsShown())
MoveCursor(300, 0)
mainLoose:GetScript("OnUpdate")(mainLoose)
check("pull: and stops glowing when it wouldn't", not p.glow:IsShown())
mainLoose:GetScript("OnDragStop")(mainLoose)
check("pull: let go away from it, it stays out", CC.looseWindows.main ~= nil)
PRINTS = {}
SlashCmdList["COOLDOWNCOLLABORATOR"]("join")
check("/cdc join: every loose part back", next(CC.looseWindows) == nil and next(db.panel.loose) == nil
	and CC.frame:GetParent() == clip and Printed("2 parts are back in the panel."))
CC.looseWindows.boss = nil
CC:PullPanelPart("lanes", false)
check("pull: a part not shown for this role still comes out", CC.looseWindows.lanes ~= nil)
CC:PutAllPartsBack()

-- loose parts come back after a /reload (a save with a loose part)
db.panel.loose.burst = { 500, -300 }
CC:ApplyPanelMode()
check("pull: a saved loose part opens where it was", CC.looseWindows.burst ~= nil
	and math.abs(Rect(CC.looseWindows.burst)[1] - 500) < 0.5)
CC:PutAllPartsBack()

---------------------------------------------------------------- Separate
local blockX = db.blockX
PRINTS = {}
SlashCmdList["COOLDOWNCOLLABORATOR"]("separate")
check("separate: /cdc separate switches", db.panel.mode == "separate" and not p:IsShown() and Printed("Separate windows"))
check("separate: every window is its own again", CC.frame:GetParent() == UIParent and CC.deadFrame:GetParent() == UIParent
	and next(CC.hostedBy) == nil)
check("separate: title bars, close buttons and backdrops are back", CC.titleText:IsShown() and CC.frame.closeBtn:IsShown()
	and CC.deadFrame.closeButton:IsShown() and CC.frame:GetBackdrop() == CC.ROUND_LOOK and CC.essentialsFrame:GetBackdrop() == CC.ROUND_LOOK
	and CC.frame.__backdrop and CC.frame.__backdrop.edgeFile == "Interface\\DialogFrame\\UI-DialogBox-Border"
	and CC.essentialsFrame.__backdrop and not CC.frame.cdcLook.fill.pieces.TL:IsShown())
check("separate: the joined block is where it was", db.blockX == blockX and CC.essentialsFrame.__anchors[1][2] == UIParent
	and CC.frame.__anchors[1][2] == CC.essentialsFrame, CC.frame.__anchors[1] and tostring(CC.frame.__anchors[1][2]))
check("separate: the main panel shows in the group as today", CC.frame:IsShown() and CC.essentialsFrame:IsShown())
check("separate: a built raid lead part gets its own window", CC.looseWindows.timeline and CC.looseWindows.timeline:IsShown()
	and not CC.looseWindows.timeline.back:IsShown() and tl:GetParent() == CC.looseWindows.timeline.body)
check("separate: windows drag again", (function()
	CC:StartWindowDrag("main")
	local ok = CC.windowDrag == "main"
	CC:StopWindowDrag("main")
	return ok
end)())
CC:TogglePanel()
check("separate: /cdc closes the main panel as before", not CC.frame:IsShown() and db.panelClosed)
CC:TogglePanel()
PRINTS = {}
SlashCmdList["COOLDOWNCOLLABORATOR"]("join")
check("separate: /cdc join says what to do", Printed("/cdc panel"))
SlashCmdList["COOLDOWNCOLLABORATOR"]("panel")
check("panel: /cdc panel puts them all back in", db.panel.mode == "panel" and p:IsShown() and CC.frame:GetParent() == clip
	and next(CC.looseWindows) == nil and not CC.titleText:IsShown())

---------------------------------------------------------------- close, put away, the edge tab
CC:TogglePanel()
check("close: /cdc closes the one panel", not p:IsShown() and db.panel.closed == true)
FireEvent("GROUP_ROSTER_UPDATE")
RunTimers()
check("close: it stays shut through a roster change", not p:IsShown())
CC:TogglePanel()
check("close: /cdc opens it again", p:IsShown() and db.panel.closed == false)
p.away:GetScript("OnClick")(p.away)
check("away: put away, the edge tab shows", not p:IsShown() and CC.panelEdgeTab:IsShown() and db.panel.away == true)
CC.panelEdgeTab:GetScript("OnClick")(CC.panelEdgeTab)
-- walk 24 Nov (pass 5): the tab stays while the panel is open, riding on its outer edge, and puts it away
local et0 = CC.panelEdgeTab
local function onRight()
	local pr, tr = STUB_RECT(p), STUB_RECT(et0)
	return pr and tr and math.abs(tr[1] - pr[3]) <= 2
end
check("away: the edge tab brings it back and stays, on the panel's outer edge",
	p:IsShown() and et0:IsShown() and db.panel.away == false and onRight())
et0:GetScript("OnClick")(et0)
check("away: the tab again puts it away, back on the screen's edge", not p:IsShown() and et0:IsShown()
	and db.panel.away == true and STUB_RECT(et0)[1] <= 1)
et0:GetScript("OnClick")(et0)
check("  and brings it back", p:IsShown() and db.panel.away == false and onRight())

---------------------------------------------------------------- when it shows
db.showWindows = "combat"
CC.panelForced = nil   -- opened by hand: that lasts until the next combat change, as today
Layout()
check("shows: only in combat, hidden out of it", not p:IsShown())
FireEvent("PLAYER_REGEN_DISABLED")
check("shows: in combat it shows", p:IsShown())
FireEvent("PLAYER_REGEN_ENABLED")
check("shows: and hides after", not p:IsShown())
db.showWindows = "always"
GROUP = {}
FireEvent("GROUP_ROSTER_UPDATE")
RunTimers()
check("shows: solo, hidden", not p:IsShown())
CC:TogglePanel()
check("shows: solo, /cdc opens it", p:IsShown())
-- walk 24 Nov: solo you are your own leader, so the leader parts can be seen and set up
check("solo: the role is lead, the leader parts show", CC:PanelRole() == "lead" and heads.lead:IsShown()
	and heads.check:IsShown() and p.groups.lead:IsShown())
CC:TogglePanelSettings()
check("solo: the gear offers the leader set and says why", CC.panelSettings:IsShown()
	and CC.panelSettings.reset:GetText() == "Back to the leader set"
	and CC.panelSettings.hint:GetText():find("your own leader", 1, true) ~= nil, CC.panelSettings.hint:GetText())
CC.panelSettings:Hide()
Group(5)

---------------------------------------------------------------- combat
local COMBAT = false
function InCombatLockdown() return COMBAT end
-- the main panel holds a secure frame (as WhisperCast's Cast button)
CC.asksButton = CreateFrame("Button", nil, CC.frame)
local calls = 0
local PROTECTED = { "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetParent", "SetScale", "SetSize", "SetWidth", "SetHeight" }
local function Watch(f)
	for _, m in ipairs(PROTECTED) do
		local orig = f[m]
		f[m] = function(self, ...)
			if COMBAT then calls = calls + 1 end
			return orig(self, ...)
		end
	end
end
Watch(p)
Layout()
local h0 = p:GetHeight()
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
calls = 0
-- the parts grow and fold in the fight
db.panel.open.essentials = true
db.panel.open.burst = true
Layout()
check("combat: the panel keeps its height", math.abs(p:GetHeight() - h0) < 0.01 and CC.panelHeld == h0)
check("combat: no protected call on the panel", calls == 0, calls)
local mainCalls = 0
local mainWatch = {}
for _, m in ipairs(PROTECTED) do
	local orig = CC.frame[m]
	mainWatch[m] = orig
	CC.frame[m] = function(self, ...)
		if COMBAT and m ~= "SetHeight" and m ~= "SetWidth" then mainCalls = mainCalls + 1 end
		return orig(self, ...)
	end
end
PRINTS = {}
heads.main:GetScript("OnClick")(heads.main)
RunTimers()
check("combat: folding the main panel waits", CC.frame:IsShown() and db.panel.open.main == false and mainCalls == 0
	and Printed("waits for the end of the fight"), mainCalls)
CC:PullPanelPart("main", false)
check("combat: pulling the main panel out waits", CC.looseWindows.main == nil and CC.frame:GetParent() == clip)
heads.dead.grip:GetScript("OnMouseDown")(heads.dead.grip)
heads.dead.grip:GetScript("OnClick")(heads.dead.grip)
check("combat: another part comes out at once", CC.looseWindows.dead ~= nil and mainCalls == 0)
CC:SetPanelMode("separate")
check("combat: the style waits", db.panel.mode == "panel" and CC.frame:GetParent() == clip)
PRINTS = {}
p.gear:GetScript("OnClick")(p.gear)
check("combat: the gear says settings open after the fight", Printed("Settings open after the fight.")
	and not (CC.panelSettings and CC.panelSettings:IsShown()))
DragWidget(p, 100, 0)
check("combat: the panel doesn't move", db.panel.edge == "left" and calls == 0, calls)
p:GetScript("OnMouseWheel")(p, -1)
check("combat: the contents scroll inside", (CC.panelScroll or 0) >= 0 and calls == 0)
check("combat: no protected call on the main panel", mainCalls == 0, mainCalls)
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers()
check("after: the style waited for goes in", db.panel.mode == "separate" and CC.frame:GetParent() == UIParent)
for m, orig in pairs(mainWatch) do CC.frame[m] = orig end
SlashCmdList["COOLDOWNCOLLABORATOR"]("panel")
RunTimers()
check("after: back in the panel", CC.frame:GetParent() == clip)
check("after: the main panel stays folded as asked", db.panel.open.main == false and not CC.frame:IsShown())
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
p.gear:GetScript("OnClick")(p.gear)
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
check("after: the settings asked for in the fight open", CC.panelSettings and CC.panelSettings:IsShown())
CC.asksButton = nil

---------------------------------------------------------------- the settings pop-up
local s = CC.panelSettings
local box
for _, cb in ipairs(s.boxes) do if cb.key == "mana" then box = cb end end
check("settings: one box per part the player picks (no leader parts)", #s.boxes == 9 and box ~= nil, #s.boxes)
box:SetChecked(true)
box:GetScript("OnClick")(box)
check("settings: a box puts the part in this role's set", db.panel.sets.lead.mana == true and heads.mana:IsShown())
check("settings: Back to the leader set", s.reset:GetText() == "Back to the leader set")
s.reset:GetScript("OnClick")(s.reset)
check("settings: back to the set", db.panel.sets.lead == nil and not heads.mana:IsShown())
local wide
for _, b in ipairs(s.segs) do if b.kind == "width" and b.value == "wide" then wide = b end end
wide:GetScript("OnClick")(wide)
check("settings: Wide", db.panel.width == "wide" and wide:GetFontString().__textColor[1] == 1)
CC:SetPanelWidth("normal")
CC:PullPanelPart("burst", false)
CC:RefreshPanelSettings()
check("settings: Put them all back counts the loose", s.join:IsShown() and s.join:GetText() == "Put them all back (1 loose)")
s.join:GetScript("OnClick")(s.join)
check("settings: and puts them back", next(CC.looseWindows) == nil)

---------------------------------------------------------------- the pass 5 look (walk 24 Nov)
Layout()
check("look: the game's title buttons, 24 x 24, the gear 18", p.close:GetWidth() == 24 and p.away:GetHeight() == 24
	and p.edge:GetWidth() == 24 and p.gear:GetWidth() == 18 and p.away.cdcArt == "Minimize" and p.edge.cdcArt == "Expand")
local gr, er = Rect(p.gear), Rect(p.edge)
check("look: the gear is its own button, set apart left of the others", gr and er and er[1] - gr[3] >= 8
	and p.gear.icon:GetTexture() == CC.GEAR_TEX, gr and er and (er[1] - gr[3]))
CC:SetPanelEdge("loose")
check("look: loose, the edge button shows the way back", p.edge.cdcArt == "Collapse")
CC:SetPanelEdge("left")
check("look: folding headers: the game's plus (folded) and minus (open)", (function()
	for key, h in pairs(heads) do
		if h:IsShown() then
			local want = db.panel.open[key] and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up"
			if h.arrow:GetTexture() ~= want then return false end
		end
	end
	return true
end)())
local gripsOK, nOpen, nShut = true, 0, 0
for key, h in pairs(heads) do
	if h:IsShown() then
		if not (h.grip:IsShown() and h.grip:GetWidth() == 16 and h.grip.icon:GetTexture() == CC.PANEL_GRIP_TEX) then gripsOK = false end
		if db.panel.open[key] then nOpen = nOpen + 1 else nShut = nShut + 1 end
	end
end
check("look: every header has its 16 wide grip, open or folded", gripsOK and nOpen > 0 and nShut > 0,
	string.format("%d open, %d folded", nOpen, nShut))
check("look: a grip lights gold under the mouse", (function()
	local g = heads.dead.grip
	g:GetScript("OnEnter")(g)
	local on = math.abs(g.icon.__vertex[2] - 0.82) < 0.01
	g:GetScript("OnLeave")(g)
	return on and g.icon.__vertex[2] == 1
end)())
check("look: headers 20 tall", heads.dead:GetHeight() == 20)
check("look: docked on the left edge: square on that side", p.cdcLook.flush == "left")
CC:SetPanelEdge("loose")
check("look: loose: rounded all round", p.cdcLook.flush == nil)
CC:SetPanelEdge("left")
local et = CC.panelEdgeTab
check("look: the edge tab 24 x 80, CDC down it, square on the screen's side", et:GetWidth() == 24 and et:GetHeight() == 80
	and et.letters[1]:GetText() == "C" and et.letters[2]:GetText() == "D" and et.letters[3]:GetText() == "C"
	and et.cdcLook.flush == "left")

---------------------------------------------------------------- the gear's Size
CC:TogglePanelSettings()
check("size: the slider shows 100%", s.scale and s.scale:GetValue() == 1 and s.scale.value:GetText() == "100%")
s.scale:GetScript("OnValueChanged")(s.scale, 1.25)
r = Rect(p)
check("size: saved and the panel takes it", db.panel.scale == 1.25 and p:GetScale() == 1.25 and et:GetScale() == 1.25)
check("size: still docked on the left edge, 30% down", r and math.abs(r[1]) < 0.5
	and math.abs((SCREEN_H - r[4]) - math.floor(SCREEN_H * 0.3)) < 1.5, r and string.format("%.1f,%.1f", r[1], SCREEN_H - r[4]))
check("size: its height still fits the room", r[4] - r[2] <= SCREEN_H * 0.62 + 1, r[4] - r[2])
CC:PullPanelPart("burst", false)
lw = CC.looseWindows.burst
pr, lr = Rect(p), Rect(lw)
check("size: a part pulled out takes it, beside the panel", lw:GetScale() == 1.25 and lr[1] >= pr[3] and lr[1] - pr[3] < 20,
	string.format("%.1f vs %.1f", lr[1], pr[3]))
s.scale:GetScript("OnValueChanged")(s.scale, 0.8)
lr = Rect(lw)
check("size: smaller, the loose part keeps its place", lw:GetScale() == 0.8
	and math.abs(lr[1] - db.panel.loose.burst[1]) < 0.5, string.format("%.1f vs %s", lr[1], tostring(db.panel.loose.burst[1])))
CC:SetPanelScale(3)
check("size: kept within 80% to 150%", db.panel.scale == 1.5)
CC:SetPanelScale(1)
CC:PutAllPartsBack()
s:Hide()
check("size: back to 100%", p:GetScale() == 1 and et:GetScale() == 1)

---------------------------------------------------------------- profiles carry the style
CC:ApplyProfile({ panel = { mode = "separate" } })
check("profile: a profile in Separate puts the windows back", db.panel.mode == "separate" and CC.frame:GetParent() == UIParent)
CC:ApplyProfile({ panel = { mode = "panel", width = "wide" } })
check("profile: and one in the panel takes them in", CC.frame:GetParent() == clip and math.abs(p:GetWidth() - 394) < 0.5)

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT onepanel %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
