-- The plan editor's engine: pure functions over a plan, a boss's casts and the group's raid cooldowns (no
-- frames; PlanEditor.lua draws them). A plan is { rows = { { timer | at, player, spellID } }, boss, difficulty,
-- bossName } as Plan.lua keeps it.
--   Slots: the rows to show, one per learned boss cast ("Soul Tide (2)"), or the boss's abilities from the
--     Adventure Guide (Boss.lua's CC:BossAbilities, when there) while nothing is learned; the pull first where
--     this client has a lust. A slot's kind picks the spells that fit it: a Tank-marked cast takes an external,
--     a Healer-marked or unmarked one a raid cooldown, the pull a lust.
--   Suggestions rank the group's spells of that kind: back in time first (no other use of the same spell by
--     the same player within its cooldown), then the fewest uses, then on a Deadly cast the bigger spell.
--     "Bigger" is the longer cooldown: the spell data carries no heal size, and a spell's own cooldown is the
--     one measure of its weight it does carry (Retail: Ancestral Protection, Darkness and Fury come before
--     the 180 s ones, Zephyr last).
--   Fill it for me, Take turns, From your best pull, Last week's plan fixed for tonight (RematchPlan), and
--   Angry Assignments / MRT notes read into rows.

local L = CC.L

local PULL_NEAR = 8   -- seconds: a logged cooldown hangs on a boss cast of its kind this close
local FIT = { raid = true, external = true, lust = true }
local KIND_ORDER = { "raid", "external", "lust" }

local function Norm(s)
    return (tostring(s or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Base(id) return CC:BaseSpellID(id) or id end

local function SpellRow(id)
    return CC.SpellData and CC.SpellData[Base(id)] or nil
end

-- The same player: the same text, or a bare name and a Name-Realm with that name.
local function SamePlayer(a, b)
    if a == b then return true end
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    if a:find("-", 1, true) and b:find("-", 1, true) then return false end
    return CC:ShortName(a) == CC:ShortName(b)
end

-- A set of names from a list or a set ({ name = true }), keyed by the name and its short form.
local function NameSet(given)
    if type(given) ~= "table" then return nil end
    local set = {}
    for k, v in pairs(given) do
        local name = type(k) == "string" and v and k or (type(v) == "string" and v) or nil
        if name then
            set[name] = true
            set[CC:ShortName(name)] = true
        end
    end
    return set
end

local function InSet(set, name)
    return set ~= nil and type(name) == "string" and (set[name] or set[CC:ShortName(name)]) and true or false
end

local function CopyRow(r)
    return { timer = r.timer, at = r.at, player = r.player, spellID = r.spellID }
end

-- A new plan for the same boss, with copies of the given rows.
local function PlanLike(plan, rows)
    plan = plan or {}
    local out = { rows = {}, boss = plan.boss, difficulty = plan.difficulty, bossName = plan.bossName }
    for _, r in ipairs(rows or {}) do out.rows[#out.rows + 1] = CopyRow(r) end
    return out
end

-------------------------------------------------------------------------------
-- Slots
-------------------------------------------------------------------------------

-- An ability row's role marks: tags / roles / flags / marks as a list ("Healer") or a set (healer = true),
-- or healer / tank / deadly on the row itself.
local function ReadTags(a)
    local tags = {}
    if type(a) ~= "table" then return tags end
    for _, key in ipairs({ "tags", "roles", "flags", "marks" }) do
        local t = a[key]
        if type(t) == "table" then
            for k, v in pairs(t) do
                local word = (type(k) == "string" and v and k) or (type(v) == "string" and v) or nil
                word = word and word:lower()
                if word == "heal" or word == "healer" then tags.healer = true
                elseif word == "tank" then tags.tank = true
                elseif word == "deadly" then tags.deadly = true end
            end
        end
    end
    if a.healer or a.heal then tags.healer = true end
    if a.tank then tags.tank = true end
    if a.deadly then tags.deadly = true end
    return tags
end

-- The boss's abilities from the Adventure Guide (Boss.lua), as { { name, tags } } in its order; empty
-- without it. A list of rows, or rows keyed by name.
local function BossAbilityList(boss)
    if not (boss and CC.BossAbilities) then return {} end
    local ok, list = pcall(CC.BossAbilities, CC, boss)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, a in ipairs(list) do
        local name = type(a) == "table" and (a.name or a.title) or a
        if type(name) == "string" and name ~= "" then out[#out + 1] = { name = name, tags = ReadTags(a) } end
    end
    if #out == 0 then
        for k, a in pairs(list) do
            local name = type(a) == "table" and (a.name or a.title) or k
            if type(name) == "string" and name ~= "" then out[#out + 1] = { name = name, tags = ReadTags(a) } end
        end
        table.sort(out, function(x, y) return x.name < y.name end)
    end
    return out
end

local function ClientHasLust()
    for _, d in pairs(CC.SpellData or {}) do
        if d.kind == "lust" and not d.consumable then return true end
    end
    return false
end

local function SlotKind(tags)
    return tags.tank and "external" or "raid"
end

-- The learned difficulty with the most pulls, for a plan for any difficulty.
local function BusiestDifficulty(boss)
    local byBoss = CC.db and type(CC.db.bossTimes) == "table" and CC.db.bossTimes[boss]
    local best, most
    for d, known in pairs(type(byBoss) == "table" and byBoss or {}) do
        local n = type(known) == "table" and tonumber(known.pulls) or 0
        if not most or n > most or (n == most and d < best) then best, most = d, n end
    end
    return best
end

-- The rows to show for a boss, in fight order: { key, label, timer | at, text, n, t (seconds, or nil: waits
-- for a pull), kind, tags = { healer, tank, deadly }, pull, waits }.
function CC:PlanSlots(boss, difficulty)
    local slots = {}
    if ClientHasLust() then
        slots[1] = { key = "pull", label = L["The pull"], at = 0, t = 0, kind = "lust", tags = {}, pull = true }
    end
    if not boss then return slots end
    local abilities = BossAbilityList(boss)
    local tagsOf = {}
    for _, a in ipairs(abilities) do tagsOf[Norm(a.name)] = a.tags end
    local learned = difficulty
    if learned == nil then learned = BusiestDifficulty(boss) end
    local casts = self:BossCastList(boss, learned ~= 0 and learned or nil)
    for _, c in ipairs(casts) do
        local tags = tagsOf[Norm(c.text)] or {}
        slots[#slots + 1] = { key = c.label, label = c.label, timer = c.label, text = c.text, n = c.n, t = c.t,
            kind = SlotKind(tags), tags = tags }
    end
    if #casts == 0 then
        -- nothing learned yet: one row per ability, hung on its first cast, with no time until a pull shows it
        for _, a in ipairs(abilities) do
            local timer = string.format("%s (1)", a.name)
            slots[#slots + 1] = { key = timer, label = a.name, timer = timer, text = a.name, n = 1,
                kind = SlotKind(a.tags), tags = a.tags, waits = true }
        end
    end
    return slots
end

-- Does a plan row hang on this slot? (rowNorm: the row's timer text, lowered and trimmed, when known.)
local function RowOnSlot(row, slot, rowNorm)
    if slot.timer then
        if row.timer == nil then return false end
        if not slot.norm then slot.norm = Norm(slot.timer) end
        return (rowNorm or Norm(row.timer)) == slot.norm
    end
    if slot.pull then return row.timer == nil and row.at ~= nil and row.at < 1 end
    return false
end

function CC:PlanRowOnSlot(row, slot) return RowOnSlot(row, slot) end

-- The slot a row hangs on (and its index), or a slot made from the row itself: its own time and the kind of
-- its spell.
function CC:SlotForRow(row, slots, boss, difficulty)
    local rowNorm = row.timer and Norm(row.timer)
    for i, s in ipairs(slots or {}) do
        if RowOnSlot(row, s, rowNorm) then return s, i end
    end
    local data = SpellRow(row.spellID)
    return { key = row.timer or ("at" .. tostring(row.at)), label = row.timer or self:LookClock(row.at or 0),
        timer = row.timer, at = row.at, t = self:PlanRowTime(row, boss, difficulty),
        kind = data and FIT[data.kind] and data.kind or "raid", tags = {} }, nil
end

-- Each row's time in seconds from the pull (its slot's, else Plan.lua's), or nil.
function CC:PlanRowTimes(plan, slots)
    local times = {}
    for i, r in ipairs(plan and plan.rows or {}) do
        local s = self:SlotForRow(r, slots, plan.boss, plan.difficulty)
        times[i] = s.t
    end
    return times
end

-------------------------------------------------------------------------------
-- The group's raid cooldowns
-------------------------------------------------------------------------------

-- The group's raid cooldowns, externals and lusts with their owners, from the data the main panel and the
-- externals strip use (CC:SpellOwners, CC:MemberHasSpell): { spellID, player, class, kind, duration, name,
-- order }, by kind (raid, external, lust), then spell name, then player.
function CC:RaidCooldownPool()
    local pool = {}
    local off = self.db and self.db.disabledSpells or {}
    for _, kind in ipairs(KIND_ORDER) do
        for _, id in ipairs(self:SpellsOfKind(kind)) do
            if not off[id] then
                local data = CC.SpellData[id]
                local owners = self:SpellOwners(id)
                table.sort(owners, function(a, b) return a.name < b.name end)
                for _, o in ipairs(owners) do
                    if self:MemberHasSpell(o.name, id) then
                        pool[#pool + 1] = { spellID = id, player = o.name, class = o.class, kind = kind,
                            duration = data.duration or 0, name = data.name }
                    end
                end
            end
        end
    end
    for i, e in ipairs(pool) do e.order = i end
    return pool
end

-------------------------------------------------------------------------------
-- Suggestions
-------------------------------------------------------------------------------

-- Is this player's spell back at time t, given the other rows (skip = a row index left out)?
local function BackAt(rows, times, spellID, player, t, duration, skip)
    if not t then return true end
    local base = Base(spellID)
    for i, r in ipairs(rows) do
        if i ~= skip and times[i] and Base(r.spellID) == base and SamePlayer(r.player, player)
            and math.abs(times[i] - t) < duration then
            return false
        end
    end
    return true
end

local function Uses(rows, spellID, player, skip)
    local n, base = 0, Base(spellID)
    for i, r in ipairs(rows) do
        if i ~= skip and Base(r.spellID) == base and SamePlayer(r.player, player) then n = n + 1 end
    end
    return n
end

-- The group's spells that fit a slot, best first: { spellID, player, class, kind, duration, name, order, back,
-- uses, big, why }. opts: pool, absent (names not in the raid), present (only these), slots (for the rows'
-- times, or times: the rows' times already worked out), skipRow (a row index the check leaves out: the
-- slot's own call being changed).
function CC:SuggestFor(plan, slot, opts)
    opts = opts or {}
    local pool = opts.pool or self:RaidCooldownPool()
    local rows = plan and plan.rows or {}
    local times = opts.times or self:PlanRowTimes(plan or { rows = rows }, opts.slots)
    local absent, present = NameSet(opts.absent), NameSet(opts.present)
    local deadly = slot and slot.tags and slot.tags.deadly and true or false
    local out = {}
    for _, e in ipairs(pool) do
        if slot and e.kind == slot.kind and not InSet(absent, e.player) and (not present or InSet(present, e.player)) then
            out[#out + 1] = { spellID = e.spellID, player = e.player, class = e.class, kind = e.kind,
                duration = e.duration or 0, name = e.name, order = e.order or #out + 1,
                back = BackAt(rows, times, e.spellID, e.player, slot.t, e.duration or 0, opts.skipRow),
                uses = Uses(rows, e.spellID, e.player, opts.skipRow) }
        end
    end
    table.sort(out, function(a, b)
        if a.back ~= b.back then return a.back end
        if a.uses ~= b.uses then return a.uses < b.uses end
        if deadly and a.duration ~= b.duration then return a.duration > b.duration end
        return a.order < b.order
    end)
    local biggest = 0
    for _, c in ipairs(out) do
        if c.back and c.duration > biggest then biggest = c.duration end
    end
    for _, c in ipairs(out) do
        c.big = deadly and c.back and c.duration == biggest or false
        if not c.back then
            c.why = L["not back"]
        elseif c.big then
            c.why = L["big heal"]
        elseif c.uses == 0 then
            c.why = L["not used yet"]
        else
            c.why = string.format(c.uses == 1 and L["used %d time"] or L["used %d times"], c.uses)
        end
    end
    return out
end

-- A row for a slot: hung on its boss timer, or at its time (the pull).
local function SlotRow(slot, player, spellID)
    if slot.timer then return { timer = slot.timer, player = player, spellID = spellID } end
    return { at = slot.at or slot.t or 0, player = player, spellID = spellID }
end

function CC:PlanSlotRow(slot, player, spellID) return SlotRow(slot, player, spellID) end

-- The candidates tied with the best one that is back (same uses, and on a Deadly cast the same cooldown).
local function TopTies(list, deadly)
    local first = list[1]
    if not (first and first.back) then return {} end
    local ties = {}
    for _, c in ipairs(list) do
        if c.back and c.uses == first.uses and (not deadly or c.duration == first.duration) then ties[#ties + 1] = c end
    end
    return ties
end

-- Fill it for me: every slot takes its best suggestion that is back, in fight order. opts.locked = { [row
-- index] = true } rows of the plan to keep (the rest are redone); opts.seed rotates ties; opts.absent, pool.
-- Returns the new plan and { [new row index] = true } for the kept rows.
function CC:FillPlan(plan, slots, opts)
    opts = opts or {}
    slots = slots or {}
    local pool = opts.pool or self:RaidCooldownPool()
    local locked = opts.locked or {}
    local seed = math.floor(tonumber(opts.seed) or 0)
    local keptOn, loose = {}, {}
    local work, times = PlanLike(plan), {}
    for i, r in ipairs(plan and plan.rows or {}) do
        if locked[i] then
            local s, si = self:SlotForRow(r, slots, work.boss, work.difficulty)
            if si then
                keptOn[si] = keptOn[si] or {}
                table.insert(keptOn[si], CopyRow(r))
            else
                loose[#loose + 1] = CopyRow(r)
            end
            work.rows[#work.rows + 1] = CopyRow(r)
            times[#work.rows] = s.t
        end
    end
    local filled = {}
    local ask = { pool = pool, absent = opts.absent, slots = slots, times = times }
    for si, slot in ipairs(slots) do
        if not keptOn[si] then
            local ties = TopTies(self:SuggestFor(work, slot, ask), slot.tags and slot.tags.deadly)
            if #ties > 0 then
                local pick = ties[(seed % #ties) + 1]
                local row = SlotRow(slot, pick.player, pick.spellID)
                filled[si] = row
                work.rows[#work.rows + 1] = row
                times[#work.rows] = slot.t
            end
        end
    end
    local out, keptIndex = PlanLike(plan), {}
    for si = 1, #slots do
        for _, r in ipairs(keptOn[si] or {}) do
            out.rows[#out.rows + 1] = r
            keptIndex[#out.rows] = true
        end
        if filled[si] then out.rows[#out.rows + 1] = filled[si] end
    end
    for _, r in ipairs(loose) do
        out.rows[#out.rows + 1] = r
        keptIndex[#out.rows] = true
    end
    return out, keptIndex
end

-- The abilities with slots, in fight order of their first cast: { { text, count, kind } }.
function CC:PlanAbilities(slots)
    local list, seen = {}, {}
    for _, s in ipairs(slots or {}) do
        if s.text then
            local k = Norm(s.text)
            if not seen[k] then
                seen[k] = { text = s.text, count = 0, kind = s.kind }
                list[#list + 1] = seen[k]
            end
            seen[k].count = seen[k].count + 1
        end
    end
    return list
end

-- Take turns: each cast of one ability takes the next spell in spellOrder ({ { spellID, player } }) that is
-- back by then, skipping one that isn't. The ability's old calls are replaced. Returns the new plan and how
-- many of its casts nobody in the order could take.
function CC:TakeTurns(plan, slots, ability, spellOrder)
    local out = PlanLike(plan)
    local targets = {}
    for _, s in ipairs(slots or {}) do
        if s.text and Norm(s.text) == Norm(ability) then targets[#targets + 1] = s end
    end
    for _, r in ipairs(plan and plan.rows or {}) do
        local onTarget = false
        for _, s in ipairs(targets) do
            if RowOnSlot(r, s) then onTarget = true end
        end
        if not onTarget then out.rows[#out.rows + 1] = CopyRow(r) end
    end
    local order, gaps, k = spellOrder or {}, 0, 1
    for _, slot in ipairs(targets) do
        local placed = false
        local times = self:PlanRowTimes(out, slots)
        for tries = 0, #order - 1 do
            local e = order[((k - 1 + tries) % #order) + 1]
            local data = SpellRow(e.spellID)
            if data and BackAt(out.rows, times, e.spellID, e.player, slot.t, data.duration or 0) then
                out.rows[#out.rows + 1] = SlotRow(slot, e.player, e.spellID)
                k = ((k - 1 + tries + 1) % #order) + 1
                placed = true
                break
            end
        end
        if not placed then gaps = gaps + 1 end
    end
    return out, gaps
end

-------------------------------------------------------------------------------
-- From a pull, and last week's plan fixed for tonight
-------------------------------------------------------------------------------

-- The pull to start a plan from: the best pull (Setups.lua's CC:BestPull, when there), else the newest kept
-- pull of the boss (and difficulty).
function CC:PlanPull(boss, difficulty)
    if self.BestPull then
        local ok, p = pcall(self.BestPull, self, boss, difficulty)
        if ok and type(p) == "table" then return p end
    end
    local list = self.PullsFor and self:PullsFor(boss, difficulty) or {}
    if #list == 0 and difficulty ~= nil and self.PullsFor then list = self:PullsFor(boss, nil) end
    return list[#list]
end

-- The cooldown a pull log entry is about, when it is one a plan can hold: its spell row, or nil.
function CC:PullEntryKind(e)
    local data = type(e) == "table" and SpellRow(e.spellID)
    return data and FIT[data.kind] and data.kind or nil
end

-- The nearest slot of the entry's kind within PULL_NEAR seconds, and its index.
function CC:PullEntrySlot(e, slots)
    local kind = self:PullEntryKind(e)
    if not kind or type(e.t) ~= "number" then return nil end
    local best, bi
    for si, s in ipairs(slots or {}) do
        if s.t and s.kind == kind and math.abs(s.t - e.t) <= PULL_NEAR
            and (not best or math.abs(s.t - e.t) < math.abs(best.t - e.t)) then
            best, bi = s, si
        end
    end
    return best, bi
end

-- What the raid cast on a pull, as a plan: each logged raid cooldown, external or lust hung on the nearest
-- boss cast of its kind within 8 s (two on one cast both stay). opts.off = { [entry index] = true } to leave
-- out. Returns the plan and the entries left out: { { index, entry } } (no fitting cast near).
function CC:PlanFromPull(pull, slots, opts)
    opts = opts or {}
    local plan = { rows = {}, boss = pull and pull.encounter, difficulty = pull and pull.difficulty,
        bossName = pull and pull.boss }
    local left = {}
    for i, e in ipairs(pull and pull.entries or {}) do
        if not (opts.off and opts.off[i]) and self:PullEntryKind(e) then
            local slot = self:PullEntrySlot(e, slots)
            if slot then
                plan.rows[#plan.rows + 1] = SlotRow(slot, e.owner, Base(e.spellID))
            else
                left[#left + 1] = { index = i, entry = e }
            end
        end
    end
    return plan, left
end

-- Last week's plan fixed for tonight: every call whose player isn't present goes to the best suggestion of the
-- same kind of spell from someone who is (the present players' calls count for "back in time"; the absent
-- ones' don't). opts: slots, pool. Returns the new plan (same row order), { [row index] = old row } for the
-- swapped calls, and { [row index] = true } for calls nobody present can take (they keep the old call).
function CC:RematchPlan(plan, present, opts)
    opts = opts or {}
    local here = NameSet(present) or {}
    local slots = opts.slots or self:PlanSlots(plan and plan.boss, plan and plan.difficulty)
    local pool = opts.pool or self:RaidCooldownPool()
    local out = PlanLike(plan, plan and plan.rows)
    local work = PlanLike(plan)
    for _, r in ipairs(out.rows) do
        if InSet(here, r.player) then work.rows[#work.rows + 1] = r end
    end
    local swaps, missing = {}, {}
    for i, r in ipairs(out.rows) do
        if not InSet(here, r.player) then
            local s = self:SlotForRow(r, slots, out.boss, out.difficulty)
            local data = SpellRow(r.spellID)
            local slot = { key = s.key, label = s.label, timer = s.timer, at = s.at, t = s.t, tags = s.tags or {},
                kind = data and FIT[data.kind] and data.kind or s.kind }
            local best = self:SuggestFor(work, slot, { pool = pool, present = here, slots = slots })[1]
            if best and best.back then
                local new = { timer = r.timer, at = r.at, player = best.player, spellID = best.spellID }
                out.rows[i] = new
                swaps[i] = r
                work.rows[#work.rows + 1] = new
            else
                missing[i] = true
            end
        end
    end
    return out, swaps, missing
end

-- The newest saved plan for this boss (and difficulty, or one for any): its name and plan, or nil.
function CC:LastPlanFor(boss, difficulty)
    local bestName, best
    for name, p in pairs(self.db and self.db.plans or {}) do
        if type(p) == "table" and p.boss == boss and (p.difficulty == nil or difficulty == nil or p.difficulty == difficulty) then
            local at = tonumber(p.at) or 0
            if not best or at > (tonumber(best.at) or 0) or (at == (tonumber(best.at) or 0) and name < bestName) then
                bestName, best = name, p
            end
        end
    end
    return bestName, best
end

-------------------------------------------------------------------------------
-- The editor's list and the late check
-------------------------------------------------------------------------------

-- The calls that won't be back: a use of a spell by a player less than its cooldown after their earlier use.
-- Returns { [row index] = true } and how many.
function CC:PlanLateRows(plan, slots)
    local rows = plan and plan.rows or {}
    local times = self:PlanRowTimes(plan, slots)
    local late, n = {}, 0
    for i, r in ipairs(rows) do
        local data, ti = SpellRow(r.spellID), times[i]
        if data and ti then
            for j, o in ipairs(rows) do
                local tj = times[j]
                if j ~= i and tj and Base(o.spellID) == Base(r.spellID) and SamePlayer(o.player, r.player)
                    and (tj < ti or (tj == ti and j < i)) and ti - tj < (data.duration or 0) then
                    late[i] = true
                end
            end
            if late[i] then n = n + 1 end
        end
    end
    return late, n
end

-- The editor's lines: each slot in fight order with the calls hung on it (a line each, or one empty line), then
-- the calls on no slot (free: at a time of their own, or on a boss timer's text) by time, those with no time
-- yet last: { slot = index or nil, row = index or nil, t, free }.
function CC:PlanLines(plan, slots)
    local rows = plan and plan.rows or {}
    local onSlot, used = {}, {}
    for i, r in ipairs(rows) do
        local _, si = self:SlotForRow(r, slots, plan.boss, plan.difficulty)
        if si then
            onSlot[si] = onSlot[si] or {}
            table.insert(onSlot[si], i)
            used[i] = true
        end
    end
    local items = {}
    for si, s in ipairs(slots or {}) do
        if onSlot[si] then
            for _, ri in ipairs(onSlot[si]) do items[#items + 1] = { slot = si, row = ri, t = s.t } end
        else
            items[#items + 1] = { slot = si, t = s.t }
        end
    end
    local free = {}
    for i, r in ipairs(rows) do
        if not used[i] then free[#free + 1] = { row = i, t = self:PlanRowTime(r, plan.boss, plan.difficulty), free = true } end
    end
    table.sort(free, function(a, b)
        if (a.t == nil) ~= (b.t == nil) then return a.t ~= nil end
        if a.t and a.t ~= b.t then return a.t < b.t end
        return a.row < b.row
    end)
    for _, it in ipairs(free) do items[#items + 1] = it end
    return items
end

-- A new call for "+ Add call": the first raid cooldown in the pool the plan doesn't use yet (else the first raid
-- cooldown, else the first spell), at the last timed call + 30 s (0:10 with none). Nil with an empty pool.
function CC:NewPlanCall(plan, slots, pool)
    local rows = plan and plan.rows or {}
    local last
    for _, t in pairs(self:PlanRowTimes(plan or { rows = rows }, slots)) do
        if not last or t > last then last = t end
    end
    local pick, firstRaid
    for _, e in ipairs(pool or {}) do
        if e.kind == "raid" then
            firstRaid = firstRaid or e
            if not pick and Uses(rows, e.spellID, e.player) == 0 then pick = e end
        end
    end
    pick = pick or firstRaid or (pool and pool[1])
    if not pick then return nil end
    return { at = last and math.floor(last + 30) or 10, player = pick.player, spellID = pick.spellID }
end

-- The next slot with no call and not skipped, after slot index `after` (then from the top), or nil.
function CC:NextEmptySlot(plan, slots, after, skip)
    local filled = {}
    for _, r in ipairs(plan and plan.rows or {}) do
        local _, si = self:SlotForRow(r, slots, plan.boss, plan.difficulty)
        if si then filled[si] = true end
    end
    local n = #(slots or {})
    after = after or 0
    for step = 1, n do
        local si = ((after + step - 1) % n) + 1
        local s = slots[si]
        if not filled[si] and not (skip and skip[s.key]) then return si end
    end
    return nil
end

-- Save a plan under a name: its rows, boss, boss name and difficulty. False with no name.
function CC:SaveEditorPlan(name, plan)
    name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or #name > 64 or not (self.db and plan) then return false end
    if type(self.db.plans) ~= "table" then self.db.plans = {} end
    local saved = PlanLike(plan, plan.rows)
    saved.at = time()
    self.db.plans[name] = saved
    return true, name
end

-------------------------------------------------------------------------------
-- Angry Assignments and MRT notes
-------------------------------------------------------------------------------

-- Colour codes, textures and AA's colour words out; "||" (a typed pipe) back to one.
-- A case-blind pattern for a plain word: "blue" -> "[bB][lL][uU][eE]".
local function AnyCase(word)
    return (word:gsub("%a", function(c) return "[" .. c:lower() .. c:upper() .. "]" end))
end

local AA_COLOURS = { "blue", "green", "red", "yellow", "orange", "pink", "purple" }

local function StripCodes(s)
    s = s:gsub("||", "|")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    for _, word in ipairs(AA_COLOURS) do s = s:gsub("|[cC]" .. AnyCase(word), "") end
    s = s:gsub("|r", ""):gsub("|T.-|t", "")
    return s
end

local NAME = "[%a\128-\255][%a\128-\255%-]*"

-- The name next to a spell token: the word just before it (stray marks between are fine), else the word
-- just after it.
local function NameBy(before, after)
    local who = before:match("(" .. NAME .. ")[%s%p]*$")
    if who then return who end
    return after:match("^%s*(" .. NAME .. ")")
end

-- { { who, spellID } } on one line: AA "{spell 740}", MRT "{spell:740}" (or "{spell:740:16}").
local function SpellPairs(kind, line)
    local pat = kind == "mrt" and "()[{][Ss][Pp][Ee][Ll][Ll]:(%d+)[:%d]*[}]()"
        or "()[{][Ss][Pp][Ee][Ll][Ll]%s+(%d+)[}]()"
    local out = {}
    for s, id, e in line:gmatch(pat) do
        local who = NameBy(line:sub(1, s - 1), line:sub(e))
        out[#out + 1] = { who = who, id = tonumber(id) }
    end
    return out
end

local function Escape(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

-- AA: a time at the line's start (after any {icons}), else a boss ability's name and number, else "on pull".
local function AATime(line, slots)
    local rest = line
    repeat
        local n
        rest, n = rest:gsub("^%s*{[^}]*}", "", 1)
    until n == 0
    local m, s = rest:match("^%s*(%d+):(%d%d)")
    if m then return nil, tonumber(m) * 60 + tonumber(s), nil end
    local low = line:lower()
    local names = {}
    for _, a in ipairs(CC:PlanAbilities(slots)) do names[#names + 1] = a.text end
    table.sort(names, function(a, b) return #a > #b end)
    for _, text in ipairs(names) do
        local n = low:match(Escape(text:lower()) .. "%s*%(?(%d+)")
        if n then return string.format("%s (%d)", text, tonumber(n)), nil, string.format("%s %d", text, tonumber(n)) end
    end
    if low:find("on pull", 1, true) then return nil, 0, L["on pull"] end
    return nil, nil, nil
end

-- MRT: {time:1:30} or {time:90}; a phase ("{time:0:30,p2}") counts from that phase, which CDC can't place.
local function MRTTime(line)
    local inner = line:match("{[Tt][Ii][Mm][Ee]:([^}]*)}")
    if not inner then return nil, nil end
    local clock, rest = inner:match("^%s*([%d:%.]+)(.*)$")
    if not clock then return nil, nil end
    local secs
    local m, s = clock:match("^(%d+):(%d+%.?%d*)$")
    if m then secs = tonumber(m) * 60 + tonumber(s) else secs = tonumber(clock) end
    local phase = rest and rest:match(",%s*[Pp]([%d%.]+)")
    return secs and math.floor(secs + 0.5), phase
end

-- An Angry Assignments ("aa") page or an MRT ("mrt") note as plan rows, for a boss (its slots name the boss
-- timers AA lines can hang on). Returns the rows, the notes on what was left out, and how each row's time was
-- read ({ [row index] = text }). In a group a call needs its player there and that player's class to have the
-- spell; out of a group the names are kept as written. opts: slots, difficulty.
function CC:ReadNote(kind, text, boss, opts)
    opts = opts or {}
    local slots = opts.slots or self:PlanSlots(boss, opts.difficulty)
    local rows, notes, hows = {}, {}, {}
    local grouped = IsInGroup()
    for line in (tostring(text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local clean = StripCodes(line)
        local found = SpellPairs(kind, clean)
        if #found > 0 then
            local timer, at, how, phase
            if kind == "mrt" then
                at, phase = MRTTime(clean)
            else
                timer, at, how = AATime(clean, slots)
            end
            for _, p in ipairs(found) do
                local data = SpellRow(p.id)
                local who = p.who
                if not who then
                    notes[#notes + 1] = string.format(L["No name next to spell %d."], p.id)
                elseif not (data and FIT[data.kind]) then
                    notes[#notes + 1] = string.format(L["Spell %d (%s) isn't a raid cooldown CDC tracks."], p.id, who)
                elseif phase then
                    notes[#notes + 1] = string.format(L["%s's %s counts from phase %s; CDC counts from the pull, so it was left out."],
                        who, data.name, phase)
                elseif not timer and not at then
                    notes[#notes + 1] = string.format(L["%s's %s has no time: give the line a time, a boss timer and its number, or \"on pull\"."],
                        who, data.name)
                else
                    local full = self:MemberByName(who)
                    local info = full and self.roster and self.roster[full]
                    if grouped and not full then
                        notes[#notes + 1] = string.format(L["%s isn't in your raid."], who)
                    elseif info and info.class ~= data.class then
                        notes[#notes + 1] = string.format(L["%s doesn't have %s."], who, data.name)
                    else
                        rows[#rows + 1] = { timer = timer, at = not timer and at or nil, player = full or who,
                            spellID = Base(p.id) }
                        hows[#rows] = how
                    end
                end
            end
        end
    end
    return rows, notes, hows
end

-- The note the addon itself holds: Angry Assignments' displayed page (AngryAssign_State.displayed, its page in
-- AngryAssign_Pages) or MRT's note (VMRT.Note.Text1). nil when the addon isn't there or holds none.
function CC:LiveNoteText(kind)
    local ok, text = pcall(function()
        if kind == "aa" then
            local state, pages = _G["AngryAssign_State"], _G["AngryAssign_Pages"]
            local id = type(state) == "table" and state.displayed
            local page = id and type(pages) == "table" and pages[id]
            return type(page) == "table" and page.Contents or nil
        elseif kind == "mrt" then
            local saved = _G["VMRT"]
            local note = type(saved) == "table" and saved.Note
            return type(note) == "table" and note.Text1 or nil
        end
    end)
    if ok and type(text) == "string" and text:match("%S") then return text end
    return nil
end
