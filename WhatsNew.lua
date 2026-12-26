-- The What's New window (CooldownTimeline3's welcome / What's new window, CDTL3.lua CreateFirstRunFrame, drawn
-- with CDC's own kit and look, Essentials.lua).
--
-- - What it shows, top to bottom: the title row (CooldownCollaborator, the version, the kit close button; drag
--   it anywhere, clamped to the screen, DIALOG strata, Escape closes it), "New in <version>" with the lines of
--   WN.NEW, where to report a problem (the GitHub issues link in a field to copy, or a CurseForge comment), the
--   changelog (WN.CHANGELOG, every version's heading in the game's gold with its lines under it, scrolling), a
--   dim line on what closing does, and Take the tour, Try test mode and Close.
-- - WN.NEW and WN.CHANGELOG stay English on purpose, as CDTL3's changelog does (the README's own words);
--   every other line goes through L[].
-- - When it opens by itself: once per new version, 10 s after login, for a player who has used CDC before
--   (a saved CooldownCollaboratorDB at load, CC.freshInstall false) whose last seen version
--   (db.whatsNewSeen, account-wide like db.tourDone, not in a profile) is older than WN.noticeVersion. A first
--   install gets the tour instead (Tour.lua) and has this version marked seen. In combat it waits for
--   PLAYER_REGEN_ENABLED; during an encounter, test mode, a sample or the tour it tries again 10 s later.
-- - Seen: Take the tour, Try test mode and Close mark it seen (the newer of CC.version and WN.noticeVersion,
--   so a build whose version is behind the notice still counts as read). The X and Escape only hide it: it
--   opens again at the next login, as CDTL3's Yes does.
-- - On demand: /cdc whatsnew and Settings > Getting Started's What's new (CC:ShowWhatsNew), which mark nothing.

local L = CC.L

local WN = {}
CC.WhatsNew = WN

-- An update from a version older than this opens the window once (CDTL3's noticeVersion).
WN.noticeVersion = "2.1"

-- The release WN.NEW describes (the "New in" heading). A patch release keeps it and adds its lines to WN.CHANGELOG.
WN.newVersion = "2.1.0"

-- "New in <version>": short plain sentences, newest first. English by design; edit freely.
WN.NEW = {
    "Every window now sits in one panel, docked on the left, right or bottom edge of the screen, or loose. Drag its title row to move it, or its CDC tab to slide it along its edge.",
    "Raid leaders and assists get a board on the top edge: the boss, Battle Rez and Bloodlust, the raid cooldowns, the plan's next calls and the dead.",
    "The boss part shows the boss you are on or pull next: its picture, health, tonight's attempts and its abilities, counting down to their next cast.",
    "The fight timeline shows the raid's cooldowns over the next three minutes, with a mark where the plan calls each one.",
    "A new plan editor on Settings > Plans: pick any raid or dungeon and a boss, then fill a call for each of its casts, or let Fill it for me do it.",
    "When the roster changes, Before the pull says which plan calls have nobody, and Fix swaps them.",
    "Test mode plays a made-up fight through every open window, solo or in a group. Nothing is sent. Try it below, or with /cdc test.",
    "Rounder window corners, and ElvUI's flat look when ElvUI is loaded.",
}

-- The changelog, newest first: CHANGELOG.md, one entry per "## v<version>" heading (README.md's Changelog
-- lists the same versions). English by design.
WN.CHANGELOG = {
    { version = "2.1.2", lines = {
        "WoW: Forever: the new raids, Hyjal Summit and The Barrow Deeps, are in the boss list, so you can pick them in the plan editor and plan each boss",
        "Fixed: with the Asks tab open, a fight no longer prints \"That waits for the end of the fight.\" in chat when you did nothing. The panel still waits quietly, and only says so when you click, drag or type a command in a fight",
        "Fixed: the plan editor's boss list stopped at 12, so the last bosses of Naxxramas and other long lists couldn't be picked. Scroll the list with the mouse wheel to reach them",
        "Retail: marked for 12.1.7, so it's no longer listed as out of date",
    } },
    { version = "2.1.1", lines = {
        "Test mode's strip at the top of the screen is half again as large, so it's easy to spot, along with its Party, Raid and Edit Mode buttons",
        "Fixed: with WhisperCast: Second Wind's Asks tab on, a roster change, a tab change or opening and closing the panel in a fight no longer causes an \"AddOn tried to call the protected function\" error. The panel's size and showing wait for the fight's end",
    } },
    { version = "2.1.0", lines = {
        "One panel: every window can sit in one panel, docked on the left edge (the start), the right edge, or the bottom by your action bars, or loose. Parts fold open or shut or show as tabs, and you can drag one out to make it its own window. Drag the title row to move it (the edge it would dock on glows), drag its CDC tab to slide it along the edge, or fold it to a small round icon. /cdc separate brings back separate windows",
        "The raid lead board for leaders and assists, on the top edge, with Before the pull in the panel",
        "The boss part: the boss you're on, its health, tonight's attempts and its abilities counting down. CDC learns each boss's casts from your boss mod (/cdc bosstimes)",
        "The fight timeline: the raid's cooldowns over the next three minutes against the plan",
        "A new plan editor: suggestions for every boss cast, Fill it for me, take turns, your best pull, last week's plan, or an Angry Assignments or MRT note. Plan any raid or dungeon before you're there",
        "Roster changes: Before the pull says which plan calls have nobody, and Fix swaps them. An auto swap can do it for you (off by default)",
        "Test mode: a made-up fight through every window, solo or in a group, Party or Raid, with look-alike party and raid frames right where Edit Mode puts yours. Nothing is sent and nothing is saved",
        "A What's New window after each update, and /cdc whatsnew",
        "Rounder window corners, and ElvUI's flat look when ElvUI is loaded",
        "Text size in Settings > Display > Looks makes the rows taller too",
        "The tour and Getting Started know the panel and the board",
        "Fixed: a blank button in the panel's gear pop-up, the plan editor's call row overlapping, and button text running past its button",
        "Fixed: your own cooldowns no longer show twice on CooldownTimeline3's lanes. CooldownTimeline3 tracks yours itself, so Group cooldowns now brings only your group's",
    } },
    { version = "2.0.0", lines = {
        "New main panel: running cooldowns first, ready ones folded per spell, two columns from 10 players, grayed dead and offline players, spell tooltips, click a row to ask, team tabs, rotation numbers and an icon style",
        "New windows and strips: a dead list with a Call button each, an externals strip, a mana strip anyone can Ask from, and a burst line",
        "The Essentials Bar shows the first few providers then \"+N\", with Battle Rez charges, Soulstones and world buffs. A big raid no longer breaks it",
        "Lane View: ready providers line up under each lane, and /cdc nexthit rings what will be back",
        "Ready alerts per spell: a sound, a flash, an icon mid screen or an early warning",
        "Raid plans and rotation order a leader can share, with prompts from BigWigs or DBM timers",
        "Your role (Everything, Basics, Healer, Tank, DPS) or kinds of spells you tick, profiles like every Ace addon's with a Default, export and import, and setups an officer can send",
        "Guild sharing, off by default, with a Guild tab",
        "Settings has six tabs and a Getting Started page that says what each window is for and shows it with sample players, plus a short tour. Windows can show only in combat or at a boss, you can skip rezzers, and there's a lighter mode",
        "The panel, Essentials Bar and Lane View start joined as one block",
        "Ready alert sounds from a list of thirty, with a speaker button on each spell",
        "Warlocks count as Battle Rez providers on Retail and MoP (Soulstone). Paladins and Marksmanship hunters count too, and Retail tracks Intercession",
        "Request Rez says when the raid's rez charges are gone and when the next one is back. Soulstones you place are shared",
        "Many more tracked spells on every client. Retail's older cooldowns and icons match 12.1.5, and Demonic Gateway is no longer tracked",
        "Group sync is gentler and fills in joiners and /reloads. Old copies of the addon still work",
        "New commands: /cdc lastpull, /cdc post, /cdc report, /cdc tour and /cdc nexthit. /cdc roster speaks plain words",
        "Translation support, with a phrase table for ten languages besides English",
        "A public feed for other addons",
        "Fixed: windows close when you leave the group",
        "Fixed: Request Rez uses the group's own channel and only names a dead friendly player",
        "Fixed: the flask and food count no longer counts you twice in a raid",
        "Fixed: on WoW: Forever, messages from groupmates whose names carry a surname were ignored, so nobody else seemed to run the addon",
        "Fixed: a ranked spell's tooltip (Rebirth and the like) shows your own rank, not the top one",
    } },
    { version = "1.1.1", lines = {
        "Fixed: you don't show as a ready Battle Rez or Bloodlust before you've learned it. Groupmates who haven't hit the level for it yet don't show either, and they pop in once they ding",
        "Fixed: the Lane view opens when you join a group, if you've turned it on. Turn it on while solo and /cdc lanes tells you it shows up once you're in a group",
    } },
    { version = "1.1.0", lines = {
        "One download now covers Retail, MoP Classic, TBC Anniversary, Classic Era and WoW: Forever",
        "Each client tracks its own spell list, with every rank on Classic Era, TBC Anniversary and WoW: Forever",
        "On Classic Era, TBC Anniversary and MoP Classic, other players' casts are read from the combat log, so your groupmates don't need the addon for their cooldowns to show",
        "No Bloodlust or Heroism lane on Classic Era and WoW: Forever, since they have neither",
        "Flask and food status on every client",
        "Works with CooldownTimeline3 on every client. Group cooldowns can show on CDTL3's lanes (a box in Settings, on by default when CDTL3 is loaded)",
        "Ready-now announcements. When your own tracked spell comes off cooldown it tells the group, so talent-shortened cooldowns don't show long on other people's screens anymore (older versions just ignore it)",
        "Players are tracked by name and realm, so two players with the same name from different realms don't get mixed up",
        "Fixed: Evoker Fury of the Aspects is tracked again (it had the wrong spell ID)",
        "Fixed: the Battle Rez charge timer reads the right value",
        "Fixed: Anti-Magic Zone is 4 minutes",
        "Fixed: a sync that went through doesn't get sent again, and one the game refused gets retried for about half a minute",
        "Fixed: the minimap button sits on the edge of WoW: Forever's bigger minimap, and stays there if the minimap is resized",
        "Fixed: /cdc consumable saves a flask or food at the end as the category",
        "Fixed: sync uses instance chat in instance groups",
        "Interface 120105 (Retail 12.1.5)",
    } },
    { version = "1.0.3", lines = {
        "Live local readiness for Battle-Rez and Bloodlust providers - reads your own charges and cooldown directly now that those values are no longer secret on the player unit in 12.0.7",
        "Minimap button resized to the standard 24px",
    } },
    { version = "1.0.2", lines = {
        "Minimap button and AddOns-list icon using the addon artwork (self-contained gold ring, fixes the off-center tracking-border offset)",
    } },
    { version = "1.0.1", lines = {
        "Built-in consumable tracking - Well Fed and Haste/Crit flask buffs detected automatically",
        "Group flask/food status strip",
        "Spec detection refined via NotifyInspect",
    } },
    { version = "1.0.0", lines = {
        "Initial release: shared cooldown panel (29 tracked spells across 11 classes), roster capability scan, Essentials Bar, Lane View, raid-lead Request Rez, and addon-message sync",
    } },
}

WN.ISSUES_URL = "https://github.com/Nelnamara/CooldownCollaborator/issues"

local W = 520            -- the window's width
local PAD = 16           -- its inner padding
local CW = W - 2 * PAD   -- the content's width
local BULLET = 12        -- a bullet line's indent
local SCROLL_H = 230     -- the changelog's view at its tallest
local SCROLL_MIN = 120   -- and at its shortest (a small screen)
local GOLD = CC.LOOK_COLORS.gold
local DIM = CC.LOOK_COLORS.dim
local LIGHT = CC.LOOK_COLORS.light

local function InCombat()
    return (CC.inCombat or (InCombatLockdown and InCombatLockdown())) and true or false
end

---------------------------------------------------------------- versions

-- "2.0.13" -> { 2, 0, 13 }; a missing or odd part is 0 (CDTL3:LastSeenOlderThan)
local function Parts(v)
    local out = {}
    for piece in (tostring(v or "") .. "."):gmatch("([^%.]*)%.") do
        out[#out + 1] = tonumber(piece:match("^%d+")) or 0
    end
    return out
end

-- true when version a is older than version b, part by part
function WN.Older(a, b)
    local pa, pb = Parts(a), Parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y end
    end
    return false
end

-- What counts as read: the newer of this version and the notice's.
function WN.SeenMark()
    local v = CC.version or "0"
    if WN.Older(v, WN.noticeVersion) then return WN.noticeVersion end
    return v
end

-- Has this account seen the notice? (no saved version: never)
function CC:WhatsNewSeen()
    local seen = self.db and self.db.whatsNewSeen
    return type(seen) == "string" and not WN.Older(seen, WN.noticeVersion)
end

function CC:MarkWhatsNewSeen()
    if self.db then self.db.whatsNewSeen = WN.SeenMark() end
end

---------------------------------------------------------------- text heights

local function FontSize(fs)
    local ok, _, size = pcall(fs.GetFont, fs)
    size = ok and tonumber(size) or nil
    return (size and size > 0) and size or 10
end

-- A number from one of a font string's measuring calls, or 0.
local function Measure(fs, method)
    local fn = fs[method]
    if type(fn) ~= "function" then return 0 end
    local ok, v = pcall(fn, fs)
    return (ok and type(v) == "number") and v or 0
end

-- A wrapped line's height at width w: the game's own when it says more than one line, else as many lines as
-- its one-line width needs (GetUnboundedStringWidth, else GetStringWidth), so a long line never runs into the next.
local function TextHeight(fs, w)
    local lineH = math.ceil(FontSize(fs) * 1.3)
    local game = Measure(fs, "GetStringHeight")
    if game > lineH * 1.5 then return math.ceil(game) end
    local long = Measure(fs, "GetUnboundedStringWidth")
    if long <= 0 then long = Measure(fs, "GetStringWidth") end
    local lines = math.max(1, math.ceil(long / math.max(1, w) - 0.001))
    return math.max(math.ceil(game), lines * lineH)
end

local function NewText(parent, font, c)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    if c then fs:SetTextColor(c[1], c[2], c[3], 1) end
    return fs
end

-- Places fs at (x, y) on parent, width w, its height its text's; returns the y under it.
local function Put(fs, parent, x, y, w)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w)
    local h = TextHeight(fs, w)
    fs:SetHeight(h)
    return y - h
end

-- A bullet line: a dot and its text beside it. Returns the y under it.
local function PutBullet(item, parent, x, y, w)
    item.dot:ClearAllPoints()
    item.dot:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    item.dot:SetSize(BULLET, TextHeight(item.dot, BULLET))
    return Put(item.text, parent, x + BULLET, y, w - BULLET)
end

local function NewBullet(parent, text)
    local item = { dot = NewText(parent, "GameFontHighlightSmall", GOLD), text = NewText(parent, "GameFontHighlightSmall", LIGHT) }
    item.dot:SetText("-")
    item.text:SetText(text)
    return item
end

---------------------------------------------------------------- the window

local function Build()
    local f = CreateFrame("Frame", "CCWhatsNew", UIParent, CC.BackdropTemplate)
    f:SetSize(W, 560)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(wd) wd:StartMoving() end)
    f:SetScript("OnDragStop", function(wd) wd:StopMovingOrSizing() end)
    local fill = CC.LOOK_WINDOW_FILL
    CC:RoundLook(f, 0.33, 0.64, 1, fill[1], fill[2], fill[3], 1)   -- the window style, as Settings (Essentials.lua)
    tinsert(UISpecialFrames, "CCWhatsNew")   -- Escape hides it (not marked seen)

    -- the title row, as Settings': the name in gold, the version dim, the close title button
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    f.title:SetText("CooldownCollaborator")
    f.ver = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.ver:SetPoint("LEFT", f.title, "RIGHT", 6, 0)
    f.ver:SetTextColor(DIM[1], DIM[2], DIM[3], 1)
    f.closeX = CC:NewTitleButton(f, "close", L["Close"])
    f.closeX:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -6)
    f.closeX:SetScript("OnClick", function() f:Hide() end)

    -- New in <version>
    f.newHead = NewText(f, "GameFontNormal", GOLD)
    f.newLines = {}
    for i, text in ipairs(WN.NEW) do f.newLines[i] = NewBullet(f, text) end

    -- where to report a problem: the link in a field to copy (it can't be changed: it puts itself back)
    f.reportText = NewText(f, "GameFontHighlightSmall", LIGHT)
    f.reportText:SetText(L["Found a problem or have an idea? Open an issue on GitHub (click the link, then Ctrl+C to copy it), or leave a comment on CurseForge."])
    f.link = CC:NewEditBox(f, CW, 20)
    f.link:SetText(WN.ISSUES_URL)
    f.link:SetScript("OnTextChanged", function(e, user) if user then e:SetText(WN.ISSUES_URL); e:HighlightText() end end)
    f.link:SetScript("OnEditFocusGained", function(e) e:HighlightText() end)
    f.link:SetScript("OnMouseUp", function(e) e:SetFocus(); e:HighlightText() end)
    f.link:SetScript("OnEscapePressed", function(e) e:ClearFocus(); f:Hide() end)

    -- the changelog: a `.pe-in` field with the kit's scroll, as the copy box (Setups.lua)
    f.logHead = NewText(f, "GameFontNormal", GOLD)
    f.logHead:SetText(L["Changelog"])
    f.logField = CC:NewFieldBox(f)
    f.scroll = CC:NewScroll(f.logField)
    f.scroll:SetPoint("TOPLEFT", f.logField, "TOPLEFT", 8, -6)
    f.scroll:SetPoint("BOTTOMRIGHT", f.logField, "BOTTOMRIGHT", -3, 6)
    local child = f.scroll.child
    f.logItems = {}
    for _, entry in ipairs(WN.CHANGELOG) do
        local head = NewText(child, "GameFontNormal", GOLD)
        local lines = {}
        for i, text in ipairs(entry.lines) do lines[i] = NewBullet(child, text) end
        f.logItems[#f.logItems + 1] = { entry = entry, head = head, lines = lines }
    end

    -- what closing does, then the buttons
    f.hint = NewText(f, "GameFontHighlightSmall", DIM)
    f.hint:SetText(L["Close marks it as read. Closing it with the X or Escape shows it again at your next login."])
    f.tourBtn = CC:NewButton(f, L["Take the tour"])
    f.tourBtn:SetScript("OnClick", function()
        CC:MarkWhatsNewSeen()
        f:Hide()
        CC:StartTour(true)
    end)
    f.testBtn = CC:NewButton(f, L["Try test mode"])
    f.testBtn:SetScript("OnClick", function()
        CC:MarkWhatsNewSeen()
        f:Hide()
        -- as /cdc test starts it (TestMode.lua); already on, it keeps running
        if not CC:TestModeOn() then CC:StartTestMode() end
    end)
    f.closeBtn = CC:NewButton(f, L["Close"])
    f.closeBtn:SetScript("OnClick", function()
        CC:MarkWhatsNewSeen()
        f:Hide()
    end)

    f.Layout = WN.Layout
    CC:OnLookChanged(function() if f:IsShown() then WN.Layout(f) end end)
    return f
end

-- Lays the window out top to bottom from its texts' heights (the version, the Looks' fonts and the screen
-- may have changed since it was last shown). Kept in f.rows: { name, top, bottom } for each block.
function WN.Layout(f)
    local version = CC.version or ""
    f.ver:SetText(version)
    f.newHead:SetText(string.format(L["New in %s"], WN.newVersion or version))
    local rows = {}
    local function Row(name, top, bottom) rows[#rows + 1] = { name = name, top = top, bottom = bottom } end

    local y = -40
    local top = y
    y = Put(f.newHead, f, PAD, y, CW)
    Row("newHead", top, y)
    y = y - 6
    for i, item in ipairs(f.newLines) do
        top = y
        y = PutBullet(item, f, PAD, y, CW)
        Row("new" .. i, top, y)
        y = y - 4
    end
    y = y - 8
    top = y
    y = Put(f.reportText, f, PAD, y, CW)
    Row("reportText", top, y)
    y = y - 4
    f.link.field:ClearAllPoints()
    f.link.field:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    f.link.field:SetSize(CW, 20)
    Row("link", y, y - 20)
    y = y - 20 - 12
    top = y
    y = Put(f.logHead, f, PAD, y, CW)
    Row("logHead", top, y)
    y = y - 4
    local logTop = y

    -- the foot, from the bottom: the buttons 14 up, the hint above them
    local BTN_Y = 14
    f.tourBtn:ClearAllPoints()
    f.tourBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, BTN_Y)
    f.testBtn:ClearAllPoints()
    f.testBtn:SetPoint("LEFT", f.tourBtn, "RIGHT", 8, 0)
    f.closeBtn:ClearAllPoints()
    f.closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, BTN_Y)
    f.hint:SetWidth(CW)
    local hintH = TextHeight(f.hint, CW)
    local footH = BTN_Y + 16 + 8 + hintH + 8   -- buttons, a gap, the hint, a gap above it

    -- the changelog's view: as tall as SCROLL_H, less when the screen is short
    local screenH = (UIParent and UIParent:GetHeight()) or 768
    local scale = f:GetScale() or 1
    local room = math.floor(screenH / scale - 40) - (-logTop) - footH
    local viewH = math.max(SCROLL_MIN, math.min(SCROLL_H, room))
    f.logField:ClearAllPoints()
    f.logField:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, logTop)
    f.logField:SetSize(CW, viewH)
    Row("changelog", logTop, logTop - viewH)
    local hintTop = logTop - viewH - 8
    Put(f.hint, f, PAD, hintTop, CW)
    Row("hint", hintTop, hintTop - hintH)
    f:SetHeight(-logTop + viewH + footH)

    -- the changelog's own lines, in the scroll's child (its width: the field's, less the scroll's insets and bar)
    local lw = CW - 8 - 3 - 8
    local cy = 0
    for i, item in ipairs(f.logItems) do
        if i > 1 then cy = cy - 10 end
        local v = item.entry.version
        item.head:SetText("v" .. v)
        cy = Put(item.head, f.scroll.child, 0, cy, lw)
        cy = cy - 4
        for _, line in ipairs(item.lines) do
            cy = PutBullet(line, f.scroll.child, 0, cy, lw)
            cy = cy - 3
        end
    end
    f.scroll.child:SetWidth(lw)
    f.scroll:SetContentHeight(-cy + 8)
    f.logWidth = lw
    f.rows = rows
end

-- Opens it (built the first time), at the top of the changelog. Marks nothing.
function CC:ShowWhatsNew()
    local f = self.whatsNewFrame
    if not f then
        f = Build()
        self.whatsNewFrame = f
    end
    f:Show()
    WN.Layout(f)
    f.scroll:SetScroll(0)
    f:Raise()
    return f
end

function CC:HideWhatsNew()
    if self.whatsNewFrame then self.whatsNewFrame:Hide() end
end

---------------------------------------------------------------- by itself, once per new version

-- Opens it now if it is due and nothing is in the way; else waits (combat: its end; the rest: 10 s).
function CC:TryWhatsNew()
    WN.pending = nil
    if not self.db or self:WhatsNewSeen() then return false end
    if self.whatsNewFrame and self.whatsNewFrame:IsShown() then return false end
    if InCombat() then
        WN.pending = true   -- PLAYER_REGEN_ENABLED tries again
        return false
    end
    if self.inEncounter or self.testMode or self.tour or self.sample then
        C_Timer.After(10, function() CC:TryWhatsNew() end)
        return false
    end
    self:ShowWhatsNew()
    return true
end

-- At login: a first install marks this version seen (it gets the tour); an update from before the notice
-- opens the window 10 s later.
function CC:WhatsNewAtLogin()
    if not self.db then return end
    if self.freshInstall then
        self:MarkWhatsNewSeen()
        return
    end
    if self:WhatsNewSeen() then return end
    C_Timer.After(10, function() CC:TryWhatsNew() end)
end

do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" then
            CC:WhatsNewAtLogin()
        elseif WN.pending then
            -- out of combat: CC.inCombat is cleared by the core's own handler, which may run after this one
            C_Timer.After(1, function() CC:TryWhatsNew() end)
        end
    end)
end
