-- The boss part (raid lead view, lane C; docs/RAID_LEAD_VIEW.md, mockup pass 5) and the boss data the board,
-- the panel and the plan editor read:
--   CC:InstanceBosses()                     the instance's bosses, killed or not
--   CC.nextBoss = { id, difficulty, name }  the first boss not killed (CC:ActivePlanName reads it)
--   CC:BossAbilities(encounter)             the Adventure Guide's abilities of a boss, with their role marks
--   CC:BossPortrait(encounter)              the Adventure Guide's picture of a boss
--   CC:BossAttempts(encounter, difficulty, source)  pulls, wipes, kills from DBM, BigWigs or CDC's own count
--   CC:PlanInstances(), CC:PlanInstanceBosses(id)   any raid or dungeon and its bosses (the plan editor's picker)
-- A boss is the dungeon encounter ID ENCOUNTER_START gives (a plan's `boss`). The Encounter Journal ("EJ_*",
-- C_EncounterJournal) is in Ketho's function lists for Retail, MoP Classic and Classic Era; TBC Anniversary and
-- WoW: Forever aren't listed, so every call is looked up when it is made, guarded and in a pcall. Without a
-- journal the bosses come from the client's built-in list (CC.InstanceBossList, Data_<client>.lua, made from
-- the game data by tools/gen-bosses.py), else the lockout, ENCOUNTER_START and the night's pulls; the abilities
-- from the times learned from the boss-mod bars, and the portrait from boss1 or the target. DBM and BigWigs
-- are read the same way: every field optional.

local L = CC.L

local ABILITY_OVERVIEW = 3        -- a journal section's headerType for the Overview tab's text (not an ability)
local MAX_SECTIONS     = 400      -- sections walked per boss at most
local MAX_BOSSES       = 40
local SHOW_KILL        = 60       -- seconds a kill stays on the part before the next boss takes it
local PORTRAIT_MASK    = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local PORTRAIT_NONE    = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"   -- no picture and no unit to draw
local ICON_NONE        = 134400   -- the question mark

CC.bossJournal = CC.bossJournal or {}   -- [encounter] = journal encounter ID, from the journal's list
CC.bossKills   = CC.bossKills or {}     -- [encounter] = true: killed in this instance since we came in
CC.bossSeen    = CC.bossSeen or {}      -- [instance map ID] = { { encounter, name }, ... } from ENCOUNTER_START
CC.bossFight   = nil                    -- { encounter, difficulty, name, pct }: the boss being fought (its clock: CC:FightTime())
CC.bossLast    = nil                    -- { encounter, difficulty, name, success, pct, at }: the last pull's end
CC.bossStage   = nil                    -- the boss mod's stage number in this fight, when it says one

local abilityCache, portraitCache = {}, {}

-- the results of a call that worked, nothing for one that errored or isn't there
local function Pass(ok, ...)
    if ok then return ... end
end
local function Try(f, ...)
    if type(f) ~= "function" then return nil end
    return Pass(pcall(f, ...))
end

local function Plain(v) return CC:PlainID(v) end

-- A name from an event that may be hidden under Midnight: a plain, non-empty string, else nil.
local function PlainName(v)
    if type(v) ~= "string" then return nil end
    local ok, s = pcall(function() if v ~= "" then return v .. "" end end)
    return ok and s or nil
end

local function Lowered(s) return (s:lower():gsub("^%s+", ""):gsub("%s+$", "")) end
local function Norm(s)
    if type(s) ~= "string" then return nil end
    local ok, n = pcall(Lowered, s)
    return ok and n ~= "" and n or nil
end

-- A plain number (seconds, a count), or nil.
local function AddZero(v) return v + 0 end
local function Num(v)
    if v == nil then return nil end
    local ok, n = pcall(AddZero, v)
    if ok and type(n) == "number" and n == n and n >= 0 and n < 1e9 then return n end
    return nil
end

-------------------------------------------------------------------------------
-- The instance the player is in
-------------------------------------------------------------------------------

-- { name, kind ("party" or "raid"), difficulty, difficultyName, mapID }, or nil outside a dungeon or raid.
local function ReadInstance()
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    local name, _, rawDifficulty, rawDifficultyName, _, _, _, rawMap = GetInstanceInfo()
    local difficulty, mapID = Plain(rawDifficulty), Plain(rawMap)
    local difficultyName = (type(rawDifficultyName) == "string" and rawDifficultyName ~= "" and rawDifficultyName)
        or (difficulty and Try(GetDifficultyInfo, difficulty)) or nil
    return { name = type(name) == "string" and name or "", kind = kind, difficulty = difficulty,
        difficultyName = type(difficultyName) == "string" and difficultyName or "", mapID = mapID }
end

function CC:CurrentInstance()
    if type(IsInInstance) ~= "function" or type(GetInstanceInfo) ~= "function" then return nil end
    return Try(ReadInstance)
end

local function InstanceKey(inst)
    return inst and (tostring(inst.mapID) .. ":" .. tostring(inst.difficulty)) or nil
end

-- The Encounter Journal's frame is open: its selection is the player's, so leave it alone.
local function JournalOpen()
    local f = _G["EncounterJournal"]
    return type(f) == "table" and type(f.IsShown) == "function" and Try(f.IsShown, f) == true
end

-- The instance the Adventure Guide has selected (EJ_GetInstanceInfo with no ID describes it; its link,
-- "|Hjournal:0:<journalInstanceID>:...", carries the ID), or nil when it can't be read.
local function SelectedJournalInstance()
    if type(EJ_GetInstanceInfo) ~= "function" then return nil end
    local link = select(8, Try(EJ_GetInstanceInfo))
    if type(link) ~= "string" then return nil end
    local ok, id = pcall(function() return tonumber(link:match("journal:0:(%d+)")) end)
    return ok and id or nil
end

-------------------------------------------------------------------------------
-- The lockout: which of this instance's bosses are dead
-------------------------------------------------------------------------------

-- { { name, norm, killed }, ... } in the lockout's order: the lock we are standing in, else this instance's
-- saved lock on this difficulty.
local function ReadLockout(inst)
    local out = {}
    local _, _, total = GetInstanceLockTimeRemaining()
    total = Plain(total) or 0
    for i = 1, math.min(total, MAX_BOSSES) do
        local name, _, killed = GetInstanceLockTimeRemainingEncounter(i)
        if type(name) == "string" and name ~= "" then out[#out + 1] = { name = name, norm = Norm(name), killed = killed == true } end
    end
    if #out > 0 or type(GetNumSavedInstances) ~= "function" then return out end
    for i = 1, math.min(Plain(GetNumSavedInstances()) or 0, 200) do
        local _, _, _, difficulty, locked, _, _, _, _, _, count, _, _, mapID = GetSavedInstanceInfo(i)
        if locked and Plain(mapID) == inst.mapID and Plain(difficulty) == inst.difficulty then
            for j = 1, math.min(Plain(count) or 0, MAX_BOSSES) do
                local name, _, killed = GetSavedInstanceEncounterInfo(i, j)
                if type(name) == "string" and name ~= "" then out[#out + 1] = { name = name, norm = Norm(name), killed = killed == true } end
            end
            break
        end
    end
    return out
end

local function LockoutFor(inst)
    if type(GetInstanceLockTimeRemaining) ~= "function" or type(GetInstanceLockTimeRemainingEncounter) ~= "function" then
        return {}
    end
    return Try(ReadLockout, inst) or {}
end

local function CompleteInLock(inst, encounter)
    local locks = C_RaidLocks
    if not (encounter and inst.mapID and type(locks) == "table" and type(locks.IsEncounterComplete) == "function") then return false end
    return Try(locks.IsEncounterComplete, inst.mapID, encounter, inst.difficulty) == true
end

-------------------------------------------------------------------------------
-- The bosses
-------------------------------------------------------------------------------

-- The journal's instance for the one we are in: by its game map ID, else by the map the player stands on.
local function JournalInstance(inst)
    local ej = C_EncounterJournal
    local id = inst.mapID and type(ej) == "table" and Plain(Try(ej.GetInstanceForGameMap, inst.mapID)) or nil
    if (not id or id == 0) and type(EJ_GetInstanceForMap) == "function" and type(C_Map) == "table" then
        local uiMap = Plain(Try(C_Map.GetBestMapForUnit, "player"))
        id = uiMap and Plain(Try(EJ_GetInstanceForMap, uiMap)) or nil
    end
    return id ~= 0 and id or nil
end

-- EJ_GetEncounterInfoByIndex: name, description, journalEncounterID, rootSectionID, link, journalInstanceID,
-- dungeonEncounterID, instanceID (warcraft.wiki.gg and Ketho's annotations: the 7th is the ID ENCOUNTER_START gives).
local function ReadJournalBosses(journalInstance)
    local out = {}
    for i = 1, MAX_BOSSES do
        local name, _, journal, _, _, _, encounter = EJ_GetEncounterInfoByIndex(i, journalInstance)
        if type(name) ~= "string" then break end
        out[#out + 1] = { encounter = Plain(encounter), journal = Plain(journal), name = name }
    end
    return out
end

local function AddBoss(list, byNorm, encounter, name)
    local n = Norm(name)
    local b = n and byNorm[n]
    if b then
        b.encounter = b.encounter or encounter
        return b
    end
    for _, x in ipairs(list) do
        if encounter and x.encounter == encounter then return x end
    end
    if #list >= MAX_BOSSES then return nil end
    b = { encounter = encounter, name = type(name) == "string" and name or L["Boss"], killed = false }
    list[#list + 1] = b
    if n then byNorm[n] = b end
    return b
end

-- No journal: the lockout's names in order, given their IDs from this visit's pulls, the night's pulls and the
-- plans of the same name; then the bosses pulled here this visit; then the night's pulls on this difficulty.
local function FallbackBosses(inst, lock)
    local list, byNorm = {}, {}
    for _, e in ipairs(lock) do AddBoss(list, byNorm, nil, e.name) end
    for _, s in ipairs(CC.bossSeen[inst.mapID or 0] or {}) do AddBoss(list, byNorm, s.encounter, s.name) end
    for _, q in ipairs(CC.db and type(CC.db.pulls) == "table" and CC.db.pulls or {}) do
        if type(q) == "table" and q.encounter and (q.instance == nil or q.instance == inst.mapID) then
            local n = Norm(q.boss)
            if (n and byNorm[n]) or (#lock == 0 and q.difficulty == inst.difficulty) then AddBoss(list, byNorm, q.encounter, q.boss) end
        end
    end
    for _, plan in pairs(CC.db and type(CC.db.plans) == "table" and CC.db.plans or {}) do
        local n = type(plan) == "table" and plan.boss and Norm(plan.bossName)
        if n and byNorm[n] then byNorm[n].encounter = byNorm[n].encounter or plan.boss end
    end
    return list
end

-- The name ENCOUNTER_START gave a boss here (the client's language), or nil.
local function SeenName(inst, encounter)
    for _, s in ipairs(CC.bossSeen[inst.mapID or 0] or {}) do
        if s.encounter == encounter and type(s.name) == "string" then return s.name end
    end
    return nil
end

-- The rows of the built-in list (Data_<client>.lua, tools/gen-bosses.py) on this difficulty: the ones for every
-- difficulty and the ones for this one, a row for this difficulty taking the place of an every-difficulty row
-- of the same name; a difficulty with no rows of its own and none for every difficulty gets the lowest
-- difficulty's. No difficulty (a boss planned away from the instance, CC:PlanInstanceBosses): the rows for every
-- difficulty, else the lowest difficulty's.
local function BuiltinRows(inst)
    local all = type(CC.InstanceBossList) == "table" and inst.mapID and CC.InstanceBossList[inst.mapID]
    if type(all) ~= "table" then return nil end
    local want = inst.difficulty
    local any, own, lowest = false, {}, nil
    for _, r in ipairs(all) do
        if r.difficulty == nil then any = true
        elseif r.difficulty == want then own[r.name] = true
        elseif not lowest or r.difficulty < lowest then lowest = r.difficulty end
    end
    if not any and next(own) == nil then want = lowest end
    local out = {}
    for _, r in ipairs(all) do
        if (r.difficulty == nil and not own[r.name]) or (r.difficulty ~= nil and r.difficulty == want) then out[#out + 1] = r end
    end
    return out
end

-- No journal, a client CDC carries a list for: the list's bosses in the game's order (the name ENCOUNTER_START
-- gave, else the list's English one), then any other boss pulled here this visit.
local function BuiltinBosses(inst)
    local rows = BuiltinRows(inst)
    if not rows or #rows == 0 then return nil end
    local list, byNorm = {}, {}
    for _, r in ipairs(rows) do
        local id = Plain(r.id)
        if id and type(r.name) == "string" then AddBoss(list, byNorm, id, SeenName(inst, id) or r.name) end
    end
    for _, s in ipairs(CC.bossSeen[inst.mapID or 0] or {}) do AddBoss(list, byNorm, s.encounter, s.name) end
    return #list > 0 and list or nil
end

local function BuildBosses(inst)
    local lock = LockoutFor(inst)
    local bosses
    local journalInstance = type(EJ_GetEncounterInfoByIndex) == "function" and JournalInstance(inst) or nil
    if journalInstance then
        bosses = Try(ReadJournalBosses, journalInstance)
        if bosses and #bosses == 0 then bosses = nil end
    end
    local fromJournal = bosses ~= nil
    local builtin = not fromJournal and Try(BuiltinBosses, inst) or nil
    bosses = bosses or builtin or FallbackBosses(inst, lock)
    local lockKilled = {}
    for _, e in ipairs(lock) do
        if e.norm and e.killed then lockKilled[e.norm] = true end
    end
    local nightKills = {}
    if inst.kind == "raid" then
        for _, q in ipairs(CC.db and type(CC.db.pulls) == "table" and CC.db.pulls or {}) do
            if type(q) == "table" and q.success and q.encounter and q.difficulty == inst.difficulty
                and (q.instance == nil or q.instance == inst.mapID) then
                nightKills[q.encounter] = true
            end
        end
    end
    for _, b in ipairs(bosses) do
        if b.encounter and b.journal then CC.bossJournal[b.encounter] = b.journal end
        local n = Norm(b.name)
        b.killed = (b.encounter and (CC.bossKills[b.encounter] or nightKills[b.encounter]))
            or (n and lockKilled[n]) or CompleteInLock(inst, b.encounter) or false
        b.killed = b.killed and true or false
    end
    return { instanceName = inst.name, difficultyID = inst.difficulty, difficultyName = inst.difficultyName,
        mapID = inst.mapID, journalInstance = journalInstance, fromJournal = fromJournal, fromList = builtin ~= nil,
        bosses = bosses }
end

-- The instance's bosses in the journal's order (else the built-in list's, else the lockout's), each
-- { encounter, journal, name, killed },
-- or nil outside a dungeon or raid. Kept until an instance, lockout or encounter event, or another instance.
function CC:InstanceBosses()
    local inst = self:CurrentInstance()
    if not inst then
        self.bossList = nil
        return nil
    end
    local key = InstanceKey(inst)
    if self.bossList and not self.bossListDirty and self.bossListKey == key then return self.bossList end
    local list = BuildBosses(inst)
    self.bossList, self.bossListKey, self.bossListDirty = list, key, false
    return list
end

function CC:BossName(encounter)
    if not encounter then return nil end
    for _, b in ipairs(self.bossList and self.bossList.bosses or {}) do
        if b.encounter == encounter then return b.name end
    end
    local f, last = self.bossFight, self.bossLast
    if f and f.encounter == encounter and f.name then return f.name end
    if last and last.encounter == encounter and last.name then return last.name end
    local pulls = self:PullsFor(encounter)
    if pulls[#pulls] and type(pulls[#pulls].boss) == "string" then return pulls[#pulls].boss end
    for _, plan in pairs(self.db and type(self.db.plans) == "table" and self.db.plans or {}) do
        if type(plan) == "table" and plan.boss == encounter and type(plan.bossName) == "string" then return plan.bossName end
    end
    return nil
end

-- CC.nextBoss: the first boss not killed that has an encounter ID (the same table while it stays the same boss).
function CC:UpdateNextBoss()
    local list = self:InstanceBosses()
    local nb
    for _, b in ipairs(list and list.bosses or {}) do
        if not b.killed and b.encounter then
            nb = b
            break
        end
    end
    if not (nb and list) then
        self.nextBoss = nil
    elseif not (self.nextBoss and self.nextBoss.id == nb.encounter and self.nextBoss.difficulty == list.difficultyID) then
        self.nextBoss = { id = nb.encounter, difficulty = list.difficultyID, name = nb.name }
    end
    return self.nextBoss
end

-------------------------------------------------------------------------------
-- Any raid or dungeon, for planning away from it (the plan editor's instance picker)
-------------------------------------------------------------------------------

-- The client's own name for an instance map (GetRealZoneText with its map ID), or nil. A client that ignores the
-- map ID answers with the zone we stand in: that name counts only when we stand in that instance.
local function ZoneName(mapID)
    if type(GetRealZoneText) ~= "function" then return nil end
    local name = PlainName(Try(GetRealZoneText, mapID))
    if not name then return nil end
    if name == PlainName(Try(GetRealZoneText)) then
        local inst = CC:CurrentInstance()
        if not (inst and inst.mapID == mapID) then return nil end
    end
    return name
end

-- No journal (Data_<client>.lua's CC.InstanceInfo and CC.InstanceBossList): the raids, then the dungeons, each
-- by name (the client's own where it reads one, else the English one).
local function ListInstances()
    local out = {}
    for mapID, info in pairs(CC.InstanceInfo) do
        if type(mapID) == "number" and type(info) == "table" and type(info.name) == "string"
            and type(CC.InstanceBossList) == "table" and type(CC.InstanceBossList[mapID]) == "table" then
            out[#out + 1] = { id = mapID, mapID = mapID, name = ZoneName(mapID) or info.name, raid = info.raid == true }
        end
    end
    table.sort(out, function(a, b)
        if a.raid ~= b.raid then return a.raid end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

-- EJ_GetInstanceByIndex: journalInstanceID, name, ..., the 11th the game's map ID. The selected tier's raids, then
-- its dungeons, in the journal's order.
local function ReadJournalTier()
    local out = {}
    for _, raid in ipairs({ true, false }) do
        for i = 1, 100 do
            local rawID, name, _, _, _, _, _, _, _, _, mapID = EJ_GetInstanceByIndex(i, raid)
            local id = Plain(rawID)
            if not id or type(name) ~= "string" then break end
            out[#out + 1] = { id = id, journal = id, name = name, raid = raid, mapID = Plain(mapID) }
        end
    end
    return out
end

-- The journal's newest tier. Reading another tier means selecting it, which is the player's selection: never
-- while the Adventure Guide is open, and the tier and instance it had are put back after.
local function JournalInstances()
    if type(EJ_GetNumTiers) ~= "function" or type(EJ_GetInstanceByIndex) ~= "function"
        or type(EJ_GetCurrentTier) ~= "function" then return nil end
    local tier, had = Plain(Try(EJ_GetNumTiers)), Plain(Try(EJ_GetCurrentTier))
    if not (tier and tier > 0 and had) then return nil end
    local hadInstance = SelectedJournalInstance()
    if had ~= tier then
        if JournalOpen() or type(EJ_SelectTier) ~= "function" or not pcall(EJ_SelectTier, tier) then return nil end
    end
    local ok, out = pcall(ReadJournalTier)
    if had ~= tier then pcall(EJ_SelectTier, had) end
    if hadInstance and type(EJ_SelectInstance) == "function" and SelectedJournalInstance() ~= hadInstance then
        pcall(EJ_SelectInstance, hadInstance)
    end
    return ok and out or nil
end

-- The instances the plan editor can plan: { { id, name, raid, mapID, journal }, ... }, raids first; id is the map
-- ID (no journal) or the journal's instance ID. Kept once read.
function CC:PlanInstances()
    if self.planInstances then return self.planInstances end
    local list
    if type(self.InstanceInfo) == "table" then
        list = Try(ListInstances)
    else
        list = JournalInstances()
    end
    if list and #list > 0 then self.planInstances = list end
    return list or {}
end

function CC:PlanInstanceInfo(id)
    for _, inst in ipairs(id ~= nil and self:PlanInstances() or {}) do
        if inst.id == id then return inst end
    end
    return nil
end

-- A picked instance's bosses in the game's order, for no difficulty (BuiltinRows: the every-difficulty rows,
-- else the lowest difficulty's), none killed: { instanceName, mapID, journalInstance, picked = true, bosses =
-- { { encounter, journal, name } } }, or nil. The journal's bosses fill CC.bossJournal, so CC:BossAbilities knows
-- them away from the instance.
local pickedCache = {}
function CC:PlanInstanceBosses(id)
    local inst = self:PlanInstanceInfo(id)
    if not inst then return nil end
    local bosses = pickedCache[id]
    if not bosses then
        if inst.journal then
            bosses = type(EJ_GetEncounterInfoByIndex) == "function" and Try(ReadJournalBosses, inst.journal) or nil
        else
            bosses = Try(BuiltinBosses, { mapID = inst.mapID })
        end
        if not bosses or #bosses == 0 then return nil end
        if inst.journal then pickedCache[id] = bosses end
    end
    for _, b in ipairs(bosses) do
        b.killed = false
        if b.encounter and b.journal then CC.bossJournal[b.encounter] = b.journal end
    end
    return { instanceName = inst.name, mapID = inst.mapID, journalInstance = inst.journal, picked = true, bosses = bosses }
end

-------------------------------------------------------------------------------
-- The abilities, from the journal's section tree
-------------------------------------------------------------------------------

-- C_EncounterJournal.GetSectionIconFlags gives icon indices; Blizzard's journal names them
-- ENCOUNTER_JOURNAL_SECTION_FLAG<index + 1> (0 Tank Alert ... 12 Mythic Difficulty).
CC.BOSS_FLAGS = {
    [0] = "tank", [1] = "damage", [2] = "healer", [3] = "heroic", [4] = "deadly", [5] = "important",
    [6] = "interrupt", [7] = "magic", [8] = "curse", [9] = "poison", [10] = "disease", [11] = "enrage", [12] = "mythic",
}
-- the order and short tags the tooltip shows them in, and each tag's color
CC.BOSS_FLAG_TAGS = {
    { key = "tank",      text = L["Tank"],      color = { 0.45, 0.68, 1 } },
    { key = "healer",    text = L["Healer"],    color = { 0.45, 0.9, 0.55 } },
    { key = "damage",    text = L["Damage"],    color = { 1, 0.6, 0.45 } },
    { key = "deadly",    text = L["Deadly"],    color = { 1, 0.4, 0.35 } },
    { key = "important", text = L["Important"], color = { 1, 0.82, 0 } },
    { key = "interrupt", text = L["Interrupt"], color = { 0.85, 0.85, 0.85 } },
    { key = "magic",     text = L["Magic"],     color = { 0.75, 0.5, 1 } },
    { key = "curse",     text = L["Curse"],     color = { 0.75, 0.5, 1 } },
    { key = "poison",    text = L["Poison"],    color = { 0.5, 0.9, 0.3 } },
    { key = "disease",   text = L["Disease"],   color = { 0.8, 0.65, 0.3 } },
    { key = "enrage",    text = L["Enrage"],    color = { 1, 0.5, 0.2 } },
    { key = "heroic",    text = L["Heroic"],    color = { 0.85, 0.85, 0.85 } },
    { key = "mythic",    text = L["Mythic"],    color = { 0.85, 0.85, 0.85 } },
}

-- The journal's text without its markup: colors, links (their text stays), icons, line breaks, bullets and
-- the difficulty marks ("$[8,16 ... $]").
function CC:CleanJournalText(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("\r", "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
    s = s:gsub("|H.-|h%[(.-)%]|h", "%1"):gsub("|H.-|h(.-)|h", "%1")
    s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    s = s:gsub("|n", "\n")
    s = s:gsub("%$bullet;?", "- ")
    s = s:gsub("%$%[[%d,%s]*", ""):gsub("%$%]", "")
    s = s:gsub("%$@?%a+%d*", "")
    s = s:gsub("[ \t]+", " "):gsub(" *\n *", "\n"):gsub("\n\n+", "\n")
    s = s:match("^%s*(.-)%s*$")
    return s ~= "" and s or nil
end

local function SectionFlags(id)
    local flags = {}
    local list = Try(C_EncounterJournal.GetSectionIconFlags, id)
    for _, i in ipairs(type(list) == "table" and list or {}) do
        local key = CC.BOSS_FLAGS[Plain(i) or -1]
        if key then flags[key] = true end
    end
    return flags
end

-- Every section of the boss, depth first in the journal's order, its Overview text left out; one ability per
-- spell, skipping what this difficulty doesn't have.
local function WalkSections(root)
    local ej, out, seen = C_EncounterJournal, {}, {}
    local stack, walked = { root }, 0
    while #stack > 0 and walked < MAX_SECTIONS do
        walked = walked + 1
        local id = table.remove(stack)
        local info = ej.GetSectionInfo(id)
        if type(info) == "table" then
            local sibling, child = Plain(info.siblingSectionID), Plain(info.firstChildSectionID)
            if sibling and sibling > 0 then stack[#stack + 1] = sibling end
            if info.headerType ~= ABILITY_OVERVIEW then
                if child and child > 0 then stack[#stack + 1] = child end
                local spellID = Plain(info.spellID)
                if spellID and spellID > 0 and not info.filteredByDifficulty and not seen[spellID]
                    and type(info.title) == "string" and info.title ~= "" then
                    seen[spellID] = true
                    local icon = Plain(info.abilityIcon)
                    if not icon or icon == 0 then
                        local _, spellIcon = CC.Compat.GetSpellInfo(spellID)
                        icon = spellIcon
                    end
                    out[#out + 1] = { name = info.title, spellID = spellID, icon = icon or ICON_NONE,
                        flags = SectionFlags(id), description = CC:CleanJournalText(info.description), section = id }
                end
            end
        end
    end
    return out
end

local function ReadAbilities(journal, difficulty)
    local _, _, _, rawRoot, _, journalInstance = EJ_GetEncounterInfo(journal)
    local root = Plain(rawRoot)
    if not root or root == 0 then return {} end
    -- the journal answers for its selected instance and difficulty: ours while we read, then the ones it had
    local restoreInstance, restoreDifficulty
    if difficulty and difficulty > 0 and not JournalOpen() and type(EJ_SetDifficulty) == "function"
        and type(EJ_GetDifficulty) == "function" then
        local hadInstance = SelectedJournalInstance()
        local hadDifficulty = Plain(EJ_GetDifficulty())
        if journalInstance and type(EJ_SelectInstance) == "function" and hadInstance ~= journalInstance then
            EJ_SelectInstance(journalInstance)
            restoreInstance = hadInstance
        end
        local valid = type(EJ_IsValidInstanceDifficulty) ~= "function" or EJ_IsValidInstanceDifficulty(difficulty)
        if valid and Plain(EJ_GetDifficulty()) ~= difficulty then EJ_SetDifficulty(difficulty) end
        if Plain(EJ_GetDifficulty()) ~= hadDifficulty then restoreDifficulty = hadDifficulty end
    end
    local ok, out = pcall(WalkSections, root)
    if restoreInstance then pcall(EJ_SelectInstance, restoreInstance) end
    if restoreDifficulty and Plain(Try(EJ_GetDifficulty)) ~= restoreDifficulty then pcall(EJ_SetDifficulty, restoreDifficulty) end
    return ok and out or {}
end

local function Difficulty(encounter)
    local f = CC.bossFight
    if f and f.encounter == encounter then return f.difficulty end
    local inst = CC.bossList
    return inst and inst.difficultyID or nil
end

local function JournalFor(encounter)
    local journal = CC.bossJournal[encounter]
    if not journal then
        CC:InstanceBosses()
        journal = CC.bossJournal[encounter]
    end
    return journal
end

-- The boss's abilities as the Adventure Guide lists them: { { name, spellID, icon, flags = { tank, healer,
-- deadly, important, magic, ... = true }, description }, ... }, kept per boss and difficulty; nil without a journal.
function CC:BossAbilities(encounter)
    encounter = Plain(encounter)
    if not encounter or type(EJ_GetEncounterInfo) ~= "function" or type(C_EncounterJournal) ~= "table"
        or type(C_EncounterJournal.GetSectionInfo) ~= "function" then return nil end
    local difficulty = Difficulty(encounter) or 0
    local byBoss = abilityCache[encounter]
    if byBoss and byBoss[difficulty] ~= nil then return byBoss[difficulty] or nil end
    local journal = JournalFor(encounter)
    if not journal then return nil end
    -- with the Adventure Guide open the journal answers for the difficulty the player browses: not kept
    local browsing = JournalOpen()
    local list = Try(ReadAbilities, journal, difficulty)
    if list and #list == 0 then list = nil end
    if browsing then return list end
    abilityCache[encounter] = byBoss or {}
    abilityCache[encounter][difficulty] = list or false
    return list
end

-- The journal's picture of the boss (EJ_GetCreatureInfo's iconImage, a file ID), or nil.
function CC:BossPortrait(encounter)
    encounter = Plain(encounter)
    if not encounter or type(EJ_GetCreatureInfo) ~= "function" then return nil end
    if portraitCache[encounter] ~= nil then return portraitCache[encounter] or nil end
    local journal = JournalFor(encounter)
    if not journal then return nil end
    local _, _, _, _, icon = Try(EJ_GetCreatureInfo, 1, journal)
    icon = Plain(icon) or (type(icon) == "string" and icon ~= "" and icon) or nil
    if icon == 0 then icon = nil end
    portraitCache[encounter] = icon or false
    return icon
end

-------------------------------------------------------------------------------
-- Attempts: DBM's saved stats, BigWigs' stats, or CDC's own count of the night
-------------------------------------------------------------------------------

-- An ID field of a boss mod's module: a number, a list of numbers, or "123,456".
local function HasID(v, id)
    if v == nil then return false end
    if type(v) == "table" then
        for _, x in pairs(v) do
            if Plain(x) == id or tonumber(x) == id then return true end
        end
        return false
    end
    if type(v) == "string" then
        for part in v:gmatch("%d+") do
            if tonumber(part) == id then return true end
        end
        return false
    end
    return Plain(v) == id
end

-- DBM keeps per character stats on each mod (mod.stats) as <type>Pulls, <type>Kills, <type>BestTime, the
-- type from the difficulty (DBM-Core's GetCurrentInstanceDifficulty).
local DBM_TYPES = {
    [1] = "normal", [2] = "heroic", [3] = "normal", [4] = "normal25", [5] = "heroic", [6] = "heroic25",
    [7] = "lfr25", [8] = "challenge", [9] = "normal", [14] = "normal", [15] = "heroic", [16] = "mythic",
    [17] = "lfr25", [23] = "mythic", [24] = "timewalker", [33] = "timewalker", [148] = "normal",
    [173] = "normal", [174] = "heroic", [175] = "normal", [176] = "normal25",
}

local function ReadDBM(encounter, difficulty)
    local dbm = _G["DBM"]
    if type(dbm) ~= "table" or type(dbm.Mods) ~= "table" then return nil end
    local kind = DBM_TYPES[difficulty or 0] or (difficulty == nil and "normal") or nil
    if not kind then return nil end
    for _, mod in pairs(dbm.Mods) do
        if type(mod) == "table" and (HasID(mod.engageId, encounter)
            or (type(mod.combatInfo) == "table" and HasID(mod.combatInfo.eId, encounter))) then
            local stats = mod.stats
            if type(stats) == "table" then
                local pulls = Num(stats[kind .. "Pulls"])
                if pulls then
                    local kills = Num(stats[kind .. "Kills"]) or 0
                    local best = Num(stats[kind .. "BestTime"])
                    return { pulls = pulls, kills = kills, wipes = math.max(0, pulls - kills),
                        bestKill = best and best > 0 and best or nil }
                end
            end
        end
    end
    return nil
end

-- BigWigs' Statistics plugin: BigWigsStatsDB[instance map ID][journal ID (or module name)][difficulty key] =
-- { kills, wipes, best }. The module, when its core is loaded, gives the exact keys.
local BW_TYPES = {
    [1] = "normal", [2] = "heroic", [3] = "10", [4] = "25", [5] = "10h", [6] = "25h", [7] = "LFR", [8] = "mythic",
    [9] = "normal", [14] = "normal", [15] = "heroic", [16] = "mythic", [17] = "LFR", [23] = "mythic",
    [24] = "timewalk", [33] = "timewalk", [148] = "normal",
}

local function BigWigsModule(encounter)
    local core = _G["BigWigs"]
    if type(core) ~= "table" or type(core.IterateBossModules) ~= "function" then return nil end
    for _, m in core:IterateBossModules() do
        if type(m) == "table" and HasID(m.engageId, encounter) then return m end
    end
end

local function ReadBigWigs(encounter, difficulty)
    local db = _G["BigWigsStatsDB"]
    if type(db) ~= "table" then return nil end
    local journal = CC.bossJournal[encounter]
    local boss
    local m = Try(BigWigsModule, encounter)
    if m then
        local inst = db[m.instanceId]
        if type(inst) == "table" then
            local name = type(m.GetName) == "function" and Try(m.GetName, m) or nil
            boss = inst[m.journalId or false] or (name and inst[name]) or inst[encounter]
        end
    end
    if type(boss) ~= "table" then
        boss = nil
        for _, inst in pairs(db) do
            if type(inst) == "table" then
                local t = (journal and inst[journal]) or inst[encounter]
                if type(t) == "table" then boss = t; break end
            end
        end
    end
    if type(boss) ~= "table" then return nil end
    local d = boss[BW_TYPES[difficulty or 0] or false] or boss[difficulty or false]
    if type(d) ~= "table" then return nil end
    local kills, wipes = Num(d.kills) or 0, Num(d.wipes) or 0
    local best = Num(d.best)
    return { pulls = kills + wipes, kills = kills, wipes = wipes, bestKill = best and best > 0 and best or nil }
end

-- CDC's own count: the night's pulls of the boss (db.pulls), and the one going on.
local function OwnCount(encounter, difficulty)
    local pulls = CC:PullsFor(encounter, difficulty)
    local kills, best, longest = 0, nil, nil
    for _, q in ipairs(pulls) do
        local len = Num(q.length)
        if q.success then
            kills = kills + 1
            if len and (not best or len < best) then best = len end
        end
        if len and (not longest or len > longest) then longest = len end
    end
    local f = CC.bossFight
    local now = (f and f.encounter == encounter and (difficulty == nil or f.difficulty == difficulty)) and 1 or 0
    return { pulls = #pulls, kills = kills, wipes = #pulls - kills, bestKill = best, tonight = #pulls + now,
        longest = longest }
end

-- { pulls, wipes, kills, bestKill, tonight, longest, source } for the boss from the source ("dbm", "bigwigs" or
-- "cdc"; none: db.bossPart.attemptsFrom). tonight and longest are always CDC's own. Nil and why ("missing":
-- the boss mod isn't loaded; "none": it has nothing for this boss and difficulty) when a boss mod has nothing.
function CC:BossAttempts(encounter, difficulty, source)
    encounter, difficulty = Plain(encounter), Plain(difficulty)
    source = source or (self.db and self.db.bossPart and self.db.bossPart.attemptsFrom) or "cdc"
    if not encounter then return nil, "none" end
    local own = OwnCount(encounter, difficulty)
    if source ~= "dbm" and source ~= "bigwigs" then
        own.source = "cdc"
        return own
    end
    local loaded = source == "dbm" and type(_G["DBM"]) == "table" or (source == "bigwigs" and type(_G["BigWigsStatsDB"]) == "table")
    if not loaded then return nil, "missing" end
    local got = Try(source == "dbm" and ReadDBM or ReadBigWigs, encounter, difficulty)
    if type(got) ~= "table" then return nil, "none" end
    got.tonight, got.longest, got.source = own.tonight, own.longest, source
    return got
end

-------------------------------------------------------------------------------
-- The fight: who, how long, its health and stage
-------------------------------------------------------------------------------

local function ReadPercent(unit)
    if not UnitExists(unit) then return nil end
    local h, m = UnitHealth(unit), UnitHealthMax(unit)
    if m > 0 then return math.floor(h / m * 100 + 0.5) end
end

-- The boss's health in whole percent from a plain read, or nil (no boss, or the values are hidden).
function CC:BossHealthPercent(unit)
    if type(UnitHealth) ~= "function" or type(UnitHealthMax) ~= "function" then return nil end
    local pct = Try(ReadPercent, unit or "boss1")
    return type(pct) == "number" and pct or nil
end

local function NoteHealth()
    local pct = CC:BossHealthPercent("boss1")
    if pct and CC.bossFight then CC.bossFight.pct = pct end
end

function CC:OnBossEncounterStart(encounter, name, difficulty)
    encounter, difficulty = Plain(encounter), Plain(difficulty)
    if not encounter then return end
    name = PlainName(name) or self:BossName(encounter)
    self.bossFight = { encounter = encounter, difficulty = difficulty, name = name }
    self.bossStage = nil
    local inst = self:CurrentInstance()
    if inst and inst.mapID then
        local seen = self.bossSeen[inst.mapID] or {}
        self.bossSeen[inst.mapID] = seen
        local known
        for _, s in ipairs(seen) do
            if s.encounter == encounter then known = true end
        end
        if not known and #seen < MAX_BOSSES then seen[#seen + 1] = { encounter = encounter, name = name } end
    end
    if self.bossHealthTicker then self.bossHealthTicker:Cancel() end
    self.bossHealthTicker = C_Timer.NewTicker(0.5, NoteHealth)
end

function CC:OnBossEncounterEnd(encounter, name, difficulty, success)
    encounter, difficulty = Plain(encounter), Plain(difficulty)
    local won = Plain(success) == 1
    NoteHealth()
    local f = self.bossFight
    if self.bossHealthTicker then self.bossHealthTicker:Cancel(); self.bossHealthTicker = nil end
    if encounter then
        self.bossLast = { encounter = encounter, difficulty = difficulty,
            name = PlainName(name) or (f and f.name) or self:BossName(encounter),
            success = won, pct = won and 0 or (f and f.encounter == encounter and f.pct) or nil, at = GetTime(),
            zone = self.bossZoneKey }
        if won then self.bossKills[encounter] = true end
    end
    self.bossFight, self.bossStage = nil, nil
    self.bossListDirty = true
    self:UpdateNextBoss()
    if won then Try(RequestRaidInfo) end
end

-- Entering the world or another zone: a new instance (or coming back into one) forgets this visit's kills
-- and the last pull; the lockout is asked for again.
function CC:OnBossZone()
    local inst = self:CurrentInstance()
    local key = InstanceKey(inst)
    if key ~= self.bossZoneKey then
        wipe(self.bossKills)
        if key and self.bossLast and self.bossLast.zone ~= key then self.bossLast = nil end
        self.bossZoneKey = key
    end
    self.bossListDirty = true
    if inst then Try(RequestRaidInfo) end
    self:UpdateNextBoss()
end

-- The boss the part shows: the one fought, a kill for a minute after, the next boss, else the last pull's;
-- outside an instance none. encounter, difficulty, name
function CC:BossShown()
    local f, last, nb = self.bossFight, self.bossLast, self.nextBoss
    if f then return f.encounter, f.difficulty, f.name end
    if not self.bossList then return nil end
    if last and last.success and GetTime() - last.at < SHOW_KILL then return last.encounter, last.difficulty, last.name end
    if nb then return nb.id, nb.difficulty, nb.name or self:BossName(nb.id) end
    if last then return last.encounter, last.difficulty, last.name end
    return nil
end

-------------------------------------------------------------------------------
-- Boss-mod timers for an ability: lane D keeps CC.bossBars[bar text] = { due = GetTime() of the cast }
-------------------------------------------------------------------------------

-- The boss-mod name for a line ("DBM's bars"): the one attempts come from, else the one loaded.
function CC:BossModName()
    local from = self.db and self.db.bossPart and self.db.bossPart.attemptsFrom
    local dbm, bw = type(_G["DBM"]) == "table", type(_G["BigWigsLoader"]) == "table"
    if from == "bigwigs" and bw then return "BigWigs" end
    if from == "dbm" and dbm then return "DBM" end
    if dbm then return "DBM" end
    if bw then return "BigWigs" end
    return nil
end

-- The soonest bar still to come for an ability (by its spell ID, else its name against the bar's text without
-- its count): due, bar text.
function CC:BossNextCast(ability, now)
    local bars = self.bossBars
    if type(bars) ~= "table" or not ability then return nil end
    now = now or GetTime()
    local best, bestText
    for text, bar in pairs(bars) do
        local due = type(bar) == "table" and Num(bar.due)
        if due and due > now and (not best or due < best) then
            local hit = ability.spellID and Plain(bar.spellID) == ability.spellID
            if not hit and type(text) == "string" then
                local base = self:SplitTimerText(text)
                hit = ability.norm ~= nil and Norm(base) == ability.norm
            end
            if hit then best, bestText = due, text end
        end
    end
    return best, bestText
end

-------------------------------------------------------------------------------
-- The part
-------------------------------------------------------------------------------

local TOP_H, ROW_GAP, GAP = 16, 4, 9
local PORTRAIT, BAR_H, ROW_H = 40, 13, 15
local ABIL_W, INFO_MIN, INFO_MAX = 124, 96, 230
local WIDE, NARROW = 600, 290
local MAX_ONE, MAX_TWO = 8, 12
local TICK = 0.2
-- the name row, the ability rows and the health bar (its % on it) at the Looks' text size (CC:TextH,
-- Essentials.lua), read at layout time
local function TH(n) return CC:TextH(n) end

local GOLD  = { 1, 0.81, 0.42 }
local DIM   = { 0.62, 0.66, 0.74 }
local WHITE = { 1, 1, 1 }
local OK    = { 0.4, 1, 0.4 }
local BAD   = { 1, 0.4, 0.35 }
local SOON  = { 1, 0.82, 0 }

local function Color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
local function Hex(c, text)
    return string.format("|cFF%02X%02X%02X%s|r", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5), text)
end
local function Value(text) return Hex(WHITE, text) end

local function Clock(secs) return CC:LookClock(secs) end

-- The attempts line for the chosen source.
local function AttemptsText(encounter, difficulty)
    local source = CC.db and CC.db.bossPart and CC.db.bossPart.attemptsFrom or "cdc"
    local a, why = CC:BossAttempts(encounter, difficulty, source)
    local mod = source == "bigwigs" and "BigWigs" or "DBM"
    if not a then
        if why == "missing" then return string.format(L["%s isn't loaded"], mod) end
        return string.format(L["No %s count for this boss yet"], mod)
    end
    local best = a.bestKill and Clock(a.bestKill) or L["none"]
    if a.source == "dbm" then
        return string.format(L["Pulls %s"], Value(a.pulls)) .. "  " .. string.format(L["Kills %s"], Value(a.kills)) .. "  "
            .. string.format(L["Best kill %s"], Value(best)) .. "  " .. L["from DBM"]
    elseif a.source == "bigwigs" then
        return string.format(L["Wipes %s"], Value(a.wipes)) .. "  " .. string.format(L["Kills %s"], Value(a.kills)) .. "  "
            .. string.format(L["Best kill %s"], Value(best)) .. "  " .. L["from BigWigs"]
    end
    local tonight = a.tonight > 0 and string.format(L["pull %d"], a.tonight) or L["no pulls"]
    return string.format(L["Tonight %s"], Value(tonight)) .. "  "
        .. string.format(L["Longest %s"], Value(a.longest and Clock(a.longest) or L["none"])) .. "  " .. L["CDC's own count"]
end

local function ByFirstCast(x, y)
    if (x.first or 9999) ~= (y.first or 9999) then return (x.first or 9999) < (y.first or 9999) end
    return x.name < y.name
end

-- The abilities the part lists: the journal's, else the casts learned from the bars (name only).
local function FillAbilities(part, encounter, difficulty)
    local list = part.abilities
    wipe(list)
    local learned = part.learned
    wipe(learned)
    local known = encounter and CC:BossTimes(encounter, difficulty)
    for text, a in pairs(known and known.abilities or {}) do
        local n = Norm(text)
        if n and type(a) == "table" and type(a.at) == "table" then learned[n] = a end
    end
    local journal = encounter and CC:BossAbilities(encounter)
    if journal then
        for i, ab in ipairs(journal) do
            list[i] = ab
            ab.norm = ab.norm or Norm(ab.name)
        end
        part.fromJournal = true
    else
        part.fromJournal = false
        for text, a in pairs(known and known.abilities or {}) do
            if type(a) == "table" and type(a.at) == "table" then
                list[#list + 1] = { name = text, icon = ICON_NONE, flags = {}, norm = Norm(text), first = a.at[1] }
            end
        end
        table.sort(list, ByFirstCast)
    end
end

-- Which abilities get a row: those with a timer (learned or on a bar) first, the rest after, in list order.
local function PickRows(part, max)
    local shown, list = part.shown, part.abilities
    wipe(shown)
    local timed = part.timed
    wipe(timed)
    for i, ab in ipairs(list) do
        if (ab.norm and part.learned[ab.norm]) or CC:BossNextCast(ab) then timed[i] = true end
    end
    local taken = 0
    for i = 1, #list do
        if timed[i] and taken < max then shown[i] = true; taken = taken + 1 end
    end
    for i = 1, #list do
        if not timed[i] and taken < max then shown[i] = true; taken = taken + 1 end
    end
    local rows = part.rowList
    wipe(rows)
    for i = 1, #list do
        if shown[i] then rows[#rows + 1] = list[i] end
    end
    return rows
end

-- the next cast of an ability, for its row and tooltip: in a fight the bar's due, else the first learned time
local function AbilityTime(part, ab, now)
    if CC.bossFight then
        local due = CC:BossNextCast(ab, now)
        if due then return due - now, true end
        return nil
    end
    local a = ab.norm and part.learned[ab.norm]
    local first = a and Num(a.at[1])
    return first, false
end

local function ShowAbilityTip(row)
    local ab, part = row.ability, row.part
    if not ab then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine((ab.icon and string.format("|T%s:16:16:0:0|t ", tostring(ab.icon)) or "") .. ab.name, 1, 1, 1)
    local tags = {}
    for _, t in ipairs(CC.BOSS_FLAG_TAGS) do
        if ab.flags and ab.flags[t.key] then tags[#tags + 1] = Hex(t.color, t.text) end
    end
    if #tags > 0 then GameTooltip:AddLine(table.concat(tags, "  ")) end
    if ab.description then GameTooltip:AddLine(ab.description, 0.95, 0.91, 0.79, true) end
    local now, mod = GetTime(), CC:BossModName()
    local a = ab.norm and part.learned[ab.norm]
    local line
    if CC.bossFight then
        local due, text = CC:BossNextCast(ab, now)
        if due then
            line = string.format(L["Next in %s (%s)"], Clock(math.ceil(due - now)), text)
        elseif a then
            line = mod and string.format(L["No more casts on %s's timers."], mod) or L["No more casts on the boss-mod timers."]
        end
    elseif a then
        local times = {}
        for i, t in ipairs(a.at) do
            if i > 8 then times[#times + 1] = "..."; break end
            times[#times + 1] = Clock(t)
        end
        local at = table.concat(times, ", ")
        line = mod and string.format(L["Cast at %s, from %s's bars on your last pulls."], at, mod)
            or string.format(L["Cast at %s, from the boss-mod bars on your last pulls."], at)
    end
    GameTooltip:AddLine(line or L["No boss-mod timer for this one."], SOON[1], SOON[2], SOON[3], true)
    if part.fromJournal then GameTooltip:AddLine(L["Text from the Adventure Guide"], 0.5, 0.54, 0.63) end
    GameTooltip:Show()
end

local function HideTip() GameTooltip:Hide() end

local function NewRow(part)
    local row = CreateFrame("Button", nil, part)
    row:SetHeight(ROW_H - 1)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(0.33, 0.64, 1, 0.16)
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    local t = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("RIGHT", row, "RIGHT", -3, 0)
    t:SetJustifyH("RIGHT")
    name:SetPoint("RIGHT", t, "LEFT", -4, 0)
    row.icon, row.name, row.time, row.part = icon, name, t, part
    row:SetScript("OnEnter", ShowAbilityTip)
    row:SetScript("OnLeave", HideTip)
    row:Hide()
    return row
end

local Part = {}

-- Is the target the boss? Its name against the boss's, in a pcall (a hidden name is never the boss).
local function NameIs(unit, want)
    local ok, same = pcall(function()
        local n = UnitName(unit)
        return type(n) == "string" and Norm(n) == want
    end)
    return ok and same == true
end

-- With no journal picture: boss1 in the fight, else the target when it is the boss, else nothing.
local function PortraitUnit(part)
    if type(UnitExists) ~= "function" then return nil end
    if Try(UnitExists, "boss1") then return "boss1" end
    local want = part.bossNorm
    if want and Try(UnitExists, "target") and NameIs("target", want) then return "target" end
    return nil
end

-- The portrait without a journal picture: the unit's own face (SetPortraitTexture, kept round by the mask)
-- while boss1 is up or the boss is targeted, else the neutral skull. Drawn again only when its unit changes.
local function LivePortrait(part)
    local unit = PortraitUnit(part)
    if unit == part.portraitUnit and (unit == nil or not part.portraitDirty) then return end
    part.portraitUnit, part.portraitDirty = unit, false
    if unit and type(SetPortraitTexture) == "function" and pcall(SetPortraitTexture, part.portrait, unit) then return end
    part.portraitUnit = nil
    part.portrait:SetTexture(PORTRAIT_NONE)
end

-- boss1's health straight into the bar: a StatusBar takes hidden values, nothing here reads them
local function FeedBar(bar)
    bar:SetMinMaxValues(0, UnitHealthMax("boss1"))
    bar:SetValue(UnitHealth("boss1"))
end

-- The values that change in a fight: the state, the health, the attempts line now and then, the casts' times.
function Part.Update(part)
    local encounter, difficulty = part.encounter, part.difficulty
    local now, f, last = GetTime(), CC.bossFight, CC.bossLast
    local fighting = f and f.encounter == encounter
    -- the state on the right of the top line
    if not encounter then
        part.state:SetText("")
    elseif fighting then
        local clock = Clock(CC:FightTime() or 0)   -- the one fight clock (Timeline.lua)
        local stage = Plain(CC.bossStage)
        part.state:SetText(stage and (string.format(L["Phase %d"], stage) .. " · " .. clock) or clock)
        Color(part.state, WHITE)
    elseif last and last.encounter == encounter then
        if last.success then
            part.state:SetText(L["defeated"])
            Color(part.state, OK)
        else
            part.state:SetText(last.pct and string.format(L["wipe at %d%%"], last.pct) or L["wipe"])
            Color(part.state, BAD)
        end
    else
        part.state:SetText(L["not pulled"])
        Color(part.state, DIM)
    end
    -- the health: boss1's own values straight into the bar (hidden ones too), the % only from a plain read
    if part.bar:IsShown() then
        local pct
        part.bar:SetStatusBarColor(0.91, 0.29, 0.23)   -- a texture change can drop the fill's color
        if fighting and f.test then
            -- test mode's made-up boss (TestMode.lua): a plain percent, no boss1
            part.bar:SetMinMaxValues(0, 100)
            part.bar:SetValue(f.pct or 100)
            pct = f.pct
        elseif fighting then
            if not pcall(FeedBar, part.bar) then
                part.bar:SetMinMaxValues(0, 100)
                part.bar:SetValue(f.pct or 100)
            end
            pct = CC:BossHealthPercent("boss1")
        else
            pct = (last and last.encounter == encounter) and last.pct or 100
            part.bar:SetMinMaxValues(0, 100)
            part.bar:SetValue(pct or 100)
        end
        part.pct:SetText(pct and string.format("%d%%", pct) or "")
    end
    -- the attempts line, at most every 2 s (the boss mods' tables are read)
    if part.attempts:IsShown() and (not part.attemptsAt or now - part.attemptsAt >= 2 or part.attemptsFor ~= part.key) then
        part.attemptsAt, part.attemptsFor = now, part.key
        part.attempts:SetText(AttemptsText(encounter, difficulty))
    end
    if part.livePortrait and part.portrait:IsShown() then LivePortrait(part) end
    -- each ability's next cast
    for _, row in ipairs(part.rows) do
        if row:IsShown() and row.ability then
            local left, live = AbilityTime(part, row.ability, now)
            row.time:SetText(left and Clock(math.ceil(left)) or "")
            Color(row.time, (live and left <= 5) and SOON or DIM)
        end
    end
end

-- What the part is drawn for: the boss, its difficulty, and how many pulls its learned times are from (a
-- pull that teaches new times redraws it).
local function PartKey(encounter, difficulty)
    local known = encounter and CC:BossTimes(encounter, difficulty)
    return tostring(encounter) .. ":" .. tostring(difficulty) .. ":" .. tostring(known and known.pulls or 0)
end

local function Tick(part, elapsed)
    part.elapsed = (part.elapsed or 0) + elapsed
    if part.elapsed < TICK then return end
    part.elapsed = 0
    local encounter, difficulty = CC:BossShown()
    if PartKey(encounter, difficulty) ~= part.key then
        local before = part.height
        local h = part:Refresh(part.width)
        if h ~= before and type(part.onResize) == "function" then part.onResize(part, h) end
        return
    end
    Part.Update(part)
end

-- The part's own redraw reads the boss through test mode's sample while it runs (TestMode.lua), as the
-- windows' refreshes do, so its made-up fight shows here too.
local function OnTick(part, elapsed)
    if CC.sample and CC.sample.test then return CC:WithSample(Tick, part, elapsed) end
    return Tick(part, elapsed)
end

-- Lays the part out for the width; returns its height.
function Part.Refresh(part, width)
    width = math.max(tonumber(width) or part.width or 260, 120)
    part.width = width
    local opts = CC.db and CC.db.bossPart or {}
    local encounter, difficulty, name = CC:BossShown()
    part.encounter, part.difficulty = encounter, difficulty
    part.key = PartKey(encounter, difficulty)
    part.attemptsFor = nil
    local inst = CC.bossList
    -- the top line: name, difficulty, state
    if encounter then
        part.name:SetText(name or CC:BossName(encounter) or L["Boss"])
        local dname = inst and inst.difficultyID == difficulty and inst.difficultyName
            or (difficulty and Try(GetDifficultyInfo, difficulty)) or ""
        if type(dname) ~= "string" then dname = "" end
        part.diff:SetText(dname)
    else
        part.name:SetText(L["Boss"])
        local known = inst and #inst.bosses > 0
        part.diff:SetText((known and L["every boss defeated"]) or (inst and L["no bosses known here yet"]) or L["not in an instance"])
    end
    part.name:SetWidth(math.max(40, math.min(part.name:GetStringWidth() + 2, width - 110)))
    local topH, lineH, barH = TH(TOP_H), TH(ROW_H), TH(BAR_H)   -- name row, an ability's row, health bar
    if not encounter then
        part.portrait:Hide(); part.ring:Hide(); part.bar:Hide(); part.attempts:Hide(); part.hint:Hide()
        for _, row in ipairs(part.rows) do row:Hide() end
        Part.Update(part)
        part.height = topH + 2
        return part.height
    end
    -- the abilities (the list again only for another boss)
    if part.abilitiesFor ~= part.key then
        FillAbilities(part, encounter, difficulty)
        part.abilitiesFor = part.key
    end
    local wide, narrow = width >= WIDE, width < NARROW
    local rows = PickRows(part, opts.abilities ~= false and (wide and MAX_TWO or MAX_ONE) or 0)
    local hasAbil = #rows > 0
    -- no abilities known: one dim line saying where they come from
    local hint = opts.abilities ~= false and not hasAbil
    -- the portrait
    local x = 0
    local showPortrait = opts.portrait ~= false
    part.bossNorm = Norm(name or CC:BossName(encounter))
    if showPortrait then
        local tex = CC:BossPortrait(encounter)
        part.livePortrait = tex == nil
        if tex then
            part.portrait:SetTexture(tex)
        else
            part.portraitUnit, part.portraitDirty = nil, true
            part.portrait:SetTexture(PORTRAIT_NONE)
        end
        part.portrait:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -(topH + ROW_GAP))
        part.portrait:Show(); part.ring:Show()
        x = PORTRAIT + GAP
    else
        part.portrait:Hide(); part.ring:Hide(); part.livePortrait = false
    end
    -- the info column: a short health bar, then the attempts
    local beside = hasAbil and not narrow
    local abilW = (beside and not wide) and ABIL_W or 0
    local infoW
    if wide and beside then
        infoW = INFO_MAX
    else
        infoW = math.min(INFO_MAX, width - x - (beside and (abilW + GAP) or 0))
    end
    infoW = math.max(infoW, math.min(INFO_MIN, width - x))
    local top, infoH = -(topH + ROW_GAP), 0
    if opts.health ~= false then
        part.bar:ClearAllPoints()
        part.bar:SetPoint("TOPLEFT", part, "TOPLEFT", x, top - 2)
        part.bar:SetSize(infoW, barH)
        part.bar:Show()
        infoH = barH + 2 + ROW_GAP
    else
        part.bar:Hide()
    end
    if opts.attempts ~= false then
        part.attempts:ClearAllPoints()
        part.attempts:SetPoint("TOPLEFT", part, "TOPLEFT", x, top - infoH - (infoH == 0 and 2 or 0))
        part.attempts:SetWidth(infoW)
        part.attempts:Show()
        part.attempts:SetText(AttemptsText(encounter, difficulty))
        part.attemptsAt, part.attemptsFor = GetTime(), part.key
        infoH = infoH + math.max(12, part.attempts:GetStringHeight())
    else
        part.attempts:Hide()
    end
    local rowH = math.max(showPortrait and PORTRAIT or 0, infoH)
    -- the ability column: on the right, two columns when wide, under the rest when narrow
    local cols, colW, ax, ay
    if not hasAbil then
        cols = 0
    elseif narrow then
        cols, colW, ax, ay = 1, width, 0, top - rowH - ROW_GAP
    elseif wide then
        ax = x + ((opts.health ~= false or opts.attempts ~= false) and (infoW + GAP) or 0)
        cols = 2
        colW = math.floor((width - ax - GAP) / 2)
        ay = top
    else
        cols, colW, ax, ay = 1, ABIL_W, width - ABIL_W, top
    end
    local perCol = cols > 0 and math.ceil(#rows / cols) or 0
    for i, row in ipairs(part.rows) do
        local ab = rows[i]
        if ab then
            local c = math.floor((i - 1) / perCol)
            local r = (i - 1) % perCol
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", part, "TOPLEFT", ax + c * (colW + GAP), ay - r * lineH)
            row:SetSize(colW, lineH - 1)
            row.ability = ab
            row.icon:SetTexture(ab.icon or ICON_NONE)
            row.name:SetText(ab.name)
            row:Show()
        else
            row.ability = nil
            row:Hide()
        end
    end
    local abilH = perCol * lineH
    local h = topH + ROW_GAP
    if narrow then
        h = h + rowH + (cols > 0 and (ROW_GAP + abilH) or 0)
    else
        h = h + math.max(rowH, abilH)
    end
    if hint then
        part.hint:ClearAllPoints()
        part.hint:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -(h + ROW_GAP))
        part.hint:SetWidth(width)
        part.hint:SetText(L["Abilities show after a pull with DBM or BigWigs"])
        part.hint:Show()
        h = h + ROW_GAP + math.max(12, part.hint:GetStringHeight())
    else
        part.hint:Hide()
    end
    Part.Update(part)
    part.height = h + 2
    return part.height
end

local function BuildPart(parent)
    local part = CreateFrame("Frame", nil, parent)
    part.abilities, part.learned, part.shown, part.timed, part.rows, part.rowList = {}, {}, {}, {}, {}, {}
    local name = part:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -1)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    Color(name, GOLD)
    local diff = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    diff:SetPoint("LEFT", name, "RIGHT", 7, 0)
    Color(diff, DIM)
    local state = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    state:SetPoint("TOPRIGHT", part, "TOPRIGHT", 0, -2)
    state:SetJustifyH("RIGHT")
    -- the round portrait: the journal's picture (else boss1's or the target's face, else a skull) in a circle,
    -- with a gold ring
    local portrait = part:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(PORTRAIT, PORTRAIT)
    portrait:SetPoint("TOPLEFT", part, "TOPLEFT", 0, -(TOP_H + ROW_GAP))
    local mask = part:CreateMaskTexture()
    mask:SetAllPoints(portrait)
    mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    portrait:AddMaskTexture(mask)
    local ring = part:CreateTexture(nil, "BACKGROUND")
    ring:SetPoint("TOPLEFT", portrait, "TOPLEFT", -2, 2)
    ring:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", 2, -2)
    ring:SetColorTexture(0.48, 0.39, 0.13, 1)
    local ringMask = part:CreateMaskTexture()
    ringMask:SetAllPoints(ring)
    ringMask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    ring:AddMaskTexture(ringMask)
    -- the short health bar
    local bar = CreateFrame("StatusBar", nil, part)
    CC:RegisterBar(bar)   -- the Looks' bar texture (the fill's color is set again on every refresh)
    bar:SetStatusBarColor(0.91, 0.29, 0.23)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(100)
    -- the .bhp's track (corner 7) and its 1-unit black outline round it (its box-shadow, so corner 8): the kit's
    -- rounded fills; the fill itself stays square
    local edge = CC:NewRoundFill(bar, "BACKGROUND", -1, 8)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    edge:SetColor(0, 0, 0, 1)
    local track = CC:NewRoundFill(bar, "BACKGROUND", nil, 7)
    track:SetAllPoints()
    track:SetColor(0.11, 0.04, 0.04, 1)
    bar.track, bar.edge = track, edge
    local pct = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pct:SetPoint("CENTER", bar, "CENTER", 0, 0)
    -- the attempts line
    local attempts = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    attempts:SetJustifyH("LEFT")
    attempts:SetWordWrap(true)
    Color(attempts, DIM)
    -- the line where the abilities would be when none are known
    local hint = part:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    Color(hint, DIM)
    hint:Hide()
    part.name, part.diff, part.state, part.portrait, part.ring = name, diff, state, portrait, ring
    part.bar, part.pct, part.attempts, part.hint = bar, pct, attempts, hint
    for i = 1, MAX_TWO do part.rows[i] = NewRow(part) end
    part.Refresh = Part.Refresh
    part.Update = Part.Update
    part:SetScript("OnUpdate", OnTick)
    return part
end

CC.PART_BUILDERS = CC.PART_BUILDERS or {}
CC.PART_BUILDERS.boss = BuildPart

-------------------------------------------------------------------------------
-- Events, and the boss mods' stage (each only if there)
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
CC.bossEvents = ev

local function OnStage(_, _, _, stage)
    -- DBM_SetStage: event, mod, modId, stage, ...; the stage only counts in a fight
    if CC.bossFight then CC.bossStage = Plain(stage) end
end
local function OnBigWigsStage(_, _, stage)
    -- BigWigs_SetStage: message, module, stage
    if CC.bossFight then CC.bossStage = Plain(stage) end
end

function CC:HookBossStages()
    if self.bossStagesHooked then return end
    self.bossStagesHooked = true
    local dbm = _G["DBM"]
    if type(dbm) == "table" and type(dbm.RegisterCallback) == "function" then
        pcall(dbm.RegisterCallback, dbm, "DBM_SetStage", OnStage)
    end
    local bw = _G["BigWigsLoader"]
    if type(bw) == "table" and type(bw.RegisterMessage) == "function" then
        pcall(bw.RegisterMessage, ev, "BigWigs_SetStage", OnBigWigsStage)
    end
end

for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UPDATE_INSTANCE_INFO",
    "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        CC:HookBossStages()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        CC:OnBossZone()
    elseif event == "UPDATE_INSTANCE_INFO" then
        CC.bossListDirty = true
        CC:UpdateNextBoss()
    elseif event == "ENCOUNTER_START" then
        -- encounterID, encounterName, difficultyID, groupSize
        local encounter, name, difficulty = ...
        CC:OnBossEncounterStart(encounter, name, difficulty)
    elseif event == "ENCOUNTER_END" then
        -- encounterID, encounterName, difficultyID, groupSize, success
        local encounter, name, difficulty, _, success = ...
        CC:OnBossEncounterEnd(encounter, name, difficulty, success)
    elseif event == "BOSS_KILL" then
        -- encounterID, encounterName
        local encounter = CC:PlainID((...))
        if encounter then
            CC.bossKills[encounter] = true
            CC.bossListDirty = true
            CC:UpdateNextBoss()
        end
    end
end)
