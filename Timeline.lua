-- The fight timeline part (raid lead view, pass 5): one row per raid cooldown in the group (spells of kind
-- "raid"), owner in class colour, then a track 3 minutes wide: grey from now to when it is back, green from
-- there on, and a diamond at each upcoming call of the active plan for that spell (gold; red when the spell
-- won't be back by then or its owner is dead). Before the pull the track starts at the pull, in a fight at now.
-- For raid members and the leader alike. Part contract: CC.PART_BUILDERS.timeline(parent) -> part with
-- part:Refresh(width) returning its height. Frames are made once; a refresh only moves and colours them.
-- Where CDTL3 is loaded, Bridge.lua feeds the same plan calls onto its own Fight Timeline.

local L = CC.L

local SPAN = 180            -- the track: three minutes
local LABEL_W = 112         -- icon and owner name, left of the track
local PAD = 6
local ROW_H = 16
local TRACK_H = 11          -- the mockup's .track
local ICON = 13
local MAX_ROWS, MAX_MARKS = 16, 6
local HEAD_H, AXIS_H, LEGEND_H = 14, 12, 26
local MARK = 8
local LEGEND_STEP = 12      -- the legend's second row
-- the heights above at the Looks' text size (CC:TextH, Essentials.lua), read at layout time; the track, icons and
-- diamonds keep their size, centred in a taller row
local function TH(n) return CC:TextH(n) end

local GOLD = { 1, 0.82, 0 }
local RED = { 0.95, 0.3, 0.25 }
local COOL = { 0.35, 0.38, 0.43 }
local READY = { 0.25, 0.86, 0.42 }

-------------------------------------------------------------------------------
-- The fight clock and the plan in play (Bridge.lua uses both)
-------------------------------------------------------------------------------

-- Seconds into the fight being fought, or nil before the pull. The one fight clock: Plan.lua's
-- CC.encounterStart (set at ENCOUNTER_START, cleared at its end); the board and the boss part read it too.
-- Plan.lua's encounter handler redraws the timelines and the CDTL3 marks once the encounter is set.
function CC:FightTime()
    if self.encounterStart then return GetTime() - self.encounterStart end
    return nil
end

-- The active plan and the boss it is read against: name, plan, boss ID, difficulty (nil without a plan).
-- The boss is the one fought or about to be pulled, else the plan's own.
function CC:FightPlan()
    local name = self:ActivePlanName()
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" then return nil end
    local e = self.encounterNow or self.nextBoss
    local boss, difficulty
    if e then boss, difficulty = e.id, e.difficulty else boss, difficulty = plan.boss, plan.difficulty end
    return name, plan, boss, difficulty
end

-------------------------------------------------------------------------------
-- What the rows show
-------------------------------------------------------------------------------

local function SamePlayer(planned, name)
    if type(planned) ~= "string" or type(name) ~= "string" then return false end
    if planned == name then return true end
    return not planned:find("-", 1, true) and CC:ShortName(name) == planned
end

-- one entry per owner per spell, reused between refreshes; planned ones first, then spell name and owner
local entries = {}
local function Order(a, b)
    if not a.spellID or not b.spellID then return a.spellID ~= nil end
    if a.planned ~= b.planned then return a.planned end
    if a.data.name ~= b.data.name then return a.data.name < b.data.name end
    return a.name < b.name
end

local function Gather(self, plan, boss, difficulty)
    local n = 0
    local rows = plan and plan.rows or {}
    for _, id in ipairs(self:SpellsOfKind("raid")) do
        if self:SpellShown(id) then
            for _, o in ipairs(self:SpellOwners(id)) do
                n = n + 1
                local e = entries[n]
                if not e then e = { calls = {} }; entries[n] = e end
                e.spellID, e.name, e.class, e.remaining = id, o.name, o.class, o.remaining
                e.gone = o.online == false or o.alive == false
                e.data = CC.SpellData[id]
                e.planned = false
                e.ncalls = 0
                for _, row in ipairs(rows) do
                    if row.spellID and self:BaseSpellID(row.spellID) == id and SamePlayer(row.player, o.name) then
                        local t = self:PlanRowTime(row, boss, difficulty)
                        if t and e.ncalls < MAX_MARKS then
                            e.ncalls = e.ncalls + 1
                            e.calls[e.ncalls] = t
                            e.planned = true
                        end
                    end
                end
            end
        end
    end
    for i = n + 1, #entries do entries[i].spellID = nil end
    table.sort(entries, Order)
    return n
end

-------------------------------------------------------------------------------
-- The part
-------------------------------------------------------------------------------

local parts = {}

local function NewRow(part)
    local r = {}
    r.icon = part:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.name = part:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.name:SetJustifyH("LEFT")
    r.track = CC:NewRoundFill(part, "BACKGROUND", nil, 6)   -- the kit's rounded fill (the .track's corner 6)
    r.track:SetColor(1, 1, 1, 0.06)
    -- the fills take the Looks' bar texture; their colour is a vertex colour (SetColorTexture would drop the texture)
    r.cool = CC:RegisterBar(part:CreateTexture(nil, "BORDER"))
    r.cool:SetVertexColor(COOL[1], COOL[2], COOL[3], 1)
    r.ready = CC:RegisterBar(part:CreateTexture(nil, "BORDER"))
    r.ready:SetVertexColor(READY[1], READY[2], READY[3], 0.32)
    r.marks = {}
    for i = 1, MAX_MARKS do
        local m = part:CreateTexture(nil, "OVERLAY")
        m:SetSize(MARK, MARK)
        m:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        if m.SetRotation then m:SetRotation(math.rad(45)) end   -- a diamond; a square where a client lacks it
        m:Hide()
        r.marks[i] = m
    end
    return r
end

local function HideRow(r)
    r.icon:Hide(); r.name:Hide(); r.track:Hide(); r.cool:Hide(); r.ready:Hide()
    for i = 1, MAX_MARKS do r.marks[i]:Hide() end
end

local function Fill(part, r, e, i, offset, trackW, inFight)
    local rowH = TH(ROW_H)
    local y = TH(HEAD_H) + TH(AXIS_H) + 2 + (i - 1) * rowH
    local mid = (rowH - ROW_H) / 2   -- the track and icon, centred in a taller row (0 at text size 1)
    local x0 = PAD + LABEL_W
    local c = CC.ClassColors[e.class] or CC.ClassColors.UNKNOWN
    r.icon:ClearAllPoints()
    r.icon:SetPoint("TOPLEFT", part, "TOPLEFT", PAD, -(y + 1 + math.floor(mid)))
    r.icon:SetTexture(e.data.icon)
    r.icon:SetDesaturated(e.gone)
    r.icon:Show()
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", part, "TOPLEFT", PAD + ICON + 4, -(y + rowH / 2))
    r.name:SetWidth(LABEL_W - ICON - 6)
    r.name:SetText(CC:ShortName(e.name))
    if e.gone then r.name:SetTextColor(0.5, 0.5, 0.5) else r.name:SetTextColor(c[1], c[2], c[3]) end
    r.name:Show()
    r.track:ClearAllPoints()
    r.track:SetPoint("TOPLEFT", part, "TOPLEFT", x0, -(y + 2.5 + mid))
    r.track:SetSize(trackW, TRACK_H)
    r.track:Show()
    local w = math.min(e.remaining, SPAN) / SPAN * trackW
    r.cool:ClearAllPoints()
    r.cool:SetVertexColor(COOL[1], COOL[2], COOL[3], 1)
    r.cool:SetPoint("TOPLEFT", part, "TOPLEFT", x0, -(y + 3.5 + mid))
    r.cool:SetSize(math.max(0.01, w), TRACK_H - 2)
    r.cool:SetShown(w > 0)
    r.ready:ClearAllPoints()
    r.ready:SetVertexColor(READY[1], READY[2], READY[3], 0.32)
    r.ready:SetPoint("TOPLEFT", part, "TOPLEFT", x0 + w, -(y + 3.5 + mid))
    r.ready:SetSize(math.max(0.01, trackW - w), TRACK_H - 2)
    r.ready:SetShown(w < trackW)
    -- the game's own view of a use coming up in this fight (Plan.lua) also turns a diamond red
    local gameLate = inFight and not e.gone and e.ncalls > 0 and (CC:PlannedSpellLate(e.name, e.spellID))
    local shown = 0
    for k = 1, e.ncalls do
        local at = e.calls[k] - offset          -- seconds from now
        if at >= 0 and at <= SPAN then
            shown = shown + 1
            local m = r.marks[shown]
            local col = (e.gone or gameLate or e.remaining > at) and RED or GOLD
            m:SetColorTexture(col[1], col[2], col[3], 1)
            m:ClearAllPoints()
            m:SetPoint("CENTER", part, "TOPLEFT", x0 + at / SPAN * trackW, -(y + rowH / 2))
            m:Show()
        end
    end
    for k = shown + 1, MAX_MARKS do r.marks[k]:Hide() end
    e.shown = shown
end

local function Refresh(part, width)
    width = width or part.width or 300
    part.width = width
    local trackW = math.max(60, width - LABEL_W - PAD * 2)
    local headH, axisH, rowH = TH(HEAD_H), TH(AXIS_H), TH(ROW_H)
    local laid = width .. ":" .. headH
    if part.laidWidth ~= laid then
        part.laidWidth = laid
        local x0, ax = PAD + LABEL_W, part.axis
        for _, fs in ipairs(ax) do fs:ClearAllPoints() end
        ax[1]:SetPoint("TOPLEFT", part, "TOPLEFT", x0, -headH)
        ax[2]:SetPoint("TOP", part, "TOPLEFT", x0 + trackW / 3, -headH)
        ax[3]:SetPoint("TOP", part, "TOPLEFT", x0 + trackW * 2 / 3, -headH)
        ax[4]:SetPoint("TOPRIGHT", part, "TOPLEFT", x0 + trackW, -headH)
    end
    local _, plan, boss, difficulty = CC:FightPlan()
    local n = math.min(Gather(CC, plan, boss, difficulty), MAX_ROWS)
    local offset = CC:FightTime()
    part.header:SetText(offset and string.format(L["%s in"], CC:LookClock(offset)) or L["before the pull"])
    part.axis[1]:SetText(offset and L["now"] or L["pull"])
    -- the ruler's middle marks step aside when the text is too wide for a third of the track (a large text
    -- size on a narrow panel): the start and the end stay
    local aw = {}
    for k = 1, 4 do aw[k] = part.axis[k]:GetStringWidth() or 0 end
    local third = trackW / 3
    local crowded = third < aw[1] + aw[2] / 2 + 6 or third < (aw[2] + aw[3]) / 2 + 6 or third < aw[3] / 2 + aw[4] + 6
    part.axis[2]:SetShown(not crowded)
    part.axis[3]:SetShown(not crowded)
    for i = 1, MAX_ROWS do
        if i <= n then Fill(part, part.rows[i], entries[i], i, offset or 0, trackW, offset ~= nil)
        else HideRow(part.rows[i]) end
    end
    part.count = n
    local h = headH + axisH + 2 + math.max(n, 1) * rowH + 4
    part.empty:ClearAllPoints()
    part.empty:SetPoint("TOPLEFT", part, "TOPLEFT", PAD, -(headH + axisH + 4))
    part.empty:SetShown(n == 0)
    local half = math.floor((width - PAD * 2) / 2)
    for k, item in ipairs(part.legend) do
        local col, row = (k - 1) % 2, math.floor((k - 1) / 2)
        item.swatch:ClearAllPoints()
        item.swatch:SetPoint("TOPLEFT", part, "TOPLEFT", PAD + col * half, -(h + row * TH(LEGEND_STEP) + 3 + math.floor((TH(LEGEND_STEP) - LEGEND_STEP) / 2)))
        item.text:ClearAllPoints()
        item.text:SetPoint("LEFT", item.swatch, "RIGHT", 4, 0)
    end
    h = h + TH(LEGEND_H)
    part:SetHeight(h)
    return h
end

local function Build(parent)
    local part = CreateFrame("Frame", nil, parent)
    part.header = part:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    part.header:SetPoint("TOPLEFT", part, "TOPLEFT", PAD, -1)
    part.axis = {}
    for i, txt in ipairs({ L["pull"], "+1:00", "+2:00", "+3:00" }) do
        local fs = part:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetText(txt)
        part.axis[i] = fs
    end
    part.rows = {}
    for i = 1, MAX_ROWS do part.rows[i] = NewRow(part) end
    part.empty = part:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    part.empty:SetText(L["No raid cooldowns in the group."])
    part.legend = {}
    local items = {
        { COOL, 1, L["cooling"] }, { READY, 0.5, L["ready"] },
        { GOLD, 1, L["plan calls it"] }, { RED, 1, L["won't be back"] },
    }
    for k, it in ipairs(items) do
        local swatch = part:CreateTexture(nil, "ARTWORK")
        swatch:SetSize(9, 6)
        swatch:SetColorTexture(it[1][1], it[1][2], it[1][3], it[2])
        local text = part:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        text:SetText(it[3])
        part.legend[k] = { swatch = swatch, text = text }
    end
    part.Refresh = Refresh
    parts[#parts + 1] = part
    return part
end

CC.PART_BUILDERS = CC.PART_BUILDERS or {}
CC.PART_BUILDERS.timeline = Build

-- The shown timelines move on with the clock (the fight time, a cooldown running down). The host lays out
-- on its own events; this keeps a shown part's contents and its own height current between them.
function CC:RefreshTimelines()
    for _, part in ipairs(parts) do
        if part.width and part:IsVisible() then part:Refresh(part.width) end
    end
end

C_Timer.NewTicker(1, function() CC:RefreshView("RefreshTimelines") end)
