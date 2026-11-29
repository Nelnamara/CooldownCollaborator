-- Essentials Bar — slim, always-visible view of the highest-value raid-wide
-- resources (Bloodlust/Heroism, Battle Rez), driven by Roster.lua's capability
-- scan and the same CC.state the main panel uses. It lists "ready" providers
-- before anyone has cast anything.
--
-- Built to the owner's picks on the Collaborator Looks board (19 Nov 2026,
-- tools/look-board in the main checkout, docs/REVIEW_PLAN.md "Look picks"),
-- top down:
--   a banner on a ready check or pull countdown (P7), a line when you are the
--   group's lust or Battle Rez (P22), then per capability a heading that always
--   shows with a count (P4) and the Battle Rez charge pips (P11), the lust and
--   Sated bars under lust (P27), the first three providers (ready first) and one
--   "+N more" line for the rest; a dead or offline provider is greyed with a
--   mark (P5), a guessed one has a "?" (P44); under Battle Rez one icon per way
--   back with its ready count and the Rez button (P48). Then the Soulstones line
--   (P46), the Defensives pips (P6) and the buff counts, each of which opens who
--   lacks it on a click (P17, P47).
-- The bar never runs out of lines: they come from pools that grow.
-- Hidden values (Retail and Forever) only go into widgets or a pcall.

local L = CC.L

local FRAME_WIDTH   = 220
local INNER_WIDTH   = FRAME_WIDTH - 8
local TITLE_HEIGHT  = 16
local LINE_HEIGHT   = 22
local TOP_PROVIDERS = 3      -- provider lines per heading; the rest share one line
local STONE_WARN    = 300    -- a Soulstone with less than this left gets its own line
local FLASH_TIME    = 1.2    -- FlashEssentialsFor: two green flashes
local PIP, PIP_STEP = 10, 13 -- a pip and the room it takes
local DEF_X         = 74     -- the Defensives pips, right of their label
-- the bar's heights at the Looks' text size (CC:TextH, below), read when it lays out
local function TH(n) return CC:TextH(n) end

-- the board's colors
local COLORS = {
    head    = { 0.6, 0.8, 1 },          -- headings
    ready   = { 0.3, 1, 0.3 },          -- READY, lit pips
    cd      = { 1, 0.3, 0.3 },          -- cooling, none
    soon    = { 1, 0.8, 0.3 },          -- under 30 s
    amber   = { 1, 0.6, 0 },            -- down to one, about to run out
    greyed  = { 0.48, 0.48, 0.48 },     -- a dead or offline provider
    tipGrey = { 0.7, 0.7, 0.7 },        -- "+N more", times beside a heading
    gold    = { 1, 0.82, 0 },
    white   = { 1, 1, 1 },
    ok      = { 0.4, 1, 0.4 },          -- a buff count at its aim
    bad     = { 1, 0.4, 0.4 },          -- a buff count under it
    stone   = { 0.78, 0.49, 1 },        -- Soulstones
    track   = { 0.2, 0.2, 0.25, 0.9 },  -- dark pips, bar tracks
    soft    = { 0.3, 1, 0.3, 0.55 },    -- a pip filling
    lust    = { 0.85, 0.33, 0.12 },     -- the lust buff's bar
    sated   = { 0.42, 0.42, 0.5 },      -- the Sated bar
    glow    = { 0.3, 1, 0.3, 0.3 },     -- a flashing line
    banner  = { 1, 1, 1, 0.07 },
}

local function Hex(c)
    return string.format("|cFF%02X%02X%02X", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5))
end

-- "3:51", "28s", READY at 0: provider lines and the lust bars
local function FormatTime(secs)
    if not secs or secs <= 0 then return "READY" end
    local m = math.floor(secs / 60)
    local s = math.floor(secs % 60)
    if m > 0 then return string.format("%d:%02d", m, s) end
    return string.format("%ds", s)
end

-- "0:41", "4:02": the banner, "next", charges, stones
local function Clock(secs)
    secs = math.max(0, math.floor(secs + 0.5))
    return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end

-- What each capability is called in "You're the ..."
local NOUNS = { BLOODLUST = L["lust"], BATTLEREZ = L["Battle Rez"] }

-- The lust buff on you (40 s: SpellMisc DurationIndex 64 in each build) and the
-- debuff that blocks the next one (10 min: DurationIndex 6), by client; IDs from
-- SpellName of the builds in cdtl3-dev/tools/spell-list-check/builds.json.
-- Retail: Bloodlust, Heroism, Time Warp, Fury of the Aspects, Primal Rage,
-- Harrier's Cry and the two drums; Sated, Exhaustion, Temporal Displacement,
-- Fatigued, the Evoker's Exhaustion and Insanity.
local LUST_BUFFS = {
    retail = { 2825, 32182, 80353, 390386, 264667, 466904, 444257, 381301 },
    mists  = { 2825, 32182, 80353, 90355 },   -- 90355: the core hound's Primal Rage
    tbc    = { 2825, 32182 },
}
local SATED_DEBUFFS = {
    retail = { 57724, 57723, 80354, 264689, 390435, 95809 },
    mists  = { 57724, 57723, 80354, 95809 },  -- 95809: Fatigued
    tbc    = { 57724, 57723 },
}
local LUST_LENGTH, SATED_LENGTH = 40, 600

-- The looks (Settings > Display > Looks, db.look; RL6_SPEC "The Looks"). Every window that StylePanelFrame styles
-- (the one panel, its loose parts, the board, the Separate windows, the edge tabs) and every dialog that RoundLook
-- styles (Settings, its lists, the gear pop-ups, the setup boxes, the tour bubble, the dropdowns' lists) wears the
-- chosen frame style, all drawn by CDC (no game borders):
--   "cdc"     the mockup's window (the default): rounded corners (12 units; RoundLook dialogs too, a gear
--             pop-up 10 and an edge tab 9 through CC:SetLookRadius), an ACCENT edge (Edge size 1 to 3 units),
--             the inset dark line just inside it and a faint white sheen over the top 42 units
--   "square"  the same with square corners
--   "thin"    square, with a dark edge (0, 0, 0, 0.9) instead of ACCENT, as chat
-- with the background's opacity (db.look.alpha, times the window's own), its color (bg) and the border on or
-- off. The pieces are CDC's Media textures (tools/make-round-tga.py): a disc and a ring per corner size, each cut
-- in nine with SetTexCoord; the square styles use WHITE8X8 strips. ACCENT (CC:LookAccent) is CDC blue, the
-- class color or a custom color; CC:TintAccent keeps any texture in it. The frame keeps the backdrop calls
-- every file makes: SetBackdropColor / SetBackdropBorderColor say the window's own colors (the edge shows
-- ACCENT unless the frame is cdcKeepEdge), GetBackdrop / SetBackdrop(nil) / SetBackdrop(the one GetBackdrop
-- gave) hide and show the look (Panel.lua holds a window that way). CC:ApplyLook restyles every open window,
-- the widget kit below and the bars at once (out of combat; in combat at its end). With ElvUI loaded the
-- windows take ElvUI's default look instead: flat, a 1 px black edge, ElvUI's backdrop color and font, square
-- corners; the Looks choices are then off. Game textures used (bars only) are in all five clients' builds
-- (ManifestInterfaceData at the builds in cdtl3-dev/tools/spell-list-check/builds.json).
local MEDIA = "Interface\\AddOns\\CooldownCollaborator\\Media\\"
CC.MEDIA = MEDIA
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROUND_R = 12            -- a window's corner, in the frame's own units
local SHEEN_H = 42
local SHEEN_A = 0.045
local ROUND_LOOK = { cdcRound = true, radius = ROUND_R }   -- what GetBackdrop answers while the look shows
CC.ROUND_LOOK = ROUND_LOOK
CC.ROUND_RADIUS = ROUND_R
local FLAT_BACKDROP = {
    bgFile   = WHITE,
    edgeFile = WHITE,
    tile = false, edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}
local ELVUI_FALLBACK_BG = { 0.08, 0.08, 0.08, 0.92 }
CC.LOOK_TEX = { pixel = WHITE }

-- the Looks choices, in the order Settings lists them (db.look holds the keys)
CC.LOOK_STYLES  = { "cdc", "square", "thin" }
CC.LOOK_ACCENTS = { "blue", "class", "custom" }
CC.LOOK_BGS     = { "dark", "black", "class" }
CC.LOOK_EDGE_RANGE = { 1, 3, 1 }          -- the Edge size slider: min, max, step
CC.LOOK_TEXT_RANGE = { 0.8, 1.4, 0.05 }   -- the Text size slider
CC.LOOK_FONTS   = {                    -- face key -> file (nil: each line keeps its own)
    default = false,
    friz = "Fonts\\FRIZQT__.TTF", arialn = "Fonts\\ARIALN.TTF", morpheus = "Fonts\\MORPHEUS.TTF", skurri = "Fonts\\SKURRI.TTF",
}
CC.LOOK_FONT_ORDER = { "default", "friz", "arialn", "morpheus", "skurri" }
CC.LOOK_HEADERS = { "gold", "bar" }
CC.ACCENT_BLUE = { 0.33, 0.64, 1 }
-- the spec's colors (RL6_SPEC "Colors"); gold is GameFontNormal's
CC.LOOK_COLORS = {
    gold = { 1, 0.82, 0 }, dim = { 0.60, 0.63, 0.67 }, light = { 0.91, 0.91, 0.91 }, ok = { 0.25, 0.86, 0.42 },
    warn = { 1, 0.35, 0.31 }, group = { 0.50, 0.54, 0.63 }, caps = { 0.79, 0.82, 0.88 }, lead = { 0.85, 0.75, 0.44 },
}
local LC = CC.LOOK_COLORS
CC.LOOK_WINDOW_FILL = { 0.047, 0.047, 0.078, 0.94 }   -- a window's own fill (StylePanelFrame)
CC.LOOK_POP_FILL = { 0.04, 0.05, 0.08, 0.98 }         -- a gear pop-up's (RoundLook's fill arguments)
local LOOK_DEFAULT = { style = "cdc", accent = "blue", accentRGB = { 0.33, 0.64, 1 }, edge = 1, border = true,
    alpha = 1, bg = "dark", text = 1, font = "default", headers = "gold", bar = "flat" }
CC.LOOK_HEADER_BAR = WHITE   -- Section headers "Gold text on a bar": an ACCENT 0.18 strip (CC:SetHeaderBar)

-- Is an addon loaded: C_AddOns where the client has it, else the old global (read with rawget
-- so a client without it is no error). Always in a pcall; anything but true is "no".
function CC:AddOnIsLoaded(name)
    local api = rawget(_G, "C_AddOns")
    local fn = type(api) == "table" and api.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
    if type(fn) ~= "function" then return false end
    local ok, loaded = pcall(fn, name)
    return ok and (loaded == true or loaded == 1)
end

local function IsColor(c)
    if type(c) ~= "table" then return false end
    for i = 1, 3 do
        if type(c[i]) ~= "number" or c[i] < 0 or c[i] > 1 then return false end
    end
    return true
end

local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-------------------------------------------------------------------------------
-- Bar textures (the Looks' Bar texture): CDC's flat one, the game's status bars and LibSharedMedia's
-------------------------------------------------------------------------------

-- Each entry is { key, label, path } (also as .key, .label, .path). The game's three are in every client's
-- build (ManifestInterfaceData: Retail 12.1.5, MoP 5.5.4, TBC 2.5.6, Era 1.15.9, Forever 1.60.1).
local function BarEntry(key, label, path) return { key, label, path, key = key, label = label, path = path } end
local BAR_BUILTIN = {
    BarEntry("flat", L["Flat"], WHITE),
    BarEntry("blizzard", L["Blizzard"], "Interface\\TargetingFrame\\UI-StatusBar"),
    BarEntry("raid", L["Raid frames"], "Interface\\RaidFrame\\Raid-Bar-Hp-Fill"),
    BarEntry("skills", L["Skill bar"], "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar"),
    BarEntry("soft", L["CDC soft"], MEDIA .. "bar-soft"),
}
local BAR_KEYS = {}
for _, b in ipairs(BAR_BUILTIN) do BAR_KEYS[b.key] = b end
CC.BAR_TEXTURES = {}

-- LibSharedMedia-3.0 when another addon loaded it, else nil. Never an error.
local function SharedMedia()
    local ok, lib = pcall(function()
        local stub = rawget(_G, "LibStub")
        return stub and stub("LibSharedMedia-3.0", true) or nil
    end)
    return ok and type(lib) == "table" and lib or nil
end

local function SharedBar(name)
    local lib = SharedMedia()
    if not lib then return nil end
    local ok, path = pcall(lib.Fetch, lib, "statusbar", name, true)
    if ok and ((type(path) == "string" and path ~= "") or type(path) == "number") then return path end
    return nil
end

-- The list Settings offers (CC.BAR_TEXTURES, refilled now): the built-in ones, then LibSharedMedia's
-- "statusbar" media as "lsm:<name>".
function CC:BarTextureList()
    local list = CC.BAR_TEXTURES
    for i = #list, 1, -1 do list[i] = nil end
    for _, b in ipairs(BAR_BUILTIN) do list[#list + 1] = b end
    local lib = SharedMedia()
    if lib then
        local ok, names = pcall(lib.List, lib, "statusbar")
        if ok and type(names) == "table" then
            for _, name in ipairs(names) do
                local path = type(name) == "string" and SharedBar(name)
                if path then list[#list + 1] = BarEntry("lsm:" .. name, name, path) end
            end
        end
    end
    return list
end
CC:BarTextureList()

-------------------------------------------------------------------------------
-- The Looks' saved values
-------------------------------------------------------------------------------

local LOOK_OK = {
    style = { cdc = true, square = true, thin = true },
    accent = { blue = true, class = true, custom = true },
    bg = { dark = true, black = true, class = true },
    headers = { gold = true, bar = true },
}
-- a save from before pass 6, once and quietly: the game's frame styles are CDC's now, the border color is
-- the accent, the text size a number
local OLD_STYLE = { dialog = "cdc", tooltip = "cdc", round = "cdc" }
local OLD_EDGE = { style = "blue", blue = "blue", class = "class", gold = "custom" }
local OLD_TEXT = { small = 0.88, normal = 1, large = 1.15 }
local function UpgradeLook(saved)
    if OLD_STYLE[saved.style] then saved.style = OLD_STYLE[saved.style] end
    if saved.borderColor ~= nil then
        saved.accent = OLD_EDGE[saved.borderColor] or "blue"
        if saved.borderColor == "gold" then saved.accentRGB = { 1, 0.82, 0 } end
        saved.borderColor = nil
    end
    if type(saved.text) == "string" then saved.text = OLD_TEXT[saved.text] or 1 end
end
CC.UpgradeLook = UpgradeLook

-- The Looks as set now, each one checked (a bad or missing value is its default).
function CC:LookOptions()
    local saved = self.db and type(self.db.look) == "table" and self.db.look or nil
    if saved then UpgradeLook(saved) else saved = {} end
    local o = {}
    for k, v in pairs(LOOK_DEFAULT) do
        local s = saved[k]
        if LOOK_OK[k] then o[k] = LOOK_OK[k][s] and s or v
        elseif k == "accentRGB" then
            local c = IsColor(s) and s or v
            o[k] = { c[1], c[2], c[3] }
        elseif k == "edge" then o[k] = type(s) == "number" and Clamp(math.floor(s + 0.5), 1, 3) or v
        elseif k == "alpha" then o[k] = type(s) == "number" and Clamp(s, 0.3, 1) or v
        elseif k == "text" then o[k] = type(s) == "number" and Clamp(s, 0.8, 1.4) or v
        elseif k == "border" then o[k] = s ~= false
        elseif k == "font" then o[k] = CC.LOOK_FONTS[s] ~= nil and s or v
        elseif k == "bar" then o[k] = type(s) == "string" and (BAR_KEYS[s] or s:sub(1, 4) == "lsm:") and s or v
        else o[k] = s == nil and v or s end
    end
    return o
end

-- ElvUI loaded: its skin, and the Looks choices are off (Settings says so).
function CC:LookSkinned() return self:AddOnIsLoaded("ElvUI") end

-- The Looks' text size as the windows' layouts read it: the multiplier ApplyLookFonts gives the styled windows'
-- lines, so exactly 1 under ElvUI (it leaves their fonts alone there). While a Looks change waits out a fight
-- the fonts keep their old size, and so does this.
local textShown   -- the size ApplyLook last gave the fonts
function CC:TextScale()
    if self:LookSkinned() then return 1 end
    if self.lookPending and textShown then return textShown end
    local saved = self.db and type(self.db.look) == "table" and self.db.look.text
    if type(saved) == "number" then return Clamp(saved, 0.8, 1.4) end
    return self:LookOptions().text
end

-- A layout's height, line step or text width at the Looks' text size: base x CC:TextScale(), rounded up (base
-- itself at 1). Read at layout time, never kept from file load.
function CC:TextH(base)
    local s = self:TextScale()
    if s == 1 then return base end
    return math.ceil(base * s - 0.001)
end

local function ClassRGB()
    local ok, _, class = pcall(UnitClass, "player")
    local c = ok and class and ((CC.ClassColors and CC.ClassColors[class]) or nil)
    if type(c) == "table" and type(c[1]) == "number" then return c[1], c[2], c[3] end
    if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end

local function AccentOf(o)
    if o.accent == "class" then return ClassRGB() end
    if o.accent == "custom" then return o.accentRGB[1], o.accentRGB[2], o.accentRGB[3] end
    return CC.ACCENT_BLUE[1], CC.ACCENT_BLUE[2], CC.ACCENT_BLUE[3]
end

-- ACCENT: r, g, b of the Looks' accent (CDC blue, the class color or the custom color).
function CC:LookAccent() return AccentOf(self:LookOptions()) end

-- A white texture (WHITE8X8 or a white Media texture) shown in ACCENT at this alpha, now and after every Looks
-- change (weak-keyed: a texture thrown away goes). Again with another alpha changes it (a hover);
-- CC:UntintAccent(texture) lets it go.
local accentTextures = setmetatable({}, { __mode = "k" })
function CC:TintAccent(texture, alpha)
    if not texture then return end
    alpha = alpha or 1
    accentTextures[texture] = alpha
    local r, g, b = self:LookAccent()
    texture:SetVertexColor(r, g, b, alpha)
    return texture
end
function CC:UntintAccent(texture) if texture then accentTextures[texture] = nil end end

local function RetintAccents(o)
    local r, g, b = AccentOf(o)
    for t, a in pairs(accentTextures) do t:SetVertexColor(r, g, b, a) end
end

-- The bar texture as set now: its path (a saved LibSharedMedia name that is gone: flat).
function CC:BarTexture()
    local key = self:LookOptions().bar
    if BAR_KEYS[key] then return BAR_KEYS[key].path end
    if key:sub(1, 4) == "lsm:" then return SharedBar(key:sub(5)) or WHITE end
    return WHITE
end

-- A StatusBar (its fill) or a Texture drawn with the Looks' bar texture, now and after every change. A
-- Texture keeps its color with SetVertexColor (SetColorTexture would replace the texture).
local barObjects = setmetatable({}, { __mode = "k" })
local function SetBarTexture(obj, path)
    if obj:GetObjectType() == "StatusBar" then obj:SetStatusBarTexture(path) else obj:SetTexture(path) end
end
function CC:RegisterBar(obj)
    if not obj then return end
    barObjects[obj] = true
    pcall(SetBarTexture, obj, self:BarTexture())
    return obj
end
local function RefreshBars()
    local path = CC:BarTexture()
    for obj in pairs(barObjects) do pcall(SetBarTexture, obj, path) end
end
CC.RefreshBars = RefreshBars

-- ElvUI's media table (ElvUI's global is { Engine, ... }; the Engine's .media holds colors and
-- fonts), or nil if it isn't loaded or any step is missing. Never an error.
local function ElvUIMedia()
    if not CC:AddOnIsLoaded("ElvUI") then return nil end
    local ok, media = pcall(function()
        local E = rawget(_G, "ElvUI")
        E = type(E) == "table" and E[1] or nil
        return type(E) == "table" and E.media or nil
    end)
    return ok and type(media) == "table" and media or nil
end

-- r, g, b, a for the flat look's background, read from ElvUI's media table (the transparent
-- backdrop first, then the plain one), else 0.08 / 0.08 / 0.08 / 0.92.
function CC:SkinBackdropColor()
    local media = ElvUIMedia()
    if media then
        local ok, r, g, b, a = pcall(function()
            local c = media.backdropfadecolor
            if IsColor(c) then return c[1], c[2], c[3], type(c[4]) == "number" and c[4] or 0.92 end
            c = media.backdropcolor
            if IsColor(c) then return c[1], c[2], c[3], 0.92 end
        end)
        if ok and r then return r, g, b, a end
    end
    return ELVUI_FALLBACK_BG[1], ELVUI_FALLBACK_BG[2], ELVUI_FALLBACK_BG[3], ELVUI_FALLBACK_BG[4]
end

-- ElvUI's font file, or nil (CDC's own font stays).
function CC:SkinFontPath()
    local media = ElvUIMedia()
    if not media then return nil end
    local ok, path = pcall(function() return media.normFont end)
    if ok and type(path) == "string" and path ~= "" then return path end
    return nil
end

-- Put the skin's font on a window's font strings, keeping each one's size and flags. Walks the
-- window's regions and children (a few levels); run when the window is shown, not per refresh.
local function SkinFonts(frame, path, depth)
    pcall(function()
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.IsObjectType and region:IsObjectType("FontString") then
                local _, size, flags = region:GetFont()
                if type(size) == "number" and size > 0 then region:SetFont(path, size, flags) end
            end
        end
        if depth > 1 then
            for _, kid in ipairs({ frame:GetChildren() }) do SkinFonts(kid, path, depth - 1) end
        end
    end)
end

-------------------------------------------------------------------------------
-- Shapes: a rounded (or square) rectangle in nine pieces
-------------------------------------------------------------------------------

-- the corners CDC's Media has (largest first), and the edge rings and inset lines made for each
-- (tools/make-round-tga.py's RING_E and INSET_E: keep the two in step)
local RADII = { 12, 10, 9, 8, 7, 6, 5, 3, 2 }
local RING_E = { [12] = 3, [10] = 3, [9] = 3, [8] = 1, [7] = 1, [6] = 1, [5] = 1, [3] = 1 }
local INSET_E = { [12] = 3, [10] = 3, [9] = 3 }
local function TexSize(r) return r >= 9 and 64 or (r >= 5 and 32 or 16) end
local FADE_FILE = MEDIA .. "btn-fade-8"

-- each piece's row and column: 1 the top (left) corner band, 2 the stretch, 3 the bottom (right) band
local PIECES = { TL = { 1, 1 }, T = { 1, 2 }, TR = { 1, 3 }, L = { 2, 1 }, C = { 2, 2 }, R = { 2, 3 },
    BL = { 3, 1 }, B = { 3, 2 }, BR = { 3, 3 } }
-- where a piece's sides sit: { point on the frame, offset sign } per band, read as a [band][side] table
local H_SIDE = { { { "LEFT", 0 }, { "LEFT", 1 } }, { { "LEFT", 1 }, { "RIGHT", -1 } }, { { "RIGHT", -1 }, { "RIGHT", 0 } } }
local V_SIDE = { { { "TOP", 0 }, { "TOP", -1 } }, { { "TOP", -1 }, { "BOTTOM", 1 } }, { { "BOTTOM", 1 }, { "BOTTOM", 0 } } }
local FLUSH_COL = { left = 1, right = 3 }
local FLUSH_ROW = { top = 1, bottom = 3 }
local FLUSH_MID = { left = "L", right = "R", top = "T", bottom = "B" }

-- The largest corner the Media has at or under r.
local function SnapRadius(r)
    for _, s in ipairs(RADII) do if s <= r then return s end end
    return RADII[#RADII]
end

-- The corner a frame of this size can take (half its smaller side at most; 0 x 0 frames are still being built).
local function FitRadius(f, r)
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    if w > 0 and h > 0 then r = math.min(r, math.floor(math.min(w, h) / 2)) end
    return SnapRadius(r)
end

-- Nine textures on frame owner's layer.
local function NewShape(owner, layer, sub)
    local s = { pieces = {} }
    for key in pairs(PIECES) do s.pieces[key] = owner:CreateTexture(nil, layer, nil, sub) end
    return s
end

-- Put the nine pieces round f with corner r, pad units in from each side but a flush one; a flush side
-- ("left", "top", "right", "bottom") takes the stretch's crop: straight, and no edge there. midCols: every
-- column takes the middle crop (a square shape from a round texture).
local function PlaceShape(s, f, r, flush, pad, size, midCols)
    local pl = flush == "left" and 0 or pad
    local pr = flush == "right" and 0 or pad
    local pt = flush == "top" and 0 or pad
    local pb = flush == "bottom" and 0 or pad
    local mid0, mid1 = (size / 2 - 1) / size, (size / 2 + 1) / size
    local crop = { { 0, 0.5 }, { mid0, mid1 }, { 0.5, 1 } }
    for key, t in pairs(s.pieces) do
        local row, col = PIECES[key][1], PIECES[key][2]
        local h1, h2 = H_SIDE[col][1], H_SIDE[col][2]
        local v1, v2 = V_SIDE[row][1], V_SIDE[row][2]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f, v1[1] .. h1[1], h1[2] * r + (h1[1] == "LEFT" and pl or -pr),
            v1[2] * r + (v1[1] == "TOP" and -pt or pb))
        t:SetPoint("BOTTOMRIGHT", f, v2[1] .. h2[1], h2[2] * r + (h2[1] == "LEFT" and pl or -pr),
            v2[2] * r + (v2[1] == "TOP" and -pt or pb))
        local cx = (midCols or FLUSH_COL[flush] == col) and 2 or col
        local cy = FLUSH_ROW[flush] == row and 2 or row
        t:SetTexCoord(crop[cx][1], crop[cx][2], crop[cy][1], crop[cy][2])
    end
end

-- The Media file for a round shape: "fill" a disc, "edge" an e unit ring, "inset" the line inside an e unit
-- edge, "fade" the in-part button's gradient; nil when there is none for this corner (nothing drawn).
local function ShapeFile(kind, r, e)
    if kind == "fill" then return MEDIA .. "disc-" .. r end
    if kind == "fade" then return FADE_FILE end
    if kind == "edge" then
        local n = RING_E[r]
        if not n or e < 1 then return nil end
        return MEDIA .. "ring-" .. r .. "-" .. math.min(e, n)
    end
    local n = INSET_E[r]
    if not n then return nil end
    return MEDIA .. "inset-" .. r .. "-" .. math.min(e, n)
end

-- Draw shape s on f: kind (above), corner r, edge e units; square: square corners (WHITE8X8 strips, the
-- edge e thick); flush: that side straight with no edge; on false hides it.
local function DrawShape(s, f, kind, r, e, square, flush, on)
    local file, pr, pad, size, midCols = nil, r, 0, TexSize(r), false
    if on then
        if kind == "fade" then
            file = FADE_FILE
            if square then pr, size, midCols = 8, 32, true end
        elseif square then
            file = WHITE
            if kind == "edge" then
                pr = e
                if e < 1 then file = nil end
            elseif kind == "inset" then pr, pad = 1, e
            else pr = 1 end
        else
            file = ShapeFile(kind, r, e)
        end
    end
    s.on = file ~= nil
    if not file then
        for _, t in pairs(s.pieces) do t:Hide() end
        return
    end
    if s.file ~= file then
        for _, t in pairs(s.pieces) do t:SetTexture(file) end
        s.file = file
    end
    PlaceShape(s, f, pr, flush, pad, size, midCols)
    local hideMid = square and kind ~= "fade" and FLUSH_MID[flush]
    local ring = kind == "edge" or kind == "inset"
    for key, t in pairs(s.pieces) do t:SetShown(not (ring and (key == "C" or key == hideMid))) end
end

local function TintShape(s, c)
    for _, t in pairs(s.pieces) do t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
end

-------------------------------------------------------------------------------
-- One frame's look: the chosen style, its colors, on or off
-------------------------------------------------------------------------------

-- The window's pieces, placed for its size now; the sheen on a frame tall enough to be a window.
local function LayoutLook(f)
    local look = f.cdcLook
    local on, square, flush = look.shown, look.square, look.flush
    local r = square and ROUND_R or FitRadius(f, look.radius or ROUND_R)
    look.r = r
    DrawShape(look.fill, f, "fill", r, 0, square, flush, on)
    DrawShape(look.edge, f, "edge", r, look.e or 1, square, flush, on and look.borderOn)
    DrawShape(look.inset, f, "inset", r, look.borderOn and (look.e or 1) or 0, square, flush, on)
    local h = f:GetHeight() or 0
    local sheenOn = on and (h <= 0 or h >= 36)
    local sh = math.min(SHEEN_H, h > 0 and h or SHEEN_H)
    local y1 = sh / SHEEN_H * 112 / 128
    local cap, mid = { 0, 1 }, { 31 / 32, 1 }
    local left = (square or flush == "left" or flush == "top") and mid or cap
    local right = (square or flush == "right" or flush == "top") and mid or { 1, 0 }
    local s = look.sheen
    s.l:ClearAllPoints()
    s.l:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    s.l:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", r, -sh)
    s.l:SetTexCoord(left[1], left[2], 0, y1)
    s.m:ClearAllPoints()
    s.m:SetPoint("TOPLEFT", f, "TOPLEFT", r, 0)
    s.m:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -r, -sh)
    s.m:SetTexCoord(mid[1], mid[2], 0, y1)
    s.r:ClearAllPoints()
    s.r:SetPoint("TOPLEFT", f, "TOPRIGHT", -r, 0)
    s.r:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -sh)
    s.r:SetTexCoord(right[1], right[2], 0, y1)
    for _, t in pairs(s) do t:SetShown(sheenOn) end
end

local function LookResized(f)
    if f.cdcLook then LayoutLook(f) end
end

-- The colors a frame shows: its fill (r, g, b, a), its edge and the inset line, from the Looks and the
-- window's own.
local function LookColors(f, o)
    local look = f.cdcLook
    local own = look.hoverFill or look.bg
    local br, bg, bb = own[1], own[2], own[3]
    if not look.hoverFill then
        if o.bg == "black" then br, bg, bb = 0, 0, 0
        elseif o.bg == "class" then
            local r, g, b = ClassRGB()
            br, bg, bb = r * 0.25, g * 0.25, b * 0.25
        end
    end
    local ba = Clamp((own[4] or 1) * o.alpha, 0, 1)
    local edge = look.border
    local er, eg, eb, ea
    if f.cdcKeepEdge then er, eg, eb, ea = edge[1], edge[2], edge[3], edge[4] or 1
    elseif o.style == "thin" then er, eg, eb, ea = 0, 0, 0, 0.9
    else
        er, eg, eb = AccentOf(o)
        ea = edge[4] or 0.75
    end
    return { br, bg, bb, ba }, { er, eg, eb, ea }, { 0, 0, 0, 0.6 * o.alpha }
end

-- The game's own backdrop call. Blizzard's SetBackdrop runs ApplyBackdrop, which calls the frame's own
-- SetBackdropColor and SetBackdropBorderColor (white) from inside it: while one of these runs, the look's
-- methods below pass straight through to the game's (in the game that loop was a C stack overflow, 24 Nov).
local function SafeBase(f, name, ...)
    local look = f.cdcLook
    local fn = look.base[name]
    if type(fn) ~= "function" then return false end
    look.inBase = (look.inBase or 0) + 1
    local ok = pcall(fn, f, ...)
    look.inBase = look.inBase - 1
    return ok
end

-- Inside a game backdrop call: the game's own method answers.
local function Through(f, name, ...)
    local look = f.cdcLook
    if (look.inBase or 0) > 0 then
        local fn = look.base[name]
        if type(fn) == "function" then return true, fn(f, ...) end
        return true
    end
    return false
end

-- Draw the frame's look as the Looks say now (the colors too).
local function Render(f, o)
    local look = f.cdcLook
    o = o or CC:LookOptions()
    look.style = o.style
    look.square = o.style ~= "cdc"
    look.round = not look.square
    look.e = o.edge
    look.borderOn = o.border
    LayoutLook(f)
    local fill, edge, inset = LookColors(f, o)
    look.shownBg, look.shownEdge = fill, edge
    TintShape(look.fill, fill)
    TintShape(look.edge, edge)
    TintShape(look.inset, inset)
end

-- The backdrop calls, answered by the look (installed on the styled frame itself).
local LOOK_METHODS = {
    SetBackdrop = function(f, b)
        if Through(f, "SetBackdrop", b) then return end
        local look = f.cdcLook
        local on = type(b) == "table" and b.cdcRound == true
        if b ~= nil and not on then
            -- someone else's own backdrop: the look steps aside for it
            look.shown = false
            look.foreign = true
            LayoutLook(f)
            SafeBase(f, "SetBackdrop", b)
            return
        end
        if look.foreign then
            look.foreign = nil
            SafeBase(f, "SetBackdrop", nil)
        end
        look.shown = on
        Render(f)
    end,
    GetBackdrop = function(f)
        local look = f.cdcLook
        if (look.inBase or 0) > 0 then
            local fn = look.base.GetBackdrop
            return type(fn) == "function" and fn(f) or nil
        end
        if look.shown then return ROUND_LOOK end
        local fn = look.base.GetBackdrop
        if type(fn) ~= "function" then return nil end
        local ok, b = pcall(fn, f)
        return ok and b or nil
    end,
    SetBackdropColor = function(f, r, g, b, a)
        if Through(f, "SetBackdropColor", r, g, b, a) then return end
        local look = f.cdcLook
        look.bg = { r, g, b, a or 1 }
        if look.shown then Render(f) end
    end,
    GetBackdropColor = function(f)
        local look = f.cdcLook
        if (look.inBase or 0) > 0 and type(look.base.GetBackdropColor) == "function" then return look.base.GetBackdropColor(f) end
        local c = look.bg
        return c[1], c[2], c[3], c[4]
    end,
    SetBackdropBorderColor = function(f, r, g, b, a)
        if Through(f, "SetBackdropBorderColor", r, g, b, a) then return end
        local look = f.cdcLook
        look.border = { r, g, b, a or 1 }
        if look.shown then Render(f) end
    end,
    GetBackdropBorderColor = function(f)
        local look = f.cdcLook
        if (look.inBase or 0) > 0 and type(look.base.GetBackdropBorderColor) == "function" then return look.base.GetBackdropBorderColor(f) end
        local c = look.border
        return c[1], c[2], c[3], c[4]
    end,
}

local styled = setmetatable({}, { __mode = "k" })   -- [frame] = "window" or "dialog": what ApplyLook restyles
CC.lookFrames = styled

local function InstallLook(f, kind)
    styled[f] = styled[f] or kind
    if f.cdcLook then return end
    local look = { base = {}, bg = { 0, 0, 0, 0 }, border = { 0, 0, 0, 0 }, shown = false, kind = kind, e = 1, borderOn = true }
    look.fill = NewShape(f, "BACKGROUND", -8)
    look.inset = NewShape(f, "BACKGROUND", -6)
    look.edge = NewShape(f, "BORDER", -8)
    look.sheen = {}
    for _, k in ipairs({ "l", "m", "r" }) do
        local t = f:CreateTexture(nil, "BACKGROUND", nil, -7)
        t:SetTexture(MEDIA .. "round-sheen")
        t:SetVertexColor(1, 1, 1, SHEEN_A)
        look.sheen[k] = t
    end
    f.cdcLook = look
    for name, fn in pairs(LOOK_METHODS) do
        look.base[name] = f[name]
        f[name] = fn
    end
    f:HookScript("OnSizeChanged", LookResized)
end

-- Shared by every window (the Essentials bar, the Lane view, the main panel, the one panel, the board ...):
-- strata, dragging, clamping and the chosen look. The edge shows ACCENT (the color given is the window's own,
-- read back by GetBackdropBorderColor and shown only on a cdcKeepEdge frame). With ElvUI loaded: ElvUI's look.
function CC:StylePanelFrame(f, borderR, borderG, borderB)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if self:AddOnIsLoaded("ElvUI") then
        f:SetBackdrop(FLAT_BACKDROP)
        local r, g, b, a = self:SkinBackdropColor()
        f:SetBackdropColor(r, g, b, a)
        f:SetBackdropBorderColor(0, 0, 0, 1)
        local path = self:SkinFontPath()
        if path and not f.cdcSkinFonts then
            f.cdcSkinFonts = true
            f:HookScript("OnShow", function(frame) SkinFonts(frame, path, 4) end)
        end
        return
    end
    InstallLook(f, "window")
    local look = f.cdcLook
    local w = CC.LOOK_WINDOW_FILL
    look.bg = { w[1], w[2], w[3], w[4] }
    look.border = { borderR, borderG, borderB, 0.75 }
    f:SetBackdrop(ROUND_LOOK)
    if not f.cdcLookFonts then
        f.cdcLookFonts = true
        f:HookScript("OnShow", function(frame) CC:ApplyLookFonts(frame) end)
    end
end

-- The look alone, for CDC's dialogs and pop-ups (Settings, its lists, the gear pop-ups, the setup boxes, the
-- tour bubble): no strata, drag or clamp changes. Border color (the window's own: shown on a cdcKeepEdge
-- frame, else ACCENT), then the fill's (alpha 1: solid). With ElvUI: its flat look.
function CC:RoundLook(f, borderR, borderG, borderB, fillR, fillG, fillB, fillA)
    if self:AddOnIsLoaded("ElvUI") then
        f:SetBackdrop(FLAT_BACKDROP)
        local r, g, b, a = self:SkinBackdropColor()
        f:SetBackdropColor(r, g, b, math.max(a or 0, fillA or 1))
        f:SetBackdropBorderColor(0, 0, 0, 1)
        return
    end
    InstallLook(f, "dialog")
    local look = f.cdcLook
    look.bg = { fillR or 0.05, fillG or 0.05, fillB or 0.08, fillA or 1 }
    look.border = { borderR, borderG, borderB, 0.75 }
    f:SetBackdrop(ROUND_LOOK)
end

-- A styled window sitting against a screen edge loses its curve and its edge on that side in every style
-- ("left" / "right": the panel docked on that edge, and the CDC tab's side against the panel; "top": the docked
-- board and its tab; "bottom": the panel on the bottom edge, and the CDC tab standing on its top; nil: all round).
local FLUSH_SIDES = { left = true, right = true, top = true, bottom = true }
function CC:SetPanelFrameFlush(f, side)
    local look = f and f.cdcLook
    if not look then return end
    side = FLUSH_SIDES[side] and side or nil
    if look.flush == side then return end
    look.flush = side
    LayoutLook(f)
end

-- A styled frame's corner in the cdc style (a gear pop-up 10, an edge tab 9; nil: the window's 12).
function CC:SetLookRadius(f, r)
    local look = f and f.cdcLook
    if not look then return end
    look.radius = r
    LayoutLook(f)
end

-- A styled frame's fill while the mouse is over it (an edge tab: 0.10, 0.14, 0.25), or nil for its own.
function CC:SetLookHover(f, r, g, b, a)
    local look = f and f.cdcLook
    if not look then return end
    look.hoverFill = r and { r, g, b, a or (look.bg[4] or 1) } or nil
    if look.shown then Render(f) end
end

-------------------------------------------------------------------------------
-- Fonts: the Looks' size and face on the windows' lines
-------------------------------------------------------------------------------

local fontsTouched = false
local lastWalk = setmetatable({}, { __mode = "k" })

-- One line: the face (nil keeps its own) at its own size times mult. The line's own font (what its code
-- gave it) is kept, so a change back, or a SetFontObject after, starts from it again.
local function LookFontString(fs, face, mult)
    local ok, file, size, flags = pcall(fs.GetFont, fs)
    if not ok or type(size) ~= "number" or size <= 0 then return end
    local set = fs.cdcFontSet
    if not (set and set[1] == file and math.abs(set[2] - size) < 0.01) then
        fs.cdcFontBase = { file, size, flags }
    end
    local base = fs.cdcFontBase
    local nf, ns = face or base[1], math.floor(base[2] * mult + 0.5)
    if nf ~= file or math.abs(ns - size) > 0.01 then pcall(fs.SetFont, fs, nf, ns, base[3]) end
    local ok2, f2, s2 = pcall(fs.GetFont, fs)
    if ok2 and type(s2) == "number" then fs.cdcFontSet = { f2, s2 } end
end

local function FontWalk(frame, face, mult, depth)
    pcall(function()
        for _, region in ipairs({ frame:GetRegions() }) do
            if region.IsObjectType and region:IsObjectType("FontString") then LookFontString(region, face, mult) end
        end
        if depth > 1 then
            for _, kid in ipairs({ frame:GetChildren() }) do
                -- a secure frame (WhisperCast's Cast button in the main panel) is another addon's: left alone
                if not (kid.IsProtected and kid:IsProtected()) then FontWalk(kid, face, mult, depth - 1) end
            end
        end
    end)
end

-- The Looks' font on one window's lines (and its children's), or on every styled window (frame nil). A
-- window marked cdcNoLookFont (the gear pop-ups keep their layout) is left as it is; dialogs keep theirs.
-- force: walk now; else a window walked in the last half second waits for the next pass.
function CC:ApplyLookFonts(frame, force)
    if self:AddOnIsLoaded("ElvUI") or InCombatLockdown() then return end   -- in a fight: the next pass after it
    local o = self:LookOptions()
    local face, mult = CC.LOOK_FONTS[o.font] or nil, o.text
    local plain = not face and math.abs(mult - 1) < 0.001
    if plain and not fontsTouched then return end
    local now = GetTime()
    local function Walk(f)
        if styled[f] ~= "window" or f.cdcNoLookFont then return end
        if not force and ((lastWalk[f] and now - lastWalk[f] < 0.5) or not f:IsVisible()) then return end
        lastWalk[f] = now
        FontWalk(f, face, mult, 8)
    end
    if frame then Walk(frame) else for f in pairs(styled) do Walk(f) end end
    if plain and not frame then fontsTouched = false elseif not plain then fontsTouched = true end
end

-------------------------------------------------------------------------------
-- Restyling, header bars
-------------------------------------------------------------------------------

local lookHooks = {}   -- what other files redo when the Looks change (header bars, layouts)
function CC:OnLookChanged(fn) lookHooks[#lookHooks + 1] = fn end

local kitWidgets = setmetatable({}, { __mode = "k" })   -- [widget] = true: the kit below, restyled by ApplyLook

-- Every open (and every later) window and dialog, the kit's widgets, the accent textures and the bars take
-- the Looks as set now. In combat it waits for the fight's end, as the panel's settings do; returns true
-- when done now.
function CC:ApplyLook()
    if InCombatLockdown() or self.inCombat then
        self.lookPending = true
        return false
    end
    self.lookPending = nil
    local o = self:LookOptions()
    textShown = o.text
    if not self:AddOnIsLoaded("ElvUI") then
        for f, _ in pairs(styled) do
            if f.cdcLook then Render(f, o) end
        end
        self:ApplyLookFonts(nil, true)
    end
    RetintAccents(o)
    for w in pairs(kitWidgets) do
        if w.Restyle then xpcall(w.Restyle, geterrorhandler(), w) end
    end
    RefreshBars()
    for _, fn in ipairs(lookHooks) do xpcall(fn, geterrorhandler()) end
    return true
end

-- Save one Looks setting (Settings' Looks section) and restyle.
function CC:SetLook(key, value)
    self.db.look = type(self.db.look) == "table" and self.db.look or {}
    self.db.look[key] = value
    return self:ApplyLook()
end

-- Reset looks: every Looks setting back to its default.
function CC:ResetLook()
    self.db.look = CopyTable(CC.DEFAULTS and CC.DEFAULTS.look or LOOK_DEFAULT)
    return self:ApplyLook()
end

local lookEvents = CreateFrame("Frame")
lookEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
lookEvents:RegisterEvent("PLAYER_LOGIN")
lookEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- a bar texture another addon gives LibSharedMedia after us: the bars take it when it comes
        local lib = SharedMedia()
        if lib and type(lib.RegisterCallback) == "function" then
            pcall(lib.RegisterCallback, CC, "LibSharedMedia_Registered", function(_, mediaType)
                if mediaType == "statusbar" then RefreshBars() end
            end)
        end
        return
    end
    -- the panel's own handler clears CC.inCombat on this event too; whichever runs first, the look waits for it
    C_Timer.After(0, function() if CC.lookPending then CC:ApplyLook() end end)
end)
-- lines made after a window was shown (new rows) take the Looks' font within a second
C_Timer.NewTicker(1, function() if CC.db then CC:ApplyLookFonts() end end)

-- A section header's bar (Section headers "Gold text on a bar"): an ACCENT 0.18 strip behind it, or hidden.
function CC:SetHeaderBar(owner, on)
    local bar = owner.cdcHeadBar
    if on and not bar then
        bar = owner:CreateTexture(nil, "BACKGROUND", nil, 1)
        bar:SetTexture(WHITE)
        bar:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
        self:TintAccent(bar, 0.18)
        owner.cdcHeadBar = bar
    end
    if bar then bar:SetShown(on and true or false) end
end

function CC:HeaderBarsOn()
    return not self:AddOnIsLoaded("ElvUI") and self:LookOptions().headers == "bar"
end

-------------------------------------------------------------------------------
-- The CDC widget kit (RL6_SPEC elements 4, 6, 9, 10, 12, 13, 14, 15): every control CDC draws itself, from
-- the Media textures and WHITE8X8, in ACCENT, restyled by ApplyLook (square corners in the Square and Thin
-- styles and under ElvUI). Each widget's colors are set by its own Paint; a lane that adds OnEnter / OnLeave
-- uses HookScript (SetScript would drop the hover).
-------------------------------------------------------------------------------

local function KitSquare() return CC:LookOptions().style ~= "cdc" or CC:AddOnIsLoaded("ElvUI") end

local function Kit(w)
    kitWidgets[w] = true
    w:Restyle()
    return w
end

-- A line of kit text: a game font object, optionally at its own size (the face and flags kept), colored.
local function KitText(parent, fontObject, size, c)
    local fs = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlightSmall")
    if size then
        local ok, file, _, flags = pcall(fs.GetFont, fs)
        if ok and file then pcall(fs.SetFont, fs, file, size, flags) end
    end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if c then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
    return fs
end

-- A frame's width from its sides (anchored on both), else its set width.
local function Width(f)
    local l, r = f:GetLeft(), f:GetRight()
    if l and r then return r - l end
    return f:GetWidth() or 0
end

local function TextWidth(fs)
    local ok, w = pcall(fs.GetStringWidth, fs)
    return ok and type(w) == "number" and w or 0
end

-- A box: a widget's fill and edge with corner r on frame f. box.fillC / box.edgeC are { r, g, b, a },
-- { accent = alpha } (ACCENT at that alpha) or nil (not drawn); box.flush squares one side.
local function NewBox(f, r, sub)
    return { f = f, r = r, fill = NewShape(f, "BACKGROUND", sub or 1), edge = NewShape(f, "BORDER", sub or 1) }
end

local function BoxRGBA(c)
    if c.accent then
        local r, g, b = CC:LookAccent()
        return { r, g, b, c.accent }
    end
    return c
end

local function PaintBox(box)
    if box.fillC then TintShape(box.fill, BoxRGBA(box.fillC)) end
    if box.edgeC then TintShape(box.edge, BoxRGBA(box.edgeC)) end
end

local function DrawBox(box)
    local f = box.f
    local square = KitSquare()
    local r = square and box.r or FitRadius(f, box.r)
    DrawShape(box.fill, f, "fill", r, 0, square, box.flush, box.fillC ~= nil)
    DrawShape(box.edge, f, "edge", r, 1, square, box.flush, box.edgeC ~= nil)
    PaintBox(box)
end

local function Hover(widget, on) widget.hover = on and true or false end

-- the in-part button's colors (element 12) and its hover (brightness 1.3)
local BTN = { top = { 0.42, 0.08, 0.08, 1 }, bottom = { 0.23, 0.03, 0.03, 1 }, edge = { 0.48, 0.39, 0.13, 1 } }
local function Brighter(c, k) return { math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), c[4] or 1 } end

---------------------------------------------------------------- title button (element 4)

-- 18 x 18, a 1-unit ACCENT 0.45 edge, corner 6, fill white 0.04 (hover ACCENT 0.22), an 11-unit glyph
-- (Media icon-<key>: gear, undock, orb, close, putback, grip, tri-right, tri-down, check) light, gold on hover.
-- b:SetIcon(key); b:SetTip(text) (the GameTooltip line; nil: none).
function CC:NewTitleButton(parent, icon, tipText)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b.box = NewBox(b, 6)
    b.box.fillC = { 1, 1, 1, 0.04 }
    b.box.edgeC = { accent = 0.45 }
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(11, 11)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.tip = tipText
    function b.SetIcon(wd, key)
        wd.iconKey = key
        wd.icon:SetTexture(MEDIA .. "icon-" .. key)
    end
    function b.SetTip(wd, text) wd.tip = text end
    function b.Paint(wd)
        wd.box.fillC = wd.hover and { accent = 0.22 } or { 1, 1, 1, 0.04 }
        PaintBox(wd.box)
        local c = wd.hover and LC.gold or LC.light
        wd.icon:SetVertexColor(c[1], c[2], c[3], 1)
    end
    function b.Restyle(wd)
        wd.box.fillC = wd.box.fillC or { 1, 1, 1, 0.04 }
        DrawBox(wd.box)
        wd:Paint()
    end
    b:SetIcon(icon)
    b:SetScript("OnEnter", function(wd)
        Hover(wd, true)
        wd:Paint()
        if wd.tip then
            GameTooltip:SetOwner(wd, "ANCHOR_TOP")
            GameTooltip:SetText(wd.tip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(wd)
        Hover(wd, false)
        wd:Paint()
        if wd.tip then GameTooltip:Hide() end
    end)
    b:HookScript("OnSizeChanged", function(wd) DrawBox(wd.box) end)
    return Kit(b)
end

---------------------------------------------------------------- in-part button (element 12)

-- The `.btn`: 16 tall, 8 padding, a 1-unit gold-brown edge, a red gradient fill, corner 8, gold small text,
-- brighter on hover, faded when disabled. width nil: fits its text (+ 16). b:SetText(text).
function CC:NewButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 16, 16)
    b.fixedWidth = width
    b.box = NewBox(b, 8)
    b.box.fillC, b.box.edgeC = BTN.bottom, BTN.edge
    b.fade = NewShape(b, "BACKGROUND", 2)
    b.label = KitText(b, "GameFontNormalSmall")
    b.label:SetJustifyH("CENTER")
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- the label never draws past the button: one line, as wide as the button inside its 8 padding, the game
    -- cutting what does not fit with an ellipsis
    function b.FitLabel(wd)
        local w = math.max(1, (wd:GetWidth() or 0) - 16)
        if wd.label:GetWidth() ~= w then wd.label:SetWidth(w) end
    end
    function b.Fit(wd)
        if not wd.fixedWidth then
            wd.label:SetWidth(0)   -- measured free, so a width set before does not cut what it measures
            wd:SetWidth(math.floor(TextWidth(wd.label) + 16 + 0.5))
        end
        wd:FitLabel()
    end
    -- (closures over b: these replace the Button's own SetText / GetText)
    function b.SetText(_, t)
        b.label:SetText(t or "")
        b:Fit()
    end
    function b.GetText() return b.label:GetText() end
    function b.Paint(wd)
        local k = wd.hover and 1.3 or 1
        wd.box.fillC = Brighter(BTN.bottom, k)
        wd.box.edgeC = Brighter(BTN.edge, k)
        PaintBox(wd.box)
        TintShape(wd.fade, Brighter(BTN.top, k))
        local c = wd.hover and Brighter(LC.gold, 1.3) or LC.gold
        wd.label:SetTextColor(c[1], c[2], c[3], 1)
        wd:SetAlpha(wd:IsEnabled() and 1 or 0.45)
    end
    function b.Restyle(wd)
        wd.box.fillC = wd.box.fillC or BTN.bottom
        wd.box.edgeC = wd.box.edgeC or BTN.edge
        DrawBox(wd.box)
        local square = KitSquare()
        DrawShape(wd.fade, wd, "fade", square and 8 or FitRadius(wd, 8), 0, square, nil, true)
        wd:Fit()
        wd:Paint()
    end
    b:SetScript("OnEnter", function(wd) Hover(wd, true); wd:Paint() end)
    b:SetScript("OnLeave", function(wd) Hover(wd, false); wd:Paint() end)
    b:SetScript("OnEnable", function(wd) wd:Paint() end)
    b:SetScript("OnDisable", function(wd) wd:Paint() end)
    b:HookScript("OnSizeChanged", function(wd)
        wd:FitLabel()
        DrawBox(wd.box)
        local square = KitSquare()
        DrawShape(wd.fade, wd, "fade", square and 8 or FitRadius(wd, 8), 0, square, nil, true)
    end)
    b.label:SetText(text or "")
    b:FitLabel()
    return Kit(b)
end

---------------------------------------------------------------- choice row (element 14 `.seg2`)

local function Pair(item)
    if type(item) ~= "table" then return item, tostring(item) end
    local value = item.value
    if value == nil then value = item.key end
    if value == nil then value = item[1] end
    return value, item.label or item[2] or tostring(value), item.lead or item[3]
end

-- Equal buttons, gap 3, 16 tall: dim 10 text, fill white 0.04, a 1-unit ACCENT 0.3 edge, corner 6; the chosen
-- one gold on ACCENT 0.2. choices = { { value, label }, ... }; a click calls set(value). row:Refresh() reads
-- get(); row:SetChoices(list); row:SetWidth lays them out again.
function CC:NewChoiceRow(parent, width, choices, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width or 200, 16)
    row.buttons, row.get, row.set = {}, get, set
    local function PaintSeg(b)
        b.box.fillC = b.on and { accent = 0.2 } or { 1, 1, 1, 0.04 }
        PaintBox(b.box)
        local c = b.on and LC.gold or LC.dim
        b.text:SetTextColor(c[1], c[2], c[3], 1)
    end
    function row.Layout(wd)
        local n = #wd.choices
        if n == 0 then return end
        local w = ((wd:GetWidth() or 0) - 3 * (n - 1)) / n
        for i = 1, n do
            local b = wd.buttons[i]
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", wd, "TOPLEFT", (i - 1) * (w + 3), 0)
            b:SetSize(math.max(1, w), 16)
        end
    end
    function row.SetChoices(wd, list)
        wd.choices = type(list) == "table" and list or {}
        for i, item in ipairs(wd.choices) do
            local b = wd.buttons[i]
            if not b then
                b = CreateFrame("Button", nil, wd)
                b.box = NewBox(b, 6)
                b.box.fillC = { 1, 1, 1, 0.04 }
                b.box.edgeC = { accent = 0.3 }
                b.text = KitText(b, "GameFontHighlightSmall")
                b.text:SetJustifyH("CENTER")
                b.text:SetPoint("LEFT", b, "LEFT", 2, 0)
                b.text:SetPoint("RIGHT", b, "RIGHT", -2, 0)
                b:SetScript("OnClick", function(widget)
                    if row.set then row.set(widget.value) end
                    row:Refresh()
                end)
                b:HookScript("OnSizeChanged", function(widget) DrawBox(widget.box) end)
                wd.buttons[i] = b
            end
            local value, label = Pair(item)
            b.value = value
            b.text:SetText(label)
            b:Show()
        end
        for i = #wd.choices + 1, #wd.buttons do wd.buttons[i]:Hide() end
        wd:Layout()
        wd:Refresh()
    end
    function row.Refresh(wd)
        local v = wd.get and wd.get()
        for i = 1, #wd.choices do
            local b = wd.buttons[i]
            b.on = b.value == v
            PaintSeg(b)
        end
    end
    function row.Restyle(wd)
        for i = 1, #wd.choices do
            local b = wd.buttons[i]
            b.box.fillC = b.box.fillC or { 1, 1, 1, 0.04 }
            DrawBox(b.box)
            PaintSeg(b)
        end
    end
    row:HookScript("OnSizeChanged", function(wd) wd:Layout() end)
    row:SetChoices(choices)
    return Kit(row)
end

---------------------------------------------------------------- check (element 14 `.box`)

-- An 11 x 11 box (a 1-unit (0.50, 0.56, 0.66) edge, corner 3, fill (0.07, 0.07, 0.07)) with a green check,
-- its label 7 to the right in light text; the box and the label both toggle it (set(not get())).
-- check:Refresh(); check:SetText(label).
function CC:NewCheck(parent, label, get, set)
    local c = CreateFrame("Button", nil, parent)
    c:SetHeight(15)
    c.get, c.set = get, set
    c.square = CreateFrame("Frame", nil, c)
    c.square:SetSize(11, 11)
    c.square:SetPoint("LEFT", c, "LEFT", 0, 0)
    c.box = NewBox(c.square, 3)
    c.box.fillC = { 0.07, 0.07, 0.07, 1 }
    c.box.edgeC = { 0.50, 0.56, 0.66, 1 }
    c.mark = c.square:CreateTexture(nil, "ARTWORK")
    c.mark:SetSize(9, 9)
    c.mark:SetPoint("CENTER", c.square, "CENTER", 0, 0)
    c.mark:SetTexture(MEDIA .. "icon-check")
    c.mark:SetVertexColor(LC.ok[1], LC.ok[2], LC.ok[3], 1)
    c.label = KitText(c, "GameFontHighlightSmall", nil, LC.light)
    c.label:SetPoint("LEFT", c.square, "RIGHT", 7, 0)
    function c.SetText(_, t)   -- (a closure over c: it replaces the Button's own SetText)
        c.label:SetText(t or "")
        c:SetWidth(math.floor(18 + TextWidth(c.label) + 0.5))
    end
    function c.Refresh(wd) wd.mark:SetShown(wd.get and wd.get() and true or false) end
    function c.Restyle(wd)
        DrawBox(wd.box)
        wd:SetText(wd.label:GetText())
    end
    c:SetScript("OnClick", function(wd)
        if wd.set then wd.set(not (wd.get and wd.get())) end
        wd:Refresh()
    end)
    c:SetText(label)
    Kit(c)
    c:Refresh()
    return c
end

---------------------------------------------------------------- slider (element 14)

-- label (light) and value (fmt(v), light) on top, a thin track (white 0.1, 4 tall, corner 2) with an ACCENT
-- 10 x 10 round thumb, dim min and max under it; 38 tall. Drag the thumb or the track, or turn the mouse
-- wheel over it; the value keeps within min..max on the step, and set(v) is called when it changes.
-- slider:Refresh() reads get(); slider:SetValue(v) moves it without calling set; slider:GetValue().
local SLIDER_H, THUMB = 38, 10
function CC:NewSlider(parent, width, label, min, max, step, get, set, fmt)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(width or 180, SLIDER_H)
    s.min, s.max, s.step = min, max, (step and step > 0) and step or nil
    s.get, s.set = get, set
    s.fmt = fmt or function(v) return tostring(v) end
    s.label = KitText(s, "GameFontHighlightSmall", nil, LC.light)
    s.label:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
    s.label:SetText(label or "")
    s.valueText = KitText(s, "GameFontHighlightSmall", nil, LC.light)
    s.valueText:SetJustifyH("RIGHT")
    s.valueText:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, 0)
    s.track = CreateFrame("Frame", nil, s)
    s.track:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -14)
    s.track:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -14)
    s.track:SetHeight(12)
    s.track:EnableMouse(true)
    s.rail = CreateFrame("Frame", nil, s.track)
    s.rail:SetPoint("LEFT", s.track, "LEFT", 0, 0)
    s.rail:SetPoint("RIGHT", s.track, "RIGHT", 0, 0)
    s.rail:SetHeight(4)
    s.railBox = NewBox(s.rail, 2)
    s.railBox.fillC = { 1, 1, 1, 0.1 }
    s.thumb = CreateFrame("Frame", nil, s.track)
    s.thumb:SetSize(THUMB, THUMB)
    s.thumbBox = NewBox(s.thumb, 5)
    s.thumbBox.fillC = { accent = 1 }
    s.low = KitText(s, "GameFontHighlightSmall", nil, LC.dim)
    s.low:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", 0, 0)
    s.high = KitText(s, "GameFontHighlightSmall", nil, LC.dim)
    s.high:SetJustifyH("RIGHT")
    s.high:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 0, 0)
    s.value = min

    function s.Fix(wd, v)
        v = tonumber(v) or wd.min
        if wd.step then v = wd.min + math.floor((v - wd.min) / wd.step + 0.5) * wd.step end
        v = Clamp(v, wd.min, wd.max)
        return tonumber(string.format("%.4f", v))
    end
    function s.PlaceThumb(wd)
        local w = Width(wd.track) - THUMB
        local span = wd.max - wd.min
        local x = span > 0 and w > 0 and (wd.value - wd.min) / span * w or 0
        wd.thumb:ClearAllPoints()
        wd.thumb:SetPoint("LEFT", wd.track, "LEFT", x, 0)
    end
    function s.SetValue(wd, v, user)
        v = wd:Fix(v)
        local changed = v ~= wd.value
        wd.value = v
        wd.valueText:SetText(wd.fmt(v))
        wd:PlaceThumb()
        if user and changed and wd.set then wd.set(v) end
    end
    function s.GetValue(wd) return wd.value end
    function s.Refresh(wd)
        wd.low:SetText(wd.fmt(wd.min))
        wd.high:SetText(wd.fmt(wd.max))
        wd:SetValue(wd.get and wd.get() or wd.min)
    end
    function s.FromCursor(wd)
        local x = GetCursorPosition()
        local scale = wd.track:GetEffectiveScale() or 1
        local left, w = wd.track:GetLeft(), Width(wd.track) - THUMB
        if not left or w <= 0 or not x then return end
        local frac = Clamp((x / scale - left - THUMB / 2) / w, 0, 1)
        wd:SetValue(wd.min + frac * (wd.max - wd.min), true)
    end
    -- a drag always ends: the button's release, a mouse-up check each frame, or the slider hiding
    function s.StopDrag(wd)
        wd.dragging = nil
        wd.track:SetScript("OnUpdate", nil)
    end
    s.track:SetScript("OnMouseDown", function()
        s.dragging = true
        s:FromCursor()
        s.track:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then s:StopDrag() return end
            s:FromCursor()
        end)
    end)
    s.track:SetScript("OnMouseUp", function() s:StopDrag() end)
    s:SetScript("OnHide", function(wd) wd:StopDrag() end)
    -- no mouse wheel, as the game's sliders: the wheel scrolls the page under it (Settings' Looks), and a
    -- slider passing under the pointer while it scrolls must not change (the simulator check, 25 Nov)
    function s.Restyle(wd)
        DrawBox(wd.railBox)
        DrawBox(wd.thumbBox)
        wd:PlaceThumb()
    end
    s.track:HookScript("OnSizeChanged", function() s:PlaceThumb() end)
    Kit(s)
    s:Refresh()
    return s
end

---------------------------------------------------------------- dropdown (element 15)

local DROP_ROW, DROP_MAX = 16, 12
local dropList            -- the one list a dropdown opens (pop style), built on first use

local function CloseDropList()
    if dropList and dropList:IsShown() then dropList:Hide() end
end
CC.CloseDropList = CloseDropList

local function DropItems(d)
    local list = d.items
    if type(list) == "function" then
        local ok, got = pcall(list)
        list = ok and got or nil
    end
    return type(list) == "table" and list or {}
end

local function FillDropList()
    local l = dropList
    local d = l.owner
    if not d then return end
    local items = DropItems(d)
    local n = math.min(#items, DROP_MAX)
    l.offset = Clamp(l.offset or 0, 0, math.max(0, #items - n))
    local current = d.get and d.get()
    local width = d:GetWidth() or 120
    for i = 1, n do
        local row = l.rows[i]
        if not row then
            row = CreateFrame("Button", nil, l)
            row:SetHeight(DROP_ROW)
            row.hi = row:CreateTexture(nil, "BACKGROUND")
            row.hi:SetTexture(WHITE)
            row.hi:SetAllPoints(row)
            row.hi:Hide()
            CC:TintAccent(row.hi, 0.14)
            row.text = KitText(row, "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", row, "LEFT", 5, 0)
            row.text:SetPoint("RIGHT", row, "RIGHT", -5, 0)
            row:SetScript("OnEnter", function(widget) widget.hi:Show() end)
            row:SetScript("OnLeave", function(widget) widget.hi:Hide() end)
            row:SetScript("OnClick", function(widget)
                local owner = dropList.owner
                CloseDropList()
                if owner and owner.set then owner.set(widget.value) end
                if owner then owner:Refresh() end
            end)
            l.rows[i] = row
        end
        local value, label = Pair(items[i + l.offset])
        row.value = value
        row.text:SetText(label)
        local c = value == current and LC.gold or LC.light
        row.text:SetTextColor(c[1], c[2], c[3], 1)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", l, "TOPLEFT", 4, -4 - (i - 1) * DROP_ROW)
        row:SetWidth(math.max(1, width - 8 - (#items > n and 6 or 0)))
        row:Show()
    end
    for i = n + 1, #l.rows do l.rows[i]:Hide() end
    l:SetSize(width, math.max(1, n) * DROP_ROW + 8)
    -- more than fit: a thin thumb on the right shows where the list is
    if #items > n then
        local track = n * DROP_ROW
        local th = math.max(10, track * n / #items)
        l.thumb:ClearAllPoints()
        l.thumb:SetPoint("TOPRIGHT", l, "TOPRIGHT", -3, -4 - (track - th) * l.offset / (#items - n))
        l.thumb:SetHeight(th)
        l.thumb:Show()
    else
        l.thumb:Hide()
    end
end

local function BuildDropList()
    local l = CreateFrame("Frame", "CooldownCollaboratorDropList", UIParent, CC.BackdropTemplate)
    l:SetFrameStrata("FULLSCREEN_DIALOG")
    l:SetFrameLevel(20)
    l:SetClampedToScreen(true)
    l:EnableMouse(true)
    l:EnableMouseWheel(true)
    l.rows = {}
    CC:RoundLook(l, 0.33, 0.64, 1, CC.LOOK_POP_FILL[1], CC.LOOK_POP_FILL[2], CC.LOOK_POP_FILL[3], CC.LOOK_POP_FILL[4])
    CC:SetLookRadius(l, 10)   -- the gear pop-ups' corner
    l.thumb = l:CreateTexture(nil, "ARTWORK")
    l.thumb:SetTexture(WHITE)
    l.thumb:SetWidth(3)
    l.thumb:SetVertexColor(0.23, 0.29, 0.40, 1)
    -- a click anywhere else closes it: a see-through catcher under it, over everything else
    l.catcher = CreateFrame("Frame", nil, UIParent)
    l.catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    l.catcher:SetFrameLevel(19)
    l.catcher:SetAllPoints(UIParent)
    l.catcher:EnableMouse(true)
    l.catcher:SetScript("OnMouseDown", CloseDropList)
    l.catcher:Hide()
    l:SetScript("OnMouseWheel", function(wd, delta)
        wd.offset = (wd.offset or 0) - (delta or 0)
        FillDropList()
    end)
    l:SetScript("OnHide", function(wd)
        wd.catcher:Hide()
        wd.owner = nil
    end)
    -- Escape closes the list alone, not the window it opened from (that one is in UISpecialFrames): the list
    -- takes Escape and lets every other key through (DropListKeys)
    l:SetScript("OnKeyDown", function(wd, key)
        if key ~= "ESCAPE" then return end
        if not InCombatLockdown() then
            wd:SetPropagateKeyboardInput(false)
            wd.keysPass = false
        end
        CloseDropList()
    end)
    l:Hide()
    dropList = l
    CC.dropList = l
end

-- The list's keys as it opens: every key but Escape goes on to the game. SetPropagateKeyboardInput is restricted
-- on every client (each one's SimpleFrameAPIDocumentation: HasRestrictions), so it is set only out of combat;
-- opened in a fight, the list takes keys only if they already pass through (then Escape also reaches the
-- window under it, as before).
local function DropListKeys(l)
    if not InCombatLockdown() then
        l:SetPropagateKeyboardInput(true)
        l.keysPass = true
    end
    l:EnableKeyboard(l.keysPass and true or false)
end

local function OpenDropList(d)
    if not dropList then BuildDropList() end
    local l = dropList
    if l:IsShown() and l.owner == d then
        CloseDropList()
        return
    end
    CloseDropList()
    l.owner = d
    l.offset = 0
    local items, current = DropItems(d), d.get and d.get()
    for i, item in ipairs(items) do
        if Pair(item) == current then l.offset = math.max(0, i - DROP_MAX) break end
    end
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -2)
    FillDropList()
    DropListKeys(l)
    l.catcher:Show()
    l:Show()
end

-- A field like `.pe-sel` (fill black 0.45, a 1-unit ACCENT 0.35 edge, corner 6, light text, a small down
-- triangle), 20 tall, opening a CDC-drawn list in the gear pop-ups' style: a pick calls set(value) and closes
-- it, as Escape and a click elsewhere do. items = { { value, label }, ... } or a function returning them.
-- d:Refresh() shows get()'s label; d:SetItems(items).
function CC:NewDropdown(parent, width, items, get, set)
    local d = CreateFrame("Button", nil, parent)
    d:SetSize(width or 150, 20)
    d.items, d.get, d.set = items, get, set
    d.box = NewBox(d, 6)
    d.box.fillC = { 0, 0, 0, 0.45 }
    d.box.edgeC = { accent = 0.35 }
    d.text = KitText(d, "GameFontHighlightSmall", nil, LC.light)
    d.text:SetPoint("LEFT", d, "LEFT", 5, 0)
    d.text:SetPoint("RIGHT", d, "RIGHT", -16, 0)
    d.arrow = d:CreateTexture(nil, "ARTWORK")
    d.arrow:SetSize(8, 8)
    d.arrow:SetPoint("RIGHT", d, "RIGHT", -5, 0)
    d.arrow:SetTexture(MEDIA .. "icon-tri-down")
    d.arrow:SetVertexColor(LC.dim[1], LC.dim[2], LC.dim[3], 1)
    function d.SetItems(wd, list)
        wd.items = list
        wd:Refresh()
    end
    function d.Refresh(wd)
        local v = wd.get and wd.get()
        local label = v ~= nil and tostring(v) or ""
        for _, item in ipairs(DropItems(wd)) do
            local value, l = Pair(item)
            if value == v then label = l break end
        end
        wd.text:SetText(label)
        if dropList and dropList.owner == wd and dropList:IsShown() then FillDropList() end
    end
    function d.Restyle(wd) DrawBox(wd.box) end
    d:SetScript("OnClick", function(wd) OpenDropList(wd) end)
    d:SetScript("OnHide", function(wd) if dropList and dropList.owner == wd then CloseDropList() end end)
    d:HookScript("OnSizeChanged", function(wd) DrawBox(wd.box) end)
    Kit(d)
    d:Refresh()
    return d
end

---------------------------------------------------------------- grip (element 10)

-- A 16-wide grey ⇱ glyph (Media icon-grip, dim), gold with an ACCENT 0.14 fill on hover; registered for a left
-- drag (the lanes set its drag and click).
function CC:NewGrip(parent)
    local g = CreateFrame("Button", nil, parent)
    g:SetSize(16, 16)
    g.box = NewBox(g, 6)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(11, 11)
    g.icon:SetPoint("CENTER", g, "CENTER", 0, 0)
    g.icon:SetTexture(MEDIA .. "icon-grip")
    g:RegisterForDrag("LeftButton")
    function g.Paint(wd)
        wd.box.fillC = wd.hover and { accent = 0.14 } or nil
        DrawBox(wd.box)
        local c = wd.hover and LC.gold or LC.dim
        wd.icon:SetVertexColor(c[1], c[2], c[3], 1)
    end
    function g.Restyle(wd) wd:Paint() end
    g:SetScript("OnEnter", function(wd) Hover(wd, true); wd:Paint() end)
    g:SetScript("OnLeave", function(wd) Hover(wd, false); wd:Paint() end)
    g:HookScript("OnSizeChanged", function(wd) DrawBox(wd.box) end)
    return Kit(g)
end

---------------------------------------------------------------- text tabs (element 9)

local TAB_H, TAB_GAP, TAB_PAD = 18, 2, 7

-- One row of text tabs that wraps (gap 2): padding 2 x 7, dim text; the chosen tab gold on ACCENT 0.18 with
-- rounded top corners (7); leader tabs pale gold; a 1-unit ACCENT 0.35 line under the rows; strip.grip (a
-- CC:NewGrip) at the first row's right end (hide it to give the row its room). strip:SetTabs({ { key, label,
-- lead }, ... }); strip:Select(key) (no callback); strip:SetOnSelect(fn) (a click: Select, then fn(key));
-- strip:Layout(width) places them, more rows only when they don't fit, and returns the height.
function CC:NewTextTabs(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(100, TAB_H + 1)
    s.tabs, s.list = {}, {}
    s.line = s:CreateTexture(nil, "BORDER")
    s.line:SetTexture(WHITE)
    s.line:SetHeight(1)
    s.line:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", 0, 0)
    s.line:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 0, 0)
    CC:TintAccent(s.line, 0.35)
    s.grip = CC:NewGrip(s)
    s.grip:SetSize(16, TAB_H)
    local function PaintTab(t)
        t.box.fillC = t.on and { accent = 0.18 } or nil
        DrawBox(t.box)
        local c = t.on and LC.gold or (t.lead and LC.lead or LC.dim)
        t.text:SetTextColor(c[1], c[2], c[3], 1)
    end
    function s.SetTabs(wd, list)
        wd.list = type(list) == "table" and list or {}
        for i, item in ipairs(wd.list) do
            local t = wd.tabs[i]
            if not t then
                t = CreateFrame("Button", nil, wd)
                t:SetHeight(TAB_H)
                t.box = NewBox(t, 7)
                t.box.flush = "bottom"
                t.text = KitText(t, "GameFontHighlightSmall")
                t.text:SetPoint("LEFT", t, "LEFT", TAB_PAD, 0)
                t:SetScript("OnClick", function(widget)
                    s:Select(widget.key)
                    if s.onSelect then s.onSelect(widget.key) end
                end)
                t:HookScript("OnSizeChanged", function(widget) PaintTab(widget) end)
                wd.tabs[i] = t
            end
            local key, label, lead = Pair(item)
            t.key, t.lead = key, lead and true or false
            t.text:SetText(label)
            t:Show()
        end
        for i = #wd.list + 1, #wd.tabs do wd.tabs[i]:Hide() end
        wd:Select(wd.selected)
    end
    function s.Select(wd, key)
        wd.selected = key
        for i = 1, #wd.list do
            local t = wd.tabs[i]
            t.on = key ~= nil and t.key == key
            PaintTab(t)
        end
    end
    function s.SetOnSelect(wd, fn) wd.onSelect = fn end
    function s.Layout(wd, width)
        width = width or wd:GetWidth() or 100
        -- a strip in a styled window (wd.textScaled: the panel's, the main panel's) grows with the Looks' text
        -- size, as its tabs' text does; Settings' strips keep theirs, as their text does
        local tabH = wd.textScaled and CC:TextH(TAB_H) or TAB_H
        wd.grip:SetHeight(tabH)
        local gripRoom = wd.grip:IsShown() and (16 + TAB_GAP) or 0
        local x, row = 0, 0
        for i = 1, #wd.list do
            local t = wd.tabs[i]
            local w = math.floor(TextWidth(t.text) + 2 * TAB_PAD + 0.5)
            local room = width - (row == 0 and gripRoom or 0)
            if x > 0 and x + w > room then
                x, row = 0, row + 1
            end
            t:SetSize(w, tabH)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", wd, "TOPLEFT", x, -row * (tabH + TAB_GAP))
            x = x + w + TAB_GAP
        end
        wd.grip:ClearAllPoints()
        wd.grip:SetPoint("TOPRIGHT", wd, "TOPRIGHT", 0, 0)
        wd.rows = row + 1
        local h = wd.rows * tabH + row * TAB_GAP + 1
        wd:SetSize(width, h)
        return h
    end
    function s.Restyle(wd)
        for i = 1, #wd.list do PaintTab(wd.tabs[i]) end
        if wd.list[1] then wd:Layout(wd:GetWidth()) end
    end
    return Kit(s)
end

---------------------------------------------------------------- scroll (element 15)

local BAR_W = 6

-- A scroll frame whose content is scroll.child (its width follows the frame's, less the bar while it shows),
-- with the thin bar: no track, a (0.23, 0.29, 0.40) thumb 6 wide, corner 3, shown only when the content is
-- taller than the view. Mouse wheel and thumb drag. scroll:SetContentHeight(h); scroll:SetScroll(y).
function CC:NewScroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf.child = CreateFrame("Frame", nil, sf)
    sf.child:SetSize(1, 1)
    sf:SetScrollChild(sf.child)
    sf.offset, sf.contentH = 0, 0
    sf.bar = CreateFrame("Frame", nil, sf)
    sf.bar:SetWidth(BAR_W)
    sf.bar:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, 0)
    sf.bar:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 0, 0)
    sf.thumb = CreateFrame("Frame", nil, sf.bar)
    sf.thumb:SetWidth(BAR_W)
    sf.thumb:EnableMouse(true)
    sf.thumbBox = NewBox(sf.thumb, 3)
    sf.thumbBox.fillC = { 0.23, 0.29, 0.40, 1 }
    function sf.MaxScroll(wd) return math.max(0, wd.contentH - (wd:GetHeight() or 0)) end
    function sf.UpdateBar(wd)
        local view, max = wd:GetHeight() or 0, wd:MaxScroll()
        local over = max > 0.5
        wd.bar:SetShown(over)
        wd.child:SetWidth(math.max(1, (wd:GetWidth() or 0) - (over and (BAR_W + 2) or 0)))
        if not over then return end
        local th = math.max(16, view * view / math.max(1, wd.contentH))
        wd.thumb:SetHeight(th)
        wd.thumb:ClearAllPoints()
        wd.thumb:SetPoint("TOPRIGHT", wd.bar, "TOPRIGHT", 0, -(view - th) * wd.offset / max)
    end
    function sf.SetScroll(wd, y)
        wd.offset = Clamp(y or 0, 0, wd:MaxScroll())
        wd:SetVerticalScroll(wd.offset)
        wd:UpdateBar()
    end
    function sf.SetContentHeight(wd, h)
        wd.contentH = math.max(0, h or 0)
        wd.child:SetHeight(math.max(1, wd.contentH))
        wd:SetScroll(wd.offset)
    end
    function sf.StopDrag(wd)
        wd.dragFrom = nil
        wd.thumb:SetScript("OnUpdate", nil)
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(wd, delta) wd:SetScroll(wd.offset - (delta or 0) * 20) end)
    -- a drag always ends: the button's release, a mouse-up check each frame, or the frame hiding
    sf.thumb:SetScript("OnMouseDown", function()
        local _, y = GetCursorPosition()
        sf.dragFrom = { y or 0, sf.offset }
        sf.thumb:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then sf:StopDrag() return end
            local _, cy = GetCursorPosition()
            local scale = sf:GetEffectiveScale() or 1
            local view = sf:GetHeight() or 0
            local room = view - (sf.thumb:GetHeight() or 0)
            if room <= 0 then return end
            local dy = ((sf.dragFrom[1] - (cy or 0)) / scale)
            sf:SetScroll(sf.dragFrom[2] + dy * sf:MaxScroll() / room)
        end)
    end)
    sf.thumb:SetScript("OnMouseUp", function() sf:StopDrag() end)
    sf:SetScript("OnHide", function(wd) wd:StopDrag() end)
    sf:HookScript("OnSizeChanged", function(wd) wd:SetScroll(wd.offset) end)
    function sf.Restyle(wd) DrawBox(wd.thumbBox) end
    sf.thumb:HookScript("OnSizeChanged", function() DrawBox(sf.thumbBox) end)
    return Kit(sf)
end

---------------------------------------------------------------- badge (element 13)

-- min 14 x 14, corner 7, (0.85, 0.19, 0.16), white 9 text. badge:SetCount(n) (nil or 0 hides it);
-- badge:SetText(text).
function CC:NewBadge(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(14, 14)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 5)
    b.box = NewBox(b, 7)
    b.box.fillC = { 0.85, 0.19, 0.16, 1 }
    b.text = KitText(b, "GameFontHighlightSmall", 9, { 1, 1, 1 })
    b.text:SetJustifyH("CENTER")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    function b.SetText(wd, t)
        wd.text:SetText(t or "")
        wd:SetWidth(math.max(14, math.floor(TextWidth(wd.text) + 6 + 0.5)))
    end
    function b.SetCount(wd, n)
        if not n or n == 0 then
            wd:Hide()
            return
        end
        wd:SetText(tostring(n))
        wd:Show()
    end
    function b.Restyle(wd) DrawBox(wd.box) end
    b:HookScript("OnSizeChanged", function(wd) DrawBox(wd.box) end)
    return Kit(b)
end

---------------------------------------------------------------- edge tab (element 6)

-- Part of the frame: the window's fill and ACCENT edge, no edge on the side it meets (flush), outer corners 9,
-- hover fill (0.10, 0.14, 0.25). side "left": 19 x 66, "CDC" in gold written up its length (Media word-cdc:
-- FontString:SetRotation is not used, it could not be confirmed on every client), its badge at (+9, +7) off
-- the top right. side "right": the left one mirrored, for a panel on the right edge (the tab on the panel's
-- left, screen-inner side): 19 x 66, "CDC" read bottom to top as on the left, no edge on its right side (the
-- side against the panel), its badge at (-9, +7) off the top left. side "top": 20 tall, 14 padding,
-- tab:SetLabel(caps text) in gold, tab:SetNext(text, late) in light text (red when late), its badge at (+9, -6).
-- side "up": a tab standing on a bottom-docked panel's top edge (the board's tab mirrored): horizontal "CDC"
-- in gold (tab:SetLabel to change it), 14 padding, upper corners 9, no edge on its bottom side; 22 tall: 20
-- above the panel and t.reach (2) units into it, its fill opaque so the panel's edge and inner line don't show
-- through (the look board's s-up tab); its badge at (+9, +7) off the top right. tab:SetBadge(n). The lane
-- places it: left / top / right overlap the window's edge by its Edge size; "up" with its bottom t.reach units
-- below the panel's top.
local TAB_SIDES = { left = "left", right = "right", top = "top", up = "up" }
local TAB_FLUSH = { left = "left", right = "right", top = "top", up = "bottom" }
function CC:NewEdgeTab(parent, side)
    side = TAB_SIDES[side] or "left"
    local t = CreateFrame("Button", nil, parent or UIParent, CC.BackdropTemplate)
    t.side = side
    CC:StylePanelFrame(t, CC.ACCENT_BLUE[1], CC.ACCENT_BLUE[2], CC.ACCENT_BLUE[3])
    CC:SetPanelFrameFlush(t, TAB_FLUSH[side])
    CC:SetLookRadius(t, 9)
    t.badge = CC:NewBadge(t)
    t.badge:Hide()
    if side == "left" or side == "right" then
        t:SetSize(19, 66)
        t.word = t:CreateTexture(nil, "ARTWORK")
        t.word:SetSize(8, 32)
        t.word:SetPoint("CENTER", t, "CENTER", 0, 0)
        t.word:SetTexture(MEDIA .. "word-cdc")
        t.word:SetVertexColor(LC.gold[1], LC.gold[2], LC.gold[3], 1)
        if side == "left" then t.badge:SetPoint("TOPRIGHT", t, "TOPRIGHT", 9, 7)
        else t.badge:SetPoint("TOPLEFT", t, "TOPLEFT", -9, 7) end
    else
        t:SetHeight(side == "up" and 22 or 20)
        t.label = KitText(t, "GameFontNormalSmall", nil, LC.gold)
        if side == "up" then
            t.reach = 2
            local w = CC.LOOK_WINDOW_FILL
            if t.cdcLook then
                t.cdcLook.bg = { w[1], w[2], w[3], 1 }
                t:SetBackdrop(CC.ROUND_LOOK)
            end
            -- the label centered in the 20 units above the panel
            t.label:SetPoint("LEFT", t, "LEFT", 14, t.reach / 2)
            t.badge:SetPoint("TOPRIGHT", t, "TOPRIGHT", 9, 7)
        else
            t.label:SetPoint("LEFT", t, "LEFT", 14, 0)
            t.nextText = KitText(t, "GameFontHighlightSmall", nil, LC.light)
            t.nextText:SetPoint("LEFT", t.label, "RIGHT", 6, 0)
            t.badge:SetPoint("TOPRIGHT", t, "TOPRIGHT", 9, -6)
        end
    end
    function t.Fit(wd)
        if wd.side ~= "top" and wd.side ~= "up" then return end
        local w = 14 + TextWidth(wd.label) + 14
        if wd.nextText and wd.nextText:IsShown() and (wd.nextText:GetText() or "") ~= "" then w = w + 6 + TextWidth(wd.nextText) end
        wd:SetWidth(math.floor(w + 0.5))
    end
    function t.SetLabel(wd, text)
        wd.labelText = text
        if wd.label then
            wd.label:SetText(text or "")
            wd:Fit()
        end
    end
    function t.SetNext(wd, text, late)
        if not wd.nextText then return end
        wd.nextText:SetText(text or "")
        local c = late and LC.warn or LC.light
        wd.nextText:SetTextColor(c[1], c[2], c[3], 1)
        wd.nextText:SetShown(text ~= nil and text ~= "")
        wd:Fit()
    end
    function t.SetBadge(wd, n) wd.badge:SetCount(n) end
    function t.Restyle(wd) wd:Fit() end
    t:SetScript("OnEnter", function(wd) CC:SetLookHover(wd, 0.10, 0.14, 0.25) end)
    t:SetScript("OnLeave", function(wd) CC:SetLookHover(wd, nil) end)
    if side == "up" then t:SetLabel(L["CDC"]) end
    return Kit(t)
end

---------------------------------------------------------------- edge glow (pass 7, 1 C)

-- While the panel is dragged, the edge it would dock on glows: a 4 unit ACCENT 0.6 strip on UIParent.
-- glow:ShowAlong(side, from, to): side "left" | "right" | "top" | "bottom" of the screen, from / to the stretch
-- along it in UIParent units (left / right: from the screen's top down; top / bottom: from the left; nil: the
-- whole edge). glow:Hide(). Pure placement on CDC's own frame; the caller keeps it out of combat lockdown rules
-- as it does its own frames.
CC.EDGE_GLOW = 4
function CC:NewEdgeGlow()
    local g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("HIGH")
    g:EnableMouse(false)
    g.tex = g:CreateTexture(nil, "ARTWORK")
    g.tex:SetAllPoints(g)
    g.tex:SetTexture(WHITE)
    CC:TintAccent(g.tex, 0.6)
    g:Hide()
    function g.ShowAlong(wd, side, from, to)
        local uw, uh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        local n = CC.EDGE_GLOW
        wd:ClearAllPoints()
        if side == "left" or side == "right" then
            local a, b = from or 0, to or uh
            wd:SetSize(n, math.max(1, b - a))
            wd:SetPoint(side == "left" and "TOPLEFT" or "TOPRIGHT", UIParent, side == "left" and "TOPLEFT" or "TOPRIGHT", 0, -a)
        else
            local a, b = from or 0, to or uw
            wd:SetSize(math.max(1, b - a), n)
            wd:SetPoint(side == "top" and "TOPLEFT" or "BOTTOMLEFT", UIParent, side == "top" and "TOPLEFT" or "BOTTOMLEFT", a, 0)
        end
        wd.side, wd.from, wd.to = side, from, to
        wd:Show()
    end
    return g
end

---------------------------------------------------------------- the action bars' rect (pass 7, the bottom dock)

-- The game's bottom row of bars, read from Blizzard's own frames (wow-ui-source live, classic, classic_anniversary,
-- classic_era at 12.1.5 / 5.5.4 / 2.5.6 / 1.15.9, and Forever 1.60.1's own Interface): every client has
-- MainActionBar (Blizzard_ActionBar Mainline/ or Classic/MainActionBar.xml), MultiBarBottomLeft and
-- MultiBarBottomRight (Shared/MultiActionBars.xml), MicroMenuContainer (Blizzard_MicroMenu Mainline/ or
-- Classic/MicroMenuContainer.xml) and BagsBar (Blizzard_MainMenuBarBagButtons Mainline/ or Classic/
-- MainMenuBarBagButtons.xml), all parented to UIParent; the Classic family (Era, TBC, MoP) also has MainMenuBar
-- (Classic/MainMenuBar.xml, the bar's art, shown as the end caps) and its child MainMenuBarArtFrame. The row is
-- the union of those that are shown with their bottom in the bottom 35% of the screen (Edit Mode puts them
-- anywhere: Forever's Modern layout has the main bar left of the center line and the micro menu and bags beside
-- it). MicroButtonAndBagsBar is left out: an empty 232 x 80 anchor frame at the bottom right on every client (no
-- art), which the micro menu and bags are only placed on in some layouts. Returns left, right, top in UIParent
-- units. None found or shown (or ElvUI / Bartender hide them): the center third of the screen's width, 90 tall.
-- Pure reads (rects, shown), safe in combat; each frame is read inside a pcall, so a hidden value or a missing
-- method only drops that frame.
local BAR_FRAMES = { "MainActionBar", "MainMenuBar", "MainMenuBarArtFrame", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MicroMenuContainer", "BagsBar" }
CC.ACTION_BAR_FRAMES = BAR_FRAMES
CC.ACTION_BARS_FALLBACK_H = 90

-- A frame by global name, or by a path of keys from a global ({ "MainActionBar", "EndCaps", "LeftEndCap" }).
local function BarFrame(name)
    if type(name) ~= "table" then return rawget(_G, name) end
    local f = rawget(_G, name[1])
    for i = 2, #name do
        if type(f) ~= "table" then return nil end
        f = rawget(f, name[i])
    end
    return f
end

-- The main bar's end caps (the gryphons) hang outside its frame; shown, they are part of the bars' row too.
-- Mainline family (Retail, Forever): MainActionBar.EndCaps (Blizzard_ActionBar/Mainline/MainActionBar.xml,
-- MainMenuBarEndCaps); the Classic family's MainMenuBar art keeps its caps inside MainMenuBar's own rect.
local BAR_END_CAPS = { { "MainActionBar", "EndCaps", "LeftEndCap" }, { "MainActionBar", "EndCaps", "RightEndCap" } }

local function BarRect(name, uh, us)
    local f = BarFrame(name)
    if type(f) ~= "table" or type(f.IsVisible) ~= "function" then return nil end
    local ok, l, r, t, b = pcall(function()
        if not f:IsVisible() then return nil end
        local fl, fr, ft, fb = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
        if type(fl) ~= "number" or type(fr) ~= "number" or type(ft) ~= "number" or type(fb) ~= "number" then return nil end
        local k = f:GetEffectiveScale() / us
        fl, fr, ft, fb = fl * k, fr * k, ft * k, fb * k
        if fr - fl < 1 or ft - fb < 1 or fb > uh * 0.35 then return nil end
        return fl, fr, ft, fb
    end)
    if not ok or not l then return nil end
    return l, r, t, b
end

function CC:ActionBarsRect()
    local uw, uh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
    local us = UIParent:GetEffectiveScale() or 1
    if us <= 0 then us = 1 end
    local left, right, top
    local names = {}
    for _, name in ipairs(BAR_FRAMES) do names[#names + 1] = name end
    for _, path in ipairs(BAR_END_CAPS) do names[#names + 1] = path end
    for _, name in ipairs(names) do
        local l, r, t = BarRect(name, uh, us)
        if l then
            if left then
                left, right, top = math.min(left, l), math.max(right, r), math.max(top, t)
            else
                left, right, top = l, r, t
            end
        end
    end
    if left then return left, right, top end
    return uw / 3, uw * 2 / 3, CC.ACTION_BARS_FALLBACK_H
end

---------------------------------------------------------------- color swatch

-- Open the game's color picker on r, g, b: onChange(r, g, b) as the color moves and on Okay, onCancel() on
-- Cancel or Escape. Every client (Retail 12.x, MoP 5.5, TBC 2.5, Era 1.15, Forever 1.60) has
-- ColorPickerFrame:SetupColorPickerAndShow(info) (swatchFunc, cancelFunc(previousValues), hasOpacity, r, g,
-- b); the old fields (func, cancelFunc, previousValues, SetColorRGB, Show) are the fallback. GetColorRGB is
-- the ColorSelect's own on the Classic family and the mixin's on Retail.
function CC:OpenColorPicker(r, g, b, onChange, onCancel)
    local cpf = rawget(_G, "ColorPickerFrame")
    if type(cpf) ~= "table" then return false end
    local function Changed()
        local ok, nr, ng, nb = pcall(cpf.GetColorRGB, cpf)
        if ok and type(nr) == "number" then onChange(nr, ng, nb) end
    end
    local function Cancel() onCancel() end
    if type(cpf.SetupColorPickerAndShow) == "function" then
        cpf:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = Changed,
            opacityFunc = function() end, cancelFunc = Cancel })
    else
        cpf:Hide()
        cpf.hasOpacity = false
        cpf.func, cpf.swatchFunc, cpf.opacityFunc, cpf.cancelFunc = Changed, Changed, nil, Cancel
        cpf.previousValues = { r, g, b }
        cpf:SetColorRGB(r, g, b)
        cpf:Show()
    end
    return true
end

-- A 16 x 16 swatch of get()'s color (r, g, b), a 1-unit ACCENT 0.35 edge, corner 3; a click opens the game's
-- color picker: set(r, g, b) as it moves, the old color back on Cancel. swatch:Refresh().
function CC:NewColorSwatch(parent, get, set)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(16, 16)
    s.get, s.set = get, set
    s.box = NewBox(s, 3)
    s.box.edgeC = { accent = 0.35 }
    s.box.fillC = { 1, 1, 1, 1 }
    function s.Refresh(wd)
        local r, g, b = 1, 1, 1
        if wd.get then r, g, b = wd.get() end
        wd.box.fillC = { r or 1, g or 1, b or 1, 1 }
        PaintBox(wd.box)
    end
    function s.Restyle(wd)
        DrawBox(wd.box)
        wd:Refresh()
    end
    s:SetScript("OnClick", function(wd)
        local r, g, b = 1, 1, 1
        if wd.get then r, g, b = wd.get() end
        CC:OpenColorPicker(r, g, b, function(nr, ng, nb)
            if wd.set then wd.set(nr, ng, nb) end
            wd:Refresh()
        end, function()
            if wd.set then wd.set(r, g, b) end
            wd:Refresh()
        end)
    end)
    s:HookScript("OnSizeChanged", function(wd) DrawBox(wd.box) end)
    return Kit(s)
end

---------------------------------------------------------------- header line (element 7, optional)

-- The fold header's top line: 1 unit of ACCENT 0.2 along parent's top edge.
function CC:NewHeaderLine(parent)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetTexture(WHITE)
    t:SetHeight(1)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    return CC:TintAccent(t, 0.2)
end

---------------------------------------------------------------- rounded fill

-- A rounded box of one color (the Media disc nine-slices), for a row's hover, a picked band or a track:
-- CC:NewRoundFill(parent, layer, sublayer, radius) -> fill. Its pieces are textures on parent's own layer (on
-- a Button's HIGHLIGHT layer it shows only under the mouse); fill itself is a frame with no art that places
-- them, so fill:SetPoint / SetAllPoints / ClearAllPoints / SetSize work as on any region. fill:SetColor(r, g,
-- b, a); fill:TintAccent(alpha) (ACCENT at that alpha, following the Looks); fill:SetShown / Show / Hide /
-- IsShown show or hide the pieces. The corner fits the box (half its smaller side at most); square in the
-- Square and Thin styles and under ElvUI, as the kit's other widgets.
function CC:NewRoundFill(parent, layer, sublayer, radius)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f.radius = radius or 6
    f.fillC = { 1, 1, 1, 1 }
    f.on = true
    f.shape = NewShape(parent, layer or "BACKGROUND", sublayer)
    function f.Paint(wd) TintShape(wd.shape, BoxRGBA(wd.fillC)) end
    function f.Restyle(wd)
        local square = KitSquare()
        DrawShape(wd.shape, wd, "fill", square and wd.radius or FitRadius(wd, wd.radius), 0, square, nil, wd.on)
        wd:Paint()
    end
    function f.SetColor(wd, r, g, b, a)
        wd.fillC = { r, g, b, a or 1 }
        wd:Paint()
    end
    function f.TintAccent(wd, alpha)
        wd.fillC = { accent = alpha or 1 }
        wd:Paint()
    end
    -- (closures over f: these replace the frame's own; the frame stays shown, its pieces show or hide)
    function f.SetShown(_, on)
        on = on and true or false
        if f.on == on then return end
        f.on = on
        f:Restyle()
    end
    function f.Show() f:SetShown(true) end
    function f.Hide() f:SetShown(false) end
    function f.IsShown() return f.on end
    f:HookScript("OnSizeChanged", function(wd) wd:Restyle() end)
    return Kit(f)
end

---------------------------------------------------------------- field and edit box (element 15 `.pe-in`)

-- A field's look alone (`.pe-in`: fill black 0.45, a 1-unit ACCENT 0.35 edge, corner 6), restyled with the
-- Looks: the kit's dropdown field with its arrow, text and click taken off. Also the copy box's (Setups.lua).
function CC:NewFieldBox(parent)
    local box = self:NewDropdown(parent, 100, nil)
    box:SetScript("OnClick", nil)
    box:EnableMouse(false)
    box.arrow:Hide()
    box.text:Hide()
    return box
end

-- A one-line edit box in a `.pe-in` field (light text, 5 in from each side). e.field is the field: place
-- and size that. CC:SetFieldEnabled(e, on) greys it as the mockup's disabled field (dim text, a white 0.12 edge).
function CC:NewEditBox(parent, width, height, name)
    local field = self:NewFieldBox(parent)
    field:SetSize(width, height or 20)
    local e = CreateFrame("EditBox", name, field)
    e:SetPoint("TOPLEFT", field, "TOPLEFT", 5, 0)
    e:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -5, 0)
    e:SetFontObject(GameFontHighlightSmall)
    e:SetTextColor(LC.light[1], LC.light[2], LC.light[3], 1)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(widget) widget:ClearFocus() end)
    e.field = field
    return e
end

-- On or greyed, for the edit box above or any of the kit's controls: a button, check, dropdown or swatch is enabled
-- or not (faded when not), an edit box's field dims, a slider stops taking the mouse, a choice row's buttons too.
function CC:SetFieldEnabled(w, on)
    on = on and true or false
    if w.field then
        w:SetEnabled(on)
        local c = on and LC.light or LC.dim
        w:SetTextColor(c[1], c[2], c[3], 1)
        w.field.box.edgeC = on and { accent = 0.35 } or { 1, 1, 1, 0.12 }
        w.field:Restyle()
        return
    end
    if w.buttons then
        for _, b in ipairs(w.buttons) do b:SetEnabled(on) end
    elseif w.track then
        w.track:EnableMouse(on)
        w:EnableMouseWheel(on)
    elseif w.SetEnabled then
        w:SetEnabled(on)
    end
    w:SetAlpha(on and 1 or 0.45)
end

-------------------------------------------------------------------------------
-- Small widget parts
-------------------------------------------------------------------------------

local function FontString(parent, font, c)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    return fs
end

local function Paint(texture, c)
    texture:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

-- A line that takes the mouse still drags the bar (as one of the joined windows: Setups.lua).
local function PassDrag(widget)
    widget:RegisterForDrag("LeftButton")
    widget:SetScript("OnDragStart", function() CC:StartWindowDrag("essentials") end)
    widget:SetScript("OnDragStop", function() CC:StopWindowDrag("essentials") end)
end

-- A rounded count beside a heading: black figures on red, amber or green.
local function NewPill(parent)
    local pill = parent:CreateTexture(nil, "ARTWORK")
    pill:SetHeight(14)
    local text = FontString(parent, "GameFontHighlightSmall")
    text:SetJustifyH("CENTER")
    text:SetTextColor(0, 0, 0)
    text:SetPoint("CENTER", pill, "CENTER", 0, 0)
    return { bg = pill, text = text }
end

local function SetPill(pill, value, c)
    pill.text:SetText(tostring(value))
    pill.bg:SetWidth(math.max(16, (pill.text:GetStringWidth() or 0) + 10))
    Paint(pill.bg, c)
    pill.bg:Show(); pill.text:Show()
end

-- A row of 10 px pips, wrapping every `perRow`: { { lit = bool, part = 0..1 }, ... }
local function NewPips(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder.pips = {}
    return holder
end

local function SetPips(holder, list, perRow)
    perRow = math.max(1, perRow or #list)
    for i, p in ipairs(list) do
        local pip = holder.pips[i]
        if not pip then
            pip = {
                edge = holder:CreateTexture(nil, "BORDER"),
                fill = holder:CreateTexture(nil, "ARTWORK"),
                part = holder:CreateTexture(nil, "OVERLAY"),
            }
            pip.edge:SetSize(PIP + 2, PIP + 2)
            pip.edge:SetColorTexture(0, 0, 0, 1)
            pip.fill:SetSize(PIP, PIP)
            pip.fill:SetPoint("CENTER", pip.edge, "CENTER", 0, 0)
            pip.part:SetWidth(PIP)
            pip.part:SetPoint("BOTTOM", pip.fill, "BOTTOM", 0, 0)
            holder.pips[i] = pip
        end
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        pip.edge:ClearAllPoints()
        pip.edge:SetPoint("TOPLEFT", holder, "TOPLEFT", col * PIP_STEP, -row * PIP_STEP)
        Paint(pip.fill, p.lit and COLORS.ready or COLORS.track)
        pip.lit = p.lit and true or false
        if not p.lit and (p.part or 0) > 0 then
            pip.part:SetHeight(math.max(1, PIP * math.min(1, p.part)))
            Paint(pip.part, COLORS.soft)
            pip.part:Show()
        else
            pip.part:Hide()
        end
        pip.edge:Show(); pip.fill:Show()
    end
    for i = #list + 1, #holder.pips do
        local pip = holder.pips[i]
        pip.edge:Hide(); pip.fill:Hide(); pip.part:Hide()
    end
    holder.count = #list
    local rows = math.max(1, math.ceil(#list / perRow))
    holder:SetSize(math.min(#list, perRow) * PIP_STEP, rows * PIP_STEP)
    holder:SetShown(#list > 0)
    return rows
end

-------------------------------------------------------------------------------
-- Line kinds. Each maker builds one line frame; lines come from per-kind pools
-- and are reused from one refresh to the next, so each painter sets every part
-- it uses.
-------------------------------------------------------------------------------

local Makers, Painters = {}, {}

local function NewLine(kind, frameType)
    local line = CreateFrame(frameType or "Frame", nil, CC.essentialsFrame)
    line:SetSize(INNER_WIDTH, LINE_HEIGHT)
    line.lineKind = kind
    return line
end

-- A tooltip for a line: the panel's cooldown tooltip where it exists (Tooltip.lua),
-- else the game's own with our lines.
local function ShowLines(owner, title, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    for _, l in ipairs(lines) do
        if l.right then
            GameTooltip:AddDoubleLine(l.text, l.right, l.r or 1, l.g or 1, l.b or 1, l.rr or 1, l.rg or 1, l.rb or 1)
        else
            GameTooltip:AddLine(l.text, l.r or 1, l.g or 1, l.b or 1, true)
        end
    end
    GameTooltip:Show()
end

local function HideTooltip()
    if CC.HideCooldownTooltip then
        CC:HideCooldownTooltip()
    else
        GameTooltip:Hide()
    end
end

-- heading: label, charge pips and their time, count pill on the right
function Makers.heading()
    local line = NewLine("heading")
    line.label = FontString(line, "GameFontNormalSmall", COLORS.head)
    line.label:SetPoint("LEFT", line, "LEFT", 4, 0)
    line.pipHolder = NewPips(line)
    line.pipHolder:SetPoint("LEFT", line.label, "RIGHT", 6, 0)
    line.timeText = FontString(line, "GameFontHighlightSmall", COLORS.tipGrey)
    line.pill = NewPill(line)
    line.pill.bg:SetPoint("RIGHT", line, "RIGHT", -4, 0)
    return line
end

function Painters.heading(line, m)
    line.label:SetText(m.label)
    local c = m.count == 0 and COLORS.cd or (m.count == 1 and COLORS.amber or COLORS.ready)
    SetPill(line.pill, m.count, c)
    line.timeText:ClearAllPoints()
    if m.pips then
        SetPips(line.pipHolder, m.pips)
        line.timeText:SetPoint("LEFT", line.pipHolder, "RIGHT", 5, 0)
    else
        SetPips(line.pipHolder, {})
        line.timeText:SetPoint("LEFT", line.label, "RIGHT", 6, 0)
    end
    if m.noCharges then
        line.timeText:SetText(m.timeText and string.format(L["no charges %s"], m.timeText) or L["no charges"])
        line.timeText:SetTextColor(COLORS.cd[1], COLORS.cd[2], COLORS.cd[3])
    else
        line.timeText:SetText(m.timeText or "")
        line.timeText:SetTextColor(COLORS.tipGrey[1], COLORS.tipGrey[2], COLORS.tipGrey[3])
    end
    line.timeText:SetShown(m.noCharges or m.timeText ~= nil)
    return TH(LINE_HEIGHT)
end

-- provider: class bar, icon, name, time (or DEAD / OFFLINE), "?" when guessed
function Makers.provider()
    local line = NewLine("provider")
    line.flash = line:CreateTexture(nil, "BACKGROUND")
    line.flash:SetAllPoints(line)
    Paint(line.flash, COLORS.glow)
    line.flash:Hide()
    line.classBar = line:CreateTexture(nil, "ARTWORK")
    line.classBar:SetSize(3, LINE_HEIGHT - 4)
    line.classBar:SetPoint("LEFT", line, "LEFT", 2, 0)
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(18, 18)
    line.icon:SetPoint("LEFT", line, "LEFT", 8, 0)
    line.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    line.nameText = FontString(line, "GameFontHighlightSmall")
    line.nameText:SetPoint("LEFT", line.icon, "RIGHT", 4, 0)
    line.nameText:SetWidth(110)
    line.timeText = FontString(line, "GameFontHighlight")
    line.timeText:SetJustifyH("RIGHT")
    line.qmark = line:CreateTexture(nil, "ARTWORK")
    line.qmark:SetSize(12, 12)
    line.qmark:SetPoint("RIGHT", line, "RIGHT", -4, 0)
    Paint(line.qmark, COLORS.soon)
    line.qText = FontString(line, "GameFontHighlightSmall")
    line.qText:SetJustifyH("CENTER")
    line.qText:SetTextColor(0, 0, 0)
    line.qText:SetPoint("CENTER", line.qmark, "CENTER", 0, 0)
    line.qText:SetText("?")
    line:EnableMouse(true)
    PassDrag(line)
    line:SetScript("OnEnter", function(self)
        local m = self.model
        if not m then return end
        if CC.ShowCooldownTooltip then
            CC:ShowCooldownTooltip(self, m.entry.name, m.entry.spellID)
            return
        end
        local data = CC.SpellData[m.entry.spellID]
        local lines = { { text = data and data.name or "", r = COLORS.head[1], g = COLORS.head[2], b = COLORS.head[3] } }
        if m.state == "dead" or m.state == "offline" then
            lines[#lines + 1] = { text = m.state == "dead" and L["Dead: can't use it now."] or L["Offline."] }
        elseif m.state == "nocharge" then
            lines[#lines + 1] = { text = L["No Battle Rez charges."] }
        elseif m.guessed then
            lines[#lines + 1] = { text = L["Doesn't run CooldownCollaborator and hasn't been seen casting."] }
            lines[#lines + 1] = { text = L["Ready as far as we know."], r = COLORS.soon[1], g = COLORS.soon[2], b = COLORS.soon[3] }
        end
        ShowLines(self, CC:ShortName(m.entry.name), lines)
    end)
    line:SetScript("OnLeave", HideTooltip)
    return line
end

function Painters.provider(line, m)
    local entry = m.entry
    local c = CC.ClassColors[entry.class] or CC.ClassColors.UNKNOWN
    local data = CC.SpellData[entry.spellID]
    local greyed = m.state == "dead" or m.state == "offline" or m.state == "nocharge"
    line.owner, line.cap = entry.name, m.cap
    if greyed then c = COLORS.greyed end
    Paint(line.classBar, c)
    if data then line.icon:SetTexture(data.icon) end
    line.classBar:SetHeight(TH(LINE_HEIGHT) - 4)
    line.icon:SetDesaturated(greyed)
    if greyed then line.icon:SetVertexColor(0.55, 0.55, 0.55) else line.icon:SetVertexColor(1, 1, 1) end
    line.nameText:SetText(CC:ShortName(entry.name))
    line.nameText:SetTextColor(c[1], c[2], c[3])

    local t, tc
    if m.state == "dead" then
        t, tc = L["DEAD"], COLORS.greyed
    elseif m.state == "offline" then
        t, tc = L["OFFLINE"], COLORS.greyed
    elseif m.state == "nocharge" then
        t, tc = L["NO CHARGE"], COLORS.greyed
    elseif m.state == "ready" then
        t, tc = L["READY"], COLORS.ready
    else
        t, tc = FormatTime(entry.remaining), entry.remaining < 30 and COLORS.soon or COLORS.cd
    end
    line.timeText:SetText(t)
    line.timeText:SetTextColor(tc[1], tc[2], tc[3])
    line.timeText:ClearAllPoints()
    local q = m.guessed and m.state == "ready"
    if q then
        line.timeText:SetPoint("RIGHT", line.qmark, "LEFT", -3, 0)
    else
        line.timeText:SetPoint("RIGHT", line, "RIGHT", -4, 0)
    end
    line.qmark:SetShown(q)
    line.qText:SetShown(q)
    line.flash:Hide()
    return TH(LINE_HEIGHT)
end

-- text: one line of colored text ("+N more", "You're the Battle Rez", Soulstones)
function Makers.text()
    local line = NewLine("text")
    line.text = FontString(line, "GameFontNormalSmall")
    line.text:SetPoint("LEFT", line, "LEFT", 4, 0)
    line.text:SetWidth(INNER_WIDTH - 8)
    line.flash = line:CreateTexture(nil, "BACKGROUND")
    line.flash:SetAllPoints(line)
    Paint(line.flash, COLORS.glow)
    line.flash:Hide()
    return line
end

function Painters.text(line, m)
    local c = m.color or COLORS.head
    line.text:SetText(m.text)
    line.text:SetTextColor(c[1], c[2], c[3])
    line.cap, line.folded = m.cap, m.folded
    line.flash:Hide()
    return TH(LINE_HEIGHT)
end

-- banner: the ready check or pull countdown summary, two lines
function Makers.banner()
    local line = NewLine("banner")
    line.bg = line:CreateTexture(nil, "BACKGROUND")
    line.bg:SetAllPoints(line)
    Paint(line.bg, COLORS.banner)
    line.first = FontString(line, "GameFontNormalSmall")
    line.first:SetPoint("TOPLEFT", line, "TOPLEFT", 4, -4)
    line.first:SetWidth(INNER_WIDTH - 8)
    line.second = FontString(line, "GameFontNormalSmall", COLORS.amber)
    line.second:SetPoint("TOPLEFT", line.first, "BOTTOMLEFT", 0, -2)
    line.second:SetWidth(INNER_WIDTH - 8)
    return line
end

function Painters.banner(line, m)
    local parts = { Hex(COLORS.gold) .. m.title .. "|r" }
    for _, p in ipairs(m.parts) do
        parts[#parts + 1] = Hex(COLORS.white) .. p.label .. " " .. Hex(p.ok and COLORS.ready or COLORS.cd) .. p.value .. "|r"
    end
    line.first:SetText(table.concat(parts, Hex(COLORS.white) .. " · |r"))
    if m.cooling ~= "" then
        line.second:SetText(string.format(L["cooling: %s"], m.cooling))
        line.second:Show()
        line:SetHeight(TH(38))
        return TH(38)
    end
    line.second:Hide()
    line:SetHeight(TH(LINE_HEIGHT))
    return TH(LINE_HEIGHT)
end

-- bars: the lust buff on you and the Sated debuff, each with its time
local function NewTimerBar(line)
    local bar = CreateFrame("StatusBar", nil, line)
    bar:SetSize(INNER_WIDTH - 12, 16)
    CC:RegisterBar(bar)   -- the Looks' bar texture (flat by default)
    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetAllPoints(bar)
    Paint(bar.track, COLORS.track)
    bar.icon = bar:CreateTexture(nil, "OVERLAY")
    bar.icon:SetSize(16, 16)
    bar.icon:SetPoint("LEFT", bar, "LEFT", 0, 0)
    bar.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    bar.label = FontString(bar, "GameFontHighlightSmall")
    bar.label:SetPoint("LEFT", bar, "LEFT", 20, 0)
    bar.timeText = FontString(bar, "GameFontHighlightSmall")
    bar.timeText:SetJustifyH("RIGHT")
    bar.timeText:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    return bar
end

function Makers.bars()
    local line = NewLine("bars")
    line.bars = { NewTimerBar(line), NewTimerBar(line) }
    return line
end

-- Fill one bar from an aura of ours. Readable (Era, TBC, MoP, often Retail out of
-- combat): the aura's own end and length. Hidden: the client's timer object
-- fills the bar where it has one, and the time is counted from when we saw the
-- aura come on (blank when we didn't see that, say after a /reload).
local function FillTimerBar(bar, info, now)
    local aura = info.aura
    local ok = pcall(function()
        local expires, length = aura.expirationTime, aura.duration
        if not (expires > 0) then error("no end") end
        if not (length and length > 0) then length = info.length end
        local left = math.max(0, expires - now)
        bar:SetMinMaxValues(0, length)
        bar:SetValue(left)
        bar.timeText:SetText(FormatTime(left))
    end)
    if ok then
        bar.hidden = false
        return
    end
    bar.hidden = true
    local timed = false
    if bar.SetTimerDuration and C_UnitAuras and C_UnitAuras.GetAuraDuration then
        timed = pcall(function()
            local duration = C_UnitAuras.GetAuraDuration("player", aura.auraInstanceID)
            local direction = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
            bar:SetTimerDuration(duration, nil, direction)
        end)
    end
    local left = info.seenAt and math.max(0, info.seenAt + info.length - now)
    if not timed then
        bar:SetMinMaxValues(0, info.length)
        bar:SetValue(left or info.length)
    end
    bar.timeText:SetText(left and FormatTime(left) or "")
end

function Painters.bars(line, m)
    local now = GetTime()
    local y = -2
    for i, bar in ipairs(line.bars) do
        local info = m.bars[i]
        if info then
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", line, "TOPLEFT", 6, y)
            bar:SetHeight(TH(16))
            bar:SetStatusBarColor(info.color[1], info.color[2], info.color[3], 1)
            bar.icon:SetTexture(info.icon)
            bar.label:SetText(info.label)
            bar.spellID = info.spellID
            FillTimerBar(bar, info, now)
            bar:Show()
            y = y - TH(20)
        else
            bar:Hide()
        end
    end
    local height = -y + 3
    line:SetHeight(height)
    return height
end

-- icons: one icon per way back with its ready count, the Rez button on the right
function Makers.icons()
    local line = NewLine("icons")
    line.slots = {}
    line:SetHeight(32)
    return line
end

local function IconSlot(line, i)
    local slot = line.slots[i]
    if slot then return slot end
    slot = CreateFrame("Frame", nil, line)
    slot:SetSize(24, 24)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints(slot)
    slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    slot.edge = slot:CreateTexture(nil, "BACKGROUND")
    slot.edge:SetPoint("TOPLEFT", slot, "TOPLEFT", -1, 1)
    slot.edge:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 1, -1)
    slot.badge = NewPill(slot)
    slot.badge.bg:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 4, -4)
    slot:EnableMouse(true)
    PassDrag(slot)
    slot:SetScript("OnEnter", function(self)
        if self.tip then ShowLines(self, self.tip.title, self.tip.lines) end
    end)
    slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    line.slots[i] = slot
    return slot
end

function Painters.icons(line, m)
    local n = #m.icons
    local room = INNER_WIDTH - 12 - (m.rezButton and 56 or 0)
    local gap = n > 1 and math.max(4, math.min(14, math.floor((room - n * 24) / (n - 1)))) or 0
    for i, icon in ipairs(m.icons) do
        local slot = IconSlot(line, i)
        slot:ClearAllPoints()
        slot:SetPoint("LEFT", line, "LEFT", 7 + (i - 1) * (24 + gap), 0)
        slot.icon:SetTexture(icon.icon)
        slot.icon:SetDesaturated(icon.count == 0)
        slot.edge:SetColorTexture(icon.edge and icon.edge[1] or 0, icon.edge and icon.edge[2] or 0,
            icon.edge and icon.edge[3] or 0, 1)
        SetPill(slot.badge, icon.count, icon.count > 0 and COLORS.ready or COLORS.cd)
        slot.kindKey, slot.count, slot.tip = icon.key, icon.count, icon.tip
        slot:Show()
    end
    for i = n + 1, #line.slots do line.slots[i]:Hide() end
    -- the button stays the bar's own; it sits on this line, above it
    local btn = CC.essentialsRezBtn
    if m.rezButton then
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", line, "RIGHT", -4, 0)
        local level = line:GetFrameLevel()
        if level then btn:SetFrameLevel(level + 2) end
        btn:Show()
    end
    return 32
end

-- defensives: one pip per counted cooldown, lit when ready; hover lists who and what
function Makers.defensives()
    local line = NewLine("defensives")
    line.label = FontString(line, "GameFontNormalSmall", COLORS.head)
    line.label:SetPoint("TOPLEFT", line, "TOPLEFT", 4, -4)
    line.label:SetText(L["Defensives"])
    line.pipHolder = NewPips(line)
    line.pipHolder:SetPoint("TOPLEFT", line, "TOPLEFT", DEF_X, -5)
    line.flash = line:CreateTexture(nil, "BACKGROUND")
    line.flash:SetAllPoints(line)
    Paint(line.flash, COLORS.glow)
    line.flash:Hide()
    line:EnableMouse(true)
    PassDrag(line)
    line:SetScript("OnEnter", function(self)
        local m = self.model
        if not m then return end
        local lines = {}
        for _, d in ipairs(m.list) do
            local data = CC.SpellData[d.spellID]
            local c = CC.ClassColors[d.class] or CC.ClassColors.UNKNOWN
            local right, rc = L["READY"], COLORS.ready
            if d.state == "dead" then right, rc = L["DEAD"], COLORS.greyed
            elseif d.state == "offline" then right, rc = L["OFFLINE"], COLORS.greyed
            elseif d.state == "cool" then right, rc = Clock(d.remaining), COLORS.cd
            elseif d.guessed then right = L["READY"] .. " ?" end
            lines[#lines + 1] = { text = CC:ShortName(d.name) .. "  " .. (data and data.name or ""), r = c[1], g = c[2], b = c[3],
                right = right, rr = rc[1], rg = rc[2], rb = rc[3] }
        end
        ShowLines(self, string.format(L["Defensives: %d of %d ready"], m.ready, #m.list), lines)
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return line
end

function Painters.defensives(line, m)
    local pips = {}
    for i, d in ipairs(m.list) do pips[i] = { lit = d.state == "ready" } end
    local defX = TH(DEF_X)
    line.pipHolder:ClearAllPoints()
    line.pipHolder:SetPoint("TOPLEFT", line, "TOPLEFT", defX, -5)
    local perRow = math.floor((INNER_WIDTH - defX - 4) / PIP_STEP)
    local rows = SetPips(line.pipHolder, pips, perRow)
    local height = TH(LINE_HEIGHT) + (rows - 1) * PIP_STEP
    line:SetHeight(height)
    line.flash:Hide()
    return height
end

-- A buff count to click for who lacks it.
local function CountButton(parent)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(LINE_HEIGHT)
    btn.text = FontString(btn, "GameFontNormalSmall")
    btn.text:SetPoint("LEFT", btn, "LEFT", 0, 0)
    btn:RegisterForClicks("LeftButtonUp")
    btn:SetScript("OnClick", function(self) CC:ToggleBuffMissing(self.countKey, self) end)
    PassDrag(btn)
    return btn
end

-- strip: "Flask 4/5   Food 5/5" on one line
function Makers.strip()
    local line = NewLine("strip")
    line.parts = {}
    return line
end

function Painters.strip(line, m)
    local x = 4
    for i, item in ipairs(m.items) do
        local btn = line.parts[i] or CountButton(line)
        line.parts[i] = btn
        local c = item.ok and COLORS.ok or COLORS.bad
        btn.text:SetText(string.format("%s %d/%d", item.label, item.have, item.total))
        btn.text:SetTextColor(c[1], c[2], c[3])
        btn:SetSize((btn.text:GetStringWidth() or 60) + 2, TH(LINE_HEIGHT))
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", line, "LEFT", x, 0)
        btn.countKey = item.key
        btn:Show()
        x = x + (btn.text:GetStringWidth() or 60) + 14
    end
    for i = #m.items + 1, #line.parts do line.parts[i]:Hide() end
    return TH(LINE_HEIGHT)
end

-- count: one buff count per line, its label left and "31/40" right
function Makers.count()
    local line = NewLine("count")
    line.button = CountButton(line)
    line.button:SetAllPoints(line)
    line.label = line.button.text
    line.label:ClearAllPoints()
    line.label:SetPoint("LEFT", line.button, "LEFT", 4, 0)
    line.right = FontString(line.button, "GameFontHighlight")
    line.right:SetJustifyH("RIGHT")
    line.right:SetPoint("RIGHT", line.button, "RIGHT", -4, 0)
    return line
end

function Painters.count(line, m)
    local c = m.item.ok and COLORS.ok or COLORS.bad
    line.label:SetText(m.item.label)
    line.label:SetTextColor(c[1], c[2], c[3])
    local rc = m.item.ok and COLORS.ready or COLORS.cd
    line.right:SetText(string.format("%d/%d", m.item.have, m.item.total))
    line.right:SetTextColor(rc[1], rc[2], rc[3])
    line.button.countKey = m.item.key
    return TH(LINE_HEIGHT)
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------

function CC:BuildEssentialsBar()
    local db = self.db

    local f = CreateFrame("Frame", "CCEssentialsFrame", UIParent, CC.BackdropTemplate)
    f:SetSize(FRAME_WIDTH, TITLE_HEIGHT + LINE_HEIGHT)
    f:SetPoint("CENTER", UIParent, "CENTER", db.essentialsX or 220, db.essentialsY or 200)
    f:SetScale(db.essentialsScale or 1.0)
    self:StylePanelFrame(f, 0.6, 0.5, 0.1)

    -- dragged as one of the joined windows (Setups.lua): the block's top one moves the block
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() CC:StartWindowDrag("essentials") end)
    f:SetScript("OnDragStop", function() CC:StopWindowDrag("essentials") end)
    f:SetScript("OnMouseUp", function() CC:StopWindowDrag("essentials") end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOP", f, "TOP", 0, -5)
    title:SetText("|cFFFFD100" .. L["Essentials"] .. "|r")
    f.ccChrome = { title }   -- hidden while the one panel holds the bar (Panel.lua)
    f.ccChromeH = TITLE_HEIGHT

    self.essentialsFrame = f
    self.essentialsPools = {}
    self.essentialsShown = {}

    local rezBtn = self:NewButton(f, L["Rez"], 50)   -- the kit's in-part button; its hover is the kit's, so hooked
    rezBtn:SetScript("OnClick", function() CC:RequestRez() end)
    rezBtn:HookScript("OnEnter", function(widget)
        GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Target a dead player, then click to announce"])
        GameTooltip:AddLine(L["which Battle Rez provider should rez them."])
        GameTooltip:Show()
    end)
    rezBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    rezBtn:Hide()
    self.essentialsRezBtn = rezBtn

    f:Hide()
    self:UpdateEssentialsLock()
    self:LayoutBlock()
    self:BuildBuffMissing()
    self:WatchPullTimers()

    C_Timer.NewTicker(CC.TICK_RATES.panel[1], function()
        if CC.essentialsFrame and CC.essentialsFrame:IsShown() and CC:TickDue("essentials") then
            CC:RefreshEssentials()
        end
    end)
end

-------------------------------------------------------------------------------
-- What the bar shows: CC:EssentialsModel() is a list of line descriptions,
-- top down ({ kind = "heading", ... }); RefreshEssentials paints them.
-------------------------------------------------------------------------------

-- How a provider (or a counted cooldown) stands: dead and offline first, as
-- neither can be used whatever the cooldown says.
local function StateOf(entry)
    if entry.online == false then return "offline" end
    if entry.alive == false then return "dead" end
    if (entry.remaining or 0) <= 0 then
        -- Battle Rez with the raid's pool empty: nobody can be brought back, so it isn't ready
        if entry.noCharges then return "nocharge" end
        return "ready"
    end
    return "cool"
end

local function IsLive(entry)
    return entry.online ~= false and entry.alive ~= false
end

-- Ready first, then by time left, then by name: a dead or offline provider
-- keeps its cooldown's place, greyed, and the next live one shows after it.
local function SortProviders(list)
    table.sort(list, function(a, b)
        local ra, rb = (a.remaining or 0) <= 0, (b.remaining or 0) <= 0
        if ra ~= rb then return ra end
        if (a.remaining or 0) ~= (b.remaining or 0) then return (a.remaining or 0) < (b.remaining or 0) end
        return a.name < b.name
    end)
end

-- The first three, then the rest. When none of the three is live and a live one
-- waits in the rest, the third is the first live one, so the next live provider
-- is always named.
local function SplitProviders(status)
    local top, rest = {}, {}
    for i, entry in ipairs(status) do
        if i <= TOP_PROVIDERS then top[#top + 1] = entry else rest[#rest + 1] = entry end
    end
    local anyLive = false
    for _, e in ipairs(top) do if IsLive(e) then anyLive = true end end
    if not anyLive and #top == TOP_PROVIDERS then
        for i, e in ipairs(rest) do
            if IsLive(e) then
                local moved = top[TOP_PROVIDERS]
                top[TOP_PROVIDERS] = e
                table.remove(rest, i)
                table.insert(rest, 1, moved)
                break
            end
        end
    end
    return top, rest
end

-- "+2 more, 1 ready" / "+1 more, next 4:02" / "+3 more"
local function MoreText(rest)
    local ready, nextIn = 0, nil
    for _, e in ipairs(rest) do
        if IsLive(e) then
            if (e.remaining or 0) <= 0 then
                if not e.noCharges then ready = ready + 1 end
            elseif not nextIn or e.remaining < nextIn then
                nextIn = e.remaining
            end
        end
    end
    if ready > 0 then return string.format(L["+%d more, %d ready"], #rest, ready) end
    if nextIn then return string.format(L["+%d more, next %s"], #rest, Clock(nextIn)) end
    return string.format(L["+%d more"], #rest)
end

-- The charge pool as pips: lit per banked charge, the next one filling. How
-- far it has filled comes from the longest wait we saw for that charge (the C
-- message carries only the time left).
function CC:RezChargePips()
    local charges, max, nextAt = self:RezPool()
    if not charges or not max or max <= 0 then return nil end
    local now = GetTime()
    local pips, part, left = {}, 0, nil
    local ok = pcall(function()
        if nextAt and charges < max then
            left = math.max(0, nextAt - now)
            local cycle = self.rezChargeCycle
            if not cycle or cycle.nextAt ~= nextAt then
                cycle = { nextAt = nextAt, length = left }
                self.rezChargeCycle = cycle
            end
            cycle.length = math.max(cycle.length, left)
            if cycle.length > 0 then part = 1 - left / cycle.length end
        end
        for i = 1, max do
            pips[i] = { lit = i <= charges, part = (i == charges + 1) and part or 0 }
        end
    end)
    if not ok then return nil end
    return { pips = pips, charges = charges, left = left }
end

-- Our own lust buff and Sated debuff, by spell ID.
local function FindOwnAura(ids, filter)
    if not ids then return nil end
    if CC.retailAPI then
        if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
        for _, id in ipairs(ids) do
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and aura then return id, aura end
        end
        return nil
    end
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local want = {}
    for _, id in ipairs(ids) do want[id] = true end
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, filter)
        if not aura then break end
        if aura.spellId and want[aura.spellId] then return aura.spellId, aura end
    end
    return nil
end

local auraWatch = {}   -- spellID -> { seenAt = GetTime() it came on, as far as we saw }
local auraWatchStarted = false

-- fallback: the bar's name and icon (SpellMisc) when the client can't name the spell
local function TimerBarInfo(id, aura, length, color, now, fallback, fallbackIcon)
    local w = auraWatch[id]
    if not w then
        -- the first look this session can't tell when it came on
        w = { seenAt = auraWatchStarted and now or nil }
        auraWatch[id] = w
    end
    w.live = true
    local ok, name, icon = pcall(CC.Compat.GetSpellInfo, id)
    local data = CC.SpellData[id]
    return {
        spellID = id, aura = aura, length = length, color = color, seenAt = w.seenAt,
        label = (ok and type(name) == "string" and name ~= "") and name or (data and data.name) or fallback,
        icon = (ok and icon) or (data and data.icon) or fallbackIcon,
    }
end

function CC:LustBars()
    local client = self:ClientTag()
    local now = GetTime()
    for _, w in pairs(auraWatch) do w.live = false end
    local bars = {}
    local id, aura = FindOwnAura(LUST_BUFFS[client], "HELPFUL")
    if id then bars[#bars + 1] = TimerBarInfo(id, aura, LUST_LENGTH, COLORS.lust, now, L["Bloodlust"], 136012) end
    id, aura = FindOwnAura(SATED_DEBUFFS[client], "HARMFUL")
    if id then bars[#bars + 1] = TimerBarInfo(id, aura, SATED_LENGTH, COLORS.sated, now, L["Sated"], 136090) end
    for key, w in pairs(auraWatch) do
        if not w.live then auraWatch[key] = nil end
    end
    auraWatchStarted = true
    return bars
end

-- One icon per way back from the dead, with how many are ready now (P48).
function CC:RezIcons(status)
    local icons = {}
    local ids, seenID = {}, {}
    for _, list in pairs((self.CAPABILITIES.BATTLEREZ or {}).classes or {}) do
        for _, id in ipairs(list) do
            if not seenID[id] then seenID[id] = true; ids[#ids + 1] = id end
        end
    end
    -- Rebirth, Raise Ally, Intercession, Soulstone: the board's order
    local rank = { [20484] = 1, [61999] = 2, [391054] = 3, [CC.SOULSTONE_ID] = 4 }
    table.sort(ids, function(a, b) return (rank[a] or 9) < (rank[b] or 9) end)
    for _, id in ipairs(ids) do
        local ready, have, names = 0, 0, {}
        for _, e in ipairs(status) do
            if e.spellID == id then
                have = have + 1
                if StateOf(e) == "ready" then
                    ready = ready + 1
                    names[#names + 1] = { text = CC:ShortName(e.name) }
                end
            end
        end
        if have > 0 then
            local data = CC.SpellData[id]
            local title = data and data.name or ""
            if id == CC.SOULSTONE_ID then title = string.format(L["%s on the dead"], title) end
            icons[#icons + 1] = { key = "spell:" .. id, icon = data and data.icon or 136080, count = ready,
                tip = { title = string.format(L["%s: %d ready"], title, ready), lines = names } }
        end
    end

    -- Soulstones already on someone
    if CC.SpellData[CC.SOULSTONE_ID] then
        local stones, lines, warlock = 0, {}, false
        for name in pairs(self.stones) do
            if self:GetStone(name) and self:IsGroupMember(name) then
                stones = stones + 1
                lines[#lines + 1] = { text = CC:ShortName(name) }
            end
        end
        for _, info in pairs(self.roster or {}) do
            if info.class == "WARLOCK" then warlock = true end
        end
        if stones > 0 or warlock then
            icons[#icons + 1] = { key = "stones", icon = CC.SpellData[CC.SOULSTONE_ID].icon, count = stones,
                edge = COLORS.stone, tip = { title = string.format(L["Soulstones placed: %d"], stones), lines = lines } }
        end
    end

    -- Classic: Reincarnation, for the shaman himself
    local reinc = CC.SpellData[20608]
    local _, myClass = UnitClass("player")
    if reinc and not self.isRetail and myClass == "SHAMAN" and self:KnownRank(20608) then
        local left = self:GetLocalReadiness(20608)
        if left == nil then left = self:GetRemaining(self:FullName("player"), 20608) or 0 end
        local ready = left <= 0 and 1 or 0
        icons[#icons + 1] = { key = "reincarnation", icon = reinc.icon, count = ready,
            tip = { title = string.format(L["Reincarnation (yours): %s"], ready == 1 and L["ready"] or Clock(left)), lines = {} } }
    end
    return icons
end

-- A member's role: TANK, HEALER or nil (the role the group gave them; the raid's
-- main tank mark on clients without roles).
local function RoleOf(unit)
    if not unit then return nil end
    local ok, role = pcall(function()
        if UnitGroupRolesAssigned then
            local r = UnitGroupRolesAssigned(unit)
            if r == "TANK" or r == "HEALER" then return r end
        end
        if GetPartyAssignment and GetPartyAssignment("MAINTANK", unit) then return "TANK" end
        return nil
    end)
    if ok then return role end
    return nil
end

-- The Soulstones line (P46): the stones out, by tank and healer, and a line for
-- each one about to run out.
function CC:StoneLines()
    if not CC.SpellData[CC.SOULSTONE_ID] then return {} end
    local now = GetTime()
    local stones = {}
    local warlock = false
    for _, info in pairs(self.roster or {}) do
        if info.class == "WARLOCK" then warlock = true end
    end
    for name in pairs(self.stones) do
        local stone = self:GetStone(name)
        if stone and self:IsGroupMember(name) then
            stones[#stones + 1] = { name = name, left = stone.placedAt + stone.duration - now }
        end
    end
    if #stones == 0 and not warlock then return {} end
    table.sort(stones, function(a, b) return a.left < b.left end)

    local tanks, healers, tankStones, healerStones = 0, 0, 0, 0
    local stoned = {}
    for _, s in ipairs(stones) do stoned[s.name] = true end
    for name, info in pairs(self.roster or {}) do
        local role = RoleOf(self:UnitTokenFor(name, info.unit))
        if role == "TANK" then
            tanks = tanks + 1
            if stoned[name] then tankStones = tankStones + 1 end
        elseif role == "HEALER" then
            healers = healers + 1
            if stoned[name] then healerStones = healerStones + 1 end
        end
    end
    local text = Hex(COLORS.stone) .. string.format(L["Soulstones %d"], #stones) .. "|r"
    local roles = {}
    if tanks > 0 then roles[#roles + 1] = Hex(tankStones == 0 and COLORS.amber or COLORS.white) .. string.format(L["tank %d"], tankStones) .. "|r" end
    if healers > 0 then roles[#roles + 1] = Hex(healerStones == 0 and COLORS.amber or COLORS.white) .. string.format(L["healer %d"], healerStones) .. "|r" end
    if #roles > 0 then
        text = text .. "  " .. table.concat(roles, Hex(COLORS.white) .. " · |r")
    elseif #stones > 0 then
        local names = {}
        for i = 1, math.min(2, #stones) do names[i] = CC:ShortName(stones[i].name) end
        text = text .. Hex(COLORS.white) .. "  " .. string.format(L["on %s"], table.concat(names, ", ") .. (#stones > 2 and ", ..." or "")) .. "|r"
    end
    local lines = { { kind = "text", key = "stones", text = text, color = COLORS.white, count = #stones,
        tank = tankStones, healer = healerStones } }
    for i = 1, math.min(2, #stones) do
        local s = stones[i]
        if s.left < STONE_WARN then
            lines[#lines + 1] = { kind = "text", key = "stonewarn", target = s.name, color = COLORS.amber,
                text = string.format(L["%s's runs out in %s"], CC:ShortName(s.name), Clock(s.left)) }
        end
    end
    return lines
end

-- The cooldowns the Defensives line counts: spells of kind "external" or "raid"
-- (the panel's Data rows; a spell with no kind is left out) or the saved list,
-- for every group member whose class has them (level and spec allowing). On
-- Retail and Forever only players who run the addon, or seen casting it, count.
-- { { name, class, spellID, remaining, state, guessed }, ... }, ready first.
function CC:CountedDefensives(kinds)
    local ids = {}
    local saved = self.db.essentialsDefensives
    if not kinds and type(saved) == "table" and #saved > 0 then
        for _, id in ipairs(saved) do
            id = tonumber(id)
            if id and CC.SpellData[id] then ids[#ids + 1] = id end
        end
    else
        kinds = kinds or { external = true, raid = true }
        for id, data in pairs(CC.SpellData) do
            if data.kind and kinds[data.kind] and not data.consumable then ids[#ids + 1] = id end
        end
    end
    table.sort(ids)
    local list = {}
    if #ids == 0 then return list end
    local me = self:FullName("player")
    for name, info in pairs(self.roster or {}) do
        local unit = self:UnitTokenFor(name, info.unit)
        local isSelf = name == me
        local peer = self.peers and self.peers[name]
        local runsIt = peer and (peer.proto or 0) >= 2
        local entry = self.state[name]
        for _, id in ipairs(ids) do
            local data = CC.SpellData[id]
            local seen = entry and entry.spells[id] ~= nil
            local counts = data.class == info.class
            if counts and isSelf then
                counts = self:KnownRank(id) ~= nil
            elseif counts then
                local okLevel, low = pcall(function()
                    local level = unit and UnitLevel(unit)
                    return data.level and level and level > 0 and level < data.level
                end)
                if okLevel and low then counts = false end
                if counts and data.spec then
                    local okSpec, same = pcall(function() return self.rosterSpecs[name] == data.spec end)
                    counts = okSpec and same == true
                end
                if counts and self.retailAPI and not runsIt and not seen then counts = false end
            end
            if counts then
                local remaining = isSelf and self:GetLocalReadiness(id) or nil
                if remaining == nil then remaining = self:GetRemaining(name, id) or 0 end
                -- online and alive as far as the game says (an unreadable answer counts as yes)
                local online, alive = true, true
                if unit then
                    local okC, connected = pcall(function() return UnitIsConnected(unit) and true or false end)
                    local okD, dead = pcall(function() return UnitIsDeadOrGhost(unit) and true or false end)
                    online, alive = (not okC) or connected, (not okD) or not dead
                end
                local d = { name = name, class = info.class, spellID = id, remaining = remaining,
                    online = online, alive = alive, guessed = not isSelf and not seen and not runsIt }
                d.state = StateOf(d)
                list[#list + 1] = d
            end
        end
    end
    table.sort(list, function(a, b)
        local ra, rb = a.state == "ready", b.state == "ready"
        if ra ~= rb then return ra end
        if a.remaining ~= b.remaining then return a.remaining < b.remaining end
        if a.spellID ~= b.spellID then return a.spellID < b.spellID end
        return a.name < b.name
    end)
    return list
end

-- The buff counts the saved list asks for (P17, P47): one strip for flask and
-- food alone, else a line each.
function CC:BuffCountLines()
    local status = (IsInGroup() or self.sampling) and self:GetGroupBuffStatus()
    if not status or status.total <= 0 then return {} end
    local aim = tonumber(self.db.essentialsBuffAim) or 0
    aim = (aim > 0) and math.min(aim, status.total) or status.total
    local items, onlyStrip = {}, true
    for _, key in ipairs(self.db.essentialsBuffCounts or {}) do
        local count = status.counts[key]
        if count then
            items[#items + 1] = { key = key, label = count.label, have = count.have, total = status.total,
                ok = count.have >= aim }
            if key ~= "flask" and key ~= "food" then onlyStrip = false end
        end
    end
    if #items == 0 then return {} end
    if onlyStrip then return { { kind = "strip", items = items } } end
    local lines = {}
    for _, item in ipairs(items) do lines[#lines + 1] = { kind = "count", item = item } end
    return lines
end

-- The banner's summary for a ready check or pull (P7).
local function BannerLine(self, sections)
    local banner = self.essentialsBanner
    if not banner then return nil end
    local now = GetTime()
    if banner.endsAt and now >= banner.endsAt then
        self.essentialsBanner = nil
        return nil
    end
    local title = L["Ready check"]
    if banner.pull then
        title = banner.known and string.format(L["Pull in %d"], math.max(0, math.ceil(banner.endsAt - now))) or L["Pull timer"]
    end
    local parts, cooling = {}, {}
    local lust = sections.BLOODLUST
    if lust then
        local ready, soonest = 0, nil
        for _, e in ipairs(lust) do
            if StateOf(e) == "ready" then ready = ready + 1
            elseif StateOf(e) == "cool" and (not soonest or e.remaining < soonest) then soonest = e.remaining end
        end
        if ready > 0 then
            parts[#parts + 1] = { label = L["lust"], value = L["ready"], ok = true }
        else
            parts[#parts + 1] = { label = L["lust"], value = soonest and Clock(soonest) or L["none"], ok = false }
            if soonest then cooling[#cooling + 1] = { text = L["lust"], left = soonest } end
        end
    end
    if sections.BATTLEREZ then
        local charges, _, nextAt = self:RezPool()
        local value = charges
        if value == nil then
            value = 0
            for _, e in ipairs(sections.BATTLEREZ) do
                if StateOf(e) == "ready" then value = value + 1 end
            end
        elseif value == 0 and nextAt then
            cooling[#cooling + 1] = { text = L["rez charges"], left = math.max(0, nextAt - now) }
        end
        parts[#parts + 1] = { label = L["rez"], value = tostring(value), ok = value > 0 }
    end
    local externals = self:CountedDefensives({ external = true })
    if #externals > 0 then
        local ready = 0
        local cool = {}
        for _, d in ipairs(externals) do
            if d.state == "ready" then
                ready = ready + 1
            elseif d.state == "cool" then
                local data = CC.SpellData[d.spellID]
                cool[#cool + 1] = { text = data and data.name or "", left = d.remaining }
            end
        end
        parts[#parts + 1] = { label = L["externals"], value = ready .. "/" .. #externals, ok = ready > 0 }
        for _, c in ipairs(cool) do cooling[#cooling + 1] = c end
    end
    table.sort(cooling, function(a, b) return a.left < b.left end)
    local named = {}
    for i = 1, math.min(3, #cooling) do named[i] = cooling[i].text .. " " .. Clock(cooling[i].left) end
    local text = table.concat(named, ", ")
    if #cooling > 3 then text = text .. string.format(", +%d", #cooling - 3) end
    return { kind = "banner", title = title, parts = parts, cooling = text }
end

function CC:EssentialsModel()
    local lines = {}
    local me = self:FullName("player")
    local sections, statusByCap = {}, {}
    for _, capKey in ipairs(CC.CAPABILITY_ORDER) do
        local status = self:GetCapabilityStatus(capKey)
        SortProviders(status)
        statusByCap[capKey] = status
        sections[#sections + 1] = capKey
    end

    local banner = BannerLine(self, statusByCap)
    if banner then lines[#lines + 1] = banner end

    -- You're the lust / Battle Rez (P22): amber when you're the only live one
    for _, capKey in ipairs(sections) do
        local live, mine = 0, nil
        for _, e in ipairs(statusByCap[capKey]) do
            if IsLive(e) then live = live + 1 end
            if e.name == me then mine = e end
        end
        if mine and IsLive(mine) and not mine.noCharges then
            local noun = NOUNS[capKey] or CC.CAPABILITIES[capKey].label
            lines[#lines + 1] = live <= 1
                and { kind = "text", key = "you", cap = capKey, only = true, color = COLORS.amber,
                      text = string.format(L["You're the %s, the only one"], noun) }
                or { kind = "text", key = "you", cap = capKey, only = false, color = COLORS.head,
                      text = string.format(L["You're a %s, one of %d"], noun, live) }
        end
    end

    for _, capKey in ipairs(sections) do
        local status = statusByCap[capKey]
        local live = 0
        for _, e in ipairs(status) do if IsLive(e) then live = live + 1 end end
        local heading = { kind = "heading", cap = capKey, label = CC.CAPABILITIES[capKey].label, count = live }
        if capKey == "BATTLEREZ" then
            local pool = self:RezChargePips()
            if pool then
                heading.pips = pool.pips
                heading.charges = pool.charges
                heading.noCharges = pool.charges == 0
                if pool.left then heading.timeText = Clock(pool.left) end
            end
        end
        lines[#lines + 1] = heading

        if capKey == "BLOODLUST" then
            local bars = self:LustBars()
            if #bars > 0 then lines[#lines + 1] = { kind = "bars", bars = bars } end
        end

        -- "?" on guessed lines: Retail and Forever only (Era, TBC and MoP see casts in the combat log)
        local top, rest = SplitProviders(status)
        for _, entry in ipairs(top) do
            lines[#lines + 1] = { kind = "provider", cap = capKey, entry = entry, state = StateOf(entry),
                guessed = (self.retailAPI and entry.guessed) and true or false }
        end
        if #rest > 0 then
            local folded = {}
            for _, e in ipairs(rest) do folded[e.name] = true end
            lines[#lines + 1] = { kind = "text", key = "more", cap = capKey, color = COLORS.tipGrey,
                text = MoreText(rest), count = #rest, folded = folded }
        end

        if capKey == "BATTLEREZ" then
            local icons = self:RezIcons(status)
            local rezButton = self:CanRequestRez()
            if #icons > 0 or rezButton then
                lines[#lines + 1] = { kind = "icons", icons = icons, rezButton = rezButton }
            end
        end
    end

    for _, l in ipairs(self:StoneLines()) do lines[#lines + 1] = l end

    local defensives = self:CountedDefensives()
    if #defensives > 0 then
        local ready = 0
        for _, d in ipairs(defensives) do if d.state == "ready" then ready = ready + 1 end end
        lines[#lines + 1] = { kind = "defensives", list = defensives, ready = ready }
    end

    for _, l in ipairs(self:BuffCountLines()) do lines[#lines + 1] = l end
    return lines
end

-------------------------------------------------------------------------------
-- Paint
-------------------------------------------------------------------------------

local function Acquire(self, kind, used)
    local pool = self.essentialsPools[kind]
    if not pool then
        pool = {}
        self.essentialsPools[kind] = pool
    end
    used[kind] = (used[kind] or 0) + 1
    local line = pool[used[kind]]
    if not line then
        line = Makers[kind]()
        pool[used[kind]] = line
    end
    return line
end

function CC:RefreshEssentials()
    if not self.essentialsFrame then return end
    -- held by the one panel (Panel.lua): drawn, and the panel shows or hides it
    local hosted = self:WindowHosted("essentials")
    if not (self.db.essentialsEnabled or self.sampling or hosted) then
        self.essentialsFrame:Hide()
        return
    end

    -- hidden and staying hidden (a group, windows not wanted now): no rebuild
    if IsInGroup() and not hosted and not self:WindowsWanted() then
        self.essentialsFrame:Hide()
        return
    end

    local model = self:EssentialsModel()
    local used, shown = {}, {}
    self.essentialsRezBtn:Hide()

    local titleH = TH(TITLE_HEIGHT)
    self.essentialsFrame.ccChromeH = titleH   -- what the one panel hides of its top (the title row)
    local y = titleH
    for _, m in ipairs(model) do
        local line = Acquire(self, m.kind, used)
        line.model = m
        local height = Painters[m.kind](line, m)
        line:SetHeight(height)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", self.essentialsFrame, "TOPLEFT", 4, -y)
        line:Show()
        shown[#shown + 1] = line
        y = y + height
    end
    for kind, pool in pairs(self.essentialsPools) do
        for i = (used[kind] or 0) + 1, #pool do pool[i]:Hide() end
    end
    self.essentialsShown = shown
    self.essentialsFrame:SetHeight(math.max(y + 2, titleH + TH(LINE_HEIGHT)))
    if self.essentialsFlash then self:StepEssentialsFlash() end
    if self.buffMissingFrame and self.buffMissingFrame:IsShown() then self:FillBuffMissing() end

    if ((IsInGroup() and self.db.essentialsEnabled) or self.sampling) and not hosted then
        self.essentialsFrame:SetShown(self:WindowsWanted())
    end
end

-------------------------------------------------------------------------------
-- Flash a provider's line (the panel's alerts call this when a chosen cooldown
-- is ready): green twice. A provider folded into "+N more" flashes that line; a
-- counted defensive flashes the Defensives line.
-------------------------------------------------------------------------------

local function SpellInCapability(capKey, spellID)
    local cap = capKey and CC.CAPABILITIES[capKey]
    for _, list in pairs(cap and cap.classes or {}) do
        for _, id in ipairs(list) do
            if id == spellID then return true end
        end
    end
    return false
end

local function FlashTarget(line, owner, spellID)
    local m = line.model
    if not m or not line.flash then return false end
    if m.kind == "provider" then
        return m.entry.name == owner and (m.entry.spellID == spellID or SpellInCapability(m.cap, spellID))
    elseif m.kind == "text" and m.key == "more" then
        return m.folded[owner] == true and SpellInCapability(m.cap, spellID)
    elseif m.kind == "defensives" then
        for _, d in ipairs(m.list) do
            if d.name == owner and d.spellID == spellID then return true end
        end
    end
    return false
end

function CC:StepEssentialsFlash()
    local fl = self.essentialsFlash
    local t = fl and (GetTime() - fl.at)
    local on = t ~= nil and t < FLASH_TIME and (t % 0.6) < 0.3
    for _, line in ipairs(self.essentialsShown or {}) do
        if line.flash then
            line.flash:SetShown(on and fl ~= nil and FlashTarget(line, fl.owner, fl.spellID))
        end
    end
    if not t or t >= FLASH_TIME then
        self.essentialsFlash = nil
        if self.essentialsFlashTicker then
            self.essentialsFlashTicker:Cancel()
            self.essentialsFlashTicker = nil
        end
    end
end

function CC:FlashEssentialsFor(owner, spellID)
    if not self.essentialsFrame or not owner then return end
    spellID = self:BaseSpellID(spellID) or spellID
    self.essentialsFlash = { owner = owner, spellID = spellID, at = GetTime() }
    if not self.essentialsFlashTicker then
        self.essentialsFlashTicker = C_Timer.NewTicker(0.1, function() CC:StepEssentialsFlash() end)
    end
    self:StepEssentialsFlash()
end

-------------------------------------------------------------------------------
-- Ready check and pull countdown (P7): the game's events where the client has
-- them, and BigWigs' and DBM's pull timers through their public callbacks when
-- those addons are loaded. Every registration is guarded.
-------------------------------------------------------------------------------

local READY_CHECK_TIME = 35   -- how long the game's ready check waits

function CC:StartEssentialsBanner(pull, seconds)
    local now = GetTime()
    local length
    local ok = pcall(function()
        if seconds and seconds > 0 then length = seconds end
    end)
    if not ok then length = nil end
    local cur = self.essentialsBanner
    if pull then
        -- a countdown we can't read still shows, for ten seconds
        self.essentialsBanner = { pull = true, known = length ~= nil, endsAt = now + (length or 10) }
    elseif not (cur and cur.pull) then
        -- a ready check doesn't hide a countdown already running
        self.essentialsBanner = { pull = false, endsAt = now + (length or READY_CHECK_TIME) }
    end
    self:RefreshView("RefreshEssentials")
end

function CC:StopEssentialsBanner(pull)
    local cur = self.essentialsBanner
    if cur and (cur.pull == pull) then
        self.essentialsBanner = nil
        self:RefreshView("RefreshEssentials")
    end
end

function CC:OnEssentialsEvent(event, ...)
    if event == "READY_CHECK" then
        local _, timeLeft = ...
        self:StartEssentialsBanner(false, timeLeft)
    elseif event == "READY_CHECK_FINISHED" then
        self:StopEssentialsBanner(false)
    elseif event == "START_PLAYER_COUNTDOWN" then
        local _, timeRemaining = ...
        self:StartEssentialsBanner(true, timeRemaining)
    elseif event == "CANCEL_PLAYER_COUNTDOWN" then
        self:StopEssentialsBanner(true)
    elseif event == "START_TIMER" then
        local timerType, timeRemaining = ...
        local types = Enum and Enum.StartTimerType
        local ok, isCountdown = pcall(function() return types and timerType == types.PlayerCountdown end)
        if ok and isCountdown then self:StartEssentialsBanner(true, timeRemaining) end
    elseif event == "STOP_TIMER_OF_TYPE" then
        local timerType = ...
        local types = Enum and Enum.StartTimerType
        local ok, isCountdown = pcall(function() return types and timerType == types.PlayerCountdown end)
        if ok and isCountdown then self:StopEssentialsBanner(true) end
    elseif event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then
        self:WatchBossMods()
    end
end

-- BigWigs (BigWigsLoader.RegisterMessage, "BigWigs_StartPull" with the seconds) and DBM
-- (DBM:RegisterCallback, "DBM_TimerBegin" / older "DBM_TimerStart" with the timer's type
-- "pull" sixth), each once and in a pcall.
function CC:WatchBossMods()
    -- BigWigs' and DBM's own globals, there only while that addon is loaded
    ---@diagnostic disable-next-line: undefined-field
    local bw = _G.BigWigsLoader
    if bw and bw.RegisterMessage and not self.watchingBigWigs then
        self.watchingBigWigs = pcall(bw.RegisterMessage, self, "BigWigs_StartPull", function(_, _, seconds)
            CC:StartEssentialsBanner(true, seconds)
        end)
        pcall(bw.RegisterMessage, self, "BigWigs_StopPull", function() CC:StopEssentialsBanner(true) end)
    end
    ---@diagnostic disable-next-line: undefined-field
    local dbm = _G.DBM
    if dbm and dbm.RegisterCallback and not self.watchingDBM then
        local function onTimer(_, _, _, timer, _, timerType)
            if timerType == "pull" then CC:StartEssentialsBanner(true, timer) end
        end
        local okNew = pcall(dbm.RegisterCallback, dbm, "DBM_TimerBegin", onTimer)
        local okOld = pcall(dbm.RegisterCallback, dbm, "DBM_TimerStart", onTimer)
        self.watchingDBM = okNew or okOld
    end
end

function CC:WatchPullTimers()
    local ev = CreateFrame("Frame")
    for _, event in ipairs({ "READY_CHECK", "READY_CHECK_FINISHED", "START_PLAYER_COUNTDOWN",
        "CANCEL_PLAYER_COUNTDOWN", "START_TIMER", "STOP_TIMER_OF_TYPE", "ADDON_LOADED", "PLAYER_LOGIN" }) do
        -- an event this client doesn't have can't be registered
        pcall(ev.RegisterEvent, ev, event)
    end
    ev:SetScript("OnEvent", function(_, event, ...) CC:OnEssentialsEvent(event, ...) end)
    self.essentialsEvents = ev
    self:WatchBossMods()
end

-------------------------------------------------------------------------------
-- Who lacks it (P17, P47): click a buff count for the names missing it, and a
-- button to post them to the group's chat.
-------------------------------------------------------------------------------

local MISSING_NAMES = 6   -- names shown; the rest are "and N more"

function CC:BuildBuffMissing()
    local f = CreateFrame("Frame", "CCBuffMissingFrame", UIParent, CC.BackdropTemplate)
    f:SetSize(240, 80)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    -- a pop-up off the bar: the gear pop-ups' look (pop fill, corner 10), restyled with the Looks
    local pop = CC.LOOK_POP_FILL
    self:RoundLook(f, 0.33, 0.64, 1, pop[1], pop[2], pop[3], pop[4])
    self:SetLookRadius(f, 10)
    f.title = FontString(f, "GameFontNormal", COLORS.white)
    f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -8)
    f.names = FontString(f, "GameFontHighlightSmall", COLORS.white)
    f.names:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.names:SetWidth(222)
    f.names:SetWordWrap(true)
    f.unknown = FontString(f, "GameFontHighlightSmall", COLORS.tipGrey)
    f.unknown:SetPoint("TOPLEFT", f.names, "BOTTOMLEFT", 0, -3)
    f.unknown:SetWidth(222)
    f.unknown:SetWordWrap(true)
    f.post = self:NewButton(f, "", 100)
    f.post:SetScript("OnClick", function() CC:PostBuffMissing(f.countKey) end)
    f:Hide()
    table.insert(UISpecialFrames, "CCBuffMissingFrame")   -- Escape closes it
    self.buffMissingFrame = f
end

local function ColoredName(name)
    local info = CC.roster and CC.roster[name]
    local c = CC.ClassColors[info and info.class or "UNKNOWN"] or CC.ClassColors.UNKNOWN
    return Hex(c) .. CC:ShortName(name) .. "|r"
end

-- Fill the window for its count; false (and hidden) when the count is gone.
function CC:FillBuffMissing()
    local f = self.buffMissingFrame
    local status = self:GetGroupBuffStatus()
    local count = status and status.counts[f.countKey]
    if not count then
        f:Hide()
        return false
    end
    f.title:SetText(string.format(L["%s: %d missing"], count.name, #count.missing))
    local shown = {}
    for i = 1, math.min(MISSING_NAMES, #count.missing) do shown[i] = ColoredName(count.missing[i]) end
    local text = table.concat(shown, ", ")
    if #count.missing > MISSING_NAMES then
        text = text .. " " .. Hex(COLORS.tipGrey) .. string.format(L["and %d more"], #count.missing - MISSING_NAMES) .. "|r"
    end
    f.names:SetText(text)
    f.names:SetShown(#count.missing > 0)
    if #count.unknown > 0 then
        f.unknown:SetText(string.format(L["%d not known (they don't run CooldownCollaborator)"], #count.unknown))
        f.unknown:Show()
    else
        f.unknown:SetText("")
        f.unknown:Hide()
    end
    local channel = self:GroupChannel()
    local postTo = { RAID = L["Post to raid"], PARTY = L["Post to party"], INSTANCE_CHAT = L["Post to instance"] }
    f.post:SetText(postTo[channel or ""] or L["Post to group"])
    f.post:ClearAllPoints()
    f.post:SetPoint("TOPLEFT", (#count.unknown > 0) and f.unknown or f.names, "BOTTOMLEFT", 0, -6)
    f.post:SetEnabled(#count.missing > 0 and channel ~= nil)
    local textHeight = (f.names:GetStringHeight() or 14) + ((#count.unknown > 0) and ((f.unknown:GetStringHeight() or 14) + 3) or 0)
    f:SetHeight(8 + 16 + 4 + textHeight + 6 + 16 + 9)
    return true
end

function CC:ToggleBuffMissing(key, anchor)
    local f = self.buffMissingFrame
    if not f or not key then return end
    if f:IsShown() and f.countKey == key then
        f:Hide()
        return
    end
    f.countKey = key
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", anchor or self.essentialsFrame, "TOPRIGHT", 8, 0)
    if self:FillBuffMissing() then f:Show() end
end

-- "Missing Songflower Serenade (21): Gorvak, Skarde, ..." in pieces the chat takes.
function CC:PostBuffMissing(key)
    local status = self:GetGroupBuffStatus()
    local count = status and status.counts[key]
    local channel = self:GroupChannel()
    if not count or #count.missing == 0 or not channel then return end
    local head = string.format(L["Missing %s (%d): "], count.name, #count.missing)
    local msgs, cur, fresh = {}, head, true
    for _, name in ipairs(count.missing) do
        local piece = (fresh and "" or ", ") .. CC:ShortName(name)
        if not fresh and #cur + #piece > 250 then
            msgs[#msgs + 1] = cur
            cur = CC:ShortName(name)
        else
            cur = cur .. piece
        end
        fresh = false
    end
    if #count.unknown > 0 then cur = cur .. string.format(L["; %d not known"], #count.unknown) end
    msgs[#msgs + 1] = cur
    -- through CC:SendChat (Comms.lua): nothing goes out in test mode
    for _, msg in ipairs(msgs) do
        if not self:SendChat(msg, channel) and self.testMode then break end
    end
end

-------------------------------------------------------------------------------

function CC:UpdateEssentialsLock()
    if self.essentialsFrame then
        self.essentialsFrame:SetMovable(not self.db.essentialsLocked)
    end
end

function CC:SaveEssentialsPosition()
    self:SaveWindowPlace("essentials")
end
