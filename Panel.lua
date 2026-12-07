-- The one panel (raid lead view, lane A: docs/RAID_LEAD_VIEW.md, the pass 5 mockup's left window). Every
-- window in CC.WINDOWS and the raid lead parts of CC.PART_BUILDERS live in one titled panel docked on the
-- screen's left edge (the start), its right edge or its bottom edge beside the action bars, or loose where it
-- was dragged (pass 7, RL7_SPEC section 1: db.panel.edge, along, bottomSide). db.panel.mode picks the style:
--   "panel"    the windows' own frames sit in the panel, each under a folding header (or a tab), with their
--              own title bar, backdrop and drag hidden. A part dragged out by its grip is a small window of
--              its own (db.panel.loose[key] = { x, y }); dropped within SNAP of the panel it goes back.
--   "separate" today's windows, their places and the joined block, as before; a raid lead part that is on
--              gets a small window of its own.
-- Which parts show: CC:PanelPartOn(key, role) (Options.lua), role "lead" for the group's leader or a raid
-- assist. A part with no builder yet is listed with a one-line note.
-- In combat the panel keeps the height it had at the pull (its contents scroll), its settings wait, and a
-- frame that is or holds a secure frame (the main panel holds WhisperCast's Cast button) is never
-- reparented, moved, sized, shown or hidden: that waits for PLAYER_REGEN_ENABLED.
-- Places: a panel docked on the left or right edge has its top db.panel.along down the screen (nil: DOCK_TOP of
-- its height); on the bottom edge its left x is along. There it sits beside the action bars on its bottomSide
-- where that side has room for it (nil along: snug against them, GAP_BARS from them; it never covers them, its
-- title row along the screen's bottom), else on top of them on that side (its title row on the bars' top edge,
-- BARS_LIFT above it, sliding along that line within the bars' span; nil along: from the bars' left end, or to
-- their right end). Either way its parts stack upward above the title row (the first part nearest it) and its
-- CDC tab stands on its top edge; the close button and the title row's fold toggle fold it to its title row
-- (db.panel.away). A loose one's
-- db.panel.x / y and a loose part's { x, y } are its top-left from UIParent's top-left (y is negative).
-- Moving (pass 7, 1 C and 2 B): dragging the title row takes it off its edge at once and the edge it would dock
-- on glows (within NEAR); let go, it docks there, else it stays loose. Dragging the CDC tab slides it along its
-- edge; pulled PULLOFF off the edge it comes loose and follows the cursor. Every drag ends (drag-stop or the
-- mouse found up). Moving waits in a fight while the panel is Frozen.
-- The look (pass 6, RL6_SPEC): CDC draws every piece itself with the Essentials.lua kit (title buttons, the
-- edge tab, text tabs, grips, badges, the gear pop-up's controls), no game chrome. The orb button folds the
-- panel to a round icon (db.panel.folded, foldedFrom; its place db.panel.orb once dragged).

local L = CC.L

local WIDTHS = { narrow = 280, normal = 320, wide = 384 }   -- inside widths: the mockup's 262 / 300 / 360 on the main panel's 320
-- the window (RL6_SPEC element 1, the mockup's `.win`): padding 6 top, 10 sides, 9 bottom; the title row (`.wt`)
-- 18 tall with 4 under it, its four 18 x 18 title buttons 4 apart, the row 2 into the side padding
local PAD = 10
local PAD_B = 9
local PAD_T = 6
local ROW_H = 18
local TITLE_H = PAD_T + ROW_H + 4
local TITLE_X = PAD - 2
local TB_GAP = 4
local HEAD_H = 20                                -- `.fold-h`: an 11 line and 3 above and below
local GROUP_H = 14                               -- `.grp`: a 9 line, 5 above and 1 under
local GAP = 2
local NOTE_H = 18
local SNAP = 16                                  -- a loose part dropped this close to the panel goes back
local DOCK_TOP = 0.3                             -- a docked panel's top, as a share of the screen's height
local PANEL_LEVEL = 10                          -- the panel's frame level (see BuildOnePanel)
local DOCK_ROOM = 0.62                           -- the most of the screen's height a docked panel takes
local LOOSE_TITLE = TITLE_H
local LOOSE_PAD_B = 8                            -- `.win.loose`'s padding-bottom
local LOOSE_MAX = 380                            -- `.win.loose .body2`: taller than this it scrolls
local LOOSE_W = { boss = 310, timeline = 310, lead = 267, check = 257 }   -- inside widths: the mockup's loose widths, scaled the same
local LOOSE_DEFAULT_W = 246
local WHEEL_STEP = 40
local POP_W = 404
local EDGE = CC.ACCENT_BLUE                      -- the window's own edge color (the edge shows ACCENT: Essentials.lua)
local LC = CC.LOOK_COLORS
local DIM = LC.dim
local MEDIA = CC.MEDIA
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- the orb (element 5): the round icon the panel folds to. TempPortraitAlphaMask (every client since vanilla; UI.lua's
-- dots use it too) is its round mask and the disc its ring, glow and lust dot are drawn from
local ORB = 46
local DISC = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local RING_GREY = { 0.33, 0.33, 0.33 }
local LUST_DOT = { 0.85, 0.38, 0.2 }
local LUST_LIT = { 1, 0.6, 0.35 }
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.8, 1.5, 0.05   -- the gear's Size: db.panel.scale
local TAG = "|cFF54a3ffCDC|r "
local SCALE_KEYS = { main = "scale", essentials = "essentialsScale", lanes = "laneScale" }
-- pass 7 (RL7_SPEC section 1; the look board's `GAP = 8, TABH = 20, PULLOFF = 60, NEAR = 60`)
local GAP_BARS = 8                               -- a bottom panel stays this far from the action bars
local BARS_LIFT = 2                              -- a bottom panel on top of the bars sits this far above their top
local PULLOFF = 60                               -- a CDC tab slide pulled this far off the edge comes loose
local NEAR = 60                                  -- a dragged panel this close to an edge docks there
local TAB_DOWN = 40                              -- a side tab's top below the panel's top (and the orb's)
local UP_TAB_X = 16                              -- the bottom panel's up tab, in from its left side
-- the bottom panel (the board's `#cdc.e-bottom.b-title`): padding 9 on top and 6 under the title row; open, the
-- title row has a 4 unit gap, a 1 unit ACCENT 0.2 line and 5 more above it; the fold toggle (`.ftri`) 12 wide
-- at the title row's start, the name 4 + 8 after it
local BOT_PAD_T = 9
local BOT_PAD_B = 6
local BOT_GAP = 4 + 1 + 5
local FOLD_W = 12
local FOLD_X = FOLD_W - 4 + 8
local TAB_SIDE = { left = "left", right = "right", bottom = "up", loose = "left" }

-- The heights above at the Looks' text size (CC:TextH, Essentials.lua), read at layout time: the title row
-- grows with its text, and so do the headers, group labels and notes.
local function TH(n) return CC:TextH(n) end
local function TitleH() return PAD_T + TH(ROW_H) + 4 end   -- TITLE_H (and LOOSE_TITLE) now

CC.hostedBy = CC.hostedBy or {}          -- [window key] = the frame holding it (the panel's inside or a loose part's body)
CC.panelBuilt = CC.panelBuilt or {}      -- [part key] = the part CC.PART_BUILDERS made
CC.panelNotes = CC.panelNotes or {}      -- [part key] = its one-line note ("not built yet", "nobody is dead")
CC.looseWindows = CC.looseWindows or {}  -- [part key] = the small window it sits in now
local looseFrames = {}                   -- [part key] = that window, kept for the next time
local pending = false                    -- something waits for the end of the fight
local saidWait = false
local layingOut = false
local dirtyQueued = false
local lastTick = -1000
local chain, chainN = {}, 0              -- the panel's contents, top down: { f, h, x, s, top, fixed }
local placed = {}                        -- [frame] = true: placed by this layout

-------------------------------------------------------------------------------
-- Style, role, and what the windows ask
-------------------------------------------------------------------------------

function CC:OnePanelMode()
    local p = self.db and self.db.panel
    return type(p) == "table" and p.mode ~= "separate"
end

-- The window is held by the one panel or by a loose part's window: it draws itself, the holder shows it.
function CC:WindowHosted(key)
    return self.hostedBy[key] ~= nil
end

-- Not in a group you are your own leader: the leader set shows, so it can be seen and set up solo.
function CC:PanelRole()
    if not IsInGroup() then return "lead" end
    if UnitIsGroupLeader("player") then return "lead" end
    if IsInRaid() and UnitIsGroupAssistant("player") then return "lead" end
    return "member"
end

-- m is f or lies inside it
local function Inside(m, f)
    if not m then return false end
    if m == f then return true end
    return Inside(m:GetParent(), f)
end

-- f is the main panel, or holds it, while its Cast button (a secure frame) is there in combat.
local function Frozen(f)
    if not (f and CC.asksButton and InCombatLockdown()) then return false end
    return Inside(CC.frame, f)
end

local function Wait(text)
    pending = true
    if not saidWait then
        saidWait = true
        print(TAG .. (text or L["That waits for the end of the fight."]))
    end
end

-- The same wait without the chat line, for what the panel does by itself (its layout, its refresh): only
-- something the player did (a click, a drag, a slash command) says it waits. A solo fight with the Asks tab
-- open printed the line every fight (6 Dec 2026).
local function Hold()
    pending = true
end

local function Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

local function WindowFrame(key)
    local part = CC:PanelPart(key)
    local w = part and part.window and CC:WindowEntry(part.window)
    return w and CC[w.frame], w
end

local function Shown(f, on)
    if f:IsShown() ~= on then f:SetShown(on) end
end

-- Room beside the action bars on the bottom edge (pass 7 walk fixes): a side of the bars holds the panel beside
-- them while its free width (the screen's edge to the bars' edge, less GAP_BARS) holds the panel's width at its
-- scale; without room there the panel sits on top of the bars on that side. Kept here, rechecked by
-- CheckBottomRoom (the panel's own placing and refresh, a drag, UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED), so
-- the reads below stay cheap.
local bottomRoom = { left = true, right = true }

-- The panel's edge and its bottom side, read defensively (a profile may carry anything).
local function EdgeOf(db)
    local e = db and db.edge
    if e == "right" or e == "bottom" or e == "loose" then return e end
    return "left"
end
local function SideOf(db) return db and db.bottomSide == "right" and "right" or "left" end
-- on the bottom edge on top of the bars (no room beside them on its side), as last checked
local function OnBars(db) return EdgeOf(db) == "bottom" and not bottomRoom[SideOf(db)] end
local function RoomKey() return (bottomRoom.left and "L" or "-") .. (bottomRoom.right and "R" or "-") end
local function LastEdge(db)
    local e = db and db.lastEdge
    if e == "right" or e == "bottom" then return e end
    return "left"
end
local function Clamp(v, lo, hi)
    if hi < lo then hi = lo end
    return math.max(lo, math.min(hi, v))
end
-- the cursor in UIParent units
local function Cursor()
    local cx, cy = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale() or 1
    if sc <= 0 then sc = 1 end
    return (cx or 0) / sc, (cy or 0) / sc
end

-------------------------------------------------------------------------------
-- Holding a window: its own frame moves in, its title bar, backdrop and drag go while it is held
-------------------------------------------------------------------------------

local function SetChrome(f, on)
    for _, r in ipairs(f.ccChrome or {}) do r:SetShown(on) end
end

local function RunDirty()
    dirtyQueued = false
    CC:RefreshOnePanel(true)
end

-- A held window changed its size: lay the panel out again (once, on the next frame).
function CC:PanelDirty()
    if dirtyQueued then return end
    dirtyQueued = true
    C_Timer.After(0, RunDirty)
end

local function HeldSizeChanged(f)
    if f.ccHosted then CC:PanelDirty() end
end

local function Host(key, host)
    local f = WindowFrame(key)
    if not f then return nil end
    if CC.hostedBy[key] == host then return f end
    if Frozen(f) then
        Hold()
        return nil
    end
    if not f.ccHosted then
        local saved = {}
        if f.GetBackdrop then saved.backdrop = f:GetBackdrop() end
        if saved.backdrop then
            saved.bg = { f:GetBackdropColor() }
            saved.border = { f:GetBackdropBorderColor() }
            f:SetBackdrop(nil)
        end
        f.ccSaved = saved
        f.ccHosted = true
        SetChrome(f, false)
        f:SetClampedToScreen(false)
        if not f.ccPanelWatched then
            f.ccPanelWatched = true
            f:HookScript("OnSizeChanged", HeldSizeChanged)
        end
    end
    CC.hostedBy[key] = host
    f:SetParent(host)
    f:SetFrameLevel(host:GetFrameLevel() + 2)
    f:ClearAllPoints()
    return f
end

-- Back to a window of its own, at its saved place (the block and the column place theirs again).
local function Unhost(key)
    local f, w = WindowFrame(key)
    if not f or not CC.hostedBy[key] then return end
    if Frozen(f) then
        Hold()
        return
    end
    CC.hostedBy[key] = nil
    f.ccHosted = nil
    f:SetParent(UIParent)
    f:SetScale((SCALE_KEYS[key] and tonumber(CC.db[SCALE_KEYS[key]])) or 1)
    local saved = f.ccSaved or {}
    if saved.backdrop then
        f:SetBackdrop(saved.backdrop)
        local bg, border = saved.bg, saved.border
        if bg[1] then f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4]) end
        if border[1] then f:SetBackdropBorderColor(border[1], border[2], border[3], border[4]) end
    end
    f.ccSaved = nil
    SetChrome(f, true)
    f:SetClampedToScreen(true)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", CC.db[w.xKey] or 0, CC.db[w.yKey] or 0)
end

-------------------------------------------------------------------------------
-- A part's contents: the held window, the built part, or a one-line note
-------------------------------------------------------------------------------

local function Note(key, host, text, width)
    local n = CC.panelNotes[key]
    if not n then
        n = CreateFrame("Frame", nil, host)
        n.text = n:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        n.text:SetPoint("LEFT", n, "LEFT", 6, 0)
        n.text:SetPoint("RIGHT", n, "RIGHT", -4, 0)
        n.text:SetJustifyH("LEFT")
        n.text:SetWordWrap(false)
        CC.panelNotes[key] = n
    end
    if n:GetParent() ~= host then n:SetParent(host) end
    n:SetFrameLevel(host:GetFrameLevel() + 4)
    n.text:SetText(text)
    n:SetSize(width, TH(NOTE_H))
    return n
end

-- A built part changed its height on its own (the boss part after a kill, or new learned times): lay out again.
local function PartResized() CC:PanelDirty() end

local function BuiltPart(key, host)
    local part = CC.panelBuilt[key]
    local build = CC.PART_BUILDERS and CC.PART_BUILDERS[key]
    if not part and type(build) == "function" then
        local ok, made = xpcall(function() return build(host) end, geterrorhandler())
        if ok and type(made) == "table" and type(made.Refresh) == "function" then
            part = made
            part.onResize = PartResized
            CC.panelBuilt[key] = part
        end
    end
    if part and part:GetParent() ~= host then part:SetParent(host) end
    return part
end

-- A window part with nothing to show says so in one line.
local EMPTY = {
    dead = function() if next(CC.deaths or {}) == nil then return L["Nobody is dead."] end end,
    externals = function() if #CC:ExternalTiles() == 0 then return L["Nobody in the group has an external."] end end,
    mana = function() if #CC:ManaTiles() == 0 then return L["Nobody in the group has a mana cooldown."] end end,
}

local function HideOther(key, keep)
    local f = WindowFrame(key)
    local n, b = CC.panelNotes[key], CC.panelBuilt[key]
    if f and f ~= keep and f:IsShown() and not Frozen(f) then f:Hide() end
    if n and n ~= keep then n:Hide() end
    if b and b ~= keep then b:Hide() end
end

-- What shows for this part in host at this width (nil: a window part at its own width): the frame, its height
-- in host units, its x in host units, its scale, the part of its top hidden under the header, and whether it
-- must stay where it is (the main panel frozen in combat).
local function Body(key, host, width)
    local part = CC:PanelPart(key)
    if not part then return nil end
    if part.window then
        local f, w = WindowFrame(key)
        if not f then return nil end
        if Frozen(f) then
            if f:IsShown() and CC.hostedBy[key] == host then
                local s = f:GetScale()
                local chrome = f.ccChromeH or 0
                return f, math.max(0, f:GetHeight() - chrome) * s, 0, s, chrome, true
            end
            return nil
        end
        -- a sample (Tour.lua) draws the window itself, whatever the group has
        local why = not (CC.sample and CC.sample.key == key) and EMPTY[key] and EMPTY[key]()
        if why then
            local n = Note(key, host, why, width or 200)
            HideOther(key, n)
            return n, TH(NOTE_H), 0, 1, 0
        end
        Host(key, host)
        HideOther(key, f)
        local fw = f:GetWidth()
        if not fw or fw <= 0 then fw = width or LOOSE_DEFAULT_W end
        local s = width and math.min(1, width / fw) or 1
        if math.abs(f:GetScale() - s) > 0.001 then f:SetScale(s) end
        if not f:IsShown() then
            f:Show()
            CC:RefreshView(w.refresh or "RefreshRows")
        end
        local chrome = f.ccChromeH or 0
        local x = width and math.max(0, math.floor((width - fw * s) / 2)) or 0
        return f, math.max(0, f:GetHeight() - chrome) * s, x, s, chrome
    end
    local width2 = width or LOOSE_W[key] or LOOSE_DEFAULT_W
    local built = BuiltPart(key, host)
    if built then
        HideOther(key, built)
        local ok, h = pcall(built.Refresh, built, width2)
        if not ok then
            geterrorhandler()(h)
            h = 0
        end
        h = math.max(1, tonumber(h) or 0)
        built:SetSize(width2, h)
        return built, h, 0, 1, 0
    end
    local n = Note(key, host, L["Not built yet."], width2)
    HideOther(key, n)
    return n, TH(NOTE_H), 0, 1, 0
end

-------------------------------------------------------------------------------
-- The folded lines, from what CDC already knows
-------------------------------------------------------------------------------

local SUMMARY = {
    essentials = function(self)
        local out = {}
        if self.CAPABILITIES and self.CAPABILITIES.BATTLEREZ then
            local charges = self:RezPool()
            if charges then
                out[#out + 1] = string.format(L["Rez %d"], charges)
            else
                local n = 0
                for _, e in ipairs(self:GetCapabilityStatus("BATTLEREZ")) do
                    if e.ready and e.online ~= false and e.alive ~= false then n = n + 1 end
                end
                out[#out + 1] = string.format(L["Rez %d ready"], n)
            end
        end
        local lust = self:NextLust()
        if lust then
            out[#out + 1] = lust.ready and L["Lust ready"] or string.format(L["Lust %s"], self:FormatTime(lust.remaining))
        end
        return table.concat(out, "  ")
    end,
    main = function(self)
        local n = 0
        for _, row in ipairs(self:BuildRowData()) do
            if row.remaining > 0 then n = n + 1 end
        end
        return n > 0 and string.format(L["%d cooling"], n) or L["all ready"]
    end,
    lanes = function(self)
        local hit = self:NextHitIn()
        return hit and string.format(L["next hit %s"], self:LookClock(math.ceil(hit))) or ""
    end,
    dead = function()
        return next(CC.deaths or {}) == nil and L["nobody"] or ""
    end,
    externals = function(self)
        local n = 0
        for _, e in ipairs(self:ExternalTiles()) do
            if e.ready and not self:OwnerState(e) then n = n + 1 end
        end
        return string.format(L["%d ready"], n)
    end,
    mana = function(self)
        local ready, total = 0, 0
        for _, t in ipairs(self:ManaTiles()) do ready, total = ready + t.ready, total + t.total end
        return total > 0 and string.format(L["%d of %d"], ready, total) or ""
    end,
    burst = function(self)
        local meet = self:BurstMeet(self:BurstOwn(), self:BurstGroup())
        if not meet then return "" end
        if meet <= 0 then return L["lined up"] end
        if meet <= 120 then return string.format(L["lines up %s"], self:LookClock(math.ceil(meet))) end
        return ""
    end,
}

-- A folded part's one line. A built part may answer it with part:Summary().
function CC:PanelPartSummary(key)
    local part = self.panelBuilt[key]
    local fn = SUMMARY[key]
    local ok, text
    if part and type(part.Summary) == "function" then
        ok, text = pcall(part.Summary, part)
    elseif fn then
        ok, text = pcall(fn, self)
    end
    if ok and type(text) == "string" then return text end
    return ""
end

-- The count on a part's header: the dead on the dead list; a built part may answer with part:Badge().
function CC:PanelPartBadge(key)
    if key == "dead" then return Count(self.deaths) end
    local part = self.panelBuilt[key]
    if part and type(part.Badge) == "function" then
        local ok, n = pcall(part.Badge, part)
        if ok then return tonumber(n) or 0 end
    end
    return 0
end

-------------------------------------------------------------------------------
-- Small widgets
-------------------------------------------------------------------------------

local function HideTip() GameTooltip:Hide() end

local function ShowTip(widget)
    local tip = widget.cdcTip
    if type(tip) == "function" then tip = tip(widget) end
    if not tip then return end
    GameTooltip:SetOwner(widget, "ANCHOR_TOP")
    GameTooltip:SetText(tip, 1, 1, 1)
    GameTooltip:Show()
end

-- A tooltip line (text, or a function answering it) on a kit widget: hooked, so the kit's own hover stays.
local function KitTip(widget, tip)
    widget.cdcTip = tip
    if widget.cdcTipHooked then return end
    widget.cdcTipHooked = true
    widget:HookScript("OnEnter", ShowTip)
    widget:HookScript("OnLeave", HideTip)
end

-- A title button (element 4, the kit's): its Media glyph, its tip and its click.
local function TitleButton(parent, icon, tip, onClick)
    local b = CC:NewTitleButton(parent, icon)
    KitTip(b, tip)
    b:SetScript("OnClick", onClick)
    return b
end

-- A game font object at the spec's size (its face and flags kept).
local function FontAt(fs, size)
    local ok, file, _, flags = pcall(fs.GetFont, fs)
    if ok and file then pcall(fs.SetFont, fs, file, size, flags) end
    return fs
end

-- The fold mark (element 7): a dim triangle, right while folded, down while open.
local function SetArrow(t, open)
    t:SetTexture(MEDIA .. (open and "icon-tri-down" or "icon-tri-right"))
end

local function GripDown(g) g.dragged = false end
local function GripDragStart(g)
    g.dragged = true
    -- the part this drag pulled out: the tab strip's grip moves on to the next tab as soon as this one leaves the
    -- panel, so the drop must go to the part it started with (or the window stays on the cursor: walk 24 Nov)
    g.dragKey = g.key
    if g.key then CC:PullPanelPart(g.key, true) end
end
local function GripDragStop(g)
    local key = g.dragKey or g.key
    g.dragKey = nil
    if key then CC:DropLoosePart(key) end
end
local function GripClick(g)
    if not g.dragged and g.key then CC:PullPanelPart(g.key, false) end
end

-- The grip (element 10, the kit's ⇱): drag out = its own window, a click = out beside the panel.
local function SetupGrip(g, key)
    g.key = key
    KitTip(g, L["Drag out to make it its own window. Click: out beside the panel."])
    g:SetScript("OnMouseDown", GripDown)
    g:SetScript("OnDragStart", GripDragStart)
    g:SetScript("OnDragStop", GripDragStop)
    g:SetScript("OnClick", GripClick)
    return g
end

local function HeadClick(h) CC:PanelPartClicked(h.key) end

-- A folding header (element 7): full width, 3 / 4 padding, a 1-unit ACCENT 0.2 line on top, the hover fill,
-- the triangle (8 in a 9 wide slot), the part's name gold 11, its badge, the dim summary on the right, the grip.
local function NewHead(key)
    local clip = CC.onePanel.clip
    local h = CreateFrame("Button", nil, clip)
    h.key = key
    h:SetHeight(HEAD_H)
    h:SetFrameLevel(clip:GetFrameLevel() + 30)   -- over the held windows and their own children
    h.line = CC:NewHeaderLine(h)
    -- its hover fill (ACCENT 0.08, corner 6) on the highlight layer, so it shows only under the mouse; not under the grip
    h.hover = CC:NewRoundFill(h, "HIGHLIGHT", nil, 6)
    h.hover:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
    h.hover:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -16, 0)
    h.hover:TintAccent(0.08)
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetSize(8, 8)
    h.arrow:SetPoint("LEFT", h, "LEFT", 4 + 0.5, 0)
    h.arrow:SetVertexColor(DIM[1], DIM[2], DIM[3], 1)
    SetArrow(h.arrow, false)
    h.title = FontAt(h:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 11)
    h.title:SetPoint("LEFT", h, "LEFT", 4 + 9 + 5, 0)
    h.badge = CC:NewBadge(h)
    h.badge:SetPoint("LEFT", h.title, "RIGHT", 3, 0)
    h.grip = SetupGrip(CC:NewGrip(h), key)
    h.grip:SetHeight(HEAD_H)
    h.grip:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    h.sum = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    h.sum:SetTextColor(DIM[1], DIM[2], DIM[3])
    h.sum:SetPoint("RIGHT", h.grip, "LEFT", -4, 0)
    h.sum:SetJustifyH("RIGHT")
    h.sum:SetWordWrap(false)
    h:SetScript("OnClick", HeadClick)
    return h
end

-- A group label (element 8): LEADER / EVERYONE in small caps, 9 units, the group color.
local function NewGroupLabel(parent, text)
    local g = CreateFrame("Frame", nil, parent)
    g:SetHeight(GROUP_H)
    g.text = FontAt(g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 9)
    g.text:SetTextColor(LC.group[1], LC.group[2], LC.group[3])
    g.text:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 0, 1)
    g.text:SetText(text)
    return g
end

-------------------------------------------------------------------------------
-- The panel
-------------------------------------------------------------------------------

-- The title row's drag (1 C, 2 B): off the edge at once, the edge it would dock on glowing; a drag always ends
-- (the drag-stop, or the mouse button found up).
local function PanelDragStop(p)
    if not p.dragging then return end
    p.dragging = nil
    p:StopMovingOrSizing()
    p:SetUserPlaced(false)
    p:SetScript("OnUpdate", nil)
    CC:DropOnePanel()
end

local function PanelDragUpdate(p)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        PanelDragStop(p)
        return
    end
    CC:ShowDockGlow(CC:PanelDockTarget())
end

local function PanelDragStart(p)
    if CC.db.locked then return end
    if Frozen(p) then
        Wait()
        return
    end
    CC:UndockForDrag()
    p.dragging = true
    p:StartMoving()
    p:SetScript("OnUpdate", PanelDragUpdate)
end

local function PanelWheel(_, delta)
    -- on the bottom edge the parts stack upward: the wheel turns the other way round
    if EdgeOf(CC.db.panel) == "bottom" then delta = -(delta or 0) end
    CC.panelScroll = math.max(0, (CC.panelScroll or 0) - (delta or 0) * WHEEL_STEP)
    CC:LayoutOnePanel()
end

local function GearClick()
    if InCombatLockdown() or CC.inCombat then
        CC.panelGearAfter = true
        print(TAG .. L["Settings open after the fight."])
        return
    end
    CC:TogglePanelSettings()
end

local function GearTip()
    if InCombatLockdown() or CC.inCombat then return L["Settings open after the fight."] end
    return L["What the panel shows, its width, where it sits and its style"]
end

-- The undock button: off the edge, or back on the edge it last sat on.
local function EdgeClick()
    local db = CC.db.panel
    if EdgeOf(db) == "loose" then
        CC:SetPanelEdge(LastEdge(db))
    else
        CC:SetPanelEdge("loose")
    end
end

local BACK_TIPS = { left = L["Put back on the left edge"], right = L["Put back on the right edge"],
    bottom = L["Put back on the bottom edge"] }
local function EdgeTip()
    local db = CC.db.panel
    if EdgeOf(db) ~= "loose" then return L["Take off the edge"] end
    return BACK_TIPS[LastEdge(db)]
end

local function OrbClick() CC:FoldPanel() end

-- The close button: put away to the CDC tab; on the bottom edge, folded to its title row.
local function CloseTip()
    local e = EdgeOf(CC.db.panel)
    if e == "right" then return L["Put away (the CDC tab on the right edge brings it back)"] end
    if e == "bottom" then return L["Fold to the title row (the CDC tab opens it again)"] end
    return L["Put away (the CDC tab on the left edge brings it back)"]
end

-- The edge tab (element 6) shows while the panel is docked (pass 5) or put away: on the panel's outer edge while
-- it is open, on the screen's edge while it is put away (on the bottom edge it stands on the panel's top, the
-- panel folded or not); a click puts it away or brings it back (walk 24 Nov); a drag slides the panel along its
-- edge (pass 7, 2 B)
local function TabClick(t)
    if t.dragged then return end
    CC:PutPanelAway(not CC.db.panel.away)
end
local function TabTip()
    local text = CC.db.panel.away and L["CooldownCollaborator: bring the panel back"] or L["Put the panel away"]
    if EdgeOf(CC.db.panel) ~= "loose" then text = text .. "\n" .. L["Drag to slide it along the edge"] end
    return text
end

-- The CDC tab's drag: the panel slides along its edge (clamped; on the bottom within its side of the bars);
-- pulled more than PULLOFF off the edge it comes loose and follows the cursor as a title-row drag.
local function TabDragStop(t)
    if t.slide then CC:SlidePanel(t) end
    t.slide = nil
    t:SetScript("OnUpdate", nil)
    local p = CC.onePanel
    if t.handedOff then
        t.handedOff = nil
        if p then PanelDragStop(p) end
    end
end

local function TabDragUpdate(t)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        TabDragStop(t)
        return
    end
    if t.slide then CC:SlidePanel(t) end
end

local function TabDown(t) t.dragged = false end
local function TabDragStart(t)
    t.dragged = true
    if CC.db.locked then return end
    local p = CC.onePanel
    local db = CC.db.panel
    if not p or EdgeOf(db) == "loose" then return end
    if Frozen(p) then
        Wait()
        return
    end
    local x, y = Cursor()
    t.slide = { x = x, y = y, along = p.alongNow or 0, r0 = CC:WindowRect(p) }
    t:SetScript("OnUpdate", TabDragUpdate)
end

-- the tab pulled off: the panel is now dragged by the title row's rules (glow, dock or stay loose)
function CC:PanelPulledOff(t)
    local p = self.onePanel
    t.slide = nil
    t:SetScript("OnUpdate", nil)
    t.handedOff = true
    p.dragging = true
    p:StartMoving()
    p:SetScript("OnUpdate", PanelDragUpdate)
end

-- The drop glow (element 11): an ACCENT ring round the panel while a loose part held near it would go back in,
-- the mockup's `.joinhint` (2 units at 0.95, then a soft 6 at 0.3).
local GLOW_BANDS = { { 0, 2, 0.95 }, { 2, 6, 0.3 } }
local function NewGlow(p)
    local glow = CreateFrame("Frame", nil, p)
    glow:SetAllPoints(p)
    glow:SetFrameLevel(p:GetFrameLevel() + 40)
    for _, band in ipairs(GLOW_BANDS) do
        local at, w = band[1] + band[2], band[2]
        -- the four sides: two corners each, and whether the side runs across (a height) or down (a width)
        for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", -1, 1, true }, { "BOTTOMLEFT", "BOTTOMRIGHT", -1, -1, true },
            { "TOPLEFT", "BOTTOMLEFT", -1, 1, false }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 1, false } }) do
            local t = glow:CreateTexture(nil, "OVERLAY")
            t:SetTexture(WHITE)
            if side[5] then
                t:SetPoint(side[1], glow, side[1], -at, side[4] * at)
                t:SetPoint(side[2], glow, side[2], at, side[4] * at)
                t:SetHeight(w)
            else
                t:SetPoint(side[1], glow, side[1], side[3] * at, at - w)
                t:SetPoint(side[2], glow, side[2], side[3] * at, -(at - w))
                t:SetWidth(w)
            end
            CC:TintAccent(t, band[3])
        end
    end
    glow:Hide()
    return glow
end

-------------------------------------------------------------------------------
-- The orb (element 5): the panel folded to a 46 x 46 round icon at its own place
-------------------------------------------------------------------------------

local function Disc(parent, layer, sub, size, c, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(DISC)
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end

-- What the orb says: the dead, Battle Rez (ready: charges left, or no pool known, and a rezzer ready), lust.
function CC:PanelOrbState()
    local out = { dead = Count(self.deaths) }
    if self.CAPABILITIES and self.CAPABILITIES.BATTLEREZ and type(self.BoardRez) == "function" then
        local ok, rez = pcall(self.BoardRez, self)
        if ok and type(rez) == "table" then
            local ready = #(rez.ready or {})
            out.rez = rez.charges or ready
            out.rezReady = ready > 0 and (rez.charges == nil or rez.charges > 0)
        end
    end
    if type(self.BoardLust) == "function" then
        local ok, lust = pcall(self.BoardLust, self)
        if ok and type(lust) == "table" and lust.state ~= "none" then out.lust = lust.state == "ready" and "ready" or "used" end
    end
    return out
end

local function OrbEnter(o)
    local st = CC:PanelOrbState()
    local parts = {}
    if st.dead > 0 then parts[#parts + 1] = string.format(L["%d dead"], st.dead) end
    if st.rez then parts[#parts + 1] = string.format(L["Rez %d"], st.rez) end
    if st.lust then parts[#parts + 1] = st.lust == "ready" and L["Lust ready"] or L["Lust used"] end
    GameTooltip:SetOwner(o, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["CooldownCollaborator"], 1, 1, 1)
    if #parts > 0 then GameTooltip:AddLine(table.concat(parts, " \194\183 "), LC.light[1], LC.light[2], LC.light[3]) end
    GameTooltip:AddLine(L["Click to open"] .. " \194\183 " .. L["drag to move"], DIM[1], DIM[2], DIM[3])
    GameTooltip:Show()
end

local function OrbStop(o)
    o.dragging = nil
    o:StopMovingOrSizing()
    o:SetUserPlaced(false)
    o:SetScript("OnUpdate", nil)
    local r = CC:WindowRect(o)
    if r then
        CC.db.panel.orb = { math.floor(r[1] + 0.5), math.floor(r[4] - UIParent:GetHeight() + 0.5) }
    end
    CC:PlaceOrb()
end

-- a drag always ends: the drag-stop, or the mouse button found up
local function OrbDragUpdate(o)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then OrbStop(o) end
end

local function OrbDown(o) o.dragged = false end
local function OrbDragStart(o)
    o.dragged = true
    if CC.db.locked then return end
    if Frozen(CC.onePanel) then
        Wait()
        return
    end
    o.dragging = true
    o:StartMoving()
    o:SetScript("OnUpdate", OrbDragUpdate)
end
local function OrbDragStop(o) if o.dragging then OrbStop(o) end end
local function OrbOpen(o) if not o.dragged then CC:UnfoldPanel() end end

function CC:BuildPanelOrb()
    if self.panelOrb then return self.panelOrb end
    local o = CreateFrame("Button", nil, UIParent)
    o:SetSize(ORB, ORB)
    o:SetFrameStrata("MEDIUM")
    o:SetFrameLevel(30)
    o:SetMovable(true)
    o:EnableMouse(true)
    o:SetClampedToScreen(true)
    o:RegisterForDrag("LeftButton")
    -- the glow while a Battle Rez is ready (the mockup's 12 unit soft green), then the 2 unit ring, then the icon
    o.glow = {}
    for i, a in ipairs({ 0.12, 0.2, 0.32 }) do
        local t = Disc(o, "BACKGROUND", i, ORB + 4 + (4 - i) * 6, LC.ok, a)
        t:SetPoint("CENTER", o, "CENTER", 0, 0)
        o.glow[i] = t
    end
    o.ring = Disc(o, "BORDER", 0, ORB + 4, RING_GREY)
    o.ring:SetPoint("CENTER", o, "CENTER", 0, 0)
    o.icon = o:CreateTexture(nil, "ARTWORK")
    o.icon:SetAllPoints(o)
    o.icon:SetTexture(MEDIA .. "minimap")
    o.mask = o:CreateMaskTexture()
    o.mask:SetTexture(DISC)
    o.mask:SetAllPoints(o.icon)
    o.icon:AddMaskTexture(o.mask)
    -- the dead at its top right, the lust dot (14, an orange ball with a dark edge) at its bottom left
    o.badge = CC:NewBadge(o)
    o.badge:SetPoint("TOPRIGHT", o, "TOPRIGHT", 6, 5)
    o.badge:Hide()
    o.lust = CreateFrame("Frame", nil, o)
    o.lust:SetSize(14, 14)
    o.lust:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", -5, -3)
    o.lust:SetFrameLevel(o:GetFrameLevel() + 4)
    Disc(o.lust, "BACKGROUND", 0, 16, { 0, 0, 0 }):SetPoint("CENTER", o.lust, "CENTER", 0, 0)
    Disc(o.lust, "ARTWORK", 0, 14, LUST_DOT):SetPoint("CENTER", o.lust, "CENTER", 0, 0)
    Disc(o.lust, "ARTWORK", 1, 7, LUST_LIT, 0.85):SetPoint("CENTER", o.lust, "CENTER", -2, 2)
    o.lust:Hide()
    o:SetScript("OnMouseDown", OrbDown)
    o:SetScript("OnDragStart", OrbDragStart)
    o:SetScript("OnDragStop", OrbDragStop)
    o:SetScript("OnClick", OrbOpen)
    o:SetScript("OnEnter", OrbEnter)
    o:SetScript("OnLeave", HideTip)
    o:Hide()
    self.panelOrb = o
    return o
end

-- Where the left edge is for CDC: the screen's, or the right side of Blizzard's raid frame manager while it
-- shows (in any group, on every client: a 22-unit tab collapsed, 222 wide open), so neither covers the other.
-- y1, y2 (optional): the panel's bottom and top in UIParent units; the manager counts only when its tab is beside
-- that span (the owner's walk, 26 Nov: a panel below the tab stepped aside for nothing). Without them, any height.
local function DockLeft(y1, y2)
    local m = CompactRaidFrameManager
    if not (m and m:IsShown()) then return 0 end
    local right = m:GetRight()
    if not right then return 0 end
    local k = m:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if y1 and y2 then
        local mb, mt = m:GetBottom(), m:GetTop()
        if mb and mt and (mb * k >= y2 or mt * k <= y1) then return 0 end
    end
    return math.max(0, math.floor(right * k + 0.5))
end

-- The panel follows the manager as it shows, hides, opens and closes (hooked once, when both exist).
local hookedManager = false
local function FollowRaidManager()
    local m = CompactRaidFrameManager
    if hookedManager or not m then return end
    hookedManager = true
    local function Replace()
        if not (CC.onePanel and CC:OnePanelMode()) then return end
        if Frozen(CC.onePanel) then
            pending = true   -- after the fight, quietly
            return
        end
        CC:PlaceOnePanel()
    end
    m:HookScript("OnShow", Replace)
    m:HookScript("OnHide", Replace)
    if type(CompactRaidFrameManager_Expand) == "function" then hooksecurefunc("CompactRaidFrameManager_Expand", Replace) end
    if type(CompactRaidFrameManager_Collapse) == "function" then hooksecurefunc("CompactRaidFrameManager_Collapse", Replace) end
end

-- Its saved place (db.panel.orb, once dragged), else where the panel was: beside the docked panel's inner side
-- (a left panel's right side, a right panel's left side) where the CDC tab sits, above the up tab on the bottom
-- edge (beside the bars or on top of them), or a loose panel's own top left.
function CC:PlaceOrb()
    local o = self.panelOrb
    if not o or o.dragging then return end
    local db = self.db.panel
    local s = self:PanelScale()
    local pos = type(db.orb) == "table" and db.orb
    local from = CC.PANEL_EDGES[db.foldedFrom] and db.foldedFrom or EdgeOf(db)
    local p = self.onePanel
    local r = p and self:WindowRect(p)
    local uh = UIParent:GetHeight()
    local x, y
    if pos then
        x, y = tonumber(pos[1]) or 2, tonumber(pos[2]) or -200
    elseif from == "loose" then
        x, y = tonumber(db.x) or 40, tonumber(db.y) or -200
    elseif from == "bottom" then
        -- above where the up tab stands on the panel's top edge
        local left = r and r[1] or (tonumber(db.along) or 0)
        local top = r and r[4]
        if not top then
            local _, _, bt = self:ActionBarsRect()
            top = TitleH() * s + (OnBars(db) and (bt or 0) + BARS_LIFT or 0)   -- on top of the bars: from their top
        end
        x = math.floor(left + UP_TAB_X * s + 0.5)
        y = -(uh - math.floor(top + 20 * s + 4 + ORB * s + 0.5))
    else
        -- where the CDC tab sits, beside the docked panel's inner side: clear of the game's party and player
        -- frames along the left edge (its old place, the panel's top left, sat on the party portraits)
        local top = (p and p.topNow) or math.floor(uh * DOCK_TOP)
        if from == "right" then
            local left = r and r[1] or (UIParent:GetWidth() - (WIDTHS[db.width] or WIDTHS.normal) * s - PAD * 2 * s)
            x = math.floor(left - 4 - ORB * s)
        else
            local right = r and r[3] or (DockLeft() + (WIDTHS[db.width] or WIDTHS.normal) * s + PAD * 2 * s)
            x = math.floor(right + 4)
        end
        y = -(top + TAB_DOWN)
    end
    if math.abs(o:GetScale() - s) > 0.001 then o:SetScale(s) end
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, y / s)
end

-- The ring, glow, badge and lust dot as things stand.
local function PaintOrb(o)
    local st = CC:PanelOrbState()
    local c = st.rezReady and LC.ok or RING_GREY
    o.ring:SetVertexColor(c[1], c[2], c[3], 1)
    for _, t in ipairs(o.glow) do t:SetShown(st.rezReady and true or false) end
    o.badge:SetCount(st.dead)
    Shown(o.lust, st.lust == "ready")
    o.rezReady, o.lustReady = st.rezReady and true or false, st.lust == "ready"
end

-- The orb button: fold to the icon (one panel only). The state it folded from is kept (db.panel.foldedFrom);
-- a click on the icon puts it back the same. Never in a fight while the panel can't hide (its Cast button).
function CC:FoldPanel()
    if not self:OnePanelMode() or self.db.panel.folded then return end
    if Frozen(self.onePanel) then
        Wait()
        return
    end
    local db = self.db.panel
    db.folded, db.foldedFrom = true, EdgeOf(db)
    if self.panelSettings then self.panelSettings:Hide() end
    self:BuildPanelOrb()
    self:PlaceOrb()
    self:RefreshOnePanel(true)
end

function CC:UnfoldPanel()
    local db = self.db.panel
    if not db.folded then return end
    if Frozen(self.onePanel) then
        Wait()
        return
    end
    db.folded = false
    if CC.PANEL_EDGES[db.foldedFrom] then db.edge = db.foldedFrom end
    db.away, db.closed = false, false
    self:PlaceOnePanel()
    self:RefreshOnePanel(true)
end

-- The bottom panel's fold toggle (the board's `.ftri`): a dim triangle 8 units in a 12 x 18 button, gold under
-- the mouse; down (fold) while open, up (open) while folded to the title row (the Media triangle turned over).
local function FoldPaint(b)
    local c = b.hover and LC.gold or DIM
    b.icon:SetVertexColor(c[1], c[2], c[3], 1)
end
local function FoldTip()
    return CC.db.panel.away and L["Open the panel"] or L["Fold the panel"]
end
local function NewFoldToggle(p)
    local b = CreateFrame("Button", nil, p)
    b:SetSize(FOLD_W, ROW_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(8, 8)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon:SetTexture(MEDIA .. "icon-tri-down")
    function b.SetOpen(wd, open)
        wd.open = open
        if open then wd.icon:SetTexCoord(0, 1, 0, 1) else wd.icon:SetTexCoord(0, 1, 1, 0) end
    end
    b:SetOpen(true)
    b:SetScript("OnEnter", function(wd)
        wd.hover = true
        FoldPaint(wd)
        ShowTip(wd)
    end)
    b:SetScript("OnLeave", function(wd)
        wd.hover = false
        FoldPaint(wd)
        HideTip()
    end)
    b.cdcTip = FoldTip
    b:SetScript("OnClick", function() CC:PutPanelAway(not CC.db.panel.away) end)
    FoldPaint(b)
    b:Hide()
    return b
end

-- The CDC tab for an edge's side ("left" for left and loose, "right", "up" for the bottom), made once.
function CC:PanelEdgeTab(side)
    local p = self.onePanel
    local tabs = p.edgeTabs
    if tabs[side] then return tabs[side] end
    local tab = CC:NewEdgeTab(UIParent, side)
    tab:SetFrameLevel(p:GetFrameLevel() + 5)
    tab.badge:SetFrameLevel(tab:GetFrameLevel() + 3)
    KitTip(tab, TabTip)
    tab:SetScript("OnClick", TabClick)
    tab:RegisterForDrag("LeftButton")
    tab:SetScript("OnMouseDown", TabDown)
    tab:SetScript("OnDragStart", TabDragStart)
    tab:SetScript("OnDragStop", TabDragStop)
    tab:Hide()
    tabs[side] = tab
    return tab
end

-------------------------------------------------------------------------------

function CC:BuildOnePanel()
    if self.onePanel then return self.onePanel end
    local p = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    -- over the chat window's own buttons (MEDIUM, level 7) on the left edge, as it is over the chat window;
    -- set before its children are made, which take their levels from it
    p:SetFrameLevel(PANEL_LEVEL)
    p:SetSize(WIDTHS.normal + PAD * 2, TITLE_H + NOTE_H + PAD_B)
    self:StylePanelFrame(p, EDGE[1], EDGE[2], EDGE[3])
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", PanelDragStart)
    p:SetScript("OnDragStop", PanelDragStop)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", PanelWheel)
    p:Hide()
    self.onePanel = p

    -- the title row (element 3): the full name in gold, the dim count, then gear, undock, orb and close
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("LEFT", p, "TOPLEFT", TITLE_X, -(PAD_T + ROW_H / 2))
    p.title:SetText(L["CooldownCollaborator"])
    p.title:SetWordWrap(false)   -- cut short (never wrapped) when the title row has no room for it
    p.runs = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.runs:SetPoint("LEFT", p.title, "RIGHT", 8, 0)
    p.runs:SetTextColor(DIM[1], DIM[2], DIM[3])
    p.close = TitleButton(p, "close", CloseTip, function() CC:PutPanelAway(true) end)
    p.close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -TITLE_X, -PAD_T)
    p.orb = TitleButton(p, "orb", L["Fold to an icon"], OrbClick)
    p.orb:SetPoint("RIGHT", p.close, "LEFT", -TB_GAP, 0)
    p.undock = TitleButton(p, "undock", EdgeTip, EdgeClick)
    p.undock:SetPoint("RIGHT", p.orb, "LEFT", -TB_GAP, 0)
    p.gear = TitleButton(p, "gear", GearTip, GearClick)
    p.gear:SetPoint("RIGHT", p.undock, "LEFT", -TB_GAP, 0)
    -- on the bottom edge: the fold toggle at the title row's start and the line over the title row
    p.fold = NewFoldToggle(p)
    p.titleLine = p:CreateTexture(nil, "BORDER")
    p.titleLine:SetTexture(WHITE)
    p.titleLine:SetHeight(1)
    CC:TintAccent(p.titleLine, 0.2)
    p.titleLine:Hide()

    local clip = CreateFrame("Frame", nil, p)
    clip:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -TITLE_H)
    clip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -PAD, PAD_B)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    p.clip = clip
    p.heads, p.tabs = {}, {}
    p.groups = { lead = NewGroupLabel(clip, L["LEADER"]), all = NewGroupLabel(clip, L["EVERYONE"]) }
    -- tabs (element 9): the kit's text tabs, one row that wraps, the grip at its right end
    p.strip = CC:NewTextTabs(clip)
    p.strip.textScaled = true   -- its rows grow with the Looks' text size
    p.strip:SetFrameLevel(clip:GetFrameLevel() + 10)
    p.strip:SetOnSelect(function(key) CC:PanelPartClicked(key) end)
    p.stripGrip = SetupGrip(p.strip.grip, nil)
    p.empty = CreateFrame("Frame", nil, clip)
    p.empty.text = p.empty:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.empty.text:SetTextColor(DIM[1], DIM[2], DIM[3])
    p.empty.text:SetPoint("TOPLEFT", p.empty, "TOPLEFT", 4, -3)
    p.empty.text:SetPoint("RIGHT", p.empty, "RIGHT", -4, 0)
    p.empty.text:SetJustifyH("LEFT")
    p.glow = NewGlow(p)

    -- the edge tab (element 6, the kit's): part of the frame, above the panel where they meet so the panel's
    -- edge doesn't show between them; one per side, made when first needed (left now)
    p.edgeTabs = {}
    self.panelEdgeTab = self:PanelEdgeTab("left")
    self.panelDockGlow = self:NewEdgeGlow()
    self:BuildPanelOrb()
    self:PlaceOnePanel()
    return p
end

-- The gear's Size (db.panel.scale, 0.8 to 1.5): the panel, its loose parts, its edge tab and its orb.
function CC:PanelScale()
    local v = tonumber(self.db and self.db.panel and self.db.panel.scale) or 1
    return math.max(SCALE_MIN, math.min(SCALE_MAX, v))
end

-- The edge tab overlaps the panel's edge (the Looks' Edge size, 1 unit by default) so no seam shows.
local function EdgeOverlap()
    local o = CC:LookOptions()
    return math.max(1, tonumber(o.edge) or 1)
end

-- The panel's size in UIParent units: its width by the width setting, its height as laid out.
local function PanelWidthUI(self)
    return ((WIDTHS[self.db.panel.width] or WIDTHS.normal) + PAD * 2) * self:PanelScale()
end
local function PanelSizeUI(self, p)
    return PanelWidthUI(self), (p:GetHeight() or 0) * self:PanelScale()
end

-- Room for the panel beside the action bars, each side: free width (screen edge to the bars' edge, less GAP_BARS)
-- at least the panel's width at its scale (without it, on top of the bars on that side). Kept for OnBars; true
-- when it changed. Pure reads.
function CC:CheckBottomRoom()
    if not (self.db and self.db.panel) then return false end
    local uw = UIParent:GetWidth() or 0
    local bl, br = self:ActionBarsRect()
    local w = PanelWidthUI(self)
    local left, right = bl - GAP_BARS >= w, uw - br - GAP_BARS >= w
    local changed = left ~= bottomRoom.left or right ~= bottomRoom.right
    bottomRoom.left, bottomRoom.right = left, right
    return changed
end

-- Room on that side of the bars ("left" / "right"), or on either side (nil), as last checked.
function CC:BottomRoom(side)
    if side then return bottomRoom[side] and true or false end
    return (bottomRoom.left or bottomRoom.right) and true or false
end

-- Where a bottom panel of width w may sit along the bottom edge (its left x): beside the action bars, left or
-- right of them, GAP_BARS from them, on the screen (no room: as close as it can, on the screen); on top of them
-- (onBars), within the bars' span or the screen, whichever is narrower.
function CC:PanelBottomRange(w, side, onBars)
    local uw = UIParent:GetWidth()
    local bl, br, bt = self:ActionBarsRect()
    -- the screen's left end for CDC: past Blizzard's raid frame manager where its tab is beside the panel
    local p = self.onePanel
    local _, ph = 0, 0
    if p then _, ph = PanelSizeUI(self, p) end
    local y1 = onBars and ((bt or 0) + BARS_LIFT) or 0
    local left = DockLeft(y1, y1 + (ph or 0))
    if onBars then
        local lo = math.min(math.max(left, bl), math.max(left, uw - w))
        return lo, math.max(lo, math.min(uw, br) - w)
    end
    if side == "right" then
        local lo = br + GAP_BARS
        return math.min(lo, math.max(0, uw - w)), math.max(0, uw - w)
    end
    local hi = bl - GAP_BARS - w
    return left, math.max(left, hi)
end

-- Places are kept in UIParent's units; a frame's own offsets are in its own scale.
function CC:PlaceOnePanel()
    local p = self.onePanel
    if not p then return end
    FollowRaidManager()
    self:CheckBottomRoom()
    p.placedRoom = RoomKey()
    local db = self.db.panel
    local edge = EdgeOf(db)
    local s = self:PanelScale()
    local uh = UIParent:GetHeight()
    local w, h = PanelSizeUI(self, p)
    -- left / right: the top's distance from the screen's top (the default spot as before, else along kept on
    -- the screen); bottom: the left x within its side of the bars (the default snug against them), or on top of
    -- them along their span (the default from their left end on the left, to their right end on the right)
    local top = math.floor(uh * DOCK_TOP)
    local along = tonumber(db.along)
    if along and (edge == "left" or edge == "right") then top = Clamp(along, 0, uh - h) end
    local bx, by = nil, 0
    local onBars = OnBars(db)
    p.onBars = onBars
    if edge == "bottom" then
        local side = SideOf(db)
        local lo, hi = self:PanelBottomRange(w, side, onBars)
        if onBars then
            bx = along and Clamp(along, lo, hi) or (side == "right" and hi or lo)
            local _, _, bt = self:ActionBarsRect()
            by = (bt or 0) + BARS_LIFT
        else
            bx = along and Clamp(along, lo, hi) or (side == "right" and lo or hi)
        end
    end
    p.topNow = top
    p.alongNow = edge == "bottom" and bx or top
    local left = DockLeft(uh - top - h, uh - top)
    -- the CDC tab for this edge (the others hide): on the open panel's outer edge, on the screen's edge while
    -- put away, standing on the panel's top on the bottom edge
    local tab = self:PanelEdgeTab(TAB_SIDE[edge])
    for _, t in pairs(p.edgeTabs) do
        if t ~= tab and t:IsShown() then t:Hide() end
    end
    self.panelEdgeTab = tab
    tab:SetScale(s)
    tab:ClearAllPoints()
    local onPanel = edge == "bottom" or not (db.away or edge == "loose")
    tab.placedAs = edge .. (onPanel and ":on" or ":off")
    if edge == "bottom" then
        tab:SetPoint("BOTTOMLEFT", p, "TOPLEFT", UP_TAB_X, -(tab.reach or 2))
    elseif edge == "right" then
        if onPanel then
            tab:SetPoint("TOPRIGHT", p, "TOPLEFT", EdgeOverlap(), -TAB_DOWN)   -- part of the open panel's inner side
        else
            tab:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, -(top + TAB_DOWN) / s)   -- on the screen's edge
        end
    elseif onPanel then
        tab:SetPoint("TOPLEFT", p, "TOPRIGHT", -EdgeOverlap(), -TAB_DOWN)   -- part of the open panel's outer edge
    else
        tab:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / s, -(top + TAB_DOWN) / s)   -- on the screen's edge
    end
    if Frozen(p) then
        Hold()
        return
    end
    self:PlaceOrb()
    if math.abs(p:GetScale() - s) > 0.001 then p:SetScale(s) end
    p:ClearAllPoints()
    if edge == "loose" then
        p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (tonumber(db.x) or 40) / s, (tonumber(db.y) or -top) / s)
    elseif edge == "right" then
        p:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, -top / s)
    elseif edge == "bottom" then
        p:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bx / s, by / s)   -- on the screen's bottom, or on the bars
    else
        p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / s, -top / s)
    end
    -- docked, the side against the screen's edge (or resting on the bars) has no edge and no curve, in every
    -- style (element 2)
    self:SetPanelFrameFlush(p, edge ~= "loose" and edge or nil)
    p:SetClampedToScreen(true)
    p.undock.docked = edge ~= "loose"   -- the undock button: off the edge, or back on it (its tip says which)
end

-------------------------------------------------------------------------------
-- Moving the panel (pass 7, 1 C and 2 B)
-------------------------------------------------------------------------------

-- The title row's drag begins: a docked panel comes off its edge at once, opened, where it is.
function CC:UndockForDrag()
    local p, db = self.onePanel, self.db.panel
    local edge = EdgeOf(db)
    if edge == "loose" then return end
    local r = self:WindowRect(p)
    db.lastEdge = edge
    db.edge = "loose"
    db.away = false
    if r then db.x, db.y = math.floor(r[1] + 0.5), math.floor(r[4] - UIParent:GetHeight() + 0.5) end
    self:PlaceOnePanel()
    self:RefreshOnePanel(true)
end

-- The edge a dragged (loose) panel would dock on: the nearest of the left edge (past the raid frame manager),
-- the right edge and the bottom edge on the side of the action bars its middle is on (beside them while that
-- side has room for the panel, else on top of them: its bottom near their top edge), within NEAR; nil when none
-- is.
-- Returns edge, bottom side, distance.
function CC:PanelDockTarget()
    local p = self.onePanel
    local r = p and self:WindowRect(p)
    if not r then return nil end
    local uw = UIParent:GetWidth()
    local bl, br, bt = self:ActionBarsRect()
    self:CheckBottomRoom()
    local best, side, d
    local function Try(e, dist, sd)
        dist = math.max(0, dist)
        if dist < NEAR and (not d or dist < d) then best, side, d = e, sd, dist end
    end
    Try("left", r[1] - DockLeft(r[2], r[4]))
    Try("right", uw - r[3])
    -- the bottom: beside the bars on a side with room for the panel, else on top of them on that side
    local bs = (r[1] + r[3]) / 2 < (bl + br) / 2 and "left" or "right"
    if bottomRoom[bs] then Try("bottom", r[2], bs) else Try("bottom", math.abs(r[2] - ((bt or 0) + BARS_LIFT)), bs) end
    return best, side, d
end

-- The ACCENT strip along the edge it would dock on, or none. The bottom: beside the bars, that side's free
-- stretch of the screen's bottom; on top of them (no room beside), that half of the bars' top line (g.lift its
-- height above the screen's bottom, 0 on an edge).
function CC:ShowDockGlow(edge, side)
    local g = self.panelDockGlow
    if not g then return end
    if not edge then
        if g:IsShown() then g:Hide() end
        return
    end
    g.lift = 0
    if edge == "bottom" and not bottomRoom[side] then
        local uw = UIParent:GetWidth()
        local bl, br, bt = self:ActionBarsRect()
        local a, b = math.max(0, bl), math.min(uw, br)
        local mid = (a + b) / 2
        if side == "right" then g:ShowAlong("bottom", mid, b) else g:ShowAlong("bottom", a, mid) end
        g.lift = bt or 0
        g:ClearAllPoints()
        g:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", side == "right" and mid or a, g.lift)
    elseif edge == "bottom" then
        local uw = UIParent:GetWidth()
        local bl, br = self:ActionBarsRect()
        if side == "right" then g:ShowAlong("bottom", br + GAP_BARS, uw) else g:ShowAlong("bottom", 0, math.max(1, bl - GAP_BARS)) end
    else
        g:ShowAlong(edge)
    end
end

-- The title row let go: docked on the glowing edge at that spot, else loose where it was dropped.
function CC:DropOnePanel()
    local p, db = self.onePanel, self.db.panel
    local edge, side = self:PanelDockTarget()
    self:ShowDockGlow(nil)
    local r = self:WindowRect(p)
    local uh = UIParent:GetHeight()
    if edge and r then
        db.edge = edge
        if edge == "bottom" then
            db.bottomSide = side
            db.along = math.floor(r[1] + 0.5)
        else
            db.along = math.floor(uh - r[4] + 0.5)
        end
        db.away = false
    elseif r then
        db.edge = "loose"
        db.x, db.y = math.floor(r[1] + 0.5), math.floor(r[4] - uh + 0.5)
    end
    self:PlaceOnePanel()
    if edge then db.along = math.floor(p.alongNow + 0.5) end   -- kept as placed (on the screen, clear of the bars)
    self:RefreshOnePanel(true)
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
end

-- One step of a CDC tab slide: along the edge with the cursor; pulled PULLOFF off it, loose and following.
function CC:SlidePanel(t)
    local p, db = self.onePanel, self.db.panel
    local sl = t.slide
    local edge = EdgeOf(db)
    if not (p and sl) or edge == "loose" or Frozen(p) then return end
    local x, y = Cursor()
    local dx, dy = x - sl.x, y - sl.y
    local perp
    if edge == "bottom" then
        perp = dy
        db.along = sl.along + dx
    else
        perp = edge == "left" and dx or -dx
        db.along = sl.along - dy
    end
    -- off the edge: loose, where the cursor took it (not while put away: nothing shows to pull)
    if perp > PULLOFF and sl.r0 and p:IsShown() then
        db.along = math.floor(sl.along + 0.5)
        db.lastEdge = edge
        db.edge = "loose"
        db.away = false
        db.x = math.floor(sl.r0[1] + dx + 0.5)
        db.y = math.floor(sl.r0[4] + dy - UIParent:GetHeight() + 0.5)
        self:PlaceOnePanel()
        self:RefreshOnePanel(true)
        self:PanelPulledOff(t)
        return
    end
    self:PlaceOnePanel()
    db.along = math.floor(p.alongNow + 0.5)
end

function CC:ShowPanelGlow(on)
    local p = self.onePanel
    if p then Shown(p.glow, on and true or false) end
end

-- The panel opens in a group as today's windows did (always, only in combat or only on a boss: showWindows),
-- unless its close button shut it; solo only when /cdc or the minimap button opened it.
function CC:OnePanelWanted()
    if not self:OnePanelMode() then return false end
    if self.sampling or self.sample or self.tour then return true end   -- a sample or the tour shows it, even solo
    if self.db.panel.closed then return false end
    if IsInGroup() then return (self:WindowsWanted() or self.panelForced) and true or false end
    return self.onePanelSolo == true
end

-- Raid lead parts and windows alike show in a group by the windows' rules (Separate's own part windows too).
-- Solo they show once the player opened CDC: the panel by /cdc or the minimap, or in Separate the main window
-- (the owner's walk, 24 Nov: "viewable and able to be configured even when not in party/raid").
local function PartsWanted()
    if CC.sampling or CC.sample or CC.tour then return true end
    if not IsInGroup() then
        if CC:OnePanelMode() then return CC.onePanelSolo == true end
        return CC.panelForced == true and CC.frame ~= nil and CC.frame:IsShown() and true or false
    end
    return (CC:WindowsWanted() or CC.panelForced) and true or false
end

-- /cdc and the minimap's click: open it as the edge tab or the orb would (folded or put away, it comes back).
function CC:OpenOnePanel()
    local db = self.db.panel
    if db.folded then
        if Frozen(self.onePanel) then
            Wait()   -- folded in a fight the panel can't show: it opens after it
        else
            db.folded = false
            if CC.PANEL_EDGES[db.foldedFrom] then db.edge = db.foldedFrom end
            self:PlaceOnePanel()
        end
    end
    db.closed, db.away = false, false
    self.panelForced = true
    if not IsInGroup() then self.onePanelSolo = true end
    self:RefreshOnePanel(true)
end

function CC:CloseOnePanel()
    self.db.panel.closed = true
    self.panelForced, self.onePanelSolo = nil, nil
    if self.panelSettings then self.panelSettings:Hide() end
    self:RefreshOnePanel(true)
end

function CC:ToggleOnePanel()
    local p = self.onePanel
    if p and p:IsShown() then self:CloseOnePanel() else self:OpenOnePanel() end
end

function CC:PutPanelAway(away)
    -- on the bottom edge it folds to its title row: the inside hides, which waits while it holds the main panel
    if EdgeOf(self.db.panel) == "bottom" and Frozen(self.onePanel) then
        Wait()
        return
    end
    self.db.panel.away = away and true or false
    if away and self.panelSettings then self.panelSettings:Hide() end
    if not away then self.db.panel.closed = false end
    self:RefreshOnePanel(true)
end

-------------------------------------------------------------------------------
-- Laying the panel out
-------------------------------------------------------------------------------

local addRun, addUnit = 0, ""   -- the run and part the next entry belongs to (ReverseChain, the bottom edge)
local function Add(f, h, x, s, top, fixed)
    chainN = chainN + 1
    local e = chain[chainN]
    if not e then
        e = {}
        chain[chainN] = e
    end
    e.f, e.h, e.x, e.s, e.top, e.fixed = f, h or 0, x or 0, s or 1, top or 0, fixed or false
    e.run, e.unit = addRun, addUnit
    placed[f] = true
end

local function AddBody(key, host, inner)
    local f, h, x, s, top, fixed = Body(key, host, inner)
    if f then Add(f, h, x, s, top, fixed) end
end

-- The part a sample or the tour is showing (Tour.lua): listed even when it is off, and open.
function CC:PanelShowing()
    return self.panelShowing or (self.sample and self.sample.key) or nil
end

-- The parts this role sees in the panel (not the loose ones), in CC.PANEL_PARTS order.
local visible = {}
local function VisibleParts(self, role)
    for i = #visible, 1, -1 do visible[i] = nil end
    local showing = self:PanelShowing()
    for _, part in ipairs(CC.PANEL_PARTS) do
        if (self:PanelPartOn(part.key, role) or part.key == showing) and not self.looseWindows[part.key] then
            visible[#visible + 1] = part
        end
    end
    return visible
end

local function Head(p, key)
    local h = p.heads[key]
    if not h then
        h = NewHead(key)
        p.heads[key] = h
    end
    return h
end

-- A tab's count (the dead on the dead list's tab): a kit badge after its text. The kit's tabs fit their text
-- alone, so the text takes trailing spaces until it has room for the badge (the kit has no badge on a tab).
local function TabBadge(t, n)
    local b = t.cdcBadge
    if not b then
        if not n or n == 0 then return end
        b = CC:NewBadge(t)
        t.cdcBadge = b
    end
    b:SetCount(n)
    if not b:IsShown() then return end
    local base = t.text:GetText() or ""
    local w0 = t.text:GetStringWidth() or 0
    local want = w0 + 3 + (b:GetWidth() or 14)
    local pad = ""
    for _ = 1, 12 do
        if (t.text:GetStringWidth() or 0) >= want then break end
        pad = pad .. " "
        t.text:SetText(base .. pad)
    end
    b:ClearAllPoints()
    b:SetPoint("LEFT", t.text, "LEFT", w0 + 3, 0)
end

-- Tabs mode: the kit's strip (wrapping only when the tabs don't fit), the chosen one lit, leader tabs pale gold,
-- the grip at the first row's right end; returns the chosen part's key and the strip's height.
local stripItems = {}
local function LayoutStrip(self, p, list, inner, frozen)
    local db = self.db.panel
    local cur
    local showing = self:PanelShowing()
    for _, part in ipairs(list) do
        if part.key == db.tab and not cur then cur = part.key end
        if part.key == showing then cur = part.key end
    end
    cur = cur or list[1].key
    if frozen and self.hostedBy.main == p.clip then
        -- the main panel stays as it is until the fight ends: chosen while it shows, never chosen while hidden
        if self.frame:IsShown() then
            if cur ~= "main" then pending = true end
            cur = "main"
        elseif cur == "main" then
            pending = true
            cur = nil
            for _, part in ipairs(list) do
                if not cur and part.key ~= "main" then cur = part.key end
            end
        end
    end
    for i = #stripItems, 1, -1 do stripItems[i] = nil end
    for i, part in ipairs(list) do
        local item = stripItems[i] or {}
        item.key, item.label, item.lead = part.key, self:PanelPartLabel(part.key), part.leader and true or false
        stripItems[i] = item
    end
    local strip = p.strip
    strip:SetTabs(stripItems)
    wipe(p.tabs)
    for i, item in ipairs(stripItems) do
        local t = strip.tabs[i]
        p.tabs[item.key] = t
        TabBadge(t, self:PanelPartBadge(item.key))
    end
    for i = #stripItems + 1, #strip.tabs do
        local b = strip.tabs[i].cdcBadge
        if b then b:Hide() end
    end
    strip:Select(cur)
    p.stripGrip.key = cur
    Shown(p.stripGrip, cur ~= nil)
    local h = strip:Layout(inner)
    return cur, h + 3
end

-- The title row (element 3) at the Looks' text size: as tall as its text, the name, the dim count and the
-- title buttons centred in it. The name and count never run under the buttons: short of room the count goes
-- first, then the name is cut short. Returns the title row's whole height (TITLE_H at text 1). On the bottom
-- edge (bottom true) the row lies along the panel's bottom, the fold toggle at its start (open: down; folded:
-- up), and the line over it while open.
local function LayoutTitleRow(p, width, runs, bottom, folded)
    local rowH = TH(ROW_H)
    local bx = math.floor((rowH - ROW_H) / 2)
    p.title:ClearAllPoints()
    p.close:ClearAllPoints()
    if bottom then
        p.fold:ClearAllPoints()
        p.fold:SetPoint("LEFT", p, "BOTTOMLEFT", TITLE_X, BOT_PAD_B + rowH / 2)
        p.fold:SetOpen(not folded)
        Shown(p.fold, true)
        p.title:SetPoint("LEFT", p, "BOTTOMLEFT", TITLE_X + FOLD_X, BOT_PAD_B + rowH / 2)
        p.close:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -TITLE_X, BOT_PAD_B + bx)
        p.titleLine:ClearAllPoints()
        p.titleLine:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", TITLE_X, BOT_PAD_B + rowH + 5)
        p.titleLine:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -TITLE_X, BOT_PAD_B + rowH + 5)
        Shown(p.titleLine, not folded)
    else
        Shown(p.fold, false)
        Shown(p.titleLine, false)
        p.title:SetPoint("LEFT", p, "TOPLEFT", TITLE_X, -(PAD_T + rowH / 2))
        p.close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -TITLE_X, -(PAD_T + bx))
    end
    local buttons = 0
    for _, b in ipairs({ p.close, p.orb, p.undock, p.gear }) do buttons = buttons + (b:GetWidth() or ROW_H) + TB_GAP end
    local room = width - TITLE_X * 2 - buttons - 2 - (bottom and FOLD_X or 0)   -- the title's left to just short of the gear
    p.title:SetWidth(0)                              -- its own width again, then measured
    local tw = p.title:GetStringWidth() or 0
    p.runs:SetText(runs or "")
    local rw = (runs and runs ~= "") and (8 + (p.runs:GetStringWidth() or 0)) or 0
    if tw + rw > room then
        p.runs:SetText("")
        if tw > room then p.title:SetWidth(math.max(1, room)) end
    end
    return PAD_T + rowH + 4
end

-- The panel's inside (p.clip) between the title row and the far padding: under the title row (top), or above
-- it on the bottom edge (no room at all while folded to the title row). Never in a fight (it holds the windows).
local function AnchorClip(p, bottom, folded, titleH)
    local rowH = TH(ROW_H)
    local key = (bottom and (folded and "bf" or "b") or "t") .. ":" .. titleH .. ":" .. rowH
    if p.clipAs == key then return end
    p.clipAs = key
    local clip = p.clip
    clip:ClearAllPoints()
    if bottom then
        clip:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -BOT_PAD_T)
        clip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -PAD, BOT_PAD_B + rowH + (folded and 0 or BOT_GAP))
    else
        clip:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -titleH)
        clip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -PAD, PAD_B)
    end
end

-- On the bottom edge the parts stack upward (the first part nearest the title row): the chain's runs (a group
-- label and its parts) last to first, each run's label still on top of it and its parts last to first, a
-- header still over its body. Add records each entry's run and part (addRun, addUnit; "label" for a label).
local segs = {}
local function ReverseChain()
    for i = #segs, 1, -1 do segs[i] = nil end
    for i = 1, chainN do
        local e = chain[i]
        local r = segs[#segs]
        if not r or r.id ~= e.run then
            r = { id = e.run, units = {} }
            segs[#segs + 1] = r
        end
        local u = r.units[#r.units]
        if not u or u.id ~= e.unit then
            u = { id = e.unit }
            r.units[#r.units + 1] = u
        end
        u[#u + 1] = e
    end
    local n = 0
    for ri = #segs, 1, -1 do
        local units = segs[ri].units
        local first = 1
        if units[1] and units[1].id == "label" then
            for _, e in ipairs(units[1]) do n = n + 1; chain[n] = e end
            first = 2
        end
        for ui = #units, first, -1 do
            for _, e in ipairs(units[ui]) do n = n + 1; chain[n] = e end
        end
    end
end

function CC:LayoutOnePanel()
    local p = self.onePanel
    if not p or layingOut or not self:OnePanelMode() then return end
    layingOut = true
    wipe(placed)
    chainN = 0
    local db = self.db.panel
    local inner = WIDTHS[db.width] or WIDTHS.normal
    local role = self:PanelRole()
    local frozen = Frozen(p)
    local list = VisibleParts(self, role)
    local open = type(db.open) == "table" and db.open or {}
    -- on the bottom edge: folded to its title row while put away (never in a fight while it holds the main panel)
    local bottom = EdgeOf(db) == "bottom"
    local foldBody = bottom and db.away == true
    if foldBody and frozen then
        pending = true
        foldBody = false
    end
    addRun, addUnit = 0, ""

    if foldBody then
        -- nothing inside: the title row and the tab on top of it
    elseif #list == 0 then
        p.empty.text:SetText(next(self.looseWindows) and L["Every part is out in its own window. Press the gear, then Put them all back."]
            or L["Everything is switched off. Press the gear to choose what the panel shows."])
        local emptyH = 30
        p.empty:SetWidth(inner)
        if self:TextScale() ~= 1 then emptyH = math.max(TH(30), math.ceil(3 + (p.empty.text:GetStringHeight() or 0) + 4)) end
        p.empty:SetSize(inner, emptyH)
        Add(p.empty, emptyH)
    elseif db.tabs then
        local cur, h = LayoutStrip(self, p, list, inner, frozen)
        Add(p.strip, h)
        if cur then AddBody(cur, p.clip, inner) end
    else
        local group
        local bars = self:HeaderBarsOn()
        for _, part in ipairs(list) do
            local key = part.key
            -- leaders see two groups: Leader (the lead parts, and the timeline when leading) and Everyone
            local g
            if key ~= "boss" then g = (part.leader or key == "timeline") and "lead" or "all" end
            if role == "lead" and g and g ~= group then
                group = g
                addRun, addUnit = addRun + 1, "label"
                p.groups[g]:SetHeight(TH(GROUP_H))
                Add(p.groups[g], TH(GROUP_H))
            end
            addUnit = key
            local isOpen = open[key] == true or key == self:PanelShowing()
            if key == "main" and frozen and self.hostedBy.main == p.clip then
                -- the main panel shows or hides only out of combat
                if isOpen ~= self.frame:IsShown() then pending = true end
                isOpen = self.frame:IsShown()
            end
            if not part.window then BuiltPart(key, p.clip) end   -- its count and folded line come from it
            local h = Head(p, key)
            h:SetWidth(inner)
            h.title:SetText(self:PanelPartLabel(key))
            SetArrow(h.arrow, isOpen)
            self:SetHeaderBar(h, bars)
            h.badge:SetCount(self:PanelPartBadge(key))
            h.sum:SetText(isOpen and "" or self:PanelPartSummary(key))
            h:SetHeight(TH(HEAD_H))
            h.grip:SetHeight(TH(HEAD_H))
            Add(h, TH(HEAD_H))
            if isOpen then AddBody(key, p.clip, inner) end
        end
    end

    -- the title row at the Looks' text size (the inside moves under or over a taller one, never in a fight);
    -- the padding round the inside: the title row and 9 under it, or on the bottom edge 9 over it and the
    -- title row (with its gap and line while open) under it
    local titleH = LayoutTitleRow(p, inner + PAD * 2, self:RunsCountText(), bottom, foldBody)
    if not frozen then
        p.titleH = titleH
        if bottom then
            p.chromeT, p.chromeB = BOT_PAD_T, BOT_PAD_B + TH(ROW_H) + (foldBody and 0 or BOT_GAP)
        else
            p.chromeT, p.chromeB = titleH, PAD_B
        end
        AnchorClip(p, bottom, foldBody, titleH)
        Shown(p.clip, not foldBody)
    end
    local chromeT, chromeB = p.chromeT or TITLE_H, p.chromeB or PAD_B
    local noteH = TH(NOTE_H)

    -- how tall: the contents, up to the room the screen gives (in combat, the height it had at the pull)
    local total = 0
    for i = 1, chainN do total = total + chain[i].h + (i > 1 and GAP or 0) end
    local uh = UIParent:GetHeight() / self:PanelScale()   -- the screen's height in the panel's own units
    local room = math.floor((EdgeOf(db) == "loose" and uh * 0.9 or uh * DOCK_ROOM) - chromeT - chromeB)
    local bodyH = math.max(noteH, math.min(total, room))
    if self.panelHeld then bodyH = math.max(noteH, self.panelHeld - chromeT - chromeB) end
    if foldBody then bodyH = 0 end
    local maxScroll = math.max(0, total - bodyH)
    local scroll = math.min(maxScroll, math.max(0, self.panelScroll or 0))
    self.panelScroll = scroll
    self.panelContentH = total

    -- on the bottom edge the parts stack upward from the title row (tabs keep their strip over the part shown),
    -- and the wheel's first place is the bottom, by the title row
    local shift = scroll
    if bottom and not foldBody then
        if not db.tabs then ReverseChain() end
        shift = maxScroll - scroll
    end

    -- every part straight on the panel's inside, at its place down the column. (They used to hang one from the
    -- next; in the game a part WoW couldn't place then left every part under it unplaced too, an empty box, the
    -- owner's walk 24 Nov.) A part that grows lays the panel out again (HeldSizeChanged, part.onResize).
    local y = 0
    for i = 1, chainN do
        local e = chain[i]
        if i > 1 then y = y + GAP end
        if not e.fixed then
            e.f:ClearAllPoints()
            e.f:SetPoint("TOPLEFT", p.clip, "TOPLEFT", e.x / e.s, (shift - y) / e.s + e.top)
            Shown(e.f, true)
        end
        y = y + e.h
    end

    -- what this layout didn't place goes (the main panel only out of combat)
    for _, h in pairs(p.heads) do
        if not placed[h] then h:Hide() end
    end
    for _, g in pairs(p.groups) do
        if not placed[g] then g:Hide() end
    end
    if not placed[p.strip] then p.strip:Hide() end
    if not placed[p.empty] then p.empty:Hide() end
    for _, n in pairs(self.panelNotes) do
        if n:GetParent() == p.clip and not placed[n] then n:Hide() end
    end
    for _, b in pairs(self.panelBuilt) do
        if b:GetParent() == p.clip and not placed[b] then b:Hide() end
    end
    for key, host in pairs(self.hostedBy) do
        if host == p.clip then
            local f = WindowFrame(key)
            if f and not placed[f] and f:IsShown() then
                if Frozen(f) then pending = true else f:Hide() end
            end
        end
    end

    if not frozen then
        p:SetWidth(inner + PAD * 2)
        if not self.panelHeld then p:SetHeight(chromeT + bodyH + chromeB) end
    end
    layingOut = false
end

-------------------------------------------------------------------------------
-- Loose parts: a small window each (title, count, the put-back button), and in Separate the raid lead parts'
-- own windows
-------------------------------------------------------------------------------

local function LooseDragUpdate(lw)
    -- the mouse button is up and no drag-stop came (the frame that started it changed or went): let go here
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        for key, w in pairs(CC.looseWindows) do
            if w == lw then CC:DropLoosePart(key) return end
        end
        lw.dragging = nil
        lw:StopMovingOrSizing()
        lw:SetScript("OnUpdate", nil)
        return
    end
    CC:ShowPanelGlow(CC:OnePanelMode() and CC:NearPanel(lw))
end

local function LooseDragStart(lw)
    if Frozen(lw) then
        Wait()
        return
    end
    lw.dragging = true
    lw:StartMoving()
    lw:SetScript("OnUpdate", LooseDragUpdate)
end

local function LooseDragStop(lw)
    if lw.dragging then CC:DropLoosePart(lw.key) end
end

local function BackClick(b) CC:PutPartBack(b.key) end
local function CloseLooseClick(b) CC:CloseLoosePart(b.key) end

-- The scroll's wheel and thumb do nothing while the window can't move what it holds (the main panel's Cast
-- button in a fight).
local function GuardScroll(lw)
    local sf = lw.scroll
    local wheel = sf:GetScript("OnMouseWheel")
    sf:SetScript("OnMouseWheel", function(wd, delta) if not Frozen(lw) then wheel(wd, delta) end end)
    local down = sf.thumb:GetScript("OnMouseDown")
    sf.thumb:SetScript("OnMouseDown", function(...) if not Frozen(lw) then down(...) end end)
end

-- A pulled-out part's window (element 11): the window style, the part's name and dim summary in its title row,
-- the put-back and close title buttons, its contents in the kit's scroll (taller than 380, it scrolls).
local function LooseWindow(key)
    local lw = looseFrames[key]
    if lw then return lw end
    lw = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    lw.key = key
    lw:SetSize(LOOSE_DEFAULT_W + PAD * 2, LOOSE_TITLE + NOTE_H + LOOSE_PAD_B)
    CC:StylePanelFrame(lw, EDGE[1], EDGE[2], EDGE[3])
    lw:RegisterForDrag("LeftButton")
    lw:SetScript("OnDragStart", LooseDragStart)
    lw:SetScript("OnDragStop", LooseDragStop)
    lw.close = TitleButton(lw, "close", L["Close (the panel's gear shows it again)"], CloseLooseClick)
    lw.close.key = key
    lw.close:SetPoint("TOPRIGHT", lw, "TOPRIGHT", -TITLE_X, -PAD_T)
    lw.back = TitleButton(lw, "putback", L["Put back in the panel"], BackClick)
    lw.back.key = key
    lw.back:SetPoint("RIGHT", lw.close, "LEFT", -TB_GAP, 0)
    lw.title = lw:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lw.title:SetPoint("LEFT", lw, "TOPLEFT", TITLE_X, -(PAD_T + ROW_H / 2))
    lw.badge = CC:NewBadge(lw)
    lw.badge:SetPoint("LEFT", lw.title, "RIGHT", 3, 0)
    lw.sum = lw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lw.sum:SetTextColor(DIM[1], DIM[2], DIM[3])
    lw.sum:SetJustifyH("LEFT")
    lw.sum:SetWordWrap(false)
    lw.sum:SetPoint("RIGHT", lw.back, "LEFT", -6, 0)
    lw.scroll = CC:NewScroll(lw)
    lw.scroll:SetPoint("TOPLEFT", lw, "TOPLEFT", PAD, -LOOSE_TITLE)
    lw.scroll:SetSize(LOOSE_DEFAULT_W, NOTE_H)
    GuardScroll(lw)
    lw.body = lw.scroll.child   -- what the part sits in
    lw:Hide()
    looseFrames[key] = lw
    return lw
end

local function PlaceLoose(lw, pos)
    if Frozen(lw) then return end
    lw.stackedAt = nil
    local s = CC:PanelScale()
    if math.abs(lw:GetScale() - s) > 0.001 then lw:SetScale(s) end
    lw:ClearAllPoints()
    lw:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (tonumber(pos and pos[1]) or 360) / s, (tonumber(pos and pos[2]) or -200) / s)
    lw:SetClampedToScreen(true)
end

local SCROLL_ROOM = 8   -- the kit's thin bar (6) and its gap, beside the contents while they scroll

-- Lay one loose part's window out: its title, count, summary and contents (scrolling past 380).
function CC:LayoutLoosePart(key)
    local lw = self.looseWindows[key]
    if not lw or Frozen(lw) then return end
    -- its title row at the Looks' text size, as the panel's
    local rowH = TH(ROW_H)
    local titleH = TitleH()
    lw.title:SetPoint("LEFT", lw, "TOPLEFT", TITLE_X, -(PAD_T + rowH / 2))
    lw.close:SetPoint("TOPRIGHT", lw, "TOPRIGHT", -TITLE_X, -(PAD_T + math.floor((rowH - ROW_H) / 2)))
    lw.scroll:SetPoint("TOPLEFT", lw, "TOPLEFT", PAD, -titleH)
    lw.title:SetText(self:PanelPartLabel(key))
    lw.badge:SetCount(self:PanelPartBadge(key))
    lw.sum:ClearAllPoints()
    lw.sum:SetPoint("LEFT", lw.badge:IsShown() and lw.badge or lw.title, "RIGHT", 8, 0)
    lw.sum:SetPoint("RIGHT", lw.back, "LEFT", -6, 0)
    lw.sum:SetText(self:PanelPartSummary(key))
    Shown(lw.back, self:OnePanelMode())
    local part = self:PanelPart(key)
    local width = (part and not part.window) and (LOOSE_W[key] or LOOSE_DEFAULT_W) or nil
    local f, h, _, s, top = Body(key, lw.body, width)
    local w = width or LOOSE_DEFAULT_W
    if f then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", lw.body, "TOPLEFT", 0, top)
        Shown(f, true)
        if not width then w = math.max(120, (f:GetWidth() or 0) * s) end
    end
    h = h or TH(NOTE_H)
    local over = h > LOOSE_MAX
    local view = over and LOOSE_MAX or h
    local sw = w + (over and SCROLL_ROOM or 0)
    lw.scroll:SetSize(sw, view)
    lw.scroll:SetContentHeight(h)
    lw.scrolls = over
    lw:SetSize(sw + PAD * 2, titleH + view + LOOSE_PAD_B)
end

-- A loose part's close button: the part goes off for this role (the panel's gear, or Settings, turns it on
-- again, back in the same window).
function CC:CloseLoosePart(key)
    if not self:PanelPart(key) then return end
    self:SetPanelPartOn(key, false)
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
end

-- Open key's loose window at its saved place, holding the part.
function CC:OpenLoosePart(key)
    local lw = LooseWindow(key)
    self.looseWindows[key] = lw
    PlaceLoose(lw, self.db.panel.loose[key])
    self:LayoutLoosePart(key)
    return lw
end

-- The part leaves its loose window (it goes back in the panel at the next layout, or to its own window in
-- Separate).
local function ReleaseLoose(self, key)
    local lw = self.looseWindows[key]
    if not lw then return true end
    if Frozen(lw) then
        Wait()
        return false
    end
    self.looseWindows[key] = nil
    self.db.panel.loose[key] = nil
    lw:SetScript("OnUpdate", nil)
    lw:Hide()
    local p = self.onePanel
    if self.hostedBy[key] == lw.body then
        if self:OnePanelMode() and p then
            local f = Host(key, p.clip)
            if f then f:Hide() end
        else
            Unhost(key)
        end
    end
    local part, note = self.panelBuilt[key], self.panelNotes[key]
    for _, f in ipairs({ part or false, note or false }) do
        if f and f:GetParent() == lw.body then
            if p then f:SetParent(p.clip) end
            f:Hide()
        end
    end
    return true
end

function CC:NearPanel(lw)
    local p = self.onePanel
    if not (p and lw and p:IsVisible()) then return false end
    local a, r = self:WindowRect(p), self:WindowRect(lw)
    if not (a and r) then return false end
    local dx = math.max(0, a[1] - r[3], r[1] - a[3])
    local dy = math.max(0, a[2] - r[4], r[2] - a[4])
    return dx < SNAP and dy < SNAP
end

-- Out of the panel: a drag takes it under the cursor and keeps it moving; a click puts it beside the panel.
function CC:PullPanelPart(key, follow)
    if not self:OnePanelMode() or self.looseWindows[key] or not self:PanelPart(key) then return end
    if key == "main" and Frozen(self.frame) then
        Wait(L["The main panel comes out after the fight."])
        return
    end
    local uh = UIParent:GetHeight()
    local x, y
    if follow then
        local cx, cy = GetCursorPosition()
        local sc = UIParent:GetEffectiveScale()
        x, y = (cx or 0) / sc - 30, (cy or 0) / sc - uh + 8
    else
        local p = self.onePanel
        local r = p and p:IsShown() and self:WindowRect(p)
        local n = Count(self.looseWindows)
        x = r and (r[3] + 10) or 360
        y = (r and (r[4] - uh) or -200) - 10 - n * 26
    end
    self.db.panel.loose[key] = { math.floor(x + 0.5), math.floor(y + 0.5) }
    local lw = self:OpenLoosePart(key)
    Shown(lw, true)
    self:LayoutOnePanel()
    if follow and not Frozen(lw) then
        lw.dragging = true
        lw:StartMoving()
        lw:SetScript("OnUpdate", LooseDragUpdate)
    end
end

-- A loose part let go: its place is kept; near the panel it goes back in.
function CC:DropLoosePart(key)
    local lw = self.looseWindows[key]
    if not lw or not lw.dragging then return end
    lw.dragging = nil
    lw:StopMovingOrSizing()
    lw:SetUserPlaced(false)
    lw:SetScript("OnUpdate", nil)
    self:ShowPanelGlow(false)
    local near = self:OnePanelMode() and self:NearPanel(lw)
    local r = self:WindowRect(lw)
    if r then
        self.db.panel.loose[key] = { math.floor(r[1] + 0.5), math.floor(r[4] - UIParent:GetHeight() + 0.5) }
        PlaceLoose(lw, self.db.panel.loose[key])
    end
    if near then self:PutPartBack(key) end
end

function CC:PutPartBack(key)
    if not self.looseWindows[key] or not self:OnePanelMode() then return false end
    if not ReleaseLoose(self, key) then return false end
    self:RefreshOnePanel(true)
    return true
end

-- /cdc join and the settings' Put them all back.
function CC:PutAllPartsBack()
    if not self:OnePanelMode() then
        print(TAG .. L["Every part is its own window in the Separate style; /cdc panel puts them in one panel."])
        return 0
    end
    local n = 0
    for key in pairs(CC.looseWindows) do
        if ReleaseLoose(self, key) then n = n + 1 end
    end
    if n == 1 then
        print(TAG .. L["1 part is back in the panel."])
    elseif n > 1 then
        print(TAG .. string.format(L["%d parts are back in the panel."], n))
    else
        print(TAG .. L["No part is out of the panel."])
    end
    self:RefreshOnePanel(true)
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
    return n
end

-- Separate: each raid lead part that is on and built gets its own window, down the left side. One the player
-- hasn't dragged (no db.panel.loose[key]) is stacked under the one above at its height now, so a part that
-- grows never runs into the next; a new column starts where the screen ends. A dragged one keeps its place.
local APART_GAP = 8
local function RefreshApartWindows(self)
    local role, wanted = self:PanelRole(), PartsWanted()
    local uh = UIParent:GetHeight()
    local top = -math.floor(uh * DOCK_TOP)
    local x, y, colW = 10, top, 0
    for _, part in ipairs(CC.PANEL_PARTS) do
        local key = part.key
        local on = not part.window and self:PanelPartOn(key, role) and type(CC.PART_BUILDERS[key]) == "function"
        local lw = self.looseWindows[key]
        if on and not lw then lw = self:OpenLoosePart(key) end
        if lw then
            if on and wanted then
                Shown(lw, true)
                self:LayoutLoosePart(key)
                if not self.db.panel.loose[key] and not lw.dragging and not Frozen(lw) then
                    local h = lw:GetHeight() * lw:GetScale()
                    if y ~= top and y - h < -uh then x, y, colW = x + colW + APART_GAP, top, 0 end
                    local at = x .. ":" .. y .. ":" .. self:PanelScale()
                    if lw.stackedAt ~= at then
                        PlaceLoose(lw, { x, y })
                        lw.stackedAt = at
                    end
                    y = y - h - APART_GAP
                    colW = math.max(colW, lw:GetWidth() * lw:GetScale())
                end
            elseif not Frozen(lw) then
                lw:Hide()
            end
        end
    end
end

local function RefreshLooseWindows(self, wanted)
    local role = self:PanelRole()
    for key, lw in pairs(self.looseWindows) do
        local on = self:PanelPartOn(key, role)
        if on and wanted then
            Shown(lw, true)
            self:LayoutLoosePart(key)
        elseif not Frozen(lw) then
            lw:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- Refresh, style and settings
-------------------------------------------------------------------------------

-- Shown or hidden by the rules, then laid out (now: after a change, not on the ticker's beat).
function CC:RefreshOnePanel(now)
    if not self.db then return end
    if not now then
        local t = GetTime()
        if t - lastTick < self:TickRate("panel") - 0.001 then return end
        lastTick = t
    end
    if not self:OnePanelMode() then
        RefreshApartWindows(self)
        return
    end
    local p = self.onePanel
    if not p then return end
    local db = self.db.panel
    -- on the bottom: the room beside the bars rechecked (the bars, the screen or the scale may have changed);
    -- placed again (beside them or on top of them) when it differs from the room it was placed with
    if EdgeOf(db) == "bottom" then self:CheckBottomRoom() end
    if EdgeOf(db) == "bottom" and p.placedRoom ~= RoomKey() then
        self:PlaceOnePanel()
        if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
    end
    local wanted = self:OnePanelWanted()
    local folded = db.folded == true
    local edge = EdgeOf(db)
    -- put away on the bottom edge it stays as its title row
    local show = wanted and not folded and (edge == "bottom" or not db.away)
    if p:IsShown() ~= show then
        if Frozen(p) then
            Hold()
        else
            p:SetShown(show)
            if not show then
                -- the windows it holds stop drawing while it is hidden
                for key, host in pairs(self.hostedBy) do
                    if host == p.clip then
                        local f = WindowFrame(key)
                        if f and f:IsShown() then f:Hide() end
                    end
                end
            end
        end
    end
    -- the edge tab: on the docked panel's edge while it is open, on the screen's edge while it is put away
    -- (standing on the bottom panel's top, folded or not)
    local tab = self.panelEdgeTab
    local docked = edge ~= "loose"
    Shown(tab, (wanted and not folded and (db.away or (docked and p:IsShown()))) and true or false)
    if tab:IsShown() then
        local onPanel = edge == "bottom" or not (db.away or edge == "loose")
        if tab.placedAs ~= edge .. (onPanel and ":on" or ":off") then
            self:PlaceOnePanel()   -- on the open panel's edge, or back on the screen's edge
            tab = self.panelEdgeTab
            Shown(tab, true)
        end
        tab:SetBadge(Count(self.deaths))
    end
    -- the orb: while folded, once the panel has gone (in a fight the main panel's Cast button keeps both as
    -- they are until it ends)
    local orb = self.panelOrb
    if orb and not Frozen(p) then
        Shown(orb, (wanted and folded and not p:IsShown()) and true or false)
    end
    if orb and orb:IsShown() then PaintOrb(orb) end
    if p:IsShown() then self:LayoutOnePanel() end
    RefreshLooseWindows(self, wanted)   -- put away, the loose parts stay where they were put
end

-- The style the settings hold, put in place: every window in the panel, or each its own window again.
function CC:ApplyPanelMode()
    if not (self.db and self.frame and self.essentialsFrame and self.laneFrame) then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    local db = self.db.panel
    db.loose = type(db.loose) == "table" and db.loose or {}
    -- folding sections are the start (pass 6); a save's own tabs or folding is never changed here
    if self:OnePanelMode() then
        local p = self:BuildOnePanel()
        for key in pairs(self.looseWindows) do
            if not db.loose[key] or not self:PanelPart(key) then ReleaseLoose(self, key) end
        end
        for _, w in ipairs(CC.WINDOWS) do
            if not self.hostedBy[w.key] then
                local f = Host(w.key, p.clip)
                if f then f:Hide() end
            end
        end
        for key in pairs(db.loose) do
            if self:PanelPart(key) and not self.looseWindows[key] then self:OpenLoosePart(key) end
        end
        self:PlaceOnePanel()
    else
        for key in pairs(self.looseWindows) do
            local part = self:PanelPart(key)
            if not part or part.window then ReleaseLoose(self, key) end
        end
        for _, w in ipairs(CC.WINDOWS) do Unhost(w.key) end
        if self.onePanel then
            self.onePanel:Hide()
            for _, t in pairs(self.onePanel.edgeTabs) do t:Hide() end
        end
        self:ShowDockGlow(nil)
        if self.panelOrb then self.panelOrb:Hide() end   -- the orb is the one panel's only
        if self.panelSettings then self.panelSettings:Hide() end
        self:LayoutBlock()
        self:LayoutColumn()
        for _, w in ipairs(CC.WINDOWS) do self:RefreshView(w.refresh or "RefreshRows") end
    end
    self:RefreshOnePanel(true)
end

-- One panel or Separate (/cdc panel, /cdc separate, the settings' Style).
function CC:SetPanelMode(mode)
    mode = mode == "separate" and "separate" or "panel"
    if InCombatLockdown() then
        self.panelQueuedMode = mode
        Wait()
        return
    end
    local db = self.db.panel
    if db.mode ~= mode then
        -- the parts out of the panel, or the raid lead parts' own windows, go back
        for key in pairs(self.looseWindows) do ReleaseLoose(self, key) end
        wipe(db.loose)
        db.mode = mode
        if mode == "panel" then
            db.closed, db.away, db.folded = false, false, false
            print(TAG .. L["One panel: every part is back in the panel."])
        else
            print(TAG .. L["Separate windows: every part is its own window again. /cdc panel brings them back."])
        end
    end
    self:ApplyPanelMode()
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
end

-- Sits on (the gear's row, /cdc reset, the undock button): on that edge at its default spot (along nil: 30%
-- down on the left or right; on the bottom on side, else the side it had: snug against the action bars there,
-- or on top of them where that side has no room), or loose a little off the edge it was on. Moved to another
-- edge it opens. Waits in a fight while it is frozen.
function CC:SetPanelEdge(edge, side)
    local db = self.db.panel
    local p = self.onePanel
    if p and Frozen(p) then
        Wait()
        return
    end
    edge = CC.PANEL_EDGES[edge] and edge or "left"
    local was = EdgeOf(db)
    if edge == "loose" then
        if was ~= "loose" then
            local r = p and self:WindowRect(p)
            local uh = UIParent:GetHeight()
            if was == "right" then
                db.x = r and math.floor(r[1] - 30) or 40
                db.y = r and math.floor(r[4] - uh) or -200
            elseif was == "bottom" then
                db.x = r and math.floor(r[1]) or 40
                db.y = r and math.floor(r[4] - uh + 30) or -200
            else
                db.x = r and math.floor(r[1] + 30) or 40
                db.y = r and math.floor(r[4] - uh) or -200
            end
            db.lastEdge = was
            db.away = false
        end
    else
        if edge == "bottom" and side ~= "left" and side ~= "right" then side = SideOf(db) end
        if was ~= edge or (edge == "bottom" and side ~= SideOf(db)) then db.away = false end
        if edge == "bottom" then db.bottomSide = side end
        db.along = nil
    end
    db.edge = edge
    self:PlaceOnePanel()
    self:RefreshOnePanel(true)
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
end

function CC:SetPanelWidth(width)
    self.db.panel.width = WIDTHS[width] and width or "normal"
    self:RefreshOnePanel(true)
end

function CC:SetPanelTabs(on)
    self.db.panel.tabs = on and true or false
    self:RefreshOnePanel(true)
end

-- The gear's Size: saved (per profile, with the other panel settings), then the panel, its loose parts and
-- its edge tab take it. The main panel held in combat waits for the fight's end, as the gear does.
function CC:SetPanelScale(v)
    v = tonumber(v) or 1
    v = math.floor(v / SCALE_STEP + 0.5) * SCALE_STEP
    self.db.panel.scale = math.max(SCALE_MIN, math.min(SCALE_MAX, v))
    -- the gear's Size and Settings' Looks Size drive the same setting: each shows it at once
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
    if self.lookScaleSync then self.lookScaleSync() end
    local p = self.onePanel
    if p and Frozen(p) then
        Wait()
        return
    end
    self:PlaceOnePanel()
    for key, lw in pairs(self.looseWindows) do
        if self.db.panel.loose[key] then PlaceLoose(lw, self.db.panel.loose[key]) else lw.stackedAt = nil end
    end
    self:RefreshOnePanel(true)
end

-- On or off in this role's set (db.panel.sets[role]); Back to the set clears the role's own set.
function CC:SetPanelPartOn(key, on)
    local role = self:PanelRole()
    local sets = self.db.panel.sets
    sets[role] = type(sets[role]) == "table" and sets[role] or {}
    sets[role][key] = on and true or false
    self:RefreshOnePanel(true)
end

function CC:ResetPanelSet()
    self.db.panel.sets[self:PanelRole()] = nil
    self:RefreshOnePanel(true)
end

-- A header or a tab was clicked: fold or unfold it, or show that tab.
function CC:PanelPartClicked(key)
    local db = self.db.panel
    if db.tabs then
        db.tab = key
    else
        db.open = type(db.open) == "table" and db.open or {}
        db.open[key] = not (db.open[key] == true)
    end
    -- the main panel shows or hides only out of combat (a tab change in tabs mode shows or hides it too)
    if Frozen(self.frame) and (key == "main" or (db.tabs and self.frame:IsShown())) then Wait() end
    self:RefreshOnePanel(true)
end

-- The dead list unfolds when someone dies in a fight (DeadList.lua).
function CC:OpenPanelPart(key)
    local db = self.db and self.db.panel
    if not db or db.tabs or not self:OnePanelMode() then return end
    db.open = type(db.open) == "table" and db.open or {}
    if db.open[key] ~= true then
        db.open[key] = true
        self:PanelDirty()
    end
end

-------------------------------------------------------------------------------
-- The settings pop-up (the panel's gear)
-------------------------------------------------------------------------------

-- The gear's pop-up (element 14): the gear pop-ups' window (fill (0.04, 0.05, 0.08, 0.98), corner 10), its
-- title gold, and its layout as before; only its controls are the kit's: checks, choice rows, the slider, buttons.
local function ResetClick() CC:ResetPanelSet(); CC:RefreshPanelSettings() end
-- the gear's Test mode button: on or off (TestMode.lua; never in a fight, the gear waits), then the pop-up goes
local function TestClick()
    if type(CC.ToggleTestMode) ~= "function" then return end
    CC:ToggleTestMode()
    if CC.panelSettings then CC.panelSettings:Hide() end
end
local function JoinClick() CC:PutAllPartsBack() end
local function ScaleText(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

local function Dim(s, text, x, y)
    local fs = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetTextColor(DIM[1], DIM[2], DIM[3])
    fs:SetPoint("TOPLEFT", s, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

-- a hint (`.hint`): dim 9.5, wrapping
local function Hint(s, x, y, w)
    local fs = FontAt(s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 9.5)
    fs:SetTextColor(DIM[1], DIM[2], DIM[3])
    fs:SetPoint("TOPLEFT", s, "TOPLEFT", x, y)
    fs:SetWidth(w)
    fs:SetJustifyH("LEFT")
    return fs
end

local function At(w, s, x, y)
    w:SetPoint("TOPLEFT", s, "TOPLEFT", x, y)
    return w
end

-- the choice rows on the right: { label, saved key, { { value, label }, ... }, read, write }
local function SettingRows()
    return {
        { L["Width"], "width", { { "narrow", L["Narrow"] }, { "normal", L["Normal"] }, { "wide", L["Wide"] } },
            function() return WIDTHS[CC.db.panel.width] and CC.db.panel.width or "normal" end,
            function(v) CC:SetPanelWidth(v) end },
        { L["Sits on"], "edge", { { "left", L["Left"] }, { "right", L["Right"] }, { "bottom", L["Bottom"] }, { "loose", L["Loose"] } },
            function() return EdgeOf(CC.db.panel) end,
            function(v) CC:SetPanelEdge(v) end },
        -- only while on the bottom edge (RefreshPanelSettings shows it)
        { L["Beside the action bars"], "bottomSide", { { "left", L["Left of the bars"] }, { "right", L["Right of the bars"] } },
            function() return SideOf(CC.db.panel) end,
            function(v) CC:SetPanelEdge("bottom", v) end },
        { L["Style"], "mode", { { "panel", L["One panel"] }, { "separate", L["Separate"] } },
            function() return CC:OnePanelMode() and "panel" or "separate" end,
            function(v) CC:SetPanelMode(v) end },
        { L["Parts show as"], "tabs", { { false, L["Folding sections"] }, { true, L["Tabs"] } },
            function() return CC.db.panel.tabs and true or false end,
            function(v) CC:SetPanelTabs(v) end },
    }
end

local function Refreshed(fn)
    return function(v)
        fn(v)
        if CC.panelSettings and CC.panelSettings:IsShown() then CC:RefreshPanelSettings() end
    end
end

function CC:BuildPanelSettings()
    if self.panelSettings then return self.panelSettings end
    local s = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    local fill = CC.LOOK_POP_FILL
    self:RoundLook(s, EDGE[1], EDGE[2], EDGE[3], fill[1], fill[2], fill[3], fill[4])
    self:SetLookRadius(s, 10)
    s:SetFrameStrata("DIALOG")
    s:EnableMouse(true)
    s:SetClampedToScreen(true)
    s:SetWidth(POP_W)
    s:Hide()
    self.panelSettings = s
    local head = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("LEFT", s, "TOPLEFT", 10, -(PAD_T + ROW_H / 2))
    head:SetText(L["What the panel shows"])
    s.cdcNoLookFont = true   -- the gear pop-up keeps its layout: the Looks' font stays off it
    local closeX = TitleButton(s, "close", L["Close"], function() s:Hide() end)
    closeX:SetPoint("TOPRIGHT", s, "TOPRIGHT", -TITLE_X, -PAD_T)
    s.closeX = closeX

    -- left: the parts for this role
    local ly = -30
    Dim(s, L["Parts"], 10, ly)
    ly = ly - 16
    s.boxes = {}
    for _, part in ipairs(CC.PANEL_PARTS) do
        if not part.leader then
            local key = part.key
            local cb = At(CC:NewCheck(s, "", function() return CC:PanelPartOn(key, CC:PanelRole()) end,
                function(v) CC:SetPanelPartOn(key, v); CC:RefreshPanelSettings() end), s, 10, ly)
            cb.key = key
            s.boxes[#s.boxes + 1] = cb
            ly = ly - 17
        end
    end
    s.hint = Hint(s, 10, ly - 4, 184)
    ly = ly - 40
    s.reset = At(CC:NewButton(s, "", 184), s, 10, ly)
    s.reset:SetScript("OnClick", ResetClick)
    ly = ly - 22

    -- right: width, where it sits (and beside which side of the bars), its style, folding or tabs, its size,
    -- put them all back, test mode; placed by RefreshPanelSettings (the bars' row shows only on the bottom edge)
    local rx = 206
    s.rows, s.rowLabels, s.right = {}, {}, {}
    for _, row in ipairs(SettingRows()) do
        local label = Dim(s, row[1], rx, 0)
        s.rowLabels[row[2]] = label
        s.rows[row[2]] = CC:NewChoiceRow(s, 188, row[3], row[4], Refreshed(row[5]))
        s.right[#s.right + 1] = { key = row[2], label = label, w = s.rows[row[2]], h = 36, dy = 14 }
    end
    -- Size: the panel, its loose parts, its edge tab and its orb (db.panel.scale)
    s.scale = CC:NewSlider(s, 188, L["Size"], SCALE_MIN, SCALE_MAX, SCALE_STEP, function() return CC:PanelScale() end,
        function(v) CC:SetPanelScale(v) end, ScaleText)
    s.right[#s.right + 1] = { w = s.scale, h = 44 }
    s.join = CC:NewButton(s, "", 188)
    s.join:SetScript("OnClick", JoinClick)
    s.joinHint = Hint(s, rx, 0, 188)
    s.right[#s.right + 1] = { w = s.join, also = s.joinHint, h = 34, dy = 2 }
    -- test mode (pass 7, 6 B): a made-up fight in every window (TestMode.lua); the button reads Stop while it runs
    s.test = CC:NewButton(s, "", 188)
    s.test:SetScript("OnClick", TestClick)
    s.right[#s.right + 1] = { w = s.test, h = 22 }

    -- under both: what the boss part shows and where its attempts come from (the board's gear has the same)
    local lo = CreateFrame("Frame", nil, s)
    lo:SetWidth(POP_W)
    s.lower = lo
    local by = 0
    local rule = lo:CreateTexture(nil, "BORDER")
    rule:SetTexture(WHITE)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", lo, "TOPLEFT", 10, by)
    rule:SetPoint("TOPRIGHT", lo, "TOPRIGHT", -10, by)
    CC:TintAccent(rule, 0.25)
    by = by - 6
    Dim(lo, L["The boss part shows"], 10, by)
    by = by - 16
    s.bossBoxes = {}
    for i, o in ipairs(CC.BOSS_PART_OPTIONS or {}) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local key = o[1]
        local cb = At(CC:NewCheck(lo, o[2], function() return (CC.db.bossPart or {})[key] ~= false end,
            function(v) CC:SetBossPartOption(key, v and true or false) end), lo, 10 + col * 196, by - row * 17)
        cb.key = key
        s.bossBoxes[i] = cb
    end
    by = by - math.ceil(#s.bossBoxes / 2) * 17 - 4
    Dim(lo, L["Attempts from"], 10, by)
    by = by - 14
    local sources = CC.BOSS_ATTEMPT_SOURCES or {}
    s.sources = At(CC:NewChoiceRow(lo, #sources * 62 + math.max(0, #sources - 1) * 3, sources, function()
        local hints = CC.BOSS_ATTEMPT_HINTS or {}
        local from = (CC.db.bossPart or {}).attemptsFrom
        return hints[from] and from or "dbm"
    end, Refreshed(function(v) CC:SetBossPartOption("attemptsFrom", v) end)), lo, 10, by)
    by = by - 22
    s.sourceHint = Hint(lo, 10, by, POP_W - 20)
    by = by - 26
    s.lowerH = -by
    lo:SetHeight(s.lowerH)
    s.leftBottom = ly
    s:SetHeight(-ly + s.lowerH + 6)
    return s
end

-- The right column from the top (the bars' row only on the bottom edge), then the boss section under both
-- columns, and the pop-up's height.
local function LayoutPanelSettings(s)
    local rx, ry = 206, -30
    local bottom = EdgeOf(CC.db.panel) == "bottom"
    for _, it in ipairs(s.right) do
        local on = it.key ~= "bottomSide" or bottom
        if it.label then Shown(it.label, on) end
        -- (the join row's two, the button and the hint, are shown by RefreshPanelSettings: one or the other)
        if not it.also then Shown(it.w, on) end
        if on then
            if it.label then
                it.label:ClearAllPoints()
                it.label:SetPoint("TOPLEFT", s, "TOPLEFT", rx, ry)
            end
            local wy = ry - (it.dy or 0)
            it.w:ClearAllPoints()
            it.w:SetPoint("TOPLEFT", s, "TOPLEFT", rx, wy)
            if it.also then
                it.also:ClearAllPoints()
                it.also:SetPoint("TOPLEFT", s, "TOPLEFT", rx, wy)
            end
            ry = ry - it.h
        end
    end
    local by = math.min(s.leftBottom, ry) - 2
    s.lower:ClearAllPoints()
    s.lower:SetPoint("TOPLEFT", s, "TOPLEFT", 0, by)
    s:SetHeight(-by + s.lowerH + 6)
end

function CC:RefreshPanelSettings()
    local s = self.panelSettings
    if not s then return end
    local role = self:PanelRole()
    for _, cb in ipairs(s.boxes) do
        local text = self:PanelPartLabel(cb.key)
        if self.looseWindows[cb.key] and self:OnePanelMode() then text = text .. " |cFF9AA0AA" .. L["(loose)"] .. "|r" end
        cb:SetText(text)
        cb:Refresh()
    end
    local lead = role == "lead"
    if lead and not IsInGroup() then
        s.hint:SetText(L["Solo, you are your own leader: this is the leader set."])
    else
        s.hint:SetText(lead and L["Raid lead and Before the pull always show for leaders and assists."]
            or L["The fight timeline shows the leader's plan against the raid's cooldowns."])
    end
    s.scale:SetValue(self:PanelScale())
    s.reset:SetText(lead and L["Back to the leader set"] or L["Back to the raid member set"])
    for _, row in pairs(s.rows) do row:Refresh() end
    s.test:SetText(self.TestModeOn and self:TestModeOn() and L["Stop test mode"] or L["Test mode"])
    local n = self:OnePanelMode() and Count(self.looseWindows) or 0
    if n > 0 then
        s.join:SetText(string.format(L["Put them all back (%d loose)"], n))
        s.join:Show()
        s.joinHint:Hide()
    else
        s.join:Hide()
        s.joinHint:SetText(L["Drag a part out by its grip to make it its own window."])
        s.joinHint:Show()
    end
    for _, cb in ipairs(s.bossBoxes) do cb:Refresh() end
    s.sources:Refresh()
    local hints = CC.BOSS_ATTEMPT_HINTS or {}
    local from = (self.db.bossPart or {}).attemptsFrom
    s.sourceHint:SetText(hints[from] or hints.dbm or "")
    LayoutPanelSettings(s)
end

function CC:TogglePanelSettings()
    local s = self:BuildPanelSettings()
    if s:IsShown() then
        s:Hide()
        return
    end
    self:RefreshPanelSettings()
    s:ClearAllPoints()
    local p, tab = self.onePanel, self.panelEdgeTab
    local db = self.db.panel
    local edge = EdgeOf(db)
    if p and p:IsShown() then
        -- beside the panel on its inner side, past its edge tab when that rides on it; on the bottom edge
        -- beside it toward the bars, its bottom on the panel's
        local x = (tab and tab:IsShown() and not db.away and edge ~= "bottom") and (tab:GetWidth() + 2) or 4
        if edge == "right" then
            s:SetPoint("TOPRIGHT", p, "TOPLEFT", -x, 0)
        elseif edge == "bottom" and SideOf(db) == "right" then
            s:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", -4, 0)
        elseif edge == "bottom" then
            s:SetPoint("BOTTOMLEFT", p, "BOTTOMRIGHT", 4, 0)
        else
            s:SetPoint("TOPLEFT", p, "TOPRIGHT", x, 0)
        end
    else
        s:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    s:Show()
end

-------------------------------------------------------------------------------
-- Events and the ticker (/cdc panel, separate and join are in CooldownCollaborator.lua's /cdc handler)
-------------------------------------------------------------------------------

local wasInGroup
local function OnEvent(_, event)
    if not CC.db then return end
    if event == "PLAYER_REGEN_DISABLED" then
        -- before the lockdown: the panel shows or hides for the fight, then keeps that height
        CC.inCombat = true
        CC.panelForced = nil
        if CC.panelSettings then CC.panelSettings:Hide() end
        -- a drag or a slide under way ends here, before the lockdown
        local dp = CC.onePanel
        if dp then
            for _, t in pairs(dp.edgeTabs) do
                if t.slide or t.handedOff then t:GetScript("OnDragStop")(t) end
            end
            if dp.dragging then dp:GetScript("OnDragStop")(dp) end
        end
        CC.panelHeld = nil
        CC:RefreshOnePanel(true)
        local p = CC.onePanel
        CC.panelHeld = (p and p:IsShown() and CC:OnePanelMode()) and p:GetHeight() or nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        CC.inCombat = false
        CC.panelForced = nil
        CC.panelHeld = nil
        saidWait = false
        local mode = CC.panelQueuedMode
        CC.panelQueuedMode = nil
        if mode then
            CC:SetPanelMode(mode)
        elseif pending then
            CC:ApplyPanelMode()
        end
        pending = false
        CC:RefreshOnePanel(true)
        if CC.panelGearAfter then
            CC.panelGearAfter = nil
            if CC:OnePanelMode() and CC.onePanel and CC.onePanel:IsShown() then CC:TogglePanelSettings() end
        end
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        -- the screen's size in UI units changed: the room beside the action bars, then the place (beside them
        -- or on top of them)
        if CC.db and CC:OnePanelMode() and CC.onePanel then
            CC:CheckBottomRoom()
            CC:PlaceOnePanel()
            CC:RefreshOnePanel(true)
            if CC.panelSettings and CC.panelSettings:IsShown() then CC:RefreshPanelSettings() end
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        local inGroup = IsInGroup()
        if inGroup ~= wasInGroup then CC.onePanelSolo = nil end
        wasInGroup = inGroup
        CC:RefreshOnePanel(true)
    else
        CC:RefreshOnePanel(true)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("ENCOUNTER_START")
events:RegisterEvent("ENCOUNTER_END")
-- the screen's size in UI units (every client has both; pcall'd all the same)
pcall(events.RegisterEvent, events, "UI_SCALE_CHANGED")
pcall(events.RegisterEvent, events, "DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", OnEvent)

local function Tick() CC:RefreshOnePanel() end
C_Timer.NewTicker(CC.TICK_RATES.panel[1], Tick)

-- The windows are built in Init; the style goes in place right after (and again with a profile, Setups.lua).
hooksecurefunc(CC, "Init", function()
    wasInGroup = IsInGroup()
    CC:ApplyPanelMode()
end)

-- A window reset while the panel holds it keeps its place in the panel (its saved place is reset for Separate).
hooksecurefunc(CC, "ResetWindow", function(self, w)
    if w and self:WindowHosted(w.key) then self:RefreshOnePanel(true) end
end)

-- The Looks changed (Settings > Display > Looks): every window lays itself out again at the new text size (in
-- the panel, in a loose part or on its own), then the panel and its loose parts (header bars, the new font's
-- widths and heights). ApplyLook runs this only out of combat.
CC:OnLookChanged(function()
    for _, w in ipairs(CC.WINDOWS or {}) do CC:RefreshView(w.refresh or "RefreshRows") end
    CC:RefreshOnePanel(true)
end)

