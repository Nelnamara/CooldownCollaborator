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
-- (pass 7: moved up, not down: within NEAR 60 of the bottom edge it would dock there)
DragWidget(p, 200, 40)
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
check("settings: the pop-up's buttons hold their words (Back to ..., Put them all back, Test mode / Stop test mode)", (function()
	for _, b in ipairs({ s.reset, s.join, s.test }) do
		if b.label:GetWidth() > b:GetWidth() - 16 + 0.5 or b.label:GetStringWidth() > b.label:GetWidth() + 0.5 then return false, b:GetText() end
	end
	return true
end)())
-- nothing loose: the hint on its row, the button hidden (it was shown over the hint), nothing on top of anything
s:Show()
CC:RefreshPanelSettings()
do
	local hint, sc, ts = STUB_RECT(s.joinHint), STUB_RECT(s.scale), STUB_RECT(s.test)
	check("settings: nothing loose: Put them all back is hidden and only the hint shows",
		not s.join:IsShown() and s.joinHint:IsShown() and not s.joinHint.__text:find("loose", 1, true))
	check("  the hint sits between Size and Test mode, two lines of room, wrapping at the column's width",
		hint and sc and ts and hint[4] <= sc[2] + 0.5 and hint[4] - 24 >= ts[4] - 0.5 and s.joinHint:GetWidth() == s.test:GetWidth(),
		hint and string.format("hint top %.0f, size bottom %.0f, test top %.0f", hint[4], sc[2], ts[4]))
	CC:PullPanelPart("burst", false)
	CC:RefreshPanelSettings()
	local jr, tr, sr = STUB_RECT(s.join), STUB_RECT(s.test), STUB_RECT(s.scale)
	check("  parts loose: only the button with its count, between Size and Test mode",
		s.join:IsShown() and not s.joinHint:IsShown() and jr[4] <= sr[2] + 0.5 and jr[2] >= tr[4] - 0.5, s.join:GetText())
	s.join:GetScript("OnClick")(s.join)
	check("  and put back, the hint again", not s.join:IsShown() and s.joinHint:IsShown())
end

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
check("look: LEADER and EVERYONE in the group color", p.groups.lead.text:GetText() == "LEADER" and p.groups.all.text:GetText() == "EVERYONE"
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
CC:PlaceOnePanel()
CC:RefreshOnePanel(true)
check("a fight with the Cast button: the panel's own placing and refresh print no chat line (6 Dec 2026: every solo fight did)",
	not Printed("waits for the end of the fight"), PRINTS[1])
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

---------------------------------------------------------------- pass 7: the edges (RL7_SPEC section 1)
CC:SetPanelScale(1)
db.panel.orb = nil
CC:SetPanelEdge("left")
Layout()
local function Near(a, b, tol) return a and b and math.abs(a - b) <= (tol or 1) end
-- an old save: edge "left", no along: placed exactly as before
db.panel.along = nil
CC:PlaceOnePanel()
Layout()
r = Rect(p)
local tabL = CC.panelEdgeTab
local tr0 = Rect(tabL)
check("old save: edge left, no along: at the left edge, 30% down, as before", db.panel.along == nil and Near(r[1], 0, 0.5)
	and Near(SCREEN_H - r[4], math.floor(SCREEN_H * 0.3), 0.5) and p.cdcLook.flush == "left" and p:GetFrameLevel() == 10,
	string.format("%.1f %.1f", r[1], SCREEN_H - r[4]))
check("  its CDC tab on its right side, flush left, 40 down", tabL.side == "left" and tabL:IsShown() and Near(tr0[1], r[3] - 1, 0.01)
	and Near(r[4] - tr0[4], 40, 0.01) and tabL.cdcLook.flush == "left")

-- the right edge
CC:SetPanelEdge("right")
Layout()
r = Rect(p)
local tabR = CC.panelEdgeTab
local trR = tabR and Rect(tabR)
check("right: flush on the screen's right edge, 30% down, no edge or curve there", db.panel.edge == "right" and Near(r[3], SCREEN_W, 0.5)
	and Near(SCREEN_H - r[4], math.floor(SCREEN_H * 0.3), 0.5) and p.cdcLook.flush == "right", string.format("%.1f", r[3]))
check("right: its CDC tab (19 x 66, the word reading bottom to top) on the panel's left side, flush right, over its edge",
	tabR ~= tabL and tabR.side == "right" and tabR:IsShown() and not tabL:IsShown() and tabR:GetWidth() == 19
	and tabR.word:GetTexture() == CC.MEDIA .. "word-cdc" and tabR.cdcLook.flush == "right" and Near(trR[3], r[1] + 1, 0.01)
	and Near(r[4] - trR[4], 40, 0.01) and tabR:GetFrameLevel() > p:GetFrameLevel(), trR and string.format("%.1f %.1f", trR[3], r[1]))
check("right: the close button's tip names the right edge", p.close.cdcTip():find("right edge", 1, true) ~= nil)
p.close:GetScript("OnClick")(p.close)
trR = Rect(tabR)
check("right: put away, the tab on the screen's right edge", not p:IsShown() and tabR:IsShown() and Near(trR[3], SCREEN_W, 0.01))
tabR:GetScript("OnMouseDown")(tabR)
tabR:GetScript("OnClick")(tabR)
check("  and a click brings it back on the panel", p:IsShown() and db.panel.away == false and Near(Rect(tabR)[3], Rect(p)[1] + 1, 0.01))
-- the orb's first place: beside the inner (left) side
p.orb:GetScript("OnClick")(p.orb)
local orR = Rect(orb)
check("right: the orb's first place beside the panel's left side", db.panel.foldedFrom == "right" and orb:IsShown()
	and Near(orR[3], r[1] - 4, 1.5) and Near(SCREEN_H - orR[4], math.floor(SCREEN_H * 0.3) + 40, 1.5),
	string.format("%.1f %.1f", orR[3], r[1]))
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  a click opens it on the right edge again", db.panel.edge == "right" and p:IsShown() and Near(Rect(p)[3], SCREEN_W, 0.5))

-- the bottom edge, left of the action bars (no bars in the stub: the center third, 90 tall)
local BL, BR = CC:ActionBarsRect()
db.panel.open.main = true
CC:SetPanelEdge("bottom")
Layout()
r = Rect(p)
local tabU = CC.panelEdgeTab
local trU = Rect(tabU)
check("bottom: on the bottom edge, snug left of the bars (8 from them), flush on the bottom",
	db.panel.edge == "bottom" and db.panel.bottomSide == "left" and Near(r[2], 0, 0.5) and Near(r[3], BL - 8, 1)
	and p.cdcLook.flush == "bottom", string.format("%.1f %.1f", r[2], r[3]))
check("bottom: the CDC tab stands on its top edge: up, CDC across, 16 in, reaching 2 into the panel",
	tabU.side == "up" and tabU:IsShown() and not tabL:IsShown() and not tabR:IsShown() and tabU.label:GetText() == "CDC"
	and Near(trU[1], r[1] + 16, 0.01) and Near(trU[2], r[4] - 2, 0.01) and Near(trU[4] - r[4], 20, 0.01)
	and tabU.cdcLook.flush == "bottom" and tabU:GetFrameLevel() > p:GetFrameLevel(), string.format("%.1f %.1f", trU[2], r[4]))
local titleR, foldR = Rect(p.title), Rect(p.fold)
check("bottom: the title row lowest: its line over it, the fold toggle (down) at its start",
	p.fold:IsShown() and p.fold.open == true and p.titleLine:IsShown() and Near((titleR[2] + titleR[4]) / 2, r[2] + 6 + 9, 1)
	and foldR[1] < titleR[1] and Near((foldR[2] + foldR[4]) / 2, (titleR[2] + titleR[4]) / 2, 0.5)
	and Rect(p.close)[2] >= r[2] + 5.5 and Rect(p.close)[4] <= r[2] + 6 + 18 + 0.5, string.format("%.1f", titleR[2] - r[2]))
-- the parts above it, the first one nearest the title row, each header over its body
local order, lowest = {}, nil
for _, part in ipairs(CC.PANEL_PARTS) do
	local h = heads[part.key]
	if h and h:IsShown() then order[#order + 1] = part.key end
end
local stackOK = #order >= 2
for i = 2, #order do
	local a, b = Rect(heads[order[i - 1]]), Rect(heads[order[i]])
	if not (a and b and a[4] <= b[2] + 0.5) then stackOK = false end
end
lowest = order[1] and Rect(heads[order[1]])
local lineR = Rect(p.titleLine)
check("bottom: the parts stack upward, the first part just above the title row", stackOK and lowest and lowest[2] >= lineR[4] - 0.5
	and lowest[2] - lineR[4] < 8, table.concat(order, ","))
do
	local mh, mb = Rect(heads.main), STUB_RECT(CC.frame)
	check("  a header over its own body (the main panel open under its header)", db.panel.open.main and CC.frame:IsShown()
		and Near(mh[2] - 2, mb[4] - CC.frame.ccChromeH * CC.frame:GetScale(), 1), mh[2] - mb[4])
	local lead, all = Rect(p.groups.lead), Rect(p.groups.all)
	check("  each group's label on top of its parts: EVERYONE over LEADER, LEADER over the leader parts",
		p.groups.lead:IsShown() and all[2] >= Rect(heads.main)[4] - 0.5 and lead[2] >= Rect(heads.lead)[4] - 0.5
		and lead[4] <= Rect(heads.dead)[2] + 0.5)
end
check("bottom: the panel is as tall as its contents and its padding (9 over, title row under)",
	Near(p:GetHeight(), 9 + math.min(CC.panelContentH, math.floor(SCREEN_H * 0.62) - 43) + 6 + 18 + 10, 1.5), p:GetHeight())
check("bottom: never over the action bars", r[3] <= BL - 8 + 0.5)
-- the fold toggle: folded, only the title row, the tab still on top
p.fold:GetScript("OnClick")(p.fold)
r = Rect(p)
check("bottom: the toggle folds it to its title row, the tab on top", db.panel.away == true and p:IsShown() and not clip:IsShown()
	and Near(p:GetHeight(), 9 + 18 + 6, 0.5) and Near(r[2], 0, 0.5) and tabU:IsShown() and Near(Rect(tabU)[2], r[4] - 2, 0.01)
	and p.fold.open == false and p.fold.icon.__coords[3] == 1 and not p.titleLine:IsShown(), p:GetHeight())
check("  its tip says it opens", p.fold.cdcTip() == "Open the panel")
p.fold:GetScript("OnClick")(p.fold)
check("  and opens it again", db.panel.away == false and clip:IsShown() and p:GetHeight() > 60 and p.fold.icon.__coords[3] == 0)
p.close:GetScript("OnClick")(p.close)
check("bottom: the close button folds it to the title row too", db.panel.away == true and p:IsShown() and tabU:IsShown())
tabU:GetScript("OnMouseDown")(tabU)
tabU:GetScript("OnClick")(tabU)
check("  and the tab opens it", db.panel.away == false and clip:IsShown())
-- the wheel: the first place is by the title row
check("bottom: Text size: the title row and the padding grow with it", (function()
	CC:SetLook("text", 1.4)
	Layout()
	local tr = Rect(p.title)
	local ok = Near((tr[2] + tr[4]) / 2, Rect(p)[2] + 6 + CC:TextH(18) / 2, 1) and Rect(lowest and heads[order[1]] or p)[2] >= Rect(p.titleLine)[4] - 0.5
	CC:SetLook("text", 1)
	Layout()
	return ok
end)())
-- the orb's first place: above the up tab
p.orb:GetScript("OnClick")(p.orb)
local orU = Rect(orb)
trU = Rect(tabU)
check("bottom: the orb's first place above the up tab", db.panel.foldedFrom == "bottom" and orb:IsShown()
	and Near(orU[1], trU[1], 1.5) and Near(orU[2], trU[4] + 4, 1.5), string.format("%.1f %.1f", orU[2], trU[4]))
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  a click opens it on the bottom edge", db.panel.edge == "bottom" and p:IsShown())
-- right of the bars; the game's own bar frame read when there is one
CC:SetPanelEdge("bottom", "right")
r = Rect(p)
check("bottom: right of the bars, snug against them", db.panel.bottomSide == "right" and Near(r[1], BR + 8, 1) and Near(r[2], 0, 0.5), r[1])
local bar = CreateFrame("Frame", "MainActionBar", UIParent)
bar:SetSize(600, 50)
bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
bar:Show()
CC:SetPanelEdge("bottom", "left")
r = Rect(p)
check("bottom: the game's action bar read: clear of it, 8 from it", Near(r[3], (SCREEN_W - 600) / 2 - 8, 1), r[3])
bar:Hide()
CC:SetPanelEdge("bottom", "left")

-- dragging the title row: off the edge at once, the edge it would dock on glows, let go docks there
local glow = CC.panelDockGlow
p:GetScript("OnDragStart")(p)
check("drag: the title row takes it off the edge at once", db.panel.edge == "loose" and p.dragging == true and MOVING[p]
	and p.cdcLook.flush == nil and db.panel.lastEdge == "bottom")
r = Rect(p)
MoveCursor(SCREEN_W - r[3] - 30, 200)
p:GetScript("OnUpdate")(p)
check("drag: near the right edge, it glows (4 units, ACCENT 0.6)", glow:IsShown() and glow.side == "right" and glow:GetWidth() == 4
	and Near(Rect(glow)[3], SCREEN_W, 0.01))
MoveCursor(-(SCREEN_W / 2), 0)
p:GetScript("OnUpdate")(p)
check("drag: mid-screen, no glow", not glow:IsShown())
r = Rect(p)
MoveCursor(-(r[1]) + 20, 0)
p:GetScript("OnUpdate")(p)
check("drag: near the left edge it glows there", glow:IsShown() and glow.side == "left")
r = Rect(p)
p:GetScript("OnDragStop")(p)
local r2 = Rect(p)
check("drag: let go, docked on the left edge at that spot", db.panel.edge == "left" and not glow:IsShown() and not MOVING[p]
	and p:GetScript("OnUpdate") == nil and Near(r2[1], 0, 0.5) and Near(r2[4], r[4], 1) and Near(db.panel.along, SCREEN_H - r[4], 1),
	string.format("%.1f %.1f", r2[4], r[4]))
-- near the bottom, right of the bars
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor((BR + 40) - r[1], -(r[2]) + 20)
p:GetScript("OnUpdate")(p)
check("drag: near the bottom right of the bars, that stretch glows", glow:IsShown() and glow.side == "bottom"
	and Near(glow.from, BR + 8, 0.5) and Near(glow.to, SCREEN_W, 0.5))
p:GetScript("OnDragStop")(p)
r = Rect(p)
check("  let go: on the bottom edge, right of the bars, there", db.panel.edge == "bottom" and db.panel.bottomSide == "right"
	and Near(r[2], 0, 0.5) and r[1] >= BR + 8 - 0.5)
-- mid-screen: loose; a drag always ends (the mouse found up)
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor(SCREEN_W / 2 - (r[1] + r[3]) / 2, 250)
STUB_MOUSE_UP = true
p:GetScript("OnUpdate")(p)
STUB_MOUSE_UP = nil
check("drag: let go mid-screen it stays loose; the mouse found up ends it", db.panel.edge == "loose" and p.dragging == nil
	and not MOVING[p] and p:GetScript("OnUpdate") == nil and not glow:IsShown())
check("  loose, the undock button's tip is the way back to the bottom edge", p.undock.cdcTip() == "Put back on the bottom edge")
p.undock:GetScript("OnClick")(p.undock)
check("  and it puts it back there", db.panel.edge == "bottom")

-- the CDC tab slides it along its edge (2 B); every part folded so the panel is short on every client
local openBefore = db.panel.open
db.panel.open = {}
CC:SetPanelEdge("left")
Layout()
local tab = CC.panelEdgeTab
r = Rect(p)
DragWidget(tab, 0, -100)
local r3 = Rect(p)
check("slide: the CDC tab slides it down the left edge", db.panel.edge == "left" and Near(r3[4], r[4] - 100, 1) and Near(r3[1], 0, 0.5)
	and Near(db.panel.along, SCREEN_H - r3[4], 1) and tab:GetScript("OnUpdate") == nil and p:IsShown(), r3[4] - r[4])
DragWidget(tab, 0, 2000)
check("  clamped to the screen", Near(Rect(p)[4], SCREEN_H, 1) and db.panel.along == 0, Rect(p)[4])
DragWidget(tab, 30, -150)
check("  a little off the edge it still slides", db.panel.edge == "left" and Near(Rect(p)[4], SCREEN_H - 150, 1))
CC:SetPanelEdge("bottom", "left")
local bx0 = Rect(p)[1]
tab = CC.panelEdgeTab
DragWidget(tab, -100, 0)
check("slide: on the bottom, sideways", db.panel.edge == "bottom" and Near(Rect(p)[1], bx0 - 100, 1) and Near(Rect(p)[2], 0, 0.5))
DragWidget(tab, 800, 0)
check("  only within its side of the bars", Near(Rect(p)[3], BL - 8, 1), Rect(p)[3])
-- pulled off: loose, following the cursor (then the title row's rules)
CC:SetPanelEdge("left")
tab = CC.panelEdgeTab
r = Rect(p)
DragWidget(tab, 150, -20)
r3 = Rect(p)
check("slide: pulled 60 off the edge it comes loose where the cursor took it", db.panel.edge == "loose" and Near(r3[1], r[1] + 150, 1)
	and Near(r3[4], r[4] - 20, 1) and p.dragging == nil and not MOVING[p] and tab.slide == nil and not tab.handedOff, r3[1])
-- a slide always ends: the mouse found up
CC:SetPanelEdge("left")
tab = CC.panelEdgeTab
tab:GetScript("OnMouseDown")(tab)
tab:GetScript("OnDragStart")(tab)
STUB_MOUSE_UP = true
tab:GetScript("OnUpdate")(tab)
STUB_MOUSE_UP = nil
check("slide: the mouse found up ends it", tab.slide == nil and tab:GetScript("OnUpdate") == nil)
tab:GetScript("OnClick")(tab)
check("  a drag is not a click", db.panel.away == false and p:IsShown())
db.panel.open = openBefore
Layout()

-- the gear: Sits on, the bars' side, test mode
CC:SetPanelEdge("left")
if CC.panelSettings and CC.panelSettings:IsShown() then CC.panelSettings:Hide() end
CC:TogglePanelSettings()
s = CC.panelSettings
local edgeRow = s.rows.edge
local vals = {}
for i, b in ipairs(edgeRow.buttons) do if b:IsShown() then vals[i] = b.value .. "=" .. b.text:GetText() end end
check("gear: Sits on: Left, Right, Bottom, Loose (the kit's choice row)", table.concat(vals, ",") == "left=Left,right=Right,bottom=Bottom,loose=Loose"
	and s.rowLabels.edge:GetText() == "Sits on", table.concat(vals, ","))
check("gear: the bars' row hides off the bottom edge", not s.rows.bottomSide:IsShown() and not s.rowLabels.bottomSide:IsShown())
local h0 = s:GetHeight()
edgeRow.buttons[3]:GetScript("OnClick")(edgeRow.buttons[3])
check("gear: Bottom puts it on the bottom edge, the bars' row shows under it", db.panel.edge == "bottom" and s.rows.bottomSide:IsShown()
	and s.rows.bottomSide.buttons[1].text:GetText() == "Left of the bars" and s.rows.bottomSide.buttons[2].text:GetText() == "Right of the bars"
	and Rect(s.rows.bottomSide)[4] < Rect(edgeRow)[2] and Rect(s.rows.mode)[4] < Rect(s.rows.bottomSide)[2] and s:GetHeight() > h0,
	s:GetHeight() - h0)
s.rows.bottomSide.buttons[2]:GetScript("OnClick")(s.rows.bottomSide.buttons[2])
check("gear: Right of the bars", db.panel.bottomSide == "right" and Near(Rect(p)[1], BR + 8, 1) and s.rows.bottomSide.buttons[2].on)
edgeRow.buttons[2]:GetScript("OnClick")(edgeRow.buttons[2])
check("gear: Right", db.panel.edge == "right" and Near(Rect(p)[3], SCREEN_W, 0.5) and not s.rows.bottomSide:IsShown())
edgeRow.buttons[4]:GetScript("OnClick")(edgeRow.buttons[4])
check("gear: Loose", db.panel.edge == "loose" and p.cdcLook.flush == nil)
edgeRow.buttons[1]:GetScript("OnClick")(edgeRow.buttons[1])
check("gear: Left, the default spot", db.panel.edge == "left" and db.panel.along == nil and Near(Rect(p)[1], 0, 0.5)
	and Near(SCREEN_H - Rect(p)[4], math.floor(SCREEN_H * 0.3), 0.5))
check("gear: the boss section sits under both columns", Rect(s.lower)[4] <= math.min(Rect(s.test)[2], Rect(s.reset)[2]) + 0.5)
check("gear: a Test mode button (the kit's)", s.test.label ~= nil and s.test:GetText() == "Test mode" and not CC:TestModeOn())
s.test:GetScript("OnClick")(s.test)
check("  it starts test mode", CC:TestModeOn() and not s:IsShown())
CC:TogglePanelSettings()
check("  and reads Stop test mode while it runs", s.test:GetText() == "Stop test mode")
s.test:GetScript("OnClick")(s.test)
check("  which stops it", not CC:TestModeOn())
if s:IsShown() then s:Hide() end
-- in a fight while the panel is frozen, moving waits
CC.asksButton = CC.asksButton or CreateFrame("Button", nil, CC.frame)
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
calls = 0
r = Rect(p)
DragWidget(p, 300, 0)
DragWidget(CC.panelEdgeTab, 0, -100)
CC:SetPanelEdge("right")
check("combat: frozen, no move: not by the title row, the tab, nor the gear's row", db.panel.edge == "left" and Near(Rect(p)[1], r[1], 0.01)
	and Near(Rect(p)[4], r[4], 0.01) and not glow:IsShown() and calls == 0, calls)
COMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers()
CC:SetPanelEdge("bottom")
Layout()
FireEvent("PLAYER_REGEN_DISABLED")
COMBAT = true
calls = 0
p.fold:GetScript("OnClick")(p.fold)
check("combat: on the bottom edge, folding to the title row waits", db.panel.away == false and clip:IsShown() and calls == 0, calls)
COMBAT = false
CC.asksButton = nil
FireEvent("PLAYER_REGEN_ENABLED")
RunTimers()
CC:SetPanelEdge("left")
Layout()

---------------------------------------------------------------- room beside the action bars (pass 7 walk fixes)
-- a side of the bars with room for the panel (screen edge to the bars, less 8) takes it beside them; a side
-- without room takes it on top of the bars: its title row on their top edge + 2, parts above, tab on top
local savedBars = {}
for _, n in ipairs(CC.ACTION_BAR_FRAMES) do savedBars[n] = rawget(_G, n); _G[n] = nil end
local function BarAt(name, l, b, w, h)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetSize(w, h)
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
	f:Show()
	_G[name] = f
	return f
end
local PW = (320 + 20) * CC:PanelScale()
-- on top of the bars: its bottom on their top + 2, flush there, parts above the title row, the up tab on its top
local function OnTopOK(top, l, rr)
	local pr, tr = Rect(p), Rect(CC.panelEdgeTab)
	local okX = (not l or pr[1] >= l - 0.5) and (not rr or pr[3] <= rr + 0.5)
	local first
	for _, part in ipairs(CC.PANEL_PARTS) do
		local h = heads[part.key]
		if not first and h and h:IsShown() then first = Rect(h) end
	end
	return okX and Near(pr[2], top + 2, 0.5) and p.cdcLook.flush == "bottom" and p.onBars == true
		and CC.panelEdgeTab.side == "up" and CC.panelEdgeTab:IsShown() and Near(tr[2], pr[4] - 2, 0.01)
		and (not first or first[2] >= Rect(p.titleLine)[4] - 0.5) and Rect(p.title)[2] < pr[2] + 20
end
-- one side: bars at 300..900 (top 45), the left's 292 free is short of the panel's 340, the right's 457 holds it
local oneBar = BarAt("MainActionBar", 300, 0, 600, 45)
CC:SetPanelEdge("left")
Layout()
check("room: one side: left of the bars has no room, right has", not CC:BottomRoom("left") and CC:BottomRoom("right") and CC:BottomRoom()
	and PW > 292, PW)
-- the drag: near the bottom left of the bars, the bars' top line glows on their left half; let go, on top there
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor(150 - r[1], -(r[2]) + 20)
p:GetScript("OnUpdate")(p)
local gr = Rect(glow)
check("room: dragged near the bottom left of the bars, their top line glows on its left half", glow:IsShown() and glow.side == "bottom"
	and glow.lift == 45 and Near(gr[1], 300, 0.5) and Near(gr[3], 600, 0.5) and Near(gr[2], 45, 0.5) and glow:GetHeight() == 4,
	gr and string.format("%.1f %.1f %.1f", gr[1], gr[2], gr[3]))
p:GetScript("OnDragStop")(p)
check("  let go there: on top of the bars on their left", db.panel.edge == "bottom" and db.panel.bottomSide == "left" and OnTopOK(45, 300, 900)
	and not glow:IsShown(), string.format("%.1f %.1f", Rect(p)[1], Rect(p)[2]))
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor(30 - r[1], -(r[2]) + 200)
p:GetScript("OnUpdate")(p)
check("  near the left edge instead: the left edge glows", glow:IsShown() and glow.side == "left" and glow.lift == 0, glow.side)
p:GetScript("OnDragStop")(p)
check("  and it docks there", db.panel.edge == "left" and Near(Rect(p)[1], 0, 0.5))
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor(940 - r[1], -(r[2]) + 20)
p:GetScript("OnUpdate")(p)
check("room: near the bottom right of the bars (room there), beside them glows", glow:IsShown() and glow.side == "bottom"
	and Near(glow.from, 908, 0.5) and glow.lift == 0 and Near(Rect(glow)[2], 0, 0.5))
p:GetScript("OnDragStop")(p)
check("  and docks beside them", db.panel.edge == "bottom" and db.panel.bottomSide == "right" and Rect(p)[1] >= 908 - 0.5
	and Near(Rect(p)[2], 0, 0.5) and p.onBars == false)
-- the gear: nothing greyed, no "no room" tip; each side's choice picks beside or on top by that side's room
CC:TogglePanelSettings()
s = CC.panelSettings
local sideRow = s.rows.bottomSide
local leftB, rightB = sideRow.buttons[1], sideRow.buttons[2]
local botB = s.rows.edge.buttons[3]
check("room: the gear never greys a choice, no tip on them", leftB:GetAlpha() == 1 and rightB:GetAlpha() == 1 and botB:GetAlpha() == 1
	and not leftB.cdcTip and not rightB.cdcTip and not botB.cdcTip and s.rowLabels.bottomSide:GetText() == "Beside the action bars")
leftB:GetScript("OnClick")(leftB)
check("room: Left of the bars (no room there): on top of the bars, from their left end", db.panel.bottomSide == "left"
	and db.panel.along == nil and OnTopOK(45) and Near(Rect(p)[1], 300, 0.5), Rect(p)[1])
rightB:GetScript("OnClick")(rightB)
check("  Right of the bars (room there): beside them, snug", db.panel.bottomSide == "right" and Near(Rect(p)[1], 908, 0.5)
	and Near(Rect(p)[2], 0, 0.5) and p.onBars == false, Rect(p)[1])
s.rows.edge.buttons[1]:GetScript("OnClick")(s.rows.edge.buttons[1])
db.panel.bottomSide = "left"
botB:GetScript("OnClick")(botB)
check("room: Sits on Bottom keeps the saved side (left): on top of the bars there", db.panel.edge == "bottom"
	and db.panel.bottomSide == "left" and OnTopOK(45, 300))
s:Hide()
check("room: CC:SetPanelEdge(\"bottom\", side) is never refused", CC:SetPanelEdge("bottom", "right") ~= false and db.panel.bottomSide == "right"
	and p.onBars == false and CC:SetPanelEdge("bottom", "left") ~= false and p.onBars == true)
-- the slide by the CDC tab: along the bars' top line, clamped to their span, never off it; pulled 60 up, loose
local openBefore2 = db.panel.open
db.panel.open = {}
Layout()
tab = CC.panelEdgeTab
DragWidget(tab, 100, 0)
check("room: on top, the tab slides it along the bars' top", Near(Rect(p)[1], 400, 1) and Near(Rect(p)[2], 47, 0.5)
	and Near(db.panel.along, 400, 1) and db.panel.edge == "bottom", Rect(p)[1])
DragWidget(tab, 2000, 0)
check("  clamped to the bars' span: its right at their right end", Near(Rect(p)[3], 900, 1) and Near(Rect(p)[2], 47, 0.5), Rect(p)[3])
DragWidget(tab, -3000, -40)
check("  and their left end, never off their top (pushed down it stays on it)", Near(Rect(p)[1], 300, 1) and Near(Rect(p)[2], 47, 0.5)
	and db.panel.edge == "bottom", string.format("%.1f %.1f", Rect(p)[1], Rect(p)[2]))
r = Rect(p)
DragWidget(tab, 20, 80)
r3 = Rect(p)
check("  pulled 60 up off the bars' top it comes loose where the cursor took it", db.panel.edge == "loose" and db.panel.lastEdge == "bottom"
	and Near(r3[1], r[1] + 20, 1) and Near(r3[4], r[4] + 80, 1), r3[1])
-- bars wider than the screen: clamped to the screen
oneBar:SetSize(SCREEN_W + 40, 45)
oneBar:ClearAllPoints()
oneBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -20, 0)
CC:SetPanelEdge("bottom", "right")
check("room: bars wider than the screen: on top, the right side ends at the screen's right", p.onBars == true
	and Near(Rect(p)[3], SCREEN_W, 1) and Near(Rect(p)[2], 47, 0.5), Rect(p)[3])
DragWidget(CC.panelEdgeTab, -3000, 0)
check("  slid all the way: the screen's left, not the bars' end off it", Near(Rect(p)[1], 0, 1), Rect(p)[1])
oneBar:SetSize(600, 45)
oneBar:ClearAllPoints()
oneBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 300, 0)
db.panel.open = openBefore2
-- the panel's scale rechecks it: at 80% the left has room, beside the bars there; back at 100%, on top again
CC:SetPanelEdge("bottom", "left")
CC:SetPanelScale(0.8)
Layout()
check("room: the panel's scale rechecks it: at 80% the left has room, beside the bars there", CC:BottomRoom("left")
	and p.onBars == false and Rect(p)[3] <= 300 - 8 + 0.5 and Near(Rect(p)[2], 0, 0.5), Rect(p)[3])
CC:SetPanelScale(1)
Layout()
check("  at 100% on top of them again", p.onBars == true and Near(Rect(p)[2], 47, 0.5))
oneBar:Hide()
-- both sides: Forever's Modern layout (main bar 95..657, micro menu 662..937, bags 944..1259, top 47)
local fm = BarAt("MainActionBar", 95, 2, 562, 45)
local fmm = BarAt("MicroMenuContainer", 662, 6, 275, 40)
local fbg = BarAt("BagsBar", 944, 2, 315, 40)
-- an old bottom save (from before this fix: right, along 1000): on top of the bars on its side, along clamped, the save kept
db.panel.edge, db.panel.bottomSide, db.panel.along, db.panel.away = "bottom", "right", 1000, false
CC:PlaceOnePanel()
Layout()
r = Rect(p)
check("room: both sides: an old bottom save sits on top of the bars on its side, the save kept", not CC:BottomRoom()
	and db.panel.edge == "bottom" and db.panel.bottomSide == "right" and db.panel.along == 1000 and OnTopOK(47, 95, 1259)
	and Near(r[3], 1259, 1), string.format("%.1f %.1f", r[1], r[2]))
db.panel.along = nil
CC:PlaceOnePanel()
check("  its default spot on the right: ending at the bars' right end", Near(Rect(p)[3], 1259, 1), Rect(p)[3])
CC:SetPanelEdge("bottom", "left")
check("  on the left: from the bars' left end", OnTopOK(47) and Near(Rect(p)[1], 95, 1), Rect(p)[1])
CC:TogglePanelSettings()
s = CC.panelSettings
check("room: both sides: the gear offers Bottom and both sides, the bars' row shown", s.rows.edge.buttons[3]:GetAlpha() == 1
	and s.rows.edge.buttons[3].on and s.rows.bottomSide:IsShown() and s.rows.bottomSide.buttons[1]:GetAlpha() == 1
	and s.rows.bottomSide.buttons[2]:GetAlpha() == 1)
s:Hide()
-- dragged near the bars' right half: their top line glows there; dropped, on top of them on the right
p:GetScript("OnDragStart")(p)
r = Rect(p)
MoveCursor(1000 - r[1], -(r[2]) + 60)
p:GetScript("OnUpdate")(p)
gr = Rect(glow)
check("room: both sides: dragged over the bars' right half, its top line glows there", glow:IsShown() and glow.side == "bottom"
	and glow.lift == 47 and Near(gr[1], 677, 0.5) and Near(gr[3], 1259, 0.5) and Near(gr[2], 47, 0.5),
	gr and string.format("%.1f %.1f %.1f", gr[1], gr[2], gr[3]))
p:GetScript("OnDragStop")(p)
check("  let go: on top of the bars on the right, at that spot", db.panel.edge == "bottom" and db.panel.bottomSide == "right"
	and OnTopOK(47, 95, 1259) and Near(Rect(p)[1], math.min(1000, 1259 - PW), 1), Rect(p)[1])
-- the orb's first place: above the up tab, on top of the bars too
db.panel.orb = nil
p.orb:GetScript("OnClick")(p.orb)
local orB, trB = Rect(orb), Rect(CC.panelEdgeTab)
check("room: on top of the bars, the orb's first place above the up tab", db.panel.foldedFrom == "bottom" and orb:IsShown()
	and Near(orB[1], trB[1], 1.5) and Near(orB[2], trB[4] + 4, 1.5), string.format("%.1f %.1f", orB[2], trB[4]))
orb:GetScript("OnMouseDown")(orb)
orb:GetScript("OnClick")(orb)
check("  a click opens it on top of the bars again", db.panel.edge == "bottom" and p:IsShown() and OnTopOK(47))
-- a smaller UI scale (the screen wider in UI units): room right of the bars, beside them; back, on top again
SetUIScale(0.64)
FireEvent("UI_SCALE_CHANGED")
RunTimers()
r = Rect(p)
check("room: UI_SCALE_CHANGED rechecks it: room right of the bars, beside them there", CC:BottomRoom("right")
	and p.onBars == false and p.cdcLook.flush == "bottom" and Near(r[2], 0, 0.5) and r[1] >= (1259 + 8) * 0.64 - 1, r[1])   -- screen units at 0.64
SetUIScale(1)
FireEvent("DISPLAY_SIZE_CHANGED")
RunTimers()
check("  DISPLAY_SIZE_CHANGED too: no room again, on top of the bars on the right", not CC:BottomRoom() and p.onBars == true
	and db.panel.edge == "bottom" and db.panel.bottomSide == "right" and OnTopOK(47, 95, 1259))
-- the bars change (hidden): room again on the panel's own refresh, beside them
fbg:Hide(); fmm:Hide(); fm:Hide()
Layout()
check("room: the bars hidden: the panel's refresh puts it beside them (the screen's bottom)", CC:BottomRoom() and p.onBars == false
	and p.cdcLook.flush == "bottom" and Near(Rect(p)[2], 0, 0.5) and db.panel.edge == "bottom")
for _, n in ipairs(CC.ACTION_BAR_FRAMES) do _G[n] = savedBars[n] end
CC:SetPanelEdge("left")
Layout()

---------------------------------------------------------------- Blizzard's raid frame manager on the left edge
-- Blizzard_CompactRaidFrameManager.lua (Mainline): collapsed at TOPLEFT -200, -140, 222 x 275 (a 22-unit tab from
-- 140 to 415 down); the docked panel steps aside only where that tab is beside it (the owner's walk, 26 Nov).
do
	local saved = _G.CompactRaidFrameManager
	local m = CreateFrame("Frame", "CompactRaidFrameManager", UIParent)
	m:SetSize(222, 275)
	m:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -200, -140)
	m:Show()
	db.panel.along = nil
	CC:SetPanelEdge("left")
	Layout()
	check("raid manager: beside the docked panel (30% down overlaps its 140..415): the panel starts past its tab",
		Near(Rect(p)[1], 22, 0.6), Rect(p)[1])
	local openBefore3 = db.panel.open
	db.panel.open = {}   -- every part folded: the panel short enough to sit wholly below the tab
	CC:RefreshOnePanel(true)
	db.panel.along = 430   -- the panel's top below the tab's bottom (415)
	CC:PlaceOnePanel()
	Layout()
	check("raid manager: the panel below its tab stays flush on the screen's edge",
		Rect(p)[4] <= SCREEN_H - 415 + 0.5 and Near(Rect(p)[1], 0, 0.6), Rect(p)[1] .. " top " .. Rect(p)[4])
	db.panel.open = openBefore3
	CC:RefreshOnePanel(true)
	m:Hide()
	db.panel.along = nil
	CC:PlaceOnePanel()
	Layout()
	check("raid manager: hidden, the panel is flush on the edge", Near(Rect(p)[1], 0, 0.6), Rect(p)[1])
	_G.CompactRaidFrameManager = saved
	CC:PlaceOnePanel()
	Layout()
end

---------------------------------------------------------------- profiles carry the style
CC:ApplyProfile({ panel = { mode = "separate" } })
check("profile: a profile in Separate puts the windows back", db.panel.mode == "separate" and CC.frame:GetParent() == UIParent)
CC:ApplyProfile({ panel = { mode = "panel", width = "wide" } })
check("profile: and one in the panel takes them in", CC.frame:GetParent() == clip and math.abs(p:GetWidth() - 404) < 0.5)

check("no Lua errors", #ERRORS == 0, ERRORS[1])
OUT(string.format("RESULT onepanel %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
