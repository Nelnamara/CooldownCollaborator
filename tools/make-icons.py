#!/usr/bin/env python3
"""Make the CDC widget kit's glyphs in Media/ (Essentials.lua: title buttons, the grip, fold marks, checks,
and the left edge tab's word).

Standard library only. Rerun after a change: python3 tools/make-icons.py
Uncompressed 32-bit TGA, white on transparent (the game tints them with SetVertexColor), supersampled 8 x 8
per texel, bottom-left origin, as tools/make-round-tga.py writes. Shapes are drawn in texel units, y down.

  icon-gear, icon-undock, icon-orb, icon-close, icon-putback, icon-grip, icon-tri-right, icon-tri-down,
  icon-check   32x32, shown 11 units square (the mockup's glyphs: gear, two overlapping squares, a dot, x,
               an arrow down to a bar, an arrow to the top-left corner under a bar, the fold triangles, a tick)
  word-cdc     32x128, shown 8 x 32 units: "CDC" in capitals written up its length (reads bottom to top), for
               the left edge tab (FontString:SetRotation is not used: it could not be confirmed on every client)
"""
import math
import os

from importlib import util

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = util.spec_from_file_location("make_round_tga", os.path.join(HERE, "make-round-tga.py"))
_round = util.module_from_spec(_spec)
_spec.loader.exec_module(_round)
write_tga, coverage = _round.write_tga, _round.coverage


def segment(ax, ay, bx, by, half):
    def inside(px, py):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(px - (ax + t * dx), py - (ay + t * dy)) <= half
    return inside


def polygon(points):
    def inside(px, py):
        hit = False
        n = len(points)
        for i in range(n):
            x1, y1 = points[i]
            x2, y2 = points[(i + 1) % n]
            if (y1 > py) != (y2 > py) and px < (x2 - x1) * (py - y1) / (y2 - y1) + x1:
                hit = not hit
        return hit
    return inside


def box_outline(x0, y0, x1, y1, w):
    def inside(px, py):
        if not (x0 <= px <= x1 and y0 <= py <= y1):
            return False
        return px < x0 + w or px > x1 - w or py < y0 + w or py > y1 - w
    return inside


def any_of(*shapes):
    return lambda px, py: any(s(px, py) for s in shapes)


def white(shape):
    def pixel(x, y):
        return 1.0, 1.0, 1.0, coverage(x, y, shape)
    return pixel


def gear(px, py):
    d = math.hypot(px - 16, py - 16)
    if d < 4.6:
        return False
    if d <= 10:
        return True
    if d > 14:
        return False
    a = math.atan2(py - 16, px - 16)
    for k in range(8):
        t = k * math.pi / 4
        # distance from the tooth's axis
        if abs(-math.sin(t) * (px - 16) + math.cos(t) * (py - 16)) <= 2.4 and math.cos(a - t) > 0:
            return True
    return False


def word_cdc():
    """'CDC' drawn along u (0..128) with v (0..32) down, then turned a quarter left: reads bottom to top."""
    stroke = 4.5
    top, bottom = 3.0, 29.0
    cy, ry = 16.0, 13.0
    lw, gap = 20.0, 7.0
    start = (128 - (3 * lw + 2 * gap)) / 2

    def letter_c(x0):
        cx, rx = x0 + lw / 2, lw / 2

        def inside(u, v):
            nx, ny = (u - cx) / rx, (v - cy) / ry
            d = math.hypot(nx, ny)
            inner = 1 - stroke / ((rx + ry) / 2)
            if not (inner <= d <= 1):
                return False
            return not (nx > 0 and abs(math.atan2(ny, nx)) < math.radians(42))
        return inside

    def letter_d(x0):
        cx, rx = x0 + 6, lw - 6

        def inside(u, v):
            if not (top <= v <= bottom):
                return False
            if x0 <= u <= x0 + stroke:
                return True
            if x0 <= u <= cx and (v <= top + stroke or v >= bottom - stroke):
                return True
            if u >= cx:
                nx, ny = (u - cx) / rx, (v - cy) / ry
                d = math.hypot(nx, ny)
                return 1 - stroke / ((rx + ry) / 2) <= d <= 1
            return False
        return inside

    shapes = [letter_c(start), letter_d(start + lw + gap), letter_c(start + 2 * (lw + gap))]

    def pixel(x, y):
        # output (x, y) in a 32 x 128 texture; the text's u runs up the texture (u = 128 - y), v across (v = x)
        def inside(px, py):
            u, v = 128 - py, px
            return any(s(u, v) for s in shapes)
        return 1.0, 1.0, 1.0, coverage(x, y, inside)
    return pixel


def main():
    icons = {
        "icon-gear": gear,
        "icon-undock": any_of(box_outline(5, 11, 21, 27, 2.4), box_outline(11, 5, 27, 21, 2.4)),
        "icon-orb": lambda px, py: math.hypot(px - 16, py - 16) <= 8.5,
        "icon-close": any_of(segment(8.5, 8.5, 23.5, 23.5, 1.9), segment(23.5, 8.5, 8.5, 23.5, 1.9)),
        "icon-putback": any_of(segment(16, 5, 16, 20, 1.8), segment(10, 14.5, 16, 20.5, 1.8),
                               segment(22, 14.5, 16, 20.5, 1.8), segment(8, 26, 24, 26, 1.8)),
        "icon-grip": any_of(segment(6, 5.5, 26, 5.5, 1.7), segment(11, 11, 25, 25, 1.8),
                            segment(11, 11, 19, 11, 1.8), segment(11, 11, 11, 19, 1.8)),
        "icon-tri-right": polygon([(11, 7), (24, 16), (11, 25)]),
        "icon-tri-down": polygon([(7, 11), (25, 11), (16, 24)]),
        "icon-check": any_of(segment(7, 17, 13, 23, 2.2), segment(13, 23, 25, 9, 2.2)),
    }
    for name, shape in icons.items():
        write_tga(name + ".tga", 32, 32, white(shape))
    write_tga("word-cdc.tga", 32, 128, word_cdc())


if __name__ == "__main__":
    main()
