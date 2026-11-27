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

-- The changelog, newest first: README.md's Changelog, one entry per "### v<version>" heading (an
-- "### Unreleased" section goes in as the coming version's number). English by design.
WN.CHANGELOG = {
    { version = "2.1.0", lines = {
        "One panel: every window now sits in one panel, docked on the left edge of the screen at the start, each part folding open or shut (or as tabs), in a narrow, normal or wide width, docked or loose. Drag a part out by its grip to make it its own window and drop it back near the panel; the panel's gear picks what shows for a raid member and for a leader. /cdc separate (or the gear's Style) brings back today's separate windows, and /cdc panel puts them in one panel again. Upgrading players start in the one panel too",
        "The raid lead board, for the group's leader and assists: a board on the top edge with the boss, Battle Rez and Bloodlust, the raid cooldowns (click one to ask), the plan's next calls with Post plan and Edit plan, and the dead with a Call button each. Pull it off the edge or put it away to its tab; /cdc lead or a right-click on the minimap button opens it. In the panel, leaders also get Raid lead and Before the pull (flask, food, rez, lust, the ready check, the plan, and plan calls that have nobody)",
        "The boss part: the boss you are on or pull next, its picture, health, tonight's attempts (from DBM, BigWigs or CDC's own count) and its abilities from the Adventure Guide, counting down to their next cast",
        "CDC learns each boss's casts from your boss mod's bars, pull after pull, and keeps the night's pulls through a /reload. /cdc bosstimes lists what it learned",
        "The fight timeline: the raid's cooldowns over the next three minutes, with a mark where the plan calls each one, red when it won't be back. With a CooldownTimeline3 that has fight marks (its next release), the plan's calls and the boss's casts also show on its Fight Timeline",
        "A new plan editor on the Plans tab: pick the boss, then fill a call for each of its casts from three suggestions, or let Fill it for me do it, take turns, start from your best pull or last week's plan, or bring in an Angry Assignments or MRT note. Calls that won't be back in time show in red",
        "When the roster changes, Before the pull says which plan calls have nobody and Fix swaps them; an auto swap can do it by itself (off by default). Whoever is swapped in is told, by CDC where they run it, by whisper where they don't",
        "Rounder window corners, and ElvUI's flat look when ElvUI is loaded",
        "The tour and Getting Started know the panel: the tour walks its parts and the board",
        "The panel docks on any edge: the left (the start), the right, or the bottom by the action bars (beside them where that side has room, on top of them where it hasn't, as with WoW: Forever's default bars), or loose. Drag its title row and the edge it would dock on glows; let go to dock there. Drag its CDC tab to slide it along its edge, or pull it off to take it loose. The gear's Sits on row (and, on the bottom, Left of the bars or Right of the bars) and the undock button place it too, and on the bottom its fold arrow folds it to its title row (see Placing the panel)",
        "The raid lead board slides along the top edge: drag it anywhere on the board",
        "Test mode: a made-up 45-second fight in a loop through every open window, solo or in a group, Party or Raid, with look-alike party and raid frames and a button for the game's Edit Mode. Nothing is sent to your group and nothing is saved. Start it from Settings › Getting Started, the panel's gear or /cdc test (see Test mode)",
        "The docked panel starts right of Blizzard's raid frame manager while it shows, and follows it as it opens and closes",
        "Rows grow with Settings › Display › Looks' Text size: the heights in the panel, its parts, loose and Separate windows and the board",
        "American spelling in the addon's text (color, not colour)",
        "The plan editor plans any raid or dungeon before you're there: pick it from the list at its top left, and a plan made there is the boss's plan on every difficulty",
        "Test mode's look-alike party frames show the four others (the game's party frames never show you), and the raid look-alikes sit where Edit Mode keeps your raid frames, in Group 1 to Group 4 columns with role icons, the game's colors, and power bars only when Edit Mode shows them",
        "A What's New window opens once after an update, with this list and the whole changelog; /cdc whatsnew opens it any time, and so does What's new on Settings › Getting Started",
        "Fixed: a blank button in the panel's gear pop-up, the plan editor's call row overlapping, and button text running past its button",
    } },
    { version = "2.0.0", lines = {
        "New main panel, dead list, externals strip, mana strip, burst line, Essentials Bar and Lane View looks (see Features)",
        "Ready alerts (thirty sounds, a speaker on each spell), raid plans, rotation order, teams, Your role cards, Ace-style profiles with a Default, officer setups, guild sharing",
        "Getting Started says what each window is for and shows it with sample players; a first-run tour; the panel, Essentials Bar and Lane View start joined",
        "Settings: six tabs with a Getting Started page, window on/off, combat or boss only, rezzers to skip, lighter mode",
        "Warlocks (Soulstone) are Battle Rez providers on Retail and MoP; Retail tracks Intercession; Request Rez knows when the raid's charges are gone",
        "Many more tracked spells on every client; Retail data matches 12.1.5 and Demonic Gateway is dropped",
        "Group sync format 2: hello, state request, shared charges and Soulstones; late joiners filled in; old copies still understood",
        "New commands: lastpull, post, report, tour, nexthit; /cdc roster in plain words",
        "Fixed: on WoW: Forever, groupmates whose names carry a surname were ignored; a ranked spell's tooltip shows your own rank",
        "Translation support (phrase table, ten languages); public feed for other addons",
        "Fixed: Essentials Bar overflow in raids, windows staying up after leaving the group, minimap drag scale, flask/food double count",
    } },
    { version = "1.1.1", lines = {
        "Fixed: you don't show as a ready Battle Rez or Bloodlust before you've learned it. Groupmates who haven't hit the level for it yet don't show either, and they pop in once they ding",
        "Fixed: the Lane view opens when you join a group, if you've turned it on. Turn it on while solo and /cdc lanes tells you it shows up once you're in a group",
    } },
    { version = "1.1.0", lines = {
        "One download now covers Retail, MoP Classic, TBC Anniversary, Classic Era and WoW: Forever",
        "Each client tracks its own spell list, with every rank on Classic Era, TBC Anniversary and WoW: Forever",
        "On Classic Era, TBC Anniversary and MoP Classic, other players' casts are read from the combat log, so groupmates don't need the addon for their cooldowns to show",
        "No Bloodlust or Heroism lane on Classic Era and WoW: Forever, which have neither",
        "Flask and food status on every client",
        "Works with CooldownTimeline3 on every client: group cooldowns can show on CDTL3's lanes (Settings checkbox, on by default when CDTL3 is loaded)",
        "Ready-now announcements: when your own tracked spell comes off cooldown it tells the group, so talent-shortened cooldowns no longer show long on other clients (older clients ignore it)",
        "Players are keyed by name and realm, so same-named players from different realms no longer clash",
        "Fixed: Evoker Fury of the Aspects is tracked again (it had the wrong spell ID)",
        "Fixed: the Battle Rez charge timer reads the right value",
        "Fixed: Anti-Magic Zone is 4 minutes",
        "Fixed: a sync that went through is no longer sent again, and one the game refused is retried for about half a minute",
        "Fixed: the minimap button sits on the rim of WoW: Forever's larger minimap, and stays there if the minimap is resized",
        "Fixed: /cdc consumable now saves a trailing flask or food as the category",
        "Fixed: sync uses instance chat in instance groups",
        "Interface 120105 (Retail 12.1.5)",
    } },
    { version = "1.0.3", lines = {
        "Live local readiness for Battle-Rez and Bloodlust providers — reads your own charges and cooldown directly now that those values are no longer secret on the player unit in 12.0.7",
        "Minimap button resized to the standard 24px",
    } },
    { version = "1.0.2", lines = {
        "Minimap button and AddOns-list icon using the addon artwork (self-contained gold ring, fixes the off-center tracking-border offset)",
    } },
    { version = "1.0.1", lines = {
        "Built-in consumable tracking — Well Fed and Haste/Crit flask buffs detected automatically",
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
    f.newHead:SetText(string.format(L["New in %s"], version))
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
