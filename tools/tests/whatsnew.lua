-- The What's New window (WhatsNew.lua): opens once 10 s after login after an upgrade from 2.0.0, not on a first
-- install (which marks it seen), not again after Close, again after the X or Escape; /cdc whatsnew and Getting
-- Started's What's new open it without marking; Take the tour, Try test mode and Close; combat, an encounter and
-- test mode put it off; nothing overlaps and every button label fits at five text sizes and on a short screen;
-- the changelog has every version in README.md and CHANGELOG.md's lines. Each scenario in its own stubbed client, as final.lua does.
-- Works whether CC.version is 2.0.0 or 2.1.0: seen versions are set against WN.noticeVersion, not CC.version.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/whatsnew.lua <toc file>

local OUTPUT = print
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUTPUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end

local all = {}
local FLAVOR
-- a fresh client with this save (nil: a first install); returns its environment, logged in
local function Fresh(db, prep)
	local env = setmetatable({}, { __index = _G })
	env._G = env
	env.loadfile = function(path, mode) return loadfile(path, mode or "t", env) end
	assert(loadfile(HARNESS_DIR .. "/wow.lua", "t", env))()
	FLAVOR = env.FLAVOR
	env.CooldownCollaboratorDB = db
	env.COMBAT = false
	env.InCombatLockdown = function() return env.COMBAT end
	-- SetFrameStrata is kept on the What's New frame so its strata can be read
	local realCreate = env.CreateFrame
	env.CreateFrame = function(otype, name, ...)
		local f = realCreate(otype, name, ...)
		if name == "CCWhatsNew" then
			rawset(f, "SetFrameStrata", function(s, v) rawset(s, "__strata", v) end)
			rawset(f, "GetFrameStrata", function(s) return rawget(s, "__strata") end)
		end
		return f
	end
	if prep then prep(env) end
	env.LoadTOC(HARNESS_TOCFILE)
	for id, d in pairs(env.CC.SpellData) do
		env.SPELLINFO[id] = { d.name, d.icon }
		for _, r in ipairs(d.ranks or {}) do env.SPELLINFO[r] = { d.name, d.icon } end
	end
	env.Login()
	all[#all + 1] = env
	return env
end
local function Errors()
	local n = 0
	for _, c in ipairs(all) do n = n + #c.ERRORS end
	return n
end
local function FirstError()
	for _, c in ipairs(all) do if c.ERRORS[1] then return c.ERRORS[1] end end
end
local function Shown(env) return env.CC.whatsNewFrame ~= nil and env.CC.whatsNewFrame:IsShown() end
local function Click(b) b.__scripts.OnClick(b) end
-- an upgrade from 2.0.0 that has had its tour
local function Upgrade() return { whatsNewSeen = "2.0.0", tourDone = true } end
-- the next login, as the game would run it for this save
local function NextLogin(env) env.CC:WhatsNewAtLogin() end

OUTPUT(string.format("[whatsnew %s]", HARNESS_TOCFILE))

---------------------------------------------------------------- an upgrade from 2.0.0: once, 10 s after login
do
	local c = Fresh(Upgrade())
	local CC, WN = c.CC, c.CC.WhatsNew
	check("loads and logs in without errors", #c.ERRORS == 0, c.ERRORS[1])
	check("the notice version is 2.1", WN.noticeVersion == "2.1", WN.noticeVersion)
	check("an upgrade is not a first install", CC.freshInstall == false)
	check("2.0.0 is older than the notice", WN.Older("2.0.0", WN.noticeVersion) and not WN.Older("2.1.0", WN.noticeVersion)
		and not WN.Older("2.1", WN.noticeVersion) and WN.Older("2.0.13", "2.1") and not WN.Older("2.10", "2.9"))
	check("not at once at login", not Shown(c))
	c.Advance(9)
	check("not before 10 s", not Shown(c))
	c.Advance(2)
	check("upgrade from 2.0.0: it opens 10 s after login", Shown(c))
	check("opening by itself marks nothing", CC.db.whatsNewSeen == "2.0.0", CC.db.whatsNewSeen)
	local f = CC.whatsNewFrame
	check("the window: DIALOG strata, clamped, movable, dragged with the left button", f:GetFrameStrata() == "DIALOG"
		and f:IsClampedToScreen() and f:IsMovable() and f.__dragButtons and f.__dragButtons[1] == "LeftButton")
	local inSpecial = false
	for _, n in ipairs(c.UISpecialFrames) do if n == "CCWhatsNew" then inSpecial = true end end
	check("Escape closes it (UISpecialFrames)", inSpecial)
	check("the title row: CooldownCollaborator and the version", f.title:GetText() == "CooldownCollaborator"
		and f.ver:GetText() == CC.version)
	check("the kit close button (title button, close glyph)", f.closeX.iconKey == "close")
	check("New in <version>", f.newHead:GetText() == string.format(CC.L["New in %s"], WN.newVersion), f.newHead:GetText())
	check("6 to 9 new lines, each drawn", #WN.NEW >= 6 and #WN.NEW <= 9 and #f.newLines == #WN.NEW
		and f.newLines[1].text:GetText() == WN.NEW[1], #WN.NEW)
	check("the issues link in a field, and CurseForge named", f.link:GetText() == "https://github.com/Nelnamara/CooldownCollaborator/issues"
		and f.reportText:GetText():find("CurseForge", 1, true) ~= nil)
	-- the link can't be typed over
	f.link:SetText("oops")
	f.link.__scripts.OnTextChanged(f.link, true)
	check("the link puts itself back when typed over", f.link:GetText() == WN.ISSUES_URL)
	check("the hint above the buttons says what closing does", f.hint:GetText() == CC.L["Close marks it as read. Closing it with the X or Escape shows it again at your next login."])

	-- the X: hidden, not seen, so the next login opens it again
	Click(f.closeX)
	check("the X hides it", not Shown(c))
	check("the X does not mark it seen", CC.db.whatsNewSeen == "2.0.0")
	NextLogin(c)
	c.Advance(11)
	check("after the X: it opens again at the next login", Shown(c))
	-- Escape (UISpecialFrames hides the frame): the same
	f:Hide()
	NextLogin(c)
	c.Advance(11)
	check("after Escape: it opens again at the next login", Shown(c))

	-- Close: seen, and not again
	Click(f.closeBtn)
	check("Close hides it", not Shown(c))
	check("Close marks it seen (not older than the notice)", CC:WhatsNewSeen() and not WN.Older(CC.db.whatsNewSeen, WN.noticeVersion)
		and not WN.Older(CC.db.whatsNewSeen, CC.version), CC.db.whatsNewSeen)
	NextLogin(c)
	c.Advance(30)
	check("after Close: not again at the next login", not Shown(c))

	-- on demand: /cdc whatsnew opens it and marks nothing
	CC.db.whatsNewSeen = "2.0.0"
	c.SlashCmdList["COOLDOWNCOLLABORATOR"]("whatsnew")
	check("/cdc whatsnew opens it", Shown(c))
	check("/cdc whatsnew marks nothing", CC.db.whatsNewSeen == "2.0.0")
	check("/cdc whatsnew: the changelog from its top", f.scroll.offset == 0)
	f.scroll:SetScroll(200)
	f:Hide()
	CC:ShowWhatsNew()
	check("opened again, the changelog from its top", f.scroll.offset == 0)
	f:Hide()
	-- Getting Started's What's new, beside Take the tour
	CC:OpenOptions()
	local sp = CC.startPage
	check("Getting Started: a What's new kit button right of Take the tour", sp.newsBtn and sp.newsBtn:GetText() == CC.L["What's new"]
		and select(2, sp.newsBtn:GetPoint(1)) == sp.tourBtn and select(2, sp.reportBtn:GetPoint(1)) == sp.newsBtn)
	Click(sp.newsBtn)
	check("Getting Started's What's new opens it and marks nothing", Shown(c) and CC.db.whatsNewSeen == "2.0.0")
	f:Hide()
	CC.optionsFrame:Hide()
end

---------------------------------------------------------------- a first install: no window, marked seen
do
	local c = Fresh(nil)
	local CC = c.CC
	check("first install: known as one", CC.freshInstall == true)
	check("first install: marked seen at login", CC:WhatsNewSeen() and type(CC.db.whatsNewSeen) == "string", CC.db.whatsNewSeen)
	c.Advance(30)
	check("first install: it does not open", not Shown(c))
	check("first install: the tour is still owed (db.tourDone unset)", not CC.db.tourDone)
	check("first install: the seen version is not in a profile", (function()
		for _, k in ipairs(CC.PROFILE_KEYS or {}) do if k == "whatsNewSeen" then return false end end
		return true
	end)())
	-- a save from before this window (no seen version at all) counts as older
	local d = Fresh({ tourDone = true })
	d.Advance(11)
	check("a save with no seen version: it opens", Shown(d))
end

---------------------------------------------------------------- the three buttons
do
	local c = Fresh(Upgrade())
	local CC = c.CC
	c.Advance(11)
	local f = CC.whatsNewFrame
	local tourArg
	local realTour = CC.StartTour
	CC.StartTour = function(self, manual) tourArg = manual; return realTour(self, manual) end
	Click(f.tourBtn)
	check("Take the tour: closes it", not Shown(c))
	check("Take the tour: marks it seen", CC:WhatsNewSeen())
	check("Take the tour: CC:StartTour(true)", tourArg == true and CC.tour ~= nil)
	CC:EndTour()

	CC.db.whatsNewSeen = "2.0.0"
	CC:ShowWhatsNew()
	Click(f.testBtn)
	check("Try test mode: closes it and marks it seen", not Shown(c) and CC:WhatsNewSeen())
	check("Try test mode: test mode runs", CC:TestModeOn())
	CC.db.whatsNewSeen = "2.0.0"
	CC:ShowWhatsNew()
	Click(f.testBtn)
	check("Try test mode while it runs: it keeps running", CC:TestModeOn())
	CC:StopTestMode()

	CC.db.whatsNewSeen = "2.0.0"
	CC:ShowWhatsNew()
	Click(f.closeBtn)
	check("Close: closes it and marks it seen", not Shown(c) and CC:WhatsNewSeen())
	check("buttons: no errors", #c.ERRORS == 0, c.ERRORS[1])
end

---------------------------------------------------------------- combat, an encounter, test mode
do
	local c = Fresh(Upgrade())
	local CC = c.CC
	c.COMBAT = true
	c.FireEvent("PLAYER_REGEN_DISABLED")
	c.Advance(11)
	check("in combat at 10 s: it waits", not Shown(c) and CC.WhatsNew.pending == true)
	c.Advance(60)
	check("still in combat: still waiting", not Shown(c))
	c.COMBAT = false
	c.FireEvent("PLAYER_REGEN_ENABLED")
	c.Advance(2)
	check("combat over: it opens", Shown(c))
	check("combat over: still not marked seen", CC.db.whatsNewSeen == "2.0.0")
	CC.whatsNewFrame:Hide()

	CC.inEncounter = true
	NextLogin(c)
	c.Advance(11)
	check("during an encounter: it waits", not Shown(c))
	CC.inEncounter = false
	c.Advance(11)
	check("after the encounter: it opens", Shown(c))
	CC.whatsNewFrame:Hide()

	CC:StartTestMode()
	NextLogin(c)
	c.Advance(11)
	check("during test mode: it waits", not Shown(c))
	CC:StopTestMode()
	c.Advance(11)
	check("test mode over: it opens", Shown(c))
	check("combat and waits: no errors", #c.ERRORS == 0, c.ERRORS[1])
end

---------------------------------------------------------------- layout: five text sizes, a short screen
do
	local c = Fresh(Upgrade())
	local CC = c.CC
	local f = CC:ShowWhatsNew()
	local function Inside(r, fr, pad)
		pad = pad or 0
		return r and fr and r[1] >= fr[1] + pad - 0.01 and r[1] + r[3] <= fr[1] + fr[3] - pad + 0.01
			and r[2] >= fr[2] + pad - 0.01 and r[2] + r[4] <= fr[2] + fr[4] - pad + 0.01
	end
	local function Rect(x) local l, b, w, h = x:GetRect(); if l then return { l, b, w, h } end end
	local function Overlap(a, b)
		return a[1] < b[1] + b[3] - 0.01 and b[1] < a[1] + a[3] - 0.01 and a[2] < b[2] + b[4] - 0.01 and b[2] < a[2] + a[4] - 0.01
	end
	local function Audit(tag)
		local bad = {}
		local fr = Rect(f)
		-- the blocks run top to bottom without touching
		for i = 2, #f.rows do
			if f.rows[i].top > f.rows[i - 1].bottom + 0.01 then bad[#bad + 1] = f.rows[i].name .. " over " .. f.rows[i - 1].name end
		end
		-- every text and the link field inside the window, 12 in from its sides
		local regions = { f.newHead, f.reportText, f.link.field, f.logHead, f.logField, f.hint }
		for _, it in ipairs(f.newLines) do regions[#regions + 1] = it.text; regions[#regions + 1] = it.dot end
		for _, rg in ipairs(regions) do
			if not Inside(Rect(rg), fr, 12) then bad[#bad + 1] = "outside: " .. tostring(rg:GetText() or "field") end
		end
		-- the buttons inside, apart from each other and from the hint, each label within its button
		local btns = { f.tourBtn, f.testBtn, f.closeBtn }
		local hintR = Rect(f.hint)
		for i, b in ipairs(btns) do
			local r = Rect(b)
			if not Inside(r, fr, 12) then bad[#bad + 1] = "button outside: " .. b:GetText() end
			if Overlap(r, hintR) then bad[#bad + 1] = "button on the hint: " .. b:GetText() end
			for j = i + 1, #btns do if Overlap(r, Rect(btns[j])) then bad[#bad + 1] = "buttons overlap: " .. b:GetText() end end
			local textW = b.label:GetStringWidth()
			if textW + 16 > b:GetWidth() + 0.01 or b.label:GetWidth() > b:GetWidth() - 16 + 0.01 then
				bad[#bad + 1] = "label past its button: " .. b:GetText()
			end
		end
		-- the title row: the version right of the name, left of the X
		local titleR, verR, xR = Rect(f.title), Rect(f.ver), Rect(f.closeX)
		if titleR and xR and Overlap(titleR, xR) then bad[#bad + 1] = "title under the X" end
		if not Inside(xR, fr, 4) then bad[#bad + 1] = "the X outside" end
		-- the window on the screen
		local ur = Rect(c.UIParent)
		if fr[4] > ur[4] + 0.01 then bad[#bad + 1] = "taller than the screen" end
		-- the changelog's lines within its width, one under the next
		local lw, prev = f.logWidth, nil
		for _, item in ipairs(f.logItems) do
			for _, fs in ipairs({ item.head, item.lines[1] and item.lines[1].text }) do
				if fs and fs:GetWidth() > lw + 0.01 then bad[#bad + 1] = "changelog line too wide" end
			end
			local _, _, _, _, y = item.head:GetPoint(1)
			if prev and y > prev then bad[#bad + 1] = "changelog heading above the one before" end
			prev = y
			for _, ln in ipairs(item.lines) do
				local _, _, _, x2, y2 = ln.text:GetPoint(1)
				if y2 > prev + 0.01 then bad[#bad + 1] = "changelog line above the one before" end
				if x2 + ln.text:GetWidth() > lw + 0.01 then bad[#bad + 1] = "changelog line past the width" end
				prev = y2 - ln.text:GetHeight()
			end
		end
		check(tag .. ": nothing overlaps, every label inside its button, all inside the window", #bad == 0, bad[1])
	end
	for _, v in ipairs({ 0.8, 0.95, 1, 1.2, 1.4 }) do
		CC:SetLook("text", v)
		CC:ApplyLook()
		f.Layout(f)
		Audit("text size " .. v)
	end
	CC:SetLook("text", 1)
	-- a big UI scale (a short UIParent): the changelog's view shrinks so the window still fits
	c.SetUIScale(1.15)
	f.Layout(f)
	Audit("UI scale 1.15")
	c.SetUIScale(1)
	f.Layout(f)
	check("the changelog scrolls (its content taller than its view)", f.scroll.contentH > f.scroll:GetHeight())
	f.scroll:SetScroll(1e6)
	check("scrolled to its foot: v1.0.0 is the last heading", f.scroll.offset > 0
		and f.logItems[#f.logItems].head:GetText() == "v1.0.0")
	check("layout: no errors", #c.ERRORS == 0, c.ERRORS[1])

	---------------------------------------------------------------- the changelog against README.md
	local readme = HARNESS_READ(HARNESS_SRC .. "/README.md")
	check("README.md read", readme ~= nil)
	if readme then
		readme = readme:gsub("\r\n", "\n")
		local log = readme:match("\n## Changelog\n(.-)\n## ") or ""
		local WN = CC.WhatsNew
		local have = {}
		for i, e in ipairs(WN.CHANGELOG) do have[e.version] = i end
		local versions, unreleased, missing = {}, false, {}
		for head in log:gmatch("\n### ([^\n]+)") do
			local v = head:match("^v(%S+)")
			if v then
				versions[#versions + 1] = v
				if not have[v] then missing[#missing + 1] = v end
			elseif head:match("^Unreleased") then
				unreleased = true
			end
		end
		check("README's changelog lists versions", #versions >= 7, #versions)
		check("every README version is in the changelog table", #missing == 0, table.concat(missing, ", "))
		-- an Unreleased section is the coming version: the table's first entry, newer than every released one
		check("an Unreleased section is the table's first entry, newer than README's newest", not unreleased
			or (WN.CHANGELOG[1] and WN.Older(versions[1], WN.CHANGELOG[1].version)), WN.CHANGELOG[1] and WN.CHANGELOG[1].version)
		local order = true
		for i = 2, #WN.CHANGELOG do
			if not WN.Older(WN.CHANGELOG[i].version, WN.CHANGELOG[i - 1].version) then order = false end
		end
		check("the changelog table runs newest first, down to 1.0.0", order and WN.CHANGELOG[#WN.CHANGELOG].version == "1.0.0")
		local empty = false
		for _, e in ipairs(WN.CHANGELOG) do if #e.lines == 0 then empty = true end end
		check("every version has lines", not empty)
		-- every version has as many lines as CHANGELOG.md (the release notes) gives it
		local md = HARNESS_READ(HARNESS_SRC .. "/CHANGELOG.md")
		check("CHANGELOG.md read", md ~= nil)
		local counts, cur = {}, nil
		for line in ((md or ""):gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do
			local head = line:match("^## v(%S+)")
			if head then
				cur = head
				counts[cur] = 0
			elseif cur and line:match("^%- ") then
				counts[cur] = counts[cur] + 1
			end
		end
		local off = {}
		for _, e in ipairs(WN.CHANGELOG) do
			if counts[e.version] ~= #e.lines then off[#off + 1] = e.version end
		end
		for v in pairs(counts) do if not have[v] then off[#off + 1] = v end end
		check("every version: as many lines as CHANGELOG.md", #off == 0, table.concat(off, ", "))
		local mark = false
		for _, e in ipairs(WN.CHANGELOG) do
			for _, ln in ipairs(e.lines) do if ln:find("`", 1, true) or ln:find("**", 1, true) then mark = true end end
		end
		check("no Markdown marks in the changelog lines", not mark)
	end
end

OUTPUT(string.format("RESULT whatsnew %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, Errors()))
if FirstError() then OUTPUT("first error: " .. FirstError()) end
