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

-- a frame that records what StylePanelFrame does to it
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

---------------------------------------------------------------- the rounded look (ElvUI absent)
Loaded({})
_G.ElvUI = nil
local f = Fake()
CC:StylePanelFrame(f, 0.6, 0.5, 0.1)
local b = f.backdrop
check("round: shared behaviour kept", f.strata == "MEDIUM" and f.movable and f.mouse and f.clamped)
check("round: rounded tooltip edge", b and b.edgeFile == "Interface\\Tooltips\\UI-Tooltip-Border", b and b.edgeFile)
check("round: edge 16, insets 4", b and b.edgeSize == 16 and b.insets.left == 4 and b.insets.right == 4
	and b.insets.top == 4 and b.insets.bottom == 4)
check("round: dark tiled fill", b and b.tile == true and b.tileSize == 32 and b.bgFile == "Interface\\DialogFrame\\UI-DialogBox-Background-Dark")
check("round: the window's own colours", f.bg and Close(f.bg[1], 0.05) and Close(f.bg[4], 0.9)
	and f.border and Close(f.border[1], 0.6) and Close(f.border[2], 0.5) and Close(f.border[3], 0.1) and Close(f.border[4], 0.85))
check("round: no skin font hook", next(f.scripts) == nil)
-- the insets are at least the edge's quarter so the fill meets the rounded corner
check("round: inset covers the edge's corner", b.insets.left * 4 >= b.edgeSize)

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
