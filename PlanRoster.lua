-- Roster changes against the active plan (raid lead lane F; the planner pick "tell me before the pull, with an
-- auto swap option, which then notifies the new person in the plan").
--   Before the pull: a row in the command board's pull checklist (CC.CHECK_ROWS, Board.lua): "N plan calls have
--     nobody" with Fix for whoever can share plans, "Every plan call has someone" when none, nothing without a plan.
--   The swap: PlanSuggest.lua's CC:RematchPlan gives each call whose player isn't in the group the best spell of the
--     same kind from someone who is. The new rows are saved into the plan with a mark per swapped row,
--     plan.swapped[i] = { old = the row as planned, new = the row swapped in, undone = true when put back }, which
--     the plan editor shows gold with Undo (Swap puts it back again). Calls nobody here can take stay as they are.
--     A leader or assist posts the changed plan the way the board's Post does.
--   Auto swap (db.planAutoSwap, off by default): for the group's leader or an assist, a roster change swaps the
--     active plan's calls by itself, a few seconds after the roster settles, out of combat and outside an
--     encounter only (queued for after), and only for a plan of our own (not one another lead shared). A call the
--     leader put back with Undo stays put back.
--   The swapped-in player is told once per swap, one message each listing their calls: the format 2 A kind
--     (docs/MESSAGE_FORMAT_2.md) where they run this version of CDC or newer, else a whisper (to the full name as
--     the roster has it; on WoW: Forever the "Name Surname" CC:WhisperName gives). Nothing goes out in combat or an
--     encounter (it waits), and Undo tells nobody.

local L = CC.L

local SWAP_WAIT   = 5    -- seconds after the last roster change before an auto swap
local SETTLE      = 12   -- seconds after joining a group (or a login) before the first one: hellos come in first
local AFTER_FIGHT = 1    -- seconds after combat or an encounter ends before what waited goes
local MAX_TEXT    = 240  -- a whisper's or an addon message's length we stay under (the game's limit is 255)

local PRINT = "|cFF54a3ffCDC|r "

local function CopyRow(r)
    return { timer = r.timer, at = r.at, player = r.player, spellID = r.spellID }
end

local function SameRow(a, b)
    return type(a) == "table" and type(b) == "table" and a.player == b.player and a.spellID == b.spellID
        and a.timer == b.timer and a.at == b.at
end

local function SpellName(id)
    local d = CC.SpellData[CC:BaseSpellID(id) or id]
    return d and d.name or string.format(L["Spell %d"], id or 0)
end

-- In combat or a boss fight: nothing is swapped or sent then.
local function Busy()
    return (InCombatLockdown() or CC.inCombat or CC.inEncounter) and true or false
end

-- The group now, from the roster scan: a set of full and short names, and the full names.
local function GroupNow()
    local set, list = {}, {}
    for name in pairs(CC.roster or {}) do
        set[name] = true
        set[CC:ShortName(name)] = true
        list[#list + 1] = name
    end
    table.sort(list)
    return set, list
end

-- The same test RematchPlan uses: the name as written, or its short form.
local function Here(set, player)
    return type(player) == "string" and (set[player] or set[CC:ShortName(player)]) and true or false
end

-- The group's leader, or an assist in a raid.
local function Leads(unit)
    if not unit then return false end
    local ok, yes = pcall(function()
        return UnitIsGroupLeader(unit) or (IsInRaid() and UnitIsGroupAssistant(unit)) or false
    end)
    return ok and yes and true or false
end

local function ActivePlan()
    local name = CC:ActivePlanName()
    local plan = name and CC.db.plans[name]
    if type(plan) ~= "table" then return nil end
    return name, plan
end

-------------------------------------------------------------------------------
-- The count, and the checklist row
-------------------------------------------------------------------------------

-- How many of a plan's calls have a player who isn't in the group now, and its number of calls.
function CC:PlanCallsWithNobody(name)
    local plan = name and self.db and self.db.plans and self.db.plans[name]
    if type(plan) ~= "table" or type(plan.rows) ~= "table" then return 0, 0 end
    local set = GroupNow()
    local n = 0
    for _, r in ipairs(plan.rows) do
        if not Here(set, r.player) then n = n + 1 end
    end
    return n, #plan.rows
end

-- The board draws a row per refresh: the tables are made once and filled in.
local fixButton = { label = L["Fix"], onClick = function() CC:FixPlanRoster() end }
local checkRow = { ok = true, text = "", button = nil }

local function CheckRow()
    if not IsInGroup() then return nil end
    local name = ActivePlan()
    if not name then return nil end
    local n, total = CC:PlanCallsWithNobody(name)
    if total == 0 then return nil end
    if n == 0 then
        checkRow.ok, checkRow.text, checkRow.button = true, L["Every plan call has someone"], nil
    else
        checkRow.ok = false
        checkRow.text = string.format(n == 1 and L["%d plan call has nobody"] or L["%d plan calls have nobody"], n)
        checkRow.button = CC:CanSharePlan() and fixButton or nil
    end
    return checkRow
end

CC.CHECK_ROWS = CC.CHECK_ROWS or {}
CC.CHECK_ROWS[#CC.CHECK_ROWS + 1] = CheckRow

-------------------------------------------------------------------------------
-- Swap marks (plan.swapped), read by the plan editor
-------------------------------------------------------------------------------

-- A mark that still fits its row: the swapped-in row is there, or (undone) the planned one is back.
local function MarkFits(mark, row)
    if type(mark) ~= "table" or type(mark.old) ~= "table" or type(mark.new) ~= "table" or not row then return false end
    if mark.undone then return SameRow(row, mark.old) end
    return SameRow(row, mark.new)
end

-- A saved plan's swap marks for the editor: { [row] = the row as planned } for every swapped row, and
-- { [row] = the row swapped in } for the ones put back with Undo (so Swap can do it again).
function CC:RosterSwapMarks(name)
    local swaps, undone = {}, {}
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" or type(plan.swapped) ~= "table" then return swaps, undone end
    for i, mark in pairs(plan.swapped) do
        if MarkFits(mark, plan.rows and plan.rows[i]) then
            swaps[i] = CopyRow(mark.old)
            if mark.undone then undone[i] = CopyRow(mark.new) end
        end
    end
    return swaps, undone
end

-- The editor saved the plan: its marks go with it (rows as the editor has them; undone: the rows put back).
function CC:KeepRosterSwapMarks(name, swaps, undone)
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" then return end
    local marks = {}
    for i, old in pairs(swaps or {}) do
        local row = plan.rows and plan.rows[i]
        if row and type(old) == "table" then
            local new = undone and undone[i]
            marks[i] = { old = CopyRow(old), new = CopyRow(new or row), undone = new and true or nil }
        end
    end
    plan.swapped = next(marks) and marks or nil
end

-------------------------------------------------------------------------------
-- Telling the swapped-in players
-------------------------------------------------------------------------------

-- %XX for the characters the A kind uses between its fields.
local function Esc(s)
    return (tostring(s):gsub("[%%:;,|\r\n]", function(c) return string.format("%%%02X", c:byte()) end))
end
local function Unesc(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- "Tranquility at 1:30", "Revival on Soul Tide (2)"
local function CallText(spellID, timer, at)
    if timer then return string.format(L["%s on %s"], SpellName(spellID), timer) end
    return string.format(L["%s at %s"], SpellName(spellID), CC:LookClock(at or 0))
end

-- Calls joined with ", " while the whole fits in `room`; then "and N more".
local function JoinCalls(texts, room)
    local out, used = {}, 0
    for i, t in ipairs(texts) do
        local add = #t + (i > 1 and 2 or 0)
        if used + add > room and i > 1 then
            return string.format(L["%s and %d more"], table.concat(out, ", "), #texts - i + 1)
        end
        out[#out + 1] = t
        used = used + add
    end
    return table.concat(out, ", ")
end

-- A copy that reads the A kind: a format 2 hello at this version or newer.
local function ReadsNotices(name)
    local peer = CC.peers and CC.peers[name]
    return type(peer) == "table" and (tonumber(peer.proto) or 0) >= 2 and peer.version ~= nil
        and not CC:IsOlderVersion(peer.version)
end

-- A:2:<target Name-Realm>:<boss name>:<spellID>,t,<timer text>;<spellID>,a,<seconds>;...[;+N]
local function NoticeMessage(target, bossName, rows)
    local head = "A:2:" .. Esc(target) .. ":" .. Esc(bossName or "") .. ":"
    local items = {}
    local used = #head
    for i, r in ipairs(rows) do
        local item = r.timer and string.format("%d,t,%s", r.spellID or 0, Esc(r.timer))
            or string.format("%d,a,%d", r.spellID or 0, math.floor(r.at or 0))
        if used + #item + 1 > MAX_TEXT - 6 then
            items[#items + 1] = "+" .. (#rows - i + 1)
            break
        end
        items[#items + 1] = item
        used = used + #item + 1
    end
    return head .. table.concat(items, ";")
end

local function WhisperText(bossName, rows)
    local texts = {}
    for i, r in ipairs(rows) do texts[i] = CallText(r.spellID, r.timer, r.at) end
    local pattern = bossName and L["[CDC] Raid plan for %s: you now have %s."] or L["[CDC] Raid plan: you now have %s."]
    local room = MAX_TEXT - #pattern - #(bossName or "")
    local calls = JoinCalls(texts, room)
    return bossName and string.format(pattern, bossName, calls) or string.format(pattern, calls)
end

-- Every client has C_ChatInfo.SendChatMessage; the bare global is a deprecation fallback.
local function Whisper(text, target)
    ---@diagnostic disable-next-line: deprecated
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    return pcall(send, text, "WHISPER", nil, target)
end

CC.planNotices = CC.planNotices or {}   -- waiting for the end of combat or the encounter: { target, boss, rows }

-- Send what waited, now that nothing is in the way; a player who has left the group is skipped.
function CC:SendPlanNotices()
    if Busy() or #self.planNotices == 0 then return end
    local list = self.planNotices
    self.planNotices = {}
    local set = GroupNow()
    for _, n in ipairs(list) do
        if set[n.target] then
            if ReadsNotices(n.target) then
                self:QueueSend(self.PREFIX, NoticeMessage(n.target, n.boss, n.rows), { kind = "notice" })
            else
                Whisper(WhisperText(n.boss, n.rows), self:WhisperName(n.target))
            end
        end
    end
end

-- One notice per player who gained calls in this swap: { [player] = { rows } }.
local function Notify(gained, bossName)
    local me = CC:FullName("player")
    local names = {}
    for player in pairs(gained) do
        if player ~= me then names[#names + 1] = player end
    end
    table.sort(names)
    for _, player in ipairs(names) do
        CC.planNotices[#CC.planNotices + 1] = { target = player, boss = bossName, rows = gained[player] }
    end
    CC:SendPlanNotices()
end

-- The A kind heard (Comms.lua): shown only on the named player's own copy, and only from the group's leader or
-- an assist (the rule shared plans follow).
function CC:OnPlanNotice(owner, body)
    if type(body) ~= "string" then return end
    local target, bossField, list = strsplit(":", body, 3)
    if not (target and list) or Unesc(target) ~= self:FullName("player") then return end
    if not Leads(self:UnitTokenFor(owner)) then return end
    local boss = bossField and bossField ~= "" and Unesc(bossField) or nil
    if boss and #boss > 64 then boss = nil end
    local texts, more, first = {}, 0, nil
    for item in list:gmatch("[^;]+") do
        local id, how, value = item:match("^(%d+),([ta]),(.*)$")
        id = tonumber(id)
        if id and how == "t" then
            local timer = Unesc(value)
            if timer ~= "" and #timer <= 100 then texts[#texts + 1] = CallText(id, timer, nil); first = first or id end
        elseif id and how == "a" and tonumber(value) then
            texts[#texts + 1] = CallText(id, nil, tonumber(value))
            first = first or id
        elseif item:match("^%+%d+$") then
            more = tonumber(item:sub(2)) or 0
        end
        if #texts >= 20 then break end
    end
    if #texts == 0 then return end
    local calls = table.concat(texts, ", ")
    if more > 0 then calls = string.format(L["%s and %d more"], calls, more) end
    local who = self:ShortName(owner)
    if boss then
        print(PRINT .. string.format(L["%s put you in the raid plan for %s: %s."], who, boss, calls))
    else
        print(PRINT .. string.format(L["%s put you in the raid plan: %s."], who, calls))
    end
    self:PlayAlertSound(true)
    local me = self:FullName("player")
    if first and me and CC.SpellData[CC:BaseSpellID(first) or first] then
        self:ShowMidscreenAlert(me, CC:BaseSpellID(first) or first)
    end
end

-------------------------------------------------------------------------------
-- The swap
-------------------------------------------------------------------------------

-- Swap the named plan's calls whose player isn't in the group. opts.auto: a call put back with Undo stays put
-- back. Saves the rows and their marks, posts the plan where we may, and tells each new player once.
-- Returns the calls swapped and the calls nobody here can take.
function CC:SwapPlanRoster(name, opts)
    opts = opts or {}
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" or type(plan.rows) ~= "table" then return 0, 0 end
    local _, present = GroupNow()
    local fixed, swaps, missing = self:RematchPlan(plan, present)
    local marks = type(plan.swapped) == "table" and plan.swapped or {}
    local gained, nSwap, nMiss = {}, 0, 0
    for i in pairs(missing) do
        if not (opts.auto and marks[i] and marks[i].undone and MarkFits(marks[i], plan.rows[i])) then nMiss = nMiss + 1 end
    end
    local order = {}
    for i in pairs(swaps) do order[#order + 1] = i end
    table.sort(order)
    for _, i in ipairs(order) do
        local prev = marks[i]
        local fits = MarkFits(prev, plan.rows[i])
        if not (opts.auto and fits and prev.undone) then
            local new = CopyRow(fixed.rows[i])
            -- a call swapped before keeps who it was planned for
            local old = fits and CopyRow(prev.old) or CopyRow(swaps[i])
            plan.rows[i] = new
            marks[i] = { old = old, new = CopyRow(new) }
            nSwap = nSwap + 1
            gained[new.player] = gained[new.player] or {}
            table.insert(gained[new.player], CopyRow(new))
        end
    end
    for i, mark in pairs(marks) do
        if not MarkFits(mark, plan.rows[i]) then marks[i] = nil end
    end
    plan.swapped = next(marks) and marks or nil
    if nSwap == 0 then return 0, nMiss end

    local said = string.format(nSwap == 1 and L["Swapped %d plan call: its player isn't in the group."]
        or L["Swapped %d plan calls: their players aren't in the group."], nSwap)
    if nMiss > 0 then
        said = said .. " " .. string.format(nMiss == 1 and L["%d call has nobody back in time."]
            or L["%d calls have nobody back in time."], nMiss)
    end
    print(PRINT .. said)

    if self:CanSharePlan() then
        plan.from = nil   -- ours now: we changed it and the group gets it from us
        if self.BoardPostPlan then self:BoardPostPlan(name) else self:SharePlan(name) end
    end
    Notify(gained, plan.bossName)

    -- the editor open on this plan shows the swap (it reads the saved plan again)
    local ed = self.planEditor
    if ed and ed.name == name and ed.OpenPlan and ed:IsShown() then ed:OpenPlan(name) end
    if self.RefreshBoard then self:RefreshBoard() end
    return nSwap, nMiss
end

-- The checklist's Fix: swap the active plan's calls now (the notices wait for the end of a fight).
function CC:FixPlanRoster()
    if not self:CanSharePlan() then return 0, 0 end
    local name = ActivePlan()
    if not name then return 0, 0 end
    local n, m = self:SwapPlanRoster(name)
    if n == 0 and m > 0 then
        print(PRINT .. string.format(m == 1 and L["%d call has nobody back in time."]
            or L["%d calls have nobody back in time."], m))
    end
    return n, m
end

-------------------------------------------------------------------------------
-- Auto swap on a roster change
-------------------------------------------------------------------------------

function CC:AutoSwapOn() return self.db ~= nil and self.db.planAutoSwap == true end

local autoToken = 0          -- the latest scheduled try; an older one does nothing
local autoQueued = false     -- a try met combat or an encounter: it runs after
local groupSince = nil       -- GetTime() we were first seen in this group

local function RosterComplete()
    local n = 0
    for _ in pairs(CC.roster or {}) do n = n + 1 end
    return n >= (GetNumGroupMembers() or 0)
end

local function ScheduleAutoSwap(wait)
    autoToken = autoToken + 1
    local token = autoToken
    C_Timer.After(wait, function()
        if token == autoToken then CC:TryAutoSwap() end
    end)
end

function CC:TryAutoSwap()
    autoQueued = false
    if not (self:AutoSwapOn() and IsInGroup() and self:CanSharePlan()) then return end
    if Busy() then
        autoQueued = true
        return
    end
    if not RosterComplete() then
        ScheduleAutoSwap(SWAP_WAIT)   -- the game is still filling in the roster
        return
    end
    local name, plan = ActivePlan()
    if not (name and plan) or plan.from then return end   -- another lead's plan is theirs to swap
    if self:PlanCallsWithNobody(name) == 0 then return end
    self:SwapPlanRoster(name, { auto = true })
end

-- After every roster scan (Roster.lua): an auto swap a few seconds after the roster settles.
hooksecurefunc(CC, "ScanRoster", function()
    if not IsInGroup() then
        groupSince = nil
        return
    end
    local now = GetTime()
    groupSince = groupSince or now
    if not CC:AutoSwapOn() then return end
    ScheduleAutoSwap(math.max(SWAP_WAIT, groupSince + SETTLE - now))
end)

-- The end of combat or an encounter: a queued auto swap and waiting notices go (a moment later, so the
-- addon's own combat and encounter flags have caught up).
local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
waiter:RegisterEvent("ENCOUNTER_END")
waiter:SetScript("OnEvent", function()
    C_Timer.After(AFTER_FIGHT, function()
        if Busy() then return end
        if autoQueued then CC:TryAutoSwap() end
        CC:SendPlanNotices()
    end)
end)
