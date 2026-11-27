-- The command board (raid lead view, pass 5: docs/RAID_LEAD_VIEW.md, the "Raid lead" window of the
-- mockup in tools/look-boards/leader-proto-5). For the group's leader or a raid assist; not in a group you
-- are your own leader, and the board shows once /cdc lead or the minimap opens it (empty states say so).
-- It sits docked at the top centre of the screen (db.board.state "docked"), pulled off and loose
-- ("loose", at db.board.x / y; dropped near the top edge it docks again), or put away ("closed"),
-- leaving its edge tab: "Raid lead", the next plan call in a fight, a red badge with the dead count.
-- Top down: the boss part (CC.PART_BUILDERS.boss, Boss.lua; left out while it isn't there), then four
-- columns: rez and lust (the Essentials bar's state), the raid cooldowns (click one to ask its owner,
-- as the main panel asks), the plan's next calls (Post plan, Edit plan) and the dead (Call each, as the
-- dead list calls). Its gear holds what the boss part shows and where attempts come from.
-- In combat the board keeps its size (a long list ends in "+N more") and the gear waits for the
-- fight's end. The board holds no secure frame, so it may show, hide and move in combat.
-- Also here: the panel's two leader parts (CC.PART_BUILDERS.lead and .check, Panel.lua hosts them),
-- the pull checklist's extension point CC.CHECK_ROWS, and CC:OpenBoard (/cdc lead).
-- Hidden values (Retail and Forever) are only compared inside a pcall.

local L = CC.L

local BOARD_W   = 700
local PAD       = 8
local TITLE_H   = 26      -- the title row: 18 unit title buttons, 4 above and below
local HEAD_H    = 15
local ROW_H     = 16
local SUB_H     = 14
local GAP       = 12
local SUB_IN    = 16      -- a sub line's indent
local TIME_W    = 30      -- a row's time, left of its mark, icon and text
-- the heights and the time's width above at the Looks' text size (CC:TextH, Essentials.lua), read at layout time
local function TH(n) return CC:TextH(n) end
local COL_RATIO = { 1.15, 1.2, 1.25, 0.8 }   -- rez and lust, raid cooldowns, plan, dead (the mockup's grid)
local MAX_RAID  = 10      -- raid cooldown rows, then "+N more"
local MAX_DEAD  = 8
local BOARD_CALLS, LEAD_CALLS = 4, 2
local SNAP      = 20      -- a loose board dropped this near the top edge docks
local LOOSE_Y   = -90     -- where ⧉ puts it when it has no place of its own
local SATED     = 600     -- the raid's lust lockout (Sated and its kin: 10 minutes on every client)
local AFTER     = 20      -- the fight's end line stays this long
local NAMES_MAX = 8       -- names on a checklist line, then "+N"

local C = {
    head  = { 0.6, 0.8, 1 },
    dim   = { 0.6, 0.6, 0.65 },
    ok    = { 0.3, 1, 0.3 },
    bad   = { 1, 0.35, 0.3 },
    gold  = { 1, 0.82, 0 },
    white = { 1, 1, 1 },
}
local MARKS = {
    ok   = "Interface\\RaidFrame\\ReadyCheck-Ready",
    bad  = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    wait = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}

CC.PART_BUILDERS = CC.PART_BUILDERS or {}
-- Lane F's rows for the pull checklist: functions returning { ok = bool, text = string,
-- button = { label, onClick } or nil }, drawn after the checklist's own rows before the pull.
CC.CHECK_ROWS = CC.CHECK_ROWS or {}

local function Hex(c)
    return string.format("|cFF%02X%02X%02X", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

-- a countdown passes its time rounded up; time gone by rounds down
local function Countdown(secs) return CC:LookClock(math.ceil(secs or 0)) end
local function Ago(secs) return CC:LookClock(secs or 0) end

-------------------------------------------------------------------------------
-- Who may see it, and the fight
-------------------------------------------------------------------------------

-- In a group, as its leader or (in a raid) an assist; not in a group, you are your own leader.
local function Leads()
    local ok, yes = pcall(function()
        if not IsInGroup() then return true end
        return (UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))) or false
    end)
    return ok and yes and true or false
end

function CC:BoardAllowed() return Leads() end

-- Solo, the group's columns have nobody to show (a sample, Tour.lua, has its made-up group).
local function NoGroup()
    return not IsInGroup() and not CC.sampling
end

-- A string we may read and keep, or nil (a hidden one fails the join inside the pcall).
local function PlainText(v)
    local ok, s = pcall(function()
        if type(v) == "string" and v ~= "" then return v .. "" end
    end)
    return ok and s or nil
end

-- The boss fight: the boss's name, its health as last read, and how it ended { at, success, pct, boss }
-- (shown for AFTER seconds). How long it has gone on is CC:FightTime() (Timeline.lua), the one fight clock.
local fight = { boss = nil, pct = nil, ended = nil }
CC.boardFight = fight

-- The first boss's health in whole percent, or nil when it can't be read (hidden on Retail, or no boss unit).
local function ReadBossPct()
    if not (UnitHealth and UnitHealthMax) then return nil end
    local ok, pct = pcall(function()
        if not UnitExists("boss1") then return nil end
        local h, m = UnitHealth("boss1"), UnitHealthMax("boss1")
        if m > 0 then return math.floor(h / m * 100 + 0.5) end
    end)
    return ok and type(pct) == "number" and pct or nil
end

local function Fighting()
    return (InCombatLockdown() or CC.inEncounter) and true or false
end

-- The checklist shows the fight while a boss is fought, and its end line a little after.
local function FightView()
    if CC.inEncounter then return true end
    return fight.ended ~= nil and GetTime() - fight.ended.at < AFTER
end

-------------------------------------------------------------------------------
-- The ready check, as the game's events tell it
-------------------------------------------------------------------------------

local readyCheck = { state = nil, yes = {}, answered = {} }   -- state nil, "run" or "done"
CC.boardReadyCheck = readyCheck

local function MemberName(unit)
    local ok, name = pcall(CC.FullName, CC, unit)
    return ok and PlainText(name) or nil
end

local function OnReadyCheck(event, a, b)
    if event == "READY_CHECK" then
        readyCheck.state = "run"
        wipe(readyCheck.yes)
        wipe(readyCheck.answered)
        local who = PlainText(a)
        local full = who and CC:MemberByName(who)
        if full then readyCheck.yes[full], readyCheck.answered[full] = true, true end
    elseif event == "READY_CHECK_CONFIRM" then
        local name = type(a) == "string" and MemberName(a)
        local ok, yes = pcall(function() return b and true or false end)
        if name and ok then
            readyCheck.answered[name] = true
            readyCheck.yes[name] = yes or nil
        end
    elseif event == "READY_CHECK_FINISHED" then
        if readyCheck.state == "run" then readyCheck.state = "done" end
    end
end

-------------------------------------------------------------------------------
-- What the board and the parts show (each a plain list, so the harness can read it)
-------------------------------------------------------------------------------

-- How many in the group run CDC (us included), the group's size, and the short names of those who don't.
function CC:BoardRunsCDC()
    local me = self:FullName("player")
    local runs, total, missing = 0, 0, {}
    for name in pairs(self:GetActiveGroupNames()) do
        total = total + 1
        if name == me or self.peers[name] then runs = runs + 1 else missing[#missing + 1] = self:ShortName(name) end
    end
    table.sort(missing)
    return runs, total, missing
end

local function IsLive(e) return e.online ~= false and e.alive ~= false end

-- Battle Rez as the Essentials bar has it: { charges (nil: no pool known), nextIn, ready = { entries } }.
function CC:BoardRez()
    local out = { ready = {} }
    local charges, _, nextAt = self:RezPool()
    out.charges = charges
    if charges == 0 and nextAt then out.nextIn = math.max(0, nextAt - GetTime()) end
    if self.CAPABILITIES and self.CAPABILITIES.BATTLEREZ then
        for _, e in ipairs(self:GetCapabilityStatus("BATTLEREZ")) do
            if e.ready and IsLive(e) and not e.noCharges then out.ready[#out.ready + 1] = e end
        end
    end
    return out
end

-- Lust, or nil on a client without it: { state = "used" (the raid is Sated), "ready", "cool" or "none",
-- ago (used: since the last one), back (used or cool: when it can go again), ready = { entries } }.
function CC:BoardLust()
    if not (self.CAPABILITIES and self.CAPABILITIES.BLOODLUST) then return nil end
    local now = GetTime()
    local out = { ready = {} }
    local last, soonest
    for _, e in ipairs(self:GetCapabilityStatus("BLOODLUST")) do
        local entry, info = self.state[e.name], self.roster and self.roster[e.name]
        for _, id in ipairs(entry and info and info.capabilities.BLOODLUST or {}) do
            local usedAt = entry.spells[id]
            if usedAt and (not last or usedAt > last) then last = usedAt end
        end
        if IsLive(e) then
            if (e.remaining or 0) <= 0 then
                out.ready[#out.ready + 1] = e
            elseif not soonest or e.remaining < soonest then
                soonest = e.remaining
            end
        end
    end
    if last and now - last < SATED then
        out.state, out.ago = "used", now - last
        out.back = math.max(SATED - out.ago, (#out.ready == 0 and soonest) or 0)
    elseif #out.ready > 0 then
        out.state = "ready"
    elseif soonest then
        out.state, out.back = "cool", soonest
    else
        out.state = "none"
    end
    return out
end

local function IsDeadName(name)
    if CC.sampleDead and CC.sampleDead[name] then return true end   -- test mode's made-up dead (TestMode.lua)
    local unit = CC:UnitTokenFor(name)
    if not unit then return false end
    local ok, dead = pcall(function() return UnitIsDeadOrGhost(unit) and true or false end)
    return ok and dead == true
end

-- The active plan's calls in the order they come: { { index, row, when, owner, spellID, late, dead }, ... }
-- (when: before the pull, seconds from the pull; in a fight, seconds left; nil: no time known yet),
-- then the plan's name and its number of calls. nil when no plan is active.
function CC:BoardPlanCalls()
    local name = self:ActivePlanName()
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" then return nil end
    local e = self.encounterNow or self.nextBoss
    local encounter, difficulty = e and e.id, e and e.difficulty
    local now, inFight = GetTime(), self.inEncounter
    local elapsed = inFight and self:FightTime() or nil
    local list = {}
    for i, row in ipairs(plan.rows or {}) do
        local when = self:PlanRowTime(row, encounter, difficulty)
        local keep = true
        if inFight then
            local p = self.planPending and (self.planPending["t" .. i] or self.planPending["a" .. i])
            if p and p.row == row and p.due > now then
                when = p.due - now
            elseif when and elapsed then
                when = when - elapsed
                keep = when > 0
            else
                keep = false
            end
        end
        if keep then
            local owner = self:MemberByName(row.player) or row.player
            list[#list + 1] = { index = i, row = row, when = when, owner = owner, spellID = row.spellID,
                late = self:PlannedSpellLate(owner, row.spellID) and true or false,
                dead = type(owner) == "string" and IsDeadName(owner) or false }
        end
    end
    table.sort(list, function(a, b)
        if (a.when == nil) ~= (b.when == nil) then return b.when == nil end
        if a.when and a.when ~= b.when then return a.when < b.when end
        return a.index < b.index
    end)
    return list, name, #(plan.rows or {}), plan
end

-- Plans we posted this session, as the text we sent: the group has it while it hasn't changed since.
local posted = {}

function CC:BoardPlanSent(name, plan)
    if type(plan) ~= "table" then return false end
    if plan.from then return true end   -- the group's leader or an assist shared it with us
    return posted[name] ~= nil and posted[name] == self:EncodePlan(name, plan)
end

function CC:BoardPostPlan(name)
    if not (name and self:CanSharePlan()) then return false end
    if self:SharePlan(name) then
        posted[name] = self:EncodePlan(name, self.db.plans[name])
        self:RefreshBoard()
        return true
    end
    return false
end

-- Edit plan: the plan editor when it is there (PlanEditor.lua), else Settings on its Plans tab.
function CC:BoardEditPlan()
    if self.OpenPlanEditor then return self:OpenPlanEditor() end
    if not (self.optionsFrame and self.optionsFrame:IsShown()) then self:OpenOptions() end
    local f = self.optionsFrame
    if f and f.ShowPage then f.ShowPage(5) end   -- 5: the Plans tab
end

local function ClassOf(name)
    local info = CC.roster and CC.roster[name]
    if info and info.class then return info.class end
    local unit = CC:UnitTokenFor(name)
    if not unit then return "UNKNOWN" end
    local _, class = UnitClass(unit)
    return class or "UNKNOWN"
end

local function NameText(name)
    if type(name) ~= "string" then return "" end
    return CC:ClassColorName(name, ClassOf(name))
end

-- "Bram, Tessa, Kael +3"
local function NameList(names, colored)
    local shown = {}
    for i = 1, math.min(NAMES_MAX, #names) do
        shown[i] = colored and NameText(names[i]) or names[i]
    end
    local text = table.concat(shown, ", ")
    if #names > NAMES_MAX then text = text .. string.format(" +%d", #names - NAMES_MAX) end
    return text
end

-------------------------------------------------------------------------------
-- Rows: an icon, a mark, a time, a text, a right-hand text and up to two buttons.
-- Every column keeps a pool of them that only grows; a refresh fills them in.
-------------------------------------------------------------------------------

local Actions = {
    call = function(name) CC:CallRez(name) end,
    post = function(name) CC:BoardPostPlan(name) end,
    edit = function() CC:BoardEditPlan() end,
    fn   = function(onClick) if type(onClick) == "function" then xpcall(onClick, geterrorhandler()) end end,
}

local function ButtonClick(b)
    local act = Actions[b.action]
    if act then act(b.arg) end
end

local function RowClick(row)
    if row.info then CC:AskForCooldown(row.info, IsShiftKeyDown and IsShiftKeyDown()) end
end

local function RowEnter(row)
    local info = row.info
    if not (info and CC.ShowCooldownTooltip) then return end
    local hint = CC:AskTarget(info) and L["Click: whisper to ask for it. Shift-click: ask in group chat."] or nil
    CC:ShowCooldownTooltip(row, info.name, info.spellID, hint)
end

local function RowLeave()
    if CC.HideCooldownTooltip then CC:HideCooldownTooltip() end
end

local function NewButton(row)
    local b = CC:NewButton(row, "")   -- the in-part button (element 12), 16 tall, as wide as its text
    b:SetScript("OnClick", ButtonClick)
    b:Hide()
    return b
end

local function NewRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row.time = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.time:SetWidth(TIME_W)
    row.time:SetJustifyH("LEFT")
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetSize(12, 12)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(13, 13)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.right = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.right:SetJustifyH("RIGHT")
    row.right:SetWordWrap(false)
    local hi = row:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(0.33, 0.64, 1, 0.12)
    row.hi = hi
    row:SetScript("OnClick", RowClick)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", RowLeave)
    return row
end

local function ClearRow(row)
    row.time:Hide()
    row.mark:Hide()
    row.icon:Hide()
    row.right:Hide()
    row.text:SetText("")
    row.text:SetTextColor(1, 1, 1)
    if row.btn then row.btn:Hide() end
    if row.btn2 then row.btn2:Hide() end
    row.info = nil
    row:EnableMouse(false)
    row.hi:Hide()
end

local function SetTime(row, text, c)
    row.time:SetText(text)
    c = c or C.dim
    row.time:SetTextColor(c[1], c[2], c[3])
    row.time:Show()
end

local function SetMark(row, kind)
    row.mark:SetTexture(MARKS[kind] or MARKS.wait)
    row.mark:Show()
end

local function SetIcon(row, tex)
    row.icon:SetTexture(tex or 134400)
    row.icon:Show()
end

local function SetText(row, text, c)
    row.text:SetText(text or "")
    c = c or C.white
    row.text:SetTextColor(c[1], c[2], c[3])
end

local function SetRight(row, text, c)
    row.right:SetText(text or "")
    c = c or C.white
    row.right:SetTextColor(c[1], c[2], c[3])
    row.right:Show()
end

-- which 1: the rightmost button; 2: the one left of it
local function SetButton(row, which, label, action, arg)
    local key = which == 2 and "btn2" or "btn"
    local b = row[key]
    if not b then b = NewButton(row); row[key] = b end
    b:SetText(label)
    b.action, b.arg = action, arg
    b:Show()
end

local function SetAsk(row, info)
    row.info = info
    row:EnableMouse(true)
    row.hi:Show()
end

local function LayoutRow(row, indent)
    local x = indent or 0
    if row.time:IsShown() then
        local tw = TH(TIME_W)
        row.time:ClearAllPoints()
        row.time:SetPoint("LEFT", row, "LEFT", x, 0)
        row.time:SetWidth(tw)
        x = x + tw + 2
    end
    if row.mark:IsShown() then
        row.mark:ClearAllPoints()
        row.mark:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + 15
    end
    if row.icon:IsShown() then
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", row, "LEFT", x, 0)
        x = x + 16
    end
    local rx = 0
    if row.btn and row.btn:IsShown() then
        row.btn:ClearAllPoints()
        row.btn:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        rx = row.btn:GetWidth() + 3
    end
    if row.btn2 and row.btn2:IsShown() then
        row.btn2:ClearAllPoints()
        row.btn2:SetPoint("RIGHT", row, "RIGHT", -rx, 0)
        rx = rx + row.btn2:GetWidth() + 3
    end
    if row.right:IsShown() then
        row.right:ClearAllPoints()
        row.right:SetPoint("RIGHT", row, "RIGHT", -rx, 0)
        rx = rx + math.min(row.right:GetStringWidth() or 0, row:GetWidth() / 2) + 4
    end
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row, "LEFT", x, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -rx, 0)
end

-- A column: a pool of rows on a parent, filled top down from (x, y) at width w, down to `limit`.
local function NewColumn(parent) return { parent = parent, rows = {}, used = 0, x = 0, y = 0, top = 0, w = 100 } end

local function Begin(col, x, y, w, limit)
    col.x, col.y, col.top, col.w, col.used = x, y, y, w, 0
    col.limit = limit or math.huge
end

local function NextRow(col)
    col.used = col.used + 1
    local row = col.rows[col.used]
    if not row then
        row = NewRow(col.parent)
        col.rows[col.used] = row
    end
    ClearRow(row)
    return row
end

local function Commit(col, row, indent, h)
    h = TH(h or ROW_H)   -- the callers give the heights at text size 1
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", col.parent, "TOPLEFT", col.x, -col.y)
    row:SetSize(col.w, h)
    LayoutRow(row, indent)
    row:Show()
    col.y = col.y + h
end

local function Fits(col, h) return col.y + TH(h) <= col.limit end

local function Finish(col)
    for i = col.used + 1, #col.rows do
        local row = col.rows[i]
        row.info = nil
        row:Hide()
    end
    return col.y - col.top
end

-- One line of text, in one color (a heading, "Nobody.", "+N more", a sub line).
local function Line(col, text, c, indent, h)
    local row = NextRow(col)
    SetText(row, text, c)
    Commit(col, row, indent, h)
    return row
end

local function More(col, n)
    Line(col, string.format(L["+%d more"], n), C.dim, 0, SUB_H)
end

-------------------------------------------------------------------------------
-- The fillers the board and the parts share
-------------------------------------------------------------------------------

local function RezIcon()
    local data = CC.SpellData[20484] or CC.SpellData[61999]
    return data and data.icon or 136080
end

local function LustIcon()
    local data = CC.SpellData[2825] or CC.SpellData[32182] or CC.SpellData[80353]
    return data and data.icon or 136012
end

local function ChargesText(n)
    if n == 1 then return L["1 charge"] end
    return string.format(L["%d charges"], n)
end

local function EntryNames(list)
    local names = {}
    for i, e in ipairs(list) do names[i] = e.name end
    return names
end

-- The Battle Rez line with its charges and who can rez, and the lust line.
local function FillRezLust(col)
    if NoGroup() then
        Line(col, L["No group yet."], C.dim)
        return
    end
    local rez = CC:BoardRez()
    local row = NextRow(col)
    SetIcon(row, RezIcon())
    SetText(row, L["Battle Rez"])
    if rez.charges then
        SetRight(row, ChargesText(rez.charges), rez.charges > 0 and C.ok or C.bad)
    else
        SetRight(row, string.format(L["%d ready"], #rez.ready), #rez.ready > 0 and C.ok or C.bad)
    end
    Commit(col, row)
    if rez.charges == 0 and rez.nextIn then
        Line(col, string.format(L["Next charge in %s"], Countdown(rez.nextIn)), C.bad, SUB_IN, SUB_H)
    elseif #rez.ready > 0 then
        Line(col, NameList(EntryNames(rez.ready), true), C.white, SUB_IN, SUB_H)
    else
        Line(col, L["nobody"], C.dim, SUB_IN, SUB_H)
    end

    local lust = CC:BoardLust()
    if not lust then return end
    row = NextRow(col)
    SetIcon(row, LustIcon())
    SetText(row, L["Bloodlust"])
    if lust.state == "ready" then
        SetRight(row, L["ready"], C.ok)
    elseif lust.state == "used" then
        SetRight(row, string.format(L["used %s ago"], Ago(lust.ago)), C.white)
    elseif lust.state == "cool" then
        SetRight(row, string.format(L["back in %s"], Countdown(lust.back)), C.bad)
    else
        SetRight(row, L["nobody"], C.dim)
    end
    Commit(col, row)
    if lust.state == "ready" then
        Line(col, NameList(EntryNames(lust.ready), true), C.white, SUB_IN, SUB_H)
    elseif lust.state == "used" then
        Line(col, string.format(L["Back for the raid in %s"], Countdown(lust.back)), C.dim, SUB_IN, SUB_H)
    end
end

-- The raid cooldowns (kind "raid"): owner, spell, time left or ready; a click asks the owner.
local function FillRaidCooldowns(col)
    if NoGroup() then
        Line(col, L["No group yet."], C.dim)
        return
    end
    local list = CC:CountedDefensives({ raid = true })
    if #list == 0 then
        Line(col, L["None in the group."], C.dim)
        return
    end
    for i, d in ipairs(list) do
        local last = i == #list
        if i > MAX_RAID or not Fits(col, ROW_H + (last and 0 or SUB_H)) then
            More(col, #list - i + 1)
            break
        end
        local data = CC.SpellData[d.spellID]
        local row = NextRow(col)
        SetIcon(row, data and data.icon)
        SetText(row, NameText(d.name) .. "  " .. Hex(C.dim) .. (data and data.name or "") .. "|r")
        if d.state == "dead" or d.state == "offline" then
            SetRight(row, d.state == "dead" and L["dead"] or L["offline"], C.bad)
        elseif d.state == "ready" then
            SetRight(row, L["ready"], C.ok)
        elseif d.state == "nocharge" then
            SetRight(row, L["no charges"], C.bad)
        else
            SetRight(row, Countdown(d.remaining), C.white)
        end
        -- the main panel's ask: whispered to a ready, live owner who isn't us (CC:AskTarget)
        local mark = (d.state == "dead" and "DEAD") or (d.state == "offline" and "OFFLINE") or nil
        SetAsk(row, { name = d.name, spellID = d.spellID, remaining = d.remaining, state = mark })
        Commit(col, row)
    end
end

-- The plan's next k calls; `footer` "board": Post plan (or Sent) and Edit plan; "lead": "N calls" with both.
local function FillPlan(col, k, footer)
    local calls, name, count, plan = CC:BoardPlanCalls()
    if not calls then
        Line(col, L["No plan for this fight."], C.dim)
    elseif #calls == 0 then
        Line(col, L["No calls left."], C.dim)
    else
        for i = 1, math.min(k, #calls) do
            local call = calls[i]
            if not Fits(col, ROW_H) then break end
            local data = CC.SpellData[call.spellID]
            local row = NextRow(col)
            SetTime(row, call.when and Countdown(call.when) or "-", (call.late or call.dead) and C.bad or C.dim)
            SetIcon(row, data and data.icon)
            SetText(row, data and data.name or string.format(L["Spell %d"], call.spellID or 0),
                (call.late or call.dead) and C.bad or C.white)
            SetRight(row, NameText(call.owner))
            Commit(col, row)
            if call.dead and Fits(col, SUB_H) then
                Line(col, string.format(L["%s is dead"], CC:ShortName(call.owner)), C.bad, 32, SUB_H)
            end
        end
    end
    local row = NextRow(col)
    local canPost = plan and CC:CanSharePlan()
    local sent = plan and CC:BoardPlanSent(name, plan)
    if footer == "lead" then
        SetText(row, plan and string.format(L["%d calls"], count) or "", C.dim)
    else
        SetText(row, sent and L["Sent"] or "", C.dim)
    end
    SetButton(row, 1, L["Edit plan"], "edit")
    if canPost and not (footer == "board" and sent) then
        SetButton(row, 2, footer == "lead" and sent and L["Post again"] or L["Post plan"], "post", name)
    end
    Commit(col, row, 0, ROW_H + 4)
end

-- The dead, the leader's order, a Call each; under the first, who would answer.
local function FillDead(col, list)
    if NoGroup() then
        Line(col, L["No group yet."], C.dim)
        return
    end
    if #list == 0 then
        Line(col, L["Nobody."], C.dim)
        return
    end
    local canCall = CC:CanRequestRez()
    local now = GetTime()
    for i, d in ipairs(list) do
        local need = ROW_H + (i == 1 and SUB_H or 0) + (i < #list and ROW_H or 0)
        if i > MAX_DEAD or (i > 1 and not Fits(col, need)) then
            More(col, #list - i + 1)
            break
        end
        local row = NextRow(col)
        SetText(row, CC:ClassColorName(d.name, d.class) .. "  " .. Hex(C.dim) .. Ago(now - d.diedAt) .. "|r")
        if canCall then SetButton(row, 1, L["Call"], "call", d.name) end
        Commit(col, row)
        if i == 1 then
            local noCharges = CC:NoRezChargesText()
            local rezzer = not noCharges and CC:BestRezzer(d.name)
            if noCharges then
                Line(col, noCharges, C.bad, 0, SUB_H)
            elseif rezzer then
                Line(col, string.format(L["%s would answer"], NameText(rezzer.name)), C.dim, 0, SUB_H)
            else
                Line(col, L["Nobody living has a Battle Rez ready"], C.dim, 0, SUB_H)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- The pull checklist (the panel's "check" part)
-------------------------------------------------------------------------------

local function Check(col, ok, text, sub, label, action, arg)
    local row = NextRow(col)
    SetMark(row, ok == nil and "wait" or (ok and "ok" or "bad"))
    SetText(row, text)
    if label then SetButton(row, 1, label, action, arg) end
    Commit(col, row)
    if sub and sub ~= "" then Line(col, sub, C.dim, SUB_IN, SUB_H) end
end

local function GroupSize()
    local n = 0
    for _ in pairs(CC:GetActiveGroupNames()) do n = n + 1 end
    return n
end

function CC:BoardReadyCheckText()
    local total = GroupSize()
    local yes, waiting = 0, {}
    for name in pairs(self:GetActiveGroupNames()) do
        if readyCheck.yes[name] then yes = yes + 1 else waiting[#waiting + 1] = self:ShortName(name) end
    end
    table.sort(waiting)
    if readyCheck.state == "run" then
        return nil, string.format(L["Ready check running, %d of %d"], yes, total), nil
    elseif readyCheck.state == "done" then
        return yes == total, string.format(L["Ready %d of %d"], yes, total),
            #waiting > 0 and string.format(L["Not ready: %s"], NameList(waiting)) or nil
    end
    return nil, L["Ready check not run"], nil
end

local function FillPullChecks(col)
    local runs, total, missing = CC:BoardRunsCDC()
    Check(col, runs == total, string.format(L["CDC %d of %d"], runs, total), NameList(missing))

    local status = CC:GetGroupBuffStatus()
    if status and status.total > 0 then
        Check(col, status.flask >= status.total, string.format(L["Flask %d of %d"], status.flask, status.total),
            NameList(status.missingFlask or {}))
        Check(col, status.food >= status.total, string.format(L["Food %d of %d"], status.food, status.total),
            NameList(status.missingFood or {}))
    end

    local rez = CC:BoardRez()
    if rez.charges then
        Check(col, rez.charges > 0, string.format(L["Battle Rez %d"], rez.charges))
    else
        Check(col, #rez.ready > 0, string.format(L["Battle Rez: %d ready"], #rez.ready))
    end

    local lust = CC:BoardLust()
    if lust then
        if lust.state == "ready" then
            Check(col, true, string.format(L["Lust, %s"], NameList(EntryNames(lust.ready), true)))
        elseif lust.state == "used" then
            Check(col, false, string.format(L["Lust used %s ago"], Ago(lust.ago)))
        elseif lust.state == "cool" then
            Check(col, false, string.format(L["Lust back in %s"], Countdown(lust.back)))
        else
            Check(col, false, L["Nobody can lust"])
        end
    end

    -- Status only: the annotations can't confirm DoReadyCheck may run from an addon's button.
    local ok, text, sub = CC:BoardReadyCheckText()
    Check(col, ok, text, sub)

    local _, name, _, plan = CC:BoardPlanCalls()
    if plan then
        local sent = CC:BoardPlanSent(name, plan)
        local canPost = CC:CanSharePlan()
        Check(col, sent, sent and L["Plan sent"] or L["Plan not sent"], nil,
            canPost and (sent and L["Again"] or L["Post"]) or nil, "post", name)
    else
        Check(col, nil, L["No plan for this fight."])
    end

    for _, fn in ipairs(CC.CHECK_ROWS) do
        local okCall, r = xpcall(fn, geterrorhandler())
        if okCall and type(r) == "table" and type(r.text) == "string" then
            local b = type(r.button) == "table" and r.button or nil
            Check(col, r.ok and true or false, r.text, nil, b and (b.label or b[1]), "fn", b and (b.onClick or b[2]))
        end
    end
end

local function FillFightChecks(col)
    local list = CC:DeadList()
    local first = list[1]
    local row = NextRow(col)
    if first then
        SetText(row, L["Dead"] .. "  " .. CC:ClassColorName(first.name, first.class)
            .. (#list > 1 and (Hex(C.dim) .. string.format(" +%d", #list - 1) .. "|r") or ""))
        if CC:CanRequestRez() then SetButton(row, 1, L["Call"], "call", first.name) end
    else
        SetText(row, L["Dead"] .. "  " .. Hex(C.dim) .. L["nobody"] .. "|r")
    end
    Commit(col, row)

    local rez = CC:BoardRez()
    local rezzer = CC:BestRezzer(first and first.name)
    row = NextRow(col)
    SetIcon(row, RezIcon())
    local count = rez.charges or #rez.ready
    SetText(row, string.format(L["Rez %d"], count) .. (rezzer and (", " .. NameText(rezzer.name)) or ""),
        count > 0 and C.white or C.bad)
    Commit(col, row)

    local lust = CC:BoardLust()
    if lust then
        row = NextRow(col)
        SetIcon(row, LustIcon())
        if lust.state == "used" then
            SetText(row, L["Lust used"])
            SetRight(row, string.format(L["%s ago"], Ago(lust.ago)), C.dim)
        elseif lust.state == "ready" then
            SetText(row, L["Lust ready"], C.ok)
        else
            SetText(row, L["No lust ready"], C.dim)
        end
        Commit(col, row)
    end

    local calls = CC:BoardPlanCalls()
    local nextCall = calls and calls[1]
    if nextCall and nextCall.when then
        local data = CC.SpellData[nextCall.spellID]
        row = NextRow(col)
        SetTime(row, Countdown(nextCall.when), (nextCall.late or nextCall.dead) and C.bad or C.gold)
        SetIcon(row, data and data.icon)
        SetText(row, data and data.name or "", (nextCall.late or nextCall.dead) and C.bad or C.white)
        SetRight(row, NameText(nextCall.owner))
        Commit(col, row)
    end

    local ended = fight.ended
    if ended and not CC.inEncounter then
        if ended.success then
            Line(col, string.format(L["%s defeated"], ended.boss or L["Boss"]), C.ok, 0, ROW_H + 3)
        elseif ended.pct then
            Line(col, string.format(L["Wipe at %d%%"], ended.pct), C.bad, 0, ROW_H + 3)
        else
            Line(col, L["Wipe"], C.bad, 0, ROW_H + 3)
        end
    end
end

-------------------------------------------------------------------------------
-- The panel's two leader parts (Panel.lua hosts them: it sets their size and anchor)
-------------------------------------------------------------------------------

local function LeadRefresh(part, width)
    local col = part.col
    Begin(col, 0, 0, width or 220)
    FillRezLust(col)
    Line(col, L["Next in the plan"], C.gold, 0, HEAD_H + 2)
    FillPlan(col, LEAD_CALLS, "lead")
    return Finish(col)
end

local function CheckRefresh(part, width)
    local col = part.col
    Begin(col, 0, 0, width or 220)
    if FightView() then FillFightChecks(col) else FillPullChecks(col) end
    return Finish(col)
end

local function NewPart(parent, refresh)
    local part = CreateFrame("Frame", nil, parent)
    part.col = NewColumn(part)
    part.Refresh = refresh
    return part
end

CC.PART_BUILDERS.lead = function(parent) return NewPart(parent, LeadRefresh) end
CC.PART_BUILDERS.check = function(parent) return NewPart(parent, CheckRefresh) end

-------------------------------------------------------------------------------
-- The board's window: title, its three buttons, the gear's pop-up, the edge tab
-------------------------------------------------------------------------------

-- A title button (element 4, the kit's): 18 x 18, x from the board's right edge, 4 down.
local function TitleButton(f, icon, x, tip, onClick)
    local b = CC:NewTitleButton(f, icon, tip)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", x, -4)
    b:SetScript("OnClick", onClick)
    return b
end

-- The board's size (db.board.scale, 0.8 to 1.5 on a 0.05 step): the board and its edge tab.
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.8, 1.5, 0.05

function CC:BoardScale()
    local v = tonumber(self.db and self.db.board and self.db.board.scale) or 1
    return math.max(SCALE_MIN, math.min(SCALE_MAX, v))
end

local function ScaleText(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end

-- The frames take the saved size: not in a fight (the board keeps its shape till the fight's end).
local function ApplyScale(f)
    local s = CC:BoardScale()
    if math.abs((f:GetScale() or 1) - s) < 0.001 then return end
    if Fighting() then return end   -- the next refresh after the fight takes it
    f:SetScale(s)
    if CC.boardTab then CC.boardTab:SetScale(s) end
    f.placed = nil   -- its place is kept in screen units: offsets are in its own scale
end

-- Settings' Board size slider and the board's gear Size: saved at once, shown by the other at once, taken by the
-- board now or, in a fight, when it ends.
function CC:SetBoardScale(v)
    v = tonumber(v) or 1
    v = tonumber(string.format("%.2f", math.floor(v / SCALE_STEP + 0.5) * SCALE_STEP))
    self.db.board.scale = math.max(SCALE_MIN, math.min(SCALE_MAX, v))
    local p = self.boardPop
    if p and p.size then p.size:SetValue(self:BoardScale()) end
    if self.lookBoardScaleSync then self.lookBoardScaleSync() end
    if self.boardFrame then
        if Fighting() then
            print("|cFF54a3ffCDC|r " .. L["Settings open after the fight. The board keeps its size until then."])
        end
        self:RefreshBoard()
    end
end

-- The docked board's left x in screen units, kept on the screen at the board's size; nil = centered (db.board.along nil).
local function AlongLeft(s)
    local a = CC.db and CC.db.board and tonumber(CC.db.board.along)
    if not a then return nil end
    local uw = UIParent:GetWidth() or 0
    return math.max(0, math.min(a, uw - BOARD_W * s))
end

local function Place(f)
    local b = CC.db.board
    local s = f:GetScale() or 1
    local left = b.state ~= "loose" and AlongLeft(s) or nil
    local key = b.state == "loose" and string.format("loose:%s:%s:%s", tostring(b.x), tostring(b.y), tostring(s))
        or (left and string.format("docked:%s:%s", tostring(left), tostring(s)) or "docked")
    if f.placed == key then return end
    f.placed = key
    f:ClearAllPoints()
    if b.state == "loose" then
        -- saved in screen units; a frame's offsets are in its own scale
        f:SetPoint("TOP", UIParent, "TOP", (tonumber(b.x) or 0) / s, (tonumber(b.y) or LOOSE_Y) / s)
    elseif left then
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / s, 0)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, 0)
    end
end

function CC:SetBoardState(state)
    local b = self.db.board
    if state == "loose" and b.state ~= "loose" and (tonumber(b.y) or 0) > -SNAP then
        b.x, b.y = 0, LOOSE_Y
    end
    b.state = state
    self:RefreshBoard()
end

-- The cursor in the screen's units.
local function CursorX()
    local cx = GetCursorPosition()
    return (cx or 0) / (UIParent:GetEffectiveScale() or 1)
end

-- Docked, the title row slides the board sideways only: its left x follows the cursor, kept on the screen.
local function SlideToCursor(f)
    local s = f:GetScale() or 1
    local uw = UIParent:GetWidth() or 0
    local left = CursorX() - (f.grab or 0)
    CC.db.board.along = math.floor(math.max(0, math.min(left, uw - BOARD_W * s)) + 0.5)
    f.placed = nil
    Place(f)
end

local StopDrag

local function DragUpdate(f)
    if f.dragging and not IsMouseButtonDown("LeftButton") then StopDrag(); return end
    if f.sliding then SlideToCursor(f) end
end

local function StartDrag()
    local f = CC.boardFrame
    if not f then return end
    f.dragging = true
    if CC.db.board.state == "docked" then
        local s = f:GetScale() or 1
        f.sliding = true
        f.grab = CursorX() - (f:GetLeft() or 0) * s
        f:SetScript("OnUpdate", DragUpdate)
        return
    end
    f.sliding = false
    f:StartMoving()
    f:SetScript("OnUpdate", DragUpdate)
end

-- A slide is saved on release; a loose board dropped near the top edge docks, anywhere else it stays loose there.
function StopDrag()
    local f = CC.boardFrame
    if not (f and f.dragging) then return end
    f.dragging = false
    f:SetScript("OnUpdate", nil)
    if f.sliding then
        f.sliding = false
        SlideToCursor(f)
        CC:RefreshBoard()
        return
    end
    f:StopMovingOrSizing()
    local s = f:GetScale() or 1
    local top, uiTop = f:GetTop(), UIParent:GetTop()
    local cx, ux = f:GetCenter(), UIParent:GetCenter()
    local b = CC.db.board
    if top and uiTop and cx and ux then
        top, cx = top * s, cx * s   -- the frame's own units to the screen's
        local y = top - uiTop
        if -y <= SNAP then
            b.state = "docked"
            b.along = nil   -- put back on the top: centered, as a fresh dock
        else
            b.state, b.x, b.y = "loose", math.floor(cx - ux + 0.5), math.floor(y + 0.5)
        end
    end
    f.placed = nil
    CC:RefreshBoard()
end

local pendingPop = false

-- What the boss part shows and where its attempts come from (db.bossPart): the board's gear and the one
-- panel's gear (Panel.lua) offer the same controls from these lists.
CC.BOSS_PART_OPTIONS = {
    { "portrait", L["Boss portrait"] }, { "health", L["Boss health"] },
    { "attempts", L["Attempts"] }, { "abilities", L["Boss abilities"] },
}
CC.BOSS_ATTEMPT_SOURCES = { { "dbm", L["DBM"] }, { "bigwigs", L["BigWigs"] }, { "cdc", L["CDC"] } }
CC.BOSS_ATTEMPT_HINTS = {
    dbm     = L["DBM's own count of pulls and kills on this boss and difficulty."],
    bigwigs = L["BigWigs' own count of wipes and kills on this boss and difficulty."],
    cdc     = L["CDC counts tonight's pulls itself, with or without a boss mod."],
}
local SOURCE_HINTS = CC.BOSS_ATTEMPT_HINTS

-- A boss part setting changed (either gear): every host lays its boss part out again.
function CC:SetBossPartOption(key, value)
    self.db.bossPart[key] = value
    self:RefreshView("RefreshBoard")
    if self.PanelDirty then self:PanelDirty() end
end

local function FillPop(p)
    for _, cb in ipairs(p.checks) do cb:Refresh() end
    p.sources:Refresh()
    local bp = CC.db.bossPart
    local from = SOURCE_HINTS[bp.attemptsFrom] and bp.attemptsFrom or "dbm"   -- a saved key, not text
    p.hint:SetText(SOURCE_HINTS[from])
    p.size:SetValue(CC:BoardScale())
end

local function BuildPop(f, anchor)
    local p = CreateFrame("Frame", nil, f, CC.BackdropTemplate)
    p:SetFrameStrata("DIALOG")
    p:SetSize(214, 240)
    p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
    CC:RoundLook(p, 0.33, 0.64, 1, 0.04, 0.05, 0.08, 0.98)   -- the pop-up's look (element 14)
    CC:SetLookRadius(p, 10)
    p:EnableMouse(true)
    local head = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    head:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -8)
    head:SetText(L["The board shows"])
    p.checks = {}
    local y = -24
    for _, o in ipairs(CC.BOSS_PART_OPTIONS) do
        local key = o[1]
        local cb = CC:NewCheck(p, o[2], function() return CC.db.bossPart[key] and true or false end,
            function(on) CC:SetBossPartOption(key, on and true or false) end)
        cb:SetPoint("TOPLEFT", p, "TOPLEFT", 10, y)
        cb.key = key
        p.checks[#p.checks + 1] = cb
        y = y - 20
    end
    local from = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    from:SetPoint("TOPLEFT", p, "TOPLEFT", 10, y - 4)
    from:SetText(L["Attempts from"])
    from:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    p.sourceList = CC.BOSS_ATTEMPT_SOURCES
    p.sources = CC:NewChoiceRow(p, 194, CC.BOSS_ATTEMPT_SOURCES,
        function() local a = CC.db.bossPart.attemptsFrom; return SOURCE_HINTS[a] and a or "dbm" end,
        function(v)
            CC:SetBossPartOption("attemptsFrom", v)
            FillPop(p)
        end)
    p.sources:SetPoint("TOPLEFT", p, "TOPLEFT", 10, y - 18)
    local hint = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", p, "TOPLEFT", 10, y - 42)
    hint:SetWidth(194)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    p.hint = hint
    -- Size: the board and its edge tab (db.board.scale), the same look as the panel's Size
    p.size = CC:NewSlider(p, 194, L["Size"], SCALE_MIN, SCALE_MAX, SCALE_STEP,
        function() return CC:BoardScale() end, function(v) CC:SetBoardScale(v) end, ScaleText)
    p.size:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 10, 8)
    p:Hide()
    return p
end

-- The gear's pop-up; in a fight it waits for the fight's end (the board keeps its shape till then).
function CC:ToggleBoardPop()
    local p = self.boardPop
    if not p then return end
    if p:IsShown() then
        p:Hide()
        return
    end
    if Fighting() then
        pendingPop = true
        print("|cFF54a3ffCDC|r " .. L["Settings open after the fight. The board keeps its size until then."])
        return
    end
    FillPop(p)
    p:Show()
end

-- The edge tab (element 6, the kit's): RAID LEAD, the next call's countdown, the dead badge; it hangs from
-- the docked board's bottom edge or from the screen's top edge, part of the frame.
local function BuildTab()
    local t = CC:NewEdgeTab(UIParent, "top")
    t:SetMovable(false)
    t:SetFrameStrata("MEDIUM")
    t:SetLabel(L["RAID LEAD"])
    t:SetScript("OnClick", function()
        CC:SetBoardState(CC.db.board.state == "closed" and "docked" or "closed")
    end)
    t:Hide()
    return t
end

function CC:BuildBoard()
    if self.boardFrame then return self.boardFrame end
    local f = CreateFrame("Frame", nil, UIParent, CC.BackdropTemplate)
    f:SetSize(BOARD_W, 140)
    self:StylePanelFrame(f, 0.33, 0.64, 1)

    -- the title bar takes the drag
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -76, 0)
    bar:SetHeight(TITLE_H)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", StartDrag)
    bar:SetScript("OnDragStop", function() StopDrag() end)
    f.bar = bar
    -- the whole board takes the drag too (its buttons and rows keep their own clicks): the title bar alone is a
    -- thin strip at the top of the screen, and the owner's walk (26 Nov, /fstack) found his drags landing on the
    -- board's body, which took the mouse and did nothing
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", StartDrag)
    f:SetScript("OnDragStop", function() StopDrag() end)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 2, -8)
    f.title:SetText(L["Raid lead"])   -- gold: the game font's own color
    f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    f.sub:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

    -- three title buttons (element 4): close, off the edge (or back on it), the gear; 18 x 18, gap 4
    f.close = TitleButton(f, "close", -10, L["Put away"], function() CC:SetBoardState("closed") end)
    f.dock = TitleButton(f, "undock", -32, L["Take off the edge"], function()
        CC:SetBoardState(CC.db.board.state == "loose" and "docked" or "loose")
    end)
    f.gear = TitleButton(f, "gear", -54, L["What the board shows"], function() CC:ToggleBoardPop() end)

    local inner = BOARD_W - 2 * PAD
    local sum = 0
    for _, r in ipairs(COL_RATIO) do sum = sum + r end
    local widths = {}
    local room = inner - GAP * (#COL_RATIO - 1)
    f.cols, f.heads = {}, {}
    local cx = PAD
    for i, r in ipairs(COL_RATIO) do
        widths[i] = math.floor(room * r / sum)
        local col = NewColumn(f)
        col.colX, col.colW = cx, widths[i]
        f.cols[i] = col
        local head = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        head:SetJustifyH("LEFT")
        head:SetTextColor(C.gold[1], C.gold[2], C.gold[3])   -- section headers: gold (the Looks' header style)
        f.heads[i] = head
        local strip = f:CreateTexture(nil, "BACKGROUND", nil, 1)   -- "Gold text on a bar": the game's header strip
        strip:SetTexture(CC.LOOK_HEADER_BAR)
        strip:SetVertexColor(1, 0.82, 0, 0.45)
        strip:Hide()
        f.headBars = f.headBars or {}
        f.headBars[i] = strip
        cx = cx + widths[i] + GAP
    end
    f.heads[1]:SetText(L["Rez and lust"])
    f.heads[2]:SetText(L["Raid cooldowns"])
    f.heads[3]:SetText(L["Plan, next up"])

    f.bossLine = f:CreateTexture(nil, "ARTWORK")
    f.bossLine:SetHeight(1)
    f.bossLine:SetColorTexture(0.33, 0.64, 1, 0.22)
    f.bossLine:Hide()

    self.boardFrame = f
    self.boardPop = BuildPop(f, f.gear)
    self.boardTab = BuildTab()
    f:Hide()
    return f
end

-- The boss part grew or shrank on its own (a kill, new learned times): the board lays out again.
local function BossResized() CC:RefreshView("RefreshBoard") end

-- The boss part from Boss.lua, made once it is registered; its height at this width (0: nothing shown).
local function BossHeight(f, width)
    if not f.boss then
        local build = CC.PART_BUILDERS.boss
        if type(build) ~= "function" then return 0 end
        local ok, part = xpcall(build, geterrorhandler(), f)
        if not (ok and type(part) == "table" and part.Refresh) then return 0 end
        part.onResize = BossResized
        f.boss = part
    end
    local ok, h = xpcall(f.boss.Refresh, geterrorhandler(), f.boss, width)
    if ok and type(h) == "number" and h > 0 then return h end
    return 0
end

local function LayoutBoard(f, dead)
    local runs, total = CC:BoardRunsCDC()
    local into = CC.inEncounter and CC:FightTime()
    f.sub:SetText(string.format(L["%d of %d run CDC"], runs, total) .. (into and (" \194\183 " .. Ago(into)) or ""))

    local loose = CC.db.board.state == "loose"
    f.dock:SetIcon(loose and "putback" or "undock")
    f.dock:SetTip(loose and L["Put back on the edge"] or L["Take off the edge"])

    local inner = BOARD_W - 2 * PAD
    local titleH = TH(TITLE_H)   -- the title row grows with its text (the title buttons stay at its top)
    f.bar:SetHeight(titleH)
    local y = titleH + 2
    local bossH = BossHeight(f, inner)
    if f.boss then
        if bossH > 0 then
            f.boss:ClearAllPoints()
            f.boss:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
            f.boss:SetSize(inner, bossH)
            f.boss:Show()
            y = y + bossH + 4
            f.bossLine:ClearAllPoints()
            f.bossLine:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
            f.bossLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -y)
            f.bossLine:Show()
            y = y + 5
        else
            f.boss:Hide()
            f.bossLine:Hide()
        end
    end

    f.heads[4]:SetText(string.format(L["Dead (%d)"], #dead))
    local bars = CC:HeaderBarsOn()
    for i, head in ipairs(f.heads) do
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", f, "TOPLEFT", f.cols[i].colX, -y)
        head:SetWidth(f.cols[i].colW)
        local bar = f.headBars[i]
        if bars then
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", f, "TOPLEFT", f.cols[i].colX - 3, -y + 2)
            bar:SetSize(f.cols[i].colW + 6, TH(HEAD_H) + 1)
        end
        bar:SetShown(bars)
    end
    y = y + TH(HEAD_H)

    -- in combat the board keeps the size it had: the lists stop where it ends
    local limit = f.held and (f.held - PAD) or nil
    local tallest = 0
    for i, col in ipairs(f.cols) do
        Begin(col, col.colX, y, col.colW, limit)
        if i == 1 then FillRezLust(col)
        elseif i == 2 then FillRaidCooldowns(col)
        elseif i == 3 then FillPlan(col, BOARD_CALLS, "board")
        else FillDead(col, dead) end
        tallest = math.max(tallest, Finish(col))
    end
    f:SetHeight(f.held or (y + tallest + PAD))
end

local function LayoutTab(t, f, dead, state)
    if state == "loose" then
        t:Hide()
        return
    end
    t:ClearAllPoints()
    if state == "docked" then
        t:SetPoint("TOP", f, "BOTTOM", 0, 1)   -- one unit under the board's edge: no seam
        t:SetFrameLevel(f:GetFrameLevel() + 2)
    else
        local left = AlongLeft(f:GetScale() or 1)
        if left then   -- a put-away board's tab stays where the board slid to
            local s = f:GetScale() or 1
            t:SetPoint("TOP", UIParent, "TOPLEFT", (left + BOARD_W * s / 2) / s, 0)
        else
            t:SetPoint("TOP", UIParent, "TOP", 0, 0)
        end
    end
    local nx, late = "", false
    if CC.inEncounter then
        local calls = CC:BoardPlanCalls()
        local first = calls and calls[1]
        if first and first.when then
            nx = string.format(L["next %s"], Countdown(first.when))
            late = (first.late or first.dead) and true or false
        end
    end
    -- before the pull: the pull countdown (a real one from the Essentials banner, or test mode's made-up one)
    local banner = CC.essentialsBanner
    if not CC.inEncounter and banner and banner.pull and banner.known and banner.endsAt then
        nx = string.format(L["pull %d"], math.max(1, math.ceil(banner.endsAt - GetTime())))
    end
    t:SetNext(nx, late)
    t:SetBadge(#dead)
    t:Show()
end

local lastGrouped
function CC:RefreshBoard()
    local b = self.db and self.db.board
    if type(b) ~= "table" then return end
    -- solo it shows only once opened (/cdc lead, the minimap), or for the tour's board step; a group change
    -- forgets that
    local grouped = IsInGroup() and true or false
    if grouped ~= lastGrouped then
        lastGrouped = grouped
        self.boardSolo = nil
    end
    local allowed = Leads() and (grouped or self.boardSolo or self.tourBoard)
    if not allowed then
        if self.boardFrame then
            self.boardFrame:Hide()
            self.boardTab:Hide()
        end
        return
    end
    local f = self:BuildBoard()
    ApplyScale(f)
    if b.state ~= "docked" and b.state ~= "closed" and b.state ~= "loose" then b.state = "docked" end
    local dead = self:DeadList()
    -- the tour's board step (Tour.lua) shows a put-away board where it docks, and changes nothing saved
    local state = (self.tourBoard and b.state == "closed") and "docked" or b.state
    if state == "closed" then
        f:Hide()
    else
        if not f.dragging then Place(f) end
        self:SetPanelFrameFlush(f, state == "docked" and "top" or nil)
        f:Show()
        LayoutBoard(f, dead)
    end
    LayoutTab(self.boardTab, f, dead, state)
    if pendingPop and not Fighting() then
        pendingPop = false
        if f:IsShown() then self:ToggleBoardPop() end
    end
end

-- /cdc lead and the minimap's right-click: open the board (leaders and assists; anyone not in a group).
function CC:OpenBoard()
    if not Leads() then
        print("|cFF54a3ffCDC|r " .. L["The raid lead board is for the group's leader and assists."])
        return false
    end
    if not IsInGroup() then
        lastGrouped = false
        self.boardSolo = true
    end
    if self.db.board.state == "closed" then self.db.board.state = "docked" end
    self:RefreshBoard()
    return true
end

-------------------------------------------------------------------------------
-- Events and the refresh (/cdc lead is in CooldownCollaborator.lua's /cdc handler)
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
for _, event in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "READY_CHECK", "READY_CHECK_CONFIRM",
    "READY_CHECK_FINISHED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    -- an event this client doesn't have can't be registered
    pcall(ev.RegisterEvent, ev, event)
end
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "ENCOUNTER_START" then
        local _, name = ...
        fight.boss, fight.pct, fight.ended = PlainText(name), nil, nil
        readyCheck.state = nil
    elseif event == "ENCOUNTER_END" then
        local _, name, _, _, success = ...
        local ok, won = pcall(function() return success == 1 or success == true end)
        local pct = ReadBossPct()
        if pct then fight.pct = pct end
        fight.ended = { at = GetTime(), success = ok and won or false, pct = fight.pct,
            boss = PlainText(name) or fight.boss }
    elseif event == "PLAYER_REGEN_DISABLED" then
        local f = CC.boardFrame
        if f and f:IsShown() then f.held = f:GetHeight() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if CC.boardFrame then CC.boardFrame.held = nil end
        CC:RefreshView("RefreshBoard")
    else
        OnReadyCheck(event, ...)
    end
end)

C_Timer.NewTicker(0.5, function()
    if CC.inEncounter then
        local pct = ReadBossPct()
        if pct then fight.pct = pct end
    end
    CC:RefreshView("RefreshBoard")
end)

-- The Looks changed (Settings > Display > Looks): the header bars and the new font's sizes.
CC:OnLookChanged(function() CC:RefreshView("RefreshBoard") end)
