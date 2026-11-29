-- Raid plan runtime (P12, "Boss timer rows"; the editor goes in Settings later).
-- A plan is rows of { timer = a boss-mod timer's text, or at = seconds into the
-- fight; player = Name-Realm; spellID }, kept in db.plans[name] = { rows, from, at,
-- boss, bossName, difficulty }. A plan with a boss (the encounter ID ENCOUNTER_START gives;
-- difficulty nil = any) is that boss's active plan in db.activePlans[CC:PlanKey(boss, difficulty)];
-- a plan with none is the one active plan of before (db.activePlan). CC:ActivePlanName picks
-- the plan for the boss being fought, or about to be (CC.encounterNow, CC.nextBoss).
-- The leader (or a raid assist) shares one with the group as the format 2 P kind
-- (docs/MESSAGE_FORMAT_2.md); a copy keeps a plan shared by its group's leader or
-- an assist and makes it the active one.
-- Also here: the boss times learned from the boss-mod bars of each pull (db.bossTimes).
-- In a fight, when a row's timer starts (BigWigs_StartBar, DBM_TimerStart) or its
-- time into the encounter comes near, the assigned player gets a prompt bar like
-- the boss mod's, counting down the last db.planLead seconds; CC:PlannedSpellLate
-- tells the main panel a planned spell that won't be back in time.
-- Also here: the pull countdowns the Lane view's next hit uses (the game's own,
-- BigWigs' and DBM's pull timers). Every boss-mod call is guarded: none of them
-- need be there, and on Retail a timer's text or length can be hidden (it is
-- then only ever read inside a pcall, and a hidden one matches nothing).

local L = CC.L

local PLAN_FORMAT = "1"
local CHUNK       = 200   -- bytes of plan data per P message
local MAX_PARTS   = 64
local MAX_ROWS    = 200
local BAR_W, BAR_H, MAX_BARS = 240, 20, 3

CC.planPending = CC.planPending or {}   -- [key] = { row, due, length, label, bar }

-------------------------------------------------------------------------------
-- The text a plan travels as: a version, then key=value pairs (";" between),
-- with ":" ";" "," "=" "%" "|" and line breaks escaped as %XX.
--   1;k=plan;n=<name>;b=<encounter>;d=<difficulty>;bn=<boss name>;r=t,<timer text>,<player>,<spellID>;r=a,<seconds>,<player>,<spellID>
-- (k=plan tells it from a rotation order, which also travels as P; b, d and bn only when the plan has
-- them, and a copy from before them skips keys it doesn't know.)
-------------------------------------------------------------------------------

local function Esc(s)
    return (tostring(s):gsub("[%%:;,=|\r\n]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function Unesc(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function CC:EncodePlan(name, plan)
    local parts = { PLAN_FORMAT, "k=plan", "n=" .. Esc(name) }
    if tonumber(plan.boss) then parts[#parts + 1] = string.format("b=%d", plan.boss) end
    if tonumber(plan.difficulty) then parts[#parts + 1] = string.format("d=%d", plan.difficulty) end
    if type(plan.bossName) == "string" and plan.bossName ~= "" then parts[#parts + 1] = "bn=" .. Esc(plan.bossName) end
    for _, row in ipairs(plan.rows or {}) do
        local trigger = row.timer and ("t," .. Esc(row.timer)) or string.format("a,%d", math.floor(row.at or 0))
        parts[#parts + 1] = string.format("r=%s,%s,%d", trigger, Esc(row.player or ""), row.spellID or 0)
    end
    return table.concat(parts, ";")
end

-- name, { rows } from the text, or nil when it isn't a plan of this format.
function CC:DecodePlan(data)
    if type(data) ~= "string" then return nil end
    local version, kind, name, rows = nil, nil, nil, {}
    local boss, difficulty, bossName
    for item in data:gmatch("[^;]+") do
        if not version then
            version = item
        else
            local key, value = item:match("^(%a+)=(.*)$")
            if key == "k" then
                kind = value
            elseif key == "n" then
                name = Unesc(value)
            elseif key == "b" then
                local n = tonumber(value)
                boss = n and n >= 1 and n <= 1e7 and n == math.floor(n) and n or nil
            elseif key == "d" then
                local n = tonumber(value)
                difficulty = n and n >= 0 and n <= 1000 and n == math.floor(n) and n or nil
            elseif key == "bn" then
                local text = Unesc(value)
                bossName = text ~= "" and #text <= 64 and text or nil
            elseif key == "r" and #rows < MAX_ROWS then
                local how, trigger, player, id = value:match("^([ta]),([^,]*),([^,]*),(%d+)$")
                player, id = player and Unesc(player), tonumber(id)
                if how and player ~= "" and #player <= 64 and id and id > 0 then
                    if how == "t" then
                        local text = Unesc(trigger)
                        if text ~= "" and #text <= 100 then rows[#rows + 1] = { timer = text, player = player, spellID = id } end
                    else
                        local at = tonumber(trigger)
                        if at and at >= 0 and at <= 3600 then rows[#rows + 1] = { at = at, player = player, spellID = id } end
                    end
                end
            end
        end
    end
    if version ~= PLAN_FORMAT or kind ~= "plan" or not name or name == "" or #name > 64 then return nil end
    return name, { rows = rows, boss = boss, difficulty = boss and difficulty or nil, bossName = boss and bossName or nil }
end

-------------------------------------------------------------------------------
-- The active plan, per boss
-------------------------------------------------------------------------------

-- A plain whole number, or nil (a hidden value fails the sum inside the pcall).
function CC:PlainID(v)
    local ok, n = pcall(function() return v + 0 end)
    if ok and type(n) == "number" and n == math.floor(n) and n >= 0 then return n end
    return nil
end

-- "2902:16", "2902:any", "none:any"
function CC:PlanKey(boss, difficulty)
    return tostring(boss or "none") .. ":" .. tostring(difficulty or "any")
end

-- The plan whose rows prompt: the active plan of this boss (its difficulty first, then any), else the
-- active plan with no boss. With no boss given: the boss being fought, else the one about to be pulled.
function CC:ActivePlanName(boss, difficulty)
    local db = self.db
    if not (db and type(db.plans) == "table") then return nil end
    if boss == nil then
        local e = self.encounterNow or self.nextBoss
        if e then boss, difficulty = e.id, e.difficulty end
    end
    local byBoss = type(db.activePlans) == "table" and db.activePlans or {}
    if boss ~= nil then
        local name = byBoss[self:PlanKey(boss, difficulty)] or byBoss[self:PlanKey(boss, nil)]
        if name and type(db.plans[name]) == "table" then return name end
    end
    local name = db.activePlan
    local plan = name and db.plans[name]
    if type(plan) == "table" and (plan.boss == nil or boss == nil or plan.boss == boss) then return name end
    return nil
end

-- Make a saved plan active: for its boss (and difficulty) when it has one, else as the one plan of before.
function CC:SetActivePlan(name)
    local plan = name and self.db.plans[name]
    if type(plan) ~= "table" then return false end
    if plan.boss then
        if type(self.db.activePlans) ~= "table" then self.db.activePlans = {} end
        self.db.activePlans[self:PlanKey(plan.boss, plan.difficulty)] = name
    else
        self.db.activePlan = name
    end
    return true
end

-- A plan being deleted or renamed stops being active anywhere.
function CC:ClearActivePlan(name)
    if self.db.activePlan == name then self.db.activePlan = false end
    for k, v in pairs(type(self.db.activePlans) == "table" and self.db.activePlans or {}) do
        if v == name then self.db.activePlans[k] = nil end
    end
end

-------------------------------------------------------------------------------
-- Boss times learned from the boss-mod bars (db.bossTimes; the learning itself hooks the bars)
-------------------------------------------------------------------------------

-- "Soul Tide (2)" -> "Soul Tide", 2; "Soul Tide" -> "Soul Tide", nil (a row on every cast).
function CC:SplitTimerText(text)
    if type(text) ~= "string" then return nil end
    local base, n = text:match("^%s*(.-)%s*%((%d+)%)%s*$")
    if base and base ~= "" then return base, tonumber(n) end
    local trimmed = text:match("^%s*(.-)%s*$")
    return trimmed ~= "" and trimmed or nil, nil
end

-- A boss's learned casts in fight order: { { text, n, t, label = "Soul Tide (2)" }, ... }; empty when none.
function CC:BossCastList(encounter, difficulty)
    local out, known = {}, self:BossTimes(encounter, difficulty)
    for text, a in pairs(known and known.abilities or {}) do
        for i, t in ipairs(a.at or {}) do
            out[#out + 1] = { text = text, n = i, t = t, label = string.format("%s (%d)", text, i) }
        end
    end
    table.sort(out, function(x, y) if x.t ~= y.t then return x.t < y.t end return x.text < y.text end)
    return out
end

-- When a plan row comes, in seconds from the pull: its own time, else its cast's learned time (a row on
-- every cast: the first), else nil (no pull has shown that timer yet).
function CC:PlanRowTime(row, encounter, difficulty)
    if type(row) ~= "table" then return nil end
    if row.at then return row.at end
    local text, n = self:SplitTimerText(row.timer)
    local known = text and self:BossTimes(encounter, difficulty)
    local a = known and known.abilities[text]
    return a and a.at[n or 1] or nil
end

local MAX_ABILITIES, MAX_CASTS = 40, 60

-- What has been learned of a boss: { pulls, abilities = { [text] = { at = { mean seconds of cast 1, 2, ... },
-- seen = { pulls each cast was seen } } } }, or nil.
-- With no difficulty (a plan for any difficulty, or the plan editor's picked instance): the times learned with
-- none, else the difficulty this boss is being fought (or about to be pulled) on, else the one with the most pulls.
function CC:BossTimes(encounter, difficulty)
    local byBoss = encounter and self.db and type(self.db.bossTimes) == "table" and self.db.bossTimes[encounter]
    if type(byBoss) ~= "table" then return nil end
    if difficulty ~= nil then return byBoss[difficulty] end
    if type(byBoss[0]) == "table" then return byBoss[0] end
    local e = self.encounterNow or self.nextBoss
    if e and e.id == encounter and e.difficulty and type(byBoss[e.difficulty]) == "table" then return byBoss[e.difficulty] end
    local best, most
    for d, known in pairs(byBoss) do
        local n = type(known) == "table" and tonumber(known.pulls) or 0
        if type(known) == "table" and (not most or n > most or (n == most and d < best)) then best, most = d, n end
    end
    return best ~= nil and byBoss[best] or nil
end

-- One pull's casts, { [ability text] = { seconds of cast 1, 2, ... } } from the pull, folded into what is
-- learned: each cast's time is the mean of the pulls it was seen on. Plain numbers only (callers read
-- the bars in a pcall); anything else is skipped.
function CC:LearnBossTimes(encounter, difficulty, casts)
    if not (self.db and type(encounter) == "number" and type(casts) == "table") then return end
    if type(self.db.bossTimes) ~= "table" then self.db.bossTimes = {} end
    local byBoss = self.db.bossTimes[encounter]
    if type(byBoss) ~= "table" then byBoss = {}; self.db.bossTimes[encounter] = byBoss end
    local d = difficulty or 0
    local known = byBoss[d]
    if type(known) ~= "table" then known = { pulls = 0, abilities = {} }; byBoss[d] = known end
    known.pulls = (known.pulls or 0) + 1
    local count = 0
    for _ in pairs(known.abilities) do count = count + 1 end
    for text, times in pairs(casts) do
        if type(text) == "string" and text ~= "" and #text <= 100 and type(times) == "table" then
            local a = known.abilities[text]
            if not a and count < MAX_ABILITIES then
                a = { at = {}, seen = {} }
                known.abilities[text] = a
                count = count + 1
            end
            for i, sec in ipairs(a and times or {}) do
                if i > MAX_CASTS then break end
                if type(sec) == "number" and sec == sec and sec >= 0 and sec <= 3600 then
                    local n = a.seen[i] or 0
                    a.at[i] = math.floor(((a.at[i] or sec) * n + sec) / (n + 1) * 10 + 0.5) / 10
                    a.seen[i] = n + 1
                end
            end
        end
    end
end

-- /cdc bosstimes: the learned casts of the boss about to be pulled, else the last one fought.
function CC:PrintBossTimes()
    local tag = "|cFF54a3ffCDC|r "
    local e = self.nextBoss
    if not e and self.lastPull and self.lastPull.encounter then
        e = { id = self.lastPull.encounter, difficulty = self.lastPull.difficulty }
    end
    if not (e and e.id) then print(tag .. L["No boss yet: pull one first."]); return end
    local known = self:BossTimes(e.id, e.difficulty)
    local list = self:BossCastList(e.id, e.difficulty)
    if not known or #list == 0 then print(tag .. L["No casts learned for that boss yet."]); return end
    print(tag .. string.format(L["Learned casts, from %d pulls:"], known.pulls or 0))
    for _, c in ipairs(list) do print(string.format("  %s  %s", self:LookClock(c.t), c.label)) end
end

-- The id a plan travels under: its name's letters, digits, "_" and "-" (32 at most).
local function PlanID(name)
    local id = tostring(name):gsub("[^%w_%-]", ""):sub(1, 32)
    return id ~= "" and id or "plan"
end

-------------------------------------------------------------------------------
-- Sharing
-------------------------------------------------------------------------------

-- The group's leader, or an assist in a raid.
local function Leads(unit)
    local ok, yes = pcall(function()
        return UnitIsGroupLeader(unit) or (IsInRaid() and UnitIsGroupAssistant(unit)) or false
    end)
    return ok and yes and true or false
end

function CC:CanSharePlan()
    return IsInGroup() and Leads("player")
end

-- The leader shares a saved plan with the group; it becomes their own active plan too.
function CC:SharePlan(name, delay)
    local plan = self.db.plans[name]
    if type(plan) ~= "table" then return false end
    if not self:CanSharePlan() then
        print("|cFF54a3ffCDC|r " .. L["Only the group's leader or a raid assist can share a plan."])
        return false
    end
    local data = self:EncodePlan(name, plan)
    local parts = math.ceil(#data / CHUNK)
    if parts > MAX_PARTS then
        print("|cFF54a3ffCDC|r " .. L["That plan is too long to share."])
        return false
    end
    local id = PlanID(name)
    for i = 1, parts do
        local text = string.format("P:2:%s:%d/%d:%s", id, i, parts, data:sub((i - 1) * CHUNK + 1, i * CHUNK))
        self:QueueSend(self.PREFIX, text, { kind = "plan", delay = delay, key = id .. ":" .. i })
    end
    self:SetActivePlan(name)
    return true
end

-- Our rotation orders and our own active plan again, for a joiner or a state request. Quiet:
-- only the group's leader or a raid assist speaks, and only for orders and a plan that are ours.
function CC:SendSharedOrders(delay)
    if not self:GroupChannel() then return end
    local me = self:FullName("player")
    if self:CanShareRotation(me) then
        for spellID in pairs(self.db.rotations or {}) do
            if self.rotations[spellID] then self:SendRotation(spellID, delay) end
        end
    end
    local name = self:ActivePlanName()
    local plan = name and self.db.plans and self.db.plans[name]
    if type(plan) == "table" and not plan.from and self:CanSharePlan() then
        self:SharePlan(name, delay)
    end
end

-- Plans the sync lane has put together (CC.payloads.P, Comms.lua): one from our
-- group's leader or an assist is kept and becomes the active plan. Each is taken once.
local taken = {}   -- sender \t id -> the arrival time we took
function CC:TakeSharedPlans()
    local byOwner = self.payloads and self.payloads.P
    if not byOwner then return end
    for owner, byId in pairs(byOwner) do
        for id, payload in pairs(byId) do
            local key = owner .. "\t" .. id
            if taken[key] ~= payload.at then
                taken[key] = payload.at
                local unit = self:UnitTokenFor(owner)
                local name, plan = self:DecodePlan(payload.data)
                local have = name and self.db.plans[name]
                if name and plan and unit and Leads(unit) and have and have.from == owner
                    and self:EncodePlan(name, have) == payload.data then
                    -- the same plan sent again (a joiner asked): nothing new to say
                    self:SetActivePlan(name)
                elseif name and plan and unit and Leads(unit) then
                    plan.from, plan.at = owner, time()
                    self.db.plans[name] = plan
                    self:SetActivePlan(name)
                    print(string.format("|cFF54a3ffCDC|r " .. L["%s shared the raid plan \"%s\" (%d rows)."],
                        self:ShortName(owner), name, #plan.rows))
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Rows coming up in a fight
-------------------------------------------------------------------------------

local function ActiveRows()
    local active = CC:ActivePlanName()
    local plan = active and CC.db.plans[active]
    return type(plan) == "table" and plan.rows or {}
end

local function Norm(s)
    return (s:lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

-- "Big Wave" matches the bar "Big Wave (3)"; "Big Wave (3)" only that bar.
local function TimerMatches(rowText, barText)
    local a, b = Norm(rowText), Norm(barText)
    return a == b or (b:gsub("%s*%(%d+%)$", "")) == a
end

local function SamePlayer(planned, name)
    if type(planned) ~= "string" or type(name) ~= "string" then return false end
    if planned == name then return true end
    return not planned:find("-", 1, true) and CC:ShortName(name) == planned
end

CC.bossBars = CC.bossBars or {}         -- [bar text] = { due = GetTime() when it ends, bar = its id, spellID = the mod's, when plain }
CC.castsThisPull = CC.castsThisPull or {} -- [ability] = { seconds from the pull, ... }
CC.castBars = CC.castBars or {}           -- [bar id] = { ability, t, due }: the cast each live bar noted (a bar stopped early takes it back)
CC.hiddenBars = CC.hiddenBars or 0       -- bars skipped for a hidden text or time, counted from login

-- A boss-mod bar started: a pull timer sets the next hit; a row hung on this
-- timer is coming up. Every read of the bar is in the pcall (it can be hidden). spellID: the boss mod's spell
-- ID for the bar (DBM's), kept only when it is a plain number (Boss.lua matches a cast by it first).
function CC:OnBossBar(source, key, text, duration, barType, spellID)
    local ok, isPull, length, matched, bar, ability, plainText = pcall(function()
        if not (duration > 0) then return nil end
        local pull = (key == "pull") or (barType == "pull") or (type(text) == "string" and Norm(text):match("^pull") ~= nil)
        pull = pull and true or false
        local rows, base, plain = {}, nil, nil
        if not pull and type(text) ~= "string" then error("bar text unreadable") end
        if not pull then
            for i, row in ipairs(ActiveRows()) do
                if row.timer and TimerMatches(row.timer, text) then rows[#rows + 1] = i end
            end
            base = self:SplitTimerText(text)
            plain = text .. ""
        end
        return pull, duration + 0, rows, source .. "\t" .. tostring(key), base, plain
    end)
    if not ok then
        -- a hidden text or duration: skipped, and counted for a later report
        if self.encounterNow then self.hiddenBars = (self.hiddenBars or 0) + 1 end
        return
    end
    if isPull == nil then return end
    if isPull then
        self:OnPullTimer(length)
        self.pullBar = bar
        return
    end
    local now, rows = GetTime(), ActiveRows()
    for _, i in ipairs(matched or {}) do
        local row = rows[i]
        self.planPending["t" .. i] = { row = row, due = now + length, length = length, label = row.timer, bar = bar }
    end
    -- the live bars (the boss part reads them), and this pull's casts for learning; plain numbers only
    if plainText then self.bossBars[plainText] = { due = now + length, bar = bar, spellID = self:PlainID(spellID) } end
    if ability and self.encounterNow and self.encounterStart then
        -- the same bar starting again before its cast came is the mod correcting it: its old time goes
        local prev = bar and self.castBars[bar]
        if prev and now < prev.due - 2 then self:ForgetBarCast(prev) end
        local list = self.castsThisPull[ability]
        if not list then list = {}; self.castsThisPull[ability] = list end
        local t = now + length - self.encounterStart
        if bar then self.castBars[bar] = { ability = ability, t = t, due = now + length } end
        -- the same ability's bar restarting within 2 s of a noted cast is that cast
        for i, noted in ipairs(list) do
            if math.abs(noted - t) <= 2 then list[i] = t; return end
        end
        list[#list + 1] = t
    end
end

-- A noted cast that won't come (its bar stopped or was corrected before it ran out) leaves this pull's casts.
function CC:ForgetBarCast(c)
    local list = c and self.castsThisPull[c.ability]
    for i, noted in ipairs(list or {}) do
        if noted == c.t then
            table.remove(list, i)
            if #list == 0 then self.castsThisPull[c.ability] = nil end
            return
        end
    end
end

-- A boss-mod bar stopped (BigWigs names it by its text, DBM by its id); key nil: all of that
-- mod's. A hidden name matches nothing (the whole match is in the pcall).
function CC:OnBossBarStop(source, key)
    local ok, pullStopped = pcall(function()
        local bar = key ~= nil and (source .. "\t" .. tostring(key)) or false
        local mine = source .. "\t"
        local function hit(b) return (bar and b == bar) or (not bar and b:sub(1, #mine) == mine) end
        for k, p in pairs(self.planPending) do
            if p.bar and hit(p.bar) then self.planPending[k] = nil end
        end
        for k, b in pairs(self.bossBars) do
            if hit(b.bar) then self.bossBars[k] = nil end
        end
        -- a bar stopped before it ran out: the cast it promised didn't happen (a phase change, a wipe)
        local now = GetTime()
        for b, c in pairs(self.castBars) do
            if hit(b) then
                if now < c.due - 2 then self:ForgetBarCast(c) end
                self.castBars[b] = nil
            end
        end
        return self.pullBar ~= nil and hit(self.pullBar) and true or false
    end)
    if ok and pullStopped then self:OnPullCancel() end
end

-- The rows at a time into the fight, counted from `start` (the pull, or the encounter's start).
local function ArmTimeRows(start)
    for k, p in pairs(CC.planPending) do
        if not p.bar then CC.planPending[k] = nil end
    end
    for i, row in ipairs(ActiveRows()) do
        if row.at then
            CC.planPending["a" .. i] = { row = row, due = start + row.at, length = math.max(row.at, 1),
                label = CC:LookClock(row.at) }
        end
    end
end

-- A pull countdown (the game's, BigWigs' or DBM's): the next hit is the pull.
function CC:OnPullTimer(seconds)
    local ok, plain = pcall(function() return seconds > 0 and seconds + 0 or nil end)
    if not ok or not plain then return end
    self.pullBar = nil
    self:SetNextHit(plain, "pull")
    ArmTimeRows(GetTime() + plain)
end

function CC:OnPullCancel()
    self.pullBar = nil
    self:ClearPullHit()
    if not self.inEncounter then
        for k, p in pairs(self.planPending) do
            if not p.bar then self.planPending[k] = nil end
        end
    end
end

function CC:OnPlanEncounter(started)
    if started then
        ArmTimeRows(GetTime())
    else
        wipe(self.planPending)
    end
end

-- Is a planned use of this spell coming up that it won't be back for? Returns
-- late (true / false) and the seconds to that use. For the main panel (UI.lua).
function CC:PlannedSpellLate(owner, spellID)
    local now, base = GetTime(), self:BaseSpellID(spellID)
    local soonest
    for _, p in pairs(self.planPending) do
        local row = p.row
        if p.due > now and self:BaseSpellID(row.spellID) == base and SamePlayer(row.player, owner) then
            if not soonest or p.due < soonest.due then soonest = p end
        end
    end
    if not soonest then return false end
    local remaining
    if owner == self:FullName("player") then remaining = self:GetLocalReadiness(base) end
    if remaining == nil then remaining = self:GetRemaining(owner, base) or 0 end
    return remaining > soonest.due - now, soonest.due - now
end

-------------------------------------------------------------------------------
-- The prompt bar: the assigned player's own rows, the last planLead seconds
-------------------------------------------------------------------------------

local function NewBar(holder, i)
    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetSize(BAR_W, BAR_H)
    bar:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (BAR_H + 4))
    CC:RegisterBar(bar)   -- the Looks' bar texture (the fill's color is set again on every refresh)
    bar:SetStatusBarColor(0.24, 0.44, 0.82)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0, 0, 0, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.2, 0.2, 0.25, 0.9)
    local icon = bar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(BAR_H, BAR_H)
    icon:SetPoint("RIGHT", bar, "LEFT", -2, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local left = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    left:SetPoint("LEFT", bar, "LEFT", 5, 0)
    left:SetPoint("RIGHT", bar, "RIGHT", -40, 0)
    left:SetJustifyH("LEFT")
    left:SetWordWrap(false)
    local right = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    right:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
    bar.icon, bar.left, bar.right = icon, left, right
    bar:EnableMouse(true)
    bar:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" and not CC.db.laneLocked then holder:StartMoving() end
    end)
    bar:SetScript("OnMouseUp", function()
        holder:StopMovingOrSizing()
        local x, y = holder:GetCenter()
        local ux, uy = UIParent:GetCenter()
        if x and y and ux and uy then CC.db.planBarX, CC.db.planBarY = x - ux, y - uy end
    end)
    bar:Hide()
    return bar
end

function CC:BuildPlanBar()
    local db = self.db
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(BAR_W, BAR_H)
    holder:SetPoint("CENTER", UIParent, "CENTER", db.planBarX or 0, db.planBarY or 160)
    holder:SetFrameStrata("HIGH")
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    self.planHolder = holder
    self.planBars = {}
    for i = 1, MAX_BARS do self.planBars[i] = NewBar(holder, i) end
end

-- The prompts showing now: our own rows within planLead seconds of their use, soonest first.
function CC:PlanPrompts()
    local now, me = GetTime(), self:FullName("player")
    local lead = tonumber(self.db.planLead) or 5
    local list = {}
    for _, p in pairs(self.planPending) do
        local left = p.due - now
        if left > 0 and left <= lead and SamePlayer(p.row.player, me) then list[#list + 1] = p end
    end
    table.sort(list, function(a, b) return a.due < b.due end)
    return list
end

function CC:RefreshPlanBars()
    if not self.planBars then return end
    local now = GetTime()
    local list = self:PlanPrompts()
    for i, bar in ipairs(self.planBars) do
        local p = list[i]
        if p then
            local data = CC.SpellData[p.row.spellID]
            local left = p.due - now
            bar.icon:SetTexture(data and data.icon or 134400)
            bar.left:SetText(string.format("%s: %s", data and data.name or string.format(L["Spell %d"], p.row.spellID), p.label))
            bar.right:SetText(self:LookClock(math.ceil(left)))
            bar:SetStatusBarColor(0.24, 0.44, 0.82)   -- a texture change can drop the fill's color
            bar:SetMinMaxValues(0, p.length)
            bar:SetValue(math.min(left, p.length))
            bar:Show()
        else
            bar:Hide()
        end
    end
    self.planBarsShown = #list > 0
end

-- 10 times a second: forget the rows whose time has come, show the prompts, and
-- (once a second) take any plan the group's leader shared.
local lastTake = 0
function CC:PlanTick()
    local now = GetTime()
    for k, p in pairs(self.planPending) do
        if p.due <= now then self.planPending[k] = nil end
    end
    if now - lastTake >= 1 then
        lastTake = now
        self:TakeSharedPlans()
    end
    if next(self.planPending) or self.planBarsShown then self:RefreshPlanBars() end
end

-------------------------------------------------------------------------------
-- Hooks: encounters, the game's countdown, BigWigs and DBM (each only if there)
-------------------------------------------------------------------------------

local hooks = CreateFrame("Frame")
CC.planHooks = hooks

function CC:HookBossMods()
    if self.bossModsHooked then return end
    self.bossModsHooked = true
    local bw = _G["BigWigsLoader"]
    if type(bw) == "table" and type(bw.RegisterMessage) == "function" then
        -- BigWigsLoader.RegisterMessage(owner, message, func): func(message, ...)
        -- BigWigs_StartBar: module, key, text, duration, icon; its StopBar names a bar by text
        pcall(bw.RegisterMessage, hooks, "BigWigs_StartBar", function(_, _, _, text, duration)
            CC:OnBossBar("bw", text, text, duration, nil)
        end)
        pcall(bw.RegisterMessage, hooks, "BigWigs_StopBar", function(_, _, text) CC:OnBossBarStop("bw", text) end)
        pcall(bw.RegisterMessage, hooks, "BigWigs_StopBars", function() CC:OnBossBarStop("bw", nil) end)
        pcall(bw.RegisterMessage, hooks, "BigWigs_OnBossDisable", function() CC:OnBossBarStop("bw", nil) end)
        pcall(bw.RegisterMessage, hooks, "BigWigs_StartPull", function(_, _, seconds) CC:OnPullTimer(seconds) end)
        pcall(bw.RegisterMessage, hooks, "BigWigs_StopPull", function() CC:OnPullCancel() end)
    end
    local dbm = _G["DBM"]
    if type(dbm) == "table" and type(dbm.RegisterCallback) == "function" then
        -- DBM:RegisterCallback(event, func): func(event, id, text, duration, icon, barType, spellId, ...)
        pcall(dbm.RegisterCallback, dbm, "DBM_TimerStart", function(_, id, text, duration, _, barType, spellId)
            CC:OnBossBar("dbm", id, text, duration, barType, spellId)
        end)
        pcall(dbm.RegisterCallback, dbm, "DBM_TimerStop", function(_, id) CC:OnBossBarStop("dbm", id) end)
    end
end

-- The fight clock started or stopped (CC.encounterStart): the fight timelines and the CDTL3 marks look again
-- (Timeline.lua, Bridge.lua).
function CC:OnFightClock()
    self:RefreshView("RefreshTimelines")
    self:RefreshView("BridgeCheckMarks")
end

hooks:RegisterEvent("PLAYER_LOGIN")
hooks:RegisterEvent("ENCOUNTER_START")
hooks:RegisterEvent("ENCOUNTER_END")
hooks:RegisterEvent("START_PLAYER_COUNTDOWN")
hooks:RegisterEvent("CANCEL_PLAYER_COUNTDOWN")
hooks:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        -- every addon that loads at login is in by now
        CC:HookBossMods()
        C_Timer.NewTicker(0.1, function() CC:RefreshView("PlanTick") end)
    elseif event == "ENCOUNTER_START" then
        -- encounterID, encounterName, difficultyID, groupSize: the boss whose active plan prompts
        local encounter, _, difficulty = ...
        encounter, difficulty = CC:PlainID(encounter), CC:PlainID(difficulty)
        CC.encounterNow = encounter and { id = encounter, difficulty = difficulty } or nil
        CC.encounterStart = GetTime()
        CC.castsThisPull = {}
        CC.castBars = {}
        CC:OnPlanEncounter(true)
        CC:OnFightClock()
    elseif event == "ENCOUNTER_END" then
        -- a pull of 15 s or more is learned from; a short one (a reset, a bug) says nothing
        local was, started = CC.encounterNow, CC.encounterStart
        if was and started and GetTime() - started >= 15 then
            for _, list in pairs(CC.castsThisPull) do table.sort(list) end
            CC:LearnBossTimes(was.id, was.difficulty, CC.castsThisPull)
        end
        CC.castsThisPull = {}
        CC.castBars = {}
        CC.bossBars = {}
        CC.encounterStart = nil
        CC.encounterNow = nil
        CC:OnPlanEncounter(false)
        CC:OnFightClock()
    elseif event == "START_PLAYER_COUNTDOWN" then
        -- initiatedBy, timeRemaining, totalTime, ...
        local _, timeRemaining = ...
        CC:OnPullTimer(timeRemaining)
    elseif event == "CANCEL_PLAYER_COUNTDOWN" then
        CC:OnPullCancel()
    end
end)
