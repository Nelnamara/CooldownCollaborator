-- CDTL3 bridge: feeds the group's cooldowns (everyone's but ours: CDTL3 tracks ours
-- itself) onto CooldownTimeline3's lanes through its timer-type API. Collaborator stays the group brain (sync, roster);
-- CDTL3 is the screen. Every call is guarded so CC works with no CDTL3 or an
-- older CDTL3 that lacks the API.

local L = CC.L

local TIMER_TYPE = "cdcGroup"
local ICON_PATH  = "Interface\\AddOns\\CooldownCollaborator\\Media\\icon.tga"

CC.bridgeRegistered = false

local function Api()
    -- CDTL3 is another addon's global, absent when it is not installed.
    ---@diagnostic disable-next-line: undefined-field
    local api = _G.CDTL3
    if type(api) ~= "table" then return nil end
    return api
end

-- True when CDTL3 is loaded and has the timer-type API.
function CC:BridgeAvailable()
    local api = Api()
    return api ~= nil and type(api.RegisterTimerType) == "function"
        and type(api.StartTimer) == "function" and type(api.StopTimer) == "function"
end

function CC:BridgeActive()
    return self.bridgeRegistered and self.db and self.db.showOnCDTL3 and true or false
end

-- Called from PLAYER_LOGIN, once both addons have loaded.
function CC:BridgeRegister()
    if self.bridgeRegistered or not self:BridgeAvailable() then return end
    local api = Api() --[[@as table]] -- BridgeAvailable just checked it
    local ok = pcall(api.RegisterTimerType, api, TIMER_TYPE, {
        name = L["Group cooldowns"],
        icon = ICON_PATH,
    })
    if ok then
        self.bridgeRegistered = true
        self:BridgeResync()
        self:BridgeCheckMarks()
        if self.RefreshBridgeOption then self:RefreshBridgeOption() end
    end
end

-- What CDTL3 gets follows this addon's own list (UI.lua BuildRowData): a spell
-- unticked under Default Spells, or shorter than the minimum length, isn't
-- passed on for anyone (R12). The group still hears our own casts of it (R5).
function CC:SpellShown(spellID)
    local data = CC.SpellData[spellID]
    if not data then return false end
    local db = self.db
    if not db then return true end
    if data.duration < (db.minDuration or 60) then return false end
    return not (db.disabledSpells and db.disabledSpells[spellID])
end

function CC:BridgeStart(owner, spellID, usedAt, classTag)
    if not self:BridgeActive() then return end
    local data = CC.SpellData[spellID]
    if not data or not owner then return end
    -- Our own cooldowns stay off CDTL3: it tracks our spells itself, with the real (talented) time,
    -- so a Group cooldowns icon of our own cast showed the spell twice on its lane (27 Nov 2026).
    if owner == self:FullName("player") then return end
    if not self:SpellShown(spellID) then
        self:BridgeStop(owner, spellID)
        return
    end
    -- Already over (e.g. an old sync of an expired cooldown): nothing to show.
    if (usedAt + data.duration) <= GetTime() then
        self:BridgeStop(owner, spellID)
        return
    end
    local api = Api()
    if not api or type(api.StartTimer) ~= "function" then return end
    pcall(api.StartTimer, api, TIMER_TYPE, owner .. ":" .. spellID, {
        name      = data.name,
        icon      = data.icon,
        duration  = data.duration,
        startedAt = usedAt,
        owner     = owner,
        class     = classTag or "UNKNOWN",
    })
end

function CC:BridgeStop(owner, spellID)
    if not self.bridgeRegistered or not owner then return end
    local api = Api()
    if not api or type(api.StopTimer) ~= "function" then return end
    pcall(api.StopTimer, api, TIMER_TYPE, owner .. ":" .. spellID)
end

-- The untick and minimum settings changed (Settings writes them directly): the
-- timers on CDTL3 follow. Checked every second (CooldownCollaborator.lua ticker).
local filterKey
function CC:BridgeCheckFilter()
    local db = self.db
    if not db then return end
    local ids = {}
    for id, off in pairs(db.disabledSpells or {}) do
        if off then ids[#ids + 1] = tostring(id) end
    end
    table.sort(ids)
    local key = tostring(db.minDuration) .. ":" .. table.concat(ids, ",")
    if key == filterKey then return end
    local first = filterKey == nil
    filterKey = key
    if not first then self:BridgeResync() end
end

-- Push every running timer (after the option is switched on / at register).
function CC:BridgeResync()
    for owner, entry in pairs(self.state) do
        for spellID, usedAt in pairs(entry.spells) do
            self:BridgeStart(owner, spellID, usedAt, entry.class)
        end
    end
end

-- Pull every timer back off (after the option is switched off).
function CC:BridgeClear()
    for owner, entry in pairs(self.state) do
        for spellID in pairs(entry.spells) do
            self:BridgeStop(owner, spellID)
        end
    end
end

function CC:SetShowOnCDTL3(on)
    self.db.showOnCDTL3 = on and true or false
    if self.db.showOnCDTL3 then
        self:BridgeResync()
    else
        self:BridgeClear()
    end
    self:BridgeCheckMarks()
end

-------------------------------------------------------------------------------
-- Fight marks: the active plan's calls and the boss's learned casts, as marks on CDTL3's Fight Timeline
-- (CDTL3:SetFightMarks(source, marks), marks = { { at = seconds from the pull, icon, label, kind } }).
-------------------------------------------------------------------------------

local MARKS_SOURCE = "cdc"
local BOSS_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"   -- a learned cast the Adventure Guide doesn't name
local JOURNAL_NO_ICON = 134400   -- the question mark Boss.lua gives an ability the journal has no icon for
local marksKey   -- what CDTL3 holds from us now (the marks as text), nil when nothing

-- The marks for the active plan and its boss: kind "plan" for each plan row with a known time, kind "boss"
-- for each learned cast of the boss. Empty with no plan and no boss.
function CC:BuildFightMarks()
    local marks = {}
    local _, plan, boss, difficulty = self:FightPlan()
    for _, row in ipairs(plan and plan.rows or {}) do
        local data = row.spellID and CC.SpellData[self:BaseSpellID(row.spellID)]
        local at = data and self:PlanRowTime(row, boss, difficulty)
        if at then
            local who = type(row.player) == "string" and row.player ~= "" and row.player or nil
            marks[#marks + 1] = { at = at, icon = data.icon, kind = "plan",
                label = who and (data.name .. " · " .. who) or data.name }
        end
    end
    if not boss then
        local e = self.encounterNow or self.nextBoss
        if e then boss, difficulty = e.id, e.difficulty end
    end
    local icons = boss and self:BossAbilityIcons(boss) or {}
    for _, c in ipairs(boss and self:BossCastList(boss, difficulty) or {}) do
        local key = type(c.text) == "string" and c.text:lower() or nil
        marks[#marks + 1] = { at = c.t, icon = (key and icons[key]) or BOSS_ICON, label = c.label, kind = "boss" }
    end
    return marks
end

-- The boss's ability icons by lowercased ability name, from the Adventure Guide (Boss.lua's CC:BossAbilities);
-- empty without a journal. A learned cast is named by its boss-mod bar, which mostly carries the same name.
function CC:BossAbilityIcons(boss)
    local out = {}
    if type(self.BossAbilities) ~= "function" then return out end
    local ok, list = pcall(self.BossAbilities, self, boss)
    if not ok or type(list) ~= "table" then return out end
    for _, a in ipairs(list) do
        if type(a.name) == "string" and a.icon and a.icon ~= JOURNAL_NO_ICON then out[a.name:lower()] = a.icon end
    end
    return out
end

-- Send CDTL3 the marks when they differ from what it holds; clear them when there is nothing (or the feed
-- is off). Every call is guarded and in a pcall. Checked every second and on an encounter start or end.
function CC:BridgeCheckMarks()
    local api = Api()
    local has = api and type(api.SetFightMarks) == "function"
    local want = has and self.db and self.db.showOnCDTL3
    local marks = want and self:BuildFightMarks() or {}
    local key
    if #marks > 0 then
        local parts = {}
        for i, m in ipairs(marks) do parts[i] = m.kind .. "|" .. m.at .. "|" .. tostring(m.icon) .. "|" .. m.label end
        key = table.concat(parts, "\n")
    end
    if key == marksKey then return end
    if not api then marksKey = nil; return end
    if key then
        if pcall(api.SetFightMarks, api, MARKS_SOURCE, marks) then marksKey = key end
    else
        if type(api.ClearFightMarks) == "function" then pcall(api.ClearFightMarks, api, MARKS_SOURCE) end
        marksKey = nil
    end
end

C_Timer.NewTicker(1, function() CC:RefreshView("BridgeCheckMarks") end)
