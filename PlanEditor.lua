-- The plan editor on Settings' Plans tab (the planner picks in docs/RAID_LEAD_VIEW.md; the engine is
-- PlanSuggest.lua). Left: the instance picker (the kit's dropdown: Where you are, then every raid and dungeon
-- Boss.lua's CC:PlanInstances lists: Forever, Era and TBC from Data_<client>.lua's CC.InstanceInfo, Retail and MoP
-- from the journal's newest tier; the pick saved as db.planInstance, nil = Where you are, and while you stand in
-- an instance each open of the tab shows Where you are without changing the saved pick); then the bosses: Where
-- you are, the instance's (Boss.lua's CC:InstanceBosses when there, starting on the next one not killed; else the
-- bosses CDC knows from saved plans, learned times and pulls, plus "No boss"); a picked instance, its bosses in
-- the game's order (CC:PlanInstanceBosses), none killed, starting on the first, their plans for any difficulty (so
-- a plan made before the raid opens is active inside on every difficulty); and under them that boss's plans with
-- New plan, Make active and Share. Main: one line per boss cast in fight order (time, ability with its role
-- marks, the call or an empty slot; a boss with no casts known says calls go on a time), then the calls on no
-- cast by time, those
-- whose boss timer no pull has shown under "Needs a time". + Add call puts one 30 s after the last; a picked
-- call hangs on a typed time, a learned cast (< >) or a typed boss timer's text, and takes any spell of the
-- group. Clicking a slot offers three suggestions, more..., and Skip; filling one moves on to the next empty one. A
-- call that won't be back is red and the footer counts them. Top: Fill it for me (locks per line, Fill
-- again), From your best pull, Last week's plan (fixed for tonight's raid), Take turns, Bring in a note
-- (Angry Assignments or MRT, pasted or read from the addon), and the timeline view when that lane is there.
-- CC:OpenPlanEditor() opens Settings on this tab with the next boss picked; in a fight it waits for its end.

local L = CC.L

local LEFT_W, GAP = 128, 8
local LINE_H, LINES = 18, 14
local BOSS_BUTTONS, PLAN_BUTTONS = 12, 6
local NOTE_LINES = 6            -- the lines the note's text box covers
local PICK_H = 24               -- the instance picker over the boss list, and its gap
local EDITOR_H = 452
CC.PLAN_EDITOR_H = EDITOR_H

local GOLD, BLUE, RED, GREEN, SWAP, DIM = "|cFFFFD100", "|cFF54A3FF", "|cFFFF4444", "|cFF3FDC6A", "|cFFF2C14E", "|cFF9AA1AC"

local function Trim(s) return ((tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))) end

local function SpellName(id)
    local d = CC.SpellData[CC:BaseSpellID(id) or id]
    return d and d.name or string.format(L["Spell %d"], id or 0)
end

local function CallText(spellID, player)
    local d = CC.SpellData[CC:BaseSpellID(spellID) or spellID]
    return SpellName(spellID) .. " · " .. CC:ClassColorName(player or "?", d and d.class)
end

local function TagText(tags)
    local out = {}
    if tags and tags.healer then out[#out + 1] = GREEN .. L["Healer"] .. "|r" end
    if tags and tags.tank then out[#out + 1] = BLUE .. L["Tank"] .. "|r" end
    if tags and tags.deadly then out[#out + 1] = RED .. L["Deadly"] .. "|r" end
    return table.concat(out, " ")
end

-------------------------------------------------------------------------------
-- The bosses and their plans (no frames)
-------------------------------------------------------------------------------

-- The bosses the editor lists, the index of the one to start on, and { instanceName, difficultyName } when the
-- instance list gives them: { id, name, killed, difficulty, none }.
-- With Boss.lua's instance list: its bosses, starting on the first not killed ("No boss" after them only when a
-- plan has none). Without it: the bosses of saved plans, learned times and kept pulls, and "No boss".
-- pick: an instance from the picker (Boss.lua CC:PlanInstances' id), its bosses in the game's order for any
-- difficulty (anyDifficulty), none killed, info.picked set; nil = Where you are.
function CC:PlanEditorBosses(pick)
    local db = self.db or {}
    local list = {}
    local noBossPlan = false
    for _, p in pairs(type(db.plans) == "table" and db.plans or {}) do
        if type(p) == "table" and not p.boss then noBossPlan = true end
    end
    local info = {}
    local got
    if pick ~= nil and self.PlanInstanceBosses then
        local ok, res = pcall(self.PlanInstanceBosses, self, pick)
        if ok and type(res) == "table" then got, info.picked = res, true end
    end
    if not got and self.InstanceBosses then
        -- Boss.lua: { instanceName, difficultyID, difficultyName, bosses = { { encounter, journal, name, killed } } },
        -- or a bare list of bosses
        local ok, res = pcall(self.InstanceBosses, self)
        got = ok and type(res) == "table" and res or nil
    end
    if got then
        local bosses = type(got.bosses) == "table" and got.bosses or got
        info.instanceName = type(got.instanceName) == "string" and got.instanceName or nil
        info.difficultyName = not info.picked and type(got.difficultyName) == "string" and got.difficultyName or nil
        local difficulty = not info.picked and tonumber(got.difficultyID) or nil
        for _, b in ipairs(bosses) do
            local id = type(b) == "table" and tonumber(b.encounter or b.id or b.encounterID)
            if id then
                list[#list + 1] = { id = id, name = type(b.name) == "string" and b.name or string.format(L["Boss %d"], id),
                    killed = not info.picked and (b.killed or b.defeated) and true or false,
                    difficulty = not info.picked and (tonumber(b.difficulty) or difficulty) or nil,
                    anyDifficulty = info.picked or nil }
            end
        end
    end
    local fromInstance = #list > 0
    if not fromInstance then
        local names = {}
        for _, p in pairs(type(db.plans) == "table" and db.plans or {}) do
            if type(p) == "table" and p.boss then names[p.boss] = names[p.boss] or p.bossName or false end
        end
        for _, q in ipairs(type(db.pulls) == "table" and db.pulls or {}) do
            if type(q) == "table" and q.encounter then names[q.encounter] = names[q.encounter] or q.boss or false end
        end
        for id in pairs(type(db.bossTimes) == "table" and db.bossTimes or {}) do
            if type(id) == "number" and names[id] == nil then names[id] = false end
        end
        local soon = self.encounterNow or self.nextBoss
        if soon and soon.id and names[soon.id] == nil then names[soon.id] = soon.name or false end
        for id, name in pairs(names) do
            list[#list + 1] = { id = id, name = name or string.format(L["Boss %d"], id) }
        end
        table.sort(list, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
    end
    if not fromInstance or noBossPlan then list[#list + 1] = { name = L["No boss"], none = true } end
    local picked
    if fromInstance then
        for i, b in ipairs(list) do
            if not b.killed and not b.none then picked = i; break end
        end
    end
    if not picked then
        local soon = self.encounterNow or self.nextBoss
        for i, b in ipairs(list) do
            if soon and b.id == soon.id then picked = i end
        end
    end
    return list, picked or 1, info
end

-- The difficulty a boss's plans are made for: none for a boss of a picked instance; the instance list's, the
-- boss being (or about to be) pulled, the newest kept pull of it, else the learned difficulty with the most
-- pulls; nil = any.
function CC:PlanEditorDifficulty(b)
    if not (b and b.id) or b.anyDifficulty then return nil end
    if b.difficulty then return b.difficulty end
    local soon = self.encounterNow or self.nextBoss
    if soon and soon.id == b.id and soon.difficulty then return soon.difficulty end
    local pulls = self.PullsFor and self:PullsFor(b.id, nil) or {}
    if pulls[#pulls] and pulls[#pulls].difficulty then return pulls[#pulls].difficulty end
    local byBoss = self.db and type(self.db.bossTimes) == "table" and self.db.bossTimes[b.id]
    local best, most
    for d, known in pairs(type(byBoss) == "table" and byBoss or {}) do
        local n = type(known) == "table" and tonumber(known.pulls) or 0
        if d ~= 0 and (not most or n > most) then best, most = d, n end
    end
    return best
end

-- A saved plan's names for a boss (nil: plans with none), newest first.
function CC:PlanNamesFor(boss)
    local names = {}
    for name, p in pairs(self.db and self.db.plans or {}) do
        if type(p) == "table" and p.boss == boss then names[#names + 1] = name end
    end
    table.sort(names, function(a, b)
        local ta, tb = tonumber(self.db.plans[a].at) or 0, tonumber(self.db.plans[b].at) or 0
        if ta ~= tb then return ta > tb end
        return a < b
    end)
    return names
end

-- Is this saved plan the active one for its boss (or the one active plan with no boss)?
function CC:PlanIsActive(name)
    local p = self.db and self.db.plans and self.db.plans[name]
    if type(p) ~= "table" then return false end
    if p.boss then
        local byBoss = type(self.db.activePlans) == "table" and self.db.activePlans or {}
        return byBoss[self:PlanKey(p.boss, p.difficulty)] == name
    end
    return self.db.activePlan == name
end

-- The plan to open for a boss: its active plan, else its newest.
local function StartPlanName(boss)
    for _, name in ipairs(CC:PlanNamesFor(boss)) do
        if CC:PlanIsActive(name) then return name end
    end
    return CC:PlanNamesFor(boss)[1]
end

-- "Vexmora", "Vexmora 2", ... a name no saved plan has.
local function FreeName(base)
    base = Trim(base) ~= "" and Trim(base) or L["Raid plan"]
    if not (CC.db.plans and CC.db.plans[base]) then return base end
    for n = 2, 99 do
        local name = string.format("%s %d", base, n)
        if not CC.db.plans[name] then return name end
    end
    return base
end

local function CopyPlan(p)
    local out = { rows = {}, boss = p and p.boss, difficulty = p and p.difficulty, bossName = p and p.bossName }
    for _, r in ipairs(p and p.rows or {}) do
        out.rows[#out.rows + 1] = { timer = r.timer, at = r.at, player = r.player, spellID = r.spellID }
    end
    return out
end

-------------------------------------------------------------------------------
-- The window part
-------------------------------------------------------------------------------

local function NewText(parent, font, x, y, w)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if w then fs:SetWidth(w) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- A button no narrower than minW (the kit's button fits its text; the editor wants a floor).
local function SizeToText(b, minW)
    if b.fixedWidth then return end
    b:SetWidth(math.max(minW or 0, b:GetWidth() or 0))
end

-- A kit button (CC:NewButton, the mockup's .btn) whose click goes to ed:Do(button.action, button.arg).
local function NewButton(ed, parent, text, action, width)
    local b = CC:NewButton(parent, text, width)
    SizeToText(b, 40)
    b.action = action
    b:SetScript("OnClick", function(widget) ed:Do(widget.action, widget.arg) end)
    return b
end

-- A flat text button (a boss, a plan, a line's lock): text, an ACCENT hover fill (hoverA) and a "picked" band
-- in ACCENT (selA), as .pe-plan / .pe-row: the kit's rounded fills, corner 8. Both follow the Looks' accent.
local function NewFlat(ed, parent, w, h, font, hoverA, selA)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local band = CC:NewRoundFill(b, "BACKGROUND", nil, 8)
    band:SetAllPoints()
    band:TintAccent(selA or 0.18)
    band:Hide()
    local glow = CC:NewRoundFill(b, "HIGHLIGHT", nil, 8)
    glow:SetAllPoints()
    glow:TintAccent(hoverA or 0.10)
    b.band, b.glow = band, glow
    b.text = NewText(b, font, 3, -2, w - 6)
    b:SetScript("OnClick", function(widget) ed:Do(widget.action, widget.arg) end)
    return b
end

-- A text field like the mockup's .pe-in: the kit's edit box (CC:NewEditBox) in its field; e.field is the field
-- (place, size and show that). A multi-line one keeps 3 units over its first line.
local function NewField(parent, w, h, multi)
    local e = CC:NewEditBox(parent, w, h)
    if multi then e:SetTextInsets(0, 0, 3, 0) end
    return e
end

-- Placing a row of buttons from x, left to right.
local function Row(parent, x, y, buttons)
    for _, b in ipairs(buttons) do
        b:ClearAllPoints()
        if b:IsShown() then
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
            x = x + b:GetWidth() + 4
        end
    end
end

local function Tip(widget, title, body)
    widget:HookScript("OnEnter", function(w)
        local t, b = title, body
        if type(w.tip) == "table" then t, b = w.tip[1], w.tip[2] end
        if not t then return end
        GameTooltip:SetOwner(w, "ANCHOR_RIGHT")
        GameTooltip:SetText(t)
        if b then GameTooltip:AddLine(b, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- One line of the list: the whole line clicks; lock and clear sit on its right.
local function NewLine(ed, parent, i, w)
    local line = NewFlat(ed, parent, w, LINE_H, "GameFontHighlightSmall", 0.07, 0.16)
    line.text:Hide()
    line.time = NewText(line, "GameFontHighlightSmall", 2, -3, 32)
    line.ability = NewText(line, "GameFontHighlightSmall", 36, -3, 124)
    line.call = NewText(line, "GameFontHighlightSmall", 164, -3, w - 164 - 50)
    line.callW = w - 164 - 50
    -- a swapped call's Undo (Swap puts it back again), left of the lock (PlanRoster.lua's marks)
    line.undo = NewFlat(ed, line, 34, LINE_H - 2, "GameFontHighlightSmall")
    line.undo:SetPoint("TOPRIGHT", line, "TOPRIGHT", -50, -1)
    line.undo.action = "undo"
    line.undo:Hide()
    Tip(line.undo)
    line.lock = NewFlat(ed, line, 28, LINE_H - 2, "GameFontHighlightSmall")
    line.lock:SetPoint("TOPRIGHT", line, "TOPRIGHT", -20, -1)
    line.lock.action = "lock"
    line.clear = NewFlat(ed, line, 16, LINE_H - 2, "GameFontHighlightSmall")
    line.clear:SetPoint("TOPRIGHT", line, "TOPRIGHT", -2, -1)
    line.clear.action = "clear"
    line.clear.text:SetText(DIM .. "x|r")
    -- .pe-x: dim, red with a faint red fill (corner 6) on hover
    line.clear.glow.radius = 6
    line.clear.glow:SetColor(1, 0.35, 0.31, 0.12)
    line.clear.glow:Restyle()
    line.clear:HookScript("OnEnter", function(w) w.text:SetText(RED .. "x|r") end)
    line.clear:HookScript("OnLeave", function(w) w.text:SetText(DIM .. "x|r") end)
    Tip(line.clear, L["Clear this call"])
    Tip(line.lock)
    Tip(line)
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(i - 1) * LINE_H)
    line.action = "line"
    line.arg = i
    line.lock.arg = i
    line.clear.arg = i
    line.undo.arg = i
    return line
end

local Editor = {}   -- the editor's methods, put on the frame when it is built

-- Standing in a dungeon or raid (Boss.lua's list of it).
local function InInstance()
    if not CC.InstanceBosses then return false end
    local ok, got = pcall(CC.InstanceBosses, CC)
    return ok and type(got) == "table"
end

-- The part on the Plans tab: CC:BuildPlanEditor(parent, width) -> a frame EDITOR_H tall, with
-- ed:Reload(next) (next: start on the next boss) and ed:Refresh().
function CC:BuildPlanEditor(parent, width)
    local ed = CreateFrame("Frame", nil, parent)
    ed:SetSize(width, EDITOR_H)
    local mainX, mainW = LEFT_W + GAP, width - LEFT_W - GAP
    ed.mainW = mainW
    ed.mode, ed.offset, ed.seed = "rows", 0, 0
    ed.locks, ed.skip, ed.swaps, ed.undone = {}, {}, {}, {}
    ed.plan = { rows = {} }
    ed.slots = {}

    -- left: the instance picker (the kit's dropdown: Where you are, then the raids and the dungeons), the bosses,
    -- then their plans
    ed.viewHere = InInstance()
    ed.instanceDrop = CC:NewDropdown(ed, LEFT_W, function() return Editor.InstanceItems(ed) end,
        function() return Editor.InstancePick(ed) or "here" end, function(v) ed:Do("instance", v) end)
    ed.instanceDrop:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, 0)
    -- Where you are reads the instance's name while you stand in one (on purpose: this wraps the kit's own method)
    local dropRefresh = ed.instanceDrop.Refresh
    ---@diagnostic disable-next-line: duplicate-set-field
    function ed.instanceDrop.Refresh(widget)
        dropRefresh(widget)
        if Editor.InstancePick(ed) == nil and ed.hereName then widget.text:SetText(ed.hereName) end
    end
    Tip(ed.instanceDrop, L["Plan for"], L["Where you are lists the bosses of the instance you stand in. Pick a raid or dungeon to plan its bosses from anywhere; those plans are for any difficulty."])
    ed.bossHead = NewText(ed, "GameFontNormalSmall", 0, -PICK_H, LEFT_W)
    ed.bossHead:SetText(L["Bosses"])
    ed.bossButtons = {}
    for i = 1, BOSS_BUTTONS do
        local b = NewFlat(ed, ed, LEFT_W, 16, "GameFontHighlightSmall")
        b:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, -PICK_H - 16 - (i - 1) * 16)
        b.action, b.arg = "boss", i
        -- more bosses than rows (Naxxramas, Hyjal Summit): the wheel moves the list (DrawLeft turns it on)
        b:SetScript("OnMouseWheel", function(_, delta) ed:Do("bosses", delta) end)
        b:EnableMouseWheel(false)
        ed.bossButtons[i] = b
    end
    ed.bossOffset = 0
    -- where the list is, as a thin bar on its right edge; shown only when it has more than fits
    ed.bossBar = ed:CreateTexture(nil, "OVERLAY")
    ed.bossBar:SetColorTexture(0.55, 0.65, 0.85, 0.7)
    ed.bossBar:SetWidth(2)
    ed.bossBar:Hide()
    local planY = -PICK_H - 16 - BOSS_BUTTONS * 16 - 6
    ed.planHead = NewText(ed, "GameFontNormalSmall", 0, planY, LEFT_W)
    ed.planButtons = {}
    for i = 1, PLAN_BUTTONS do
        local b = NewFlat(ed, ed, LEFT_W, 16, "GameFontHighlightSmall")
        b:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, planY - 16 - (i - 1) * 16)
        b.action, b.arg = "plan", i
        ed.planButtons[i] = b
    end
    local by = planY - 16 - PLAN_BUTTONS * 16 - 4
    ed.newBtn = NewButton(ed, ed, L["New plan"], "new")
    ed.activeBtn = NewButton(ed, ed, L["Make active"], "active")
    ed.shareBtn = NewButton(ed, ed, L["Share"], "share")
    Tip(ed.shareBtn, L["Share"], L["Saves the plan and sends it to the group (leader or assist). It becomes the active plan for its boss."])
    for i, b in ipairs({ ed.newBtn, ed.activeBtn, ed.shareBtn }) do
        b.fixedWidth = LEFT_W
        b:SetWidth(LEFT_W)
        b:SetPoint("TOPLEFT", ed, "TOPLEFT", 0, by - (i - 1) * 24)
    end

    -- main: the plan's name, the tools, the info line
    local nameLbl = NewText(ed, "GameFontHighlight", mainX, -3)
    nameLbl:SetText(L["Plan:"])
    ed.nameBox = NewField(ed, 150, 20)
    ed.nameBox.field:SetPoint("TOPLEFT", ed, "TOPLEFT", mainX + 40, 0)
    ed.nameBox:SetMaxLetters(64)
    ed.nameBox:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
    ed.nameBox:SetScript("OnEnterPressed", function(widget) widget:ClearFocus(); ed:Do("save") end)
    ed.saveBtn = NewButton(ed, ed, L["Save"], "save")
    ed.deleteBtn = NewButton(ed, ed, L["Delete"], "delete")
    Row(ed, mainX + 196, 1, { ed.saveBtn, ed.deleteBtn })

    ed.fillBtn = NewButton(ed, ed, L["Fill it for me"], "fill")
    Tip(ed.fillBtn, L["Fill it for me"], L["Each Healer cast gets a raid cooldown, each Tank hit an external and the pull the lust, taken in turn so every call is back in time. Bigger cooldowns go on Deadly casts. Lock the calls you like and press Fill again to redo the rest."])
    ed.againBtn = NewButton(ed, ed, L["Fill again"], "again")
    ed.pullBtn = NewButton(ed, ed, L["From your best pull"], "frompull")
    Tip(ed.pullBtn, L["From your best pull"], L["Turns what the raid cast on a pull of this boss into a plan: each cooldown hangs on the boss cast it landed next to."])
    ed.timelineBtn = NewButton(ed, ed, L["Timeline"], "timeline")
    ed.lastBtn = NewButton(ed, ed, L["Last week's plan"], "lastweek")
    Tip(ed.lastBtn, L["Last week's plan"], L["Opens your newest plan for this boss and swaps calls whose player isn't in the raid for the same kind of spell from someone who is."])
    ed.turnsBtn = NewButton(ed, ed, L["Take turns"], "turns")
    ed.noteBtn = NewButton(ed, ed, L["Bring in a note"], "note")
    ed.toolRow1 = { ed.fillBtn, ed.againBtn, ed.pullBtn, ed.timelineBtn }
    ed.toolRow2 = { ed.lastBtn, ed.turnsBtn, ed.noteBtn }

    ed.info = NewText(ed, "GameFontDisableSmall", mainX, -76, mainW)

    -- the mode bar (other views' buttons) and the status line, one row
    ed.status = NewText(ed, "GameFontHighlightSmall", mainX, -95, mainW)
    ed.modeButtons = {}
    for i = 1, 4 do ed.modeButtons[i] = NewButton(ed, ed, "", "none") end

    -- the list
    local listY = -116
    ed.list = CreateFrame("Frame", nil, ed)
    ed.list:SetSize(mainW, LINES * LINE_H)
    ed.list:SetPoint("TOPLEFT", ed, "TOPLEFT", mainX, listY)
    ed.list:EnableMouseWheel(true)
    ed.list:SetScript("OnMouseWheel", function(_, delta) ed:Do("scroll", delta) end)
    ed.lines = {}
    for i = 1, LINES do ed.lines[i] = NewLine(ed, ed.list, i, mainW) end
    -- a boss with no casts known (no learned times, no journal abilities): what to do instead
    ed.noCasts = ed.list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ed.noCasts:SetWidth(mainW - 8)
    ed.noCasts:SetJustifyH("LEFT")
    ed.noCasts:SetWordWrap(true)
    ed.noCasts:SetText(L["No casts known for this boss yet. Add calls at a time into the fight; casts show here after a pull with DBM or BigWigs."])
    ed.noCasts:Hide()

    -- the note's text box, over the list's first lines in that view
    ed.noteScroll = CC:NewScroll(ed)
    ed.noteScroll:SetSize(mainW - 24, NOTE_LINES * LINE_H - 4)
    ed.noteScroll:SetPoint("TOPLEFT", ed.list, "TOPLEFT", 2, -2)
    ed.noteBox = NewField(ed.noteScroll.child, mainW - 30, NOTE_LINES * LINE_H - 4, true)
    ed.noteBox:SetMultiLine(true)
    ed.noteBox.field:SetPoint("TOPLEFT", ed.noteScroll.child, "TOPLEFT", 0, 0)
    ed.noteBox.field:SetPoint("TOPRIGHT", ed.noteScroll.child, "TOPRIGHT", 0, 0)
    ed.noteBox:SetMaxLetters(8000)
    ed.noteBox:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
    -- the box grows with its text; the cursor stays in view
    ed.noteBox:SetScript("OnTextChanged", function(widget)
        local text = widget:GetText() or ""
        local _, n = text:gsub("\n", "")
        local wrap = math.floor(#text / math.max(10, ((widget.field:GetWidth() or 110) - 10) / 6))
        local view = ed.noteScroll:GetHeight() or 1
        local h = math.max(view, (n + 1 + wrap) * 12 + 8)
        widget.field:SetHeight(h)
        ed.noteScroll:SetContentHeight(h)
    end)
    ed.noteBox:SetScript("OnCursorChanged", function(_, _, y, _, ch)
        local sc = ed.noteScroll
        local top, view = -(y or 0), sc:GetHeight() or 0
        if top < sc.offset then sc:SetScroll(top)
        elseif top + (ch or 12) > sc.offset + view then sc:SetScroll(top + (ch or 12) - view) end
    end)
    ed.noteScroll:Hide()

    -- the picker under the list: the slot, three suggestions with why, more... and Skip
    local pickY = listY - LINES * LINE_H - 6
    ed.pickY = pickY
    ed.pickLabel = NewText(ed, "GameFontNormalSmall", mainX, pickY - 4, mainW - 120)
    ed.moreBtn = NewButton(ed, ed, L["more..."], "more")
    ed.skipBtn = NewButton(ed, ed, L["Skip"], "skip")
    -- a picked call's hook: a time (1:30) or a boss timer's text typed, or one of the learned casts in turn
    ed.whenBox = NewField(ed, 64, 20)
    ed.whenBox.field:SetPoint("TOPLEFT", ed, "TOPLEFT", mainX + 112, pickY)
    ed.whenBox:SetMaxLetters(100)
    ed.whenBox:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
    ed.whenBox:SetScript("OnEnterPressed", function(widget) widget:ClearFocus(); ed:Do("when") end)
    ed.prevCast = NewButton(ed, ed, "<", "cast", 24)
    ed.prevCast.arg = -1
    ed.nextCast = NewButton(ed, ed, ">", "cast", 24)
    ed.nextCast.arg = 1
    ed.setWhen = NewButton(ed, ed, L["Set"], "when")
    Tip(ed.prevCast, L["The boss cast before"])
    Tip(ed.nextCast, L["The next boss cast"])
    Tip(ed.setWhen, L["Set"], L["A time into the fight (1:30), or a boss timer's text as the boss mod shows it (Soul Tide (2))."])
    ed.pickRow = { mainX = mainX, mainW = mainW }
    ed.sugButtons = {}
    ed.sugY = pickY - 24
    local sw = math.floor((mainW - 8) / 3)
    for i = 1, 3 do
        local b = NewButton(ed, ed, "", "suggest", sw)
        b.arg = i
        Tip(b)   -- (its text is cut to the button; b.tip holds the whole of it)
        b:SetPoint("TOPLEFT", ed, "TOPLEFT", mainX + (i - 1) * (sw + 4), pickY - 24)
        b.why = NewText(ed, "GameFontDisableSmall", mainX + (i - 1) * (sw + 4) + 4, pickY - 48, sw - 8)
        ed.sugButtons[i] = b
    end

    ed.addBtn = NewButton(ed, ed, L["+ Add call"], "add")
    Tip(ed.addBtn, L["+ Add call"], L["A call at a time of its own, after the last one; set its time or boss cast and its spell under the list."])
    ed.addBtn:SetPoint("TOPLEFT", ed, "TOPLEFT", mainX + mainW - ed.addBtn:GetWidth(), -EDITOR_H + 22)
    ed.footer = NewText(ed, "GameFontHighlightSmall", mainX, -EDITOR_H + 16, mainW - ed.addBtn:GetWidth() - 4)

    ed.items = {}
    for k, fn in pairs(Editor) do ed[k] = fn end
    return ed
end

-------------------------------------------------------------------------------
-- What the editor holds and does
-------------------------------------------------------------------------------

local function Shift(set, gone)
    local out = {}
    for k, v in pairs(set) do
        if k < gone then out[k] = v elseif k > gone then out[k - 1] = v end
    end
    return out
end

function Editor:Boss() return self.bosses and self.bosses[self.bossIndex] or { none = true, name = L["No boss"] } end

function Editor:Say(text) self.said = text end

-- The instance shown: nil = Where you are (for this open while you stand in an instance, else the saved pick,
-- db.planInstance).
function Editor:InstancePick()
    if self.viewHere then return nil end
    return CC.db and CC.db.planInstance or nil
end

-- The picker's entries: Where you are, then the raids and the dungeons (Boss.lua CC:PlanInstances).
function Editor:InstanceItems()
    local items = { { "here", L["Where you are"] } }
    for _, inst in ipairs(CC.PlanInstances and CC:PlanInstances() or {}) do
        items[#items + 1] = { inst.id, inst.name }
    end
    return items
end

-- Settings opened on this tab, or the board's Edit plan: standing in an instance shows Where you are for this
-- open (the saved pick stays).
function Editor:Opened(nextBoss)
    self.viewHere = InInstance()
    self:Reload(nextBoss)
end

-- The bosses again (and the group's cooldowns). The boss and the plan being made stay while the boss is still
-- listed in the same instance pick, unless `nextBoss` asks for the next boss.
function Editor:Reload(nextBoss)
    local pick = self:InstancePick()
    -- a saved pick the list no longer has (a journal tier moved on) is Where you are
    if pick ~= nil and CC.PlanInstances and #CC:PlanInstances() > 0 and not CC:PlanInstanceInfo(pick) then
        CC.db.planInstance, pick = nil, nil
    end
    local list, picked, info = CC:PlanEditorBosses(pick)
    self.bosses, self.nextIndex, self.instanceInfo = list, picked, info or {}
    self.fromInstance = not self.instanceInfo.picked and CC.InstanceBosses ~= nil and list[1] ~= nil and not list[1].none
    self.hereName = not self.instanceInfo.picked and self.instanceInfo.instanceName or nil
    local shown = pick or "here"
    if self.pickShown ~= shown then nextBoss = true end
    self.pickShown = shown
    self.pool = CC:RaidCooldownPool()
    local at
    for i, b in ipairs(list) do
        if (b.none and "none" or b.id) == self.bossKey then at = i end
    end
    if at and not nextBoss then
        self.bossIndex = at
        self.slots = CC:PlanSlots(list[at].id, self.plan.difficulty or self.difficulty)
        if self.cur then self.curSlot = self.slots[self.cur] end
        self:Refresh()
    else
        self:SelectBoss(picked)
    end
end

function Editor:SelectBoss(i)
    self.bossIndex = self.bosses[i] and i or 1
    -- the picked boss in view (DrawLeft keeps the offset inside the list)
    self.bossOffset = math.max(self.bossIndex - BOSS_BUTTONS, math.min(self.bossOffset or 0, self.bossIndex - 1))
    local b = self:Boss()
    self.bossKey = b.none and "none" or b.id
    self.difficulty = CC:PlanEditorDifficulty(b)
    local name = StartPlanName(b.id)
    if name then self:OpenPlan(name) else self:NewPlan() end
end

function Editor:OpenPlan(name)
    local b = self:Boss()
    self.plan = CopyPlan(CC.db.plans[name])
    self.name = name
    self.nameBox:SetText(name)
    self.slots = CC:PlanSlots(b.id, self.plan.difficulty or self.difficulty)
    self:Say(nil)
    if CC.RosterSwapMarks then self:ResetWork(CC:RosterSwapMarks(name)) else self:ResetWork() end
end

function Editor:NewPlan()
    local b = self:Boss()
    self.plan = { rows = {}, boss = b.id, difficulty = b.id and self.difficulty or nil, bossName = b.id and b.name or nil }
    self.name = nil
    self.nameBox:SetText(FreeName(b.id and b.name or L["Raid plan"]))
    self.slots = CC:PlanSlots(b.id, self.difficulty)
    self:Say(nil)
    self:ResetWork()
end

-- A new start on the same plan: no locks or skips, only the swap marks given (a saved plan's, PlanRoster.lua;
-- undone: the calls put back, by row), back to the list on its first empty slot.
function Editor:ResetWork(swaps, undone)
    self.locks, self.skip, self.swaps, self.undone, self.seed, self.offset = {}, {}, swaps or {}, undone or {}, 0, 0
    self.mode = "rows"
    self:Pick(CC:NextEmptySlot(self.plan, self.slots, 0, self.skip))
    self:Refresh()
end

-- The slot being filled (nil: none), and the call on it being changed; the list scrolls to show it.
function Editor:Pick(si, row)
    self.cur, self.curSlot, self.curRow = si, si and self.slots[si] or nil, row
    if not si then return end
    for i, it in ipairs(CC:PlanLines(self.plan, self.slots)) do
        if it.slot == si then
            if i <= self.offset then self.offset = i - 1
            elseif i > self.offset + LINES then self.offset = i - LINES end
            break
        end
    end
end

function Editor:PlaceCall(c)
    if not (c and self.curSlot) then return end
    local row = CC:PlanSlotRow(self.curSlot, c.player, c.spellID)
    if self.curRow and self.plan.rows[self.curRow] then
        self.plan.rows[self.curRow] = row
        self.swaps[self.curRow], self.undone[self.curRow] = nil, nil
    else
        self.plan.rows[#self.plan.rows + 1] = row
    end
    if self.cur then
        self:Pick(CC:NextEmptySlot(self.plan, self.slots, self.cur, self.skip))
    else
        self:Pick(nil)
    end
end

-- Undo puts a swapped call's planned player back; Swap puts the swapped-in one back again. Nobody is told.
function Editor:UndoSwap(i)
    local old = self.swaps[i]
    if not (old and self.plan.rows[i]) then return end
    local back = self.undone[i]
    if back then
        self.plan.rows[i], self.undone[i] = back, nil
    else
        self.undone[i] = self.plan.rows[i]
        self.plan.rows[i] = { timer = old.timer, at = old.at, player = old.player, spellID = old.spellID }
    end
    self:Say(L["Save to keep it."])
end

function Editor:RemoveRow(i)
    if not self.plan.rows[i] then return end
    table.remove(self.plan.rows, i)
    self.locks, self.swaps, self.undone = Shift(self.locks, i), Shift(self.swaps, i), Shift(self.undone, i)
    if self.curRow == i then
        self.curRow = nil
    elseif self.curRow and self.curRow > i then
        self.curRow = self.curRow - 1
    end
end

-- The picked call's slot again after its hook changed: a learned cast's, or its own.
function Editor:Rehang()
    local row = self.curRow and self.plan.rows[self.curRow]
    if not row then return end
    local s, si = CC:SlotForRow(row, self.slots, self.plan.boss, self.plan.difficulty)
    self.cur, self.curSlot = si, s
end

-- The picked call's hook from the box: "1:30" or "90" a time, anything else a boss timer's text.
function Editor:SetWhen()
    local row = self.curRow and self.plan.rows[self.curRow]
    if not row then return end
    local timer, at = CC:ParseTrigger(self.whenBox:GetText() or "")
    if not (timer or at) then
        self:Say(RED .. L["Type a time (1:30) or a boss timer's text."] .. "|r")
        return
    end
    row.timer, row.at = timer, at
    self:Rehang()
end

-- The learned cast before or after the picked call's own (step -1 or 1).
function Editor:StepCast(step)
    local row = self.curRow and self.plan.rows[self.curRow]
    if not row then return end
    local casts = {}
    for _, s in ipairs(self.slots) do
        if s.timer and s.t and not s.waits then casts[#casts + 1] = s end
    end
    if #casts == 0 then
        self:Say(L["No boss casts are learned yet: type a time or a boss timer's text."])
        return
    end
    local target
    for i, s in ipairs(casts) do
        if CC:PlanRowOnSlot(row, s) then target = casts[((i - 1 + step) % #casts) + 1] end
    end
    if not target then
        -- not on a cast yet: the first cast after its time (or the last before it)
        local t = CC:PlanRowTime(row, self.plan.boss, self.plan.difficulty) or 0
        if step > 0 then
            for _, s in ipairs(casts) do
                if not target and s.t > t then target = s end
            end
            target = target or casts[1]
        else
            for i = #casts, 1, -1 do
                if not target and casts[i].t < t then target = casts[i] end
            end
            target = target or casts[#casts]
        end
    end
    row.timer, row.at = target.timer, nil
    self:Rehang()
end

-- + Add call: a new call at the end, picked so it can be set.
function Editor:AddCall()
    local row = CC:NewPlanCall(self.plan, self.slots, self.pool)
    if not row then
        self:Say(L["Nobody in the group has a cooldown CDC can plan."])
        return
    end
    self.plan.rows[#self.plan.rows + 1] = row
    self.mode, self.curRow = "rows", #self.plan.rows
    self:Rehang()
    self.offset = 100000   -- Refresh brings it down to the list's end
    self:Say(L["Call added: set its time or boss cast, and its spell, under the list."])
end

-- Everything for the picked call: what fits its slot, and for a call on no boss cast every other spell too.
function Editor:AllCandidates()
    local out = {}
    for _, c in ipairs(self.cands or {}) do out[#out + 1] = c end
    if self.curSlot and not self.cur then
        for _, kind in ipairs({ "raid", "external", "lust" }) do
            if kind ~= self.curSlot.kind then
                local other = { key = self.curSlot.key, label = self.curSlot.label, timer = self.curSlot.timer,
                    at = self.curSlot.at, t = self.curSlot.t, tags = {}, kind = kind }
                for _, c in ipairs(CC:SuggestFor(self.plan, other, { pool = self.pool, slots = self.slots, skipRow = self.curRow })) do
                    out[#out + 1] = c
                end
            end
        end
    end
    return out
end

-- Save under the name in the box; returns the name, or nil (no name).
function Editor:Save()
    local name = Trim(self.nameBox:GetText())
    local ok = name ~= "" and CC:SaveEditorPlan(name, self.plan)
    if not ok then
        self:Say(RED .. L["Give the plan a name first."] .. "|r")
        return nil
    end
    self.name = name
    if CC.KeepRosterSwapMarks then CC:KeepRosterSwapMarks(name, self.swaps, self.undone) end
    self:Say(string.format(#self.plan.rows == 1 and L["Saved \"%s\" (%d call)."] or L["Saved \"%s\" (%d calls)."],
        name, #self.plan.rows))
    return name
end

function Editor:Fill()
    local plan, kept = CC:FillPlan(self.plan, self.slots, { pool = self.pool, locked = self.locks, seed = self.seed })
    self.plan, self.locks, self.swaps, self.undone, self.mode = plan, kept, {}, {}, "rows"
    self:Pick(CC:NextEmptySlot(self.plan, self.slots, 0, self.skip))
    self:Say(string.format(L["Filled: %d calls. Lock the ones you like and press Fill again to redo the rest."], #plan.rows))
end

function Editor:FromPull()
    local b = self:Boss()
    local pull = b.id and CC:PlanPull(b.id, self.plan.difficulty or self.difficulty)
    if not pull then
        self:Say(L["No pull of this boss is kept yet: CDC keeps the night's pulls once you pull it."])
        return
    end
    self.pull, self.pullOff, self.mode, self.offset = pull, {}, "pull", 0
end

function Editor:MakeFromPull()
    local plan, left = CC:PlanFromPull(self.pull, self.slots, { off = self.pullOff })
    plan.bossName = plan.bossName or self.plan.bossName
    plan.difficulty = plan.difficulty or self.plan.difficulty
    self.plan, self.name = plan, nil
    self.nameBox:SetText(FreeName(plan.bossName or L["Raid plan"]))
    self:ResetWork()
    self:Say(string.format(L["Plan made from the pull: %d calls on boss casts, %d left out (no boss cast near)."],
        #plan.rows, #left))
end

-- Last week's plan, fixed for tonight: the newest saved plan for the boss with absent players' calls swapped.
function Editor:LastWeek()
    local b = self:Boss()
    local name, saved = CC:LastPlanFor(b.id, self.plan.difficulty or self.difficulty)
    if not (b.id and saved) then
        self:Say(L["No saved plan for this boss yet."])
        return
    end
    self:OpenPlan(name)
    if not IsInGroup() then
        self:Say(L["Not in a group: the plan is as it was saved."])
        return
    end
    local present = {}
    for who in pairs(CC.roster or {}) do present[#present + 1] = who end
    local fixed, swaps, missing = CC:RematchPlan(self.plan, present, { slots = self.slots, pool = self.pool })
    local n, m = 0, 0
    for _ in pairs(swaps) do n = n + 1 end
    for _ in pairs(missing) do m = m + 1 end
    self.plan, self.swaps, self.undone = fixed, swaps, {}
    local said = n == 0 and L["Everyone in that plan is here tonight."]
        or string.format(n == 1 and L["%d call changed: its player isn't in the raid tonight. Save to keep it."]
            or L["%d calls changed: their players aren't in the raid tonight. Save to keep it."], n)
    if m > 0 then
        said = said .. " " .. RED .. string.format(m == 1 and L["%d call has nobody back in time."]
            or L["%d calls have nobody back in time."], m) .. "|r"
    end
    self:Say(said)
end

function Editor:Turns()
    self.abilities = CC:PlanAbilities(self.slots)
    if #self.abilities == 0 then
        self:Say(L["This boss has no casts to take turns on yet."])
        return
    end
    self.turnAbility, self.turnOrder, self.mode, self.offset = 1, {}, "turns", 0
end

function Editor:TurnPool()
    local a = self.abilities and self.abilities[self.turnAbility]
    local out = {}
    for _, e in ipairs(self.pool or {}) do
        if a and e.kind == a.kind then out[#out + 1] = e end
    end
    return out
end

function Editor:ToggleTurn(e)
    if not e then return end
    for i, o in ipairs(self.turnOrder) do
        if o == e then
            table.remove(self.turnOrder, i)
            return
        end
    end
    self.turnOrder[#self.turnOrder + 1] = e
end

function Editor:UseTurns()
    local a = self.abilities[self.turnAbility]
    local plan, gaps = CC:TakeTurns(self.plan, self.slots, a.text, self.turnOrder)
    self.plan, self.locks, self.swaps, self.mode, self.offset = plan, {}, {}, "rows", 0
    self:Pick(CC:NextEmptySlot(self.plan, self.slots, 0, self.skip))
    self:Say(gaps > 0 and string.format(L["%s takes turns; %d of its casts have nobody back in time."], a.text, gaps)
        or string.format(L["Every %s is covered, in turn."], a.text))
end

function Editor:Note()
    local kind = (CC:LiveNoteText("aa") and "aa") or (CC:LiveNoteText("mrt") and "mrt") or (CC.isRetail and "aa" or "mrt")
    self.mode, self.noteKind, self.noteRows, self.noteNotes, self.offset = "note", kind, nil, nil, 0
    self.noteBox:SetText(CC:LiveNoteText(kind) or "")
end

function Editor:ReadNoteText(text)
    local b = self:Boss()
    self.noteRows, self.noteNotes, self.noteHows = CC:ReadNote(self.noteKind, text, b.id,
        { slots = self.slots, difficulty = self.plan.difficulty or self.difficulty })
    self.offset = 0
end

function Editor:UseNote(replace)
    if not self.noteRows then return end
    if replace then
        self.plan.rows = {}
        self.locks, self.swaps = {}, {}
    end
    for _, r in ipairs(self.noteRows) do self.plan.rows[#self.plan.rows + 1] = r end
    local n = #self.noteRows
    self.noteRows, self.mode, self.offset = nil, "rows", 0
    self:Pick(CC:NextEmptySlot(self.plan, self.slots, 0, self.skip))
    self:Say(string.format(self.noteKind == "aa" and L["%d calls brought in from Angry Assignments."]
        or L["%d calls brought in from the MRT note."], n))
end

-- What the list shows in the current view.
function Editor:Items()
    local out = {}
    if self.mode == "pull" then
        for i, e in ipairs(self.pull and self.pull.entries or {}) do
            if CC:PullEntryKind(e) then out[#out + 1] = { entry = i } end
        end
    elseif self.mode == "turns" then
        for _, e in ipairs(self:TurnPool()) do out[#out + 1] = { pool = e } end
    elseif self.mode == "more" then
        for _, c in ipairs(self.moreCands or self.cands or {}) do out[#out + 1] = { cand = c } end
    elseif self.mode == "note" then
        for i in ipairs(self.noteRows or {}) do out[#out + 1] = { noteRow = i } end
        for i in ipairs(self.noteNotes or {}) do out[#out + 1] = { noteNote = i } end
    else
        local headed = false
        for _, it in ipairs(CC:PlanLines(self.plan, self.slots)) do
            if it.free and it.t == nil and not headed then
                out[#out + 1] = { header = true }
                headed = true
            end
            out[#out + 1] = it
        end
    end
    return out
end

-- A click on a line (or its lock or clear) in the current view.
function Editor:LineAction(action, it)
    local mode = self.mode
    if it.header then return end
    if mode == "rows" and action == "line" then
        if it.slot and self.cur == it.slot and self.curRow == it.row then
            self:Pick(nil)
        elseif it.slot then
            self:Pick(it.slot, it.row)
        elseif it.row then
            self.cur, self.curRow = nil, it.row
            self.curSlot = CC:SlotForRow(self.plan.rows[it.row], self.slots, self.plan.boss, self.plan.difficulty)
        end
    elseif mode == "rows" and action == "undo" and it.row then
        self:UndoSwap(it.row)
    elseif mode == "rows" and action == "lock" and it.row then
        self.locks[it.row] = not self.locks[it.row] or nil
    elseif mode == "rows" and action == "clear" then
        if it.row then
            self:RemoveRow(it.row)
        elseif it.slot then
            self.skip[self.slots[it.slot].key] = nil
        end
    elseif mode == "pull" then
        self.pullOff[it.entry] = not self.pullOff[it.entry] or nil
    elseif mode == "turns" then
        self:ToggleTurn(it.pool)
    elseif mode == "more" and it.cand then
        self.mode, self.offset = "rows", 0
        self:PlaceCall(it.cand)
    end
end

-- The bottom buttons of a view: rows: a suggestion; pull: make it, back; turns: use them, back; note:
-- replace, add, back; more: back.
function Editor:BottomAction(i)
    local mode = self.mode
    if mode == "rows" then
        self:PlaceCall(self.top and self.top[i])
    elseif mode == "pull" then
        if i == 1 then self:MakeFromPull() else self.mode = "rows" end
    elseif mode == "turns" then
        if i ~= 1 then
            self.mode = "rows"
        elseif #self.turnOrder > 0 then
            self:UseTurns()
        end
    elseif mode == "note" then
        if i == 3 then self.mode = "rows" else self:UseNote(i == 1) end
    else
        self.mode = "rows"
    end
end

function Editor:Do(action, arg)
    if action == "instance" then
        -- a pick in the picker is saved (Where you are: nil) and shows from now on
        CC.db.planInstance = arg ~= "here" and arg or nil
        self.viewHere = false
        self:Reload(true)
        return
    elseif action == "boss" then
        if self.bosses[arg] then self:SelectBoss(arg) end
        return
    elseif action == "bosses" then
        self.bossOffset = self.bossOffset - (arg or 0)
        self:DrawLeft()
        return
    elseif action == "plan" then
        local name = self.planNames and self.planNames[arg]
        if name then self:OpenPlan(name) end
        return
    elseif action == "new" then
        self:NewPlan()
        return
    elseif action == "save" then
        self:Save()
    elseif action == "delete" then
        local name = Trim(self.nameBox:GetText())
        if CC.db.plans[name] then
            CC:ClearActivePlan(name)
            CC.db.plans[name] = nil
            self:NewPlan()
            self:Say(string.format(L["Deleted \"%s\"."], name))
        end
    elseif action == "active" then
        local name = self:Save()
        if name and CC:SetActivePlan(name) then self:Say(string.format(L["Active plan: %s."], name)) end
    elseif action == "share" then
        local name = self:Save()
        if name and CC:SharePlan(name) then self:Say(string.format(L["Shared \"%s\" with the group."], name)) end
    elseif action == "fill" or action == "again" then
        self.seed = action == "again" and self.seed + 1 or 0
        self:Fill()
    elseif action == "frompull" then
        self:FromPull()
    elseif action == "lastweek" then
        self:LastWeek()
    elseif action == "turns" then
        self:Turns()
    elseif action == "note" then
        self:Note()
    elseif action == "timeline" then
        if CC.OpenPlanTimeline then CC:OpenPlanTimeline(self.plan, self.slots) end
    elseif action == "scroll" then
        self.offset = self.offset - (arg or 0)
    elseif action == "line" or action == "lock" or action == "clear" or action == "undo" then
        local it = self.items[self.offset + (arg or 0)]
        if not it then return end
        self:LineAction(action, it)
    elseif action == "suggest" then
        self:BottomAction(arg)
    elseif action == "more" then
        self.moreCands = self:AllCandidates()
        self.mode, self.offset = "more", 0
    elseif action == "add" then
        self:AddCall()
    elseif action == "when" then
        self:SetWhen()
    elseif action == "cast" then
        self:StepCast(arg or 1)
    elseif action == "skip" then
        if self.curSlot and self.cur then
            self.skip[self.curSlot.key] = true
            self:Pick(CC:NextEmptySlot(self.plan, self.slots, self.cur, self.skip))
        end
    elseif action == "turnability" then
        self.turnAbility = (self.turnAbility % #self.abilities) + 1
        self.turnOrder, self.offset = {}, 0
    elseif action == "notekind" then
        self.noteKind, self.noteRows, self.noteNotes = arg, nil, nil
        self.noteBox:SetText(CC:LiveNoteText(arg) or "")
    elseif action == "notelive" then
        local text = CC:LiveNoteText(self.noteKind)
        if text then
            self.noteBox:SetText(text)
            self:ReadNoteText(text)
        end
    elseif action == "noteread" then
        self:ReadNoteText(self.noteBox:GetText() or "")
    end
    self:Refresh()
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------

local function SetButton(b, text, action, arg, enabled)
    b:SetText(text)
    SizeToText(b, 40)
    b.action, b.arg = action, arg
    b:SetEnabled(enabled ~= false)
    b:Show()
end

function Editor:DrawLeft()
    local b = self:Boss()
    local info = self.instanceInfo or {}
    self.instanceDrop:Refresh()
    if info.picked then
        self.bossHead:SetText(L["Bosses, any difficulty"])
    else
        self.bossHead:SetText(info.instanceName and (info.instanceName .. (info.difficultyName and (", " .. info.difficultyName) or ""))
            or L["Bosses"])
    end
    local over = math.max(0, #self.bosses - BOSS_BUTTONS)
    self.bossOffset = math.max(0, math.min(self.bossOffset, over))
    self.bossBar:SetShown(over > 0)
    if over > 0 then
        local h = BOSS_BUTTONS * 16
        local size = h * BOSS_BUTTONS / #self.bosses
        self.bossBar:SetHeight(size)
        self.bossBar:ClearAllPoints()
        self.bossBar:SetPoint("TOPRIGHT", self, "TOPLEFT", LEFT_W, -PICK_H - 16 - (h - size) * self.bossOffset / over)
    end
    for row, btn in ipairs(self.bossButtons) do
        local i = self.bossOffset + row
        local boss = self.bosses[i]
        btn.arg = i
        btn:EnableMouseWheel(over > 0)
        btn:SetShown(boss ~= nil)
        if boss then
            local text = boss.name
            if boss.killed then
                text = DIM .. boss.name .. "  " .. L["killed"] .. "|r"
            elseif self.fromInstance and i == self.nextIndex then
                text = boss.name .. "  " .. GOLD .. L["next"] .. "|r"
            end
            btn.text:SetText(text)
            btn.band:SetShown(i == self.bossIndex)
        end
    end
    self.planHead:SetText(string.format(L["Plans for %s"], b.name))
    self.planNames = CC:PlanNamesFor(b.id)
    for i, btn in ipairs(self.planButtons) do
        local name = self.planNames[i]
        btn:SetShown(name ~= nil or i == 1)
        btn:SetEnabled(name ~= nil)
        btn.band:SetShown(name ~= nil and name == self.name)
        if name then
            btn.text:SetText(name .. (CC:PlanIsActive(name) and ("  " .. GREEN .. L["active"] .. "|r") or ""))
        else
            btn.text:SetText(DIM .. L["none yet"] .. "|r")
        end
    end
end

function Editor:DrawInfo()
    local b = self:Boss()
    self.castsKnown = nil
    if b.none then
        self.info:SetText(L["Plans with no boss: calls at a time into the fight or on a boss timer's text."])
        return
    end
    local known = CC:BossTimes(b.id, self.plan.difficulty or self.difficulty)
    local casts, waits = 0, 0
    for _, s in ipairs(self.slots) do
        if s.waits then waits = waits + 1 elseif not s.pull then casts = casts + 1 end
    end
    self.castsKnown = casts + waits
    local pulls = known and known.pulls or 0
    if casts > 0 then
        self.info:SetText(string.format(pulls == 1 and L["%s: %d casts from %d pull."] or L["%s: %d casts from %d pulls."],
            b.name, casts, pulls))
    elseif waits > 0 then
        self.info:SetText(string.format(L["%s: abilities from the Adventure Guide. No pulls yet, so no times: CDC notes the boss mod's bars on your first pull."], b.name))
    else
        -- (nothing: the list's own line under it says this boss has no casts known yet)
        self.info:SetText("")
    end
end

-- One line of the list in the plan view.
function Editor:DrawRowLine(line, it, late)
    if it.header then
        line.time:SetText("")
        line.ability:SetText(GOLD .. L["Needs a time"] .. "|r")
        line.call:SetText(DIM .. L["on a boss timer no pull has shown yet"] .. "|r")
        line.band:Hide()
        line.lock:Hide()
        line.clear:Hide()
        line.undo:Hide()
        line.tip = nil
        return
    end
    local slot = it.slot and self.slots[it.slot]
    local row = it.row and self.plan.rows[it.row]
    line.time:SetText(it.t and CC:LookClock(it.t) or (DIM .. "-|r"))
    if slot then
        local tags = TagText(slot.tags)
        line.ability:SetText(slot.label .. (tags ~= "" and ("  " .. tags) or "")
            .. (slot.waits and ("  " .. DIM .. L["waits for a pull"] .. "|r") or ""))
    else
        line.ability:SetText(DIM .. (row and row.timer or L["at its time"]) .. "|r")
    end
    local current
    if it.slot then
        current = it.slot == self.cur and it.row == self.curRow
    else
        current = it.row ~= nil and it.row == self.curRow and self.cur == nil and self.curSlot ~= nil
    end
    line.band:SetShown(current and true or false)
    line.tip = nil
    local swapped = row and self.swaps[it.row]
    line.undo:SetShown(swapped and true or false)
    line.call:SetWidth(swapped and (line.callW - 36) or line.callW)
    if swapped then
        local undone = self.undone[it.row]
        line.undo.text:SetText(undone and (GOLD .. L["Swap"] .. "|r") or (GOLD .. L["Undo"] .. "|r"))
        line.undo.tip = { undone and L["Swap it again"] or L["Put the old call back"] }
    end
    if row then
        local color = ""
        if swapped and self.undone[it.row] then
            color = RED
            line.tip = { L["Put back"], string.format(L["%s isn't in the group."], CC:ShortName(row.player or "?")) }
        elseif late[it.row] then
            color = RED
            line.tip = { L["Won't be back"], L["This player's spell is still cooling from an earlier call by then."] }
        elseif self.swaps[it.row] then
            color = SWAP
            local old = self.swaps[it.row]
            line.tip = { L["Swapped for tonight"], string.format(L["Was %s, %s, who isn't in the raid tonight."],
                SpellName(old.spellID), CC:ShortName(old.player or "?")) }
        end
        local d = CC.SpellData[CC:BaseSpellID(row.spellID) or row.spellID]
        line.call:SetText(color .. SpellName(row.spellID) .. (color ~= "" and "|r" or "") .. " · "
            .. CC:ClassColorName(row.player or "?", d and d.class))
        line.lock:Show()
        line.lock.text:SetText(self.locks[it.row] and (GOLD .. L["kept"] .. "|r") or (DIM .. L["lock"] .. "|r"))
        line.lock.tip = { self.locks[it.row] and L["Kept: Fill again leaves it"] or L["Keep this call when you press Fill again"] }
        line.clear:Show()
    else
        local skipped = slot and self.skip[slot.key]
        line.call:SetText(current and (GOLD .. L["pick one below"] .. "|r")
            or (skipped and (DIM .. L["skipped"] .. "|r")) or (DIM .. L["+ pick a cooldown"] .. "|r"))
        line.lock:Hide()
        line.clear:SetShown(skipped and true or false)
    end
end

function Editor:DrawLine(line, it, late)
    line:Show()
    line.lock.tip = nil
    if self.mode == "rows" then
        self:DrawRowLine(line, it, late)
        return
    end
    line.band:Hide()
    line.clear:Hide()
    line.lock:Hide()
    line.undo:Hide()
    line.call:SetWidth(line.callW)
    line.tip = nil
    if self.mode == "pull" then
        local e = self.pull.entries[it.entry]
        local off = self.pullOff[it.entry]
        local slot = CC:PullEntrySlot(e, self.slots)
        line.time:SetText(CC:LookClock(e.t or 0))
        line.ability:SetText(slot and string.format(L["on %s"], slot.label) or (DIM .. L["no boss cast near"] .. "|r"))
        line.call:SetText(off and (DIM .. SpellName(e.spellID) .. " · " .. CC:ShortName(e.owner or "?") .. "|r")
            or CallText(e.spellID, e.owner))
        line.lock:Show()
        line.lock.text:SetText(off and (DIM .. L["out"] .. "|r") or (GREEN .. L["in"] .. "|r"))
        line.lock.tip = { off and L["Left out: click to put it in the plan"] or L["In the plan: click to leave it out"] }
    elseif self.mode == "turns" then
        local at
        for i, o in ipairs(self.turnOrder) do
            if o == it.pool then at = i end
        end
        line.time:SetText(at and (GOLD .. at .. "|r") or "")
        line.ability:SetText(at and L["takes a turn"] or (DIM .. L["click to add"] .. "|r"))
        line.call:SetText(CallText(it.pool.spellID, it.pool.player))
    elseif self.mode == "more" then
        local c = it.cand
        line.time:SetText("")
        line.ability:SetText(c.back and (c.why or "") or (RED .. (c.why or "") .. "|r"))
        line.call:SetText(CallText(c.spellID, c.player))
    elseif self.mode == "note" then
        if it.noteRow then
            local r = self.noteRows[it.noteRow]
            local how = self.noteHows and self.noteHows[it.noteRow]
            line.time:SetText(r.at and CC:LookClock(r.at) or "")
            line.ability:SetText(GREEN .. L["read"] .. "|r  " .. (how or r.timer or ""))
            line.call:SetText(CallText(r.spellID, r.player))
        else
            local note = self.noteNotes[it.noteNote]
            line.time:SetText(RED .. "x|r")
            line.ability:SetText(DIM .. note .. "|r")
            line.call:SetText("")
            line.tip = { L["Left out"], note }
        end
    end
end

-- The picker's one row, left to right with nothing on anything: the label (cut to what is left), then for a picked
-- call the when box with < > Set, and at the right edge more... and Skip, whichever show.
function Editor:PlacePickRow()
    local r = self.pickRow
    if not r then return end
    local y = self.pickY
    local right = r.mainX + r.mainW
    for _, b in ipairs({ self.skipBtn, self.moreBtn }) do
        if b:IsShown() then
            right = right - b:GetWidth()
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self, "TOPLEFT", right, y)
            right = right - 4
        end
    end
    local x = r.mainX
    if self.whenBox.field:IsShown() then
        -- the label is "Hang it on:" here: the box starts past its text
        x = x + math.max(78, math.floor((self.pickLabel:GetStringWidth() or 0) + 8))
        self.pickLabel:SetWidth(x - r.mainX - 4)
        self.whenBox.field:ClearAllPoints()
        self.whenBox.field:SetPoint("TOPLEFT", self, "TOPLEFT", x, y)
        x = x + self.whenBox.field:GetWidth() + 4
        Row(self, x, y, { self.prevCast, self.nextCast, self.setWhen })
    else
        self.pickLabel:SetWidth(math.max(40, right - r.mainX - 2))
    end
end

-- The suggestion buttons in three equal places.
function Editor:PlaceSuggestions()
    local sw = math.floor((self.mainW - 8) / 3)
    for i, b in ipairs(self.sugButtons) do
        b:ClearAllPoints()
        b:SetWidth(sw)
        b:SetPoint("TOPLEFT", self, "TOPLEFT", LEFT_W + GAP + (i - 1) * (sw + 4), self.sugY)
    end
end

function Editor:DrawPicker()
    self:PlaceSuggestions()
    local cands = self.curSlot and CC:SuggestFor(self.plan, self.curSlot, { pool = self.pool, slots = self.slots,
        skipRow = self.curRow }) or nil
    self.cands = cands
    self.top = {}
    for _, c in ipairs(cands or {}) do
        if c.back and #self.top < 3 then self.top[#self.top + 1] = c end
    end
    if not self.curSlot then
        self.pickLabel:SetText(DIM .. L["Click a line to fill or change its call."] .. "|r")
    else
        local tags = TagText(self.curSlot.tags)
        self.pickLabel:SetText(string.format(L["For %s:"], self.curSlot.label) .. (tags ~= "" and ("  " .. tags) or "")
            .. (#self.top == 0 and ("  " .. DIM .. L["Nothing that fits is back by then."] .. "|r") or ""))
    end
    for i, b in ipairs(self.sugButtons) do
        local c = self.top[i]
        b:SetShown(c ~= nil)
        b.why:SetShown(c ~= nil)
        b.tip = nil
        if c then
            b:SetText(SpellName(c.spellID) .. " · " .. CC:ShortName(c.player))
            b.tip = { b:GetText() }
            b.action, b.arg = "suggest", i
            b:SetEnabled(true)
            b.why:SetText(c.why or "")
        end
    end
    self.moreBtn:SetShown(cands ~= nil and (#cands > 0 or self.curRow ~= nil))
    self.skipBtn:SetShown(self.cur ~= nil and self.curRow == nil)
    local row = self.curRow and self.plan.rows[self.curRow]
    self:ShowWhen(row)
    if row then self.pickLabel:SetText(L["Hang it on:"]) end
    self:PlacePickRow()
end

-- The hook controls for a picked call (nil: hidden).
function Editor:ShowWhen(row)
    local on = row ~= nil
    for _, w in ipairs({ self.whenBox.field, self.prevCast, self.nextCast, self.setWhen }) do w:SetShown(on) end
    if on and not self.whenBox:HasFocus() then
        self.whenBox:SetText(row.timer or (row.at and CC:LookClock(row.at)) or "")
    end
end

-- The other views' buttons in the suggestions' row: { { text, enabled } }.
function Editor:DrawBottom(buttons)
    self.pickLabel:SetText(self.hint or "")
    self:ShowWhen(nil)
    self.moreBtn:Hide()
    self.skipBtn:Hide()
    self:PlacePickRow()
    for i, b in ipairs(self.sugButtons) do
        local spec = buttons[i]
        b.why:Hide()
        b.tip = nil
        if spec then SetButton(b, spec[1], "suggest", i, spec[2]) else b:Hide() end
    end
    Row(self, LEFT_W + GAP, self.sugY, self.sugButtons)
end

-- The footer in the plan view: filled, late, kept.
function Editor:RowsFooter(items, nLate)
    local filled, nFilled, nKept = {}, 0, 0
    for _, it in ipairs(items) do
        if it.slot and it.row and not filled[it.slot] then
            filled[it.slot] = true
            nFilled = nFilled + 1
        end
    end
    for _ in pairs(self.locks) do nKept = nKept + 1 end
    local footer = string.format(L["%d of %d filled"], nFilled, #self.slots)
    if nLate > 0 then
        footer = footer .. " · " .. RED .. string.format(nLate == 1 and L["%d call won't be back"] or L["%d calls won't be back"], nLate) .. "|r"
    elseif #self.plan.rows > 0 then
        footer = footer .. " · " .. GREEN .. L["Every call is back in time"] .. "|r"
    end
    if nKept > 0 then footer = footer .. " · " .. string.format(L["%d kept"], nKept) end
    local nSwapped = 0
    for i in pairs(self.swaps) do
        if not self.undone[i] then nSwapped = nSwapped + 1 end
    end
    if nSwapped > 0 then
        footer = footer .. " · " .. SWAP .. string.format(nSwapped == 1 and L["%d call swapped"] or L["%d calls swapped"], nSwapped) .. "|r"
    end
    return footer
end

function Editor:DrawModeBar()
    local specs = {}
    if self.mode == "turns" then
        local a = self.abilities[self.turnAbility]
        specs[1] = { string.format(L["%s, %d casts: next ability"], a.text, a.count), "turnability" }
    elseif self.mode == "note" then
        specs[1] = { L["Angry Assignments"], "notekind", "aa", self.noteKind ~= "aa" }
        specs[2] = { L["MRT note"], "notekind", "mrt", self.noteKind ~= "mrt" }
        specs[3] = { L["Read from the addon"], "notelive", nil, CC:LiveNoteText(self.noteKind) ~= nil }
        specs[4] = { L["Read it"], "noteread" }
    end
    for i, mb in ipairs(self.modeButtons) do
        local s = specs[i]
        if s then SetButton(mb, s[1], s[2], s[3], s[4]) else mb:Hide() end
    end
    Row(self, LEFT_W + GAP, -91, self.modeButtons)
    self.status:SetShown(#specs == 0)
end

function Editor:Refresh()
    if not self.bosses then return end
    self:DrawLeft()
    self:DrawInfo()
    local b = self:Boss()
    self.deleteBtn:SetEnabled(CC.db.plans[Trim(self.nameBox:GetText())] ~= nil)
    self.timelineBtn:SetShown(CC.OpenPlanTimeline ~= nil)
    self.pullBtn:SetEnabled(b.id ~= nil)
    self.lastBtn:SetEnabled(b.id ~= nil)
    self.turnsBtn:SetEnabled(b.id ~= nil)
    self.againBtn:SetEnabled(#self.plan.rows > 0)
    self.addBtn:SetShown(self.mode == "rows")
    Row(self, LEFT_W + GAP, -25, self.toolRow1)
    Row(self, LEFT_W + GAP, -49, self.toolRow2)
    self:DrawModeBar()

    local mode = self.mode
    local items = self:Items()
    self.items = items
    local first, shown = 0, LINES
    if mode == "note" then first, shown = NOTE_LINES, LINES - NOTE_LINES end
    self.noteScroll:SetShown(mode == "note")
    self.offset = math.max(0, math.min(self.offset, #items - shown))
    local late, nLate = CC:PlanLateRows(self.plan, self.slots)
    for i, line in ipairs(self.lines) do
        local it = i > first and items[self.offset + i - first] or nil
        line.arg = i - first
        line.lock.arg, line.clear.arg, line.undo.arg = i - first, i - first, i - first
        if it then self:DrawLine(line, it, late) else line:Hide() end
    end
    -- no casts known: the line under the list's lines saying calls go on a time, while there is room for it
    local drawn = math.max(0, math.min(#items - self.offset, shown))
    local noCasts = mode == "rows" and self.castsKnown == 0 and drawn < LINES - 1
    self.noCasts:SetShown(noCasts)
    if noCasts then
        self.noCasts:ClearAllPoints()
        self.noCasts:SetPoint("TOPLEFT", self.list, "TOPLEFT", 4, -drawn * LINE_H - 6)
    end

    self.hint = nil
    local footer = ""
    if mode == "rows" then
        self:DrawPicker()
        footer = self:RowsFooter(items, nLate)
    elseif mode == "pull" then
        local on = 0
        for _, it in ipairs(items) do
            if not self.pullOff[it.entry] then on = on + 1 end
        end
        local p = self.pull
        self.hint = string.format(p.success and L["The pull: %s, a kill. %d raid cooldowns logged; untick the ones that shouldn't be in the plan."]
            or L["The pull: %s, a wipe. %d raid cooldowns logged; untick the ones that shouldn't be in the plan."],
            CC:LookClock(p.length or 0), #items)
        self:DrawBottom({ { string.format(L["Make the plan from these (%d)"], on), on > 0 }, { L["Back to the plan"] } })
    elseif mode == "turns" then
        local a = self.abilities[self.turnAbility]
        self.hint = L["Click the spells that take turns, in order."]
        if #self.turnOrder == 0 then
            footer = L["Pick the spells that take turns, in order."]
        else
            local _, gaps = CC:TakeTurns(self.plan, self.slots, a.text, self.turnOrder)
            footer = gaps > 0 and (RED .. string.format(L["%d of %d casts can't be covered in turn: add one more."], gaps, a.count) .. "|r")
                or (GREEN .. string.format(L["Every %s is covered."], a.text) .. "|r")
        end
        self:DrawBottom({ { string.format(L["Use for every %s"], a.text), #self.turnOrder > 0 }, { L["Back to the plan"] } })
    elseif mode == "more" then
        self.hint = self.curSlot and string.format(L["Everything that fits %s:"], self.curSlot.label) or ""
        self:DrawBottom({ { L["Back to the plan"] } })
    elseif mode == "note" then
        self.hint = self.noteKind == "aa"
            and L["Angry Assignments: a call is a name and {spell N}; its time is a time at the line's start (2:30), a boss ability and its number (Soul Tide 2), or \"on pull\"."]
            or L["MRT: a call is a name and {spell:ID}; its time is {time:1:30}. A phase time ({time:0:30,p2}) is left out."]
        if self.noteRows then
            footer = string.format(L["%d calls read, %d left out."], #self.noteRows, #(self.noteNotes or {}))
        else
            footer = DIM .. L["Paste the text, or read it from the addon, then press Read it."] .. "|r"
        end
        local has = self.noteRows ~= nil and #self.noteRows > 0
        self:DrawBottom({ { L["Replace the plan"], has }, { L["Add to the plan"], has }, { L["Back to the plan"] } })
    end
    self.status:SetText(self.said or "")
    self.footer:SetText(footer)
end

-------------------------------------------------------------------------------
-- Opening it
-------------------------------------------------------------------------------

local function OpenNow()
    if not CC.optionsFrame then
        CC:OpenOptions()
    elseif not CC.optionsFrame:IsShown() then
        CC.optionsFrame:Show()
    end
    local ed = CC.planEditor
    if ed then
        if ed.showTab then ed.showTab() end
        ed:Opened(true)
    end
end

-- The fight's end (PLAYER_REGEN_ENABLED): the editor asked for in the fight opens now.
local waiter = CreateFrame("Frame")
waiter:SetScript("OnEvent", function(frame)
    if InCombatLockdown() then return end
    frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    OpenNow()
end)

-- Settings on the Plans tab with the next boss picked (the command board's Edit plan). In a fight it says the
-- editor opens after the fight, and opens it then.
function CC:OpenPlanEditor()
    if InCombatLockdown() or self.inCombat then
        print("|cFF54a3ffCDC|r " .. L["The plan editor opens after the fight."])
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    OpenNow()
    return true
end
