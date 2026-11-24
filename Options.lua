-- Options for CooldownCollaborator
-- Main settings: standalone CCOptionsFrame (spellbook-safe, Escape to close)
-- Blizzard AddOns stub: single button that opens the standalone frame

local L = CC.L

local FRAME_W = 560
local FRAME_H = 640
local TAB_H   = 26

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "PRIEST", "DEATHKNIGHT",
    "SHAMAN", "MAGE", "WARLOCK", "MONK",
    "DRUID", "DEMONHUNTER", "EVOKER", "HUNTER", "ROGUE",
}
local CLASS_DISPLAY = {
    WARRIOR     = L["Warrior"],     PALADIN     = L["Paladin"],
    PRIEST      = L["Priest"],      DEATHKNIGHT = L["Death Knight"],
    SHAMAN      = L["Shaman"],      MAGE        = L["Mage"],
    WARLOCK     = L["Warlock"],     MONK        = L["Monk"],
    DRUID       = L["Druid"],       DEMONHUNTER = L["Demon Hunter"],
    EVOKER      = L["Evoker"],      HUNTER      = L["Hunter"],
    ROGUE       = L["Rogue"],
    ITEMS       = L["ITEMS"],   -- the group header for item spells
}
local MIN_DURATIONS = { 30, 60, 90, 120, 180 }

-- ── Helpers ──────────────────────────────────────────────────────────────────

local function ResolveSpell(text)
    local linkID = text:match("|Hspell:(%d+)")
    if linkID then return tonumber(linkID) end
    if text:match("^%d+$") then return tonumber(text) end
    -- name lookup: C_Spell.GetSpellInfo takes a name on the modern engine (the
    -- only way on Forever), then the old global where it exists
    if text:len() >= 2 then
        local ok, n, _, sid = pcall(CC.Compat.GetSpellInfo, text)
        if ok and n and sid then return sid end
    end
    return nil
end

local function LookupSpellName(spellID)
    if not spellID then return nil end
    return CC.Compat.GetSpellInfo(spellID)
end

-- ── Windows: one list for Getting Started, lock, reset and on/off ────────────
-- Each entry names the saved setting and the frame, so a control and a slash command
-- always agree. `onKey` nil means the main panel: its On is "not closed by the player".
-- `joins`: the window is one of the joined block (Setups.lua, Joined windows).

CC.WINDOWS = {
    { key = "main",       label = L["Main panel"],     frame = "frame",           w = 64, h = 46, xKey = "x",           yKey = "y",
      lockKey = "locked",          lockUpdate = "UpdateLock", joins = true },
    { key = "essentials", label = L["Essentials bar"], frame = "essentialsFrame", w = 40, h = 46, xKey = "essentialsX", yKey = "essentialsY",
      onKey = "essentialsEnabled", refresh = "RefreshEssentials", lockKey = "essentialsLocked", lockUpdate = "UpdateEssentialsLock", joins = true },
    { key = "lanes",      label = L["Lane view"],      frame = "laneFrame",       w = 70, h = 30, xKey = "laneX",       yKey = "laneY",
      onKey = "laneEnabled",       refresh = "RefreshLanes", lockKey = "laneLocked", lockUpdate = "UpdateLaneLock", joins = true },
    { key = "dead",       label = L["Dead list"],      frame = "deadFrame",       w = 46, h = 36, xKey = "deadListX",   yKey = "deadListY",
      onKey = "deadListEnabled",   refresh = "RefreshDeadList", lockKey = "deadListLocked" },
    { key = "externals",  label = L["Externals"],      frame = "externalsFrame",  w = 58, h = 20, xKey = "externalsX",  yKey = "externalsY",
      onKey = "externalsEnabled",  refresh = "RefreshExternalsStrip", lockKey = "externalsLocked" },
    { key = "mana",       label = L["Mana"],           frame = "manaFrame",       w = 40, h = 26, xKey = "manaX",       yKey = "manaY",
      onKey = "manaEnabled",       refresh = "RefreshManaStrip", lockKey = "manaLocked" },
    { key = "burst",      label = L["Burst"],          frame = "burstFrame",      w = 72, h = 16, xKey = "burstX",      yKey = "burstY",
      onKey = "burstEnabled",      refresh = "RefreshBurstLine", lockKey = "burstLocked" },
}

-- What each window is for, one line each (Getting Started and the tour use the same line), and short
-- notes on its parts (Getting Started). Each is written from what the window does in the code.
-- The one panel's parts (Panel.lua), in the order it lists them: the raid lead parts, then the windows
-- above (`window` = its CC.WINDOWS key; its label comes from there). `leader`: only for the group's
-- leader or an assist, always on for them and never in the panel's parts list.
CC.PANEL_PARTS = {
    { key = "boss",       label = L["Boss"] },
    { key = "lead",       label = L["Raid lead"],       leader = true },
    { key = "check",      label = L["Before the pull"], leader = true },
    { key = "timeline",   label = L["Fight timeline"] },
    { key = "essentials", window = "essentials" },
    { key = "main",       window = "main" },
    { key = "lanes",      window = "lanes" },
    { key = "dead",       window = "dead" },
    { key = "externals",  window = "externals" },
    { key = "mana",       window = "mana" },
    { key = "burst",      window = "burst" },
}

-- What each role starts with (the panel's "Back to the set" puts it back). A leader gets the boss on the board.
CC.PANEL_SETS = {
    lead   = { boss = false, timeline = true, essentials = true, main = true, lanes = false, dead = true,
               externals = false, mana = false, burst = false },
    member = { boss = false, timeline = true, essentials = true, main = true, lanes = false, dead = true,
               externals = true, mana = false, burst = false },
}

function CC:PanelPart(key)
    for _, p in ipairs(CC.PANEL_PARTS) do
        if p.key == key then return p end
    end
end

function CC:PanelPartLabel(key)
    local p = self:PanelPart(key)
    if not p then return tostring(key) end
    if p.label then return p.label end
    for _, w in ipairs(CC.WINDOWS) do
        if w.key == p.window then return w.label end
    end
    return tostring(key)
end

-- Is this part on in the panel for this role ("lead" or "member")? The player's own set, else the role's.
function CC:PanelPartOn(key, role)
    local p = self:PanelPart(key)
    if not p then return false end
    if p.leader then return role == "lead" end
    local sets = self.db and self.db.panel and self.db.panel.sets
    local own = type(sets) == "table" and type(sets[role]) == "table" and sets[role] or nil
    if own and own[key] ~= nil then return own[key] == true end
    local base = CC.PANEL_SETS[role] or CC.PANEL_SETS.member
    return base[key] == true
end

CC.WINDOW_HELP = {
    main = {
        line = L["Every tracked cooldown in your group: who used what, and when it's back. Click a row to ask that player for it."],
        notes = {
            L["The title says how many of your group run CooldownCollaborator, and where your game has Bloodlust, who has it next."],
            L["Cooldowns still counting down come first, the soonest back at the top."],
            L["Ready ones fold into one line per spell with their owners' names; a ? means ready as far as we know."],
            L["Click a ready line to whisper its owner for it; Shift-click asks the whole group."],
        },
    },
    essentials = {
        line = L["Who can Battle Rez right now (and Bloodlust, where your game has it), with a Rez button, and the group's flask and food."],
        notes = {
            L["Each heading counts the players who can do it now; Battle Rez also shows the raid's rez charges where your game has them."],
            L["Under it, the players who can: the ready ones first."],
            L["Rez asks in group chat for a ready rezzer to raise your dead target, or the top of the Dead list. In a raid, the leader and assists have it."],
            L["The line at the bottom counts how many in the group have a flask and food."],
        },
    },
    lanes = {
        line = L["A lane for Battle Rez (and one for Bloodlust where your game has it): used ones count down along it, ready players sit under it."],
        notes = {
            L["Each lane is one cooldown the whole group shares."],
            L["A used one slides along the lane to the right; the nearer the end, the sooner it is back."],
            L["Players who are ready wait in the Ready row under the lane."],
            L["/cdc nexthit 2:00, or a pull countdown, rings in gold the ones that will be back before the hit."],
        },
    },
    dead = {
        line = L["Opens when someone dies in a fight: the dead in rez order, each with a Call button that asks a living rezzer."],
        notes = {
            L["Healers come first, then tanks, then damage; the longest dead first inside each."],
            L["The time after a name is how long they have been dead."],
            L["Call asks in group chat for the rezzer named at the bottom. In a raid, the leader and assists can call."],
            L["The bottom line says who would answer: the first living player with a Battle Rez ready."],
        },
    },
    externals = {
        line = L["The cooldowns your group can put on one player about to take a big hit: ready ones first, the owner's name under each."],
        notes = {
            L["One icon for each external cooldown another player in your group has."],
            L["Ready ones come first; the ones cooling down are dimmed with the time left."],
            L["The name under an icon is its owner; a ? means ready as far as we know."],
            L["An owner who is dead or offline has the icon greyed with a mark."],
        },
    },
    mana = {
        line = L["The mana cooldowns your group has, how many are ready and who would answer, with an Ask button that whispers them."],
        notes = {
            L["One icon for each mana cooldown someone in your group has."],
            L["Under it: how many are ready, and the player who would answer."],
            L["Ask whispers that player \"<spell> on me please\". Anyone may press it."],
        },
    },
    burst = {
        line = L["Your big cooldowns above a two-minute line, the group's Bloodlust and Power Infusion below it, and a gold band where they line up."],
        notes = {
            L["The top row is your own big cooldowns, placed by how long until they are back: now on the left, 2:00 on the right."],
            L["The bottom row is the group's next Bloodlust and Power Infusion, where your game has them."],
            L["The gold band is the earliest time they are all back and one of yours is too; its time is above it."],
        },
    },
    -- the one panel's raid lead parts and the board (the tour's steps in the one panel, Tour.lua)
    boss = {
        line = L["The boss you are on or pull next: its picture, health, tonight's attempts, and its abilities counting down to their next cast."],
        notes = {
            L["The abilities come from the Adventure Guide with its tank, healer and deadly marks; point at one for its text."],
            L["Attempts come from DBM, BigWigs or CDC's own count of tonight; the gear picks which, and what the part shows."],
            L["After a kill it moves on to the next boss not yet killed."],
            L["/cdc bosstimes lists the casts learned for the boss."],
        },
    },
    lead = {
        line = L["For the leader and assists: Battle Rez and Bloodlust, and the plan's next calls, in a few lines."],
        notes = {},
    },
    check = {
        line = L["For the leader and assists: before the pull, flask, food, rez, lust, the ready check and the plan; in a fight, the dead and the next call."],
        notes = {},
    },
    timeline = {
        line = L["The raid cooldowns over the next three minutes, with a diamond where the plan calls each one: gold when it will be back, red when it won't."],
        notes = {},
    },
    board = {
        line = L["The raid lead board on the top edge, for the leader and assists: rez and lust, raid cooldowns, the plan's next calls with Post and Edit, and the dead."],
        notes = {
            L["/cdc lead opens it; its tab on the top edge brings it back when put away."],
        },
    },
}

-- In the one panel (Panel.lua) a window is on when its part is in this role's set: the panel's gear and these
-- controls agree. In the Separate style each window has its own setting, as before.
local function HeldInPanel(self)
    return self.OnePanelMode ~= nil and self:OnePanelMode()
end

function CC:WindowIsOn(w)
    if HeldInPanel(self) then return self:PanelPartOn(w.key, self:PanelRole()) end
    if not w.onKey then return not self.db.panelClosed end
    return self.db[w.onKey] and true or false
end

function CC:SetWindowOn(w, on)
    on = on and true or false
    if HeldInPanel(self) then
        self:SetPanelPartOn(w.key, on)
        return
    end
    if not w.onKey then
        if on then self:OpenPanel() else self:ClosePanel() end
        return
    end
    self.db[w.onKey] = on
    self:RefreshView(w.refresh)
end

function CC:SetOneWindowLocked(w, locked)
    self.db[w.lockKey] = locked and true or false
    if w.lockUpdate and self[w.lockUpdate] then self[w.lockUpdate](self) end
    if self.lockCheck then self.lockCheck:SetChecked(self:AreWindowsLocked()) end
end

-- Back to where the window starts: the saved position's default, and the frame moves there now. The
-- Essentials bar, the main panel and the Lane view go back into the joined block, each in its slot (Setups.lua).
-- A window the one panel holds keeps its place there: only its Separate place is reset, and a part pulled
-- out of the panel goes back in (Panel.lua lays the panel out again).
function CC:ResetWindow(w)
    local defaults = self.DEFAULTS or {}
    local x, y = defaults[w.xKey] or 0, defaults[w.yKey] or 0
    self.db[w.xKey], self.db[w.yKey] = x, y
    if self.WindowHosted and self:WindowHosted(w.key) then
        if self.looseWindows and self.looseWindows[w.key] then self:PutPartBack(w.key) end
        return
    end
    if w.joins then
        self:RejoinWindow(w.key)
        return
    end
    local f = self[w.frame]
    if f then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", x, y)
    end
    if self.LayoutColumn then self:LayoutColumn() end
end

-- One lock for every window: /cdc lock, /cdc unlock and the Settings box come through here.
function CC:AreWindowsLocked()
    for _, w in ipairs(CC.WINDOWS) do
        if not self.db[w.lockKey] then return false end
    end
    return true
end

function CC:SetWindowsLocked(locked)
    locked = locked and true or false
    for _, w in ipairs(CC.WINDOWS) do self.db[w.lockKey] = locked end
    self:UpdateLock()
    self:UpdateEssentialsLock()
    self:UpdateLaneLock()
    if self.lockCheck then self.lockCheck:SetChecked(locked) end
    if self.startPage and self.startPage.refresh then self.startPage.refresh() end
end

-- ── Show presets and kinds (P2) ──────────────────────────────────────────────
-- A preset picks spells by their `kind` (the Data rows). Choosing one unticks the default
-- spells whose kind it leaves out; a spell with no kind stays as it was. Everything ticks all.

CC.PRESET_ORDER = { "everything", "simple", "healer", "tank", "dps" }
CC.PRESETS = {
    everything = { label = L["Everything"], desc = L["Every spell in the list"] },
    simple     = { label = L["Basics"],  desc = L["Battle rez, lust and raid cooldowns"],
                   kinds = { rez = true, lust = true, raid = true } },
    healer     = { label = L["Healer"],  desc = L["Basics, plus externals and mana"],
                   kinds = { rez = true, lust = true, raid = true, external = true, mana = true } },
    tank       = { label = L["Tank"],    desc = L["Basics, plus externals and utility"],
                   kinds = { rez = true, lust = true, raid = true, external = true, utility = true } },
    dps        = { label = L["DPS"],     desc = L["Basics, plus utility"],
                   kinds = { rez = true, lust = true, raid = true, utility = true } },
}
-- "My own" is not a preset to pick: it shows when the ticks were changed by hand (showPreset "custom").
CC.CUSTOM_ROLE = { label = L["My own"], desc = L["Shows when you've ticked spells yourself"] }

local KIND_ORDER = { "rez", "lust", "raid", "external", "mana", "personal", "utility" }
local KIND_LABEL = {
    rez = L["Battle rez"], lust = L["Bloodlust"], raid = L["Raid cooldowns"], external = L["Externals"],
    mana = L["Mana"], personal = L["Personal defensives"], utility = L["Utility"], other = L["Other"],
}

function CC:ApplyShowPreset(name)
    local preset = CC.PRESETS[name]
    if not preset then return false end
    self.db.showPreset = name
    self.db.disabledSpells = self.db.disabledSpells or {}
    for id, data in pairs(CC.SpellData) do
        if not data.custom and not data.consumable then
            if preset.kinds and data.kind and not preset.kinds[data.kind] then
                self.db.disabledSpells[id] = true
            else
                self.db.disabledSpells[id] = nil
            end
        end
    end
    self:RefreshView("RefreshRows")
    self:RefreshDefaultSpellList()
    if self.RefreshPresetButtons then self:RefreshPresetButtons() end
    return true
end

-- The kinds this client has default spells of, in the order the ticks show them.
function CC:KindsPresent()
    local has, list = {}, {}
    for _, data in pairs(CC.SpellData) do
        if not data.custom and not data.consumable and data.kind then has[data.kind] = true end
    end
    for _, k in ipairs(KIND_ORDER) do
        if has[k] then list[#list + 1] = k end
    end
    return list
end

-- A kind is ticked when every default spell of it is on.
function CC:KindIsShown(kind)
    local any = false
    for id, data in pairs(CC.SpellData) do
        if not data.custom and not data.consumable and data.kind == kind then
            any = true
            if self.db.disabledSpells and self.db.disabledSpells[id] then return false end
        end
    end
    return any
end

-- Switch every default spell of a kind on or off; the role becomes My own.
function CC:SetKindShown(kind, on)
    self.db.disabledSpells = self.db.disabledSpells or {}
    for id, data in pairs(CC.SpellData) do
        if not data.custom and not data.consumable and data.kind == kind then
            self.db.disabledSpells[id] = (not on) and true or nil
        end
    end
    self.db.showPreset = "custom"
    self:RefreshView("RefreshRows")
    self:RefreshDefaultSpellList()
    if self.RefreshPresetButtons then self:RefreshPresetButtons() end
end

-- ── Ready alerts per spell (P1) ──────────────────────────────────────────────

-- The game's named sound constants, with the plain number where a client lacks the name.
local function Sound(name, number)
    return SOUNDKIT and SOUNDKIT[name] or number
end
CC.ALERT_SOUNDS = {
    { id = Sound("RAID_WARNING", 8959),             label = L["Raid warning"] },
    { id = Sound("READY_CHECK", 8960),              label = L["Ready check"] },
    { id = Sound("ALARM_CLOCK_WARNING_3", 12867),   label = L["Alarm clock"] },
    { id = Sound("AUCTION_WINDOW_OPEN", 5274),      label = L["Auction bell"] },
}

-- Blizzard sounds CooldownTimeline3 checked: file data IDs that exist in every client (its Media.lua).
-- Left out: its Raid Warning (567397) and Alarm Clock 2 (567399), which are the first and third sounds above.
-- A saved alert holds "file:<id>" for these, a SoundKit number for the four above, "lsm:<name>" for
-- another addon's sound and, from older saves, true (the first sound) or a file path.
local BLIZZARD_SOUNDS = {
    { 567488, L["PvP warning"] },       { 567439, L["Quest complete"] },     { 567400, L["Quest accepted"] },
    { 567516, L["Quest progress"] },    { 569593, L["Level up"] },           { 568016, L["Reputation rank up"] },
    { 568587, L["Queue joined"] },      { 568011, L["Queue pop"] },          { 567436, L["Alarm clock 1"] },
    { 567458, L["Alarm clock 3"] },     { 567484, L["Text ping"] },          { 567421, L["Whisper"] },
    { 567451, L["Group invite"] },      { 567416, L["Map ping"] },           { 567518, L["Friend online"] },
    { 567402, L["Battle.net toast"] },  { 915759, L["Store toast"] },        { 567497, L["Flight point discovered"] },
    { 567428, L["Coin"] },              { 566558, L["Night elf bell"] },     { 568154, L["Shay's bell"] },
    { 569763, L["Holy cast"] },         { 5259954, L["Sparkle chime"] },     { 6226466, L["Gold cast"] },
    { 4906957, L["Trading Post celebration"] }, { 4910746, L["Trading Post coins"] },
}

-- LibSharedMedia, only when another addon has loaded it.
local function SharedMedia()
    if LibStub then
        local ok, lib = pcall(LibStub.GetLibrary, LibStub, "LibSharedMedia-3.0", true)
        if ok and type(lib) == "table" then return lib end
    end
    return nil
end

-- Every sound the dropdown offers, in order: the four, Blizzard's, then another addon's. { value, label }
function CC:AlertSoundList()
    local list, fileIDs = {}, {}
    for _, s in ipairs(CC.ALERT_SOUNDS) do list[#list + 1] = { value = s.id, label = s.label } end
    for _, s in ipairs(BLIZZARD_SOUNDS) do
        list[#list + 1] = { value = "file:" .. s[1], label = s[2] }
        fileIDs[s[1]] = true
    end
    local lsm = SharedMedia()
    if lsm and lsm.List then
        local ok, names = pcall(lsm.List, lsm, "sound")
        for _, name in ipairs(ok and type(names) == "table" and names or {}) do
            local okF, path = pcall(lsm.Fetch, lsm, "sound", name, true)
            if name ~= "None" and okF and path and not fileIDs[path] then
                list[#list + 1] = { value = "lsm:" .. name, label = name }
            end
        end
    end
    return list
end

-- A saved sound as the list names it (true is the first one); the others stay as they are.
function CC:AlertSoundValue(sound)
    if sound == true then return CC.ALERT_SOUNDS[1].id end
    return sound
end

-- ── A dropdown from the addon's own frames ───────────────────────────────────
-- A button showing the picked value and an arrow; a click opens one list under it (it scrolls when
-- long); picking, Escape or a click elsewhere closes it. No UIDropDownMenu or Menu API, so it is the
-- same on every client. items: a list of { value, label } or a function returning one.

local DROP_ROW, DROP_MAX = 18, 10

local function CloseDropdown()
    local f = CC.dropdown
    if f then f:Hide(); f.catcher:Hide() end
end

local function BuildDropdownList()
    local f = CreateFrame("Frame", "CCDropdownList", UIParent, CC.BackdropTemplate)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    CC:RoundLook(f, 0.33, 0.64, 1, 0.04, 0.04, 0.07, 1)   -- the chosen look (Essentials.lua)
    -- a click anywhere else closes it
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", CloseDropdown)
    catcher:Hide()
    f.catcher = catcher
    f:SetFrameLevel(catcher:GetFrameLevel() + 2)
    f:HookScript("OnShow", function() catcher:Show() end)
    f:HookScript("OnHide", function() catcher:Hide() end)
    -- Escape closes the list and nothing else (a window named in UISpecialFrames would close with it)
    f:EnableKeyboard(true)
    f:SetScript("OnKeyDown", function(widget, key)
        if widget.SetPropagateKeyboardInput then widget:SetPropagateKeyboardInput(key ~= "ESCAPE") end
        if key == "ESCAPE" then CloseDropdown() end
    end)
    f.scroll = CreateFrame("ScrollFrame", "CCDropdownScroll", f, "UIPanelScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.scroll:SetScrollChild(f.content)
    f.rows = {}
    f:Hide()
    return f
end

local function OpenDropdown(owner)
    local f = CC.dropdown
    if not f then f = BuildDropdownList(); CC.dropdown = f end
    local items = owner:Items()
    local picked = owner.get()
    local n = #items
    if n == 0 then return end
    local visible = math.min(n, DROP_MAX)
    local scrolls = n > DROP_MAX
    local textW = 0
    for i, it in ipairs(items) do
        local row = f.rows[i]
        if not row then
            row = CreateFrame("Button", nil, f.content)
            row:SetHeight(DROP_ROW)
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.15)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", row, "LEFT", 6, 0)
            row.text:SetJustifyH("LEFT")
            row:SetScript("OnClick", function(widget)
                local o = f.owner
                CloseDropdown()
                if o then o.pick(widget.value); o:Refresh() end
            end)
            f.rows[i] = row
        end
        row.value = it.value
        row.text:SetText(it.label)
        local picked_ = picked ~= nil and it.value == picked
        row.text:SetTextColor(picked_ and 1 or 0.9, picked_ and 0.82 or 0.9, picked_ and 0 or 0.9)
        textW = math.max(textW, row.text:GetStringWidth() or 0)
    end
    for i = n + 1, #f.rows do f.rows[i]:Hide() end
    local rowW = math.max(owner:GetWidth(), math.ceil(textW) + 16)
    f.content:SetSize(rowW, n * DROP_ROW)
    f.scroll:SetSize(rowW, visible * DROP_ROW)
    for i = 1, n do
        local row = f.rows[i]
        row:SetWidth(rowW)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, -(i - 1) * DROP_ROW)
        row:Show()
    end
    f:SetSize(rowW + 8 + (scrolls and 22 or 0), visible * DROP_ROW + 8)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, 2)
    f.owner = owner
    f.n = n
    f.catcher:Show()
    f:Show()
    f:Raise()
    -- the picked one in view
    local at = 0
    for i, it in ipairs(items) do if picked ~= nil and it.value == picked then at = i end end
    f.scroll:SetVerticalScroll(scrolls and math.max(0, math.min((at - 1) * DROP_ROW, (n - visible) * DROP_ROW)) or 0)
end

-- Returns the button; button:Refresh() redraws its text; button:SetEnabled(false) greys it.
local function NewDropdown(parent, x, y, w, items, get, pick, fallback)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(16, 16)
    arrow:SetPoint("RIGHT", b, "RIGHT", -4, -1)
    arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    arrow:SetTexCoord(0.2, 0.8, 0.2, 0.8)
    local fs = b:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", b, "LEFT", 10, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", -22, 0)
        fs:SetJustifyH("LEFT")
    end
    b.get, b.pick = get, pick
    function b:Items() return type(items) == "function" and items() or items end
    function b:Refresh()
        local v, label = self.get(), nil
        for _, it in ipairs(self:Items()) do
            if v ~= nil and it.value == v then label = it.label break end
        end
        self:SetText(label or fallback or "")
    end
    b:SetScript("OnClick", function(widget)
        if CC.dropdown and CC.dropdown:IsShown() then CloseDropdown() else OpenDropdown(widget) end
    end)
    b:Refresh()
    return b
end

function CC:GetAlert(spellID)
    local a = self.db.alerts
    local cfg = a and a[spellID]
    return type(cfg) == "table" and cfg or nil
end

function CC:SetAlertEnabled(spellID, on)
    self.db.alerts = self.db.alerts or {}
    if on then
        if not self:GetAlert(spellID) then
            self.db.alerts[spellID] = { sound = true, flash = true, midscreen = false, warn = 0 }
        end
    else
        self.db.alerts[spellID] = nil
    end
    self:UpdateAlertBell(spellID)
end

-- field: "sound" (true, an ID or false), "flash", "midscreen" or "warn" (seconds)
function CC:SetAlertField(spellID, field, value)
    local cfg = self:GetAlert(spellID)
    if not cfg then return false end
    cfg[field] = value
    return true
end

-- Which entry of CC.ALERT_SOUNDS the saved sound is (true: the first, the raid warning).
function CC:AlertSoundIndex(cfg)
    if cfg.sound == true then return 1 end
    for i, s in ipairs(CC.ALERT_SOUNDS) do
        if s.id == cfg.sound then return i end
    end
    return nil
end

local bells = {}   -- [spellID] = the bell buttons showing it

-- The speaker: off and grey when the spell has no ready alert, with sound waves and gold when it has one.
local SPEAKER_OFF = "Interface\\AddOns\\CooldownCollaborator\\Media\\speaker-off.tga"
local SPEAKER_ON  = "Interface\\AddOns\\CooldownCollaborator\\Media\\speaker-on.tga"
local function PaintSpeaker(icon, on)
    icon:SetTexture(on and SPEAKER_ON or SPEAKER_OFF)
    if on then icon:SetVertexColor(1, 0.82, 0) else icon:SetVertexColor(0.55, 0.55, 0.55) end
end

function CC:UpdateAlertBell(spellID)
    for _, b in ipairs(bells[spellID] or {}) do
        if b.icon then PaintSpeaker(b.icon, self:GetAlert(spellID) ~= nil) end
    end
end

local function NewBell(row, spellID, anchor, dx)
    local b = CreateFrame("Button", nil, row)
    b:SetSize(18, 18)
    b:SetPoint("RIGHT", anchor, "RIGHT", dx, 0)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    b.icon = icon
    PaintSpeaker(icon, CC:GetAlert(spellID) ~= nil)
    b:SetScript("OnClick", function(widget) CC:OpenAlertOptions(spellID, widget) end)
    b:SetScript("OnEnter", function(widget)
        GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Ready alert"])
        GameTooltip:AddLine(L["Sound, row flash, a mid-screen icon or a warning before it is back, for this spell."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    bells[spellID] = bells[spellID] or {}
    table.insert(bells[spellID], b)
    return b
end

-- The one alert box, for whichever spell's bell was clicked.
function CC:OpenAlertOptions(spellID, anchor)
    local f = self.alertFrame
    if not f then
        f = CreateFrame("Frame", "CCAlertOptions", UIParent, CC.BackdropTemplate)
        f:SetSize(250, 236)
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        CC:RoundLook(f, 0.33, 0.64, 1, 0.06, 0.06, 0.1, 1)   -- the chosen look (Essentials.lua)
        tinsert(UISpecialFrames, "CCAlertOptions")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
        close:SetScript("OnClick", function() f:Hide() end)

        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -14)
        f.title:SetWidth(210)
        f.title:SetJustifyH("LEFT")

        local function Check(y, text, onClick)
            local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            cb:SetSize(22, 22)
            cb:SetPoint("TOPLEFT", f, "TOPLEFT", 12, y)
            local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            lbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
            lbl:SetText(text)
            cb:SetScript("OnClick", function(widget) onClick(widget:GetChecked() and true or false) end)
            return cb
        end
        local function Sid() return f.spellID end

        f.enable = Check(-40, L["Alert when it is ready"], function(on)
            CC:SetAlertEnabled(Sid(), on)
            f:Refresh()
        end)
        f.sound = Check(-68, L["Play a sound"], function(on)
            local cfg = CC:GetAlert(Sid())
            if cfg then cfg.sound = on and (cfg.lastSound or true) or false end
            f:Refresh()
        end)
        f.soundBtn = NewDropdown(f, 40, -96, 140,
            function() return CC:AlertSoundList() end,
            function()
                local cfg = CC:GetAlert(Sid())
                return cfg and cfg.sound and CC:AlertSoundValue(cfg.sound) or nil
            end,
            function(value)
                local cfg = CC:GetAlert(Sid())
                if cfg and cfg.sound then cfg.sound = value end
            end, L["Custom sound"])
        f.testBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        f.testBtn:SetText(L["Test"])
        f.testBtn:SetSize(50, 22)
        f.testBtn:SetPoint("LEFT", f.soundBtn, "RIGHT", 4, 0)
        f.testBtn:SetScript("OnClick", function()
            local cfg = CC:GetAlert(Sid())
            if cfg and cfg.sound then CC:PlayAlertSound(cfg.sound) end
        end)
        f.flash = Check(-124, L["Flash its row"], function(on)
            CC:SetAlertField(Sid(), "flash", on)
        end)
        f.mid = Check(-152, L["Show its icon in the middle of the screen"], function(on)
            CC:SetAlertField(Sid(), "midscreen", on)
        end)
        local warnLbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        warnLbl:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -190)
        warnLbl:SetText(L["Warn this many seconds before:"])
        f.warn = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.warn:SetSize(40, 20)
        f.warn:SetPoint("LEFT", warnLbl, "RIGHT", 10, 0)
        f.warn:SetAutoFocus(false)
        f.warn:SetNumeric(true)
        f.warn:SetMaxLetters(3)
        f.warn:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
        f.warn:SetScript("OnEnterPressed", function(widget) widget:ClearFocus() end)
        f.warn:SetScript("OnTextChanged", function(widget, userInput)
            if userInput then CC:SetAlertField(Sid(), "warn", tonumber(widget:GetText()) or 0) end
        end)

        function f:Refresh()
            local cfg = CC:GetAlert(self.spellID) or {}
            local on = CC:GetAlert(self.spellID) ~= nil
            local hasSound = on and cfg.sound and true or false
            self.enable:SetChecked(on)
            self.sound:SetChecked(hasSound)
            self.soundBtn:Refresh()
            if not hasSound then self.soundBtn:SetText(L["No sound"]) end
            self.soundBtn:SetEnabled(hasSound)
            self.testBtn:SetEnabled(hasSound)
            self.flash:SetChecked(on and cfg.flash ~= false)
            self.mid:SetChecked(on and cfg.midscreen == true)
            self.warn:SetText(tostring(tonumber(cfg.warn) or 0))
            for _, w in ipairs({ self.sound, self.flash, self.mid, self.warn }) do w:SetEnabled(on) end
        end
        self.alertFrame = f
    end
    f.spellID = spellID
    local data = CC.SpellData[spellID]
    f.title:SetText(string.format(L["%s ready alert"], data and data.name or string.format(L["Spell %d"], spellID)))
    f:ClearAllPoints()
    if self.optionsFrame then
        f:SetPoint("TOPLEFT", self.optionsFrame, "TOPRIGHT", 4, 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    f:Refresh()
    f:Show()
    return anchor
end

-- ── Default Spells tab ───────────────────────────────────────────────────────

local ROW = 22
local HDR = 20

-- One spell's row in the Default Spells list: icon, name, cooldown, bell, tick.
local function DefaultRow(content, y, sid, data)
    local row = CreateFrame("Frame", nil, content)
    row:SetSize(content:GetWidth() - 4, ROW)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -y)

    local ico = row:CreateTexture(nil, "ARTWORK")
    ico:SetSize(16, 16)
    ico:SetPoint("LEFT", 0, 0)
    ico:SetTexture(data.icon)
    ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local nm = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nm:SetPoint("LEFT", ico, "RIGHT", 4, 0)
    nm:SetWidth(190)
    nm:SetJustifyH("LEFT")
    nm:SetText(data.name)

    local dur = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dur:SetPoint("LEFT", nm, "RIGHT", 4, 0)
    local m, s = math.floor(data.duration/60), data.duration % 60
    dur:SetText(s == 0 and (m.."m") or (m > 0 and (m.."m "..s.."s") or (s.."s")))

    local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    cb:SetChecked(not (CC.db.disabledSpells and CC.db.disabledSpells[sid]))
    NewBell(row, sid, cb, -24)

    local function Dim()
        local a = (CC.db.disabledSpells and CC.db.disabledSpells[sid]) and 0.35 or 1.0
        ico:SetAlpha(a); nm:SetAlpha(a); dur:SetAlpha(a)
    end
    cb:SetScript("OnClick", function(widget)
        if widget:GetChecked() then CC.db.disabledSpells[sid] = nil
        else CC.db.disabledSpells[sid] = true end
        CC.db.showPreset = "custom"
        CC:RefreshRows()
        Dim()
        if CC.RefreshPresetButtons then CC:RefreshPresetButtons() end
    end)
    Dim()
end

function CC:RefreshDefaultSpellList()
    local content = self.defaultSpellContent
    if not content then return end

    for _, c in pairs({ content:GetChildren() }) do c:Hide(); c:SetParent(nil) end
    for _, r in pairs({ content:GetRegions() }) do r:Hide() end
    for id in pairs(bells) do bells[id] = nil end

    -- group by class (the default) or by what the spell is for
    local byKind = self.db.spellGroupBy == "kind"
    local groups, order, label = {}, {}, {}
    if byKind then
        for _, k in ipairs(KIND_ORDER) do order[#order + 1] = k; label[k] = KIND_LABEL[k] end
        order[#order + 1] = "other"; label.other = KIND_LABEL.other
    else
        for _, c in ipairs(CLASS_ORDER) do order[#order + 1] = c; label[c] = CLASS_DISPLAY[c] end
        order[#order + 1] = "ITEMS"; label.ITEMS = CLASS_DISPLAY.ITEMS
    end
    for spellID, data in pairs(CC.SpellData) do
        if not data.custom and not data.consumable then
            local g
            if byKind then
                g = KIND_LABEL[data.kind or ""] and data.kind or "other"
            else
                g = data.class or "UNKNOWN"
            end
            groups[g] = groups[g] or {}
            groups[g][#groups[g] + 1] = { id = spellID, data = data }
        end
    end
    for g in pairs(groups) do
        table.sort(groups[g], function(a, b) return a.data.name < b.data.name end)
    end

    local y = 0
    for _, g in ipairs(order) do
        local spells = groups[g]
        if spells and #spells > 0 then
            local c = byKind and { 1, 0.82, 0 } or CC.ClassColors[g] or CC.ClassColors.UNKNOWN

            local hdr = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hdr:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -y)
            hdr:SetText(label[g] or g)
            hdr:SetTextColor(c[1], c[2], c[3])
            y = y + HDR

            for _, entry in ipairs(spells) do
                DefaultRow(content, y, entry.id, entry.data)
                y = y + ROW
            end
            y = y + 4
        end
    end

    content:SetHeight(math.max(y, 20))
end

-- ── Custom Spells tab ────────────────────────────────────────────────────────

-- Turn a shift-clicked spell link into the box's text while it has focus
local function SpellIDFromLink(link)
    local id = type(link) == "string" and link:match("|Hspell:(%d+)")
    return id and tonumber(id) or nil
end

function CC:RefreshSpellList()
    local content = self.spellListContent
    if not content then return end

    for _, c in pairs({ content:GetChildren() }) do c:Hide(); c:SetParent(nil) end

    -- the empty-list note and the consumables heading are single strings made once, shown or
    -- hidden and placed again on every refresh, so none is left behind under a row
    if not self.noCustomFS then
        self.noCustomFS = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        self.noCustomFS:SetText(L["No custom spells added yet."])
        self.consumableHdrFS = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        self.consumableHdrFS:SetText(L["Consumables you added with /cdc consumable:"])
    end

    local y   = 0
    local any = false

    local function MakeRow(data, fallbackName, onRemove, alertID)
        local row = CreateFrame("Frame", nil, content)
        row:SetSize(content:GetWidth(), ROW)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)

        local ico = row:CreateTexture(nil, "ARTWORK")
        ico:SetSize(16, 16)
        ico:SetPoint("LEFT", 0, 0)
        ico:SetTexture(data.icon or 134400)
        ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lbl:SetPoint("LEFT", ico, "RIGHT", 4, 0)
        lbl:SetText(string.format("|cFFCCCCCC%s|r  |cFF888888%ds|r",
            data.name or fallbackName, data.duration or 0))

        local rmv = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        rmv:SetSize(56, 18)
        rmv:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
        rmv:SetText(L["Remove"])
        rmv:SetScript("OnClick", onRemove)
        if alertID then NewBell(row, alertID, rmv, 22) end
        y = y + ROW
    end

    for idStr, data in pairs(self.db.customSpells) do
        any = true
        local sid = tonumber(idStr)
        MakeRow(data, idStr, function() CC:RemoveCustomSpell(sid) end, sid)
    end

    self.noCustomFS:ClearAllPoints()
    self.noCustomFS:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    self.noCustomFS:SetShown(not any)
    if not any then y = ROW end

    -- consumables registered with /cdc consumable, each with a Remove button
    local list = {}
    for idStr, data in pairs(self.db.consumableBuffs or {}) do
        list[#list + 1] = { sid = tonumber(idStr), data = data, idStr = idStr }
    end
    table.sort(list, function(l, r) return (l.sid or 0) < (r.sid or 0) end)
    self.consumableHdrFS:ClearAllPoints()
    self.consumableHdrFS:SetShown(#list > 0)
    if #list > 0 then
        y = y + 8
        self.consumableHdrFS:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        y = y + 18
        for _, e in ipairs(list) do
            local sid = e.sid
            MakeRow(e.data, e.idStr, function() CC:RemoveConsumableBuff(sid, true) end)
        end
    end
    content:SetHeight(math.max(y, 20))
end

-- ── CooldownTimeline3 ────────────────────────────────────────────────────────

-- Opens CooldownTimeline3's settings on Filters, where Group cooldowns sits (Defaults > Group
-- cooldowns). False when it isn't loaded.
function CC:OpenCDTL3GroupSettings()
    if not self:BridgeAvailable() then return false end
    ---@diagnostic disable-next-line: undefined-field
    local api = _G.CDTL3
    if type(api) ~= "table" or type(api.ChatCommand) ~= "function" then return false end
    return pcall(api.ChatCommand, api, "filters") and true or false
end

-- ── Rezzers to skip (P40) ────────────────────────────────────────────────────

-- mode: "last" (only when nobody else can), "never", or nil to forget the name
function CC:SetRezSkip(name, mode)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or nil
    if not name or name == "" then return false end
    self.db.rezSkip = self.db.rezSkip or {}
    if mode == "last" or mode == "never" then
        self.db.rezSkip[name] = mode
    else
        self.db.rezSkip[name] = nil
    end
    if self.RefreshRezSkipList then self:RefreshRezSkipList() end
    return true
end

-- ── Standalone options frame ─────────────────────────────────────────────────

-- The Defensives line's and the burst line's spells: a saved list overrides the rule below.
local function IsDefensiveDefault(data) return data.kind == "external" or data.kind == "raid" end
local function IsBurstDefault(data)
    return (data.kind == "personal" or data.kind == "raid") and (data.duration or 0) >= 90
end

function CC:DefensiveCandidates()
    local list = {}
    for id, data in pairs(CC.SpellData) do
        if not data.consumable and (data.kind == "external" or data.kind == "raid" or data.kind == "personal") then
            list[#list + 1] = id
        end
    end
    table.sort(list, function(a, b) return (CC.SpellData[a].name or "") < (CC.SpellData[b].name or "") end)
    return list
end

function CC:DefensiveIsCounted(id)
    local saved = self.db.essentialsDefensives
    if type(saved) == "table" and #saved > 0 then
        for _, v in ipairs(saved) do if tonumber(v) == id then return true end end
        return false
    end
    return IsDefensiveDefault(CC.SpellData[id])
end

function CC:SetDefensiveCounted(id, on)
    local set = {}
    for _, cid in ipairs(self:DefensiveCandidates()) do
        if self:DefensiveIsCounted(cid) then set[cid] = true end
    end
    set[id] = on and true or nil
    local list = {}
    for cid in pairs(set) do list[#list + 1] = cid end
    table.sort(list)
    self.db.essentialsDefensives = list   -- an empty list means the default again
end

function CC:BurstCandidates()
    local _, class = UnitClass("player")
    local list = {}
    for id, data in pairs(CC.SpellData) do
        if data.class == class and not data.consumable and data.kind ~= "lust" then list[#list + 1] = id end
    end
    table.sort(list, function(a, b) return (CC.SpellData[a].name or "") < (CC.SpellData[b].name or "") end)
    return list
end

function CC:BurstIsCounted(id)
    local chosen = self.db.burstSpells
    if type(chosen) == "table" and next(chosen) ~= nil then
        return (chosen[id] or chosen[tostring(id)]) and true or false
    end
    return IsBurstDefault(CC.SpellData[id])
end

function CC:SetBurstCounted(id, on)
    local set = {}
    for _, cid in ipairs(self:BurstCandidates()) do
        if self:BurstIsCounted(cid) then set[cid] = true end
    end
    set[id] = on and true or nil
    self.db.burstSpells = set   -- an empty set means the default again
end

-- The Essentials bar's buff counts, in the order the bar shows them: Flask, Food, then this client's others.
function CC:BuffCountKeys()
    local keys = { "flask", "food" }
    for _, c in ipairs(CC.BuffCategories or {}) do keys[#keys + 1] = c.key end
    return keys
end

function CC:SetBuffCountShown(key, on)
    local shown = {}
    for _, k in ipairs(self.db.essentialsBuffCounts or {}) do shown[k] = true end
    shown[key] = on and true or nil
    local list = {}
    for _, k in ipairs(self:BuffCountKeys()) do
        if shown[k] then list[#list + 1] = k end
    end
    self.db.essentialsBuffCounts = list
    self:RefreshView("RefreshEssentials")
end

-- ── Editors: plans (P12), rotation orders (P39), teams (P43) ─────────────────

local function Trim(s) return ((tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))) end

-- A tracked spell's ID from a name, an ID or a link.
function CC:ResolveTracked(text)
    text = Trim(text)
    if text == "" then return nil end
    return CC.SpellByName[text] or ResolveSpell(text)
end

-- A plan row's trigger: "1:30" or "90" is a time into the fight (second value), anything else
-- is the boss timer's text (first value).
function CC:ParseTrigger(text)
    text = Trim(text)
    if text == "" then return nil, nil end
    local m, s = text:match("^(%d+):(%d%d)$")
    if m then return nil, tonumber(m) * 60 + tonumber(s) end
    if text:match("^%d+$") then return nil, tonumber(text) end
    return text, nil
end

-- inputs: { { trigger, player, spell } ... } as typed. Rows missing a part are skipped (counted).
function CC:PlanRowsFromInput(inputs)
    local rows, skipped = {}, 0
    for _, r in ipairs(inputs or {}) do
        local timer, at = self:ParseTrigger(r.trigger)
        local sid = self:ResolveTracked(r.spell)
        local player = Trim(r.player)
        if (timer or at) and sid and player ~= "" then
            rows[#rows + 1] = { timer = timer, at = at, player = player, spellID = sid }
        elseif Trim(r.trigger) ~= "" or player ~= "" or Trim(r.spell) ~= "" then
            skipped = skipped + 1
        end
    end
    return rows, skipped
end

function CC:PlanInputsFromRows(rows)
    local inputs = {}
    for _, row in ipairs(rows or {}) do
        local data = CC.SpellData[row.spellID]
        inputs[#inputs + 1] = {
            trigger = row.timer or self:LookClock(row.at or 0),
            player = row.player,
            spell = data and data.name or tostring(row.spellID),
        }
    end
    return inputs
end

function CC:SavePlan(name, inputs)
    name = Trim(name)
    if name == "" then return false end
    local rows, skipped = self:PlanRowsFromInput(inputs)
    local old = self.db.plans[name]
    self.db.plans[name] = { rows = rows, at = time(), boss = old and old.boss, bossName = old and old.bossName,
        difficulty = old and old.difficulty }
    return true, #rows, skipped
end

-- The order text "A, B, C" (or one a line) as a list of names.
local function NameList(text)
    local list = {}
    for item in tostring(text or ""):gmatch("[^,\r\n]+") do
        item = Trim(item)
        if item ~= "" then list[#list + 1] = item end
    end
    return list
end

function CC:SaveRotationFromText(spellText, namesText)
    local sid = self:ResolveTracked(spellText)
    if not sid then return false end
    local names = {}
    for _, n in ipairs(NameList(namesText)) do names[#names + 1] = n end   -- bare names match a member at use time
    self:SetRotation(sid, names)
    return true, sid
end

function CC:SaveTeam(name, members)
    name = Trim(name)
    if name == "" then return false end
    local list = {}
    for _, m in ipairs(members or {}) do
        m = Trim(m)
        if m ~= "" then list[#list + 1] = m end
    end
    self.db.teams = self.db.teams or {}
    self.db.teams[name] = list
    self:RefreshView("RefreshRows")
    return true
end

function CC:RemoveTeam(name)
    if not (self.db.teams and self.db.teams[name]) then return false end
    self.db.teams[name] = nil
    self:RefreshView("RefreshRows")
    return true
end

-- The Settings window, if built, shows what is set now.
function CC:RefreshOptions()
    if self.optionsFrame and self.optionsFrame.RefreshAll then self.optionsFrame.RefreshAll() end
    if self.RefreshDefaultSpellList then self:RefreshDefaultSpellList() end
    if self.RefreshSpellList then self:RefreshSpellList() end
    if self.RefreshProfileControls then self:RefreshProfileControls() end
end

function CC:OpenOptions()
    if self.optionsFrame then
        self.optionsFrame:SetShown(not self.optionsFrame:IsShown())
        return
    end

    local f = CreateFrame("Frame", "CCOptionsFrame", UIParent, CC.BackdropTemplate)
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    CC:RoundLook(f, 0.33, 0.64, 1, 0.06, 0.06, 0.1, 1)   -- the chosen look (Essentials.lua)
    -- its own fill is solid (alpha 1, times the Looks' opacity); the pages have a solid fill of their own too
    -- Escape key closes it
    tinsert(UISpecialFrames, "CCOptionsFrame")

    -- Title bar (drag handle)
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetSize(FRAME_W - 16, 30)
    titleBar:SetPoint("TOP", f, "TOP", 0, -8)
    titleBar:EnableMouse(true)
    titleBar:SetScript("OnMouseDown", function() f:StartMoving() end)
    titleBar:SetScript("OnMouseUp",   function() f:StopMovingOrSizing() end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", f, "TOP", 0, -14)
    title:SetText("|cFF54a3ffCooldownCollaborator|r  |cFF888888" .. CC.version .. "|r")

    -- Close button
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- ── Widgets ───────────────────────────────────────────────────────────

    -- Every control that shows a saved setting registers how to read it again, so reopening the
    -- window or switching profile shows what is set now (CC:RefreshOptions).
    local refreshers = {}
    local refreshing = false
    local function Track(fn) refreshers[#refreshers + 1] = fn; return fn end
    function f.RefreshAll()
        refreshing = true
        for _, fn in ipairs(refreshers) do xpcall(fn, geterrorhandler()) end
        refreshing = false
        if CC.RefreshBridgeOption then CC:RefreshBridgeOption() end
        if CC.RefreshTeamTicks then CC:RefreshTeamTicks() end
        if CC.RefreshRezSkipList then CC:RefreshRezSkipList() end
        if CC.startPage and CC.startPage.refresh then CC.startPage.refresh() end
    end

    local function NewCheck(parent, x, y, text, get, set, tip)
        local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
        cb:SetSize(22, 22)
        cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        cb:SetChecked(get())
        Track(function() cb:SetChecked(get()) end)
        cb:SetScript("OnClick", function(widget) set(widget:GetChecked() and true or false) end)
        local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        lbl:SetText(text)
        if tip then
            cb:SetScript("OnEnter", function(widget)
                GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
                GameTooltip:SetText(text)
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        return cb, lbl
    end

    -- A button sized to its words: today's width where a caller passes one is the least it gets.
    local BUTTON_PAD = 24
    local function FitWidth(b, minW)
        local tw = b.GetTextWidth and b:GetTextWidth() or 0
        if not tw or tw == 0 then
            local fs = b.GetFontString and b:GetFontString()
            tw = fs and fs:GetStringWidth() or 0
        end
        return math.max(minW or 0, math.ceil(tw) + BUTTON_PAD)
    end

    local function NewButton(parent, x, y, w, text, onClick)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetText(text)
        b:SetSize(FitWidth(b, w), 22)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        b.px = x
        b:SetScript("OnClick", onClick)
        return b
    end

    -- A row of buttons, the chosen one greyed; a button that would pass the page's width starts a new
    -- line. Returns a function that redraws it, the buttons and the row's real height.
    local function NewChoice(parent, x, y, options, width, get, pick)
        local buttons = {}
        local function Redraw()
            for _, b in ipairs(buttons) do b:SetEnabled(b.value ~= get()) end
        end
        local limit = (parent:GetWidth() or 0) - 8
        local cx, cy = x, y
        for i, opt in ipairs(options) do
            local b = NewButton(parent, cx, cy, width, opt.label, function()
                pick(opt.value); Redraw()
            end)
            if cx > x and limit > 0 and cx + b:GetWidth() > limit then
                cx, cy = x, cy - 26
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", parent, "TOPLEFT", cx, cy)
                b.px = cx
            end
            cx = cx + b:GetWidth() + 4
            b.value = opt.value
            buttons[i] = b
        end
        Redraw()
        Track(Redraw)
        return Redraw, buttons, (y - cy) + 22
    end

    local function NewHeader(parent, y, text)
        local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y)
        h:SetText(text)
        local line = parent:CreateTexture(nil, "ARTWORK")
        line:SetSize(FRAME_W - 70, 1)
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, y - 16)
        line:SetColorTexture(0.3, 0.3, 0.4, 0.6)
        return h
    end

    local function NewNote(parent, x, y, width, text)
        local n = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        n:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        n:SetWidth(width)
        n:SetJustifyH("LEFT")
        n:SetText(text)
        return n
    end

    -- ── Tabs and pages ────────────────────────────────────────────────────

    local TAB_Y = -44
    local tabNames = { L["Getting Started"], L["Display"], L["Lists"], L["Spells"], L["Plans"], L["Profiles"] }
    local tabs, pages = {}, {}

    local contentArea = CreateFrame("Frame", nil, f, CC.BackdropTemplate)
    contentArea:SetSize(FRAME_W - 32, FRAME_H - (-TAB_Y) - TAB_H - 22)
    contentArea:SetPoint("TOPLEFT", f, "TOPLEFT", 16, TAB_Y - TAB_H - 4)
    contentArea:SetBackdrop({
        bgFile  = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    contentArea:SetBackdropColor(0.04, 0.04, 0.07, 1)
    contentArea:SetBackdropBorderColor(0.25, 0.25, 0.35, 0.8)
    local contentSolid = contentArea:CreateTexture(nil, "BACKGROUND", nil, -8)
    contentSolid:SetPoint("TOPLEFT", contentArea, "TOPLEFT", 2, -2)
    contentSolid:SetPoint("BOTTOMRIGHT", contentArea, "BOTTOMRIGHT", -2, 2)
    contentSolid:SetColorTexture(0.04, 0.04, 0.07, 1)
    local CAW = contentArea:GetWidth() - 8
    local CAH = contentArea:GetHeight() - 8

    local function ShowPage(index)
        for i, p in ipairs(pages) do
            p:SetShown(i == index)
            tabs[i]:SetEnabled(i ~= index)
        end
        f.page = index
        if index == 5 and CC.RefreshTeamTicks then CC:RefreshTeamTicks() end
        if index == 1 and CC.startPage then CC.startPage.refresh() end
    end
    f.ShowPage = ShowPage   -- another file opens a tab by its number (the board's Edit plan: 5, Plans)
    for i, name in ipairs(tabNames) do
        local t = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        t:SetSize(i == 1 and 112 or 80, TAB_H)
        t:SetText(name)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", 16 + (i == 1 and 0 or 114 + (i - 2) * 82), TAB_Y)
        t:SetScript("OnClick", function() ShowPage(i) end)
        tabs[i] = t
    end

    local function NewPage(scrolling)
        if scrolling then
            local scroll = CreateFrame("ScrollFrame", nil, contentArea, "UIPanelScrollFrameTemplate")
            scroll:SetSize(CAW - 16, CAH)
            scroll:SetPoint("TOPLEFT", contentArea, "TOPLEFT", 4, -4)
            local content = CreateFrame("Frame", nil, scroll)
            content:SetWidth(CAW - 32)
            scroll:SetScrollChild(content)
            return scroll, content
        end
        local p = CreateFrame("Frame", nil, contentArea)
        p:SetSize(CAW, CAH)
        p:SetPoint("TOPLEFT", contentArea, "TOPLEFT", 4, -4)
        return p, p
    end

    -- ══ Page 1: Getting Started ═══════════════════════════════════════════
    -- Pick and see: the seven windows as a list with each one's On tick; the picked one's name, its line and
    -- notes on its parts, with Lock, Reset and Show it now (a sample on the real window, Tour.lua). Under
    -- them the CooldownTimeline3 card, Take the tour and Report a problem.

    local startPage = NewPage(false)
    pages[1] = startPage
    do
    local LIST_X, RIGHT_X = 4, 176
    local RIGHT_W = CAW - RIGHT_X - 8
    -- the wrapped height of a text: what the game says, or at least what its characters need (6.5 pixels each,
    -- 13 a line), so a long line never runs into the next
    local function TextHeight(fs, text, width, perChar, lineH)
        local lines = math.max(1, math.ceil(#text * perChar / width))
        return math.max(fs:GetStringHeight() or 0, lines * lineH)
    end

    local intro = NewNote(startPage, 4, -2, CAW - 16, L["Everyone in your group who runs CooldownCollaborator shares their cooldowns. Pick a window to see what it shows. Settings > Display (or /cdc panel) puts them in one panel."])
    local INTRO_H = TextHeight(intro, L["Everyone in your group who runs CooldownCollaborator shares their cooldowns. Each window is a part of the panel on the left; pick one to see it. Settings > Display (or /cdc separate) gives each window its own place."], CAW - 16, 6.5, 13)
    local TOP_Y = -(INTRO_H + 12)

    -- left: the windows, each with its On tick
    local rows = {}
    local picked
    local RenderPick
    for i, w in ipairs(CC.WINDOWS) do
        local row = {}
        local y = TOP_Y - (i - 1) * 28
        row.on = CreateFrame("CheckButton", nil, startPage, "UICheckButtonTemplate")
        row.on:SetSize(22, 22)
        row.on:SetPoint("TOPLEFT", startPage, "TOPLEFT", LIST_X, y)
        row.on:SetScript("OnClick", function(widget) CC:SetWindowOn(w, widget:GetChecked() and true or false) end)
        row.pick = CreateFrame("Button", nil, startPage, "UIPanelButtonTemplate")
        row.pick:SetText(w.label)
        row.pick:SetSize(FitWidth(row.pick, 110), 22)
        row.pick:SetPoint("TOPLEFT", startPage, "TOPLEFT", LIST_X + 26, y)
        row.pick:SetScript("OnClick", function() RenderPick(w); CC:ShowWindowNow(w) end)   -- pick and see
        row.window = w
        rows[i] = row
    end

    -- right: the picked window
    local nameFS = startPage:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    nameFS:SetPoint("TOPLEFT", startPage, "TOPLEFT", RIGHT_X, TOP_Y)
    local lineFS = startPage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lineFS:SetWidth(RIGHT_W)
    lineFS:SetJustifyH("LEFT")
    local noteFS = {}
    for i = 1, 4 do
        local n = startPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        n:SetWidth(RIGHT_W)
        n:SetJustifyH("LEFT")
        noteFS[i] = n
    end
    local lockCB = CreateFrame("CheckButton", nil, startPage, "UICheckButtonTemplate")
    lockCB:SetSize(22, 22)
    local lockLbl = startPage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lockLbl:SetPoint("LEFT", lockCB, "RIGHT", 2, 0)
    lockLbl:SetText(L["Lock"])
    lockCB:SetScript("OnClick", function(widget)
        if picked then CC:SetOneWindowLocked(picked, widget:GetChecked() and true or false) end
    end)
    local resetBtn = CreateFrame("Button", nil, startPage, "UIPanelButtonTemplate")
    resetBtn:SetText(L["Reset"])
    resetBtn:SetSize(FitWidth(resetBtn, 60), 22)
    resetBtn:SetScript("OnClick", function() if picked then CC:ResetWindow(picked) end end)
    resetBtn:SetScript("OnEnter", function(widget)
        if not picked then return end
        GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
        GameTooltip:SetText(string.format(L["Reset %s"], picked.label))
        GameTooltip:AddLine(HeldInPanel(CC) and L["Puts it back in its place in the panel; its own window's place is reset too."]
            or L["Moves the window back to where it starts."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local showBtn = CreateFrame("Button", nil, startPage, "UIPanelButtonTemplate")
    showBtn:SetText(L["Show it now"])
    showBtn:SetSize(FitWidth(showBtn, 90), 22)
    showBtn:SetScript("OnClick", function() if picked then CC:ShowWindowNow(picked) end end)
    showBtn:SetScript("OnEnter", function(widget)
        GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Show it now"])
        GameTooltip:AddLine(L["Shows the window with made-up players for 20 seconds, even on your own. Nothing is sent to your group."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    showBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    RenderPick = function(w)
        picked = w
        startPage.picked = w
        local help = CC.WINDOW_HELP[w.key] or { line = "", notes = {} }
        nameFS:SetText(w.label)
        lineFS:SetText(help.line)
        lineFS:ClearAllPoints()
        lineFS:SetPoint("TOPLEFT", startPage, "TOPLEFT", RIGHT_X, TOP_Y - 28)
        local y = TOP_Y - 28 - TextHeight(lineFS, help.line, RIGHT_W, 7.4, 15) - 8
        for i, n in ipairs(noteFS) do
            local text = help.notes[i]
            if text then
                local numbered = string.format(L["%d. %s"], i, text)
                n:SetText(numbered)
                n:ClearAllPoints()
                n:SetPoint("TOPLEFT", startPage, "TOPLEFT", RIGHT_X, y)
                y = y - TextHeight(n, numbered, RIGHT_W, 6.5, 13) - 5
                n:Show()
            else
                n:SetText("")
                n:Hide()
            end
        end
        y = y - 6
        lockCB:ClearAllPoints()
        lockCB:SetPoint("TOPLEFT", startPage, "TOPLEFT", RIGHT_X, y)
        resetBtn:ClearAllPoints()
        resetBtn:SetPoint("TOPLEFT", startPage, "TOPLEFT", RIGHT_X + 80, y)
        showBtn:ClearAllPoints()
        showBtn:SetPoint("LEFT", resetBtn, "RIGHT", 6, 0)
        startPage.rightBottom = y - 22
        lockCB:SetChecked(CC.db and CC.db[w.lockKey] and true or false)
        for _, row in ipairs(rows) do row.pick:SetEnabled(row.window ~= w) end
    end

    -- the foot: the CooldownTimeline3 card, then Take the tour and Report a problem
    local FOOT_H = 22
    local tourBtn = CreateFrame("Button", nil, startPage, "UIPanelButtonTemplate")
    tourBtn:SetText(L["Take the tour"])
    tourBtn:SetSize(FitWidth(tourBtn, 110), FOOT_H)
    tourBtn:SetPoint("BOTTOMLEFT", startPage, "BOTTOMLEFT", 4, 6)
    tourBtn:SetScript("OnClick", function() CC:StartTour(true) end)
    local reportBtn = CreateFrame("Button", nil, startPage, "UIPanelButtonTemplate")
    reportBtn:SetText(L["Report a problem"])
    reportBtn:SetSize(FitWidth(reportBtn, 130), FOOT_H)
    reportBtn:SetPoint("LEFT", tourBtn, "RIGHT", 8, 0)
    reportBtn:SetScript("OnClick", function() CC:ShowReport() end)
    startPage.tourBtn, startPage.reportBtn = tourBtn, reportBtn

    do
        local CARD_H = 84
        local card = CreateFrame("Frame", nil, startPage, CC.BackdropTemplate)
        card:SetSize(CAW - 12, CARD_H)
        card:SetPoint("BOTTOMLEFT", startPage, "BOTTOMLEFT", 2, 6 + FOOT_H + 8)
        card:SetBackdrop({
            bgFile  = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 8,
            insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        card:SetBackdropColor(0.08, 0.08, 0.14, 0.9)
        card:SetBackdropBorderColor(0.35, 0.35, 0.55, 0.9)
        local head = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        head:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
        head:SetText("CooldownTimeline3")
        local text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
        text:SetWidth(CAW - 12 - 20)
        text:SetJustifyH("LEFT")
        local btn = CreateFrame("Button", nil, card, "UIPanelButtonTemplate")
        btn:SetText(L["Open Group cooldowns settings"])
        btn:SetSize(FitWidth(btn, 190), 22)
        btn:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 10)
        btn:SetScript("OnClick", function() CC:OpenCDTL3GroupSettings() end)
        local where = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        where:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 10, 12)
        where:SetText(L["Not installed. Get it on CurseForge or Wago."])
        function card.Refresh()
            local avail = CC:BridgeAvailable()
            btn:SetShown(avail)
            where:SetShown(not avail)
            text:SetText(avail
                and L["Adds your group's cooldowns to its lanes as icons with a countdown. It decides which lane they go on."]
                or L["Adds your group's cooldowns to its timeline lanes as icons with a countdown, beside your own."])
        end
        card.button = btn
        startPage.cdtl3Card = card
    end

    startPage.refresh = function()
        -- in the one panel every window is one of its parts (Panel.lua)
        intro:SetText(HeldInPanel(CC)
            and L["Everyone in your group who runs CooldownCollaborator shares their cooldowns. Each window is a part of the panel on the left; pick one to see it. Settings > Display (or /cdc separate) gives each window its own place."]
            or L["Everyone in your group who runs CooldownCollaborator shares their cooldowns. Pick a window to see what it shows. Settings > Display (or /cdc panel) puts them in one panel."])
        for _, row in ipairs(rows) do
            row.on:SetChecked(CC:WindowIsOn(row.window))
        end
        if picked then lockCB:SetChecked(CC.db[picked.lockKey] and true or false) end
        startPage.cdtl3Card.Refresh()
    end
    startPage.rows, startPage.noteFS, startPage.nameFS, startPage.lineFS = rows, noteFS, nameFS, lineFS
    startPage.lockCB, startPage.resetBtn, startPage.showBtn = lockCB, resetBtn, showBtn
    startPage.pick = RenderPick
    RenderPick(CC.WINDOWS[1])
    end
    CC.startPage = startPage

    -- ══ Page 2: Display ═══════════════════════════════════════════════════

    local dispScroll, d = NewPage(true)
    pages[2] = dispScroll
    local y = -2

    local function NewSlider(label, lo, hi, step, lowText, highText, get, set, format)
        local sl = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        sl:SetPoint("TOPLEFT", d, "TOPLEFT", 4, y)
        sl:SetText(label)
        local slider = CreateFrame("Slider", nil, d, "OptionsSliderTemplate")
        slider:SetSize(200, 16)
        slider:SetPoint("TOPLEFT", d, "TOPLEFT", 150, y - 2)
        slider:SetMinMaxValues(lo, hi)
        slider:SetValueStep(step)
        slider:SetObeyStepOnDrag(true)
        slider:SetValue(get())
        slider.Text:SetText("")
        slider.Low:SetText(lowText)
        slider.High:SetText(highText)
        local val = d:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        val:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        val:SetText(format(get()))
        slider:SetScript("OnValueChanged", function(_, v)
            if refreshing then val:SetText(format(v)) return end
            set(v)
            val:SetText(format(v))
        end)
        Track(function() slider:SetValue(get()); val:SetText(format(get())) end)
        slider.label, slider.valueText = sl, val
        y = y - 30
        return slider
    end

    -- Looks (db.look, Essentials.lua): the frame style, background, border, font, headers and size of every CDC
    -- window and dialog; a change restyles every open one at once. ElvUI loaded: its skin, these are off.
    NewHeader(d, y, L["Looks"]); y = y - 24
    local lookParts = {}   -- every Looks control and its label, greyed while ElvUI's skin is in use
    local function LookPick(label, key, items)
        local lbl = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lbl:SetPoint("TOPLEFT", d, "TOPLEFT", 4, y - 4)
        lbl:SetText(label)
        local dd = NewDropdown(d, 150, y, 200, items, function() return CC:LookOptions()[key] end,
            function(v) CC:SetLook(key, v) end)
        Track(function() dd:Refresh() end)
        lookParts[#lookParts + 1] = { dd, lbl }
        y = y - 26
        return dd
    end
    CC.lookPicks = {}
    CC.lookPicks.style = LookPick(L["Frame style:"], "style", {
        { value = "dialog", label = L["WoW dialog"] }, { value = "tooltip", label = L["WoW tooltip"] },
        { value = "thin", label = L["WoW thin"] }, { value = "round", label = L["Rounded"] } })
    CC.lookPicks.bg = LookPick(L["Background:"], "bg", {
        { value = "dark", label = L["Dark"] }, { value = "black", label = L["Black"] },
        { value = "class", label = L["Class colour, dimmed"] } })
    y = y - 2
    CC.lookPicks.alpha = NewSlider(L["Background opacity:"], 0.3, 1, 0.05, "30%", "100%",
        function() return CC:LookOptions().alpha end, function(v) CC:SetLook("alpha", v) end,
        function(v) return string.format("%.0f%%", v * 100) end)
    lookParts[#lookParts + 1] = { CC.lookPicks.alpha, CC.lookPicks.alpha.label, slider = true }
    local cbBorder, lBorder = NewCheck(d, 4, y, L["Border"], function() return CC:LookOptions().border end,
        function(v) CC:SetLook("border", v) end)
    CC.lookPicks.border = cbBorder
    lookParts[#lookParts + 1] = { cbBorder, lBorder }
    local edgePick = NewDropdown(d, 150, y, 200, {
        { value = "style", label = L["The style's own"] }, { value = "class", label = L["Class colour"] },
        { value = "blue", label = L["CDC blue"] }, { value = "gold", label = L["Gold"] } },
        function() return CC:LookOptions().borderColor end, function(v) CC:SetLook("borderColor", v) end)
    Track(function() edgePick:Refresh() end)
    CC.lookPicks.borderColor = edgePick
    lookParts[#lookParts + 1] = { edgePick }
    y = y - 28
    CC.lookPicks.text = LookPick(L["Text size:"], "text", {
        { value = "small", label = L["Small"] }, { value = "normal", label = L["Normal"] },
        { value = "large", label = L["Large"] } })
    CC.lookPicks.font = LookPick(L["Font:"], "font", {
        { value = "default", label = L["WoW default"] }, { value = "friz", label = L["Friz Quadrata"] },
        { value = "arialn", label = L["Arial Narrow"] }, { value = "morpheus", label = L["Morpheus"] },
        { value = "skurri", label = L["Skurri"] } })
    CC.lookPicks.headers = LookPick(L["Section headers:"], "headers", {
        { value = "gold", label = L["Gold text"] }, { value = "bar", label = L["Gold text on a bar"] } })
    y = y - 2
    -- the panel's Size: the same setting as the gear's Size slider (db.panel.scale), each shows the other's change
    local sizeSlider = NewSlider(L["Panel size:"], 0.8, 1.5, 0.05, "80%", "150%",
        function() return CC:PanelScale() end, function(v) CC:SetPanelScale(v) end,
        function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end)
    CC.lookPicks.size = sizeSlider
    CC.lookScaleSync = function()
        if refreshing then return end
        refreshing = true
        sizeSlider:SetValue(CC:PanelScale())
        sizeSlider.valueText:SetText(string.format("%d%%", math.floor(CC:PanelScale() * 100 + 0.5)))
        refreshing = false
    end
    local resetLooks = NewButton(d, 4, y, 120, L["Reset looks"], function()
        CC:ResetLook()
        f.RefreshAll()
    end)
    CC.lookPicks.reset = resetLooks
    lookParts[#lookParts + 1] = { resetLooks }
    y = y - 28
    local skinNote = NewNote(d, 4, y, CAW - 40, L["ElvUI's skin is in use: these looks are off while ElvUI is loaded."])
    skinNote:SetTextColor(0.55, 0.55, 0.55)
    CC.lookPicks.skinNote = skinNote
    -- ElvUI loaded: every Looks choice greyed and the one dim line; else the line takes no room
    Track(function()
        local skinned = CC:LookSkinned()
        for _, part in ipairs(lookParts) do
            local w, lbl = part[1], part[2]
            if part.slider then
                w:EnableMouse(not skinned)
                w:SetAlpha(skinned and 0.45 or 1)
            elseif w.SetEnabled then
                w:SetEnabled(not skinned)
            end
            if lbl then
                if skinned then lbl:SetTextColor(0.5, 0.5, 0.5) else lbl:SetTextColor(1, 1, 1) end
            end
        end
        skinNote:SetShown(skinned)
    end)
    y = y - (CC:LookSkinned() and 20 or 4)

    -- Layout: the one panel or separate windows. In Separate there is no panel and so no gear, so this is the
    -- way back (also /cdc panel). In a fight CC:SetPanelMode waits for its end; the choice shows as picked.
    NewHeader(d, y, L["Layout"]); y = y - 24
    local _, _, layoutH = NewChoice(d, 4, y, {
        { label = L["One panel"], value = "panel" },
        { label = L["Separate"], value = "separate" },
    }, 110, function() return CC.panelQueuedMode or (CC:OnePanelMode() and "panel" or "separate") end,
        function(v) CC:SetPanelMode(v) end)
    y = y - layoutH - 4
    NewNote(d, 4, y, CAW - 40, L["One panel: every window is a part of one panel on the left. Separate: every window is its own window. /cdc panel or /cdc separate switches too."])
    y = y - 34

    NewHeader(d, y, L["Panel"]); y = y - 24
    NewCheck(d, 4, y, L["Show ready cooldowns"], function() return CC.db.showReady end,
        function(v) CC.db.showReady = v; CC:RefreshRows() end)
    y = y - 26

    local cbLock = NewCheck(d, 4, y, L["Lock windows"], function() return CC:AreWindowsLocked() end,
        function(v) CC:SetWindowsLocked(v) end)
    CC.lockCheck = cbLock
    -- /cdc lock and /cdc unlock may have changed it while this window was closed
    -- (the window shows what is set now: /cdc lock, a profile switch or guild sharing may have changed it)
    f:SetScript("OnShow", function()
        f.RefreshAll()
        -- Getting Started opens with the main panel picked
        if CC.startPage and CC.startPage.pick then CC.startPage.pick(CC.WINDOWS[1]) end
    end)
    -- a sample window (Tour.lua) ends with Settings
    f:HookScript("OnHide", function() CC:HideSample() end)
    y = y - 26

    NewCheck(d, 4, y, L["Hide minimap button"], function() return CC.db.minimapHide end, function(v)
        CC.db.minimapHide = v
        if CC.minimapBtn then CC.minimapBtn:SetShown(not v) end
    end)
    y = y - 26

    -- CDTL3 bridge: greyed/hidden unless CDTL3 (with the timer API) is loaded
    local bridgeTip = L["Your cooldowns and your group's show as icons with a countdown on CooldownTimeline3's lanes. CooldownTimeline3 decides which lane. Change it in CooldownTimeline3 under Filters > Defaults > Group cooldowns."]
    local cbBridge, lBridge = NewCheck(d, 4, y, L["Show group cooldowns on CooldownTimeline3's lanes"],
        function() return CC.db.showOnCDTL3 ~= false end, function(v) CC:SetShowOnCDTL3(v) end, bridgeTip)
    function CC:RefreshBridgeOption()
        local avail = CC:BridgeAvailable()
        cbBridge:SetShown(avail)
        lBridge:SetShown(avail)
        cbBridge:SetChecked(CC.db.showOnCDTL3 ~= false)
    end
    CC:RefreshBridgeOption()
    y = y - 30

    CC.guildCheck = NewCheck(d, 4, y, L["Share with my guild (adds a Guild tab to the panel)"],
        function() return CC.db.guildSync == true end, function(v) CC:SetGuildSync(v) end,
        L["Your cooldowns and who runs the addon go out on the guild channel, and the panel gets a Guild tab. Off by default."])
    y = y - 30

    NewHeader(d, y, L["Accept setups from:"]); y = y - 24
    local _, _, rowH = NewChoice(d, 4, y, {
        { label = L["Guild master and officers"], value = "officers" },
        { label = L["Any rank"], value = "any" },
        { label = L["Nobody"], value = "nobody" },
    }, 150, function() return CC.db.setupFrom or "officers" end, function(v) CC.db.setupFrom = v end)
    y = y - rowH - 8

    local lbl = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("TOPLEFT", d, "TOPLEFT", 4, y - 4)
    lbl:SetText(L["Panel style:"])
    _, _, rowH = NewChoice(d, 100, y, { { label = L["Text rows"], value = "text" }, { label = L["Icon row"], value = "icons" } }, 100,
        function() return CC.db.panelStyle or "text" end,
        function(v) CC.db.panelStyle = v; CC:RefreshRows() end)
    y = y - rowH - 10

    -- Min duration buttons
    local mdLbl = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mdLbl:SetPoint("TOPLEFT", d, "TOPLEFT", 4, y)
    mdLbl:SetText(L["Minimum cooldown to track:"])
    y = y - 22
    local durOptions = {}
    for _, val in ipairs(MIN_DURATIONS) do durOptions[#durOptions + 1] = { label = val .. "s", value = val } end
    _, _, rowH = NewChoice(d, 4, y, durOptions, 50, function() return CC.db.minDuration end,
        function(v) CC.db.minDuration = v; CC:RefreshRows() end)
    y = y - rowH - 10

    NewSlider(L["Panel opacity:"], 0.2, 1.0, 0.05, "20%", "100%",
        function() return CC.db.alpha or 0.9 end,
        function(v) CC.db.alpha = v; if CC.frame then CC.frame:SetAlpha(v) end end,
        function(v) return string.format("%.0f%%", v * 100) end)
    NewSlider(L["Panel scale:"], 0.5, 2.0, 0.1, "0.5x", "2.0x",
        function() return CC.db.scale or 1.0 end,
        function(v) CC.db.scale = v; if CC.frame then CC.frame:SetScale(v) end end,
        function(v) return string.format("%.1fx", v) end)

    y = y - 6
    NewHeader(d, y, L["When the windows show"]); y = y - 24
    _, _, rowH = NewChoice(d, 4, y, {
        { label = L["Always"], value = "always" },
        { label = L["Only in combat"], value = "combat" },
        { label = L["Only on boss fights"], value = "boss" },
    }, 150, function() return CC.db.showWindows or "always" end,
        function(v) CC.db.showWindows = v; CC:RefreshAllViews() end)
    y = y - rowH - 6
    NewNote(d, 4, y, CAW - 40, L["The main panel, the Essentials bar and the Lane view. Closing a window yourself still keeps it shut."])
    y = y - 30

    NewCheck(d, 4, y, L["Lighter mode"], function() return CC.db.lighterMode == true end,
        function(v) CC.db.lighterMode = v end,
        L["Refreshes the panel and the Essentials bar every second instead of every half second, and the Lane view every half second instead of every fifth. /cdc debug shows the rates."])
    y = y - 30
    d:SetHeight(-y + 10)

    -- ══ Page 3: Bars & Lists ══════════════════════════════════════════════

    local listScroll, b = NewPage(true)
    pages[3] = listScroll
    y = -2

    NewHeader(b, y, L["Essentials bar: buff counts"]); y = y - 24
    local shownCounts = {}
    local function CountsShown()
        wipe(shownCounts)
        for _, k in ipairs(CC.db.essentialsBuffCounts or {}) do shownCounts[k] = true end
    end
    for i, key in ipairs(CC:BuffCountKeys()) do
        local count = CC.BuffCounts and CC.BuffCounts[key]
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        CountsShown()
        NewCheck(b, 4 + col * 240, y - rowN * 24, count and count.label or key,
            function() return shownCounts[key] == true end,
            function(v) CC:SetBuffCountShown(key, v) end)
    end
    y = y - math.ceil(#CC:BuffCountKeys() / 2) * 24 - 6
    do
        local aimLbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        aimLbl:SetPoint("TOPLEFT", b, "TOPLEFT", 4, y)
        aimLbl:SetText(L["Green from this many players:"])
        local slider = CreateFrame("Slider", nil, b, "OptionsSliderTemplate")
        slider:SetSize(180, 16)
        slider:SetPoint("TOPLEFT", b, "TOPLEFT", 220, y - 2)
        slider:SetMinMaxValues(0, 40)
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        slider.Text:SetText("")
        slider.Low:SetText(L["whole group"])
        slider.High:SetText("40")
        local val = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        val:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        local function Say(v) val:SetText(v > 0 and tostring(v) or L["whole group"]) end
        local aim = tonumber(CC.db.essentialsBuffAim) or 0
        slider:SetValue(aim)
        Say(aim)
        slider:SetScript("OnValueChanged", function(_, v)
            v = math.floor(v + 0.5)
            if not refreshing then CC.db.essentialsBuffAim = v end
            Say(v)
        end)
        Track(function() slider:SetValue(tonumber(CC.db.essentialsBuffAim) or 0) end)
        y = y - 34
    end

    -- A list of spells with ticks, two to a line; returns the next y.
    local function SpellTicks(list, isOn, setOn)
        for i, id in ipairs(list) do
            local data = CC.SpellData[id]
            local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
            local cb, lb = NewCheck(b, 4 + col * 240, y - rowN * 22, data.name or tostring(id),
                function() return isOn(id) end, function(v) setOn(id, v) end)
            cb:SetSize(20, 20)
            lb:SetFontObject(GameFontHighlightSmall)
            lb:SetWidth(190)
            lb:SetJustifyH("LEFT")
        end
        y = y - math.ceil(#list / 2) * 22 - 6
    end

    NewHeader(b, y, L["Essentials bar: Defensives line"]); y = y - 24
    NewNote(b, 4, y, CAW - 40, L["The cooldowns the line counts. Unticking every one goes back to every external and raid cooldown."])
    y = y - 30
    SpellTicks(CC:DefensiveCandidates(), function(id) return CC:DefensiveIsCounted(id) end,
        function(id, v) CC:SetDefensiveCounted(id, v); CC:RefreshView("RefreshEssentials") end)

    NewHeader(b, y, L["Burst line: your counted spells"]); y = y - 24
    NewNote(b, 4, y, CAW - 40, L["Your own cooldowns the burst line shows. Unticking every one goes back to your personal and raid cooldowns of 90 s or more."])
    y = y - 30
    SpellTicks(CC:BurstCandidates(), function(id) return CC:BurstIsCounted(id) end,
        function(id, v) CC:SetBurstCounted(id, v); CC:RefreshView("RefreshBurstLine") end)

    NewHeader(b, y, L["Rezzers to skip"]); y = y - 24
    NewNote(b, 4, y, CAW - 40,
        L["Last choice: asked only when nobody else can. Never: not asked at all. The rez call and the dead list both follow it."])
    y = y - 30
    local skipInput = CreateFrame("EditBox", nil, b, "InputBoxTemplate")
    skipInput:SetSize(150, 22)
    skipInput:SetPoint("TOPLEFT", b, "TOPLEFT", 10, y)
    skipInput:SetAutoFocus(false)
    skipInput:SetMaxLetters(60)
    skipInput:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
    local function SkipName()
        local text = skipInput:GetText()
        if (not text or text == "") and UnitExists("target") then
            local ok, name = pcall(CC.FullName, CC, "target")
            text = ok and name and CC:ShortName(name) or ""
        end
        return text
    end
    local function AddSkip(mode)
        if CC:SetRezSkip(SkipName(), mode) then skipInput:SetText("") end
    end
    NewButton(b, 166, y + 1, 90, L["Last choice"], function() AddSkip("last") end)
    NewButton(b, 260, y + 1, 60, L["Never"], function() AddSkip("never") end)
    y = y - 26
    NewNote(b, 10, y, CAW - 50, L["Type a player's name, or leave it empty to use your target."])
    y = y - 22
    local skipTop = y
    local skipRows = {}
    function CC:RefreshRezSkipList()
        for _, r in ipairs(skipRows) do r:Hide() end
        local names = {}
        for name in pairs(CC.db.rezSkip or {}) do names[#names + 1] = name end
        table.sort(names)
        for i, name in ipairs(names) do
            local r = skipRows[i]
            if not r then
                r = CreateFrame("Frame", nil, b)
                r:SetSize(CAW - 40, 22)
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.text:SetPoint("LEFT", r, "LEFT", 6, 0)
                r.mode = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
                r.mode:SetSize(90, 18)
                r.mode:SetPoint("LEFT", r, "LEFT", 220, 0)
                r.rm = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
                r.rm:SetSize(56, 18)
                r.rm:SetPoint("LEFT", r.mode, "RIGHT", 4, 0)
                r.rm:SetText(L["Remove"])
                skipRows[i] = r
            end
            r:SetPoint("TOPLEFT", b, "TOPLEFT", 4, skipTop - (i - 1) * 22)
            r.text:SetText(name)
            local mode = CC.db.rezSkip[name]
            r.mode:SetText(mode == "never" and L["Never"] or L["Last choice"])
            r.mode:SetScript("OnClick", function()
                CC:SetRezSkip(name, mode == "never" and "last" or "never")
            end)
            r.rm:SetScript("OnClick", function() CC:SetRezSkip(name, nil) end)
            r:Show()
        end
        b:SetHeight(-skipTop + #names * 22 + 14)
    end
    CC:RefreshRezSkipList()

    -- ══ Page 4: Spells ════════════════════════════════════════════════════

    local spellPage = NewPage(false)
    pages[4] = spellPage

    -- Your role (P2): cards that pick the spells by kind, and the kinds one by one underneath
    local roleHdr = spellPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    roleHdr:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, -6)
    roleHdr:SetText(L["Your role"])
    NewNote(spellPage, 4, -24, CAW - 16, L["Picks the spells this window tracks. Tick or untick any spell below afterwards."])

    local ROLE_W, ROLE_H = 168, 46
    local roleCards = {}
    CC.roleCards = roleCards
    for i, key in ipairs({ "everything", "simple", "healer", "tank", "dps", "custom" }) do
        local info = key == "custom" and CC.CUSTOM_ROLE or CC.PRESETS[key]
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local card = CreateFrame("Button", nil, spellPage, CC.BackdropTemplate)
        card:SetSize(ROLE_W - 4, ROLE_H - 4)
        card:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4 + col * ROLE_W, -44 - row * ROLE_H)
        card:SetBackdrop({
            bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        card:SetBackdropColor(0.08, 0.08, 0.14, 0.9)
        local nm = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        nm:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -6)
        nm:SetText(info.label)
        local ds = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        ds:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -2)
        ds:SetWidth(ROLE_W - 22)
        ds:SetJustifyH("LEFT")
        ds:SetText(info.desc)
        card.key = key
        if key ~= "custom" then   -- My own only lights up: it is what hand-ticking leaves
            local hl = card:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.08)
            card:SetScript("OnClick", function() CC:ApplyShowPreset(key) end)
        end
        roleCards[#roleCards + 1] = card
    end
    local function RedrawRoles()
        local cur = CC.db.showPreset or "everything"
        for _, card in ipairs(roleCards) do
            card.picked = card.key == cur
            if card.picked then card:SetBackdropBorderColor(1, 0.82, 0, 1) else card:SetBackdropBorderColor(0.35, 0.35, 0.5, 1) end
        end
    end

    -- Kinds of spells: folded, closed until the small button opens it
    local KINDS_Y = -44 - 2 * ROLE_H - 2
    local kindChecks, kindsOpen = {}, false
    local kindsBtn
    local LayoutSpellPage   -- below
    for i, kind in ipairs(CC:KindsPresent()) do
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        local cb, lb = NewCheck(spellPage, 14 + col * 240, KINDS_Y - 28 - rowN * 22, KIND_LABEL[kind],
            function() return CC:KindIsShown(kind) end, function(v) CC:SetKindShown(kind, v) end,
            L["Switches every default spell of this kind on or off. The role becomes My own."])
        cb:SetSize(20, 20)
        cb:Hide(); lb:Hide()
        kindChecks[#kindChecks + 1] = { cb = cb, lb = lb, kind = kind }
    end
    local function ShowKinds(open)
        kindsOpen = open
        for _, k in ipairs(kindChecks) do k.cb:SetShown(open); k.lb:SetShown(open) end
        kindsBtn:SetText((open and "- " or "+ ") .. L["Kinds of spells"])
        kindsBtn:SetWidth(FitWidth(kindsBtn, 120))
        if LayoutSpellPage then LayoutSpellPage() end
    end
    kindsBtn = NewButton(spellPage, 4, KINDS_Y, 120, "+ " .. L["Kinds of spells"], function() ShowKinds(not kindsOpen) end)
    CC.kindsToggle = kindsBtn
    CC.kindChecks = kindChecks
    kindsBtn:SetHeight(20)

    function CC:RefreshPresetButtons()
        RedrawRoles()
        for _, k in ipairs(kindChecks) do k.cb:SetChecked(CC:KindIsShown(k.kind)) end
    end
    Track(function() CC:RefreshPresetButtons() end)

    -- sub-tabs and grouping (placed by LayoutSpellPage, under the kinds when they are open)
    local SUB_Y = KINDS_Y - 28
    local tabDefault = NewButton(spellPage, 4, SUB_Y, 110, L["Default Spells"], function() end)
    local tabCustom  = NewButton(spellPage, 118, SUB_Y, 110, L["Custom Spells"], function() end)
    local groupLbl = spellPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    groupLbl:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 270, SUB_Y - 5)
    groupLbl:SetText(L["Group by:"])
    local redrawGroup, groupButtons = NewChoice(spellPage, 330, SUB_Y, {
        { label = L["Class"], value = "class" }, { label = L["Kind"], value = "kind" },
    }, 80, function() return CC.db.spellGroupBy or "class" end,
        function(v) CC.db.spellGroupBy = v; CC:RefreshDefaultSpellList() end)

    local LIST_Y = SUB_Y - 28
    local LIST_H = CAH - (-LIST_Y) - 4

    -- ── Default spells panel ──

    local defPanel = CreateFrame("ScrollFrame", "CCDefScroll", spellPage, "UIPanelScrollFrameTemplate")
    defPanel:SetSize(CAW - 24, LIST_H)
    defPanel:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, LIST_Y)

    local defContent = CreateFrame("Frame", nil, defPanel)
    defContent:SetWidth(CAW - 40)
    defPanel:SetScrollChild(defContent)

    self.defaultSpellContent = defContent

    -- ── Custom spells panel ──

    local custPanel = CreateFrame("Frame", nil, spellPage)
    custPanel:SetSize(CAW - 8, LIST_H)
    custPanel:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, LIST_Y)
    custPanel:Hide()

    -- Instruction
    local hint = custPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", custPanel, "TOPLEFT", 4, -4)
    hint:SetText(L["Type a spell name or ID, then set its cooldown duration and click Add.\nClick the box, then shift-click a spell in your spellbook to fill it in."])
    hint:SetJustifyH("LEFT")
    hint:SetWidth(CAW - 24)

    local spellInput = CreateFrame("EditBox", "CCSpellInput", custPanel, "InputBoxTemplate")
    spellInput:SetSize(180, 22)
    spellInput:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 2, -10)
    spellInput:SetAutoFocus(false)
    spellInput:SetNumeric(false)
    spellInput:SetMaxLetters(128)
    spellInput:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)

    local preview = custPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    preview:SetPoint("LEFT", spellInput, "RIGHT", 8, 0)
    preview:SetWidth(160)
    preview:SetTextColor(0.5, 0.85, 1)

    local durLbl = custPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    durLbl:SetPoint("TOPLEFT", spellInput, "BOTTOMLEFT", 0, -10)
    durLbl:SetText(L["Duration (sec):"])

    local durInput = CreateFrame("EditBox", "CCDurInput", custPanel, "InputBoxTemplate")
    durInput:SetSize(60, 22)
    durInput:SetPoint("LEFT", durLbl, "RIGHT", 6, 0)
    durInput:SetAutoFocus(false)
    durInput:SetNumeric(true)
    durInput:SetMaxLetters(5)
    durInput:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)

    local addBtn = CreateFrame("Button", nil, custPanel, "UIPanelButtonTemplate")
    addBtn:SetSize(80, 22)
    addBtn:SetPoint("LEFT", durInput, "RIGHT", 8, 0)
    addBtn:SetText(L["Add Spell"])

    local pendingID = nil

    local function TakeSpellID(id)
        pendingID = id
        spellInput:SetText(tostring(id))
        local name = LookupSpellName(id)
        preview:SetText(name or ("|cFFFF4444" .. L["Unknown"] .. "|r"))
    end

    -- A shift-clicked spell link goes to the game's link-insert call, which only knows chat boxes.
    -- Follow it (after it runs, so chat is untouched) and take the link while this box has focus.
    -- The call is ChatFrameUtil.InsertLink on the newer interface and ChatEdit_InsertLink on the
    -- older; each is hooked where it exists, and taking the same link twice is harmless.
    local function OnLinkInserted(link)
        if not spellInput:HasFocus() then return end
        local id = SpellIDFromLink(link)
        if id then TakeSpellID(id) end
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", OnLinkInserted)
    end
    ---@diagnostic disable-next-line: undefined-global
    if ChatEdit_InsertLink then
        pcall(hooksecurefunc, "ChatEdit_InsertLink", OnLinkInserted)
    end

    spellInput:SetScript("OnTextChanged", function(widget, userInput)
        if not userInput then return end
        local text = widget:GetText()
        local linkID = text:match("|Hspell:(%d+)")
        if linkID then
            TakeSpellID(tonumber(linkID))
            return
        end
        pendingID = ResolveSpell(text)
        if pendingID then
            local name = LookupSpellName(pendingID)
            preview:SetText(name or ("|cFFFF4444" .. L["Unknown ID"] .. "|r"))
        elseif text:len() > 0 then
            preview:SetText("|cFF888888" .. L["resolving..."] .. "|r")
        else
            preview:SetText("")
        end
    end)

    addBtn:SetScript("OnClick", function()
        local sid = pendingID or ResolveSpell(spellInput:GetText())
        local dur = tonumber(durInput:GetText())
        if CC:AddCustomSpell(sid, dur) then
            spellInput:SetText(""); durInput:SetText(""); preview:SetText("")
            pendingID = nil
            CC:RefreshSpellList()
        end
    end)

    -- Custom list scroll
    local listHdr = custPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    listHdr:SetPoint("TOPLEFT", durLbl, "BOTTOMLEFT", 0, -18)
    listHdr:SetText(L["Custom tracked spells:"])

    local listScroll2 = CreateFrame("ScrollFrame", "CCCustScroll", custPanel, "UIPanelScrollFrameTemplate")
    listScroll2:SetSize(CAW - 24, LIST_H - 130)
    listScroll2:SetPoint("TOPLEFT", listHdr, "BOTTOMLEFT", 0, -6)

    local listContent = CreateFrame("Frame", nil, listScroll2)
    listContent:SetWidth(CAW - 40)
    listScroll2:SetScrollChild(listContent)
    self.spellListContent = listContent

    -- ── Spell sub-tab switching ──

    local function ShowDefault()
        defPanel:Show(); custPanel:Hide()
        tabDefault:SetEnabled(false); tabCustom:SetEnabled(true)
        for _, gb in ipairs(groupButtons) do gb:Show() end
        groupLbl:Show()
    end
    local function ShowCustom()
        defPanel:Hide(); custPanel:Show()
        tabDefault:SetEnabled(true); tabCustom:SetEnabled(false)
        for _, gb in ipairs(groupButtons) do gb:Hide() end
        groupLbl:Hide()
        CC:RefreshSpellList()
    end
    LayoutSpellPage = function()
        local subY = SUB_Y - (kindsOpen and (math.ceil(#kindChecks / 2) * 22 + 6) or 0)
        tabDefault:ClearAllPoints(); tabDefault:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, subY)
        tabCustom:ClearAllPoints();  tabCustom:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 118, subY)
        groupLbl:ClearAllPoints();   groupLbl:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 270, subY - 5)
        for _, gb in ipairs(groupButtons) do
            gb:ClearAllPoints()
            gb:SetPoint("TOPLEFT", spellPage, "TOPLEFT", gb.px, subY)
        end
        local listY = subY - 28
        local listH = CAH - (-listY) - 4
        defPanel:ClearAllPoints();  defPanel:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, listY)
        custPanel:ClearAllPoints(); custPanel:SetPoint("TOPLEFT", spellPage, "TOPLEFT", 4, listY)
        defPanel:SetSize(CAW - 24, listH)
        custPanel:SetSize(CAW - 8, listH)
        listScroll2:SetSize(CAW - 24, listH - 130)
    end
    tabDefault:SetScript("OnClick", ShowDefault)
    tabCustom:SetScript("OnClick",  ShowCustom)
    redrawGroup()

    -- ══ Page 5: Plans, rotations and teams ════════════════════════════════

    local planScroll, pl = NewPage(true)
    pages[5] = planScroll
    y = -2

    local function NewEdit(parent, x, yy, w, text)
        local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        e:SetSize(w, 20)
        e:SetPoint("TOPLEFT", parent, "TOPLEFT", x, yy)
        e:SetAutoFocus(false)
        e:SetMaxLetters(120)
        e:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
        if text then e:SetText(text) end
        return e
    end

    NewHeader(pl, y, L["Raid cooldown plan"]); y = y - 24
    -- the plan editor (PlanEditor.lua): the bosses, their plans, one line per boss cast
    local editor = CC:BuildPlanEditor(pl, CAW - 40)
    editor:SetPoint("TOPLEFT", pl, "TOPLEFT", 4, y)
    editor.showTab = function() ShowPage(5) end
    CC.planEditor = editor
    Track(function() editor:Reload() end)
    planScroll:HookScript("OnShow", function() editor:Reload() end)
    editor:Reload(true)
    y = y - CC.PLAN_EDITOR_H - 8
    -- roster changes (PlanRoster.lua): off, the Before the pull checklist counts the calls that have nobody
    NewCheck(pl, 4, y, L["Swap calls when the roster changes"], function() return CC.db.planAutoSwap == true end,
        function(v) CC.db.planAutoSwap = v end,
        L["When you lead or assist: a call whose player isn't in the group goes to the same kind of spell from someone who is, out of combat, and that player is told. Off: Before the pull says how many calls have nobody, with Fix."])
    y = y - 28

    NewHeader(pl, y, L["Rotation order"]); y = y - 24
    NewNote(pl, 4, y, CAW - 40, L["A spell several players take in turn. The panel numbers the rows in this order; the group gets it when you lead or assist."])
    y = y - 30
    local rotSpell = NewEdit(pl, 4, y, 170, "")
    local rotNames = NewEdit(pl, 180, y, 270, "")
    rotNames:SetMaxLetters(400)
    y = y - 22
    NewNote(pl, 4, y, CAW - 40, L["Left: the spell's name or ID. Right: the players in order, separated by commas."])
    y = y - 20
    local rotList = pl:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    local function SayRotations()
        local lines = {}
        for sid, names in pairs(CC.db.rotations or {}) do
            local data = CC.SpellData[sid]
            local short = {}
            for _, n in ipairs(names) do short[#short + 1] = CC:ShortName(n) end
            lines[#lines + 1] = (data and data.name or tostring(sid)) .. ": " .. table.concat(short, " > ")
        end
        table.sort(lines)
        rotList:SetText(#lines > 0 and table.concat(lines, "\n") or L["No rotation orders saved."])
    end
    NewButton(pl, 4, y, 60, L["Save"], function()
        CC:SaveRotationFromText(rotSpell:GetText(), rotNames:GetText()); SayRotations()
    end)
    NewButton(pl, 68, y, 60, L["Clear"], function()
        CC:SaveRotationFromText(rotSpell:GetText(), ""); SayRotations()
    end)
    NewButton(pl, 132, y, 120, L["Fill from group"], function()
        local names = {}
        for name in pairs(CC:GetActiveGroupNames()) do names[#names + 1] = CC:ShortName(name) end
        table.sort(names)
        rotNames:SetText(table.concat(names, ", "))
    end)
    y = y - 28
    rotList:SetPoint("TOPLEFT", pl, "TOPLEFT", 4, y)
    rotList:SetWidth(CAW - 40)
    rotList:SetJustifyH("LEFT")
    SayRotations()
    y = y - 60

    NewHeader(pl, y, L["Teams"]); y = y - 24
    NewNote(pl, 4, y, CAW - 40, L["A team is a tab on the panel that lists only its members. Tick people in your group, or type names."])
    y = y - 30
    local teamName = NewEdit(pl, 4, y, 150, "")
    local teamTyped = NewEdit(pl, 160, y, 290, "")
    teamTyped:SetMaxLetters(400)
    y = y - 24
    local teamTicks = {}
    local teamTicked = {}   -- name -> true, kept while the list scrolls
    local tickRow = 0       -- rows scrolled past (two names a row)
    local tickHolder = CreateFrame("Frame", nil, pl)
    tickHolder:SetPoint("TOPLEFT", pl, "TOPLEFT", 0, y)
    tickHolder:SetSize(480, 200)
    CC.teamTicks, CC.teamTickHolder = teamTicks, tickHolder   -- (the tests look at them)
    for i = 1, 20 do
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        local cb = CreateFrame("CheckButton", nil, pl, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        cb:SetPoint("TOPLEFT", pl, "TOPLEFT", 4 + col * 240, y - rowN * 20)
        cb.label = pl:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 0, 0)
        cb:SetScript("OnClick", function(widget) if widget.who then teamTicked[widget.who] = widget:GetChecked() and true or nil end end)
        teamTicks[i] = cb
    end
    -- the group's names (every one, scrolled with the mouse wheel past the first 20)
    function CC:RefreshTeamTicks()
        local names = {}
        for name in pairs(self:GetActiveGroupNames()) do names[#names + 1] = name end
        table.sort(names)
        for name in pairs(teamTicked) do
            local here = false
            for _, n in ipairs(names) do if n == name then here = true end end
            if not here then teamTicked[name] = nil end
        end
        local maxRow = math.max(0, math.ceil(#names / 2) - 10)
        tickHolder:EnableMouseWheel(maxRow > 0)
        if tickRow > maxRow then tickRow = maxRow end
        for i, cb in ipairs(teamTicks) do
            local name = names[tickRow * 2 + i]
            cb.who = name
            cb:SetShown(name ~= nil)
            cb.label:SetShown(name ~= nil)
            cb.label:SetText(name and self:ShortName(name) or "")
            cb:SetChecked(name ~= nil and teamTicked[name] == true)
        end
    end
    tickHolder:SetScript("OnMouseWheel", function(_, delta)
        tickRow = math.max(0, tickRow - delta)
        CC:RefreshTeamTicks()
    end)
    CC:RefreshTeamTicks()
    y = y - 200
    local teamList = pl:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    local function SayTeams()
        local lines = {}
        for _, n in ipairs(CC:TeamNames()) do
            lines[#lines + 1] = n .. ": " .. table.concat(CC.db.teams[n], ", ")
        end
        teamList:SetText(#lines > 0 and table.concat(lines, "\n") or L["No teams saved."])
    end
    NewButton(pl, 4, y, 80, L["Save team"], function()
        local members = NameList(teamTyped:GetText())
        for name in pairs(teamTicked) do members[#members + 1] = CC:ShortName(name) end
        table.sort(members)
        CC:SaveTeam(teamName:GetText(), members); SayTeams()
    end)
    NewButton(pl, 88, y, 80, L["Load team"], function()
        local members = CC.db.teams[Trim(teamName:GetText())]
        if members then teamTyped:SetText(table.concat(members, ", ")) end
    end)
    NewButton(pl, 172, y, 90, L["Remove team"], function()
        CC:RemoveTeam(Trim(teamName:GetText())); SayTeams()
    end)
    y = y - 28
    teamList:SetPoint("TOPLEFT", pl, "TOPLEFT", 4, y)
    teamList:SetWidth(CAW - 40)
    teamList:SetJustifyH("LEFT")
    SayTeams()
    y = y - 60
    pl:SetHeight(-y + 10)

    -- ══ Page 6: Profiles, setups and tools ════════════════════════════════

    local profScroll, pr = NewPage(true)
    pages[6] = profScroll
    y = -2

    NewHeader(pr, y, L["Profiles"]); y = y - 24
    NewNote(pr, 4, y, CAW - 40,
        L["You can change the active profile so each character has different settings, or share one profile between characters."])
    y = y - 38
    NewButton(pr, 4, y, 120, L["Reset Profile"], function() CC:ResetProfile() end)
    y = y - 30

    local function ProfileItems(skipCurrent, skipDefault)
        local items, current = {}, CC:CurrentProfile()
        for _, name in ipairs(CC:ProfileNames()) do
            if not (skipCurrent and name == current) and not (skipDefault and name == "Default") then
                items[#items + 1] = { value = name, label = name == "Default" and L["Default"] or name }
            end
        end
        return items
    end
    local profileDrops = {}
    local function ProfileRow(label, make)
        local rowLabel = pr:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        rowLabel:SetPoint("TOPLEFT", pr, "TOPLEFT", 4, y - 4)
        rowLabel:SetText(label)
        local control = make(150, y)
        y = y - 30
        return control
    end
    profileDrops.current = ProfileRow(L["Current profile:"], function(x, yy)
        return NewDropdown(pr, x, yy, 180,
            function() return ProfileItems(false, false) end,
            function() return CC:CurrentProfile() end,
            function(name) CC:UseProfile(name) end)
    end)
    local newName = ProfileRow(L["New:"], function(x, yy)
        local e = NewEdit(pr, x + 4, yy - 1, 170, "")
        e:SetMaxLetters(40)
        e:SetScript("OnEnterPressed", function(widget)
            if CC:NewProfile(widget:GetText()) then widget:SetText("") end
            widget:ClearFocus()
        end)
        local enterNote = pr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        enterNote:SetPoint("LEFT", e, "RIGHT", 8, 0)
        enterNote:SetText(L["Type a name, then press Enter."])
        return e
    end)
    profileDrops.copy = ProfileRow(L["Copy from:"], function(x, yy)
        return NewDropdown(pr, x, yy, 180,
            function() return ProfileItems(true, false) end,
            function() return nil end,
            function(name) CC:CopyProfile(name) end, L["Pick a profile"])
    end)
    profileDrops.delete = ProfileRow(L["Delete a profile:"], function(x, yy)
        return NewDropdown(pr, x, yy, 180,
            function() return ProfileItems(true, true) end,
            function() return nil end,
            function(name) CC:DeleteProfile(name) end, L["Pick a profile"])
    end)
    CC.profileDrops = profileDrops
    CC.profileNewBox = newName
    function CC:RefreshProfileControls()
        for _, dd in pairs(profileDrops) do dd:Refresh() end
    end
    Track(function() CC:RefreshProfileControls() end)
    y = y - 4
    NewCheck(pr, 4, y, L["This character keeps its own window places"],
        function() return CC:KeepsOwnPlaces() end, function(v) CC:SetKeepOwnPlaces(v) end,
        L["Whatever profile it follows, this character's windows stay where they are now."])
    y = y - 30

    NewHeader(pr, y, L["Export and import"]); y = y - 24
    NewNote(pr, 4, y, CAW - 40, L["A setup is your tracked and custom spells, ready alerts and window places, as text."])
    y = y - 30
    NewButton(pr, 4, y, 100, L["Export setup"], function()
        CC:ShowCopyBox(L["Your setup: copy this"], CC:ExportSetup(CC:CurrentProfile()))
    end)
    NewButton(pr, 108, y, 100, L["Import setup"], function() CC:ShowImportBox() end)
    NewButton(pr, 212, y, 150, L["Undo last setup"], function()
        print("|cFF54a3ffCDC|r " .. (CC:UndoSetup() and L["Back to what you had."] or L["Nothing to undo."]))
    end)
    y = y - 28
    NewButton(pr, 4, y, 230, L["Send my setup to the guild (officers)"], function() CC:SendOfficerSetup() end)
    y = y - 22
    NewNote(pr, 4, y, CAW - 40, L["Members see a box naming you and choose Accept, Not now or Never."])
    y = y - 34

    NewHeader(pr, y, L["Layouts"]); y = y - 24
    NewNote(pr, 4, y, CAW - 40, L["Window places are kept apart for a party and a raid and switch when your group type changes."])
    y = y - 30
    NewButton(pr, 4, y, 140, L["Reset all windows"], function() CC:ResetAllWindows() end)
    y = y - 34

    NewHeader(pr, y, L["Pulls, posting and new keys"]); y = y - 24
    NewCheck(pr, 4, y, L["After a boss, say the pull's log is ready"], function() return CC.db.lastPullOffer == true end,
        function(v) CC.db.lastPullOffer = v end, L["/cdc lastpull lists the tracked cooldowns used in the last pull."])
    y = y - 26
    NewCheck(pr, 4, y, L["On a key start, ask the group for its cooldowns again"], function() return CC.db.resetOnNewRun ~= false end,
        function(v) CC.db.resetOnNewRun = v end)
    y = y - 30
    NewButton(pr, 4, y, 110, L["Last pull"], function() CC:PrintLastPull() end)
    NewButton(pr, 118, y, 110, L["Post ready"], function() CC:PostReady() end)
    y = y - 34
    NewNote(pr, 4, y, CAW - 40, L["Post ready lists these spells and who has them in raid or party chat (none ticked: rez and lust):"])
    y = y - 30
    do
        local list = {}
        for id, data in pairs(CC.SpellData) do
            if not data.consumable and (data.kind == "rez" or data.kind == "lust" or data.kind == "raid"
                or data.kind == "external" or data.kind == "mana") then list[#list + 1] = id end
        end
        table.sort(list, function(a, c) return CC.SpellData[a].name < CC.SpellData[c].name end)
        for i, id in ipairs(list) do
            local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
            local cb, lb = NewCheck(pr, 4 + col * 240, y - rowN * 22, CC.SpellData[id].name,
                function() return CC.db.postSpells[id] == true end,
                function(v) CC.db.postSpells[id] = v or nil end)
            cb:SetSize(20, 20)
            lb:SetFontObject(GameFontHighlightSmall)
        end
        y = y - math.ceil(#list / 2) * 22
    end
    pr:SetHeight(-y + 10)

    -- Getting Started opens first
    CC:RefreshPresetButtons()
    ShowDefault()
    CC:RefreshDefaultSpellList()
    CC:RefreshSpellList()
    startPage.refresh()
    ShowPage(1)

    self.optionsFrame = f
    f:Show()
end

-- ── Blizzard AddOns stub (opens the standalone frame) ────────────────────────

function CC:BuildOptionsPanel()
    local panel = CreateFrame("Frame")
    panel:SetSize(400, 120)

    local lbl = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    lbl:SetPoint("TOPLEFT", 16, -20)
    lbl:SetText("|cFF54a3ffCooldownCollaborator|r " .. CC.version)

    local note = panel:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    note:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -8)
    note:SetText(L["Click below to open the full settings window.\nYou can also right-click the minimap button or type /cdc settings."])

    local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    openBtn:SetSize(200, 26)
    openBtn:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
    openBtn:SetText(L["Open CooldownCollaborator Settings"])
    openBtn:SetScript("OnClick", function() CC:OpenOptions() end)

    -- The Settings panel where the client has it, else the old Interface
    -- Options list; neither is required (/cdc settings and the minimap button
    -- open the window), so a failure here never stops Init.
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "CooldownCollaborator")
        if ok and category then
            pcall(Settings.RegisterAddOnCategory, category)
            self.optionsCategoryID = category.ID
        end
    -- Older clients without the Settings API (Classic) use the interface options list.
    ---@diagnostic disable-next-line: undefined-global
    elseif InterfaceOptions_AddCategory then
        panel.name = "CooldownCollaborator"
        ---@diagnostic disable-next-line: undefined-global
        pcall(InterfaceOptions_AddCategory, panel)
    end
end
