-- The Looks (pass 6, RL6_SPEC): the frame styles (cdc, square, thin), flush sides in every style, the accent
-- (blue, class, custom) and edge sizes, background, opacity, border, fonts and the text size slider, header bars,
-- restyling open windows, the combat wait, the upgrade of old saved looks, the bar textures (LibSharedMedia
-- present, absent, a missing name), the CDC widget kit (each widget made, set, refreshed and restyled; the
-- dropdown's list, tabs wrapping, slider clamps, the color swatch against a stub picker per client API), the
-- ElvUI skin (a fake ElvUI global and a loaded check), and the fallback when ElvUI's tables are missing or wrong.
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

---------------------------------------------------------------- the cdc style (ElvUI absent): the mockup's window
Loaded({})
_G.ElvUI = nil
local MEDIA = "Interface\\AddOns\\CooldownCollaborator\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function Same(c, r, g, bb, a)
	return c and Close(c[1], r) and Close(c[2], g) and Close(c[3], bb) and (a == nil or Close(c[4], a))
end
local function count(set) local n = 0 for _ in pairs(set.pieces) do n = n + 1 end return n end
local function rect(t) return STUB_RECT(t) end
local function shown(set, key) return set.pieces[key]:IsShown() end
local BLUE = { 0.33, 0.64, 1 }
CC.db.look = CopyTable(CC.DEFAULTS.look)
local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
f:SetSize(300, 200)
f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
CC:StylePanelFrame(f, 0.6, 0.5, 0.1)
local look = f.cdcLook
check("cdc (default): drag, clamp", f.__movable and f.__clamped)
check("cdc: the look is on, no game backdrop", look ~= nil and look.style == "cdc" and f:GetBackdrop() == CC.ROUND_LOOK
	and f.__backdrop == nil)
check("cdc: nine fill, nine edge and nine inset pieces", count(look.fill) == 9 and count(look.edge) == 9 and count(look.inset) == 9)
check("cdc: the 12 unit disc, the 1 unit ring, the inset line inside it", look.fill.pieces.TL:GetTexture() == MEDIA .. "disc-12"
	and look.edge.pieces.BR:GetTexture() == MEDIA .. "ring-12-1" and look.inset.pieces.T:GetTexture() == MEDIA .. "inset-12-1",
	look.fill.pieces.TL:GetTexture())
local fr, tl, br, c = rect(f), rect(look.fill.pieces.TL), rect(look.edge.pieces.BR), rect(look.fill.pieces.C)
check("cdc: 12 unit corners in the frame's corners", math.abs(tl[1] - fr[1]) < 0.01 and math.abs(tl[4] - fr[4]) < 0.01
	and math.abs(tl[3] - tl[1] - 12) < 0.01 and math.abs(tl[4] - tl[2] - 12) < 0.01
	and math.abs(br[3] - fr[3]) < 0.01 and math.abs(br[2] - fr[2]) < 0.01)
check("cdc: the middle fills between them", math.abs(c[1] - fr[1] - 12) < 0.01 and math.abs(fr[3] - c[3] - 12) < 0.01
	and math.abs(fr[4] - c[4] - 12) < 0.01 and math.abs(c[2] - fr[2] - 12) < 0.01)
local overlap = false
local list = {}
for _, t in pairs(look.fill.pieces) do list[#list + 1] = rect(t) end
for i = 1, #list do
	for j = i + 1, #list do
		local a, bb = list[i], list[j]
		if a[1] < bb[3] - 0.01 and bb[1] < a[3] - 0.01 and a[2] < bb[4] - 0.01 and bb[2] < a[4] - 0.01 then overlap = true end
	end
end
check("cdc: the fill's pieces don't overlap", not overlap)
check("cdc: no ring piece in the middle", not shown(look.edge, "C") and not shown(look.inset, "C") and shown(look.fill, "C"))
local fc, ec, ic = look.fill.pieces.TR.__vertex, look.edge.pieces.L.__vertex, look.inset.pieces.B.__vertex
check("cdc: the window fill (0.047, 0.047, 0.078, 0.94)", Same(fc, 0.047, 0.047, 0.078, 0.94))
check("cdc: the edge is ACCENT (CDC blue) at 0.75, not the window's own color", Same(ec, BLUE[1], BLUE[2], BLUE[3], 0.75))
check("cdc: the inset line black 0.6", Same(ic, 0, 0, 0, 0.6))
local r1, g1, b1, a1 = f:GetBackdropColor()
local r2, g2, b2, a2 = f:GetBackdropBorderColor()
check("cdc: the backdrop color calls read back the window's own", Close(r1, 0.047) and Close(a1, 0.94) and Close(r2, 0.6) and Close(a2, 0.75))
f:SetBackdropBorderColor(1, 0, 0, 1)
local rr = f:GetBackdropBorderColor()
check("cdc: a later border color is read back, the edge stays ACCENT", rr == 1 and Same(look.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 1))
f:SetBackdropBorderColor(0.6, 0.5, 0.1, 0.75)
f:SetBackdropColor(0.2, 0.2, 0.2, 0.5)
check("cdc: a later fill color tints the fill only", Same(look.fill.pieces.C.__vertex, 0.2, 0.2, 0.2, 0.5)
	and Same(look.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3]))
f:SetBackdropColor(0.047, 0.047, 0.078, 0.94)
check("cdc: the sheen over the top 42 units, white 0.045", look.sheen.m:IsShown() and math.abs(rect(look.sheen.m)[4] - rect(look.sheen.m)[2] - 42) < 0.01
	and look.sheen.m:GetTexture() == MEDIA .. "round-sheen" and Same(look.sheen.m.__vertex, 1, 1, 1, 0.045))
check("cdc: no skin font hook", f.cdcSkinFonts == nil)
-- held (Panel.lua): GetBackdrop, SetBackdrop(nil), then back
local saved = f:GetBackdrop()
f:SetBackdrop(nil)
check("cdc: SetBackdrop(nil) hides every piece", f:GetBackdrop() == nil and not shown(look.fill, "C")
	and not shown(look.edge, "TL") and not shown(look.inset, "T") and not look.sheen.l:IsShown())
f:SetBackdrop(saved)
check("cdc: the saved look puts them back", f:GetBackdrop() == CC.ROUND_LOOK and shown(look.fill, "C")
	and shown(look.edge, "TL") and look.sheen.l:IsShown())
-- someone else's own backdrop: the look steps aside, then comes back
f:SetBackdrop({ bgFile = WHITE })
check("a foreign backdrop: the game's call, the look hidden", f.__backdrop ~= nil and not shown(look.fill, "C"))
f:SetBackdrop(saved)
check("  the look back, the foreign one cleared", f.__backdrop == nil and shown(look.fill, "C"))
-- a small frame (a tab) takes a smaller corner and no sheen; a gear pop-up's 10
local t = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
t:SetSize(80, 20)
t:SetPoint("TOP", UIParent, "TOP", 0, 0)
CC:StylePanelFrame(t, 0.33, 0.64, 1)
local tc = rect(t.cdcLook.fill.pieces.BL)
check("cdc: a 20 unit tall tab: 10 unit corners, no sheen", math.abs(tc[4] - tc[2] - 10) < 0.01 and not t.cdcLook.sheen.m:IsShown()
	and t.cdcLook.fill.pieces.BL:GetTexture() == MEDIA .. "disc-10")
CC:SetLookRadius(f, 10)
check("radius: a pop-up's corner 10", f.cdcLook.r == 10 and look.edge.pieces.TL:GetTexture() == MEDIA .. "ring-10-1")
CC:SetLookRadius(f, nil)
check("radius: back to the window's 12", f.cdcLook.r == 12)
-- edge sizes
CC:SetLook("edge", 2)
check("edge 2: the 2 unit ring, the inset line inside it", look.edge.pieces.T:GetTexture() == MEDIA .. "ring-12-2"
	and look.inset.pieces.T:GetTexture() == MEDIA .. "inset-12-2")
CC:SetLook("edge", 3)
check("edge 3", look.edge.pieces.T:GetTexture() == MEDIA .. "ring-12-3" and look.inset.pieces.T:GetTexture() == MEDIA .. "inset-12-3")
CC:SetLook("edge", 9)
check("edge: kept within 1 to 3", CC:LookOptions().edge == 3)
CC:SetLook("edge", 1)
CC:SetLook("border", false)
check("border off: no edge, the inset line at the frame's edge", not shown(look.edge, "TL") and not shown(look.edge, "T")
	and look.inset.pieces.T:GetTexture() == MEDIA .. "inset-12-0" and shown(look.fill, "C"))
CC:SetLook("border", true)
-- flush against a screen edge, every style: no curve and no edge on that side
CC:SetPanelFrameFlush(f, "left")
local tlc, lc, trc = look.fill.pieces.TL.__coords, look.edge.pieces.L.__coords, look.fill.pieces.TR.__coords
check("flush left (cdc): the left corners take the straight top strip, the left edge the clear middle",
	tlc and tlc[1] > 0.4 and tlc[2] < 0.6 and tlc[3] == 0 and lc and lc[1] > 0.4 and lc[2] < 0.6 and lc[3] > 0.4
	and trc and trc[1] == 0.5, tlc and table.concat(tlc, ","))
local fl = rect(look.fill.pieces.TL)
check("flush left (cdc): the fill reaches the frame's left edge", math.abs(fl[1] - rect(f)[1]) < 0.01)
CC:SetPanelFrameFlush(f, "top")
local tc2 = look.edge.pieces.T.__coords
check("flush top (cdc): the top edge the clear middle", tc2 and tc2[3] > 0.4 and tc2[4] < 0.6 and look.fill.pieces.TL.__coords[3] > 0.4)
for _, st in ipairs({ "square", "thin" }) do
	CC:SetLook("style", st)
	CC:SetPanelFrameFlush(f, "left")
	check("flush left (" .. st .. "): no left edge, the top and bottom edges reach the side", not shown(look.edge, "L")
		and shown(look.edge, "TL") and shown(look.edge, "R") and not shown(look.inset, "L") and shown(look.inset, "R"))
	CC:SetPanelFrameFlush(f, "top")
	check("flush top (" .. st .. "): no top edge", not shown(look.edge, "T") and shown(look.edge, "TL") and shown(look.edge, "B"))
end
-- pass 7: flush right (the panel on the right edge, the right tab) and bottom (the bottom dock, the up tab)
CC:SetLook("style", "cdc")
CC:SetPanelFrameFlush(f, "right")
local rc, trr = look.edge.pieces.R.__coords, look.fill.pieces.TR.__coords
check("flush right (cdc): the right corners straight, the right edge the clear middle", rc and rc[1] > 0.4 and rc[2] < 0.6
	and trr and trr[1] > 0.4 and trr[2] < 0.6 and look.fill.pieces.TL.__coords[1] == 0 and look.flush == "right")
check("flush right (cdc): the fill reaches the frame's right edge", math.abs(rect(look.fill.pieces.TR)[3] - rect(f)[3]) < 0.01)
CC:SetPanelFrameFlush(f, "bottom")
local bc = look.edge.pieces.B.__coords
check("flush bottom (cdc): the bottom corners straight, the bottom edge the clear middle", bc and bc[3] > 0.4 and bc[4] < 0.6
	and look.fill.pieces.BL.__coords[3] > 0.4 and look.fill.pieces.TL.__coords[3] == 0 and look.flush == "bottom")
check("flush bottom (cdc): the fill reaches the frame's bottom", math.abs(rect(look.fill.pieces.BL)[2] - rect(f)[2]) < 0.01)
for _, st in ipairs({ "square", "thin" }) do
	CC:SetLook("style", st)
	CC:SetPanelFrameFlush(f, "right")
	check("flush right (" .. st .. "): no right edge, the top and bottom edges reach the side", not shown(look.edge, "R")
		and shown(look.edge, "TR") and shown(look.edge, "L") and not shown(look.inset, "R") and shown(look.inset, "L"))
	CC:SetPanelFrameFlush(f, "bottom")
	check("flush bottom (" .. st .. "): no bottom edge", not shown(look.edge, "B") and shown(look.edge, "BL") and shown(look.edge, "T"))
end
CC:SetLook("style", "cdc")
CC:SetPanelFrameFlush(f, "middle")
check("flush: an unknown side is all round", look.flush == nil)
CC:SetPanelFrameFlush(f, nil)
-- the square styles
CC:SetLook("style", "square")
local e1 = rect(look.edge.pieces.TL)
check("square: square pieces (WHITE8X8), the edge 1 unit strips in ACCENT", look.square and look.fill.pieces.TL:GetTexture() == WHITE
	and look.edge.pieces.T:GetTexture() == WHITE and math.abs(e1[3] - e1[1] - 1) < 0.01 and math.abs(e1[4] - e1[2] - 1) < 0.01
	and Same(look.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.75) and not shown(look.edge, "C"))
CC:SetLook("edge", 3)
local e3, i3 = rect(look.edge.pieces.T), rect(look.inset.pieces.T)
check("square: edge 3, the inset line just inside it", math.abs(e3[4] - e3[2] - 3) < 0.01 and math.abs(rect(f)[4] - i3[4] - 3) < 0.01
	and math.abs(i3[4] - i3[2] - 1) < 0.01)
CC:SetLook("edge", 1)
check("square: the sheen square at its ends", look.sheen.l:IsShown() and look.sheen.l.__coords[1] > 0.9)
CC:SetLook("style", "thin")
check("thin: square, a dark edge (0, 0, 0, 0.9) instead of ACCENT", look.square and Same(look.edge.pieces.T.__vertex, 0, 0, 0, 0.9)
	and Same(look.shownEdge, 0, 0, 0, 0.9))
CC:SetLook("style", "cdc")
-- the accent: blue, class, custom repaint the edge, the accent textures and the kit
local accentTex = UIParent:CreateTexture(nil, "ARTWORK")
accentTex:SetTexture(WHITE)
CC:TintAccent(accentTex, 0.35)
check("accent: blue by default, a tinted texture at its alpha", Same(accentTex.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35))
local cc = CC.ClassColors[PLAYER.class]
CC:SetLook("accent", "class")
local ar, ag, ab = CC:LookAccent()
check("accent: class color on the edge and the tinted texture", Close(ar, cc[1]) and Close(ag, cc[2]) and Close(ab, cc[3])
	and Same(look.edge.pieces.T.__vertex, cc[1], cc[2], cc[3], 0.75) and Same(accentTex.__vertex, cc[1], cc[2], cc[3], 0.35))
CC:SetLook("accentRGB", { 0.9, 0.1, 0.5 })
CC:SetLook("accent", "custom")
check("accent: custom color", Same(look.edge.pieces.T.__vertex, 0.9, 0.1, 0.5, 0.75) and Same(accentTex.__vertex, 0.9, 0.1, 0.5, 0.35))
CC:TintAccent(accentTex, 0.8)
check("accent: tinted again at a new alpha (a hover)", Same(accentTex.__vertex, 0.9, 0.1, 0.5, 0.8))
CC:UntintAccent(accentTex)
CC:SetLook("accent", "blue")
check("accent: let go, a texture keeps its last tint", Same(accentTex.__vertex, 0.9, 0.1, 0.5, 0.8)
	and Same(look.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3]))
-- a frame that keeps its own edge (the tour bubble)
local bub = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
bub.cdcKeepEdge = true
CC:RoundLook(bub, 1, 0.82, 0, 0.05, 0.05, 0.08, 0.97)
check("tour bubble: its gold edge, its own fill", Same(bub.cdcLook.shownEdge, 1, 0.82, 0, 0.75) and Same(bub.cdcLook.shownBg, 0.05, 0.05, 0.08, 0.97)
	and bub.__backdrop == nil)
-- background and opacity
CC:SetLook("bg", "black")
check("background: black", Same(look.shownBg, 0, 0, 0, 0.94))
CC:SetLook("bg", "class")
check("background: class color, dimmed", Same(look.shownBg, cc[1] * 0.25, cc[2] * 0.25, cc[3] * 0.25))
CC:SetLook("bg", "dark")
CC:SetLook("alpha", 0.5)
check("opacity: the window's own times the slider; the inset line with it", Close(look.shownBg[4], 0.47)
	and Same(look.inset.pieces.T.__vertex, 0, 0, 0, 0.3))
CC:SetLook("alpha", 1)
-- hover fill (an edge tab)
CC:SetLookHover(f, 0.10, 0.14, 0.25)
check("hover: the frame's hover fill", Same(look.shownBg, 0.10, 0.14, 0.25, 0.94))
CC:SetLookHover(f, nil)
check("hover: back to its own", Same(look.shownBg, 0.047, 0.047, 0.078, 0.94))
-- a frame without BackdropTemplate takes the look, no error
local nb = CreateFrame("Frame", nil, UIParent)
nb:SetSize(100, 60)
local okNb = pcall(CC.StylePanelFrame, CC, nb, 1, 1, 1)
check("no BackdropTemplate: the look, no error", okNb and nb.cdcLook.round and shown(nb.cdcLook.fill, "C"))
-- every open window restyles at once
local onePanel, edgeTab = CC.onePanel, CC.panelEdgeTab
CC:SetLook("style", "square")
check("restyle: the one panel and its edge tab take it at once", onePanel and onePanel.cdcLook.style == "square"
	and edgeTab and edgeTab.cdcLook.style == "square")
-- in combat it waits for the fight's end
CC.inCombat = true
local now = CC:SetLook("style", "thin")
check("combat: the restyle waits", now == false and CC.lookPending == true and look.style == "square")
CC.inCombat = false
FireEvent("PLAYER_REGEN_ENABLED")
Advance(0.1)
check("combat: done at the fight's end", CC.lookPending == nil and look.style == "thin")
CC:SetLook("style", "cdc")
-- fonts: size (the slider's number) and face on a window's lines, its own font kept to go back to
local function FakeLine(file, size)
	local fl2 = { font = { file, size, "" } }
	function fl2:IsObjectType(ty) return ty == "FontString" end
	function fl2:GetFont() return self.font[1], self.font[2], self.font[3] end
	function fl2:SetFont(p, s, fg) self.font = { p, s, fg } end
	return fl2
end
local w = f
local line1, line2 = FakeLine("Fonts\\FRIZQT__.TTF", 12), FakeLine("Fonts\\ARIALN.TTF", 10)
w.GetRegions = function() return line1, line2 end
CC:SetLook("text", 1.15)
CC:SetLook("font", "morpheus")
check("fonts: the face on every line, each at its own size times the slider", line1.font[1] == "Fonts\\MORPHEUS.TTF"
	and line1.font[2] == 14 and line2.font[1] == "Fonts\\MORPHEUS.TTF" and line2.font[2] == 12)
CC:SetLook("font", "default")
check("fonts: WoW default keeps each line's own face", line1.font[1] == "Fonts\\FRIZQT__.TTF" and line2.font[1] == "Fonts\\ARIALN.TTF"
	and line1.font[2] == 14)
CC:SetLook("text", 1.4)
check("text size: the slider's top, 1.4", line1.font[2] == 17 and line2.font[2] == 14)
CC:SetLook("text", 2.5)
check("text size: kept within 0.8 to 1.4", CC:LookOptions().text == 1.4 and line1.font[2] == 17)
line2:SetFont("Fonts\\SKURRI.TTF", 16, "")   -- its code gave it another font since
CC:SetLook("text", 0.8)
check("fonts: a line's new font is the one sized", line2.font[1] == "Fonts\\SKURRI.TTF" and line2.font[2] == 13 and line1.font[2] == 10)
CC:SetLook("text", 1)
check("fonts: back to 1, every line as its code made it", line1.font[2] == 12 and line2.font[2] == 16)
local pop = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
CC:StylePanelFrame(pop, 1, 1, 1)
pop.cdcNoLookFont = true
local line3 = FakeLine("Fonts\\FRIZQT__.TTF", 12)
pop.GetRegions = function() return line3 end
local dlg = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
CC:RoundLook(dlg, 1, 1, 1)
local line4 = FakeLine("Fonts\\FRIZQT__.TTF", 12)
dlg.GetRegions = function() return line4 end
CC:SetLook("font", "skurri")
check("fonts: the gear pop-ups and the dialogs keep theirs", line3.font[1] == "Fonts\\FRIZQT__.TTF" and line4.font[1] == "Fonts\\FRIZQT__.TTF"
	and line1.font[1] == "Fonts\\SKURRI.TTF")
CC:SetLook("font", "default")
w.GetRegions, pop.GetRegions, dlg.GetRegions = nil, nil, nil
-- header bars: an ACCENT 0.18 strip
CC:SetLook("headers", "bar")
check("headers: gold text on a bar", CC:HeaderBarsOn() == true)
local holder = CreateFrame("Frame", nil, UIParent)
CC:SetHeaderBar(holder, true)
check("headers: an ACCENT 0.18 strip behind it", holder.cdcHeadBar and holder.cdcHeadBar:GetTexture() == CC.LOOK_HEADER_BAR
	and CC.LOOK_HEADER_BAR == WHITE and Same(holder.cdcHeadBar.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.18) and holder.cdcHeadBar:IsShown())
CC:SetHeaderBar(holder, false)
check("headers: off again", not holder.cdcHeadBar:IsShown())
-- Reset looks
CC:SetLook("style", "thin")
CC:SetLook("alpha", 0.6)
CC:SetLook("accent", "class")
CC:ResetLook()
check("reset looks: every one back to its default, the windows restyled", CC.db.look.style == "cdc" and CC.db.look.alpha == 1
	and CC.db.look.headers == "gold" and CC.db.look.accent == "blue" and CC.db.look ~= CC.DEFAULTS.look
	and CC.db.look.accentRGB ~= CC.DEFAULTS.look.accentRGB and look.style == "cdc" and f.__backdrop == nil)

---------------------------------------------------------------- old saved looks: upgraded once, quietly
local function Old(t)
	CC.db.look = t
	return CC:LookOptions()
end
local o = Old({ style = "dialog", alpha = 0.8, bg = "black", border = true, borderColor = "style", text = "normal", font = "friz", headers = "bar" })
check("upgrade: dialog -> cdc, style's own border -> blue, normal -> 1, the rest kept", o.style == "cdc" and o.accent == "blue"
	and o.text == 1 and o.alpha == 0.8 and o.bg == "black" and o.font == "friz" and o.headers == "bar"
	and CC.db.look.style == "cdc" and CC.db.look.borderColor == nil and CC.db.look.text == 1)
o = Old({ style = "tooltip", borderColor = "blue", text = "small" })
check("upgrade: tooltip -> cdc, blue -> blue, small -> 0.88", o.style == "cdc" and o.accent == "blue" and o.text == 0.88)
o = Old({ style = "round", borderColor = "class", text = "large" })
check("upgrade: round -> cdc, class -> class, large -> 1.15", o.style == "cdc" and o.accent == "class" and o.text == 1.15)
o = Old({ style = "thin", borderColor = "gold" })
check("upgrade: thin -> thin, gold -> a custom gold accent", o.style == "thin" and o.accent == "custom" and Same(o.accentRGB, 1, 0.82, 0)
	and CC.db.look.accent == "custom")
-- FillDefaults ran first (it fills accent = "blue"): the old border color still decides, once
local root = { look = { style = "round", borderColor = "class", text = "small" } }
CC:FillDefaults(root, { look = CC.DEFAULTS.look })
check("upgrade: after FillDefaults filled the new keys", root.look.accent == "blue" and root.look.borderColor == "class")
CC.db.look = root.look
o = CC:LookOptions()
check("  the old border color wins, and only once", o.accent == "class" and root.look.borderColor == nil and o.text == 0.88)
CC.db.look.accent = "blue"
check("  a later pick stays", CC:LookOptions().accent == "blue")
o = Old({ style = "nonsense", alpha = 0.1, font = "papyrus", text = 3, edge = 0, bar = "nope", accent = "pink", accentRGB = { 2, 0, 0 } })
check("bad values: each reads as its default (opacity 0.3 to 1, text 0.8 to 1.4, edge 1 to 3)", o.style == "cdc" and o.alpha == 0.3
	and o.font == "default" and o.text == 1.4 and o.edge == 1 and o.bar == "flat" and o.accent == "blue" and Same(o.accentRGB, 0.33, 0.64, 1))
CC.db.look = CopyTable(CC.DEFAULTS.look)
CC:ApplyLook()

---------------------------------------------------------------- bar textures
local keys = {}
for i, e in ipairs(CC.BAR_TEXTURES) do keys[i] = e.key end
check("bars: flat (WHITE8X8) first, the game's three, CDC soft", table.concat(keys, ",") == "flat,blizzard,raid,skills,soft"
	and CC.BAR_TEXTURES[1].path == WHITE and CC.BAR_TEXTURES[1][1] == "flat" and CC.BAR_TEXTURES[2][3] == "Interface\\TargetingFrame\\UI-StatusBar"
	and CC.BAR_TEXTURES[3].path == "Interface\\RaidFrame\\Raid-Bar-Hp-Fill"
	and CC.BAR_TEXTURES[4].path == "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar" and CC.BAR_TEXTURES[5].path == MEDIA .. "bar-soft",
	table.concat(keys, ","))
check("bars: flat by default", CC:BarTexture() == WHITE)
local sb = CreateFrame("StatusBar", nil, UIParent)
CC:RegisterBar(sb)
local tx = UIParent:CreateTexture(nil, "ARTWORK")
CC:RegisterBar(tx)
check("bars: a status bar and a texture take it", sb.__barTex == WHITE and tx:GetTexture() == WHITE)
CC:SetLook("bar", "blizzard")
check("bars: a game texture, on every registered bar at once", sb.__barTex == "Interface\\TargetingFrame\\UI-StatusBar"
	and tx:GetTexture() == "Interface\\TargetingFrame\\UI-StatusBar")
CC:SetLook("bar", "lsm:Smooth")
check("bars: a LibSharedMedia name without LibSharedMedia: flat", CC:BarTexture() == WHITE and sb.__barTex == WHITE)
local realStub = rawget(_G, "LibStub")
local media = { Smooth = "Interface\\AddOns\\SharedMedia\\statusbar\\Smooth", Glaze = "Interface\\AddOns\\SharedMedia\\statusbar\\Glaze" }
local lsm = {
	List = function(_, kind) if kind == "statusbar" then return { "Glaze", "Smooth" } end return {} end,
	Fetch = function(_, kind, name, noDefault) if kind == "statusbar" then return media[name] or (not noDefault and media.Glaze or nil) end end,
}
_G.LibStub = setmetatable({}, { __call = function(_, name, silent) if name == "LibSharedMedia-3.0" then return lsm end
	if not silent then error("no " .. name) end end })
local all = CC:BarTextureList()
check("bars: LibSharedMedia's status bars after the built-in ones, as lsm:<name>", #all == 7 and all[6].key == "lsm:Glaze"
	and all[7].key == "lsm:Smooth" and all[7].label == "Smooth" and all[7].path == media.Smooth and all == CC.BAR_TEXTURES)
CC:ApplyLook()
check("bars: a LibSharedMedia texture", CC:BarTexture() == media.Smooth and sb.__barTex == media.Smooth)
CC:SetLook("bar", "lsm:Gone")
check("bars: a saved LibSharedMedia name that is gone: flat", CC:BarTexture() == WHITE and sb.__barTex == WHITE)
lsm.Fetch = function() error("boom") end
CC:SetLook("bar", "lsm:Smooth")
check("bars: LibSharedMedia failing is flat, no error", CC:BarTexture() == WHITE)
_G.LibStub = realStub
CC:BarTextureList()
check("bars: LibSharedMedia gone again: the five", #CC.BAR_TEXTURES == 5)
CC:SetLook("bar", "flat")

---------------------------------------------------------------- the widget kit
local function Click(btn, ...) local fn = btn:GetScript("OnClick"); if fn then fn(btn, ...) end end
local function Enter(btn) btn:GetScript("OnEnter")(btn) end
local function Leave(btn) btn:GetScript("OnLeave")(btn) end
-- title button
local tb = CC:NewTitleButton(UIParent, "gear", "What the window shows")
check("title button: 18 x 18, the gear glyph in light text", tb:GetWidth() == 18 and tb:GetHeight() == 18
	and tb.icon:GetTexture() == MEDIA .. "icon-gear" and Same(tb.icon.__vertex, 0.91, 0.91, 0.91) and tb.icon:GetWidth() == 11)
check("title button: corner 6, fill white 0.04, edge ACCENT 0.45", tb.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-6"
	and tb.box.edge.pieces.TL:GetTexture() == MEDIA .. "ring-6-1" and Same(tb.box.fill.pieces.C.__vertex, 1, 1, 1, 0.04)
	and Same(tb.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.45))
Enter(tb)
check("title button: hover fill ACCENT 0.22, the glyph gold, its tip", Same(tb.box.fill.pieces.C.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.22)
	and Same(tb.icon.__vertex, 1, 0.82, 0) and GameTooltip:IsShown())
Leave(tb)
check("title button: back", Same(tb.box.fill.pieces.C.__vertex, 1, 1, 1, 0.04) and Same(tb.icon.__vertex, 0.91, 0.91, 0.91))
tb:SetIcon("close")
check("title button: another glyph", tb.icon:GetTexture() == MEDIA .. "icon-close" and tb.iconKey == "close")
for _, key in ipairs({ "gear", "undock", "orb", "close", "putback", "grip", "tri-right", "tri-down", "check" }) do
	tb:SetIcon(key)
end
check("title button: every kit glyph by key", tb.icon:GetTexture() == MEDIA .. "icon-check")
-- in-part button
local btn = CC:NewButton(UIParent, "Post plan")
check("button: 16 tall, its text + 16 wide", btn:GetHeight() == 16 and btn:GetWidth() == 9 * 6 + 16, btn:GetWidth())
check("button: corner 8, the gold-brown edge, red bottom, the gradient's top over it", btn.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-8"
	and Same(btn.box.edge.pieces.T.__vertex, 0.48, 0.39, 0.13) and Same(btn.box.fill.pieces.C.__vertex, 0.23, 0.03, 0.03)
	and btn.fade.pieces.T:GetTexture() == MEDIA .. "btn-fade-8" and Same(btn.fade.pieces.T.__vertex, 0.42, 0.08, 0.08)
	and Same(btn.label.__textColor, 1, 0.82, 0))
btn:SetText("Fix")
check("button: a new text refits", btn:GetWidth() == 3 * 6 + 16 and btn:GetText() == "Fix")
Enter(btn)
check("button: hover brighter", Same(btn.box.fill.pieces.C.__vertex, 0.23 * 1.3, 0.03 * 1.3, 0.03 * 1.3))
Leave(btn)
local fixed = CC:NewButton(UIParent, "Edit plan", 90)
fixed:SetText("Edit")
check("button: a set width stays", fixed:GetWidth() == 90)
-- a label never draws outside its button: one line, no wider than the button less its 8 padding each side
check("button: the label is no wider than the button inside its padding", btn.label:GetWidth() == btn:GetWidth() - 16
	and fixed.label:GetWidth() == 90 - 16, btn.label:GetWidth())
local tight = CC:NewButton(UIParent, "Tranquility - Marykatherin", 60)
check("button: a long text on a set width: the label is held to the button's inner width",
	tight.label:GetWidth() == 44 and tight.label:GetStringWidth() > tight.label:GetWidth(), tight.label:GetWidth())
tight:SetWidth(120)
check("  and follows the button when it is resized", tight.label:GetWidth() == 104, tight.label:GetWidth())
local clicked = false
btn:SetScript("OnClick", function() clicked = true end)
Click(btn)
check("button: its click is the caller's", clicked)
-- choice row
local pick = "a"
local row = CC:NewChoiceRow(UIParent, 200, { { "a", "Left" }, { "b", "Top" } }, function() return pick end, function(v) pick = v end)
local s1, s2 = row.buttons[1], row.buttons[2]
check("choice row: equal buttons, gap 3, 16 tall", row:GetHeight() == 16 and Close(s1:GetWidth(), 98.5) and Close(s2:GetWidth(), 98.5)
	and s2.__points[#s2.__points][4] == 98.5 + 3)
check("choice row: the chosen one gold on ACCENT 0.2, the other dim on white 0.04, edges ACCENT 0.3",
	s1.on and Same(s1.text.__textColor, 1, 0.82, 0) and Same(s1.box.fill.pieces.C.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.2)
	and not s2.on and Same(s2.text.__textColor, 0.60, 0.63, 0.67) and Same(s2.box.fill.pieces.C.__vertex, 1, 1, 1, 0.04)
	and Same(s2.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.3) and s1.text:GetText() == "Left")
Click(s2)
check("choice row: a click sets it and shows it", pick == "b" and s2.on and not s1.on)
pick = "a"
row:Refresh()
check("choice row: Refresh reads get()", s1.on and not s2.on)
row:SetChoices({ { value = "x", label = "One" }, { value = "y", label = "Two" }, { value = "z", label = "Three" } })
check("choice row: new choices (named fields too)", row.buttons[3]:IsShown() and row.buttons[3].value == "z"
	and Close(row.buttons[1]:GetWidth(), (200 - 6) / 3))
-- check
local on = false
local ck = CC:NewCheck(UIParent, "Show the boss", function() return on end, function(v) on = v end)
check("check: an 11 x 11 box, corner 3, its edge and fill, the label 7 to its right", ck.square:GetWidth() == 11
	and ck.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-3" and Same(ck.box.edge.pieces.T.__vertex, 0.50, 0.56, 0.66)
	and Same(ck.box.fill.pieces.C.__vertex, 0.07, 0.07, 0.07) and ck:GetWidth() == 18 + 13 * 6 and not ck.mark:IsShown())
Click(ck)
check("check: a click checks it, the green check shows", on == true and ck.mark:IsShown() and ck.mark:GetTexture() == MEDIA .. "icon-check"
	and Same(ck.mark.__vertex, 0.25, 0.86, 0.42))
on = false
ck:Refresh()
check("check: Refresh reads get()", not ck.mark:IsShown())
-- slider
local val = 1
local sets = 0
local sl = CC:NewSlider(UIParent, 180, "Size", 0.8, 1.5, 0.05, function() return val end, function(v) val = v; sets = sets + 1 end,
	function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end)
sl:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -300)
sl:Refresh()
check("slider: label, value, dim min and max", sl.label:GetText() == "Size" and sl.valueText:GetText() == "100%"
	and sl.low:GetText() == "80%" and sl.high:GetText() == "150%" and Same(sl.low.__textColor, 0.60, 0.63, 0.67))
check("slider: a thin track (white 0.1, 4 tall, corner 2), an ACCENT 10 x 10 round thumb", sl.rail:GetHeight() == 4
	and sl.railBox.fill.pieces.TL:GetTexture() == MEDIA .. "disc-2" and Same(sl.railBox.fill.pieces.C.__vertex, 1, 1, 1, 0.1)
	and sl.thumb:GetWidth() == 10 and sl.thumbBox.fill.pieces.TL:GetTexture() == MEDIA .. "disc-5"
	and Same(sl.thumbBox.fill.pieces.TL.__vertex, BLUE[1], BLUE[2], BLUE[3], 1))
sl:SetValue(3)
check("slider: clamps to its max, no set() from code", sl:GetValue() == 1.5 and sets == 0)
sl:SetValue(1.03)
check("slider: on the step", sl:GetValue() == 1.05, sl:GetValue())
-- no wheel, as the game's sliders: a page scrolled under the pointer never changes one (simulator check, 25 Nov)
check("slider: takes no mouse wheel", sl:GetScript("OnMouseWheel") == nil and sets == 0)
local tr = STUB_RECT(sl.track)
CURSOR_X, CURSOR_Y = tr[3] + 50, (tr[2] + tr[4]) / 2
STUB_MOUSE_UP = false
sl.track:GetScript("OnMouseDown")(sl.track, "LeftButton")
check("slider: a press on the track moves it (past the end: its max)", sl:GetValue() == 1.5 and sl.dragging and Close(val, 1.5))
CURSOR_X = tr[1] + 5 + (tr[3] - tr[1] - 10) / 2
sl.track:GetScript("OnUpdate")(sl.track, 0.016)
check("slider: dragging follows the cursor", Close(sl:GetValue(), 1.15), sl:GetValue())
STUB_MOUSE_UP = true
sl.track:GetScript("OnUpdate")(sl.track, 0.016)
check("slider: a drag always ends (the button up)", not sl.dragging and sl.track:GetScript("OnUpdate") == nil)
STUB_MOUSE_UP = nil
-- dropdown
local choice = "friz"
local items = { { "default", "WoW default" }, { "friz", "Friz Quadrata" }, { "arialn", "Arial Narrow" } }
local dd = CC:NewDropdown(UIParent, 150, items, function() return choice end, function(v) choice = v end)
dd:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 300, -300)
check("dropdown: a field (fill black 0.45, ACCENT 0.35 edge, corner 6), its label, a small down triangle", dd:GetHeight() == 20
	and Same(dd.box.fill.pieces.C.__vertex, 0, 0, 0, 0.45) and Same(dd.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35)
	and dd.text:GetText() == "Friz Quadrata" and dd.arrow:GetTexture() == MEDIA .. "icon-tri-down")
Click(dd)
local dl = CC.dropList
check("dropdown: a click opens its CDC list in the pop style, the current one gold", dl and dl:IsShown() and dl.owner == dd
	and dl.rows[3]:IsShown() and dl.rows[2].text:GetText() == "Friz Quadrata" and Same(dl.rows[2].text.__textColor, 1, 0.82, 0)
	and dl.cdcLook and dl.cdcLook.radius == 10 and dl.catcher:IsShown())
Click(dl.rows[3])
check("dropdown: a pick sets it and closes the list", choice == "arialn" and not dl:IsShown() and dd.text:GetText() == "Arial Narrow"
	and not dl.catcher:IsShown())
Click(dd)
dl.catcher:GetScript("OnMouseDown")(dl.catcher, "LeftButton")
check("dropdown: a click elsewhere closes it", not dl:IsShown() and choice == "arialn")
-- Escape: the list takes it alone (not a special frame, or Escape would close the window under it too); every
-- other key goes on to the game. SetPropagateKeyboardInput is never called in combat.
local keys = {}
dl.SetPropagateKeyboardInput = function(_, v) keys[#keys + 1] = v end
dl.EnableKeyboard = function(_, v) keys.on = v end
check("dropdown: not a special frame (Escape closes only the list)", _G.CooldownCollaboratorDropList == dl
	and not (function() for _, n in ipairs(UISpecialFrames) do if n == "CooldownCollaboratorDropList" then return true end end end)())
Click(dd)
check("dropdown: open, it takes keys and lets them through", dl:IsShown() and keys.on == true and keys[#keys] == true)
dl:GetScript("OnKeyDown")(dl, "W")
check("dropdown: another key passes and the list stays", dl:IsShown() and keys[#keys] == true)
dl:GetScript("OnKeyDown")(dl, "ESCAPE")
check("dropdown: Escape is kept and closes the list", not dl:IsShown() and keys[#keys] == false)
local realLockdown, nKeys = InCombatLockdown, #keys
InCombatLockdown = function() return true end
Click(dd)
dl:GetScript("OnKeyDown")(dl, "ESCAPE")
check("dropdown: in combat no keyboard call, no keys taken (Escape last kept them), Escape still closes it",
	#keys == nKeys and keys.on == false and not dl:IsShown())
InCombatLockdown = realLockdown
Click(dd)
Click(dd)
check("dropdown: out of combat again it takes keys", keys.on == true and keys[#keys] == true and not dl:IsShown())
dl.SetPropagateKeyboardInput, dl.EnableKeyboard = nil, nil
Click(dd)
Click(dd)
check("dropdown: a second click on the field closes it", not dl:IsShown())
local many = {}
for i = 1, 30 do many[i] = { i, "Item " .. i } end
local n2 = 25
local dd2 = CC:NewDropdown(UIParent, 120, function() return many end, function() return n2 end, function(v) n2 = v end)
Click(dd2)
check("dropdown: items from a function, at most 12 rows, opened at the current one", dl:IsShown() and dl.rows[12]:IsShown()
	and (not dl.rows[13] or not dl.rows[13]:IsShown()) and dl.rows[12].text:GetText() == "Item 25" and dl.thumb:IsShown())
dl:GetScript("OnMouseWheel")(dl, -10)
check("dropdown: the wheel scrolls it, within the list", dl.rows[12].text:GetText() == "Item 30")
dd2:Hide()
check("dropdown: its field hiding closes it", not dl:IsShown())
-- text tabs
local tabs = CC:NewTextTabs(UIParent)
local picked
tabs:SetTabs({ { "raid", "Raid lead", true }, { "check", "Pull", true }, { "main", "Cooldowns" }, { "ess", "Essentials" }, { "dead", "Dead" } })
tabs:SetOnSelect(function(k) picked = k end)
tabs:Select("main")
local h1 = tabs:Layout(400)
check("tabs: one row when they fit (18 + the 1 unit line)", h1 == 19 and tabs.rows == 1)
local ta, tm, te = tabs.tabs[1], tabs.tabs[3], tabs.tabs[4]
check("tabs: text only, padding 7: the chosen gold on ACCENT 0.18 (top corners 7), leader tabs pale gold, the rest dim",
	tm:GetWidth() == 9 * 6 + 14 and Same(tm.text.__textColor, 1, 0.82, 0) and Same(tm.box.fill.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.18)
	and tm.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-7" and tm.box.fill.pieces.BL.__coords[3] > 0.4
	and Same(ta.text.__textColor, 0.85, 0.75, 0.44) and Same(te.text.__textColor, 0.60, 0.63, 0.67) and not te.box.fill.pieces.C:IsShown())
check("tabs: the line under the row ACCENT 0.35, the grip at its right end", Same(tabs.line.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35)
	and tabs.grip:IsShown() and tabs.grip.icon:GetTexture() == MEDIA .. "icon-grip")
local h2 = tabs:Layout(150)
check("tabs: they wrap to more rows only when they don't fit", tabs.rows >= 3 and h2 == tabs.rows * 18 + (tabs.rows - 1) * 2 + 1, h2)
Click(te)
check("tabs: a click selects it and says so", picked == "ess" and te.on and not tm.on and Same(te.text.__textColor, 1, 0.82, 0))
-- grip
local grip = tabs.grip
Enter(grip)
check("grip: gold with an ACCENT 0.14 fill on hover", Same(grip.icon.__vertex, 1, 0.82, 0) and grip.box.fill.pieces.C:IsShown()
	and Same(grip.box.fill.pieces.C.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.14))
Leave(grip)
check("grip: grey again, no fill", Same(grip.icon.__vertex, 0.60, 0.63, 0.67) and not grip.box.fill.pieces.C:IsShown())
-- scroll
local sc = CC:NewScroll(UIParent)
sc:SetSize(100, 100)
sc:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 500, -300)
sc:SetContentHeight(50)
check("scroll: no bar while it all fits, the content full width", not sc.bar:IsShown() and sc.child:GetWidth() == 100)
sc:SetContentHeight(300)
check("scroll: the thin bar once taller: a 6 wide thumb (0.23, 0.29, 0.40), corner 3", sc.bar:IsShown() and sc.thumb:GetWidth() == 6
	and Close(sc.thumb:GetHeight(), 100 * 100 / 300) and Same(sc.thumbBox.fill.pieces.C.__vertex, 0.23, 0.29, 0.40)
	and sc.thumbBox.fill.pieces.TL:GetTexture() == MEDIA .. "disc-3" and sc.child:GetWidth() == 92)
sc:GetScript("OnMouseWheel")(sc, -1)
check("scroll: the wheel scrolls", sc.offset == 20)
sc:SetScroll(999)
check("scroll: within its content", sc.offset == 200)
STUB_MOUSE_UP = false
CURSOR_X, CURSOR_Y = 0, 400
sc.thumb:GetScript("OnMouseDown")(sc.thumb, "LeftButton")
CURSOR_Y = 400 + 1000
sc.thumb:GetScript("OnUpdate")(sc.thumb, 0.016)
check("scroll: the thumb drags", sc.offset == 0)
STUB_MOUSE_UP = true
sc.thumb:GetScript("OnUpdate")(sc.thumb, 0.016)
check("scroll: a thumb drag always ends", sc.dragFrom == nil and sc.thumb:GetScript("OnUpdate") == nil)
STUB_MOUSE_UP = nil
-- badge
local bd = CC:NewBadge(UIParent)
bd:SetCount(12)
check("badge: min 14 x 14, corner 7, (0.85, 0.19, 0.16), white text", bd:IsShown() and bd:GetHeight() == 14 and bd:GetWidth() == 18
	and bd.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-7" and Same(bd.box.fill.pieces.C.__vertex, 0.85, 0.19, 0.16)
	and bd.text:GetText() == "12")
bd:SetCount(3)
check("badge: one figure: 14 wide", bd:GetWidth() == 14)
bd:SetCount(0)
check("badge: none: hidden", not bd:IsShown())
-- edge tabs
local lt = CC:NewEdgeTab(UIParent, "left")
check("edge tab (left): 19 x 66, part of the frame: the window's fill and edge, no edge on the screen's side, corners 9",
	lt:GetWidth() == 19 and lt:GetHeight() == 66 and lt.cdcLook.flush == "left" and lt.cdcLook.r == 9
	and lt.cdcLook.fill.pieces.TR:GetTexture() == MEDIA .. "disc-9" and Same(lt.cdcLook.shownBg, 0.047, 0.047, 0.078, 0.94)
	and Same(lt.cdcLook.shownEdge, BLUE[1], BLUE[2], BLUE[3], 0.75))
check("edge tab (left): CDC in gold up its length (a Media texture)", lt.word:GetTexture() == MEDIA .. "word-cdc"
	and Same(lt.word.__vertex, 1, 0.82, 0) and lt.word:GetHeight() == 32)
lt:SetBadge(3)
local lbp = lt.badge.__points[#lt.badge.__points]
check("edge tab (left): its badge at (+9, +7) off the top right", lt.badge:IsShown() and lbp[1] == "TOPRIGHT" and lbp[4] == 9 and lbp[5] == 7)
lt:SetBadge(nil)
check("edge tab: no count, no badge", not lt.badge:IsShown())
Enter(lt)
check("edge tab: hover fill (0.10, 0.14, 0.25)", Same(lt.cdcLook.shownBg, 0.10, 0.14, 0.25))
Leave(lt)
check("edge tab: its own fill again", Same(lt.cdcLook.shownBg, 0.047, 0.047, 0.078, 0.94))
local tt = CC:NewEdgeTab(UIParent, "top")
tt:SetLabel("RAID LEAD")
check("edge tab (top): 20 tall, 14 padding, the caps label in gold", tt:GetHeight() == 20 and tt:GetWidth() == 14 + 9 * 6 + 14
	and tt.cdcLook.flush == "top" and Same(tt.label.__textColor, 1, 0.82, 0))
tt:SetNext("0:41")
check("edge tab (top): the next call's countdown in light text", tt:GetWidth() == 14 + 9 * 6 + 6 + 4 * 6 + 14
	and Same(tt.nextText.__textColor, 0.91, 0.91, 0.91))
tt:SetNext("0:41", true)
check("edge tab (top): red when late", Same(tt.nextText.__textColor, 1, 0.35, 0.31))
tt:SetNext(nil)
check("edge tab (top): no next call: label only", tt:GetWidth() == 14 + 9 * 6 + 14 and not tt.nextText:IsShown())
tt:SetBadge(2)
local tbp = tt.badge.__points[#tt.badge.__points]
check("edge tab (top): its badge at (+9, -6)", tbp[4] == 9 and tbp[5] == -6)
-- pass 7: the right tab (the left one mirrored) and the up tab (standing on a bottom-docked panel)
local rt = CC:NewEdgeTab(UIParent, "right")
check("edge tab (right): 19 x 66, no edge on its right (the panel's side), corners 9, the window's fill and edge",
	rt.side == "right" and rt:GetWidth() == 19 and rt:GetHeight() == 66 and rt.cdcLook.flush == "right" and rt.cdcLook.r == 9
	and rt.cdcLook.fill.pieces.TL:GetTexture() == MEDIA .. "disc-9" and Same(rt.cdcLook.shownBg, 0.047, 0.047, 0.078, 0.94)
	and Same(rt.cdcLook.shownEdge, BLUE[1], BLUE[2], BLUE[3], 0.75))
check("edge tab (right): CDC up its length as on the left (the same Media texture, unturned)", rt.word:GetTexture() == MEDIA .. "word-cdc"
	and Same(rt.word.__vertex, 1, 0.82, 0) and rt.word:GetHeight() == 32 and rt.word.__coords == nil)
rt:SetBadge(1)
local rbp = rt.badge.__points[#rt.badge.__points]
check("edge tab (right): its badge at (-9, +7) off the top left", rt.badge:IsShown() and rbp[1] == "TOPLEFT" and rbp[4] == -9 and rbp[5] == 7)
Enter(rt)
check("edge tab (right): hover fill", Same(rt.cdcLook.shownBg, 0.10, 0.14, 0.25))
Leave(rt)
local ut = CC:NewEdgeTab(UIParent, "up")
check("edge tab (up): 22 tall (20 above the panel, 2 into it), 14 padding, CDC in gold, no edge on its bottom, corners 9",
	ut.side == "up" and ut:GetHeight() == 22 and ut.reach == 2 and ut:GetWidth() == 14 + 3 * 6 + 14 and ut.label:GetText() == "CDC"
	and Same(ut.label.__textColor, 1, 0.82, 0) and ut.cdcLook.flush == "bottom" and ut.cdcLook.r == 9 and ut.nextText == nil)
check("edge tab (up): the upper corners round, the lower ones straight", ut.cdcLook.fill.pieces.TL.__coords[3] == 0
	and ut.cdcLook.fill.pieces.BL.__coords[3] > 0.4 and ut.cdcLook.edge.pieces.B.__coords[3] > 0.4)
check("edge tab (up): an opaque fill, the panel's edge doesn't show through", Same(ut.cdcLook.shownBg, 0.047, 0.047, 0.078, 1)
	and Same(ut.cdcLook.shownEdge, BLUE[1], BLUE[2], BLUE[3], 0.75))
ut:SetBadge(2)
local ubp = ut.badge.__points[#ut.badge.__points]
check("edge tab (up): its badge at (+9, +7) off the top right", ut.badge:IsShown() and ubp[1] == "TOPRIGHT" and ubp[4] == 9 and ubp[5] == 7)
ut:SetNext("0:41")
check("edge tab (up): no next-call text", ut:GetWidth() == 14 + 3 * 6 + 14)
Enter(ut)
check("edge tab (up): hover fill", Same(ut.cdcLook.shownBg, 0.10, 0.14, 0.25))
Leave(ut)
check("edge tab: an unknown side is the left one", CC:NewEdgeTab(UIParent, "down").side == "left")
for _, st in ipairs({ "square", "thin", "cdc" }) do
	CC:SetLook("style", st)
	local sq = st ~= "cdc"
	check("edge tabs (" .. st .. "): right flush right, up flush bottom, the edge kept off that side",
		rt.cdcLook.style == st and ut.cdcLook.style == st and rt.cdcLook.flush == "right" and ut.cdcLook.flush == "bottom"
		and (not sq or (not shown(rt.cdcLook.edge, "R") and shown(rt.cdcLook.edge, "L") and not shown(ut.cdcLook.edge, "B")
		and shown(ut.cdcLook.edge, "T"))))
end
-- the edge glow: a 4 unit ACCENT 0.6 strip along a screen edge or a stretch of it
local gl = CC:NewEdgeGlow()
check("edge glow: hidden at first, ACCENT 0.6", not gl:IsShown() and Same(gl.tex.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.6))
local UW, UH = UIParent:GetWidth(), UIParent:GetHeight()
gl:ShowAlong("left")
local gr = rect(gl)
check("edge glow: the whole left edge, 4 wide", gl:IsShown() and math.abs(gr[1]) < 0.01 and math.abs(gr[3] - 4) < 0.01
	and math.abs(gr[4] - gr[2] - UH) < 0.01, table.concat(gr, ","))
gl:ShowAlong("right", 100, 300)
gr = rect(gl)
check("edge glow: a stretch of the right edge", math.abs(gr[3] - UW) < 0.01 and math.abs(gr[3] - gr[1] - 4) < 0.01
	and math.abs(gr[4] - (UH - 100)) < 0.01 and math.abs(gr[2] - (UH - 300)) < 0.01, table.concat(gr, ","))
gl:ShowAlong("bottom", 0, 400)
gr = rect(gl)
check("edge glow: the bottom left of the bars", math.abs(gr[2]) < 0.01 and math.abs(gr[4] - 4) < 0.01 and math.abs(gr[3] - 400) < 0.01)
CC:SetLook("accent", "custom")
CC:SetLook("accentRGB", { 1, 0, 0 })
CC:ApplyLook()
check("edge glow: follows the accent", Same(gl.tex.__vertex, 1, 0, 0, 0.6))
CC:SetLook("accent", "blue")
CC:ApplyLook()
gl:Hide()
-- the action bars' rect: the union of the game's bottom bar frames that are shown low on the screen, else the
-- center third, 90 tall
local realBars = {}
for _, n in ipairs(CC.ACTION_BAR_FRAMES) do
	realBars[n] = rawget(_G, n)
	_G[n] = nil
end
check("action bars: the frames read are the bottom row's on every client", table.concat(CC.ACTION_BAR_FRAMES, ",")
	== "MainActionBar,MainMenuBar,MainMenuBarArtFrame,MultiBarBottomLeft,MultiBarBottomRight,MicroMenuContainer,BagsBar")
local l0, r0, t0 = CC:ActionBarsRect()
check("action bars: none found: the center third, 90 tall", math.abs(l0 - UW / 3) < 0.01 and math.abs(r0 - UW * 2 / 3) < 0.01 and t0 == 90,
	string.format("%.1f %.1f %.1f", l0, r0, t0))
local function Bar(name, w, h, x, y, scale)
	local b = CreateFrame("Frame", name, UIParent)
	b:SetSize(w, h)
	if scale then b:SetScale(scale) end
	b:SetPoint("BOTTOM", UIParent, "BOTTOM", x, y)
	_G[name] = b
	return b
end
local function BarAt(name, l, b, w, h)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetSize(w, h)
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
	_G[name] = f
	return f
end
local mb = Bar("MainActionBar", 500, 45, 0, 20)
local l1, r1, t1 = CC:ActionBarsRect()
check("action bars: the main bar (MainActionBar)", math.abs(l1 - (UW / 2 - 250)) < 0.01 and math.abs(r1 - (UW / 2 + 250)) < 0.01
	and math.abs(t1 - 65) < 0.01, string.format("%.1f %.1f %.1f", l1, r1, t1))
local bl = Bar("MultiBarBottomLeft", 500, 45, 0, 70)
local br = Bar("MultiBarBottomRight", 300, 45, 380, 20)
local l2, r2, t2 = CC:ActionBarsRect()
check("action bars: the bottom bars join the union", math.abs(l2 - (UW / 2 - 250)) < 0.01 and math.abs(r2 - (UW / 2 + 530)) < 0.01
	and math.abs(t2 - 115) < 0.01, string.format("%.1f %.1f %.1f", l2, r2, t2))
br:Hide()
bl:ClearAllPoints()
bl:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 10, -10)
local l3, r3, t3 = CC:ActionBarsRect()
check("action bars: a hidden bar and a bar moved to the top are left out", math.abs(l3 - (UW / 2 - 250)) < 0.01
	and math.abs(r3 - (UW / 2 + 250)) < 0.01 and math.abs(t3 - 65) < 0.01, string.format("%.1f %.1f %.1f", l3, r3, t3))
mb:SetScale(0.8)
local l4, r4, t4 = CC:ActionBarsRect()
check("action bars: a scaled bar in UIParent units", math.abs((r4 - l4) - 400) < 0.01 and math.abs(t4 - 52) < 0.01,
	string.format("%.1f %.1f %.1f", l4, r4, t4))
mb:SetScale(1)
mb:Hide()
local mm = Bar("MainMenuBar", 1024, 53, 0, 0)
local l5, r5 = CC:ActionBarsRect()
check("action bars: the Classic family's MainMenuBar when MainActionBar is hidden", math.abs((r5 - l5) - 1024) < 0.01, r5 - l5)
mm:ClearAllPoints()
mm:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
mm:SetWidth(200)
local l6, r6, t6 = CC:ActionBarsRect()
check("action bars: a main bar off the center line still counts (no center-line rule)", math.abs(l6) < 0.01
	and math.abs(r6 - 200) < 0.01 and math.abs(t6 - 53) < 0.01, string.format("%.1f %.1f %.1f", l6, r6, t6))
mm:Hide()
-- Forever 1.60.1, Edit Mode's Modern preset, measured in the client simulator at 1366 x 768: the main bar at
-- 95..657 (left of the center line), the micro menu at 662..937, the bags at 944..1259, the bottom bars hidden
local fm = BarAt("MainActionBar", 95, 2, 562, 45)
local fmm = BarAt("MicroMenuContainer", 662, 6, 275, 40)
local fbg = BarAt("BagsBar", 944, 2, 315, 40)
bl:Hide()
local l9, r9, t9 = CC:ActionBarsRect()
check("action bars: Forever's Modern layout: main bar, micro menu and bags, 95..1259", math.abs(l9 - 95) < 0.01
	and math.abs(r9 - 1259) < 0.01 and math.abs(t9 - 47) < 0.01, string.format("%.1f %.1f %.1f", l9, r9, t9))
fbg:Hide()
local _, r10 = CC:ActionBarsRect()
check("  the bags hidden: up to the micro menu's right side", math.abs(r10 - 937) < 0.01, r10)
fbg:Show()
fbg:ClearAllPoints()
fbg:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 944, UH * 0.5)
local _, r11 = CC:ActionBarsRect()
check("  the bags moved above the bottom 35%: left out", math.abs(r11 - 937) < 0.01, r11)
fm:Hide(); fmm:Hide(); fbg:Hide()
_G.MainActionBar = { IsVisible = function() error("hidden value") end }
local l7, _, t7 = CC:ActionBarsRect()
check("action bars: a frame that errors on read is skipped, no error", math.abs(l7 - UW / 3) < 0.01 and t7 == 90)
local realICL = InCombatLockdown
InCombatLockdown = function() return true end
mm:Show()
mm:SetWidth(1024)
mm:ClearAllPoints()
mm:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
local l8, r8 = CC:ActionBarsRect()
check("action bars: read in combat the same way", math.abs((r8 - l8) - 1024) < 0.01)
InCombatLockdown = realICL
mm:Hide()
for _, n in ipairs(CC.ACTION_BAR_FRAMES) do _G[n] = realBars[n] end
-- color swatch, against a stub picker that does what this client's ColorPickerFrame does
local swatchC = { 0.33, 0.64, 1 }
local sw = CC:NewColorSwatch(UIParent, function() return swatchC[1], swatchC[2], swatchC[3] end,
	function(r, g, b) swatchC = { r, g, b } end)
check("swatch: its color, an ACCENT 0.35 edge, corner 3", sw:GetWidth() == 16 and Same(sw.box.fill.pieces.C.__vertex, 0.33, 0.64, 1)
	and Same(sw.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35))
local realCPF = rawget(_G, "ColorPickerFrame")
local function Picker(retail)
	local cpf = { shown = false, rgb = { 1, 1, 1 } }
	function cpf:Show() self.shown = true end
	function cpf:Hide() self.shown = false end
	if retail then
		-- Retail (Blizzard_ColorPickerFrame Mainline): GetColorRGB is the mixin's, reading its Content.ColorPicker
		cpf.Content = { ColorPicker = { GetColorRGB = function() return cpf.rgb[1], cpf.rgb[2], cpf.rgb[3] end,
			SetColorRGB = function(_, r, g, b) cpf.rgb = { r, g, b } end } }
		function cpf:GetColorRGB() return self.Content.ColorPicker:GetColorRGB() end
		function cpf:SetColorRGB(r, g, b) self.Content.ColorPicker:SetColorRGB(r, g, b) end
	else
		-- Classic family (Era, TBC, MoP, Forever): the frame is a ColorSelect, GetColorRGB its own
		function cpf:GetColorRGB() return self.rgb[1], self.rgb[2], self.rgb[3] end
		function cpf:SetColorRGB(r, g, b) self.rgb = { r, g, b } end
	end
	-- every client: ColorPickerFrameMixin:SetupColorPickerAndShow(info)
	function cpf:SetupColorPickerAndShow(info)
		self.swatchFunc, self.hasOpacity, self.opacityFunc = info.swatchFunc, info.hasOpacity, info.opacityFunc
		self.previousValues = { r = info.r, g = info.g, b = info.b, a = info.opacity }
		self.cancelFunc = info.cancelFunc
		self:SetColorRGB(info.r, info.g, info.b)
		self:Show()
	end
	return cpf
end
local cpf = Picker(FLAVOR == "retail")
_G.ColorPickerFrame = cpf
Click(sw)
check("swatch: a click opens the game's color picker on its color", cpf.shown and cpf.hasOpacity == false
	and cpf.previousValues.r == 0.33 and type(cpf.swatchFunc) == "function")
cpf:SetColorRGB(0.9, 0.2, 0.1)
cpf.swatchFunc()
check("swatch: the picked color is set as it moves", Same(swatchC, 0.9, 0.2, 0.1) and Same(sw.box.fill.pieces.C.__vertex, 0.9, 0.2, 0.1))
cpf.cancelFunc(cpf.previousValues)
check("swatch: Cancel puts the old color back", Same(swatchC, 0.33, 0.64, 1) and Same(sw.box.fill.pieces.C.__vertex, 0.33, 0.64, 1))
-- a picker with only the old fields (before SetupColorPickerAndShow): the fallback
local old = { rgb = { 1, 1, 1 } }
function old:Show() self.shown = true end
function old:Hide() self.shown = false end
function old:GetColorRGB() return self.rgb[1], self.rgb[2], self.rgb[3] end
function old:SetColorRGB(r, g, b) self.rgb = { r, g, b } end
_G.ColorPickerFrame = old
Click(sw)
old:SetColorRGB(0.1, 0.5, 0.1)
old.func()
check("swatch: the old picker fields as a fallback", old.shown and Same(swatchC, 0.1, 0.5, 0.1))
old.cancelFunc(old.previousValues)
check("  and its Cancel", Same(swatchC, 0.33, 0.64, 1))
_G.ColorPickerFrame = nil
check("swatch: no picker at all is no error", pcall(Click, sw))
_G.ColorPickerFrame = realCPF
-- header line
local hl = CC:NewHeaderLine(UIParent)
check("header line: 1 unit of ACCENT 0.2", hl:GetHeight() == 1 and Same(hl.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.2))
-- rounded fill: the disc nine-slices on the parent's own layer, placed by a frame with no art
local rfHost = CreateFrame("Button", nil, UIParent)
rfHost:SetSize(120, 20)
local rf = CC:NewRoundFill(rfHost, "HIGHLIGHT", nil, 8)
rf:SetAllPoints()
rf:SetColor(1, 0.35, 0.31, 0.12)
check("rounded fill: the parent's pieces, disc-8, its color", rf.shape.pieces.TL.__parent == rfHost
	and rf.shape.pieces.C:GetTexture() == MEDIA .. "disc-8" and Same(rf.shape.pieces.C.__vertex, 1, 0.35, 0.31, 0.12)
	and rf.__anchors[1][2] == rfHost and rf:IsShown())
rf:SetSize(40, 6)
check("rounded fill: the corner fits the box (half its smaller side)", rf.shape.pieces.C:GetTexture() == MEDIA .. "disc-3")
rf:SetSize(120, 20)
rf:TintAccent(0.1)
check("rounded fill: ACCENT at an alpha", Same(rf.shape.pieces.C.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.1))
rf:Hide()
check("rounded fill: hidden, its pieces hide", not rf:IsShown() and not rf.shape.pieces.C:IsShown() and not rf.shape.pieces.TL:IsShown())
rf:SetShown(true)
check("rounded fill: shown again", rf:IsShown() and rf.shape.pieces.C:IsShown() and rf.shape.pieces.BR:IsShown())
-- the edit box in its `.pe-in` field, and greying it
local eb = CC:NewEditBox(UIParent, 80, 20, "CCSkinTestEdit")
check("edit box: in the kit's field (fill black 0.45, ACCENT 0.35 edge), light text, 5 in", eb.field and eb:GetParent() == eb.field
	and eb.field:GetWidth() == 80 and Same(eb.field.box.fill.pieces.C.__vertex, 0, 0, 0, 0.45)
	and Same(eb.field.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35) and eb.__anchors[1][4] == 5
	and not eb.field.arrow:IsShown() and eb.field:GetScript("OnClick") == nil)
CC:SetFieldEnabled(eb, false)
check("edit box: greyed (dim text, a white 0.12 edge)", Same(eb.field.box.edge.pieces.T.__vertex, 1, 1, 1, 0.12)
	and Same(eb.__textColor, 0.60, 0.63, 0.67))
CC:SetFieldEnabled(eb, true)
check("edit box: on again", Same(eb.field.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.35))
-- the kit restyles with the Looks
CC:SetLook("style", "square")
check("kit restyle: the Square style squares the kit (WHITE8X8 pieces)", tb.box.fill.pieces.TL:GetTexture() == WHITE
	and btn.box.fill.pieces.TL:GetTexture() == WHITE and dd.box.edge.pieces.T:GetTexture() == WHITE
	and bd.box.fill.pieces.TL:GetTexture() == WHITE and lt.cdcLook.square and rf.shape.pieces.TL:GetTexture() == WHITE)
CC:SetLook("accentRGB", { 0.2, 0.9, 0.3 })
CC:SetLook("accent", "custom")
check("kit restyle: a new accent on the kit's edges, fills, lines and thumbs", Same(tb.box.edge.pieces.T.__vertex, 0.2, 0.9, 0.3, 0.45)
	and Same(s1.box.edge.pieces.T.__vertex, 0.2, 0.9, 0.3, 0.3) and Same(tabs.line.__vertex, 0.2, 0.9, 0.3, 0.35)
	and Same(sl.thumbBox.fill.pieces.C.__vertex, 0.2, 0.9, 0.3, 1) and Same(hl.__vertex, 0.2, 0.9, 0.3, 0.2)
	and Same(dd.box.edge.pieces.T.__vertex, 0.2, 0.9, 0.3, 0.35) and Same(rf.shape.pieces.C.__vertex, 0.2, 0.9, 0.3, 0.1))
CC:ResetLook()
check("kit restyle: back to the cdc style's corners", tb.box.fill.pieces.TL:GetTexture() == MEDIA .. "disc-6"
	and rf.shape.pieces.TL:GetTexture() == MEDIA .. "disc-8"
	and Same(tb.box.edge.pieces.T.__vertex, BLUE[1], BLUE[2], BLUE[3], 0.45))
check("kit: no Lua error", #ERRORS == 0, ERRORS[1])

local b

---------------------------------------------------------------- the loaded check
Loaded({ ElvUI = true })
check("loaded: C_AddOns says yes", CC:AddOnIsLoaded("ElvUI") == true)
check("elvui: the Looks are off (Settings greys them), no header bars", CC:LookSkinned() and not CC:HeaderBarsOn())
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
check("elvui: black edge, whatever color the window asked for", f.border and f.border[1] == 0 and f.border[2] == 0
	and f.border[3] == 0 and f.border[4] == 1)
check("elvui: ElvUI's backdrop color", f.bg and Close(f.bg[1], 0.06) and Close(f.bg[2], 0.07) and Close(f.bg[3], 0.08) and Close(f.bg[4], 0.8))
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
-- plain backdrop color when there is no fade color
_G.ElvUI[1].media.backdropfadecolor = nil
local r, g, bl, a = CC:SkinBackdropColor()
check("elvui: plain backdrop color, alpha 0.92", Close(r, 0.1) and Close(g, 0.1) and Close(bl, 0.1) and Close(a, 0.92))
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
	check(label .. ": flat look with the fallback color", fr.backdrop and fr.backdrop.edgeSize == 1 and fr.bg
		and Close(fr.bg[1], 0.08) and Close(fr.bg[2], 0.08) and Close(fr.bg[3], 0.08) and Close(fr.bg[4], 0.92))
	check(label .. ": CDC's own font", CC:SkinFontPath() == nil and next(fr.scripts) == nil)
end
Fallback("no global", nil)
Fallback("global not a table", "ElvUI")
Fallback("no engine", {})
Fallback("no media", { {} })
Fallback("media not a table", { { media = 5 } })
Fallback("bad colors and font", { { media = { backdropcolor = { 2, "x" }, backdropfadecolor = { 0.5 }, normFont = 7 } } })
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
