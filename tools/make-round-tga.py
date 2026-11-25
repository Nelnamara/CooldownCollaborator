#!/usr/bin/env python3
"""Make the rounded-shape textures in Media/ (the Looks' frame styles and the CDC widget kit, Essentials.lua).

Standard library only. Rerun after a change: python3 tools/make-round-tga.py
Every file is an uncompressed 32-bit TGA, power-of-two sized, white with the shape in its alpha (the game
tints it with SetVertexColor), bottom-left origin, as Media/icon.tga. Essentials.lua cuts each disc and ring in
nine with SetTexCoord (the corners are its quarters, the sides and middle a strip through its centre), so one
texture draws a rounded rectangle of any size with that corner. Its tables RING_E and INSET_E list what is made
here; keep the two in step.

  disc-<r>.tga        a disc filling the square: the fill of a shape with an r unit corner
                      (r = 12 windows, 10 gear pop-ups, 9 edge tabs, 8 in-part buttons, 7 badges and tabs,
                      6 title buttons, choice rows and fields, 5 the slider thumb, 3 check boxes and the
                      scroll thumb, 2 the slider track)
  ring-<r>-<e>.tga    the outer e unit ring of the same disc: the edge (e = the Looks' Edge size 1 to 3 on the
                      window corners 12, 10 and 9; 1 unit on the kit's smaller corners)
  inset-<r>-<e>.tga   the 1 unit ring just inside an e unit edge (e = 0 with the border off): the mockup's
                      inset dark line (rgba(0,0,0,.6)), on the window corners only
  round-sheen.tga     32x128 the faint white sheen's left cap over a window's top 42 units: rounded like the
                      12 unit corner, fading from full alpha to none over 112 rows (42 units at 12 = 32)
  btn-fade-8.tga      the 8 unit disc with its alpha fading top to bottom: laid over the in-part button's
                      bottom colour, tinted its top colour, it draws the button's red gradient
  bar-soft.tga        16x32 the Looks' "CDC soft" bar texture: white at the top shading to 0.62 at the bottom
"""
import math
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(os.path.dirname(HERE), "Media")
SS = 8  # samples per texel side

RADII = [12, 10, 9, 8, 7, 6, 5, 3, 2]
RING_E = {12: 3, 10: 3, 9: 3, 8: 1, 7: 1, 6: 1, 5: 1, 3: 1}   # edges 1 .. n units
INSET_E = {12: 3, 10: 3, 9: 3}                                   # inset lines inside edges 0 .. n units


def tex_size(r):
    return 64 if r >= 9 else (32 if r >= 5 else 16)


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


def coverage(x, y, inside):
    hit = 0
    for i in range(SS):
        for j in range(SS):
            if inside(x + (i + 0.5) / SS, y + (j + 0.5) / SS):
                hit += 1
    return hit / (SS * SS)


def white(inside, alpha=None):
    def pixel(x, y):
        a = coverage(x, y, inside)
        if alpha:
            a *= alpha(x, y)
        return 1.0, 1.0, 1.0, a
    return pixel


def ring(c, r0, r1):
    return lambda px, py: r0 <= math.hypot(px - c, py - c) <= r1


def main():
    os.makedirs(MEDIA, exist_ok=True)
    for r in RADII:
        s = tex_size(r)
        c = s / 2
        unit = s / (2 * r)  # texels per unit
        write_tga("disc-%d.tga" % r, s, s, white(ring(c, -1, c)))
        for e in range(1, RING_E.get(r, 0) + 1):
            write_tga("ring-%d-%d.tga" % (r, e), s, s, white(ring(c, c - e * unit, c)))
        if r in INSET_E:
            for e in range(0, INSET_E[r] + 1):
                write_tga("inset-%d-%d.tga" % (r, e), s, s, white(ring(c, c - (e + 1) * unit, c - e * unit)))

    # the sheen's left cap: 32 texels = the 12 unit corner, 112 rows = 42 units, fading top to bottom
    def sheen(x, y):
        if y >= 112:
            return 1.0, 1.0, 1.0, 0.0
        cover = coverage(x, y, lambda px, py: py >= 32 or px >= 32 or math.hypot(px - 32, py - 32) <= 32)
        return 1.0, 1.0, 1.0, cover * (1 - (y + 0.5) / 112)
    write_tga("round-sheen.tga", 32, 128, sheen)

    # the in-part button's gradient: the 8 unit disc, alpha 1 at the top to 0 at the bottom
    write_tga("btn-fade-8.tga", 32, 32, white(ring(16, -1, 16), lambda x, y: 1 - (y + 0.5) / 32))

    # the CDC soft bar: a gentle top-lit shade, opaque
    def soft(x, y):
        t = (y + 0.5) / 32
        v = 1.0 - 0.38 * t
        return v, v, v, 1.0
    write_tga("bar-soft.tga", 16, 32, soft)


if __name__ == "__main__":
    main()
