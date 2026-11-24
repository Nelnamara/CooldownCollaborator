-- The looks lane: the rounded panel backdrop, the ElvUI skin (a fake ElvUI global and a loaded check), and the
-- fallback when ElvUI's tables are missing or wrong.
-- node tools/tests/run.js <addon folder> <interface> tools/tests/skin.lua <toc file>
dofile(HARNESS_DIR .. "/wow.lua")
local checks, fails = 0, 0
local function check(label, ok, detail)
	checks = checks + 1
	if not ok then fails = fails + 1 end
	OUT(string.format("  %-4s %s %s", ok and "ok" or "FAIL", label, detail ~= nil and tostring(detail) or ""))
end
OUT(string.format("[skin %s %s]", HARNESS_TOCFILE, FLAVOR))
LoadTOC(HARNESS_TOCFILE)
Login()

-- a frame that records what StylePanelFrame does to it (the ElvUI look: a real backdrop)
local function Fake()
	local f = { calls = {}, scripts = {} }
	function f:SetFrameStrata(s) self.strata = s end
	function f:SetMovable(v) self.movable = v end
	function f:EnableMouse(v) self.mouse = v end
	function f:SetClampedToScreen(v) self.clamped = v end
	function f:SetBackdrop(b) self.backdrop = b end
	function f:SetBackdropColor(...) self.bg = { ... } end
	function f:SetBackdropBorderColor(...) self.border = { ... } end
	function f:HookScript(name, fn) self.scripts[name] = fn end
	return f
end
local function Close(a, b) return math.abs(a - b) < 1e-6 end

local realC, realG, realElv = rawget(_G, "C_AddOns"), rawget(_G, "IsAddOnLoaded"), rawget(_G, "ElvUI")
local function Loaded(map)
	_G.C_AddOns = { IsAddOnLoaded = function(n) return map[n] end }
end

---------------------------------------------------------------- the rounded look (ElvUI absent): the pass 5 window
Loaded({})
_G.ElvUI = nil
local MEDIA = "Interface\\AddOns\\CooldownCollaborator\\Media\\"
local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
f:SetSize(300, 200)
f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
CC:StylePanelFrame(f, 0.6, 0.5, 0.1)
local look = f.cdcLook
check("round: strata, drag, clamp", f.__movable and f.__clamped)
check("round: the look is on, the game's backdrop is not used", look ~= nil and f:GetBackdrop() == CC.ROUND_LOOK and f.__backdrop == nil)
local function count(set) local n = 0 for _ in pairs(set.pieces) do n = n + 1 end return n end
check("round: nine fill pieces and nine edge pieces", count(look.fill) == 9 and count(look.edge) == 9)
check("round: the fill and edge are the rounded textures", look.fill.pieces.TL:GetTexture() == MEDIA .. "round-fill"
	and look.edge.pieces.BR:GetTexture() == MEDIA .. "round-edge", look.fill.pieces.TL:GetTexture())
local function rect(t) return STUB_RECT(t) end
local fr, tl, br, c = rect(f), rect(look.fill.pieces.TL), rect(look.edge.pieces.BR), rect(look.fill.pieces.C)
check("round: 12 unit corners in the frame's corners", math.abs(tl[1] - fr[1]) < 0.01 and math.abs(tl[4] - fr[4]) < 0.01
	and math.abs(tl[3] - tl[1] - 12) < 0.01 and math.abs(tl[4] - tl[2] - 12) < 0.01
	and math.abs(br[3] - fr[3]) < 0.01 and math.abs(br[2] - fr[2]) < 0.01)
check("round: the middle fills between them", math.abs(c[1] - fr[1] - 12) < 0.01 and math.abs(fr[3] - c[3] - 12) < 0.01
	and math.abs(fr[4] - c[4] - 12) < 0.01 and math.abs(c[2] - fr[2] - 12) < 0.01)
-- no piece overlaps another (the fill is see-through: an overlap would show darker)
local overlap = false
local list = {}
for _, t in pairs(look.fill.pieces) do list[#list + 1] = rect(t) end
for i = 1, #list do
	for j = i + 1, #list do
		local a, b = list[i], list[j]
		if a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01 then overlap = true end
	end
end
check("round: the fill's pieces don't overlap", not overlap)
local fc, ec = look.fill.pieces.TR.__vertex, look.edge.pieces.L.__vertex
check("round: the fill dark, the edge the window's colour", fc and Close(fc[1], 0.05) and Close(fc[4], 0.94)
	and ec and Close(ec[1], 0.6) and Close(ec[2], 0.5) and Close(ec[3], 0.1) and Close(ec[4], 0.75))
local r1, g1, b1, a1 = f:GetBackdropColor()
local r2, g2, b2, a2 = f:GetBackdropBorderColor()
check("round: the backdrop colour calls read back", Close(r1, 0.05) and Close(a1, 0.94) and Close(r2, 0.6) and Close(a2, 0.75))
f:SetBackdropBorderColor(1, 0, 0, 1)
check("round: a later border colour tints the edge (a flash, a highlight)", Close(look.edge.pieces.T.__vertex[1], 1)
	and Close(look.edge.pieces.T.__vertex[2], 0) and Close(look.fill.pieces.T.__vertex[1], 0.05))
f:SetBackdropColor(0.2, 0.2, 0.2, 0.5)
check("round: a later fill colour tints the fill only", Close(look.fill.pieces.C.__vertex[1], 0.2) and Close(look.edge.pieces.C.__vertex[1], 1))
check("round: the sheen over the top 42 units", look.sheen.m:IsShown() and math.abs(rect(look.sheen.m)[4] - rect(look.sheen.m)[2] - 42) < 0.01
	and look.sheen.m:GetTexture() == MEDIA .. "round-sheen")
check("round: no skin font hook", f.cdcSkinFonts == nil)
-- held (Panel.lua): GetBackdrop, SetBackdrop(nil), then back
local saved = f:GetBackdrop()
f:SetBackdrop(nil)
check("round: SetBackdrop(nil) hides every piece", f:GetBackdrop() == nil and not look.fill.pieces.C:IsShown()
	and not look.edge.pieces.TL:IsShown() and not look.sheen.l:IsShown())
f:SetBackdrop(saved)
check("round: the saved look puts them back", f:GetBackdrop() == CC.ROUND_LOOK and look.fill.pieces.C:IsShown()
	and look.edge.pieces.TL:IsShown() and look.sheen.l:IsShown())
-- a small frame (a tab) takes a smaller corner and no sheen
local t = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
t:SetSize(80, 20)
t:SetPoint("TOP", UIParent, "TOP", 0, 0)
CC:StylePanelFrame(t, 0.33, 0.64, 1)
local tc = rect(t.cdcLook.fill.pieces.BL)
check("round: a 20 unit tall tab: 10 unit corners, no sheen", math.abs(tc[4] - tc[2] - 10) < 0.01 and not t.cdcLook.sheen.m:IsShown())
-- flush against a screen edge: square on that side, no edge there
CC:SetPanelFrameFlush(f, "left")
local coords = {}
function look.fill.pieces.TL:SetTexCoord(...) coords.tl = { ... } end
function look.edge.pieces.L:SetTexCoord(...) coords.l = { ... } end
function look.fill.pieces.TR:SetTexCoord(...) coords.tr = { ... } end
CC:SetPanelFrameFlush(f, nil)
CC:SetPanelFrameFlush(f, "left")
check("flush left: the left corners take the straight top strip, the left edge the clear middle",
	coords.tl and coords.tl[1] > 0.4 and coords.tl[2] < 0.6 and coords.tl[3] == 0
	and coords.l and coords.l[1] > 0.4 and coords.l[3] > 0.4 and coords.tr and coords.tr[1] == 0.5,
	coords.tl and table.concat(coords.tl, ","))
-- the title buttons and the grips
local b = CreateFrame("Button", nil, UIParent)
CC:StyleTitleButton(b, 18)
check("button: 18 x 18", b:GetWidth() == 18 and b:GetHeight() == 18 and b.cdcButtonLook == true)

---------------------------------------------------------------- the loaded check
Loaded({ ElvUI = true })
check("loaded: C_AddOns says yes", CC:AddOnIsLoaded("ElvUI") == true)
Loaded({ ElvUI = false })
check("loaded: C_AddOns says no", CC:AddOnIsLoaded("ElvUI") == false)
_G.C_AddOns = { IsAddOnLoaded = function() error("boom") end }
check("loaded: a failing check is no, not an error", CC:AddOnIsLoaded("ElvUI") == false)
_G.C_AddOns = nil
_G.IsAddOnLoaded = function(n) return n == "ElvUI" and 1 or nil end
check("loaded: the old global when C_AddOns is missing", CC:AddOnIsLoaded("ElvUI") == true)
_G.IsAddOnLoaded = nil
check("loaded: neither API is no", CC:AddOnIsLoaded("ElvUI") == false)

---------------------------------------------------------------- the ElvUI skin
Loaded({ ElvUI = true })
_G.ElvUI = { { media = {
	backdropcolor = { 0.1, 0.1, 0.1 },
	backdropfadecolor = { 0.06, 0.07, 0.08, 0.8 },
	normFont = "Interface\\AddOns\\ElvUI\\Game\\Shared\\Media\\Fonts\\PT_Sans_Narrow.ttf",
} } }
f = Fake()
CC:StylePanelFrame(f, 0.6, 0.5, 0.1)
b = f.backdrop
check("elvui: flat fill and a 1 px edge", b and b.bgFile == "Interface\\Buttons\\WHITE8X8" and b.edgeFile == "Interface\\Buttons\\WHITE8X8"
	and b.edgeSize == 1 and b.tile == false and b.insets.left == 1 and b.insets.bottom == 1)
check("elvui: black edge, whatever colour the window asked for", f.border and f.border[1] == 0 and f.border[2] == 0
	and f.border[3] == 0 and f.border[4] == 1)
check("elvui: ElvUI's backdrop colour", f.bg and Close(f.bg[1], 0.06) and Close(f.bg[2], 0.07) and Close(f.bg[3], 0.08) and Close(f.bg[4], 0.8))
check("elvui: shared behaviour kept", f.strata == "MEDIUM" and f.movable and f.mouse and f.clamped)
check("elvui: font path read", CC:SkinFontPath() == _G.ElvUI[1].media.normFont, CC:SkinFontPath())
check("elvui: the font goes on when the window shows", type(f.scripts.OnShow) == "function")
-- the font walk keeps size and flags, and survives a window that fails
local set = {}
local fs = { IsObjectType = function(_, t) return t == "FontString" end, GetFont = function() return "own.ttf", 11, "OUTLINE" end,
	SetFont = function(_, p, s, fl) set = { p, s, fl } end }
local win = { GetRegions = function() return fs end, GetChildren = function() end }
f.scripts.OnShow(win)
check("elvui: font strings take the path, keep size and flags", set[1] == _G.ElvUI[1].media.normFont and set[2] == 11 and set[3] == "OUTLINE")
local bad = { GetRegions = function() error("x") end }
check("elvui: a bad window is no error", pcall(f.scripts.OnShow, bad))
-- plain backdrop colour when there is no fade colour
_G.ElvUI[1].media.backdropfadecolor = nil
local r, g, bl, a = CC:SkinBackdropColor()
check("elvui: plain backdrop colour, alpha 0.92", Close(r, 0.1) and Close(g, 0.1) and Close(bl, 0.1) and Close(a, 0.92))
-- a second call on the same frame doesn't stack the hook
local hooks = 0
f.HookScript = function() hooks = hooks + 1 end
CC:StylePanelFrame(f, 1, 1, 1)
check("elvui: one font hook per frame", hooks == 0)

---------------------------------------------------------------- ElvUI loaded but its tables are not there
local function Fallback(label, elv)
	_G.ElvUI = elv
	local fr = Fake()
	local ok, err = pcall(CC.StylePanelFrame, CC, fr, 0.6, 0.5, 0.1)
	check(label .. ": no error", ok, err)
	check(label .. ": flat look with the fallback colour", fr.backdrop and fr.backdrop.edgeSize == 1 and fr.bg
		and Close(fr.bg[1], 0.08) and Close(fr.bg[2], 0.08) and Close(fr.bg[3], 0.08) and Close(fr.bg[4], 0.92))
	check(label .. ": CDC's own font", CC:SkinFontPath() == nil and next(fr.scripts) == nil)
end
Fallback("no global", nil)
Fallback("global not a table", "ElvUI")
Fallback("no engine", {})
Fallback("no media", { {} })
Fallback("media not a table", { { media = 5 } })
Fallback("bad colours and font", { { media = { backdropcolor = { 2, "x" }, backdropfadecolor = { 0.5 }, normFont = 7 } } })
Fallback("empty font", { { media = { normFont = "" } } })
_G.ElvUI = setmetatable({}, { __index = function() error("trap") end })
local fr = Fake()
check("ElvUI table that errors on read: no error, fallback", pcall(CC.StylePanelFrame, CC, fr, 1, 1, 1) and fr.bg and Close(fr.bg[1], 0.08))

---------------------------------------------------------------- the real windows still build (ElvUI absent)
_G.ElvUI = nil
Loaded({})
local e0 = #ERRORS
CC:ShowSample("essentials")
CC:HideSample()
check("windows: no Lua error building the Essentials bar", #ERRORS == e0 and CC.essentialsFrame ~= nil)

_G.C_AddOns, _G.IsAddOnLoaded, _G.ElvUI = realC, realG, realElv
OUT(string.format("RESULT skin %s %s: checks %d, fails %d, lua errors %d", HARNESS_TOCFILE, FLAVOR, checks, fails, #ERRORS))
