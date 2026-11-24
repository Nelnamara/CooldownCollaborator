-- The one panel (raid lead view, lane A: docs/RAID_LEAD_VIEW.md, the pass 5 mockup's left window). Every
-- window in CC.WINDOWS and the raid lead parts of CC.PART_BUILDERS live in one titled panel on the left edge
-- of the screen, or loose where it was dragged. db.panel.mode picks the style:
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
-- Places: a docked panel's top sits DOCK_TOP down the screen; a loose one's db.panel.x / y and a loose
-- part's { x, y } are its top-left from UIParent's top-left (y is negative).

local L = CC.L

local WIDTHS = { narrow = 280, normal = 320, wide = 384 }   -- inside widths: the mockup's 262 / 300 / 360 on the main panel's 320
local PAD = 5
local TITLE_H = 26                               -- the mockup's title row: 18 unit buttons, 4 above and below
local HEAD_H = 20
local GROUP_H = 14
local TAB_H = 17
local GAP = 2
local NOTE_H = 18
local SNAP = 16                                  -- a loose part dropped this close to the panel goes back
local DOCK_TOP = 0.3                             -- a docked panel's top, as a share of the screen's height
local DOCK_ROOM = 0.62                           -- the most of the screen's height a docked panel takes
local LOOSE_TITLE = 26
local LOOSE_W = { boss = 320, timeline = 320, lead = 277, check = 267 }   -- the mockup's loose widths, scaled the same
local LOOSE_DEFAULT_W = 256
local WHEEL_STEP = 40
local POP_W = 404
local EDGE = { 0.33, 0.64, 1 }                   -- the mockup's window edge
local GOLD = { 1, 0.82, 0 }
local DIM = { 0.55, 0.6, 0.68 }
local ARROW = CC.MEDIA .. "fold"                 -- the fold triangle (tools/make-round-tga.py)
local GRIP = CC.MEDIA .. "grip"                  -- the mockup's ⇱ handle
local GEAR = CC.MEDIA .. "gear"
local GRIP_C = { 0.44, 0.49, 0.59 }              -- the mockup's grip colour (#6f7d96)
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.8, 1.5, 0.05   -- the gear's Size: db.panel.scale
local TAG = "|cFF54a3ffCDC|r "
local SCALE_KEYS = { main = "scale", essentials = "essentialsScale", lanes = "laneScale" }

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
        Wait()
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
        Wait()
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
    n:SetSize(width, NOTE_H)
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
            return n, NOTE_H, 0, 1, 0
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
    local width2 = width or ((LOOSE_W[key] or LOOSE_DEFAULT_W) - PAD * 2)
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
    return n, NOTE_H, 0, 1, 0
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
    local tip = widget.tip
    if type(tip) == "function" then tip = tip(widget) end
    if not tip then return end
    GameTooltip:SetOwner(widget, "ANCHOR_BOTTOM")
    GameTooltip:SetText(tip)
    GameTooltip:Show()
end

-- The mockup's title button (.tb): 18 x 18, the blue edge, 6 unit corners, lit under the mouse.
local function TitleButton(parent, text, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    CC:StyleTitleButton(b, 18)
    if text then
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("CENTER", b, "CENTER", 0, 1)
        fs:SetText(text)
        fs:SetTextColor(0.91, 0.91, 0.91)
        b.text = fs
    end
    b.tip = tip
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", HideTip)
    b:SetScript("OnClick", onClick)
    return b
end

local function NewBadge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(14, 13)
    local bg = b:CreateTexture(nil, "ARTWORK")
    bg:SetAllPoints()
    bg:SetColorTexture(0.85, 0.19, 0.16, 1)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b:Hide()
    return b
end

local function SetBadge(b, n)
    if n and n > 0 then
        b.text:SetText(tostring(n))
        b:SetWidth(math.max(14, (b.text:GetStringWidth() or 0) + 6))
        b:Show()
    else
        b:Hide()
    end
end

-- The fold triangle: pointing down, or turned to point right (folded).
local function SetArrow(t, open)
    if open then
        t:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1)
    else
        t:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
    end
end

-- The settings gear: its own button, the gear drawn large, gold under the mouse (Board.lua uses it too).
local function GearEnter(b)
    b.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    ShowTip(b)
end
local function GearLeave(b)
    b.icon:SetVertexColor(0.88, 0.88, 0.9)
    HideTip()
end

function CC:NewGearButton(parent, tip, onClick)
    local b = TitleButton(parent, nil, tip, onClick)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon:SetTexture(GEAR)
    b.icon:SetVertexColor(0.88, 0.88, 0.9)
    b:SetScript("OnEnter", GearEnter)
    b:SetScript("OnLeave", GearLeave)
    return b
end

local function GripDown(g) g.dragged = false end
local function GripDragStart(g)
    g.dragged = true
    if g.key then CC:PullPanelPart(g.key, true) end
end
local function GripDragStop(g)
    if g.key then CC:DropLoosePart(g.key) end
end
local function GripClick(g)
    if not g.dragged and g.key then CC:PullPanelPart(g.key, false) end
end

local function GripEnter(g)
    g.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    ShowTip(g)
end
local function GripLeave(g)
    g.icon:SetVertexColor(GRIP_C[1], GRIP_C[2], GRIP_C[3])
    HideTip()
end

-- The mockup's grip: a 16 wide ⇱ handle at a header's right end, gold with a blue light under the mouse.
local function NewGrip(parent, key)
    local g = CreateFrame("Button", nil, parent)
    g.key = key
    g:SetSize(16, 16)
    g:SetFrameLevel(parent:GetFrameLevel() + 2)
    CC:AddRoundHighlight(g, 5, 0.14)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(12, 12)
    g.icon:SetPoint("CENTER", g, "CENTER", 0, 0)
    g.icon:SetTexture(GRIP)
    g.icon:SetVertexColor(GRIP_C[1], GRIP_C[2], GRIP_C[3])
    g.tip = L["Drag out to make it its own window. Click: out beside the panel."]
    g:RegisterForDrag("LeftButton")
    g:SetScript("OnMouseDown", GripDown)
    g:SetScript("OnDragStart", GripDragStart)
    g:SetScript("OnDragStop", GripDragStop)
    g:SetScript("OnClick", GripClick)
    g:SetScript("OnEnter", GripEnter)
    g:SetScript("OnLeave", GripLeave)
    return g
end

local function HeadClick(h) CC:PanelPartClicked(h.key) end

local function NewHead(key)
    local clip = CC.onePanel.clip
    local h = CreateFrame("Button", nil, clip)
    h.key = key
    h:SetHeight(HEAD_H)
    h:SetFrameLevel(clip:GetFrameLevel() + 30)   -- over the held windows and their own children
    local line = h:CreateTexture(nil, "BORDER")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
    line:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, 0)
    line:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.2)
    local hi = h:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.08)
    h.arrow = h:CreateTexture(nil, "ARTWORK")
    h.arrow:SetSize(9, 9)
    h.arrow:SetPoint("LEFT", h, "LEFT", 4, 0)
    h.arrow:SetTexture(ARROW)
    h.arrow:SetVertexColor(DIM[1], DIM[2], DIM[3])
    h.title = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.title:SetPoint("LEFT", h.arrow, "RIGHT", 5, 0)
    h.badge = NewBadge(h)
    h.badge:SetPoint("LEFT", h.title, "RIGHT", 4, 0)
    h.grip = NewGrip(h, key)
    h.grip:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    h.sum = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h.sum:SetPoint("RIGHT", h.grip, "LEFT", -6, 0)
    h.sum:SetJustifyH("RIGHT")
    h.sum:SetWordWrap(false)
    h:SetScript("OnClick", HeadClick)
    return h
end

local function NewTab(key)
    local strip = CC.onePanel.strip
    local t = CreateFrame("Button", nil, strip)
    t.key = key
    t:SetHeight(TAB_H)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    t.bg:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.18)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t.text:SetPoint("LEFT", t, "LEFT", 6, 0)
    t.badge = NewBadge(t)
    t.badge:SetPoint("LEFT", t.text, "RIGHT", 2, 0)
    t:SetScript("OnClick", HeadClick)
    return t
end

local function NewGroupLabel(parent, text)
    local g = CreateFrame("Frame", nil, parent)
    g:SetHeight(GROUP_H)
    g.text = g:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    g.text:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 2, 1)
    g.text:SetText(text)
    return g
end

-------------------------------------------------------------------------------
-- The panel
-------------------------------------------------------------------------------

local function PanelDragStart(p)
    if CC.db.locked then return end
    if Frozen(p) then
        Wait()
        return
    end
    p.dragging = true
    p:StartMoving()
end

local function PanelDragStop(p)
    if not p.dragging then return end
    p.dragging = nil
    p:StopMovingOrSizing()
    p:SetUserPlaced(false)
    local r = CC:WindowRect(p)
    local db = CC.db.panel
    if r then
        if r[1] <= SNAP then
            db.edge = "left"
        else
            db.edge = "loose"
            db.x, db.y = math.floor(r[1] + 0.5), math.floor(r[4] - UIParent:GetHeight() + 0.5)
        end
    end
    CC:PlaceOnePanel()
    CC:RefreshOnePanel(true)
end

local function PanelWheel(_, delta)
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

local function EdgeClick()
    CC:SetPanelEdge(CC.db.panel.edge == "loose" and "left" or "loose")
end

local function EdgeTip()
    return CC.db.panel.edge == "loose" and L["Put back on the left edge"] or L["Take off the edge"]
end

-- The edge tab stays while the panel is docked (pass 5): on the panel's outer edge while it is open, on the
-- screen's edge while it is put away; a click puts it away or brings it back (the owner's walk, 24 Nov)
local function TabClick() CC:PutPanelAway(not CC.db.panel.away) end
local function TabTip()
    return CC.db.panel.away and L["CooldownCollaborator: bring the panel back"] or L["Put the panel away"]
end

function CC:BuildOnePanel()
    if self.onePanel then return self.onePanel end
    local p = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    p:SetSize(WIDTHS.normal + PAD * 2, TITLE_H + NOTE_H + PAD)
    self:StylePanelFrame(p, EDGE[1], EDGE[2], EDGE[3])
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", PanelDragStart)
    p:SetScript("OnDragStop", PanelDragStop)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", PanelWheel)
    p:Hide()
    self.onePanel = p

    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -8)
    p.title:SetText(L["Collaborator"])
    p.runs = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.runs:SetPoint("LEFT", p.title, "RIGHT", 6, 0)
    p.runs:SetTextColor(DIM[1], DIM[2], DIM[3])

    -- », -, × on the right; the gear on its own left of them, a gap between
    p.close = TitleButton(p, "\195\151", L["Close (it stays shut until /cdc or the minimap button opens it)"],
        function() CC:CloseOnePanel() end)
    p.close:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -4)
    p.away = TitleButton(p, "-", L["Put away (the CDC tab on the left edge brings it back)"],
        function() CC:PutPanelAway(true) end)
    p.away:SetPoint("RIGHT", p.close, "LEFT", -4, 0)
    p.edge = TitleButton(p, "\194\187", EdgeTip, EdgeClick)
    p.edge:SetPoint("RIGHT", p.away, "LEFT", -4, 0)
    p.gear = self:NewGearButton(p, GearTip, GearClick)
    p.gear:SetPoint("RIGHT", p.edge, "LEFT", -12, 0)

    local clip = CreateFrame("Frame", nil, p)
    clip:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, -TITLE_H)
    clip:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -PAD, PAD)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    p.clip = clip
    p.heads, p.tabs = {}, {}
    p.groups = { lead = NewGroupLabel(clip, L["Leader"]), all = NewGroupLabel(clip, L["Everyone"]) }
    p.strip = CreateFrame("Frame", nil, clip)
    p.strip:SetFrameLevel(clip:GetFrameLevel() + 10)
    local under = p.strip:CreateTexture(nil, "BORDER")
    under:SetHeight(1)
    under:SetPoint("BOTTOMLEFT", p.strip, "BOTTOMLEFT", 0, 0)
    under:SetPoint("BOTTOMRIGHT", p.strip, "BOTTOMRIGHT", 0, 0)
    under:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.35)
    p.stripGrip = NewGrip(p.strip, nil)
    p.empty = CreateFrame("Frame", nil, clip)
    p.empty.text = p.empty:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.empty.text:SetPoint("TOPLEFT", p.empty, "TOPLEFT", 4, -3)
    p.empty.text:SetPoint("RIGHT", p.empty, "RIGHT", -4, 0)
    p.empty.text:SetJustifyH("LEFT")

    -- the glow while a loose part held near it would go back in
    local glow = CreateFrame("Frame", nil, p)
    glow:SetPoint("TOPLEFT", p, "TOPLEFT", -3, 3)
    glow:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 3, -3)
    glow:SetFrameLevel(p:GetFrameLevel() + 40)
    -- the four sides: two corners each, and whether the side runs across (a height) or down (a width)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
        { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local t = glow:CreateTexture(nil, "OVERLAY")
        t:SetPoint(side[1], glow, side[1], 0, 0)
        t:SetPoint(side[2], glow, side[2], 0, 0)
        if side[3] then t:SetHeight(3) else t:SetWidth(3) end
        t:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.75)
    end
    glow:Hide()
    p.glow = glow

    -- the edge tab: shows while the panel is put away, and brings it back ("CDC" down it, in gold)
    local tab = CreateFrame("Button", nil, UIParent, CC.BackdropTemplate)
    tab:SetSize(24, 80)
    self:StylePanelFrame(tab, EDGE[1], EDGE[2], EDGE[3])
    self:SetPanelFrameFlush(tab, "left")
    tab.letters = {}
    for i, ch in ipairs({ "C", "D", "C" }) do
        local fs = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", tab, "CENTER", -1, (2 - i) * 14)
        fs:SetText(ch)   -- the addon's short name, the same in every language
        fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        tab.letters[i] = fs
    end
    local lit = tab:CreateTexture(nil, "HIGHLIGHT")
    lit:SetPoint("TOPLEFT", tab, "TOPLEFT", 0, -3)
    lit:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -3, 3)
    lit:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.12)
    tab.badge = NewBadge(tab)
    tab.badge:SetPoint("CENTER", tab, "TOPRIGHT", -2, -3)
    tab.badge:SetFrameLevel(tab:GetFrameLevel() + 3)
    tab.tip = TabTip
    tab:SetScript("OnClick", TabClick)
    tab:SetScript("OnEnter", ShowTip)
    tab:SetScript("OnLeave", HideTip)
    tab:Hide()
    self.panelEdgeTab = tab
    self:PlaceOnePanel()
    return p
end

-- The gear's Size (db.panel.scale, 0.8 to 1.5): the panel, its loose parts and its edge tab.
function CC:PanelScale()
    local v = tonumber(self.db and self.db.panel and self.db.panel.scale) or 1
    return math.max(SCALE_MIN, math.min(SCALE_MAX, v))
end

-- Places are kept in UIParent's units; a frame's own offsets are in its own scale.
function CC:PlaceOnePanel()
    local p = self.onePanel
    if not p then return end
    local db = self.db.panel
    local s = self:PanelScale()
    local top = math.floor(UIParent:GetHeight() * DOCK_TOP)
    local tab = self.panelEdgeTab
    tab:SetScale(s)
    tab:ClearAllPoints()
    if db.away or db.edge == "loose" then
        tab:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -(top + 40) / s)   -- on the screen's edge
    else
        tab:SetPoint("TOPLEFT", p, "TOPRIGHT", -1, -40)   -- riding on the open panel's outer edge
    end
    if Frozen(p) then
        Wait()
        return
    end
    if math.abs(p:GetScale() - s) > 0.001 then p:SetScale(s) end
    p:ClearAllPoints()
    if db.edge == "loose" then
        p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", (tonumber(db.x) or 40) / s, (tonumber(db.y) or -top) / s)
    else
        p:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -top / s)
    end
    -- docked, its left side is the screen's edge: square there, as the mockup's docked window
    self:SetPanelFrameFlush(p, db.edge ~= "loose" and "left" or nil)
    p:SetClampedToScreen(true)
    local mark = db.edge == "loose" and "\194\171" or "\194\187"   -- back on the edge, or off it
    p.edge.text:SetText(mark)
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

function CC:OpenOnePanel()
    local db = self.db.panel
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
    self.db.panel.away = away and true or false
    if away and self.panelSettings then self.panelSettings:Hide() end
    if not away then self.db.panel.closed = false end
    self:RefreshOnePanel(true)
end

-------------------------------------------------------------------------------
-- Laying the panel out
-------------------------------------------------------------------------------

local function Add(f, h, x, s, top, fixed)
    chainN = chainN + 1
    local e = chain[chainN]
    if not e then
        e = {}
        chain[chainN] = e
    end
    e.f, e.h, e.x, e.s, e.top, e.fixed = f, h or 0, x or 0, s or 1, top or 0, fixed or false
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

local function Tab(p, key)
    local t = p.tabs[key]
    if not t then
        t = NewTab(key)
        p.tabs[key] = t
    end
    return t
end

-- Tabs mode: the strip of tabs (wrapping), the chosen one lit, the grip at the strip's end; returns the
-- chosen part's key.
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
    local x, row = 0, 0
    local gripRoom = 22
    for _, part in ipairs(list) do
        local t = Tab(p, part.key)
        t.text:SetText(self:PanelPartLabel(part.key))
        local on = part.key == cur
        if on then
            t.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        elseif part.leader then
            t.text:SetTextColor(0.85, 0.75, 0.44)
        else
            t.text:SetTextColor(DIM[1], DIM[2], DIM[3])
        end
        Shown(t.bg, on)
        SetBadge(t.badge, self:PanelPartBadge(part.key))
        local w = (t.text:GetStringWidth() or 40) + 12 + (t.badge:IsShown() and t.badge:GetWidth() + 2 or 0)
        if x > 0 and x + w > inner - gripRoom then
            x, row = 0, row + 1
        end
        t:SetWidth(w)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", p.strip, "TOPLEFT", x, -row * TAB_H)
        Shown(t, true)
        placed[t] = true
        x = x + w + 2
    end
    for _, t in pairs(p.tabs) do
        if not placed[t] then t:Hide() end
    end
    p.stripGrip.key = cur
    p.stripGrip:ClearAllPoints()
    p.stripGrip:SetPoint("BOTTOMRIGHT", p.strip, "BOTTOMRIGHT", -2, 2)
    Shown(p.stripGrip, cur ~= nil)
    local h = (row + 1) * TAB_H + 3
    p.strip:SetSize(inner, h)
    return cur, h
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

    if #list == 0 then
        p.empty.text:SetText(next(self.looseWindows) and L["Every part is out in its own window. Press the gear, then Put them all back."]
            or L["Everything is switched off. Press the gear to choose what the panel shows."])
        p.empty:SetSize(inner, 30)
        Add(p.empty, 30)
    elseif db.tabs then
        local cur, h = LayoutStrip(self, p, list, inner, frozen)
        Add(p.strip, h)
        if cur then AddBody(cur, p.clip, inner) end
    else
        local group
        for _, part in ipairs(list) do
            local key = part.key
            -- leaders see two groups: Leader (the lead parts, and the timeline when leading) and Everyone
            local g
            if key ~= "boss" then g = (part.leader or key == "timeline") and "lead" or "all" end
            if role == "lead" and g and g ~= group then
                group = g
                Add(p.groups[g], GROUP_H)
            end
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
            SetBadge(h.badge, self:PanelPartBadge(key))
            h.sum:SetText(isOpen and "" or self:PanelPartSummary(key))
            Add(h, HEAD_H)
            if isOpen then AddBody(key, p.clip, inner) end
        end
    end

    -- how tall: the contents, up to the room the screen gives (in combat, the height it had at the pull)
    local total = 0
    for i = 1, chainN do total = total + chain[i].h + (i > 1 and GAP or 0) end
    local uh = UIParent:GetHeight() / self:PanelScale()   -- the screen's height in the panel's own units
    local room = math.floor((db.edge == "loose" and uh * 0.9 or uh * DOCK_ROOM) - TITLE_H - PAD)
    local bodyH = math.max(NOTE_H, math.min(total, room))
    if self.panelHeld then bodyH = math.max(NOTE_H, self.panelHeld - TITLE_H - PAD) end
    local maxScroll = math.max(0, total - bodyH)
    local scroll = math.min(maxScroll, math.max(0, self.panelScroll or 0))
    self.panelScroll = scroll
    self.panelContentH = total

    -- every part straight on the panel's inside, at its place down the column. (They used to hang one from the
    -- next; in the game a part WoW couldn't place then left every part under it unplaced too, an empty box, the
    -- owner's walk 24 Nov.) A part that grows lays the panel out again (HeldSizeChanged, part.onResize).
    local y = 0
    for i = 1, chainN do
        local e = chain[i]
        if i > 1 then y = y + GAP end
        if not e.fixed then
            e.f:ClearAllPoints()
            e.f:SetPoint("TOPLEFT", p.clip, "TOPLEFT", e.x / e.s, (scroll - y) / e.s + e.top)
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

    p.runs:SetText(self:RunsCountText())
    if not frozen then
        p:SetWidth(inner + PAD * 2)
        if not self.panelHeld then p:SetHeight(TITLE_H + bodyH + PAD) end
    end
    layingOut = false
end

-------------------------------------------------------------------------------
-- Loose parts: a small window each (title, count, the put-back button), and in Separate the raid lead parts'
-- own windows
-------------------------------------------------------------------------------

local function LooseDragUpdate(lw)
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

local function LooseWindow(key)
    local lw = looseFrames[key]
    if lw then return lw end
    lw = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    lw.key = key
    lw:SetSize(LOOSE_DEFAULT_W, LOOSE_TITLE + NOTE_H + PAD)
    CC:StylePanelFrame(lw, EDGE[1], EDGE[2], EDGE[3])
    lw:RegisterForDrag("LeftButton")
    lw:SetScript("OnDragStart", LooseDragStart)
    lw:SetScript("OnDragStop", LooseDragStop)
    lw.title = lw:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lw.title:SetPoint("TOPLEFT", lw, "TOPLEFT", 10, -8)
    lw.badge = NewBadge(lw)
    lw.badge:SetPoint("LEFT", lw.title, "RIGHT", 4, 0)
    lw.back = TitleButton(lw, nil, L["Put back in the panel"], BackClick)
    lw.back.key = key
    lw.back:SetPoint("TOPRIGHT", lw, "TOPRIGHT", -6, -4)
    local arrow = lw.back:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(9, 9)
    arrow:SetPoint("CENTER", lw.back, "CENTER", 0, 0)
    arrow:SetTexture(ARROW)
    arrow:SetVertexColor(0.91, 0.91, 0.91)
    lw.body = CreateFrame("Frame", nil, lw)
    lw.body:SetPoint("TOPLEFT", lw, "TOPLEFT", PAD, -LOOSE_TITLE)
    lw.body:SetPoint("BOTTOMRIGHT", lw, "BOTTOMRIGHT", -PAD, PAD)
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

-- Lay one loose part's window out: its title, count and contents.
function CC:LayoutLoosePart(key)
    local lw = self.looseWindows[key]
    if not lw or Frozen(lw) then return end
    lw.title:SetText(self:PanelPartLabel(key))
    SetBadge(lw.badge, self:PanelPartBadge(key))
    Shown(lw.back, self:OnePanelMode())
    local part = self:PanelPart(key)
    local width = (part and not part.window) and ((LOOSE_W[key] or LOOSE_DEFAULT_W) - PAD * 2) or nil
    local f, h, _, s, top = Body(key, lw.body, width)
    local w = width or LOOSE_DEFAULT_W - PAD * 2
    if f then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", lw.body, "TOPLEFT", 0, top)
        Shown(f, true)
        if not width then w = math.max(120, (f:GetWidth() or 0) * s) end
    end
    lw:SetSize(w + PAD * 2, LOOSE_TITLE + (h or NOTE_H) + PAD)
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
    local wanted = self:OnePanelWanted()
    local show = wanted and not db.away
    if p:IsShown() ~= show then
        if Frozen(p) then
            Wait()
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
    local tab = self.panelEdgeTab
    local docked = db.edge ~= "loose"
    Shown(tab, (wanted and docked and (db.away or p:IsShown())) and true or false)
    if tab:IsShown() then
        local onPanel = not db.away
        if tab.onPanel ~= onPanel then
            tab.onPanel = onPanel
            self:PlaceOnePanel()   -- on the open panel's edge, or back on the screen's edge
        end
        SetBadge(tab.badge, Count(self.deaths))
    end
    if p:IsShown() then
        self:LayoutOnePanel()
        self:RecordPanelDiag()   -- debug
    end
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
    -- tabs became the panel's starting style on 24 Nov: a save from before moves to tabs once (here, after a
    -- profile has landed, so the profile's copy can't put folding back); the gear's Folding sections still picks it
    if db.tabsFirst ~= true then db.tabs, db.tabsFirst = true, true end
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
            self.panelEdgeTab:Hide()
        end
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
            db.closed, db.away = false, false
            print(TAG .. L["One panel: every part is back in the panel on the left."])
        else
            print(TAG .. L["Separate windows: every part is its own window again. /cdc panel brings them back."])
        end
    end
    self:ApplyPanelMode()
    if self.panelSettings and self.panelSettings:IsShown() then self:RefreshPanelSettings() end
end

function CC:SetPanelEdge(edge)
    local db = self.db.panel
    if edge == "loose" and db.edge ~= "loose" then
        local p = self.onePanel
        local r = p and self:WindowRect(p)
        db.x = r and math.floor(r[1] + 30) or 40
        db.y = r and math.floor(r[4] - UIParent:GetHeight()) or -200
    end
    db.edge = edge == "loose" and "loose" or "left"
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

local function BoxClick(cb) CC:SetPanelPartOn(cb.key, cb:GetChecked()); CC:RefreshPanelSettings() end

local function SegClick(b)
    if b.kind == "width" then
        CC:SetPanelWidth(b.value)
    elseif b.kind == "edge" then
        CC:SetPanelEdge(b.value)
    elseif b.kind == "mode" then
        CC:SetPanelMode(b.value)
    elseif b.kind == "tabs" then
        CC:SetPanelTabs(b.value)
    end
    if CC.panelSettings:IsShown() then CC:RefreshPanelSettings() end
end

local function ResetClick() CC:ResetPanelSet(); CC:RefreshPanelSettings() end
local function BossBoxClick(cb) CC:SetBossPartOption(cb.key, cb:GetChecked() and true or false) end
local function SourceClick(b)
    CC:SetBossPartOption("attemptsFrom", b.key)
    CC:RefreshPanelSettings()
end
local function JoinClick() CC:PutAllPartsBack() end
local function ScaleText(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
local function ScaleChanged(sl, v)
    sl.value:SetText(ScaleText(v))
    if not sl.filling then CC:SetPanelScale(v) end
end

local function Dim(s, text, x, y)
    local fs = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    fs:SetPoint("TOPLEFT", s, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local function SmallButton(s, text, w, x, y, onClick)
    local b = CreateFrame("Button", nil, s, "UIPanelButtonTemplate")
    b:SetSize(w, 18)
    b:SetPoint("TOPLEFT", s, "TOPLEFT", x, y)
    b:SetText(text)
    local fs = b:GetFontString()
    if fs then fs:SetFontObject("GameFontHighlightSmall") end
    b:SetScript("OnClick", onClick)
    return b
end

function CC:BuildPanelSettings()
    if self.panelSettings then return self.panelSettings end
    local s = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    self:StylePanelFrame(s, EDGE[1], EDGE[2], EDGE[3])
    s:SetFrameStrata("DIALOG")
    s:SetWidth(POP_W)
    s:Hide()
    self.panelSettings = s
    local head = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    head:SetPoint("TOPLEFT", s, "TOPLEFT", 10, -8)
    head:SetText(L["What the panel shows"])
    local closeX = TitleButton(s, "\195\151", L["Close"], function() s:Hide() end)
    closeX:SetPoint("TOPRIGHT", s, "TOPRIGHT", -5, -5)

    -- left: the parts for this role
    local ly = -24
    Dim(s, L["Parts"], 10, ly)
    ly = ly - 14
    s.boxes = {}
    for _, part in ipairs(CC.PANEL_PARTS) do
        if not part.leader then
            local cb = CreateFrame("CheckButton", nil, s, "UICheckButtonTemplate")
            cb:SetSize(20, 20)
            cb:SetPoint("TOPLEFT", s, "TOPLEFT", 6, ly)
            cb.key = part.key
            cb.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
            cb:SetScript("OnClick", BoxClick)
            s.boxes[#s.boxes + 1] = cb
            ly = ly - 18
        end
    end
    s.hint = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    s.hint:SetPoint("TOPLEFT", s, "TOPLEFT", 10, ly - 4)
    s.hint:SetWidth(180)
    s.hint:SetJustifyH("LEFT")
    ly = ly - 40
    s.reset = SmallButton(s, "", 184, 10, ly, ResetClick)
    ly = ly - 24

    -- right: width, where it sits, its style, folding or tabs, put them all back
    local rx, ry = 206, -24
    s.segs = {}
    local rows = {
        { L["Width"], "width", { { "narrow", L["Narrow"] }, { "normal", L["Normal"] }, { "wide", L["Wide"] } } },
        { L["Sits on"], "edge", { { "left", L["Left edge"] }, { "loose", L["Loose"] } } },
        { L["Style"], "mode", { { "panel", L["One panel"] }, { "separate", L["Separate"] } } },
        { L["Parts show as"], "tabs", { { false, L["Folding sections"] }, { true, L["Tabs"] } } },
    }
    for _, row in ipairs(rows) do
        Dim(s, row[1], rx, ry)
        ry = ry - 14
        local w = math.floor((188 - (#row[3] - 1) * 2) / #row[3])
        for i, item in ipairs(row[3]) do
            local b = SmallButton(s, item[2], w, rx + (i - 1) * (w + 2), ry, SegClick)
            b.kind, b.value = row[2], item[1]
            s.segs[#s.segs + 1] = b
        end
        ry = ry - 24
    end
    -- Size: the panel, its loose parts and its edge tab (db.panel.scale)
    Dim(s, L["Size"], rx, ry)
    local sl = CreateFrame("Slider", nil, s, "OptionsSliderTemplate")
    sl:SetSize(150, 16)
    sl:SetPoint("TOPLEFT", s, "TOPLEFT", rx, ry - 15)
    sl:SetMinMaxValues(SCALE_MIN, SCALE_MAX)
    sl:SetValueStep(SCALE_STEP)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    if sl.Text then sl.Text:SetText("") end
    if sl.Low then sl.Low:SetText(ScaleText(SCALE_MIN)) end
    if sl.High then sl.High:SetText(ScaleText(SCALE_MAX)) end
    sl.value = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sl.value:SetPoint("LEFT", sl, "RIGHT", 6, 0)
    sl:SetScript("OnValueChanged", ScaleChanged)
    s.scale = sl
    ry = ry - 42
    s.join = SmallButton(s, "", 188, rx, ry - 2, JoinClick)
    s.joinHint = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    s.joinHint:SetPoint("TOPLEFT", s, "TOPLEFT", rx, ry - 2)
    s.joinHint:SetWidth(188)
    s.joinHint:SetJustifyH("LEFT")
    ry = ry - 34

    -- under both: what the boss part shows and where its attempts come from (the board's gear has the same)
    local by = math.min(ly, ry) - 2
    local rule = s:CreateTexture(nil, "BORDER")
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", s, "TOPLEFT", 10, by)
    rule:SetPoint("TOPRIGHT", s, "TOPRIGHT", -10, by)
    rule:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.25)
    by = by - 6
    Dim(s, L["The boss part shows"], 10, by)
    by = by - 14
    s.bossBoxes = {}
    for i, o in ipairs(CC.BOSS_PART_OPTIONS or {}) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local cb = CreateFrame("CheckButton", nil, s, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        cb:SetPoint("TOPLEFT", s, "TOPLEFT", 6 + col * 196, by - row * 18)
        cb.key = o[1]
        cb.label = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.label:SetText(o[2])
        cb:SetScript("OnClick", BossBoxClick)
        s.bossBoxes[i] = cb
    end
    by = by - math.ceil(#s.bossBoxes / 2) * 18 - 4
    Dim(s, L["Attempts from"], 10, by)
    by = by - 14
    s.sources = {}
    for i, src in ipairs(CC.BOSS_ATTEMPT_SOURCES or {}) do
        local b = SmallButton(s, src[2], 62, 10 + (i - 1) * 65, by, SourceClick)
        b.key = src[1]
        s.sources[i] = b
    end
    by = by - 22
    s.sourceHint = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    s.sourceHint:SetPoint("TOPLEFT", s, "TOPLEFT", 10, by)
    s.sourceHint:SetWidth(POP_W - 20)
    s.sourceHint:SetJustifyH("LEFT")
    by = by - 26
    s:SetHeight(-by + 6)
    return s
end

function CC:RefreshPanelSettings()
    local s = self.panelSettings
    if not s then return end
    local db = self.db.panel
    local role = self:PanelRole()
    for _, cb in ipairs(s.boxes) do
        cb:SetChecked(self:PanelPartOn(cb.key, role))
        local text = self:PanelPartLabel(cb.key)
        if self.looseWindows[cb.key] and self:OnePanelMode() then text = text .. " |cFF808080" .. L["(loose)"] .. "|r" end
        cb.label:SetText(text)
    end
    local lead = role == "lead"
    if lead and not IsInGroup() then
        s.hint:SetText(L["Solo, you are your own leader: this is the leader set."])
    else
        s.hint:SetText(lead and L["Raid lead and Before the pull always show for leaders and assists."]
            or L["The fight timeline shows the leader's plan against the raid's cooldowns."])
    end
    s.scale.filling = true
    s.scale:SetValue(self:PanelScale())
    s.scale.value:SetText(ScaleText(self:PanelScale()))
    s.scale.filling = false
    s.reset:SetText(lead and L["Back to the leader set"] or L["Back to the raid member set"])
    for _, b in ipairs(s.segs) do
        local cur
        if b.kind == "width" then cur = WIDTHS[db.width] and db.width or "normal"
        elseif b.kind == "edge" then cur = db.edge == "loose" and "loose" or "left"
        elseif b.kind == "mode" then cur = self:OnePanelMode() and "panel" or "separate"
        else cur = db.tabs and true or false end
        local fs = b:GetFontString()
        if fs then
            if cur == b.value then fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else fs:SetTextColor(0.7, 0.7, 0.7) end
        end
    end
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
    local bp = self.db.bossPart or {}
    for _, cb in ipairs(s.bossBoxes) do cb:SetChecked(bp[cb.key] ~= false) end
    local hints = CC.BOSS_ATTEMPT_HINTS or {}
    local from = hints[bp.attemptsFrom] and bp.attemptsFrom or "dbm"
    for _, b in ipairs(s.sources) do
        local fs = b:GetFontString()
        if fs then
            if b.key == from then fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else fs:SetTextColor(0.7, 0.7, 0.7) end
        end
    end
    s.sourceHint:SetText(hints[from] or "")
end

function CC:TogglePanelSettings()
    local s = self:BuildPanelSettings()
    if s:IsShown() then
        s:Hide()
        return
    end
    self:RefreshPanelSettings()
    s:ClearAllPoints()
    if self.onePanel and self.onePanel:IsShown() then
        s:SetPoint("TOPLEFT", self.onePanel, "TOPRIGHT", 4, 0)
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

-- debug begin: the walk-fix recorder (24 Nov). The one panel showed an empty box in the game but not in the stub
-- client, so its real state goes into the saved settings (CooldownCollaboratorDB.panelDiag) at most every 2 s,
-- and CDC's own Lua errors into panelDiag.errors; read from the SavedVariables file after a /reload. Remove once
-- the bug is found.
local diagAt = -100
local function R(f)
    if not f then return "nil" end
    local ok, out = pcall(function()
        local l, t, w, h = f:GetLeft(), f:GetTop(), f:GetWidth(), f:GetHeight()
        local function n(v) return v and string.format("%.0f", v) or "-" end
        return string.format("shown=%s vis=%s l=%s t=%s w=%s h=%s a=%.2f ea=%.2f s=%.2f es=%.2f %s/%s par=%s",
            tostring(f:IsShown()), tostring(f:IsVisible()), n(l), n(t), n(w), n(h), f:GetAlpha() or -1,
            f.GetEffectiveAlpha and f:GetEffectiveAlpha() or -1, f:GetScale() or -1, f:GetEffectiveScale() or -1,
            tostring(f:GetFrameStrata()), tostring(f:GetFrameLevel()),
            f:GetParent() == CC.onePanel.clip and "clip" or (f:GetParent() == UIParent and "UIParent" or tostring(f:GetParent())))
    end)
    return ok and out or ("err " .. tostring(out))
end
function CC:RecordPanelDiag()
    local now = GetTime()
    if now - diagAt < 2 or not self.db then return end
    diagAt = now
    local p = self.onePanel
    local d = { at = date and date("%H:%M:%S") or now, role = self:PanelRole(), tabs = tostring(self.db.panel.tabs),
        tab = tostring(self.db.panel.tab), panel = R(p), clip = R(p and p.clip), chain = chainN, windows = {}, heads = {},
        errors = (type(self.db.panelDiag) == "table" and self.db.panelDiag.errors) or {} }
    for _, w in ipairs(CC.WINDOWS) do
        local f = self[w.frame]
        local kids, shownKids = 0, 0
        if f then
            for _, k in ipairs({ f:GetChildren() }) do
                kids = kids + 1
                if k:IsShown() then shownKids = shownKids + 1 end
            end
        end
        d.windows[w.key] = string.format("on=%s hosted=%s look=%s kids=%d/%d %s",
            tostring(self:PanelPartOn(w.key, self:PanelRole())), tostring(self.hostedBy[w.key] ~= nil),
            tostring(f and f.cdcLook and f.cdcLook.shown), shownKids, kids, R(f))
    end
    if self.emptyLabel then d.mainEmpty = R(self.emptyLabel) .. " text=" .. tostring(self.emptyLabel:GetText()) end
    local rows = 0
    for _, r in ipairs(self.rows or {}) do if r:IsShown() then rows = rows + 1 end end
    d.mainRows = rows
    for key, h in pairs(p and p.heads or {}) do d.heads[key] = R(h) end
    self.db.panelDiag = d
    -- the chain, half a second later (a rect WoW hasn't worked out in the same frame reads as nil)
    C_Timer.After(0.5, function()
        local list = {}
        for i = 1, chainN do
            local e = chain[i]
            local f = e.f
            local ok, out = pcall(function()
                local _, rel, _, ox, oy = f:GetPoint(1)
                local name = rel == p.clip and "clip" or tostring(rel)
                for k, h in pairs(p.heads) do if h == f then name = name .. " head " .. k end end
                return string.format("%d h=%.0f fixed=%s valid=%s restricted=%s secret=%s pts=%d rel=%s ox=%s oy=%s | %s", i, e.h,
                    tostring(e.fixed), tostring(f.IsRectValid and f:IsRectValid()),
                    tostring(f.IsAnchoringRestricted and f:IsAnchoringRestricted()),
                    tostring(f.IsAnchoringSecret and f:IsAnchoringSecret()), f:GetNumPoints() or -1, name,
                    tostring(ox), tostring(oy), R(f))
            end)
            list[i] = ok and out or ("err " .. tostring(out))
        end
        d.chainLater = list
        d.clipLater = R(p.clip)
    end)
end
if type(seterrorhandler) == "function" and type(geterrorhandler) == "function" then
    local old = geterrorhandler()
    seterrorhandler(function(msg, ...)
        if type(msg) == "string" and msg:find("CooldownCollaborator", 1, true) and CC.db then
            local d = type(CC.db.panelDiag) == "table" and CC.db.panelDiag or {}
            d.errors = d.errors or {}
            if #d.errors < 20 then d.errors[#d.errors + 1] = msg end
            CC.db.panelDiag = d
        end
        return old(msg, ...)
    end)
end
-- debug end
