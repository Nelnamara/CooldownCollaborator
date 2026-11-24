#!/usr/bin/env python3
"""Make the rounded-window textures in Media/ (Essentials.lua's rounded look and Panel.lua's title buttons).

Standard library only. Rerun after a change: python3 tools/make-round-tga.py
Every file is an uncompressed 32-bit TGA, power-of-two sized, white with the shape in its alpha (the game
tints it with SetVertexColor), bottom-left origin, as Media/icon.tga.

  round-fill.tga   64x64  a disc filling the square: the window's fill, cut in nine with SetTexCoord (the
                          corners are its quarters, the sides and middle a strip through its centre). One
                          unit inside the edge it carries the mockup's inset dark line (rgb 0.4: the fill
                          tint times 0.4, as rgba(0,0,0,.6) over it).
  round-edge.tga   64x64  the 1 unit ring of the same disc (radius 32 texels = 12 units: a ring 32/12 thick).
  round-sheen.tga  32x128 the faint white sheen's left cap over a window's top 42 units: rounded like the
                          fill's corner, fading from full alpha to none over 112 rows (42 units at 12 = 32).
  round-disc.tga   32x32  a plain disc: a title button's fill and hover.
  round-ring.tga   32x32  its ring, 1/6 of the radius thick (a 1 unit edge on a 6 unit corner).
  gear.tga         32x32  the gear on the settings buttons.
  grip.tga         32x32  the pull-out handle (the mockup's ⇱: a bar on the top and an arrow up to it).
  fold.tga         16x16  the fold triangle, pointing down (turned with SetTexCoord when folded).
"""
import math
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(os.path.dirname(HERE), "Media")
SS = 8  # samples per texel side


def write_tga(name, w, h, pixel):
    """pixel(x, y) -> (r, g, b, a) floats 0..1, y counted from the top."""
    rows = []
    for y in range(h - 1, -1, -1):  # bottom-left origin
        row = bytearray()
        for x in range(w):
            r, g, b, a = pixel(x, y)
            row += bytes((round(b * 255), round(g * 255), round(r * 255), round(a * 255)))
        rows.append(bytes(row))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8)
    with open(os.path.join(MEDIA, name), "wb") as f:
        f.write(header)
        for row in rows:
            f.write(row)


def sampled(x, y, inside, shade=None):
    """Coverage of texel (x, y) by inside(px, py), and the mean shade of the covered samples."""
    hit, tone = 0, 0.0
    for i in range(SS):
        for j in range(SS):
            px, py = x + (i + 0.5) / SS, y + (j + 0.5) / SS
            if inside(px, py):
                hit += 1
                tone += shade(px, py) if shade else 1.0
    a = hit / (SS * SS)
    return (tone / hit if hit else 1.0), a


def disc(cx, cy, r):
    return lambda px, py: math.hypot(px - cx, py - cy) <= r


def ring(cx, cy, r0, r1):
    return lambda px, py: r0 <= math.hypot(px - cx, py - cy) <= r1


def segment(ax, ay, bx, by, half):
    def inside(px, py):
        dx, dy = bx - ax, by - ay
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(px - (ax + t * dx), py - (ay + t * dy)) <= half
    return inside


def any_of(*shapes):
    return lambda px, py: any(s(px, py) for s in shapes)


def white(shape):
    def pixel(x, y):
        _, a = sampled(x, y, shape)
        return 1.0, 1.0, 1.0, a
    return pixel


def main():
    os.makedirs(MEDIA, exist_ok=True)
    unit = 32 / 12  # texels per unit at a 12 unit corner

    # the window fill: a disc, with the inset dark line one unit in
    def fill_shade(px, py):
        d = math.hypot(px - 32, py - 32)
        return 0.4 if 32 - 2 * unit <= d < 32 - unit else 1.0

    def fill(x, y):
        tone, a = sampled(x, y, disc(32, 32, 32), fill_shade)
        return tone, tone, tone, a
    write_tga("round-fill.tga", 64, 64, fill)

    write_tga("round-edge.tga", 64, 64, white(ring(32, 32, 32 - unit, 32)))

    # the sheen's left cap: 32 texels = the 12 unit corner, 112 rows = 42 units, fading top to bottom
    corner = disc(32, 32, 32)

    def sheen(x, y):
        if y >= 112:
            return 1.0, 1.0, 1.0, 0.0
        _, cover = sampled(x, y, lambda px, py: py >= 32 or px >= 32 or corner(px, py))
        return 1.0, 1.0, 1.0, cover * (1 - (y + 0.5) / 112)
    write_tga("round-sheen.tga", 32, 128, sheen)

    write_tga("round-disc.tga", 32, 32, white(disc(16, 16, 16)))
    write_tga("round-ring.tga", 32, 32, white(ring(16, 16, 16 - 16 / 6, 16)))

    # the gear: eight teeth on a ring, a hole in the middle
    def gear(px, py):
        dx, dy = px - 16, py - 16
        d = math.hypot(dx, dy)
        if d < 4.6:
            return False
        ang = math.atan2(dy, dx)
        # a tooth where the angle sits near one of eight spokes (flat tops, slightly tapered)
        k = (ang / (2 * math.pi / 8)) % 1.0
        off = min(k, 1 - k)  # 0 at a spoke, 0.5 between
        outer = 15.2 if off < 0.17 else (11.4 if off > 0.27 else 15.2 - (off - 0.17) / 0.10 * 3.8)
        return d <= outer
    write_tga("gear.tga", 32, 32, white(gear))

    # the grip: ⇱, a bar on top and an arrow pointing up-left to it
    half = 1.5
    grip = any_of(
        segment(5, 5, 27, 5, half),          # the bar
        segment(26, 27, 9.5, 10.5, half),    # the shaft
        segment(9, 10, 9, 20, half),         # the head, down
        segment(9, 10, 19, 10, half),        # the head, across
    )
    write_tga("grip.tga", 32, 32, white(grip))

    # the fold triangle, pointing down
    def tri(px, py):
        ax, ay, bx, by, cx, cy = 2.5, 4.5, 13.5, 4.5, 8.0, 12.0

        def side(x1, y1, x2, y2):
            return (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1)
        s1, s2, s3 = side(ax, ay, bx, by), side(bx, by, cx, cy), side(cx, cy, ax, ay)
        return (s1 >= 0 and s2 >= 0 and s3 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0)
    write_tga("fold.tga", 16, 16, white(tri))


if __name__ == "__main__":
    main()
