-- Test mode (pass 7, RL7_SPEC section 3; the owner's marks 6 B, 7 A, 8 C, 9 C): a made-up fight plays in a
-- loop through every CDC window that is open, solo or in a group, and nothing is sent or kept.
--
-- - Start: Settings > Getting Started "Test mode" button; `/cdc test` (toggles); a "Test mode" button in the
--   panel's gear pop-up (Panel.lua calls CC:ToggleTestMode). Only out of combat (refused with a chat line).
--   Stop: the strip's Stop, `/cdc test` again, the gear's button, and by itself when combat starts
--   (PLAYER_REGEN_DISABLED), on logout, or on a /reload (CC.testMode is never saved).
-- - The fight is the look board's script (tools/look-boards/leader-proto-6/proto.src.html: MOMENTS, EV, SP,
--   PL, RAIDORDER): LOOP 45 s; the pull countdown 5..1 (the Essentials banner; the board's tab), the fight
--   clock from the pull, the boss Rethilgore's health draining (the boss part, on the board too), cooldowns
--   used at their times and counting down (main panel, timeline, lanes, strips), Torvald dead at 18 (Dead
--   list, the red badges), Lunastra's Rebirth at 24 (Battle Rez to 0 ready), Torvald back at 26, Brightmane's
--   ask at 30, the kill at 40, then over again. Party: 5 (the player as "you" in the look board's Seraphine
--   slot + Brakka, Lunastra, Brightmane, Torvald; the party frame look-alikes show the four others); Raid: 20
--   (RAIDORDER; Quill also dies at 31, as on the board). Spells are CDC's own spell IDs on this client's data (Data_*.lua): a spell the client has no row
--   for is left out (no Bloodlust on Era or Forever), and a class the client lacks plays a class it has.
-- - It is built on the tour's sample path (Tour.lua): CC.sample = { test = true, ... } holds the made-up
--   world, every window's refresh (and the panel's, the board's, the timelines', the boss part's own tick)
--   runs inside CC:WithSample, which swaps in the world's tables and methods for the length of the call only.
--   So the group's real data is never touched, and what the windows write while drawing goes nowhere.
-- - Nothing is sent: Comms.lua's send queue drops every addon message while CC.testMode is set (the one
--   guard), CC:SendChat drops every chat line and whisper, and the asks, rez calls and posts say so.
--   Nothing is kept: no plan, learned boss time, pull, kill or death is written (the world's plan and boss
--   times live in a stand-in for CC.db that exists only inside a refresh).
-- - The strip (7 A): kit-drawn (window fill, ACCENT edge, corner 6), drawn STRIP_SCALE (1.5) times its size so
--   it can't be missed (the owner's 29 Nov screenshot: too small to notice; less on a screen too narrow for it),
--   top center, moved below the board, its tab and the minimap when they overlap it, and beside the one panel (smaller there
--   if it must be, never below its own size) when the panel or its CDC tab would be under it: "Test mode" · "a made-up fight, nothing is sent to your group" · Party | Raid ·
--   the clock · Edit Mode (only where EditModeManagerFrame and CanEnterEditMode exist) · Stop.
-- - The look-alikes (9 C): CDC-drawn frames with the game's own art and layout (the game's templates are secure
--   unit buttons, so none is created): the modern party frames on Forever and Retail, the Classic party frames on
--   Era, TBC and MoP (the four others: the game's party frames never show the player), the compact raid frames on
--   every client (20 in 4 groups, laid out as Edit Mode's Groups setting says, at its raid frame size, with its
--   border, power bar, class color and name settings); with raid-style party frames on, the player and the four
--   in the raid look under the "Party" title. The made-up group, labeled "Test mode sample", health wobbling, the
--   dead grey and "Dead". Placed the way the game places its own frame (PartyFrame, CompactRaidFrameContainer):
--   out of its default spot, Edit Mode's saved anchor (systemInfo.anchorInfo: the same point and offsets, so a
--   TOPRIGHT anchor grows to the left as the game's does), the holder sized as the game's content; in the default
--   spot, the frame's own live point; only on a client without that frame, the game's default spot beside the raid
--   frame manager. Drawn only while the game shows none of its own party or raid frames with real people (solo,
--   or the player's frames hidden); while any are shown none is drawn (the real ones show where the frames sit).
--   A kind also hides while Edit Mode shows the game's own samples of it (ArePartyFramesForcedShown /
--   AreRaidFramesForcedShown, read only).
--   Edit Mode is never changed; on stop it is closed only if the strip opened it.
--
-- The API (CC.testMode is the state: a table while on, nil while off):
--   CC:TestModeOn() -> boolean
--   CC:StartTestMode(size) -> boolean: size "party" | "raid" (nil: party, or the size running); false in combat
--   CC:StopTestMode()
--   CC:ToggleTestMode() -> boolean: on after the call
--   CC:TestModeSize() -> "party" | "raid", or nil while off
--   CC:TestFightTime() -> seconds into the loop (0 to LOOP), or nil while off
--   CC:OnTestModeChanged(fn): fn(on) after every start, size change and stop (Settings, the gear)
--   CC:ToggleTestEditMode(): the strip's Edit Mode button

local L = CC.L

CC.TEST_LOOP = 45    -- the made-up fight's length in seconds; it starts over then
CC.TEST_PULL = 5     -- the pull countdown before it
CC.TEST_KILL = 40    -- the boss dies here

local LOOP, PULL, KILL = CC.TEST_LOOP, CC.TEST_PULL, CC.TEST_KILL
local TICK = 0.25
local SIZES = { party = true, raid = true }
local BOSS = "Rethilgore"          -- the look board's made-up boss
local ENCOUNTER, DIFFICULTY = 900045, 1   -- a made-up encounter ID (no client has it) on Normal
local PLAN = "Test mode"           -- the made-up plan's name (data: it never reaches db.plans)

-------------------------------------------------------------------------------
-- The script (the look board's)
-------------------------------------------------------------------------------

-- The raid in its order; the party is the first five. "Seraphine" is the look board's "you": the player.
local RAIDORDER = { "Brakka", "Lunastra", "Seraphine", "Brightmane", "Torvald", "Thalric", "Kaelra", "Liora",
    "Fenwyn", "Juniper", "Oskun", "Vexis", "Tovin", "Mirelle", "Quill", "Nyssa", "Dorran", "Isolde", "Kestrel", "Rhovan" }
local YOU = "Seraphine"
local CLASS = { Brakka = "WARRIOR", Lunastra = "DRUID", Seraphine = "PRIEST", Brightmane = "PALADIN", Torvald = "HUNTER",
    Thalric = "DEATHKNIGHT", Kaelra = "SHAMAN", Liora = "PALADIN", Fenwyn = "DRUID", Juniper = "MONK", Oskun = "EVOKER",
    Vexis = "DEMONHUNTER", Tovin = "MAGE", Mirelle = "HUNTER", Quill = "ROGUE", Nyssa = "WARLOCK", Dorran = "PALADIN",
    Isolde = "MAGE", Kestrel = "HUNTER", Rhovan = "DEATHKNIGHT" }
local ROLE = { Brakka = "TANK", Thalric = "TANK", Lunastra = "HEALER", Liora = "HEALER", Fenwyn = "HEALER", Juniper = "HEALER" }
-- a class this client doesn't have (no death knights before Wrath, ...) plays one it has
local CLASS_FROM = { DEATHKNIGHT = 30000, MONK = 50000, DEMONHUNTER = 70000, EVOKER = 100000 }
local CLASS_ELSE = { DEATHKNIGHT = "WARRIOR", MONK = "PRIEST", DEMONHUNTER = "ROGUE", EVOKER = "MAGE" }

-- The spells: base spell ID (CDC's own, Data_*.lua), owner, used at (loop seconds), the plan's call (loop
-- seconds), raid only. The look board's SP list, Lunastra's Rebirth at 24 added (its EV).
local SPELLS = {
    { 871,    "Brakka",     8,   8 },    -- Shield Wall
    { 1022,   "Brightmane", 12,  12 },   -- Blessing of Protection (MoP: Hand of Protection)
    { 29166,  "Lunastra",   15 },        -- Innervate
    { 740,    "Lunastra",   21,  21 },   -- Tranquility
    { 20484,  "Lunastra",   24 },        -- Rebirth, on Torvald
    { 186265, "Torvald" },               -- Aspect of the Turtle
    { 2825,   "Kaelra",     6,   6,  true },   -- Bloodlust
    { 98008,  "Kaelra",     27,  27, true },   -- Spirit Link Totem
    { 31821,  "Liora",      33,  33, true },   -- Aura Mastery
    { 51052,  "Thalric",    19,  nil, true },  -- Anti-Magic Zone
    { 97462,  "Brakka",     29,  29, true },   -- Rallying Cry
    { 115310, "Juniper",    nil, nil, true },  -- Revival
    { 196718, "Vexis",      nil, nil, true },  -- Darkness
    { 363534, "Oskun",      nil, nil, true },  -- Rewind
    { 102342, "Fenwyn",     14,  nil, true },  -- Ironbark
    { 80353,  "Tovin",      nil, nil, true },  -- Time Warp
    { 186265, "Mirelle",    nil, nil, true },  -- Aspect of the Turtle
    { 31224,  "Quill",      nil, nil, true },  -- Cloak of Shadows
    { 104773, "Nyssa",      nil, nil, true },  -- Unending Resolve
    { 6940,   "Dorran",     23,  nil, true },  -- Blessing of Sacrifice
    { 45438,  "Isolde",     nil, nil, true },  -- Ice Block
    { 264735, "Kestrel",    nil, nil, true },  -- Survival of the Fittest
    { 48707,  "Rhovan",     31,  nil, true },  -- Anti-Magic Shell
}

-- Rethilgore's abilities (made up): seconds into the fight of each cast.
local ABILITIES = {
    { "Soul Drain",    { 4, 16, 28 } },
    { "Rending Swipe", { 9, 21, 33 } },
    { "Dread Howl",    { 13, 30 } },
    { "Feral Leap",    { 24 } },
}

-- Who is dead at loop second t: { short name = when they died (loop seconds) }
local function DeadAt(t, raid)
    local out = {}
    if t >= 18 and t < 26 then out.Torvald = 18 end
    if raid and t >= 31 then out.Quill = 31 end
    return out
end

-- The made-up health in whole percent (the board's hpOf): i is the place in RAIDORDER from 0.
local function HealthOf(short, i, t, dead)
    if dead then return 0 end
    if short == "Torvald" and t >= 15 and t < 18 then return math.floor(40 - (t - 15) * 10 + 0.5) end
    if short == "Torvald" and t >= 26 and t < 30 then return 45 end
    if short == "Quill" and t >= 28 and t < 31 then return 20 end
    if t < PULL or t >= KILL then return 100 end
    return math.floor(80 + 16 * math.sin(t * 1.3 + i * 2.3) + 0.5)
end

local function Say(text)
    print("|cFF54a3ffCDC|r " .. text)
end

local function InCombat()
    return (CC.inCombat or (InCombatLockdown and InCombatLockdown())) and true or false
end

-------------------------------------------------------------------------------
-- The made-up group and its world
-------------------------------------------------------------------------------

local function ClassOnClient(class)
    local from = CLASS_FROM[class]
    if from and (CC.tocversion or 0) < from then return CLASS_ELSE[class] end
    return class
end

-- The group for a size: { name, short, class, role, index (0-based in RAIDORDER), you }
local function BuildGroup(size)
    local me = CC:FullName("player") or "You"
    local myShort = CC:ShortName(me)
    local _, myClass = UnitClass("player")
    local realm = me:match("%-(.+)$")
    local list = {}
    for i, short in ipairs(RAIDORDER) do
        if size ~= "raid" and i > 5 then break end
        if short == YOU then
            list[#list + 1] = { name = me, short = myShort, class = myClass or "PRIEST", role = "HEALER", index = i - 1, you = true }
        else
            list[#list + 1] = { name = realm and (short .. "-" .. realm) or short, short = short,
                class = ClassOnClient(CLASS[short]), role = ROLE[short] or "DAMAGER", index = i - 1 }
        end
    end
    return list
end

-- The scripted spells this client has for this group: { id, person, at, plan }
local function GroupSpells(group, raid)
    local byShort = {}
    for _, p in ipairs(group) do if not p.you then byShort[p.short] = p end end
    local out = {}
    for _, s in ipairs(SPELLS) do
        local p = byShort[s[2]]
        local data = CC.SpellData and CC.SpellData[s[1]]
        if p and data and data.class == p.class and (raid or not s[5]) then
            out[#out + 1] = { id = s[1], person = p, at = s[3], plan = s[4], data = data }
        end
    end
    return out
end

local function Capabilities(class)
    local caps = {}
    for _, capKey in ipairs(CC.CAPABILITY_ORDER or {}) do
        local list = CC.Providers and CC.Providers[capKey] and CC.Providers[capKey][class]
        if list then caps[capKey] = { unpack(list) } end
    end
    return caps
end

-- A stand-in for CC.db inside a refresh: the made-up plan (active) and the boss's made-up learned times, every
-- other key the real one's (writes to those go through to it, as without test mode).
local function TestDB(real, plan, times)
    local over = { plans = { [PLAN] = plan }, activePlan = PLAN, activePlans = {},
        bossTimes = { [ENCOUNTER] = { [DIFFICULTY] = times } } }
    return setmetatable({}, {
        __index = function(_, k)
            local v = over[k]
            if v ~= nil then return v end
            return real[k]
        end,
        __newindex = function(_, k, v)
            if over[k] ~= nil then over[k] = v else real[k] = v end
        end,
    })
end

-- The world at this moment: the tables the windows read (the swapped ones), the group, the dead.
local function BuildWorld(tm, now)
    local t = (now - tm.started) % LOOP
    local start = now - t
    local raid = tm.size == "raid"
    local me = CC:FullName("player")
    local d = { state = {}, roster = {}, peers = {}, stones = {}, rotations = {}, names = {}, people = tm.group,
        dead = {}, own = {}, deaths = {}, sampleDead = {}, rosterSpecs = {}, planPending = {}, bossBars = {},
        sampleCount = #tm.group, t = t, start = start }
    local deadNow = DeadAt(t, raid)
    for _, p in ipairs(tm.group) do
        d.names[p.name] = true
        if p.you then
            -- you are yourself: your own cooldowns and spellbook, as without test mode
            d.state[p.name] = CC.state and CC.state[p.name] or nil
            d.roster[p.name] = (CC.roster and CC.roster[p.name]) or { class = p.class, capabilities = Capabilities(p.class), unit = "player" }
        else
            d.peers[p.name] = { version = CC.version, client = CC:ClientTag(), proto = 2 }
            d.roster[p.name] = { class = p.class, capabilities = Capabilities(p.class) }
            d.state[p.name] = { class = p.class, spells = {} }
            local diedAt = deadNow[p.short]
            if diedAt then
                d.deaths[p.name] = start + diedAt
                d.sampleDead[p.name] = true
                d.dead[#d.dead + 1] = { name = p.name, class = p.class, role = p.role, diedAt = start + diedAt }
            end
        end
    end
    -- the spells: used at their time (loop seconds), else ready; a new loop has them all ready again
    local rows = {}
    for _, s in ipairs(tm.spells) do
        local entry = d.state[s.person.name]
        local used = s.at and t >= s.at
        entry.spells[s.id] = used and (start + s.at) or (now - s.data.duration - 1)
        if s.data.spec then d.rosterSpecs[s.person.name] = s.data.spec end
        if s.plan then rows[#rows + 1] = { spellID = s.id, player = s.person.short, at = s.plan - PULL } end
    end
    table.sort(d.dead, function(a, b) return a.diedAt < b.diedAt end)
    -- the raid's rez charges, where the client has a pool (Retail and MoP): one, gone with the Rebirth at 24
    if (CC.tocversion or 0) >= 50000 then
        local used = t >= 24
        d.rezCharges = { charges = used and 0 or 1, max = 1, nextAt = used and (start + 24 + 300) or nil, from = me, heardAt = now }
    end
    -- flask and food (the board's: 17 of 20 flasks in the raid)
    local total = #tm.group
    local counts = {}
    for key, c in pairs(CC.BuffCounts or {}) do
        local have = (key == "flask") and (raid and total - 3 or total) or total
        counts[key] = { key = key, label = c.label, name = c.name, have = have, missing = {}, unknown = {} }
    end
    d.buffs = { total = total, flask = raid and total - 3 or total, food = total, missingFlask = {}, missingFood = {}, counts = counts }
    -- the fight: the pull countdown, the clock from the pull, the boss's health, the kill
    local fighting = t >= PULL and t < KILL
    d.inEncounter = fighting
    d.encounterStart = fighting and (start + PULL) or nil
    d.encounterNow = fighting and { id = ENCOUNTER, difficulty = DIFFICULTY } or nil
    d.nextBoss = { id = ENCOUNTER, difficulty = DIFFICULTY, name = BOSS }
    d.bossStage = fighting and 1 or nil
    d.bossFight = fighting and { encounter = ENCOUNTER, difficulty = DIFFICULTY, name = BOSS, test = true,
        pct = math.max(0, math.floor((1 - (t - PULL) / (KILL - PULL)) * 100 + 0.5)) } or nil
    d.bossLast = t >= KILL and { encounter = ENCOUNTER, difficulty = DIFFICULTY, name = BOSS, success = true, pct = 0,
        at = start + KILL } or nil
    d.bossList = { instanceName = L["Test mode"], difficultyID = DIFFICULTY, difficultyName = L["Normal"],
        bosses = { { encounter = ENCOUNTER, name = BOSS, killed = t >= KILL } } }
    d.essentialsBanner = t < PULL and { pull = true, known = true, endsAt = start + PULL } or nil
    -- the boss's casts: the next of each as a boss-mod bar in the fight, and as learned times before it
    local abilities = {}
    for _, a in ipairs(ABILITIES) do
        abilities[a[1]] = { at = a[2], seen = {} }
        for i in ipairs(a[2]) do abilities[a[1]].seen[i] = 3 end
        if fighting then
            for _, at in ipairs(a[2]) do
                if at > t - PULL then
                    d.bossBars[a[1]] = { due = start + PULL + at }
                    break
                end
            end
        end
    end
    local plan = { boss = ENCOUNTER, difficulty = DIFFICULTY, bossName = BOSS, rows = rows }
    d.db = TestDB(CC.db, plan, { pulls = 3, abilities = abilities })
    -- the attempts line: every loop a pull, every loop before this one (and this one once killed) a kill
    local kills = tm.loops - ((t >= KILL) and 0 or 1)
    d.attempts = { pulls = tm.loops, kills = kills, wipes = tm.loops - kills, bestKill = KILL - PULL,
        tonight = tm.loops, longest = KILL - PULL, source = "cdc" }
    -- the look-alikes' health
    d.health = {}
    for _, p in ipairs(tm.group) do
        d.health[p.name] = HealthOf(p.you and YOU or p.short, p.index, t, d.sampleDead[p.name])
    end
    return d
end

-- The sample's stand-in methods (Tour.lua's), plus the boss's and the group's own name for "you".
local function WorldMethods(d)
    local m = CC:SampleMethods(d)
    local me = CC:FullName("player")
    -- (the sample's own answers nil for everyone; you are "player")
    rawset(m, "UnitTokenFor", function(_, name) if name == me then return "player" end return nil end)
    m.BossAttempts = function() return d.attempts end
    m.BossAbilities = function() return nil end
    m.BossPortrait = function() return nil end
    m.InstanceBosses = function() return d.bossList end
    m.UpdateNextBoss = function() return d.nextBoss end
    return m
end

local TEST_SWAPPED, TEST_METHODS = {}, {}
for _, k in ipairs(CC.SAMPLE_SWAPPED) do TEST_SWAPPED[#TEST_SWAPPED + 1] = k end
for _, k in ipairs({ "deaths", "sampleDead", "rosterSpecs", "sampleCount", "planPending", "inEncounter", "encounterStart",
    "encounterNow", "nextBoss", "bossStage", "bossFight", "bossLast", "bossList", "bossBars", "essentialsBanner", "db" }) do
    TEST_SWAPPED[#TEST_SWAPPED + 1] = k
end
for _, k in ipairs(CC.SAMPLE_METHODS) do TEST_METHODS[#TEST_METHODS + 1] = k end
for _, k in ipairs({ "BossAttempts", "BossAbilities", "BossPortrait", "InstanceBosses", "UpdateNextBoss" }) do
    TEST_METHODS[#TEST_METHODS + 1] = k
end
CC.TEST_SWAPPED, CC.TEST_METHODS = TEST_SWAPPED, TEST_METHODS

-------------------------------------------------------------------------------
-- The moments' lines (the look board's toasts), mid-screen
-------------------------------------------------------------------------------

local function SpellName(id, fallback)
    local data = CC.SpellData and CC.SpellData[id]
    if data and data.name then return data.name end
    local name = CC.Compat and CC.Compat.GetSpellInfo and CC.Compat.GetSpellInfo(id)
    return type(name) == "string" and name or fallback
end

local function BuildToast()
    if CC.testToast then return CC.testToast end
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("HIGH")
    f:SetSize(600, 50)
    f:EnableMouse(false)
    f.head = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.head:SetPoint("TOP", f, "TOP", 0, 0)
    f.small = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.small:SetPoint("TOP", f, "TOP", 0, -24)
    f:Hide()
    CC.testToast = f
    return f
end

-- soft: white, as the board's softer lines; seconds: how long it stays
local function Toast(head, small, soft, seconds)
    local f = BuildToast()
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, -math.floor((UIParent:GetHeight() or 760) * 330 / 760))
    f.head:SetText(head or "")
    if soft then f.head:SetTextColor(0.91, 0.91, 0.91) else f.head:SetTextColor(1, 0.82, 0) end
    f.small:SetText(small or "")
    f.small:SetShown(small ~= nil)
    f:Show()
    local token = {}
    f.token = token
    C_Timer.After(seconds or 2.6, function() if f.token == token then f:Hide() end end)
end

-- What happens as the fight passes a moment (the board's EV).
local MOMENTS = {
    { PULL, function() Toast(L["Pull"], nil, false, 1.2) end },
    { 18, function() Toast(string.format(L["%s has died"], "Torvald"), nil, true, 1.8) end },
    { 24, function()
        local rez = SpellName(20484, "Rebirth")
        Toast(string.format(L["%s casts %s"], "Lunastra", rez),
            string.format(L["on %s \194\183 Battle Rez %d ready"], "Torvald", 0), true, 2.2)
    end },
    { 30, function()
        local pwf = SpellName((CC.tocversion or 0) >= 50000 and 21562 or 1243, "Power Word: Fortitude")
        Toast(string.format(L["%s asks for %s"], "Brightmane", pwf), nil, true, 2.4)
    end },
    { KILL, function()
        Toast(string.format(L["%s defeated"], BOSS), L["a made-up fight \194\183 it starts over in a moment"], false, 3.4)
    end },
}
CC.TEST_MOMENTS = MOMENTS

local function Passed(a, b)
    local any = false
    for _, m in ipairs(MOMENTS) do
        if a < m[1] and b >= m[1] then
            m[2]()
            any = true
        end
    end
    return any
end

-------------------------------------------------------------------------------
-- The strip (7 A)
-------------------------------------------------------------------------------

local STRIP_H, STRIP_GAP, STRIP_PAD_L, STRIP_PAD_R, CLOCK_W = 26, 9, 11, 5, 52
-- The strip is laid out at its own size and drawn this many times larger (text, buttons and edge together);
-- on a screen too narrow for that, as large as fits with 8 to spare on each side.
local STRIP_SCALE, STRIP_MARGIN = 1.5, 8
CC.TEST_STRIP_SCALE = STRIP_SCALE

local function EditModeFrame()
    local emf = _G["EditModeManagerFrame"]
    if type(emf) == "table" and type(emf.CanEnterEditMode) == "function" then return emf end
    return nil
end

local function EditModeActive()
    local emf = EditModeFrame()
    if not (emf and type(emf.IsEditModeActive) == "function") then return false end
    local ok, on = pcall(emf.IsEditModeActive, emf)
    return ok and on == true
end

-- Does Edit Mode show the game's own samples of this kind ("party" or "raid")? Read only.
local function EditModeShows(kind)
    local emf = EditModeFrame()
    if not emf then return false end
    local fn = kind == "party" and emf.ArePartyFramesForcedShown or emf.AreRaidFramesForcedShown
    if type(fn) ~= "function" then return false end
    local ok, on = pcall(fn, emf)
    return ok and on == true
end
CC.TestEditModeShows = EditModeShows

local function FightClock(t)
    if t >= KILL then return L["defeated"] end
    if t >= PULL then return CC:LookClock(math.floor(t - PULL)) end
    return string.format(L["pull in %d"], math.max(1, math.ceil(PULL - t)))
end

local function TextW(fs)
    return math.floor((fs:GetStringWidth() or 0) + 0.5)
end

local function LayoutStrip(f)
    local x = STRIP_PAD_L
    local function Put(region, w, y)
        region:ClearAllPoints()
        region:SetPoint("LEFT", f, "LEFT", x, y or 0)
        x = x + w + STRIP_GAP
    end
    Put(f.title, TextW(f.title))
    Put(f.dot, TextW(f.dot))
    Put(f.text, TextW(f.text))
    local segW = 0
    for _, b in ipairs(f.size.buttons) do segW = math.max(segW, TextW(b.text) + 16) end
    f.size:SetWidth(segW * 2 + 3)
    Put(f.size, segW * 2 + 3)
    f.clock:SetWidth(CLOCK_W)
    Put(f.clock, CLOCK_W)
    if f.edit:IsShown() then Put(f.edit, f.edit:GetWidth()) end
    Put(f.stop, f.stop:GetWidth())
    f:SetSize(x - STRIP_GAP + STRIP_PAD_R, STRIP_H)
end

function CC:BuildTestStrip()
    if self.testStrip then return self.testStrip end
    local f = CreateFrame("Frame", "CCTestStrip", UIParent, CC.BackdropTemplate)
    f:SetSize(500, STRIP_H)
    CC:StylePanelFrame(f, 0.33, 0.64, 1)   -- the window style: dark fill, the ACCENT edge (Essentials.lua)
    f:SetFrameStrata("HIGH")
    f:SetMovable(false)
    CC:SetLookRadius(f, 6)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetText(L["Test mode"])
    f.dot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.dot:SetText("\194\183")
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetText(L["a made-up fight, nothing is sent to your group"])
    f.size = CC:NewChoiceRow(f, 100, { { "party", L["Party"] }, { "raid", L["Raid"] } },
        function() return CC:TestModeSize() end,
        function(v) CC:StartTestMode(v) end)
    f.clock = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.clock:SetJustifyH("RIGHT")
    f.edit = CC:NewButton(f, L["Edit Mode"])
    f.edit:SetScript("OnClick", function() CC:ToggleTestEditMode() end)
    f.edit:HookScript("OnEnter", function(widget)
        GameTooltip:SetOwner(widget, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Edit Mode"])
        GameTooltip:AddLine(L["Tick Party Frames or Raid Frames there to see the game's own samples (your name on each)."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.edit:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.edit:SetShown(EditModeFrame() ~= nil)
    f.stop = CC:NewButton(f, L["Stop"])
    f.stop:SetScript("OnClick", function() CC:StopTestMode() end)
    f:Hide()
    LayoutStrip(f)
    self.testStrip = f
    return f
end

-- A shown frame's left, right, top and bottom in UIParent units (top and bottom down from the screen's top).
local function Box(frame)
    if not (frame and frame.IsShown and frame:IsShown()) then return nil end
    local ok, l, r, t, b = pcall(function()
        local s = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
        if type(left) ~= "number" or type(right) ~= "number" or type(top) ~= "number" or type(bottom) ~= "number" then
            return nil
        end
        local h = UIParent:GetHeight() or 0
        return left * s, right * s, h - top * s, h - bottom * s
    end)
    if ok and l then return l, r, t, b end
    return nil
end

-- Top center, 6 down; under the board, its tab and the minimap where they are in the way (the look board's layout).
-- Where the one panel (or its CDC tab) would be under it, the strip moves into the free stretch beside the panel,
-- drawn smaller there if it must be (never below its own size; with no room even then it stays centered).
-- Sizes here are in UIParent units: the strip's own width and height times its scale.
function CC:PlaceTestStrip()
    local f = self.testStrip
    if not f then return end
    local uiW = UIParent:GetWidth() or 0
    local w = f:GetWidth() or 0
    local scale = STRIP_SCALE
    if w > 0 and uiW > 0 and w * scale > uiW - 2 * STRIP_MARGIN then
        scale = math.max(1, (uiW - 2 * STRIP_MARGIN) / w)
    end
    -- the top for a strip from sl, sw wide and sh tall: below the board, its tab and the minimap where they are
    -- in the way (the tab hangs under the board, so once below one, the next may be in the way too)
    local function TopFor(sl, sw, sh)
        local top = 6
        for _ = 1, 3 do
            for _, frame in ipairs({ self.boardFrame, self.boardTab, _G["MinimapCluster"], _G["Minimap"] }) do
                local l, r, ft, fb = Box(frame)
                if l and sl < r and sl + sw > l and ft < top + sh and fb > top then
                    top = fb + 6
                end
            end
        end
        return top
    end
    local sw = w * scale
    local sl = uiW / 2 - sw / 2
    local top = TopFor(sl, sw, STRIP_H * scale)
    -- the panel and its CDC tab, as one box
    local pl, pr, pt, pb
    for _, frame in ipairs({ self.onePanel, self.panelEdgeTab }) do
        local l, r, t, b = Box(frame)
        if l and r and t and b then
            pl, pr = math.min(pl or l, l), math.max(pr or r, r)
            pt, pb = math.min(pt or t, t), math.max(pb or b, b)
        end
    end
    if pl and sl < pr and sl + sw > pl and top < pb and top + STRIP_H * scale > pt then
        local fromL, toR
        if (pl + pr) / 2 < uiW / 2 then
            fromL, toR = pr + STRIP_MARGIN, uiW - STRIP_MARGIN
        else
            fromL, toR = STRIP_MARGIN, pl - STRIP_MARGIN
        end
        local room = toR - fromL
        if w > 0 and room >= w then
            scale = math.min(scale, room / w)
            sw = w * scale
            -- centered on the screen when that clears the panel, else just clear of it
            sl = math.max(fromL, math.min(uiW / 2 - sw / 2, toR - sw))
            top = TopFor(sl, sw, STRIP_H * scale)
        end
    end
    f:SetScale(scale)
    f:ClearAllPoints()
    -- a point's offset is in the strip's own (scaled) units
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", math.floor(sl + 0.5) / scale, -math.floor(top + 0.5) / scale)
    f.top, f.left = top, sl
end

local function RefreshStrip(tm)
    local f = CC:BuildTestStrip()
    f.clock:SetText(FightClock(tm.t or 0))
    f.size:Refresh()
    local hasEdit = EditModeFrame() ~= nil
    f.edit:SetShown(hasEdit)
    if hasEdit then f.edit:SetText(EditModeActive() and L["Close Edit Mode"] or L["Edit Mode"]) end
    LayoutStrip(f)
    f:Show()
    CC:PlaceTestStrip()
end

-------------------------------------------------------------------------------
-- The look-alikes of the game's party and raid frames (9 C)
-------------------------------------------------------------------------------

-- The game's own art and layout (Forever's UI source, Blizzard_UnitFrame / Blizzard_CompactRaidFrames /
-- Blizzard_EditMode; the art checked on all five clients against wago.tools' UiTextureAtlasMember /
-- ManifestInterfaceData), drawn with plain frames, textures and status bars: the game's templates are secure unit
-- buttons, so none is created.
-- - Party, the modern look (Forever, Retail: Mainline/PartyFrameTemplates.xml PartyMemberFrameTemplate): 120 x 53,
--   portrait 37 at 7, -6 in CircleMask, the art UI-HUD-UnitFrame-Party-PortraitOn (120 x 49) at 1, -2, the name
--   (GameFontNormalSmall, 57 x 12) at 46, -6, health 70 x 10 at 45, -19 (...-Party-PortraitOn-Bar-Health), power
--   74 x 7 at 41, -30 (UI-HUD-UnitFrame-Player-PortraitOn-Bar-<power>, as UnitFrame.lua picks it).
-- - Party, the Classic look (Era, TBC, MoP: Classic/PartyFrameTemplates.xml): 128 x 53, portrait 37 at 7, -6, a
--   black 0.5 back 72 x 20 at 45, -11, the art Interface\TargetingFrame\UI-PartyFrame (128 x 64) at 0, -2, the
--   name's bottom left at 50, 43, health and power 70 x 8 at 47, -12 and 47, -21 on UI-StatusBar (green, the
--   power's color).
-- - Both: the four OTHER members (Shared/PartyFrame.lua: MAX_PARTY_MEMBERS 4, party1..4; the game's party frames
--   never show the player), 10 apart (Shared/PartyFrame.xml's spacing, bottomPadding 2); a dead member's portrait
--   greyed (0.35) and "Dead" on the empty health bar, one at 20% or less red (PartyMemberHealthCheck); the
--   others' class circles (UI-Classes-Circles).
-- - The raid look (Shared/CompactUnitFrame.xml and .lua DefaultCompactUnitFrameSetup, every client): Edit Mode's
--   Frame Width / Height (GetRaidFrameWidth / Height: no smaller than 72 x 36); the back raidframe-hp-bg-white in
--   the health back color; health inset 1 (RaidFrame-Hp-Fill) in the class color with the Class Colors option
--   (CVar raidFramesDisplayClassColor), else the health color (raidFramesHealthBarColor); the power bar 8 tall
--   under it (_RaidFrame-Resource-Fill on _RaidFrame-Resource-Background) only with Display Power Bars
--   (raidFramesDisplayPowerBars, raidFramesDisplayOnlyHealerPowerBars: healers only), 2 below the health with
--   Display Border; the role icon 17 tall (UI-LFG-RoleIcon-<role>-Micro-GroupFinder, GetMicroIconForRole) and the
--   name (GameFontHighlightSmall) placed by the Aura Organization type (CompactUnitFrameLayoutTemplates); "Dead"
--   (GameFontDisable, scaled with the frame) a third up from the bottom.
-- - Raid-style party frames (Shared/CompactPartyFrame.lua and .xml): the player and the four, the player first
--   (CRFSort_Group) or as Sort Players By says, under the "Party" title, in PartyFrame 2 in from its left.
-- - The raid (Blizzard_CompactRaidFrames, EditModeManager.lua UpdateRaidContainerFlow): Separate Groups
--   (Vertical) each group a column of 5 under its "Group N" title, groups side by side; (Horizontal) each group a
--   row under its title, groups stacked; Combine Groups one flow of all 20 with Row Size per column (Vertical) or
--   row (Horizontal), sorted by Sort Players By. A separate group with Display Border is 8 wider and 2 taller (4
--   wider in a row), its border options_frame_child from 2 outside its first member to 2 (3 down) outside its last
--   (Shared/CompactRaidGroup.lua CompactRaidGroup_UpdateLayout).
local PARTY_GAP = 10
local PARTY_PAD_BOTTOM = 2         -- PartyFrame's bottomPadding (Shared/PartyFrame.xml)
local MODERN = { w = 120, h = 53 }
local CLASSIC = { w = 128, h = 53 }
local RAID_W, RAID_H = 72, 36      -- NATIVE_UNIT_FRAME_WIDTH / HEIGHT
local GROUP_TITLE = 14             -- CompactRaidGroupTemplate's title button (50 x 14)
local POWER_H = 8                  -- powerBarUsedHeight
local ROLE_SIZE = 17               -- the role icon (CompactUnitFrame.xml)
local GROUP_BORDER = "options_frame_child"
local ROLE_ATLAS = { TANK = "UI-LFG-RoleIcon-Tank-Micro-GroupFinder", HEALER = "UI-LFG-RoleIcon-Healer-Micro-GroupFinder",
    DAMAGER = "UI-LFG-RoleIcon-DPS-Micro-GroupFinder" }
local ROLE_ORDER = { TANK = 3, HEALER = 4, DAMAGER = 5, NONE = 6 }   -- CRFSort_Role's roleValues
local DEFAULT_X, DEFAULT_Y = 30, 160   -- the look board's spot, when the game's frames give none
local CIRCLES = "Interface\\TargetingFrame\\UI-Classes-Circles"
-- CLASS_ICON_TCOORDS as FrameXML has it, for a client that somehow lacks the global
local CIRCLE_COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
    DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
    PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 }, DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 }, MONK = { 0.49609375, 0.7421875, 0.5, 0.75 },
    DEMONHUNTER = { 0.7421875, 0.98828125, 0.5, 0.75 }, EVOKER = { 0, 0.25, 0.75, 1 },
}
-- each class's power bar: PowerBarColor's color and the modern bar's atlas part (Mainline PowerBarColorUtil.lua)
local POWER = {
    MANA = { 0, 0, 1, "Mana" }, RAGE = { 1, 0, 0, "Rage" }, ENERGY = { 1, 1, 0, "Energy" },
    FOCUS = { 1, 0.5, 0.25, "Focus" }, RUNIC_POWER = { 0, 0.82, 1, "RunicPower" },
}
local CLASS_POWER = { WARRIOR = "RAGE", ROGUE = "ENERGY", DEATHKNIGHT = "RUNIC_POWER", DEMONHUNTER = "ENERGY",
    HUNTER = "FOCUS", MONK = "ENERGY" }

local function ClassRGB(class)
    local c = CC.ClassColors and CC.ClassColors[class]
    if c then return c[1], c[2], c[3] end
    return 0.6, 0.6, 0.6
end

local function PowerOf(p)
    local token = CLASS_POWER[p.class]
    if p.class == "HUNTER" and (CC.tocversion or 0) < 40000 then token = nil end   -- mana until Cataclysm
    if p.class == "MONK" and p.role == "HEALER" then token = nil end
    return POWER[token or "MANA"]
end

-- Does this client ship this atlas? (C_Texture.GetAtlasInfo; nil where it can't say)
local function HasAtlas(atlas)
    if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
        if ok then return info ~= nil end
    end
    return nil
end

-- Does this client ship the modern party frame art? (the atlas where the client can say, else the API set)
local function ModernParty()
    local has = HasAtlas("UI-HUD-UnitFrame-Party-PortraitOn")
    if has ~= nil then return has end
    return CC.retailAPI == true
end

-- the role icon's atlas on this client, or nil (Era has no ...-Micro-GroupFinder atlases: no icon there)
local roleAtlasKnown = {}
local function RoleAtlas(role)
    local atlas = ROLE_ATLAS[role]
    if not atlas then return nil end
    if roleAtlasKnown[atlas] == nil then roleAtlasKnown[atlas] = HasAtlas(atlas) == true end
    return roleAtlasKnown[atlas] and atlas or nil
end

local function Fontish(name)
    return _G[name] and name or "GameFontHighlightSmall"
end

-- a status bar on a texture of its own (an atlas where given, else the file)
local function NewBar(parent, atlas, file)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(100)
    local tex = bar:CreateTexture(nil, "BORDER")
    if atlas then tex:SetAtlas(atlas) else tex:SetTexture(file) end
    bar:SetStatusBarTexture(tex)
    bar.tex = tex
    return bar
end

local function NewPartyFrame(holder, modern)
    local look = modern and MODERN or CLASSIC
    local f = CreateFrame("Frame", nil, holder)
    f:SetSize(look.w, look.h)
    f.look = modern and "modern" or "classic"
    f.portrait = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.portrait:SetSize(37, 37)
    f.portrait:SetPoint("TOPLEFT", f, "TOPLEFT", 7, -6)
    if modern then
        f.mask = f:CreateMaskTexture()
        f.mask:SetAtlas("CircleMask")
        f.mask:SetAllPoints(f.portrait)
        f.portrait:AddMaskTexture(f.mask)
    else
        f.back = f:CreateTexture(nil, "BACKGROUND", nil, 0)
        f.back:SetColorTexture(0, 0, 0, 0.5)
        f.back:SetSize(72, 20)
        f.back:SetPoint("TOPLEFT", f, "TOPLEFT", 45, -11)
    end
    -- the bars over the portrait and back, the art and the text over the bars (the templates' layers)
    if modern then
        f.health = NewBar(f, "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health")
        f.health:SetSize(70, 10)
        f.health:SetPoint("TOPLEFT", f, "TOPLEFT", 45, -19)
        f.power = NewBar(f, "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana")
        f.power:SetSize(74, 7)
        f.power:SetPoint("TOPLEFT", f, "TOPLEFT", 41, -30)
    else
        f.health = NewBar(f, nil, "Interface\\TargetingFrame\\UI-StatusBar")
        f.health:SetSize(70, 8)
        f.health:SetPoint("TOPLEFT", f, "TOPLEFT", 47, -12)
        f.health:SetStatusBarColor(0, 1, 0)
        f.power = NewBar(f, nil, "Interface\\TargetingFrame\\UI-StatusBar")
        f.power:SetSize(70, 8)
        f.power:SetPoint("TOPLEFT", f, "TOPLEFT", 47, -21)
        f.power:SetStatusBarColor(0, 0, 1)
    end
    f.overlay = CreateFrame("Frame", nil, f)
    f.overlay:SetAllPoints(f)
    f.overlay:SetFrameLevel((f:GetFrameLevel() or 1) + 3)
    f.art = f.overlay:CreateTexture(nil, "ARTWORK")
    if modern then
        f.art:SetAtlas("UI-HUD-UnitFrame-Party-PortraitOn", true)
        f.art:SetSize(120, 49)
        f.art:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -2)
    else
        f.art:SetTexture("Interface\\TargetingFrame\\UI-PartyFrame")
        f.art:SetSize(128, 64)
        f.art:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -2)
    end
    f.name = f.overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.name:SetJustifyH("LEFT")
    if modern then
        f.name:SetSize(57, 12)
        f.name:SetPoint("TOPLEFT", f, "TOPLEFT", 46, -6)
    else
        f.name:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 50, 43)
    end
    f.dead = f.overlay:CreateFontString(nil, "OVERLAY", Fontish("TextStatusBarText"))
    f.dead:SetPoint("CENTER", f.health, "CENTER", 0, 0)
    f.dead:SetText(L["Dead"])
    return f
end

local function NewRaidFrame(holder)
    local f = CreateFrame("Frame", nil, holder)
    f:SetSize(RAID_W, RAID_H)
    f.look = "raid"
    f.background = f:CreateTexture(nil, "BACKGROUND")
    f.background:SetAtlas("raidframe-hp-bg-white")
    f.background:SetAllPoints(f)
    f.health = NewBar(f, "RaidFrame-Hp-Fill")
    f.power = NewBar(f, "_RaidFrame-Resource-Fill")
    f.powerBack = f.power:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.powerBack:SetAtlas("_RaidFrame-Resource-Background")
    f.powerBack:SetAllPoints(f.power)
    f.overlay = CreateFrame("Frame", nil, f)
    f.overlay:SetAllPoints(f)
    f.overlay:SetFrameLevel((f:GetFrameLevel() or 1) + 3)
    f.role = f.overlay:CreateTexture(nil, "ARTWORK")
    f.role:SetSize(1, ROLE_SIZE)
    f.role:Hide()
    f.name = f.overlay:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.name:SetWordWrap(false)
    f.dead = f.overlay:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    f.dead:SetText(L["Dead"])
    -- the dead text's own size, scaled with the frame (ScaleFontString)
    local ok, face, size, flags = pcall(f.dead.GetFont, f.dead)
    if ok and type(face) == "string" and type(size) == "number" then f.deadFont = { face, size, flags } end
    return f
end

-- A group's title and border (CompactRaidGroupTemplate): CDC's plain frame
local function NewRaidGroup(holder)
    local g = CreateFrame("Frame", nil, holder)
    g.title = g:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    g.title:SetSize(50, GROUP_TITLE)
    g.border = CreateFrame("Frame", nil, holder)
    g.border.tex = g.border:CreateTexture(nil, "ARTWORK")
    g.border.tex:SetAtlas(GROUP_BORDER)
    g.border.tex:SetAllPoints(g.border)
    g:Hide()
    g.border:Hide()
    return g
end

function CC:BuildTestFrames()
    if self.testFrames then return self.testFrames end
    local holder = CreateFrame("Frame", "CCTestFrames", UIParent)
    holder:SetFrameStrata("LOW")
    holder:EnableMouse(false)
    holder:SetClampedToScreen(true)
    local modern = ModernParty()
    local look = modern and MODERN or CLASSIC
    holder:SetSize(look.w, 4 * look.h + 3 * PARTY_GAP + PARTY_PAD_BOTTOM)
    holder.label = holder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    holder.label:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 4)
    holder.label:SetText(L["Test mode sample"])
    holder.look = modern and "modern" or "classic"
    holder.party, holder.raid, holder.groups = {}, {}, {}
    for i = 1, 4 do
        local f = NewPartyFrame(holder, modern)
        f:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(i - 1) * (look.h + PARTY_GAP))
        holder.party[i] = f
    end
    for i = 1, 20 do holder.raid[i] = NewRaidFrame(holder) end
    -- the group borders over the members' bars, under their names
    local level = (holder.raid[1]:GetFrameLevel() or 1) + 2
    for g = 1, 4 do
        holder.groups[g] = NewRaidGroup(holder)
        holder.groups[g].border:SetFrameLevel(level)
    end
    holder:Hide()
    self.testFrames = holder
    return holder
end

-- Raid-style party frames on? (Edit Mode's setting where the client has Edit Mode, else the old CVar)
local function RaidStyleParty()
    local emf = _G["EditModeManagerFrame"]
    if type(emf) == "table" and type(emf.UseRaidStylePartyFrames) == "function" then
        local ok, on = pcall(emf.UseRaidStylePartyFrames, emf)
        if ok then return on == true end
    end
    local ok, v = pcall(function()
        if type(C_CVar) == "table" and type(C_CVar.GetCVar) == "function" then return C_CVar.GetCVar("useCompactPartyFrames") end
        return nil
    end)
    return ok and v == "1"
end
CC.TestRaidStyleParty = RaidStyleParty

-- Edit Mode's saved anchor for a frame out of its default spot, as EditModeSystemMixin:ApplySystemAnchor applies it
-- (Shared/EditModeSystemTemplates.lua): systemInfo.anchorInfo (and anchorInfo2), the offsets divided by the
-- frame's own scale. nil in the default spot, without systemInfo, or on any error. Read only.
local function SavedAnchor(frame)
    if type(frame) ~= "table" then return nil end
    local ok, points = pcall(function()
        local info = frame.systemInfo
        if type(info) ~= "table" or type(info.anchorInfo) ~= "table" then return nil end
        if type(frame.IsInDefaultPosition) ~= "function" or frame:IsInDefaultPosition() then return nil end
        local scale = frame:GetScale()
        if type(scale) ~= "number" or scale <= 0 then scale = 1 end
        local out = {}
        for _, a in ipairs({ info.anchorInfo, info.anchorInfo2 }) do
            local rel = a.relativeTo
            if type(rel) == "string" then rel = _G[rel] end
            if type(a.point) ~= "string" or type(rel) ~= "table" then return nil end
            out[#out + 1] = { a.point, rel, a.relativePoint or a.point, (tonumber(a.offsetX) or 0) / scale,
                (tonumber(a.offsetY) or 0) / scale }
        end
        return out
    end)
    if ok and type(points) == "table" and #points > 0 then return points end
    return nil
end

-- Does Edit Mode keep this frame's place (it has systemInfo)? Read only.
local function HasSystemInfo(frame)
    if type(frame) ~= "table" then return false end
    local ok, has = pcall(function() return type(frame.systemInfo) == "table" end)
    return ok and has == true
end

-- The frame's first live point (in the default spot the game's own anchor, e.g. TOPLEFT to the raid frame
-- manager's TOPRIGHT), its relative frame the parent when it has none. Only the first: a second would size the
-- look-alikes by the game frame's rect, which solo is not to be trusted. Read only.
local function LivePoint(frame)
    if type(frame) ~= "table" then return nil end
    local ok, points = pcall(function()
        local n = frame:GetNumPoints()
        if type(n) ~= "number" or n < 1 then return nil end
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        if type(point) ~= "string" then return nil end
        rel = rel or frame:GetParent() or UIParent
        return { { point, rel, relPoint or point, tonumber(x) or 0, tonumber(y) or 0 } }
    end)
    if ok and type(points) == "table" then return points end
    return nil
end

-- The frame Edit Mode moves for this kind, the look the game draws in it, and where the drawn frames sit in it:
-- "party" (PartyFrame), "compact" (raid-style party frames: CompactPartyFrame, a child laid out inside PartyFrame
-- (Shared/CompactPartyFrame.lua), so PartyFrame where Edit Mode keeps its place, else CompactPartyFrame itself) or
-- "raid" (CompactRaidFrameContainer). The frame is nil where the client has none. inset: true when the frame is
-- PartyFrame holding CompactPartyFrame (its paddings, PartyFrame.lua UpdatePaddingAndLayout).
local function GameFrameFor(kind)
    if kind == "raid" then
        local f = _G["CompactRaidFrameContainer"]
        return type(f) == "table" and f or nil, "raid", false
    end
    local pf = _G["PartyFrame"]
    if RaidStyleParty() then
        if HasSystemInfo(pf) then return pf, "compact", true end
        local f = _G["CompactPartyFrame"]
        return type(f) == "table" and f or nil, "compact", false
    end
    return type(pf) == "table" and pf or nil, "party", false
end

-- Edit Mode's value for a unit frame setting (index "Party" or "Raid", the setting's Enum name), or nil where the
-- client has no Edit Mode or it can't say. Read only, inside a pcall.
local function EditModeSetting(index, setting)
    local emf = _G["EditModeManagerFrame"]
    if not (type(emf) == "table" and type(emf.GetSettingValue) == "function") then return nil end
    local ok, v = pcall(function()
        return emf:GetSettingValue(Enum.EditModeSystem.UnitFrame, Enum.EditModeUnitFrameSystemIndices[index],
            Enum.EditModeUnitFrameSetting[setting])
    end)
    if ok and type(v) == "number" then return v end
    return nil
end

-- An enum's values as the client has them, else (missing, or not one value per name) the ones Forever's
-- Blizzard_APIDocumentation lists. defaults: { name = value }
local function EnumValues(enum, defaults)
    local out, seen = {}, {}
    for key in pairs(defaults) do
        local ok, v = pcall(function() return Enum[enum][key] end)
        if not (ok and type(v) == "number") or seen[v] then return defaults end
        out[key], seen[v] = v, true
    end
    return out
end

local function CVar(name)
    local ok, v = pcall(function()
        if type(C_CVar) == "table" and type(C_CVar.GetCVar) == "function" then return C_CVar.GetCVar(name) end
        return nil
    end)
    if ok and type(v) == "string" then return v end
    return nil
end

-- a CVar as the game's CVarCallbackRegistry:GetCVarValueBool reads it; the default where the client lacks it
local function CVarOn(name, default)
    local v = CVar(name)
    if v == nil then return default end
    return v == "1"
end

-- a color CVar's "AARRGGBB" (ColorMixin:GenerateHexColor) or "RRGGBB" as r, g, b
local function HexRGB(s)
    if type(s) ~= "string" then return nil end
    local hex = s:match("^%x%x(%x%x%x%x%x%x)$") or s:match("^(%x%x%x%x%x%x)$")
    if not hex then return nil end
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end

-- one of the game's color globals (a ColorMixin) as r, g, b
local function GameRGB(name)
    local c = _G[name]
    if type(c) ~= "table" or type(c.GetRGB) ~= "function" then return nil end
    local ok, r, g, b = pcall(c.GetRGB, c)
    if ok and type(r) == "number" then return { r, g, b } end
    return nil
end

-- The raid look's size: Edit Mode's width and height for that frame (no smaller than the game's 72 x 36, as
-- GetRaidFrameWidth / Height have it), else 72 x 36. index: "Raid" or "Party".
local function RaidSize(index)
    local w, h = EditModeSetting(index, "FrameWidth"), EditModeSetting(index, "FrameHeight")
    w = (w and w >= RAID_W) and w or RAID_W
    h = (h and h >= RAID_H) and h or RAID_H
    return w, h
end

-- How the raid's groups are drawn (Enum.RaidGroupDisplayType): Edit Mode's setting, else its own
-- ShouldRaidFrameShowSeparateGroups, else (no Edit Mode) one flow of columns of 5 (the old look).
local function RaidGroupDisplay(D)
    local v = EditModeSetting("Raid", "RaidGroupDisplayType")
    if v then return v end
    local emf = _G["EditModeManagerFrame"]
    if type(emf) == "table" and type(emf.ShouldRaidFrameShowSeparateGroups) == "function" then
        local ok, on = pcall(emf.ShouldRaidFrameShowSeparateGroups, emf)
        if ok then return on == true and D.SeparateGroupsVertical or D.CombineGroupsVertical end
    end
    return D.CombineGroupsVertical
end

-- Everything the game reads to draw its raid-look frames for this index ("Raid" or "Party"), read only.
local function RaidLook(index)
    local D = EnumValues("RaidGroupDisplayType", { SeparateGroupsVertical = 0, SeparateGroupsHorizontal = 1,
        CombineGroupsVertical = 2, CombineGroupsHorizontal = 3 })
    local A = EnumValues("RaidAuraOrganizationType", { Legacy = 0, BuffsTopDebuffsBottom = 1, BuffsRightDebuffsLeft = 2 })
    local S = EnumValues("SortPlayersBy", { Role = 0, Group = 1, Alphabetical = 2 })
    local look = { index = index }
    look.w, look.h = RaidSize(index)
    look.border = EditModeSetting(index, "DisplayBorder") == 1
    local aura = EditModeSetting(index, "AuraOrganizationType")
    look.aura = (aura and aura > 0) and aura or A.Legacy
    look.auraTop, look.auraRight = A.BuffsTopDebuffsBottom, A.BuffsRightDebuffsLeft
    look.power = CVarOn("raidFramesDisplayPowerBars", true)
    look.healerPower = CVarOn("raidFramesDisplayOnlyHealerPowerBars", false)
    look.classColors = CVarOn("raidFramesDisplayClassColor", true)
    look.healthRGB = HexRGB(CVar("raidFramesHealthBarColor")) or GameRGB("COMPACT_UNIT_FRAME_FRIENDLY_HEALTH_COLOR")
        or { 0, 1, 0 }
    look.bgRGB = HexRGB(CVar("raidFramesHealthBarColorBG")) or GameRGB("COMPACT_UNIT_FRAME_FRIENDLY_HEALTH_COLOR_BG")
        or { 0.1, 0.1, 0.1 }
    local display
    if index == "Raid" then
        display = RaidGroupDisplay(D)
        local rows = EditModeSetting("Raid", "RowSize")
        look.rowSize = (rows and rows >= 1) and math.floor(rows) or 5
    else
        display = EditModeSetting("Party", "UseHorizontalGroups") == 1 and D.SeparateGroupsHorizontal
            or D.SeparateGroupsVertical
    end
    look.separate = display == D.SeparateGroupsVertical or display == D.SeparateGroupsHorizontal
    look.horizontal = display == D.SeparateGroupsHorizontal or display == D.CombineGroupsHorizontal
    look.display = display
    look.sort = EditModeSetting(index, "SortPlayersBy") or S.Group
    look.sortRole, look.sortName = S.Role, S.Alphabetical
    look.key = table.concat({ index, look.w, look.h, tostring(look.border), look.aura, tostring(look.power),
        tostring(look.healerPower), display, look.rowSize or 0, look.sort }, ":")
    return look
end

-- The made-up people in the order the game would show them: Sort Players By (CRFSort_Role: tanks, healers,
-- damage, then by name; CRFSort_Alphabetical; CRFSort_Group: the raid's order, in a party the player first)
local function Sorted(people, look, raid)
    local list = {}
    for i, p in ipairs(people) do list[i] = p end
    if look.sort == look.sortRole or look.sort == look.sortName then
        local byRole = look.sort == look.sortRole
        table.sort(list, function(a, b)
            if byRole then
                local ra, rb = ROLE_ORDER[a.role] or 6, ROLE_ORDER[b.role] or 6
                if ra ~= rb then return ra < rb end
            end
            if a.short ~= b.short then return a.short < b.short end
            return a.index < b.index
        end)
    elseif not raid then
        table.sort(list, function(a, b)
            if a.you ~= b.you then return a.you == true end
            return a.index < b.index
        end)
    end
    return list
end

local function GroupTitle(n)
    if n == 0 then return type(_G["PARTY"]) == "string" and _G["PARTY"] or L["Party"] end
    local fmt = type(_G["GROUP_NUMBER"]) == "string" and _G["GROUP_NUMBER"] or L["Group %d"]
    return string.format(fmt, n)
end

-- A frame's top left in UIParent units (y down from the screen's top), when the game can say.
local function TopLeftOf(frame)
    if type(frame) ~= "table" or type(frame.GetLeft) ~= "function" then return nil end
    local ok, x, y = pcall(function()
        local left, top = frame:GetLeft(), frame:GetTop()
        if type(left) ~= "number" or type(top) ~= "number" then return nil end
        local s = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        return left * s, (UIParent:GetHeight() or 0) - top * s
    end)
    if ok and x then return x, y end
    return nil
end

-- Where the look-alikes go when the client has no frame of the kind: the game's default spot (Edit Mode's
-- preset: beside the raid frame manager's top right), else the look board's; on the screen.
local function FallbackSpot(kind)
    local x, y
    local manager = _G["CompactRaidFrameManager"]
    local ok, mx, my = pcall(function()
        if type(manager) ~= "table" then return nil end
        local right, top = manager:GetRight(), manager:GetTop()
        if type(right) ~= "number" or type(top) ~= "number" then return nil end
        local s = (manager:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        return right * s, (UIParent:GetHeight() or 0) - top * s + (kind == "party" and 7 or 5)
    end)
    if ok and mx then x, y = mx, my end
    x, y = x or DEFAULT_X, y or DEFAULT_Y
    local uw, uh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local holder = CC.testFrames
    local w, h = holder and holder:GetWidth() or 0, holder and holder:GetHeight() or 0
    x = math.max(0, math.min(x, uw - w))
    y = math.max(16, math.min(y, uh - h))
    return x, y
end

-- Where the look-alikes of this kind sit (UIParent units, y down): their own top left while they show as this
-- kind, else the game's own frame's top left, else the fallback spot.
function CC:TestFramesSpot(kind)
    kind = kind == "raid" and "raid" or "party"
    local holder = self.testFrames
    if holder and holder:IsShown() and holder.kind == kind then
        local x, y = TopLeftOf(holder)
        if x then return x, y end
    end
    local frame = GameFrameFor(kind)
    if frame then
        local x, y = TopLeftOf(frame)
        if x then return x, y end
    end
    return FallbackSpot(kind)
end

-- A raid-look frame laid out as DefaultCompactUnitFrameSetup does for its size, the border setting, the power bar
-- settings and the person's role, and the Aura Organization type's name and role places
-- (CompactUnitFrameLayoutTemplates). Done again only when one of them changes.
local function SetUpRaidFrame(f, look, role)
    local roleAtlas = RoleAtlas(role)
    local showPower = look.power and (not look.healerPower or role == "HEALER")
    local key = look.key .. ":" .. tostring(role) .. ":" .. tostring(roleAtlas)
    if f.setupKey == key then return end
    f.setupKey = key
    local w, h = look.w, look.h
    f:SetSize(w, h)
    local used = showPower and POWER_H or 0
    f.health:ClearAllPoints()
    f.health:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    f.health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1 + used)
    f.power:ClearAllPoints()
    if showPower then
        f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, look.border and -2 or 0)
        f.power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    end
    f.power:SetShown(showPower)
    f.showPower = showPower
    -- the role icon: 17 tall, as wide while shown, 1 wide while hidden (UnitFrameUtil UpdateUnitFrameRoleIcon)
    local roleW = roleAtlas and ROLE_SIZE or 1
    f.role:ClearAllPoints()
    f.role:SetSize(roleW, ROLE_SIZE)
    if roleAtlas then f.role:SetAtlas(roleAtlas) end
    f.role:SetShown(roleAtlas ~= nil)
    f.roleAtlas = roleAtlas
    f.name:ClearAllPoints()
    if look.aura == look.auraRight then
        f.role:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -2)
        f.name:SetPoint("TOPLEFT", f, "TOPLEFT", roleW + 3, -3)
        f.name:SetPoint("TOPRIGHT", f, "TOPRIGHT", -roleW - 3, -3)
        f.name:SetJustifyH("CENTER")
    elseif look.aura == look.auraTop then
        f.role:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -2)
        f.name:SetPoint("CENTER", f, "CENTER", 0, 0)
        f.name:SetJustifyH("CENTER")
    else
        f.role:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -2)
        f.name:SetPoint("TOPLEFT", f.role, "TOPRIGHT", 0, -1)
        f.name:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
        f.name:SetJustifyH("LEFT")
    end
    -- "Dead" a third up, its font scaled with the frame (componentScale)
    local scale = math.min(h / RAID_H, w / RAID_W)
    if f.deadFont then
        pcall(f.dead.SetFont, f.dead, f.deadFont[1], f.deadFont[2] * scale, f.deadFont[3])
        f.dead:SetHeight(f.deadFont[2] * scale)
    end
    f.dead:ClearAllPoints()
    f.dead:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, h / 3 - 2)
    f.dead:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, h / 3 - 2)
end

-- A group's place in the holder (x, y down) and the members' places, as CompactRaidGroup_UpdateLayout lays it out
local function PlaceGroup(holder, g, n, x, y, look, members, first)
    local w, h = look.w, look.h
    local gw, gh
    g:ClearAllPoints()
    g.title:ClearAllPoints()
    if look.horizontal then
        gw, gh = 5 * w + (look.border and 4 or 0), GROUP_TITLE + h
        g.title:SetPoint("TOPLEFT", g, "TOPLEFT", 0, 0)
        for i = 1, members do
            local f = holder.raid[first + i - 1]
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", holder, "TOPLEFT", x + (i - 1) * w, -(y + GROUP_TITLE))
        end
    else
        gw, gh = w + (look.border and 8 or 0), GROUP_TITLE + 5 * h + (look.border and 2 or 0)
        g.title:SetPoint("TOP", g, "TOP", 0, 0)
        for i = 1, members do
            local f = holder.raid[first + i - 1]
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", holder, "TOPLEFT", x + (gw - w) / 2, -(y + GROUP_TITLE + (i - 1) * h))
        end
    end
    g:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
    g:SetSize(gw, gh)
    g.title:SetText(GroupTitle(n))
    g:Show()
    g.border:ClearAllPoints()
    if look.border and members > 0 then
        g.border:SetPoint("TOPLEFT", holder.raid[first], "TOPLEFT", -2, 2)
        g.border:SetPoint("BOTTOMRIGHT", holder.raid[first + members - 1], "BOTTOMRIGHT", 2, -3)
        g.border:Show()
    else
        g.border:Hide()
    end
    return gw, gh
end

-- The look-alikes for a kind and look: the frames shown, sized and placed, the holder sized round them exactly as
-- the game's frame would be (so an anchor on its right or bottom grows the way the game's does). holder.order is
-- who is in each raid-look frame.
local function LayoutFrames(holder, style, people, inset)
    if style == "party" then
        for _, g in ipairs(holder.groups) do g:Hide(); g.border:Hide() end
        if holder.layout ~= "party" then
            local look = holder.party[1].look == "modern" and MODERN or CLASSIC
            holder:SetSize(look.w, 4 * look.h + 3 * PARTY_GAP + PARTY_PAD_BOTTOM)
        end
        holder.layout = "party"
        holder.raidLook = nil
        return
    end
    local look = RaidLook(style == "compact" and "Party" or "Raid")
    holder.raidLook = look
    local key = style .. ":" .. look.key .. ":" .. tostring(inset) .. ":" .. tostring(people) .. ":" .. #people
    if holder.layout == key then return end
    holder.layout = key
    for _, g in ipairs(holder.groups) do g:Hide(); g.border:Hide() end
    -- PartyFrame's paddings round CompactPartyFrame (PartyFrame.lua UpdatePaddingAndLayout)
    local left, right, bottom = 0, 0, 0
    if inset then
        left, right, bottom = 2, 2, PARTY_PAD_BOTTOM
        if look.horizontal and look.border then left, right = 6, 0 end
    end
    local order, cw, ch = {}, 0, 0
    if style == "compact" then
        order = Sorted(people, look, false)
        cw, ch = PlaceGroup(holder, holder.groups[1], 0, left, 0, look, #order, 1)
    elseif look.separate then
        -- the raid's groups of 5 in the raid's order, each under its title, side by side or stacked
        for i, p in ipairs(people) do order[i] = p end
        local x, y = 0, 0
        for n = 1, math.ceil(#order / 5) do
            local members = math.min(5, #order - (n - 1) * 5)
            local gw, gh = PlaceGroup(holder, holder.groups[n], n, x, y, look, members, (n - 1) * 5 + 1)
            if look.horizontal then
                y = y + gh
                cw = math.max(cw, gw)
                ch = y
            else
                x = x + gw
                cw = x
                ch = math.max(ch, gh)
            end
        end
    else
        -- combined: one flow, Row Size a column (vertical) or a row (horizontal)
        order = Sorted(people, look, true)
        local rows = look.rowSize or 5
        for i = 1, #order do
            local line, at = math.floor((i - 1) / rows), (i - 1) % rows
            local col, row = line, at
            if look.horizontal then col, row = at, line end
            local f = holder.raid[i]
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", holder, "TOPLEFT", col * look.w, -row * look.h)
            cw = math.max(cw, (col + 1) * look.w)
            ch = math.max(ch, (row + 1) * look.h)
        end
    end
    holder.order = order
    holder:SetSize(left + cw + right, ch + bottom)
end

-- how full the made-up power bars are: rage and runic power low, the rest high
local function PowerFill(pw)
    if pw[4] == "Rage" then return 25 end
    if pw[4] == "RunicPower" then return 40 end
    return 85
end

local function SetPortrait(f, p)
    if f.portraitFor == p.name then return end
    f.portraitFor = p.name
    f.portrait:SetTexCoord(0, 1, 0, 1)
    if p.you and type(SetPortraitTexture) == "function" and pcall(SetPortraitTexture, f.portrait, "player") then
        f.portraitKind = "player"
        return
    end
    local coords = _G["CLASS_ICON_TCOORDS"]
    local c = (type(coords) == "table" and coords[p.class]) or CIRCLE_COORDS[p.class] or CIRCLE_COORDS.WARRIOR
    f.portrait:SetTexture(CIRCLES)
    f.portrait:SetTexCoord(c[1], c[2], c[3], c[4])
    f.portraitKind = "class"
end

local function PaintParty(f, p, d)
    local dead = d.sampleDead[p.name] == true
    local hp = dead and 0 or (d.health[p.name] or 100)
    SetPortrait(f, p)
    -- PartyMemberHealthCheck: dead grey, low red
    if dead then
        f.portrait:SetVertexColor(0.35, 0.35, 0.35, 1)
    elseif hp > 0 and hp <= 20 then
        f.portrait:SetVertexColor(1, 0, 0)
    else
        f.portrait:SetVertexColor(1, 1, 1, 1)
    end
    f.name:SetText(p.short)
    f.health:SetValue(hp)
    local pw = PowerOf(p)
    if f.look == "modern" then
        if f.powerKind ~= pw[4] then
            f.power.tex:SetAtlas("UI-HUD-UnitFrame-Player-PortraitOn-Bar-" .. pw[4])
            f.powerKind = pw[4]
        end
    else
        f.power:SetStatusBarColor(pw[1], pw[2], pw[3])
    end
    f.power:SetValue(dead and 0 or PowerFill(pw))
    f.dead:SetShown(dead)
    f.isDead = dead
end

-- CompactUnitFrame_UpdateHealthColor / UpdateStatusText for a player: the class color (or the health color), the
-- back's color, "Dead" while dead
local function PaintRaid(f, p, d, look)
    SetUpRaidFrame(f, look, p.role)
    local dead = d.sampleDead[p.name] == true
    local hp = dead and 0 or (d.health[p.name] or 100)
    if look.classColors then
        f.health:SetStatusBarColor(ClassRGB(p.class))
    else
        f.health:SetStatusBarColor(look.healthRGB[1], look.healthRGB[2], look.healthRGB[3])
    end
    f.background:SetVertexColor(look.bgRGB[1], look.bgRGB[2], look.bgRGB[3])
    f.health:SetValue(hp)
    if f.showPower then
        local pw = PowerOf(p)
        f.power:SetStatusBarColor(pw[1], pw[2], pw[3])
        f.power:SetValue(dead and 0 or PowerFill(pw))
    end
    f.name:SetText(p.short)
    f.dead:SetShown(dead)
    f.isDead = dead
end

-- Whether the game shows any of its own party or raid frames with real people in them (wow-ui-source, every
-- client: Blizzard_UnitFrame Shared/PartyFrame.lua's member frames PartyFrame.MemberFrame1..4 for party1..4,
-- Shared/CompactPartyFrame.xml's CompactPartyFrame, Blizzard_CompactRaidFrames' CompactRaidFrameContainer;
-- Shared/GroupFrameVisibility.lua shows them in a group or while Edit Mode forces its samples). Solo, whatever
-- shows is Edit Mode's samples, never real people. Read only, inside a pcall.
local function GameGroupFramesShown()
    local ok, shown = pcall(function()
        if not IsInGroup() then return false end
        local pf = _G["PartyFrame"]
        if type(pf) == "table" then
            for i = 1, 4 do
                local m = pf["MemberFrame" .. i]
                if type(m) == "table" and m:IsVisible() and UnitExists("party" .. i) then return true end
            end
        end
        for _, name in ipairs({ "CompactPartyFrame", "CompactRaidFrameContainer" }) do
            local f = _G[name]
            if type(f) == "table" and f:IsVisible() then return true end
        end
        return false
    end)
    return ok and shown == true
end
CC.TestGameGroupFramesShown = GameGroupFramesShown

local function AnchorTo(holder, points)
    holder:ClearAllPoints()
    for _, p in ipairs(points) do
        if not pcall(holder.SetPoint, holder, p[1], p[2], p[3], p[4], p[5]) then
            holder:ClearAllPoints()
            return false
        end
    end
    return true
end

-- The holder's place, the way the game places its own frame (anchoring CDC's plain frame to the game's changes
-- nothing of the game's): out of its default spot, Edit Mode's saved anchor (the same point, relative frame,
-- relative point and offsets: a TOPRIGHT or BOTTOM anchor grows the way the game's frames do); in its default
-- spot or without systemInfo, the frame's own live point; else pinned TOPLEFT to its TOPLEFT; else the fallback
-- spot. Scaled as the game frame is against UIParent (Edit Mode's Frame Size). holder.placedBy says which.
local function PlaceFrames(holder, kind, gameFrame)
    holder:ClearAllPoints()
    if gameFrame then
        local ok, s = pcall(function() return gameFrame:GetEffectiveScale() / UIParent:GetEffectiveScale() end)
        holder:SetScale((ok and type(s) == "number" and s > 0.2 and s < 5) and s or 1)
        local saved = SavedAnchor(gameFrame)
        if saved and AnchorTo(holder, saved) then
            holder.pinnedTo, holder.placedBy = gameFrame, "saved"
            return
        end
        local live = LivePoint(gameFrame)
        if live and AnchorTo(holder, live) then
            holder.pinnedTo, holder.placedBy = gameFrame, "live"
            return
        end
        if pcall(holder.SetPoint, holder, "TOPLEFT", gameFrame, "TOPLEFT", 0, 0) then
            holder.pinnedTo, holder.placedBy = gameFrame, "pin"
            return
        end
    end
    holder:ClearAllPoints()
    holder:SetScale(1)
    holder.pinnedTo, holder.placedBy = nil, "spot"
    local x, y = FallbackSpot(kind)
    holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
end

local function RefreshFrames(tm, d)
    local holder = CC:BuildTestFrames()
    local kind = tm.size == "raid" and "raid" or "party"
    -- the game shows its own party or raid frames with real people: those show where the frames sit, so no
    -- look-alike is drawn over them (solo, or the player's frames hidden: the look-alike draws)
    if GameGroupFramesShown() then
        holder:Hide()
        holder.hiddenBy = "game"
        return
    end
    -- the game's own samples of this kind are up in Edit Mode: they show instead
    if EditModeShows(kind) then
        holder:Hide()
        holder.hiddenBy = kind
        return
    end
    holder.hiddenBy = nil
    local gameFrame, style, inset = GameFrameFor(kind)
    LayoutFrames(holder, style, tm.group, inset)
    PlaceFrames(holder, kind, gameFrame)
    -- the party look: the four others, never the player (the game's party frames are party1..4)
    local others = {}
    if style == "party" then
        for _, p in ipairs(tm.group) do if not p.you then others[#others + 1] = p end end
    end
    for i, f in ipairs(holder.party) do
        local p = others[i]
        if p then PaintParty(f, p, d); f:Show() else f:Hide() end
    end
    local order = style ~= "party" and holder.order or {}
    for i, f in ipairs(holder.raid) do
        local p = order[i]
        if p then PaintRaid(f, p, d, holder.raidLook); f:Show() else f:Hide() end
    end
    holder.kind, holder.style = kind, style
    holder:Show()
end

-------------------------------------------------------------------------------
-- Edit Mode (the strip's button): opened only out of combat, never changed, closed on stop only if we opened it
-------------------------------------------------------------------------------

function CC:ToggleTestEditMode()
    local tm = self.testMode
    local emf = EditModeFrame()
    if not (tm and emf) then return false end
    if InCombat() then
        Say(L["Edit Mode can't open in a fight."])
        return false
    end
    if EditModeActive() then
        HideUIPanel(emf)
        tm.openedEditMode = nil
    else
        local ok, can = pcall(emf.CanEnterEditMode, emf)
        if not (ok and can) then
            Say(L["The game can't open Edit Mode just now."])
            return false
        end
        ShowUIPanel(emf)
        tm.openedEditMode = true
    end
    if self.testStrip then RefreshStrip(tm) end
    return true
end

-------------------------------------------------------------------------------
-- Running it
-------------------------------------------------------------------------------

-- the windows that show it: each window's own refresh, and the panel, the board and the timelines around them
local WINDOW_REFRESH = {}
for _, w in ipairs(CC.WINDOWS or {}) do WINDOW_REFRESH[w.refresh or "RefreshRows"] = w end
local HOST_REFRESH = { "RefreshOnePanel", "LayoutOnePanel", "RefreshBoard", "RefreshTimelines" }
-- what would reach the group or a player: each says nothing was sent (Post ready and the plan notices go
-- through CC:SendChat and the send queue, whose guards drop them)
-- SendPlanNotices is held, not run: run through SendChat it would empty CC.planNotices and a real notice made while
-- test mode is on would be lost; held, the notices wait and go with the next send after it stops.
local NOT_SENT = { CallRez = false, RequestRez = false, AskForMana = false, AskForCooldown = false,
    PostBuffMissing = false, SendPlanNotices = false }

local function NothingSent()
    Say(L["Test mode is on, so nothing was sent."])
end

-- In Separate a window shows the fight only while it is on (an off one stays off); in the one panel the panel
-- says which parts show.
local function WindowShows(w)
    if CC.OnePanelMode and CC:OnePanelMode() then return true end
    return CC:WindowIsOn(w) and true or false
end

local function Install(tm)
    local s = { test = true, wrapped = {}, swapped = TEST_SWAPPED, methodNames = TEST_METHODS }
    s.data = BuildWorld(tm, GetTime())
    s.methods = WorldMethods(s.data)
    local function wrap(name, make)
        local orig = CC[name]
        if type(orig) ~= "function" or s.wrapped[name] then return end
        s.wrapped[name] = orig
        CC[name] = make(orig)
    end
    for name, w in pairs(WINDOW_REFRESH) do
        wrap(name, function(orig) return function(me, ...)
            if WindowShows(w) then return me:WithSample(orig, me, ...) end
            return orig(me, ...)
        end end)
    end
    for _, name in ipairs(HOST_REFRESH) do
        wrap(name, function(orig) return function(me, ...) return me:WithSample(orig, me, ...) end end)
    end
    for name, result in pairs(NOT_SENT) do
        wrap(name, function() return function()
            NothingSent()
            return result
        end end)
    end
    CC.sample = s
    tm.sample = s
end

local function Uninstall(tm)
    local s = tm.sample
    if not s then return end
    for name, orig in pairs(s.wrapped) do CC[name] = orig end
    if CC.sample == s then CC.sample = nil end
    tm.sample = nil
end

local listeners = {}
function CC:OnTestModeChanged(fn)
    if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

local function Notify()
    local on = CC.testMode ~= nil
    for _, fn in ipairs(listeners) do pcall(fn, on) end
    if CC.panelSettings and CC.panelSettings:IsShown() and CC.RefreshPanelSettings then
        pcall(CC.RefreshPanelSettings, CC)
    end
end

local function RedrawAll()
    CC:RefreshAllViews()
    for name in pairs(WINDOW_REFRESH) do CC:RefreshView(name) end
    if CC.OnePanelMode and CC:OnePanelMode() and CC.RefreshOnePanel then CC:RefreshOnePanel(true) end
    CC:RefreshView("RefreshBoard")
    CC:RefreshView("RefreshTimelines")
end

-- One step: the moments passed since the last, a new world, the strip and the look-alikes.
local function Step()
    local tm = CC.testMode
    if not tm then return end
    if InCombat() then
        CC:StopTestMode("combat")
        return
    end
    if CC.sampling then return end   -- never inside a refresh
    local now = GetTime()
    local t = (now - tm.started) % LOOP
    local prev = tm.t or 0
    local moment
    if t < prev then
        -- a new loop: the moments left in the last one, then this one's from its start
        Passed(prev, LOOP + 1)
        tm.loops = tm.loops + 1
        Passed(-1, t)
        moment = true
    else
        moment = Passed(prev, t)
    end
    tm.t = t
    local s = tm.sample
    if s then
        s.data = BuildWorld(tm, now)
        s.methods = WorldMethods(s.data)
    end
    -- Edit Mode closed by the player: it is not ours to close any more
    if tm.openedEditMode and not EditModeActive() then tm.openedEditMode = nil end
    RefreshStrip(tm)
    if s then RefreshFrames(tm, s.data) end
    if moment then RedrawAll() end
end
CC.TestModeStep = Step

function CC:TestModeOn()
    return self.testMode ~= nil
end

function CC:StartTestMode(size)
    if InCombat() then
        Say(L["Test mode waits until you are out of combat."])
        return false
    end
    local tm = self.testMode
    if tm then
        size = SIZES[size] and size or tm.size
        if size ~= tm.size then
            tm.size = size
            tm.group = BuildGroup(size)
            tm.spells = GroupSpells(tm.group, size == "raid")
            if tm.sample then
                tm.sample.data = BuildWorld(tm, GetTime())
                tm.sample.methods = WorldMethods(tm.sample.data)
            end
            RefreshStrip(tm)
            if tm.sample then RefreshFrames(tm, tm.sample.data) end
            RedrawAll()
            Notify()
        end
        return true
    end
    size = SIZES[size] and size or "party"
    -- the tour and a window's sample show made-up players of their own: they end
    if self.tour then self:EndTour() end
    if self.sample then self:HideSample() end
    tm = { size = size, started = GetTime(), loops = 1, t = 0 }
    tm.group = BuildGroup(size)
    tm.spells = GroupSpells(tm.group, size == "raid")
    self.testMode = tm
    Install(tm)
    tm.ticker = C_Timer.NewTicker(TICK, Step)
    RefreshStrip(tm)
    RefreshFrames(tm, tm.sample.data)
    RedrawAll()
    Notify()
    return true
end

-- reason "combat": it stopped because a fight began (said in chat)
function CC:StopTestMode(reason)
    local tm = self.testMode
    if not tm then return end
    self.testMode = nil
    if tm.ticker then tm.ticker:Cancel() end
    Uninstall(tm)
    if self.testStrip then self.testStrip:Hide() end
    if self.testFrames then
        self.testFrames:Hide()
        self.testFrames:ClearAllPoints()   -- let go of the game's frame
        self.testFrames.pinnedTo, self.testFrames.placedBy = nil, nil
    end
    if self.testToast then self.testToast:Hide() end
    -- Edit Mode: closed only if the strip opened it, and never in combat
    local emf = EditModeFrame()
    if tm.openedEditMode and emf and EditModeActive() and not (InCombatLockdown and InCombatLockdown()) then
        HideUIPanel(emf)
    end
    if reason == "combat" then
        Say(L["Test mode stopped: you are in combat."])
    else
        Toast(L["Test mode is off"], nil, true, 1.4)
    end
    RedrawAll()
    Notify()
end

function CC:ToggleTestMode()
    if self.testMode then
        self:StopTestMode()
        return false
    end
    return self:StartTestMode()
end

function CC:TestModeSize()
    return self.testMode and self.testMode.size or nil
end

function CC:TestFightTime()
    local t = self.testMode
    if not t then return nil end
    return (GetTime() - (t.started or GetTime())) % CC.TEST_LOOP
end

-- A fight starting stops it at once; so does logging out (it is never saved as on either way).
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_LOGOUT")
    ev:SetScript("OnEvent", function(_, event)
        if not CC.testMode then return end
        CC:StopTestMode(event == "PLAYER_REGEN_DISABLED" and "combat" or nil)
    end)
end
