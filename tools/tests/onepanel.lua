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
-- pass 6: folding sections are the start again ("This should be the default NOT tabs")
check("style: a new install starts with folding sections", db.panel.tabs == false)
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
check("group: normal width (320 inside, 10 each side)", math.abs(p:GetWidth() - 340) < 0.5, p:GetWidth())
check("group: the title says CooldownCollaborator and how many run it", p.title:GetText() == "CooldownCollaborator"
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
check("fold: the panel is as tall as its contents", math.abs(p:GetHeight() - (28 + math.min(CC.panelContentH, math.floor(SCREEN_H * 0.62) - 37) + 9)) < 1.5,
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
check("width: wide", math.abs(p:GetWidth() - 404) < 0.5 and refreshed == 384, p:GetWidth())
CC:SetPanelWidth("narrow")
check("width: narrow scales a wider window to fit", math.abs(p:GetWidth() - 300) < 0.5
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
check("tabs: the kit's text tabs, the chosen one gold, leader tabs pale gold", tabs.essentials.on and not tabs.main.on
	and tabs.essentials.text.__textColor[2] == CC.LOOK_COLORS.gold[2] and tabs.lead.text.__textColor[2] == CC.LOOK_COLORS.lead[2]
	and tabs.main.text.__textColor[2] == CC.LOOK_COLORS.dim[2] and tabs.main:GetHeight() == 18 and tabs.main.art == nil)
-- one row while they fit, more rows only when they don't, the grip at the first row's right end
local function TabsWidth()
	local w, n = 0, 0
	for _, t in pairs(tabs) do if t:IsShown() then w = w + t:GetWidth(); n = n + 1 end end
	return w + 2 * math.max(0, n - 1)
end
-- a raid member with three parts: they fit in one row
STUB_IS_LEADER = false
for _, part in ipairs(CC.PANEL_PARTS) do
	CC:SetPanelPartOn(part.key, part.key == "essentials" or part.key == "main" or part.key == "dead")
end
check("tabs: one row while they fit", p.strip.rows == 1 and TabsWidth() + 18 <= 320, string.format("%d rows, %d wide", p.strip.rows, TabsWidth()))
check("  the grip at its right end", p.stripGrip:IsShown() and p.stripGrip.__anchors[1][1] == "TOPRIGHT" and p.stripGrip.__anchors[1][2] == p.strip)
CC:ResetPanelSet()
STUB_IS_LEADER = true
Layout()
check("tabs: a leader's many tabs wrap to more rows", p.strip.rows > 1 and TabsWidth() + 18 > 320, string.format("%d rows, %d wide", p.strip.rows, TabsWidth()))
for _, k in ipairs({ "lanes", "externals", "mana", "burst" }) do CC:SetPanelPartOn(k, true) end
CC:SetPanelWidth("narrow")
check("tabs: more rows only when they don't fit", p.strip.rows > 1 and TabsWidth() + 18 > 280, string.format("%d rows, %d wide", p.strip.rows, TabsWidth()))
check("  every tab inside the strip", (function()
	local sr = STUB_RECT(p.strip)
	for _, t in pairs(tabs) do
		local tr = t:IsShown() and STUB_RECT(t)
		if tr and (tr[1] < sr[1] - 0.5 or tr[3] > sr[3] + 0.5) then return false end
	end
	return true
end)())
CC:ResetPanelSet()
CC:SetPanelWidth("normal")
-- a dead one's count on the dead list's tab, with room for it
GROUP[3].dead = true
CC.inEncounter = true
CC:RefreshDeadList()
CC.inEncounter = false
Layout()
check("tabs: the dead list's tab carries the count", tabs.dead.cdcBadge and tabs.dead.cdcBadge:IsShown()
	and tabs.dead.cdcBadge.text:GetText() == "1" and tabs.dead:GetWidth() >= 6 * #CC:PanelPartLabel("dead") + 14 + 14)
GROUP[3].dead = false
CC:RefreshDeadList()
Layout()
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
-- docked: no edge and no curve on the left, in every style; the edge tab likewise on its screen side
for _, st in ipairs(CC.LOOK_STYLES) do
	CC:SetLook("style", st)
	local look, tl = p.cdcLook, CC.panelEdgeTab.cdcLook
	local squareL = st == "cdc" or not look.edge.pieces.L:IsShown()
	check("looks: " .. st .. ": docked flush on the left, the edge tab flush on the screen's side", look.style == st
		and look.flush == "left" and squareL and tl.style == st and tl.flush == "left" and p.__backdrop == nil)
end
CC:SetLook("style", "cdc")
check("tabs: back to folding sections", not p.strip:IsShown() and heads.main:IsShown() and CC.frame:IsShown())

---------------------------------------------------------------- pulling parts out
local grip = heads.essentials.grip
DragWidget(grip, 420, -30)
local lw = CC.looseWindows.essentials
check("pull: dragged out by its grip it is its own window", lw and lw:IsShown() and CC.essentialsFrame:GetParent() == lw.body
	and CC.hostedBy.essentials == lw.body and not heads.essentials:IsShown())
check("pull: its place is saved", type(db.panel.loose.essentials) == "table" and db.panel.loose.essentials[1] > 300,
	db.panel.loose.essentials and db.panel.loose.essentials[1])
check("pull: its title, its summary, the put-back and close title buttons", lw.title:GetText() == "Essentials bar"
	and lw.sum:GetText() == CC:PanelPartSummary("essentials") and lw.back:IsShown() and lw.back.iconKey == "putback"
	and lw.close:IsShown() and lw.close.iconKey == "close" and lw.back:GetWidth() == 18)
check("pull: the window is its contents' size", math.abs(lw:GetWidth() - (CC.essentialsFrame:GetWidth() + 20)) < 0.5)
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
	and CC.frame.cdcLook.shown and CC.frame.cdcLook.fill.pieces.TL:IsShown())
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
p.close:GetScript("OnClick")(p.close)
check("away: the close button puts it away, the edge tab shows", not p:IsShown() and CC.panelEdgeTab:IsShown() and db.panel.away == true)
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
box:GetScript("OnClick")(box)
check("settings: a box (the kit's check) puts the part in this role's set", db.panel.sets.lead.mana == true and heads.mana:IsShown()
	and box.mark:IsShown())
check("settings: Back to the leader set", s.reset:GetText() == "Back to the leader set")
s.reset:GetScript("OnClick")(s.reset)
check("settings: back to the set", db.panel.sets.lead == nil and not heads.mana:IsShown())
local wide
for _, b in ipairs(s.rows.width.buttons) do if b.value == "wide" then wide = b end end
wide:GetScript("OnClick")(wide)
check("settings: Wide (a kit choice row), lit gold", db.panel.width == "wide" and wide.on and wide.text.__textColor[2] == CC.LOOK_COLORS.gold[2])
check("settings: the gear pop-up's look: corner 10, the pop fill, the kit's close", s.cdcLook and s.cdcLook.radius == 10
	and math.abs(s.cdcLook.bg[4] - CC.LOOK_POP_FILL[4]) < 0.001 and s.closeX.iconKey == "close" and s.reset.label ~= nil
	and s.scale.thumb ~= nil and s.sources.buttons ~= nil)
CC:SetPanelWidth("normal")
CC:PullPanelPart("burst", false)
CC:RefreshPanelSettings()
check("settings: Put them all back counts the loose", s.join:IsShown() and s.join:GetText() == "Put them all back (1 loose)")
s.join:GetScript("OnClick")(s.join)
check("settings: and puts them back", next(CC.looseWindows) == nil)

---------------------------------------------------------------- the pass 6 look (RL6_SPEC elements 3, 4, 7, 8, 10)
Layout()
local LC = CC.LOOK_COLORS
check("look: the title row: four 18 x 18 kit title buttons, gear, undock, orb, close", (function()
	for _, pair in ipairs({ { p.gear, "gear" }, { p.undock, "undock" }, { p.orb, "orb" }, { p.close, "close" } }) do
		local b = pair[1]
		if not (b and b:GetWidth() == 18 and b:GetHeight() == 18 and b.iconKey == pair[2] and b.icon:GetTexture() == CC.MEDIA .. "icon-" .. pair[2]) then
			return false
		end
	end
	return p.close.cdcArt == nil and p.away == nil and p.edge == nil
end)())
check("look: 4 apart, the close button 8 in and 6 down", (function()
	local pr = Rect(p)
	local prev
	for _, b in ipairs({ p.gear, p.undock, p.orb, p.close }) do
		local r = Rect(b)
		if prev and math.abs(r[1] - prev[3] - 4) > 0.5 then return false end
		prev = r
	end
	return math.abs(pr[3] - prev[3] - 8) < 0.5 and math.abs(pr[4] - prev[4] - 6) < 0.5
end)())
check("look: the full name in gold at the left, the count dim after it", p.title:GetText() == "CooldownCollaborator"
	and p.runs.__textColor[2] == LC.dim[2] and p.runs.__anchors[1][2] == p.title)
check("look: a title button's tip, hooked on the kit's hover", (function()
	local shown
	local old = rawget(GameTooltip, "SetText")
	rawset(GameTooltip, "SetText", function(_, t) shown = t end)
	p.undock:GetScript("OnEnter")(p.undock)
	if p.undock.__hooks and p.undock.__hooks.OnEnter then p.undock.__hooks.OnEnter(p.undock) end
	rawset(GameTooltip, "SetText", old)
	p.undock:GetScript("OnLeave")(p.undock)
	return shown == "Take off the edge"
end)())
CC:SetPanelEdge("loose")
check("look: loose, the undock button's tip is the way back", p.undock.docked == false and p.undock.cdcTip() == "Put back on the left edge")
CC:SetPanelEdge("left")
check("look: folding headers: the dim triangle, right folded and down open, 8 units", (function()
	for key, h in pairs(heads) do
		if h:IsShown() then
			local want = CC.MEDIA .. (db.panel.open[key] and "icon-tri-down" or "icon-tri-right")
			if h.arrow:GetTexture() ~= want or h.arrow:GetWidth() ~= 8 or h.arrow.__vertex[2] ~= LC.dim[2] then return false end
		end
	end
	return true
end)())
check("look: a header's top line (ACCENT 0.2) and its hover fill, the kit's rounded fill (corner 6) clear of the grip",
	heads.dead.line:GetHeight() == 1 and heads.dead.hover and heads.dead.hover.shape.pieces.C:GetTexture() == CC.MEDIA .. "disc-6"
	and heads.dead.hover.shape.pieces.TL:IsShown() and heads.dead.hover.__anchors[2][1] == "BOTTOMRIGHT"
	and heads.dead.hover.__anchors[2][4] == -16)
CC:SetLook("style", "square")
Layout()
check("  square in the square styles", heads.dead.hover.shape.pieces.C:GetTexture() == "Interface\\Buttons\\WHITE8X8")
CC:SetLook("style", "cdc")
Layout()
check("look: the name gold, the summary dim on the right", heads.dead.sum.__textColor[2] == LC.dim[2]
	and heads.dead.sum.__anchors[1][2] == heads.dead.grip)
check("look: LEADER and EVERYONE in the group colour", p.groups.lead.text:GetText() == "LEADER" and p.groups.all.text:GetText() == "EVERYONE"
	and p.groups.lead.text.__textColor[2] == LC.group[2])
local gripsOK, nOpen, nShut = true, 0, 0
for key, h in pairs(heads) do
	if h:IsShown() then
		if not (h.grip:IsShown() and h.grip:GetWidth() == 16 and h.grip.icon:GetTexture() == CC.MEDIA .. "icon-grip") then gripsOK = false end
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
	return on and g.icon.__vertex[2] == CC.LOOK_COLORS.dim[2]
end)())
check("look: headers 20 tall", heads.dead:GetHeight() == 20)
check("look: docked on the left edge: square on that side", p.cdcLook.flush == "left")
CC:SetPanelEdge("loose")
check("look: loose: rounded all round", p.cdcLook.flush == nil)
CC:SetPanelEdge("left")
local et = CC.panelEdgeTab
check("look: the edge tab (the kit's) 19 x 66, CDC up it, flush on the screen's side", et:GetWidth() == 19 and et:GetHeight() == 66
	and et.word and et.word:GetTexture() == CC.MEDIA .. "word-cdc" and et.cdcLook.flush == "left" and et.letters == nil)
check("look: it overlaps the panel's edge by 1 unit, above it", (function()
	local pr, tr = Rect(p), Rect(et)
	return math.abs(tr[1] - (pr[3] - 1)) < 0.01 and math.abs((pr[4] - tr[4]) - 40) < 0.01 and et:GetFrameLevel() > p:GetFrameLevel()
end)())

---------------------------------------------------------------- the gear's Size
CC:TogglePanelSettings()
check("size: the slider shows 100%", s.scale and s.scale:GetValue() == 1 and s.scale.valueText:GetText() == "100%")
s.scale:SetValue(1.25, true)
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
s.scale:SetValue(0.8, true)
lr = Rect(lw)
check("size: smaller, the loose part keeps its place", lw:GetScale() == 0.8
	and math.abs(lr[1] - db.panel.loose.burst[1]) < 0.5, string.format("%.1f vs %s", lr[1], tostring(db.panel.loose.burst[1])))
CC:SetPanelScale(3)
check("size: kept within 80% to 150%", db.panel.scale == 1.5)
CC:SetPanelScale(1)
CC:PutAllPartsBack()
s:Hide()
check("size: back to 100%", p:GetScale() == 1 and et:GetScale() == 1)

---------------------------------------------------------------- folding is the start; a save's own choice stays
db.panel.tabs, db.panel.tabsFirst = true, nil
CC:ApplyPanelMode()
check("save: an old save in tabs stays in tabs", db.panel.tabs == true)
db.panel.tabs = false
CC:ApplyPanelMode()
check("  and one in folding sections stays folding", db.panel.tabs == false)

---------------------------------------------------------------- the orb (element 5)
Layout()
local orb = CC.panelOrb
local LCo = CC.LOOK_COLORS
check("orb: built, hidden while the panel is open", orb and not orb:IsShown() and orb:GetWidth() == 46 and orb:GetHeight() == 46)
p.orb:GetScript("OnClick")(p.orb)
check("orb: the orb button folds the panel to it", db.panel.folded == true and db.panel.foldedFrom == "left"
	and not p:IsShown() and orb:IsShown() and not CC.panelEdgeTab:IsShown())
local orr = Rect(orb)
-- where the CDC tab sits, beside the panel's right side: clear of the game's party frames on the left edge
local pr = Rect(p)
check("orb: beside the panel's right side, where the CDC tab was", orr and pr and math.abs(orr[1] - (pr[3] + 4)) < 1.5
	and math.abs((SCREEN_H - orr[4]) - (math.floor(SCREEN_H * 0.3) + 40)) < 1.5, orr and string.format("%.0f,%.0f", orr[1], SCREEN_H - orr[4]))
check("orb: round: the minimap art masked by a disc, a 2 unit grey ring, clamped", orb.icon:GetTexture() == CC.MEDIA .. "minimap"
	and orb.mask:GetTexture() == "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask" and orb.ring:GetWidth() == 50
	and math.abs(orb.ring.__vertex[1] - 0.33) < 0.001 and not orb.glow[1]:IsShown() and orb:IsClampedToScreen())
GROUP[2].dead = true
CC.inEncounter = true
CC:RefreshDeadList()
CC.inEncounter = false
Layout()
check("orb: the dead count on its badge at its top right", orb.badge:IsShown() and orb.badge.text:GetText() == "1"
	and orb.badge.__anchors[1][1] == "TOPRIGHT" and orb.badge.__anchors[1][4] == 6 and orb.badge.__anchors[1][5] == 5)
-- its tooltip
local tipLines = {}
local oldSet, oldAdd = rawget(GameTooltip, "SetText"), rawget(GameTooltip, "AddLine")
rawset(GameTooltip, "SetText", function(_, t) tipLines[#tipLines + 1] = t end)
rawset(GameTooltip, "AddLine", function(_, t) tipLines[#tipLines + 1] = t end)
orb:GetScript("OnEnter")(orb)
rawset(GameTooltip, "SetText", oldSet)
rawset(GameTooltip, "AddLine", oldAdd)
orb:GetScript("OnLeave")(orb)
check("orb: its tooltip: the name, the dead, Rez, then how to use it", tipLines[1] == "CooldownCollaborator"
	and tostring(tipLines[2]):find("1 dead", 1, true) == 1 and tostring(tipLines[2]):find("Rez ", 1, true) ~= nil
	and tipLines[#tipLines] == "Click to open \194\183 drag to move", table.concat(tipLines, " | "))
GROUP[2].dead = false
CC:RefreshDeadList()
Layout()
check("  the badge goes with nobody dead", not orb.badge:IsShown())
-- Battle Rez ready: a green ring with a soft glow; no charges left: grey again
local realRez, realLust = CC.BoardRez, CC.BoardLust
CC.BoardRez = function() return { charges = 1, ready = { { name = "M1" } } } end
Layout()
check("orb: a Battle Rez ready: the ring goes green with its glow", orb.rezReady and math.abs(orb.ring.__vertex[2] - LCo.ok[2]) < 0.001
	and orb.glow[1]:IsShown() and orb.glow[3]:IsShown())
CC.BoardRez = function() return { charges = 0, ready = { { name = "M1" } } } end
Layout()
check("  no charges left: grey, no glow", not orb.rezReady and math.abs(orb.ring.__vertex[1] - 0.33) < 0.001 and not orb.glow[1]:IsShown())
CC.BoardRez = realRez
-- the lust dot: only while lust is ready, and only on a client with lust
CC.BoardLust = function() return { state = "ready", ready = {} } end
Layout()
check("orb: lust ready: the orange dot at its bottom left", orb.lust:IsShown() and orb.lust:GetWidth() == 14
	and orb.lust.__anchors[1][1] == "BOTTOMLEFT" and orb.lust.__anchors[1][4] == -5 and orb.lust.__anchors[1][5] == -3)
CC.BoardLust = function() return { state = "used", ready = {} } end
Layout()
check("  lust used: no dot", not orb.lust:IsShown() and CC:PanelOrbState().lust == "used")
CC.BoardLust = realLust
Layout()
if not CC.CAPABILITIES.BLOODLUST then
	check("  no lust on this client: no dot and no lust line", not orb.lust:IsShown() and CC:PanelOrbState().lust == nil)
end
-- dragged: its place is saved and kept; a drag is not a click
DragWidget(orb, 300, -120)
orr = Rect(orb)
check("orb: dragged, its place saved", type(db.panel.orb) == "table" and math.abs(orr[1] - db.panel.orb[1]) < 0.5
	and math.abs((orr[4] - SCREEN_H) - db.panel.orb[2]) < 0.5 and orr[1] > 250 and db.panel.folded == true and not p:IsShown())
local saved = { db.panel.orb[1], db.panel.orb[2] }
-- a drag whose stop never comes ends when the mouse button is up
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnDragStart")(orb)
STUB_MOUSE_UP = true
orb:GetScript("OnUpdate")(orb)
STUB_MOUSE_UP = nil
check("  a drag always ends: the mouse button up lets go", orb.dragging == nil and orb:GetScript("OnUpdate") == nil and not MOVING[orb])
-- a click: back as it was (docked)
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("orb: a click opens the panel as it was, docked", db.panel.folded == false and p:IsShown() and not orb:IsShown()
	and db.panel.edge == "left" and math.abs(Rect(p)[1]) < 0.5 and CC.panelEdgeTab:IsShown())
p.orb:GetScript("OnClick")(p.orb)
orr = Rect(orb)
check("  folded again it goes to its saved place", math.abs(orr[1] - saved[1]) < 0.5 and math.abs((orr[4] - SCREEN_H) - saved[2]) < 0.5)
CC:TogglePanel()
check("orb: /cdc (and the minimap's click) opens it as the orb does", db.panel.folded == false and p:IsShown() and not orb:IsShown())
-- loose: folds and opens loose
CC:SetPanelEdge("loose")
local lx = db.panel.x
p.orb:GetScript("OnClick")(p.orb)
check("orb: folded from loose, the state is kept", db.panel.foldedFrom == "loose" and orb:IsShown() and not p:IsShown())
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  and it opens loose where it was", db.panel.edge == "loose" and p:IsShown() and math.abs(Rect(p)[1] - lx) < 0.5)
CC:SetPanelEdge("left")
-- Separate has no orb
p.orb:GetScript("OnClick")(p.orb)
CC:SetPanelMode("separate")
check("orb: Separate has none", not orb:IsShown())
CC:SetPanelMode("panel")
check("  back to one panel, it is open", db.panel.folded == false and p:IsShown() and not orb:IsShown())
-- in a fight, while the panel holds a secure frame, the orb neither folds nor opens nor moves
CC.asksButton = CreateFrame("Button", nil, CC.frame)
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
PRINTS = {}
p.orb:GetScript("OnClick")(p.orb)
check("orb in a fight: folding waits (the panel holds the Cast button)", db.panel.folded == false and p:IsShown() and not orb:IsShown()
	and Printed("waits for the end of the fight"))
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers()
p.orb:GetScript("OnClick")(p.orb)
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
orr = Rect(orb)
DragWidget(orb, 100, 0)
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  folded, it neither moves nor opens in the fight", db.panel.folded == true and not p:IsShown() and orb:IsShown()
	and math.abs(Rect(orb)[1] - orr[1]) < 0.5)
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers()
CC.asksButton = nil
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  after it, a click opens it", db.panel.folded == false and p:IsShown())

---------------------------------------------------------------- a loose part's window (element 11)
local tallH = 40
local tlPart = CC.panelBuilt.timeline
local tlRefresh = tlPart.Refresh
tlPart.Refresh = function() return tallH end
CC:PullPanelPart("timeline", false)
local lwT = CC.looseWindows.timeline
check("loose: short, no scroll: as tall as its contents", lwT and not lwT.scrolls and math.abs(lwT:GetHeight() - (28 + 40 + 8)) < 0.5
	and math.abs(lwT:GetWidth() - (310 + 20)) < 0.5 and not lwT.scroll.bar:IsShown(), lwT and lwT:GetHeight())
tallH = 500
CC:LayoutLoosePart("timeline")
check("loose: taller than 380 it scrolls, the thin bar beside it", lwT.scrolls and math.abs(lwT:GetHeight() - (28 + 380 + 8)) < 0.5
	and lwT.scroll.contentH == 500 and lwT.scroll.bar:IsShown() and math.abs(lwT:GetWidth() - (310 + 8 + 20)) < 0.5, lwT:GetHeight())
lwT.scroll:GetScript("OnMouseWheel")(lwT.scroll, -1)
check("  the wheel scrolls it", lwT.scroll.offset > 0, lwT.scroll.offset)
lwT.back:GetScript("OnClick")(lwT.back)
check("loose: its put-back button puts it back", CC.looseWindows.timeline == nil and tlPart:GetParent() == clip and not lwT:IsShown())
tallH = 40
CC:PullPanelPart("timeline", false)
lwT = CC.looseWindows.timeline
lwT.close:GetScript("OnClick")(lwT.close)
check("loose: its close button switches the part off, its window goes", db.panel.sets.lead.timeline == false and not lwT:IsShown()
	and CC.looseWindows.timeline ~= nil)
CC:SetPanelPartOn("timeline", true)
check("  switched on again, it is back in its window", lwT:IsShown())
CC:PutAllPartsBack()
CC:ResetPanelSet()
tlPart.Refresh = tlRefresh
-- the drop glow: an ACCENT ring round the panel
check("loose: the drop glow sits round the panel, hidden", p.glow and not p.glow:IsShown() and p.glow.__anchors[1][2] == p)

---------------------------------------------------------------- profiles carry the style
CC:ApplyProfile({ panel = { mode = "separate" } })
check("profile: a profile in Separate puts the windows back", db.panel.mode == "separate" and CC.frame:GetParent() == UIParent)
CC:ApplyProfile({ panel = { mode = "panel", width = "wide" } })
check("profile: and one in the panel takes them in", CC.frame:GetParent() == clip and math.abs(p:GetWidth() - 404) < 0.5)

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT onepanel %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
