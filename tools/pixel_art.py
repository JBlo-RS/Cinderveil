#!/usr/bin/env python3
"""Hand-made pixel art for items and buildable objects.

Every picture is drawn front-on with a dark outline, lit from the top left.
Gear uses one shape per kind; tiers only change the metal colour.

    python tools/pixel_art.py            # writes art/items/*.png and art/obj/*.png
    python tools/pixel_art.py --sheet    # also writes build/art_sheet.png for review
"""
import colorsys
import math
import os
import random
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTLINE = (28, 18, 26)


# ---------------------------------------------------------------- colours

def rgb(c):
    c = c.lstrip("#")
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4))


def _shift(h, target, amt):
    d = (target - h + 0.5) % 1.0 - 0.5
    return (h + max(-amt, min(amt, d))) % 1.0


def ramp(base):
    """Five shades, light to dark. Highlights lean warm, shadows lean cool."""
    r, g, b = (v / 255.0 for v in rgb(base))
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    out = []
    steps = [(1.0, 0.35, 0.30, 0.14, 0.03), (1.0, 0.78, 0.12, 0.14, 0.015), (1.0, 1.0, 0.0, 0, 0),
             (0.72, 1.08, 0.0, 0.72, 0.025), (0.48, 1.12, 0.0, 0.74, 0.05)]
    for mul, smul, add, ht, ha in steps:
        hh = _shift(h, ht, ha) if ha else h
        if mul >= 1.0 and add > 0:
            vv = min(1.0, v + (1.0 - v) * 0.6 + add * 0.3) if v > 0.75 else min(1.0, v * 1.25 + add)
        else:
            vv = min(1.0, v * mul)
        ss = min(1.0, s * smul)
        out.append(tuple(int(round(c * 255)) for c in colorsys.hsv_to_rgb(hh, ss, vv)))
    return out


# fixed materials
P_WOOD = ramp("9a6a40")
P_DWOOD = ramp("6e4a2e")
P_LEATHER = ramp("7a4a2c")
P_GOLD = ramp("f0b83a")
P_STEEL = ramp("8a8e9a")
P_STONE = ramp("8c847c")
P_DARK = ramp("3a3440")
P_CLOTH = ramp("c8b8a0")
P_GREEN = ramp("5aa83c")
P_FLAME = [(255, 250, 220), (255, 226, 120), (255, 160, 60), (226, 88, 40), (150, 40, 30)]
P_GLASS = ramp("a8d8e8")
P_SOIL = ramp("5a3a28")
P_PAPER = ramp("efe2c4")


# ---------------------------------------------------------------- canvas

class Cv:
    def __init__(self, w=16, h=16):
        self.w, self.h = w, h
        self.px = {}       # (x, y) -> [material, shade or None for automatic]
        self.no_line = set()  # materials that get no outline (glows, steam)

    def put(self, x, y, mat, sh=None):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = [mat, sh]

    def erase(self, x, y):
        self.px.pop((int(x), int(y)), None)

    def get(self, x, y):
        return self.px.get((x, y))

    def rect(self, x0, y0, x1, y1, mat, sh=None):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, mat, sh)

    def ell(self, cx, cy, rx, ry, mat, sh=None):
        for y in range(self.h):
            for x in range(self.w):
                if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                    self.put(x, y, mat, sh)

    def seg(self, ax, ay, bx, by, wid, mat, sh=None, side_shade=False, taper_a=0.0):
        """Thick line between two points (pixel coordinates, centres at +0.5)."""
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        L = math.sqrt(L2)
        for y in range(self.h):
            for x in range(self.w):
                px, py = x + 0.5, y + 0.5
                t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L2))
                qx, qy = ax + dx * t, ay + dy * t
                d = math.hypot(px - qx, py - qy)
                w = wid
                if taper_a > 0 and t * L < taper_a:
                    w = wid * max(0.35, t * L / taper_a)
                if d <= w:
                    s = sh
                    if side_shade:
                        # which side of the line: the side facing the top left is lit
                        nx, ny = -dy / L, dx / L
                        sd = (px - qx) * nx + (py - qy) * ny
                        if nx + ny > 0:
                            sd = -sd
                        s = 1 if sd > 0.35 else 3 if sd < -0.35 else 2
                    self.put(x, y, mat, s)

    def art(self, x0, y0, rows, key):
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch in ". ":
                    continue
                if ch == "_":
                    self.erase(x0 + i, y0 + j)
                    continue
                m, s = key[ch]
                self.put(x0 + i, y0 + j, m, s)

    def bevel(self):
        """Pick shades for automatic pixels: top/left edges lit, bottom/right edges dark."""
        snap = {k: v[0] for k, v in self.px.items()}
        for (x, y), v in self.px.items():
            if v[1] is not None:
                continue
            m = v[0]
            up = snap.get((x, y - 1)) == m
            lf = snap.get((x - 1, y)) == m
            dn = snap.get((x, y + 1)) == m
            rt = snap.get((x + 1, y)) == m
            if not up or not lf:
                v[1] = 1
            elif not dn or not rt:
                v[1] = 3
            else:
                v[1] = 2

    def render(self, pals, outline=True):
        self.bevel()
        img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for (x, y), v in self.px.items():
            m, s = v[0], v[1]
            p = pals.get(m, m)
            if isinstance(p, str):
                col = rgb(p)
            elif isinstance(p, tuple):
                col = p
            else:
                col = p[max(0, min(len(p) - 1, s))]
            img.putpixel((x, y), col + (255,))
        if outline:
            out = img.copy()
            for y in range(self.h):
                for x in range(self.w):
                    if (x, y) in self.px:
                        continue
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        q = self.px.get((x + dx, y + dy))
                        if q is not None and q[0] not in self.no_line:
                            out.putpixel((x, y), OUTLINE + (255,))
                            break
            img = out
        return img


def K(**kw):
    """Key for art(): char -> (material, shade)."""
    return kw


# shared key: x metal auto, 0-4 metal shades, y/A-E accent, w/a-d wood, l/p-s leather, K dark, W white
BASEKEY = {
    "x": ("m", None), "0": ("m", 0), "1": ("m", 1), "2": ("m", 2), "3": ("m", 3), "4": ("m", 4),
    "X": ("M", None),
    "y": ("g", None), "A": ("g", 0), "B": ("g", 1), "C": ("g", 2), "D": ("g", 3), "E": ("g", 4),
    "w": ("w", None), "a": ("w", 1), "b": ("w", 2), "c": ("w", 3), "d": ("w", 4), "e": ("w", 0),
    "l": ("l", None), "p": ("l", 1), "q": ("l", 2), "r": ("l", 3), "s": ("l", 4),
    "h": ("h", None), "F": ("h", 0), "G": ("h", 1), "H": ("h", 2), "I": ("h", 3), "J": ("h", 4),
    "K": ("k", 2), "W": ("white", 0), "k": ("k", 3),
}


def pals_for(metal, accent=None, wood=None, leather=None, h=None):
    return {"m": ramp(metal), "M": ramp(metal), "g": accent or P_GOLD, "w": wood or P_WOOD, "l": leather or P_LEATHER,
            "h": h or P_STEEL, "k": [(40, 30, 40), (40, 30, 40), (34, 24, 34), (24, 16, 24), (16, 10, 16)],
            "white": [(255, 255, 255)] * 5}


# ---------------------------------------------------------------- gear

def pickaxe(metal, handle=None, k=1.0, n=16):
    c = Cv(n, n)
    # handle: bottom left up into the middle of the head
    c.seg(2.0 * k, 14.0 * k, 10.2 * k, 5.8 * k, 0.78 * k, "w", side_shade=True)
    # head: a crescent bowed towards the top right, like a classic pick
    cx, cy = 3.6 * k, 12.4 * k
    for y in range(n):
        for x in range(n):
            px, py = x + 0.5 - cx, -(y + 0.5 - cy)
            r = math.hypot(px, py)
            a = math.degrees(math.atan2(py, px))
            if not (2.0 <= a <= 88.0):
                continue
            mid = 1.0 - abs(a - 45.0) / 43.0          # 1 in the middle, 0 at the tips
            th = (0.75 + 1.15 * max(0.0, mid) ** 0.7) * k
            R = 10.0 * k
            if R - th <= r <= R + 0.35 * k:
                f = (r - (R - th)) / (th + 0.35 * k)
                s = 0 if f > 0.78 and 20 < a < 75 else 1 if f > 0.6 else 2 if f > 0.3 else 3
                c.put(x, y, "m", s)
    # binding where the head meets the handle
    bx, by = int(9 * k), int(6 * k)
    c.put(bx, by, "g", 2)
    c.put(bx + 1, by, "g", 3)
    c.put(bx, by - 1, "g", 1)
    if k > 1.2:
        c.put(bx - 1, by, "g", 1)
        c.put(bx, by + 1, "g", 3)
    return c


def sword(metal, guard="g"):
    c = Cv()
    tx, ty, gx, gy = 13.4, 2.6, 5.6, 10.4
    c.seg(tx, ty, gx, gy, 1.12, "m", side_shade=True, taper_a=2.4)
    # fuller highlight along the lit edge
    for i in range(1, 7):
        c.put(12 - i, 3 + i - 1, "m", 0) if (12 - i, 2 + i) in c.px else None
    # cross guard
    c.seg(gx - 2.4, gy - 2.4, gx + 2.4, gy + 2.4, 0.72, guard, side_shade=True)
    # grip and pommel
    c.seg(gx - 0.6, gy + 0.6, gx - 2.9, gy + 2.9, 0.62, "l", side_shade=True)
    c.ell(gx - 3.5, gy + 3.5, 1.15, 1.15, guard)
    return c


def helm(metal):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "......xxxx......",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xxKKKKKKKKxx..",
        "..xxxxxKKxxxxx..",
        "..xxxxxKKxxxxx..",
        "..xxxxxKKxxxxx..",
        "..xxxxxKKxxxxx..",
        "...xxxxKKxxxx...",
        "................",
        "................"], BASEKEY)
    # ridge down the middle of the dome and a shine
    for y in range(2, 8):
        c.put(7, y, "m", 1)
        c.put(8, y, "m", 3)
    c.put(5, 4, "m", 0)
    c.put(4, 5, "m", 0)
    c.put(4, 6, "m", 1)
    # the right cheek sits in shade
    for y in range(9, 14):
        c.put(12, y, "m", 3)
    return c


def chestplate(metal):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "..XXX......XXX..",
        ".XXXXXx..xXXXXX.",
        ".XXXXXxx.xXXXXX.",
        ".XXXXxxxxxxXXXX.",
        ".XXXxxxxxxxxXXX.",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...yyyyyyyyyy...",
        "....xxxxxxxx....",
        "................",
        "................"], BASEKEY)
    c.erase(8, 4)
    c.put(7, 4, "m", 3)
    # breast ridge
    for y in range(6, 12):
        c.put(7, y, "m", 1)
        c.put(8, y, "m", 3)
    c.put(4, 7, "m", 0)
    c.put(4, 8, "m", 0)
    c.put(5, 7, "m", 1)
    c.put(2, 3, "M", 0)
    c.put(3, 3, "M", 0)
    c.put(7, 12, "g", 0)
    return c


def platelegs(metal):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "...llllllllll...",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...XXXX..XXXX...",
        "...XXXX..XXXX...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "..xxxxx..xxxxx..",
        "................",
        "................"], BASEKEY)
    c.put(7, 2, "g", 1)
    c.put(8, 2, "g", 2)
    for y in range(3, 6):
        c.put(7, y, "m", 3)
        c.put(8, y, "m", 1)
    c.put(4, 8, "M", 0)
    c.put(10, 8, "M", 0)
    return c


def boots(metal):
    c = Cv()
    one = [
        "...XXXX",
        "...YYYY",
        "...XXXX",
        "...XXXX",
        "...XXXX",
        "...XXXX",
        ".XXXXXX",
        "XXXXXXX",
        "XXXXXXX",
        "kkkkkkk"]
    # the right boot stands a little behind and in shade
    c.art(7, 3, one, {"X": ("M", 3), "Y": ("g", 3), "k": ("k", 3)})
    for y in range(3, 13):
        c.put(13, y, "M", 4) if c.get(13, y) else None
    c.art(2, 4, one, {"X": ("m", None), "Y": ("g", None), "k": ("k", 2)})
    c.put(5, 6, "m", 0)
    c.put(5, 7, "m", 0)
    c.put(3, 11, "m", 0)
    c.put(4, 10, "m", 1)
    return c


def inpoly(x, y, pts):
    ins = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]; xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi + 1e-9) + xi:
            ins = not ins
        j = i
    return ins

def fill(c, pts, mat, sh):
    for y in range(c.h):
        for x in range(c.w):
            if inpoly(x + 0.5, y + 0.5, pts):
                c.put(x, y, mat, sh)

KITE = [
    "................",
    "..gggggggggggg..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "..gggggggggggg..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "..gaaaaggaaaag..",
    "...gaaaggaaag...",
    "....gaaggaag....",
    ".....gaggag.....",
    "......gggg......",
    "................"]


def shield(metal):
    # a kite shield: a tall square top with a short point, one flat metal colour,
    # dark brown rim and cross
    c = Cv()
    for y, row in enumerate(KITE):
        for x, ch in enumerate(row):
            if ch == "g":
                c.put(x, y, "dk", 2)
            elif ch == "a":
                c.put(x, y, "m", 2)
    return c


def mix(a, b, t):
    A, B = rgb(a), rgb(b)
    return "%02x%02x%02x" % tuple(int(round(A[i] + (B[i] - A[i]) * t)) for i in range(3))


def arc_pts(c, cx, cy, R, a0, a1, wid, mat, taper=True, sh=None):
    """Thick arc (degrees, screen space: 0 = right, 90 = down)."""
    for y in range(c.h):
        for x in range(c.w):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            a = math.degrees(math.atan2(dy, dx))
            lo, hi = min(a0, a1), max(a0, a1)
            if not (lo <= a <= hi):
                a += 360 if a < lo else -360
                if not (lo <= a <= hi):
                    continue
            t = (a - lo) / (hi - lo)
            w = wid * (0.55 + 0.45 * math.sin(math.pi * t)) if taper else wid
            r = math.hypot(dx, dy)
            if abs(r - R) <= w:
                s = sh
                if s is None:
                    s = 1 if r < R - w * 0.3 else 3 if r > R + w * 0.3 else 2
                c.put(x, y, mat, s)


def bow(limb, string="e8e0d0"):
    c = Cv()
    arc_pts(c, 14.0, 14.0, 12.0, -180.0, -90.0, 1.05, "m")
    c.seg(13.6, 2.2, 2.2, 13.6, 0.5, string, sh=0)
    c.no_line.add(string)
    # leather grip in the middle of the bow
    gx, gy = 14.0 - 12.0 * 0.7071, 14.0 - 12.0 * 0.7071
    c.seg(gx - 1.2, gy + 1.2, gx + 1.2, gy - 1.2, 1.0, "l", side_shade=True)
    # tips
    c.put(13, 1, "g", 1)
    c.put(1, 13, "g", 1)
    mirror(c)
    return c


def mirror(c):
    """Flip a drawing left to right; automatic shading still lights it from the top left."""
    c.px = {(c.w - 1 - x, y): [v[0], None if v[1] in (1, 3) else v[1]] for (x, y), v in c.px.items()}


def crossbow(metal):
    c = Cv()
    # pointing up: stock down the middle, the bow across the top
    c.rect(7, 6, 8, 14, "w", None)
    c.put(7, 14, "w", 3)
    c.rect(6, 10, 6, 12, "w", 3)
    arc_pts(c, 7.5, 13.0, 8.2, -160.0, -20.0, 0.8, "m", taper=False)
    c.seg(0.6, 10.2, 7.5, 9.5, 0.36, "e8e0d0", sh=0)
    c.seg(14.4, 10.2, 7.5, 9.5, 0.36, "e8e0d0", sh=0)
    c.no_line.add("e8e0d0")
    c.rect(7, 1, 8, 8, "h", None)
    c.put(7, 0, "h", 0) if False else None
    c.put(7, 1, "h", 0)
    c.put(8, 1, "h", 1)
    c.put(6, 2, "h", 1)
    c.put(9, 2, "h", 2)
    c.rect(7, 5, 8, 5, "g", 1)
    return c


def slingshot(metal):
    c = Cv()
    c.seg(5.0, 14.0, 7.5, 9.0, 0.8, "w", side_shade=True)
    c.seg(7.5, 9.5, 3.5, 3.0, 0.75, "w", side_shade=True)
    c.seg(7.5, 9.5, 12.0, 3.5, 0.75, "w", side_shade=True)
    c.put(3, 2, "m", 1)
    c.put(12, 2, "m", 1)
    c.seg(3.5, 3.0, 7.8, 6.5, 0.4, "l", sh=2)
    c.seg(12.0, 3.0, 8.2, 6.5, 0.4, "l", sh=2)
    c.rect(7, 6, 8, 7, "l", 3)
    return c


def staff(gem, metal):
    c = Cv()
    c.seg(2.0, 14.5, 10.5, 6.0, 0.72, "w", side_shade=True)
    c.seg(9.0, 7.5, 11.0, 5.5, 1.1, "m", side_shade=True)
    # claws holding the orb
    c.put(9, 3, "m", 1)
    c.put(13, 7, "m", 2)
    c.ell(12.0, 4.0, 2.5, 2.5, "g")
    c.put(11, 3, "white", 0)
    c.put(11, 4, "g", 0)
    return c


def rod(col):
    c = Cv()
    c.seg(3.0, 13.0, 13.0, 2.5, 0.5, "m", side_shade=True)
    c.seg(1.5, 14.5, 4.2, 11.8, 0.85, "l", side_shade=True)
    c.ell(5.5, 12.5, 1.3, 1.3, "h")
    c.put(5, 12, "h", 0)
    line = "dcdcd0"
    for y in range(3, 10):
        c.put(13, y, line, 0)
    c.no_line.add(line)
    c.put(13, 10, "e04030", 0)
    c.put(13, 11, "f4f0e8", 0)
    c.put(12, 10, "e04030", 0)
    c.put(12, 11, "f4f0e8", 0)
    return c


def tome(col):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "...Dxxxxxxxxx...",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "..DDxxxxxxxxxW..",
        "...Dxxxxxxxxx...",
        "................",
        "................"], {"x": ("m", None), "D": ("m", 4), "W": ("paper", 1)})
    for y in range(3, 13):
        c.put(13, y, "paper", 1 if y % 2 else 2)
    # gold corners and a round emblem
    for (x, y) in [(4, 2), (12, 2), (4, 13), (12, 13), (5, 2), (12, 3), (4, 12), (11, 13)]:
        c.put(x, y, "g", 1)
    c.art(6, 5, [".yyy.", "yy.yy", "y.A.y", "yy.yy", ".yyy."], {"y": ("g", 1), "A": ("h", 0)})
    for (x, y) in [(7, 6), (9, 6), (7, 8), (9, 8), (8, 6), (8, 8), (7, 7), (9, 7)]:
        c.put(x, y, "m", 3)
    c.put(8, 7, "h", 0)
    return c


def lantern(glow):
    c = Cv()
    c.art(0, 0, [
        "................",
        "......hhhh......",
        ".....h....h.....",
        "......hhhh......",
        ".....hhhhhh.....",
        "....hhhhhhhh....",
        "....hgggggGh....",
        "....hgAAggGh....",
        "....hgAABgGh....",
        "....hggBBgGh....",
        "....hgggggGh....",
        "....hhhhhhhh....",
        ".....hhhhhh.....",
        "................",
        "................",
        "................"], {"h": ("h", None), "g": ("g", 2), "G": ("g", 3), "A": ("g", 0), "B": ("white", 0)})
    for y in range(6, 11):
        c.put(7, y, "h", 3)
    return c


def charm(gemc):
    c = Cv()
    gold = "y"
    for (x, y) in [(3, 1), (3, 2), (4, 3), (4, 4), (5, 5), (5, 6), (6, 7), (12, 1), (12, 2), (11, 3), (11, 4), (10, 5), (10, 6), (9, 7)]:
        c.put(x, y, "g", 1 if x < 8 else 2)
    c.ell(8.0, 10.5, 3.6, 3.6, "g")
    c.ell(8.0, 10.5, 2.4, 2.4, "h")
    c.put(7, 9, "white", 0)
    c.put(7, 10, "h", 0)
    c.put(8, 9, "h", 0)
    return c


def ore(metal=None):
    c = Cv()
    # a compact clump of chunky rocks running bottom left to top right; about half the chunks are ore
    chunks = [(11.6, 3.6, 2.5, "m"), (8.2, 4.8, 2.6, "r"), (12.8, 7.2, 2.4, "r"), (5.0, 7.4, 2.7, "m"),
              (9.4, 8.2, 2.9, "m"), (3.6, 11.0, 2.6, "r"), (7.6, 11.6, 2.8, "r"), (11.6, 10.8, 2.3, "m")]
    for (cx, cy, r, mat) in sorted(chunks, key=lambda t: t[1]):
        for y in range(c.h):
            for x in range(c.w):
                nx, ny = (x + 0.5 - cx) / (r * 1.1), (y + 0.5 - cy) / r
                d = abs(nx) ** 1.6 + abs(ny) ** 1.6        # squarer than a circle: chunky rocks
                if d > 1.0:
                    continue
                lit = -(nx * 0.8 + ny)
                if d > 0.6 and lit < -0.15 or d > 0.82 and lit < 0.45:
                    sh = 4
                elif lit > 0.5:
                    sh = 1 if mat == "r" else 0
                elif lit > 0.0:
                    sh = 2 if mat == "r" else 1
                elif lit > -0.45:
                    sh = 3 if mat == "r" else 2
                else:
                    sh = 4 if mat == "r" else 3
                c.put(x, y, mat, sh)
    return c


def coal():
    c = Cv()
    # a little heap of black lumps with glassy glints
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "................",
        "................",
        ".......444......",
        "......43322.....",
        "......332221....",
        "...4432221100...",
        "..433221100000..",
        "..3322111.4432..",
        ".33221100433221.",
        ".2221100332211..",
        "..11000.211100..",
        "................",
        "................"], {d: ("m", 4 - int(d)) for d in "01234"})
    return c


def meteorite():
    c = Cv()
    # a pitted dark space rock with bright metal showing through
    c.art(0, 0, [
        "................",
        "................",
        "................",
        ".....hhhhh......",
        "....hhhhhhhh....",
        "...hhhhhhhhhh...",
        "..hhhhhhhhhhhh..",
        "..hhhhhhhhhhhh..",
        ".hhhhhhhhhhhhhh.",
        ".hhhhhhhhhhhhhh.",
        ".hhhhhhhhhhhhh..",
        "..hhhhhhhhhhhh..",
        "...hhhhhhhhhh...",
        ".....hhhhhh.....",
        "................",
        "................"], {"h": ("h", None)})
    for (x0, y0, pat) in [(5, 5, ["34", "23"]), (9, 7, [".4.", "342", ".2."]), (4, 10, ["32"]), (10, 11, ["3"])]:
        for j, row in enumerate(pat):
            for i, ch in enumerate(row):
                if ch != ".":
                    c.put(x0 + i, y0 + j, "m", 4 - int(ch))
    for (x, y) in [(7, 9), (11, 4), (3, 8)]:
        c.put(x, y, "h", 4)
    return c


def bar(metal):
    c = Cv()
    top = [(1.2, 8.6), (9.6, 4.2), (14.8, 5.8), (6.4, 10.4)]
    front = [(6.4, 10.4), (14.8, 5.8), (14.8, 8.6), (6.4, 13.4)]
    end = [(1.2, 8.6), (6.4, 10.4), (6.4, 13.4), (1.2, 11.4)]
    fill(c, end, "m", 3)
    fill(c, front, "m", 2)
    fill(c, top, "m", 1)
    # bright rim along the top face's near edges, darker far edge
    for (x, y), v in list(c.px.items()):
        if v[1] == 1:
            below = c.get(x, y + 1)
            if below and below[1] != 1:
                v[1] = 0
    for (x, y), v in list(c.px.items()):
        if v[1] == 2 and c.get(x, y + 1) is None:
            v[1] = 3
        if v[1] == 3 and c.get(x, y + 1) is None and c.get(x - 1, y) is None:
            v[1] = 4
    return c


def gem(col):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "................",
        ".....ABBBBC.....",
        "....ABBBBBCC....",
        "...ABBBBBBBCD...",
        "..BBBBBBBBBCCD..",
        "..CCCCCCCCCCDD..",
        "...BCCCCCCCDD...",
        "....BCCCCCDD....",
        ".....BCCCDD.....",
        "......BCDD......",
        ".......CD.......",
        "................",
        "................",
        "................"], {"A": ("m", 0), "B": ("m", 1), "C": ("m", 2), "D": ("m", 3)})
    c.put(5, 4, "white", 0)
    c.put(6, 4, "m", 0)
    c.put(4, 5, "m", 0)
    for x in range(3, 13):
        if c.get(x, 7):
            c.put(x, 7, "m", 1 if x < 6 else 2 if x < 11 else 3)
    return c


# ---------------------------------------------------------------- materials

def wood_log():
    c = Cv()
    c.seg(2.5, 11.0, 11.0, 6.0, 3.1, "w", side_shade=True)
    # cut end, showing the rings
    c.ell(11.6, 6.4, 3.0, 3.2, "end", 1)
    c.ell(11.6, 6.4, 1.9, 2.1, "end", 2)
    c.ell(11.6, 6.4, 0.9, 1.0, "end", 3)
    c.put(10, 4, "end", 0)
    # bark lines
    for (x, y) in [(4, 9), (5, 9), (7, 7), (8, 7), (5, 12), (6, 11), (9, 10), (3, 11)]:
        c.put(x, y, "w", 4)
    c.put(3, 13, "w", 3)
    return c


def fiber():
    c = Cv()
    for i, (x0, x1) in enumerate([(4.0, 2.0), (6.0, 4.5), (8.0, 7.5), (9.5, 10.5), (11.5, 13.0)]):
        sx = (x0 + x1) * 0.5 + 0.5
        c.seg(sx, 8.5, x0 + 0.5, 14.5, 0.5, "m", sh=2 if i % 2 else 1)
        c.seg(sx, 8.5, x1 + 0.5, 1.5, 0.5, "m", sh=1 if i % 2 else 2)
    c.rect(4, 7, 11, 9, "l", None)
    c.put(5, 7, "l", 0)
    return c


def stone():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "................",
        "......xxxx......",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxxx.",
        "..xxxxxxxxxxxxx.",
        "...xxxxxxxxxxx..",
        "....xxxxxxxxx...",
        "................",
        "................",
        "................",
        "................"], BASEKEY)
    for p in [(6, 5), (5, 6), (4, 7)]:
        c.put(*p, "m", 0)
    for p in [(9, 8), (10, 8), (7, 10), (11, 6)]:
        c.put(*p, "m", 3)
    return c


def chitin():
    c = Cv()
    c.ell(8.0, 8.5, 5.2, 6.0, "m")
    for y in range(3, 15):
        if c.get(8, y):
            c.put(8, y, "m", 4)
    for (x, y) in [(5, 6), (11, 6), (4, 9), (12, 9), (5, 12), (11, 12)]:
        c.put(x, y, "m", 3)
    c.put(5, 4, "m", 0)
    c.put(4, 5, "m", 0)
    return c


def spore_sac():
    c = Cv()
    c.ell(8.0, 9.0, 5.0, 4.6, "m")
    c.rect(7, 3, 8, 4, "w", None)
    for p in [(6, 7), (10, 9), (7, 11), (9, 6)]:
        c.put(*p, "m", 3)
    c.put(5, 7, "m", 0)
    c.put(5, 8, "m", 0)
    return c


def cinder_core():
    c = Cv()
    c.ell(8.0, 8.0, 5.6, 5.6, "k")
    c.ell(8.0, 8.0, 4.2, 4.2, "fl")
    c.put(7, 7, "fl", 0)
    c.put(8, 7, "fl", 0)
    c.put(7, 8, "fl", 0)
    for p in [(4, 8), (11, 6), (9, 12), (6, 4)]:
        c.put(*p, "fl", 3)
    return c


def shell_plate():
    c = Cv()
    for y in range(16):
        for x in range(16):
            dx, dy = x + 0.5 - 8.0, y + 0.5 - 13.0
            r = math.hypot(dx, dy)
            if r <= 9.0 and dy <= 0.5:
                s = 1 if r < 3 else 2
                if int(r) in (4, 7):
                    s = 3
                c.put(x, y, "m", s)
    c.put(5, 7, "m", 0)
    c.put(4, 8, "m", 0)
    return c


def cog():
    c = Cv()
    c.ell(8.0, 8.0, 5.0, 5.0, "m")
    for a in range(0, 360, 45):
        x = 8.0 + 6.0 * math.cos(math.radians(a))
        y = 8.0 + 6.0 * math.sin(math.radians(a))
        c.rect(int(x - 0.5), int(y - 0.5), int(x + 0.5), int(y + 0.5), "m")
    c.ell(8.0, 8.0, 1.6, 1.6, "m", 4)
    for p in [(6, 6), (5, 7)]:
        c.put(*p, "m", 0)
    return c


def hide():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "..xx........xx..",
        "...xx......xx...",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "....xxxxxxxx....",
        "...xx..xx..xx...",
        "..xx...xx...xx..",
        ".......xx.......",
        "................",
        "................"], BASEKEY)
    for p in [(6, 6), (8, 8), (10, 6), (7, 10), (5, 8)]:
        c.put(*p, "m", 3)
    return c


def spool():
    c = Cv()
    c.rect(3, 3, 12, 4, "w", None)
    c.rect(3, 12, 12, 13, "w", None)
    c.rect(4, 5, 11, 11, "m", None)
    for y in (6, 8, 10):
        for x in range(4, 12):
            c.put(x, y, "m", 3)
    c.put(5, 5, "m", 0)
    c.put(5, 7, "m", 0)
    c.seg(11.5, 9.5, 14.5, 14.5, 0.4, "m", sh=1)
    return c


def star(col, big=True):
    c = Cv()
    c.art(0, 0, [
        "................",
        ".......x........",
        ".......x........",
        "......xxx.......",
        "......xxx.......",
        ".xxxxxxxxxxxxx..",
        "...xxxxxxxxx....",
        ".....xxxxx......",
        ".....xxxxx......",
        "....xxx.xxx.....",
        "....xx...xx.....",
        "...xx.....xx....",
        "................",
        "................",
        "................",
        "................"], BASEKEY)
    c.put(7, 6, "white", 0)
    c.put(6, 6, "m", 0)
    c.put(12, 12, "m", 1)
    c.put(13, 11, "m", 0)
    return c


# ---------------------------------------------------------------- plants and food

def mushroom(cap, flat=False):
    c = Cv()
    if flat:
        c.ell(8.0, 7.0, 6.6, 3.4, "m")
        for x in range(2, 14):
            c.erase(x, 8) if c.get(x, 8) is None else None
    else:
        c.ell(8.0, 7.6, 6.0, 5.2, "m")
        for y in range(8, 14):
            for x in range(16):
                c.erase(x, y)
    c.rect(6, 8, 9, 13, "stem", None)
    c.rect(5, 13, 10, 13, "stem", None)
    for x in range(3, 13):
        if c.get(x, 8 if not flat else 9) is None and c.get(x, 7):
            c.put(x, 7, "m", 3)
    spots = [(5, 4), (9, 3), (10, 6), (4, 6)] if not flat else [(5, 5), (9, 5), (11, 7), (3, 7)]
    for p in spots:
        c.put(*p, "white", 0)
    c.put(6, 3, "m", 0)
    return c


def flower(petal, centre="ffd84a", bell=False, starry=False):
    c = Cv()
    c.seg(8.0, 15.0, 8.0, 8.0, 0.5, "leaf", sh=2)
    c.seg(8.0, 12.0, 11.5, 10.0, 0.9, "leaf", None, side_shade=True)
    c.seg(8.0, 13.0, 4.5, 11.0, 0.9, "leaf", None, side_shade=True)
    if bell:
        c.art(0, 0, [
            "................",
            "................",
            ".....x....x.....",
            ".....xx..xx.....",
            ".....xxxxxx.....",
            "....xxxxxxxx....",
            "....xxxxxxxx....",
            "....xxxxxxxx....",
            ".....xxxxxx.....",
            "......xxxx......"], BASEKEY)
        c.put(7, 3, "m", 3)
        c.put(8, 3, "m", 3)
        c.put(5, 5, "m", 0)
    elif starry:
        star_rows = [
            "................",
            ".......x........",
            "......xxx.......",
            "..xxxxxxxxxx....",
            "...xxxxxxxx.....",
            "....xxxxxx......",
            "...xxx..xxx.....",
            "...x......x....."]
        c.art(1, 1, star_rows, BASEKEY)
        c.put(8, 5, "ctr", 0)
        c.put(7, 5, "ctr", 1)
    else:
        for a in range(0, 360, 72):
            x = 8.0 + 3.2 * math.cos(math.radians(a - 90))
            y = 6.0 + 3.2 * math.sin(math.radians(a - 90))
            c.ell(x, y, 2.3, 2.3, "m")
        c.ell(8.0, 6.0, 1.6, 1.6, "ctr", 1)
        c.put(7, 5, "ctr", 0)
    return c


def reeds():
    c = Cv()
    for x0, top in [(4, 3), (8, 1), (11, 4)]:
        c.seg(x0 + 0.5, 15.0, x0 + 0.5, top + 4.0, 0.45, "leaf", sh=2)
        c.rect(x0, top, x0 + 1, top + 4, "w", None)
        c.put(x0, top, "w", 1)
    c.seg(6.0, 14.5, 3.0, 8.0, 0.4, "leaf", sh=1)
    c.seg(10.0, 14.5, 13.5, 9.0, 0.4, "leaf", sh=3)
    return c


def moss():
    c = Cv()
    for (x, y, r) in [(5.0, 10.0, 3.2), (10.5, 10.0, 3.4), (8.0, 7.5, 3.6), (4.0, 12.0, 2.2), (12.0, 12.0, 2.2)]:
        c.ell(x, y, r, r * 0.9, "m")
    c.rect(2, 12, 13, 13, "m", None)
    for p in [(7, 5), (6, 6), (4, 8), (10, 8), (9, 6)]:
        c.put(*p, "m", 0)
    for p in [(8, 10), (5, 12), (11, 12), (12, 10)]:
        c.put(*p, "m", 3)
    return c


def berries():
    c = Cv()
    c.seg(8.0, 2.0, 8.0, 5.5, 0.4, "leaf", sh=2)
    c.ell(5.5, 3.5, 2.4, 1.3, "leaf")
    c.ell(10.5, 3.5, 2.4, 1.3, "leaf")
    for (x, y) in [(5.5, 8.0), (10.5, 8.0), (8.0, 10.0), (4.5, 11.5), (11.5, 11.5), (8.0, 13.0)]:
        c.ell(x, y, 2.2, 2.2, "m")
        c.put(int(x - 0.8), int(y - 0.8), "m", 0)
    return c


def bowl(soup, kind="soup"):
    c = Cv()
    c.ell(8.0, 8.0, 6.4, 2.0, "m")
    c.art(0, 8, [
        ".wwwwwwwwwwwwww.",
        "..wwwwwwwwwwww..",
        "..wwwwwwwwwwww..",
        "...wwwwwwwwww...",
        "....wwwwwwww....",
        "......wwww......"], BASEKEY)
    for x in range(1, 15):
        if c.get(x, 8):
            c.put(x, 8, "w", 1)
    c.put(4, 7, "m", 0)
    c.put(5, 7, "m", 0)
    if kind == "salad":
        for (x, y, r) in [(5.0, 6.0, 2.2), (8.0, 5.0, 2.6), (11.0, 6.0, 2.2)]:
            c.ell(x, y, r, r, "m")
        c.put(7, 4, "ffb04a", 0)
        c.put(10, 5, "e04a40", 0)
    elif kind == "chunks":
        for p in [(5, 7), (9, 8), (11, 7), (7, 8)]:
            c.put(*p, "h", 1)
    elif kind == "chili":
        for p in [(5, 7), (8, 8), (10, 7)]:
            c.put(*p, "6ac04a", 0)
    else:
        steam = "e8f0f4"
        c.no_line.add(steam)
        for (x, y) in [(6, 4), (7, 3), (6, 2), (10, 4), (9, 3), (10, 2)]:
            c.put(x, y, steam, 0)
    return c


def pie(fill):
    c = Cv()
    c.ell(8.0, 8.5, 6.8, 3.4, "crust")
    c.ell(8.0, 8.0, 5.4, 2.4, "m")
    for x in range(3, 14, 3):
        for y in range(6, 11):
            if c.get(x, y) and c.get(x, y)[0] == "m":
                c.put(x, y, "crust", 1)
    for y in (7, 9):
        for x in range(3, 14):
            if c.get(x, y) and c.get(x, y)[0] == "m":
                c.put(x, y, "crust", 1)
    c.rect(2, 10, 13, 12, "crust", None)
    c.ell(8.0, 11.0, 6.0, 1.6, "crust")
    return c


def plate(food, kind):
    c = Cv()
    c.ell(8.0, 10.5, 7.2, 3.2, "dish")
    c.ell(8.0, 10.0, 5.2, 2.0, "dish", 2)
    if kind == "eel":
        arc_pts(c, 8.0, 9.5, 3.4, -200, 80, 1.2, "m", taper=True)
    elif kind == "fish":
        c.ell(7.5, 8.5, 4.2, 2.2, "m")
        c.art(11, 7, ["xx", ".x", "xx"], BASEKEY)
        c.put(5, 8, "k", 2)
        c.put(8, 7, "m", 0)
    elif kind == "feast":
        c.ell(6.0, 8.0, 3.0, 2.6, "m")
        c.seg(8.5, 8.0, 12.5, 5.0, 0.7, "bone", 1)
        c.ell(12.8, 4.7, 1.2, 1.2, "bone", 1)
        c.ell(10.5, 9.5, 2.0, 1.4, "6ac04a")
        c.put(5, 7, "m", 0)
    return c


def skewer(col):
    c = Cv()
    c.seg(2.0, 14.0, 14.0, 2.0, 0.42, "w", sh=1)
    for (x, y) in [(5.0, 11.0), (8.0, 8.0), (11.0, 5.0)]:
        c.ell(x, y, 1.9, 1.9, "m")
        c.put(int(x - 1), int(y - 1), "m", 0)
    return c


def sushi(fish):
    c = Cv()
    for x0, y0 in ((1, 5), (8, 7)):
        c.rect(x0, y0 + 3, x0 + 6, y0 + 6, "rice", None)
        c.rect(x0, y0, x0 + 6, y0 + 2, "m", None)
        c.put(x0 + 1, y0, "m", 0)
        c.put(x0 + 2, y0 + 1, "white", 0)
        c.rect(x0 + 2, y0 + 3, x0 + 3, y0 + 6, "k", 2)
    return c


def fish_icon(body, belly, kind="fish"):
    c = Cv()
    if kind == "eel":
        for i in range(24):
            t = i / 23.0
            x = 2.0 + 12.0 * t
            y = 8.0 + 3.2 * math.sin(t * math.pi * 2.0)
            c.ell(x, y, 1.6 - 0.6 * t, 1.6 - 0.6 * t, "m")
        c.put(2, 7, "white", 0)
        c.put(3, 7, "k", 2)
        return c
    if kind == "jelly":
        c.ell(8.0, 6.0, 5.6, 4.4, "m")
        for x in range(16):
            for y in range(7, 16):
                if c.get(x, y) and y > 6:
                    c.erase(x, y)
        c.rect(3, 6, 12, 6, "m", 3)
        for x in (4, 6, 9, 11):
            for y in range(7, 13):
                c.put(x + (1 if y % 3 == 0 else 0), y, "h", 1)
        c.put(5, 3, "white", 0)
        c.put(6, 2, "m", 0)
        return c
    if kind == "ray":
        c.art(0, 0, [
            "................",
            "................",
            "................",
            ".......x........",
            "......xxx.......",
            "....xxxxxxx.....",
            "..xxxxxxxxxxx...",
            "xxxxxxxxxxxxxxx.",
            "..xxxxxxxxxxx...",
            "....xxxxxxx.....",
            "......xxx.......",
            ".......x........",
            ".......x........",
            "........x.......",
            ".........x......",
            "................"], BASEKEY)
        c.put(6, 6, "k", 2)
        c.put(9, 6, "k", 2)
        c.put(5, 7, "m", 0)
        return c
    # an ordinary fish facing left
    c.ell(7.0, 8.0, 5.6, 3.4, "m")
    c.art(11, 4, [
        "...x",
        "..xx",
        ".xxx",
        "xxx.",
        "xxx.",
        ".xxx",
        "..xx",
        "...x"], {"x": ("m", None)})
    c.art(5, 3, ["xxxx.", ".xxxx"], {"x": ("m", 3)})
    for y in range(9, 12):
        for x in range(2, 12):
            if c.get(x, y) and c.get(x, y)[0] == "m":
                c.put(x, y, "h", None)
    c.put(3, 7, "white", 0)
    c.put(3, 8, "k", 2)
    c.put(5, 7, "m", 3)
    c.put(5, 8, "m", 3)
    c.put(5, 9, "m", 3)
    c.put(6, 6, "m", 0)
    c.put(7, 6, "m", 0)
    if kind == "koi":
        for p in [(8, 7), (9, 8), (10, 7), (7, 9)]:
            c.put(*p, "spot", 0)
    if kind == "angler":
        c.seg(3.0, 5.0, 2.0, 2.0, 0.35, "h", sh=1)
        c.put(1, 1, "fffbd0", 0)
        c.no_line.add("fffbd0")
    return c


def potion(liquid):
    c = Cv()
    c.ell(8.0, 10.0, 4.8, 4.4, "glass")
    c.rect(6, 4, 9, 6, "glass", None)
    c.rect(6, 2, 9, 3, "w", None)
    for y in range(9, 15):
        for x in range(16):
            v = c.get(x, y)
            if v and v[0] == "glass":
                c.put(x, y, "m", None)
    for x in range(16):
        v = c.get(x, 9)
        if v and v[0] == "m":
            v[1] = 0
    c.put(5, 7, "white", 0)
    c.put(5, 8, "white", 0)
    c.put(4, 9, "white", 0)
    return c


def bomb():
    c = Cv()
    c.ell(7.5, 9.5, 4.8, 4.8, "k")
    c.rect(9, 4, 10, 5, "h", None)
    c.seg(10.0, 4.0, 12.5, 1.8, 0.42, "w", sh=1)
    c.put(13, 1, "fl", 0)
    c.put(14, 1, "fl", 1)
    c.put(13, 0, "fl", 2)
    c.no_line.add("fl")
    c.put(5, 7, "k", 0)
    c.put(5, 8, "k", 1)
    c.put(6, 6, "k", 1)
    return c


def blast_charge():
    c = Cv()
    for x0 in (3, 6, 9):
        c.rect(x0, 5, x0 + 2, 13, "m", None)
        c.put(x0, 5, "m", 0)
    c.rect(3, 8, 11, 9, "h", None)
    c.seg(7.5, 4.5, 9.5, 1.5, 0.4, "w", sh=1)
    c.put(10, 1, "fl", 0)
    c.put(11, 0, "fl", 1)
    c.no_line.add("fl")
    return c


def fire_flask():
    c = potion("ff9a2a")
    c.rect(6, 1, 9, 3, "cloth", None)
    for p in [(7, 0), (8, 0), (6, 0)]:
        c.put(*p, "fl", 1)
    c.no_line.add("fl")
    return c


def rune():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        ".....xxxxxx.....",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "....xxxxxxxx....",
        "................",
        "................"], {"x": ("stone", None)})
    for p in [(7, 4), (7, 5), (7, 6), (7, 7), (7, 8), (7, 9), (7, 10), (6, 5), (5, 6), (8, 5), (9, 6), (6, 9), (9, 9), (5, 10), (10, 10)]:
        c.put(*p, "fl", 1)
    c.put(7, 7, "fl", 0)
    return c


def crown(col):
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "..x....x....x...",
        "..xx..xxx..xx...",
        "..xxx.xxx.xxx...",
        "..xxxxxxxxxxx...",
        "..xxxxxxxxxxx...",
        "..yyyyyyyyyyy...",
        "..xxxxxxxxxxx...",
        "..xxxxxxxxxxx...",
        "................",
        "................",
        "................",
        "................",
        "................"], BASEKEY)
    for p in [(4, 9), (7, 9), (10, 9)]:
        c.put(*p, "fl", 0)
    c.put(7, 3, "fl", 1)
    c.put(2, 3, "fl", 1)
    c.put(12, 3, "fl", 1)
    for x in range(3, 13):
        for y in (10, 11):
            v = c.get(x, y)
            if v:
                v[1] = 2
    c.rect(2, 9, 12, 10, "m", None)
    c.rect(2, 8, 12, 8, "g", None)
    for p in [(4, 8), (7, 8), (10, 8)]:
        c.put(*p, "fl", 0)
    c.put(3, 6, "m", 0)
    c.put(3, 5, "m", 0)
    return c


def maul(head):
    c = Cv()
    c.seg(2.0, 14.0, 10.0, 6.0, 0.72, "w", side_shade=True)
    c.seg(7.5, 2.5, 13.5, 8.5, 2.1, "m", side_shade=True)
    c.put(9, 4, "m", 0)
    c.put(8, 5, "m", 0)
    c.put(9, 6, "g", 1)
    c.put(10, 6, "g", 2)
    return c


def block(kind):
    c = Cv()
    if kind == "wood":
        c.rect(1, 2, 14, 13, "w", 2)
        for y in (2, 6, 10):
            c.rect(1, y, 14, y, "w", 1)
            c.rect(1, y + 3, 14, y + 3, "w", 3)
        for (x, y) in [(5, 3), (5, 4), (5, 5), (10, 7), (10, 8), (10, 9), (4, 11), (4, 12)]:
            c.put(x, y, "w", 4)
    else:
        c.rect(1, 2, 14, 13, "stone", 2)
        for y in (2, 6, 10):
            c.rect(1, y, 14, y, "stone", 1)
            c.rect(1, y + 3, 14, y + 3, "stone", 3)
        for (x, y) in [(7, 3), (7, 4), (7, 5), (3, 7), (3, 8), (3, 9), (11, 7), (11, 8), (11, 9), (7, 11), (7, 12)]:
            c.put(x, y, "stone", 4)
    return c



# ---------------------------------------------------------------- buildable objects (drawn standing in a 16px tile)

def o_boat():
    """A little rowboat, seen from the side and a touch above."""
    c = Cv(22, 11)
    c.art(0, 0, [
        "......................",
        "kk..................kk",
        "kwkkkkkkkkkkkkkkkkkkwk",
        ".kwWWWWWWWWWWWWWWWWwk.",
        ".kwddddhdddddhddddwwk.",
        "..kwwwwwwwwwwwwwwwwk..",
        "..kwwwwwwwwwwwwwwwwk..",
        "...kddddddddddddddk...",
        "....kddddddddddddk....",
        ".....kkkkkkkkkkkk.....",
        "......................"], {"w": ("w", 2), "W": ("w", 1), "d": ("w", 3), "h": ("w", 4), "k": ("k", 3)})
    return c


def o_chest(gold=False):
    c = Cv(16, 14)
    c.art(0, 0, [
        "................",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".WWWWWWWWWWWWWW.",
        ".WWWWWWWWWWWWWW.",
        ".kkkkkkkkkkkkkk.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".dddddddddddddd.",
        "................"], {"w": ("w", None), "W": ("w", 2), "k": ("k", 2), "d": ("w", 4)})
    for y in range(1, 13):
        if y != 6:
            c.put(3, y, "h", 1 if y < 6 else 2)
            c.put(12, y, "h", 2 if y < 6 else 3)
    for x in range(1, 15):
        c.put(x, 1, "w", 1)
    c.rect(7, 5, 8, 8, "g", None)
    c.put(7, 7, "k", 2)
    c.put(7, 5, "g", 0)
    for y in range(7, 12):
        c.put(1, y, "w", 1)
        c.put(14, y, "w", 3)
    return c


def o_workbench():
    c = Cv(16, 16)
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "................",
        ".aaaaaaaaaaaaaa.",
        ".bbbbbbbbbbbbbb.",
        ".bbbbbbbbbbbbbb.",
        ".bbbbbbbbbbbbbb.",
        ".cccccccccccccc.",
        ".dddddddddddddd.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".dd..........dd.",
        "................"], BASEKEY)
    for x in (5, 10):
        for y in range(4, 8):
            c.put(x, y, "w", 3)
    # a saw and a hammer lying on top
    c.rect(2, 2, 6, 3, "h", None)
    c.put(2, 3, "h", 3)
    c.rect(7, 2, 8, 3, "w", 2)
    c.rect(10, 1, 12, 2, "h", None)
    c.seg(11.5, 3.0, 13.5, 6.5, 0.45, "w", sh=1)
    return c


def o_furnace():
    c = Cv(16, 20)
    c.art(0, 0, [
        "..........hhh...",
        "..........hhh...",
        "..........hhh...",
        "....ssssssssss..",
        "..ssssssssssssss",
        ".sssssssssssssss",
        ".sssssssssssssss",
        ".sssssssssssssss",
        ".sssssssssssssss",
        ".ssssKKKKKKsssss",
        ".sssKKKKKKKKssss",
        ".sssKKKKKKKKssss",
        ".sssKKKKKKKKssss",
        ".sssKKKKKKKKssss",
        ".sssKKKKKKKKssss",
        ".sssssssssssssss",
        ".sssssssssssssss",
        ".SSSSSSSSSSSSSSS",
        "................",
        "................"], {"s": ("stone", None), "S": ("stone", 3), "h": ("stone", None), "K": ("k", 3)})
    # mortar lines
    for y in (6, 8, 16):
        for x in range(2, 15):
            if c.get(x, y) and c.get(x, y)[0] == "stone" and (x + y) % 5 == 0:
                c.put(x, y, "stone", 4)
    for (x, y) in [(4, 6), (9, 6), (13, 6), (2, 8), (7, 8), (12, 8), (5, 16), (10, 16), (14, 13), (2, 12)]:
        c.put(x, y, "stone", 3)
    # the fire inside
    for (x, y, sh) in [(5, 14, 2), (6, 14, 1), (7, 14, 1), (8, 14, 1), (9, 14, 2), (10, 14, 3), (6, 13, 2), (7, 13, 0),
                       (8, 13, 1), (9, 13, 2), (7, 12, 1), (8, 12, 2), (7, 11, 2), (5, 13, 3), (10, 13, 3)]:
        c.put(x, y, "fl", sh)
    c.no_line.add("fl")
    c.put(11, 0, "stone", 4)
    c.put(12, 0, "stone", 4)
    return c


def o_anvil():
    c = Cv(16, 14)
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "...xxxxxxxxxxxx.",
        "xxxxxxxxxxxxxxx.",
        ".xxxxxxxxxxxxxx.",
        "...xxxxxxxxxxx..",
        ".....xxxxxx.....",
        ".....xxxxxx.....",
        "....xxxxxxxx....",
        "...wwwwwwwwww...",
        "...wwwwwwwwww...",
        "...wwwwwwwwww...",
        "................"], BASEKEY)
    for x in range(3, 15):
        c.put(x, 3, "m", 0 if x < 10 else 1)
    c.put(0, 4, "m", 1)
    return c


def o_cookpot():
    c = Cv(16, 18)
    # logs and fire underneath
    c.seg(1.5, 16.0, 11.0, 13.0, 1.0, "w", side_shade=True)
    c.seg(14.5, 16.0, 5.0, 13.0, 1.0, "w", side_shade=True)
    for (x, y, sh) in [(4, 13, 2), (5, 12, 1), (6, 13, 0), (8, 12, 1), (9, 13, 1), (10, 12, 2), (11, 13, 2), (7, 13, 1), (12, 12, 3), (3, 12, 3)]:
        c.put(x, y, "fl", sh)
    # the pot
    c.ell(8.0, 8.6, 6.4, 4.6, "k")
    c.rect(2, 4, 13, 5, "k", None)
    c.ell(8.0, 4.4, 5.6, 1.4, "m")
    for x in range(2, 14):
        c.put(x, 3, "k", 1) if c.get(x, 4) and c.get(x, 3) is None else None
    c.put(5, 4, "m", 0)
    c.put(6, 4, "m", 0)
    for p in [(4, 7), (4, 8), (5, 6), (4, 9)]:
        c.put(*p, "k", 0)
    # handles and steam
    c.put(1, 5, "k", 2)
    c.put(14, 5, "k", 2)
    steam = "eef4f6"
    c.no_line.update({steam, "fl"})
    for (x, y) in [(6, 1), (7, 0), (10, 1), (9, 2)]:
        c.put(x, y, steam, 0)
    return c


def o_alchemy():
    c = o_workbench()
    for (x, y) in list(c.px):
        if y < 4:
            c.erase(x, y)
    c.ell(4.0, 2.4, 1.9, 1.9, "glass")
    c.rect(3, 0, 4, 1, "glass", None)
    c.ell(4.0, 3.0, 1.6, 1.1, "m")
    c.rect(8, 0, 9, 3, "glass", None)
    c.rect(8, 2, 9, 3, "a0e8ff", 0)
    c.ell(12.0, 2.6, 2.0, 1.6, "glass")
    c.rect(12, 0, 12, 1, "glass", None)
    c.ell(12.0, 3.0, 1.6, 0.9, "ff8a3a")
    return c


def o_arcane():
    c = Cv(18, 22)
    c.art(0, 0, [
        "..................",
        "..................",
        "........GG........",
        ".......GggG.......",
        ".......GggG.......",
        "......GgggGG......",
        "......GggggG......",
        ".......GggG.......",
        "........GG........",
        "..................",
        "..ssssssssssssss..",
        ".ssssssssssssssss.",
        ".SSSSSSSSSSSSSSSS.",
        "...ssssssssssss...",
        "...ssssssssssss...",
        "...ssssssssssss...",
        "...ssssssssssss...",
        "..ssssssssssssss..",
        ".ssssssssssssssss.",
        ".SSSSSSSSSSSSSSSS.",
        "..................",
        ".................."], {"s": ("dstone", None), "S": ("dstone", 3), "G": ("m", 3), "g": ("m", 1)})
    c.put(8, 3, "m", 0)
    c.put(8, 4, "white", 0)
    c.put(7, 5, "m", 0)
    for p in [(6, 14), (8, 15), (10, 14), (12, 15), (7, 16), (11, 16)]:
        c.put(*p, "m", 1)
    for (x, y) in [(4, 6), (13, 4), (12, 8), (5, 2)]:
        c.put(x, y, "m", 0)
    c.no_line.add("glow")
    return c


def o_planter():
    c = Cv(16, 12)
    c.art(0, 0, [
        "................",
        "................",
        "................",
        ".wwwwwwwwwwwwww.",
        ".wssssssssssssw.",
        ".wssssssssssssw.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".wwwwwwwwwwwwww.",
        ".dddddddddddddd.",
        "................",
        "................"], {"w": ("w", None), "s": ("soil", None), "d": ("w", 4)})
    for x in (5, 10):
        for y in range(6, 9):
            c.put(x, y, "w", 3)
    return c


def o_waystone():
    c = Cv(14, 24)
    c.art(0, 0, [
        "..............",
        "..............",
        ".....ssss.....",
        "....ssssss....",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "...ssssssss...",
        "..ssssssssss..",
        "..ssssssssss..",
        "..ssssssssss..",
        "..ssssssssss..",
        "..ssssssssss..",
        ".ssssssssssss.",
        ".ssssssssssss.",
        ".SSSSSSSSSSSS.",
        "..............",
        "..............",
        "..............",
        ".............."], {"s": ("stone", None), "S": ("stone", 3)})
    for p in [(6, 5), (7, 5), (6, 6), (6, 7), (7, 7), (7, 8), (6, 9), (6, 10), (7, 10), (5, 12), (8, 12), (6, 13), (7, 13), (6, 14), (7, 15), (6, 16)]:
        c.put(*p, "m", 1)
    c.put(6, 7, "white", 0)
    c.put(7, 13, "m", 0)
    return c


def o_door():
    c = Cv(16, 22)
    c.rect(1, 2, 14, 21, "h", None)
    c.rect(3, 4, 12, 21, "w", None)
    for x in (6, 9):
        for y in range(4, 22):
            c.put(x, y, "w", 3)
    for y in (7, 17):
        c.rect(3, y, 12, y, "k", 2)
    c.put(11, 12, "g", 1)
    c.put(11, 13, "g", 2)
    for x in range(3, 13):
        c.put(x, 4, "w", 1)
    return c


def o_lamp():
    c = Cv(12, 28)
    c.rect(5, 9, 6, 26, "h", None)
    c.rect(3, 26, 8, 27, "h", None)
    c.art(1, 1, [
        "...hhhh...",
        "..hhhhhh..",
        ".hhhhhhhh.",
        ".hGGGGGGh.",
        ".hGAAGGGh.",
        ".hGAWGGGh.",
        ".hGGGGGGh.",
        ".hhhhhhhh.",
        "...hhhh..."], {"h": ("h", None), "G": ("g", 2), "A": ("g", 0), "W": ("white", 0)})
    return c


def o_torch():
    c = Cv(16, 16)
    c.rect(7, 7, 8, 14, "w", None)
    c.rect(6, 6, 9, 7, "h", None)
    for (x, y, sh) in [(7, 5, 1), (8, 5, 1), (6, 5, 2), (9, 5, 2), (7, 4, 0), (8, 4, 1), (7, 3, 1), (8, 3, 2), (7, 2, 2), (6, 4, 3), (9, 4, 3), (8, 1, 3)]:
        c.put(x, y, "fl", sh)
    return c


def o_pot():
    c = Cv(16, 14)
    c.ell(8.0, 8.6, 5.4, 4.8, "clay")
    c.rect(6, 2, 9, 4, "clay", None)
    c.rect(5, 2, 10, 2, "clay", 1)
    c.put(5, 7, "clay", 0)
    c.put(5, 8, "clay", 0)
    for x in range(4, 13):
        if c.get(x, 9):
            c.put(x, 9, "clay", 3)
    return c


# ---- the great hearth: a tiered stone dais ringed by seven shard stones, a bronze
# brazier on a pillar, and a big fire drawn as separate animated frames on top.
# scripts/art.gd draw_hearth() puts the parts together and lights the shard sockets.
HW, HH = 88, 106
HCX = 44.0
# tiers (centre y of the top surface, rx, ry, face height)
H_T1 = (84.0, 42.0, 11.5, 5)
H_T2 = (74.0, 29.0, 8.0, 4)
H_T3 = (66.0, 17.0, 5.0, 3)
H_SOCKETS = []
for i in range(7):
    a = math.radians(90 + i * 360 / 7)
    H_SOCKETS.append((HCX + math.cos(a) * 36.5, H_T1[0] + math.sin(a) * 9.6))

def h_ellipse(cx, cy, rx, ry):
    for y in range(HH):
        for x in range(HW):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                yield x, y

def h_tier(c, cy, rx, ry, fh, mat):
    for x, y in h_ellipse(HCX, cy + fh, rx, ry):
        c.put(x, y, mat, 3)
    for x, y in h_ellipse(HCX, cy, rx, ry):
        dy = (y + 0.5 - cy) / ry
        c.put(x, y, mat, 1 if dy < -0.6 else 2)
    # flagstone joints: a ring and radial lines
    for x, y in h_ellipse(HCX, cy, rx, ry):
        dx = (x + 0.5 - HCX) / rx
        dy = (y + 0.5 - cy) / ry
        r = math.hypot(dx, dy)
        ang = math.degrees(math.atan2(dy, dx)) % 360
        if abs(r - 0.6) < 0.06 or (r > 0.6 and abs((ang % 30) - 15) > 13.6):
            c.put(x, y, mat, 3)
    # the face: blocks with vertical joints
    for k in range(-8, 9):
        x = int(HCX + k * rx / 8.5)
        for y in range(HH):
            p = c.get(x, y)
            if p and p[0] == mat and p[1] == 3:
                inside_top = ((x + 0.5 - HCX) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0
                if not inside_top and k % 2 == 0:
                    c.put(x, y, mat, 4)

H_STH = 18
def h_stone(c, sx, sy):
    """A standing stone with a socket for one ember shard on top."""
    x0 = int(round(sx)) - 2
    yb = int(round(sy))
    top = yb - H_STH
    c.rect(x0, top, x0 + 4, yb, "pil", 2)
    c.rect(x0, top, x0, yb, "pil", 1)
    c.rect(x0 + 4, top, x0 + 4, yb, "pil", 3)
    c.rect(x0 - 1, yb - 1, x0 + 5, yb, "pil", 3)
    c.rect(x0 - 1, top - 1, x0 + 5, top, "pil", 1)
    c.put(x0 + 5, top, "pil", 3)
    # carved runes
    for (rx, ry) in ((2, 6), (1, 8), (3, 8), (2, 10), (2, 13)):
        c.put(x0 + rx, top + ry, "pil", 4)
    # the socket where a shard sits
    c.rect(x0, top - 4, x0 + 4, top - 2, "pil", 2)
    c.put(x0, top - 4, "pil", 1)
    c.put(x0 + 4, top - 2, "pil", 3)
    c.rect(x0 + 1, top - 4, x0 + 3, top - 2, "sock", 2)

H_FRONT = set()
def o_hearth():
    c = Cv(HW, HH)
    h_tier(c, *H_T1, "dais")
    back = [s for s in H_SOCKETS if s[1] < H_T1[0]]
    front = [s for s in H_SOCKETS if s[1] >= H_T1[0]]
    for s in sorted(back, key=lambda s: s[1]):
        h_stone(c, *s)
    h_tier(c, *H_T2, "dais2")
    h_tier(c, *H_T3, "dais")
    # pedestal: a stout column with gold bands, flaring at the foot and the head
    for y in range(44, 67):
        for x in range(HW):
            dx = (x + 0.5 - HCX)
            half = 7.0 if 50 <= y <= 61 else 9.5
            if abs(dx) <= half:
                n = dx / half
                c.put(x, y, "ped", 1 if n < -0.5 else 3 if n > 0.45 else 2)
    for y in (49, 50, 62, 63):
        for x in range(HW):
            dx = (x + 0.5 - HCX) / 10.0
            if abs(dx) <= 1.0:
                c.put(x, y, "gold", (1 if dx < -0.3 else 3 if dx > 0.5 else 2) + (0 if y in (49, 62) else 1))
    for y in range(52, 60, 3):
        c.put(int(HCX) - 3, y, "ped", 4)
        c.put(int(HCX) + 2, y + 1, "ped", 4)
    # bowl body (lower half ellipse)
    BY = 36.0
    for x, y in h_ellipse(HCX, BY, 29.0, 15.0):
        if y >= BY:
            dx = (x + 0.5 - HCX) / 29.0
            sh = 1 if dx < -0.6 else 3 if dx > 0.5 else 2
            if y > BY + 10:
                sh = min(4, sh + 1)
            c.put(x, y, "bowl", sh)
    # gold band round the belly
    for x in range(HW):
        dx = (x + 0.5 - HCX) / 29.0
        if abs(dx) < 0.97:
            yy = int(BY + 15 * math.sqrt(max(0.0, 1 - dx * dx)) * 0.42)
            sh = 1 if dx < -0.3 else 3 if dx > 0.5 else 2
            c.put(x, yy, "gold", sh)
            c.put(x, yy + 1, "gold", min(4, sh + 1))
    # the sun emblem on the front
    sun = ["....g.g.g....",
           ".....ggg.....",
           "..g.GGGGG.g..",
           "...GGWWWGG...",
           "ggGGWWWWWGGgg",
           "...GGWWWGG...",
           "..g.GGGGG.g..",
           ".....ggg.....",
           "....g.g.g...."]
    c.art(int(HCX) - 6, int(BY) + 4, sun, {"g": ("gold", 2), "G": ("gold", 1), "W": ("gold", 0)})
    # rim: an ellipse ring
    for x, y in h_ellipse(HCX, BY - 1, 30.5, 8.0):
        inner = ((x + 0.5 - HCX) / 26.0) ** 2 + ((y + 0.5 - (BY - 1)) / 5.6) ** 2 <= 1.0
        if not inner:
            dy = y + 0.5 - (BY - 1)
            c.put(x, y, "gold", 1 if dy < -1.5 else 2 if dy < 3 else 3)
            if dy > -0.5:
                H_FRONT.add((x, y))
        else:
            c.put(x, y, "coal", 3 if y < BY - 2 else 2)
    # glowing coals
    random.seed(4)
    for x, y in h_ellipse(HCX, BY - 0.5, 24.0, 4.8):
        if random.random() < 0.35:
            c.put(x, y, "fl", random.choice([2, 3, 3, 4]))
    for s in sorted(front, key=lambda s: s[1]):
        h_stone(c, *s)
    c.no_line.add("fl")
    return c

def hearth_front(b):
    im = Image.new("RGBA", (HW, HH), (0, 0, 0, 0))
    for (x, y) in H_FRONT:
        im.putpixel((x, y), b.getpixel((x, y)))
        for dy in (1,):
            q = b.getpixel((x, y + dy))
            if q[3] and (x, y + dy) not in H_FRONT:
                im.putpixel((x, y + dy), q)
    return im

# fire sizes as the shards come home: (height, width)
FIRE_SIZES = [(0.36, 0.62), (0.68, 0.84), (1.0, 1.0)]
P_SUNFIRE = [(255, 255, 255), (255, 250, 222), (255, 232, 150), (255, 196, 92), (236, 140, 60)]


def hearth_fire(f, n=6, size=2):
    """Big rolling flame. f = frame index, size = index into FIRE_SIZES."""
    FW, FH = 62, 66
    hs, ws = FIRE_SIZES[size]
    c = Cv(FW, FH)
    cx = FW / 2
    ph = f / n * math.tau
    for y in range(FH):
        for x in range(FW):
            u = (x + 0.5 - cx) / (25.0 * ws)
            v = (FH - y - 0.5) / (FH * hs)  # 0 at the base, 1 at the top
            if v > 0.98:
                continue
            wob = 0.12 * math.sin(v * 9.0 - ph * 2 + u * 2) + 0.07 * math.sin(v * 17 + ph * 3)
            width = (1.0 - v) ** 0.85 * (0.95 + 0.25 * math.sin(v * 5 - ph)) 
            d = abs(u + wob * v * 2.0) / max(0.01, width)
            # tongues
            tongue = 0.0
            for k, (off, sp) in enumerate([(-0.55, 1.0), (0.5, 1.3), (-0.15, 0.8), (0.25, 1.6)]):
                tu = u - off - 0.15 * math.sin(v * 6 - ph * sp + k)
                th = 0.55 + 0.25 * math.sin(ph * sp + k * 1.7)
                tw = 0.16 * (1 - v / th) if v < th else 0
                if abs(tu) < tw:
                    tongue = max(tongue, 1 - abs(tu) / max(tw, 0.01))
            core = 1 - d
            heat = max(core, tongue * 0.8)
            if heat <= 0 or v > 0.98:
                continue
            heat += 0.25 * (1 - v)
            sh = 0 if heat > 1.0 else 1 if heat > 0.75 else 2 if heat > 0.45 else 3 if heat > 0.2 else 4
            c.put(x, y, "fl", sh)
    c.no_line.add("fl")
    return c

def hearth_ember():
    c = Cv(15, 19)
    rows = [".......W.......",
            "......WYW......",
            ".....WYYYW.....",
            "....WYYOYYW....",
            "...WYYOOOYYW...",
            "..WYYOOROOYYW..",
            ".WYYOORRROOYYW.",
            "WYYOORRRRROOYYW",
            ".WYYOORRROOYYW.",
            "..WYYOORROOYW..",
            "...WYYORROYW...",
            "....WYYROYW....",
            ".....WYROW.....",
            "......WYW......",
            ".......W......."]
    c.art(0, 2, rows, {"W": ("fl", 0), "Y": ("fl", 1), "O": ("fl", 2), "R": ("fl", 3)})
    return c


HEARTH_PAL = None


def hearth_parts():
    """The hearth's extra layers: the bowl's front lip, six fire frames and the ember."""
    b = o_hearth().render(HEARTH_PAL)
    out = {"hearth_front": hearth_front(b), "hearth_ember": hearth_ember().render(HEARTH_PAL)}
    for f in range(6):
        for sz in range(3):
            out["hearth_fire_%d_%d" % (sz, f)] = hearth_fire(f, size=sz).render(HEARTH_PAL, outline=False)
        out["hearth_sun_%d" % f] = hearth_fire(f, size=2).render(dict(HEARTH_PAL, fl=P_SUNFIRE), outline=False)
    return out


def objects():
    pal = base_pals()
    pal.update({"soil": P_SOIL, "dstone": ramp("5e5862"), "clay": ramp("b8704a"), "h": ramp("5a5866")})
    global HEARTH_PAL
    HEARTH_PAL = dict(pal, dais=ramp("7a6a5e"), dais2=ramp("8a7a6c"), pil=ramp("6a6270"), sock=ramp("2a2230"),
                      ped=ramp("5e5660"), bowl=ramp("7a4a30"), gold=ramp("d09a3a"), coal=ramp("3a2a28"))
    out = {}
    out["chest"] = (o_chest(), dict(pal, h=ramp("6a6878")))
    out["boat"] = (o_boat(), dict(pal, w=ramp("9a6238"), k=ramp("4a2c1c")))
    out["cache"] = (o_chest(True), dict(pal, w=ramp("8a3a30"), h=ramp("e8b040")))
    out["workbench"] = (o_workbench(), dict(pal, h=ramp("9aa0aa")))
    out["furnace"] = (o_furnace(), pal)
    out["anvil"] = (o_anvil(), dict(pal, m=ramp("5e6472")))
    out["cookpot"] = (o_cookpot(), dict(pal, m=ramp("e08a3a")))
    out["alchemy"] = (o_alchemy(), dict(pal, m=ramp("a8e060"), h=ramp("9aa0aa")))
    out["arcane"] = (o_arcane(), dict(pal, m=ramp("b088ff")))
    out["planter"] = (o_planter(), pal)
    out["waystone"] = (o_waystone(), dict(pal, m=ramp("8ae0ff")))
    out["door"] = (o_door(), dict(pal, h=ramp("4a3a30")))
    out["lamp"] = (o_lamp(), dict(pal, g=ramp("ffd080")))
    out["torch"] = (o_torch(), pal)
    out["pot"] = (o_pot(), pal)
    out["hearth"] = (o_hearth(), HEARTH_PAL)
    out["tailor"] = (o_tailor(), dict(pal, m=ramp("c84a4a"), h=ramp("9aa0aa"), cloth=ramp("d8d0b8")))
    return out


# ---------------------------------------------------------------- 1.9: leather, cloth, farm

def gauntlets(metal):
    c = Cv()
    one = [
        "..XXXX.",
        ".XXXXXX",
        ".XXXXXX",
        ".YYYYYY",
        ".XXXXXX",
        "XXXXXXX",
        "XXXXXXX",
        ".XXXXX.",
        "..XXX..",
    ]
    c.art(7, 4, one, {"X": ("M", 3), "Y": ("g", 3)})
    c.art(2, 3, one, {"X": ("m", None), "Y": ("g", None)})
    # knuckle plates
    for x in range(3, 8):
        c.put(x, 8, "m", 3 if x % 2 else 1)
    c.put(3, 5, "m", 0)
    c.put(3, 6, "m", 0)
    return c


def coif():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        ".....xxxxxx.....",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xxxxKKKKxxxx..",
        "..xxxKKKKKKxxx..",
        "..xxxKKKKKKxxx..",
        "..xxxxKKKKxxxx..",
        ".xxxxxxxxxxxxxx.",
        ".xxxxxxxxxxxxxx.",
        "..yyyyyyyyyyyy..",
        "................",
        "................"], BASEKEY)
    for y in range(3, 6):
        c.put(7, y, "m", 3)
    c.put(5, 4, "m", 0)
    c.put(4, 5, "m", 0)
    return c


def hood():
    c = Cv()
    c.art(0, 0, [
        "................",
        ".......x........",
        "......xxx.......",
        ".....xxxxx......",
        "....xxxxxxx.....",
        "...xxxxxxxxx....",
        "...xxxxxxxxxx...",
        "..xxxxKKKKxxx...",
        "..xxxKKKKKKxxx..",
        "..xxxKKKKKKxxx..",
        "..xxxxKKKKxxxx..",
        ".xxxxxxxxxxxxxx.",
        ".xxxxxxxxxxxxxx.",
        "..yyyyyyyyyyyy..",
        "................",
        "................"], BASEKEY)
    c.put(6, 3, "m", 0)
    c.put(5, 4, "m", 0)
    c.put(4, 5, "m", 0)
    return c


def leather_body():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "...xxx....xxx...",
        "..xxxxx..xxxxx..",
        ".xxxxxxxxxxxxxx.",
        ".xxxxxxxxxxxxxx.",
        ".xxx.xxxxxx.xxx.",
        "....xxxxxxxx....",
        "....xxxxxxxx....",
        "....xxxxxxxx....",
        "....yyyyyyyy....",
        "....xxxxxxxx....",
        "....xxxxxxxx....",
        "................",
        "................",
        "................"], BASEKEY)
    # laces and stitching
    for y in (4, 6, 8):
        c.put(7, y, "g", 1)
        c.put(8, y, "g", 1)
    for y in range(4, 13):
        c.put(7, y, "m", 3) if c.get(7, y) and c.get(7, y)[0] == "m" else None
    c.put(9, 10, "g", 0)
    return c


def robe_top():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "...xxxx..xxxx...",
        "..xxxxxx.xxxxx..",
        ".xxxxxxyyxxxxxx.",
        "xxxxxxxyyxxxxxxx",
        "xxx.xxxyyxxx.xxx",
        "xx..xxxyyxxx..xx",
        "xx..xxxyyxxx..xx",
        "....xxxyyxxx....",
        "....yyyyyyyy....",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "................",
        "................"], BASEKEY)
    c.put(5, 4, "m", 0)
    c.put(5, 5, "m", 0)
    return c


def chaps():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "...yyyyyyyyyy...",
        "..xxxxxxxxxxxx..",
        "..xxxx....xxxx..",
        "..xxxx....xxxx..",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "...xxxx..xxxx...",
        "..xxxxx..xxxxx..",
        "................",
        "................"], BASEKEY)
    # inner legs show cloth trousers through the open chaps
    c.rect(6, 4, 9, 5, "k", 2)
    for y in range(5, 13, 2):
        c.put(3, y, "g", 1)
        c.put(12, y, "g", 2)
    return c


def robe_skirt():
    c = Cv()
    c.art(0, 0, [
        "................",
        "................",
        "....yyyyyyyy....",
        "....xxxxxxxx....",
        "....xxxxxxxx....",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "...xxxxxxxxxx...",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        "..xxxxxxxxxxxx..",
        ".xxxxxxxxxxxxxx.",
        ".xxxxxxxxxxxxxx.",
        ".yyyyyyyyyyyyyy.",
        "................",
        "................"], BASEKEY)
    for y in range(4, 13):
        c.put(5 if y < 8 else 4, y, "m", 1)
        c.put(10 if y < 8 else 11, y, "m", 3)
    return c


def soft_boots(trim=True):
    c = Cv()
    one = [
        "...XXXX",
        "...XXXX",
        "...XXXX",
        "...XXXX",
        "...XXXX",
        ".XXXXXX",
        "XXXXXXX",
        "XXXXXXX",
        "kkkkkkk"]
    c.art(7, 4, one, {"X": ("M", 3), "k": ("k", 3)})
    c.art(2, 5, one, {"X": ("m", None), "k": ("k", 2)})
    if trim:
        for x in range(5, 9):
            c.put(x, 5, "g", 1)
        for x in range(10, 14):
            c.put(x, 4, "g", 3)
    return c


def vambraces(soft=False):
    c = Cv()
    one = [
        ".XXXX.",
        "XXXXXX",
        "YYYYYY",
        "XXXXXX",
        "XXXXXX",
        "YYYYYY",
        "XXXXXX",
        ".XXXX.",
    ]
    c.art(8, 3, one, {"X": ("M", 3), "Y": ("g", 3)})
    c.art(2, 5, one, {"X": ("m", None), "Y": ("g", None)})
    if soft:
        # gloves: add fingers
        for x in (2, 4, 6):
            c.put(x, 13, "m", 2)
        for x in (8, 10, 12):
            c.put(x, 11, "M", 3)
    c.put(3, 7, "m", 0)
    return c


def cloth_bolt():
    c = Cv()
    c.ell(5.0, 9.0, 3.2, 4.2, "m")
    c.rect(5, 5, 12, 12, "m", None)
    c.ell(12.0, 9.0, 3.0, 4.0, "m")
    c.ell(5.0, 9.0, 1.6, 2.4, "m", 3) if False else None
    for y in range(6, 12):
        c.put(5, y, "m", 3)
    c.put(5, 9, "k", 2)
    for x in range(6, 13):
        c.put(x, 6, "m", 0)
    return c


def feather():
    c = Cv()
    c.seg(3.0, 14.0, 12.5, 2.5, 1.8, "m", side_shade=True, taper_a=3.0)
    c.seg(2.5, 14.5, 12.0, 3.0, 0.4, "h", sh=3)
    return c


def egg():
    c = Cv()
    c.ell(8.0, 9.2, 4.2, 5.2, "m")
    c.put(6, 6, "white", 0)
    c.put(6, 7, "white", 0)
    c.put(5, 8, "m", 0)
    return c


def meat(cooked=False, bone=True):
    c = Cv()
    c.ell(8.5, 8.0, 5.6, 4.6, "m")
    c.ell(8.5, 8.0, 3.2, 2.4, "h")
    if bone:
        c.seg(3.0, 13.5, 5.0, 11.0, 0.9, "bone", sh=1)
        c.ell(2.6, 14.0, 1.2, 1.2, "bone")
    if cooked:
        for p in [(6, 6), (9, 7), (11, 9), (7, 10)]:
            c.put(*p, "m", 4)
    return c


def drumstick(cooked=False):
    c = Cv()
    c.ell(9.5, 6.5, 4.6, 4.4, "m")
    c.seg(6.0, 10.0, 3.5, 13.0, 1.0, "m", side_shade=True)
    c.seg(4.0, 12.5, 2.5, 14.0, 0.7, "bone", sh=1)
    c.ell(2.0, 14.3, 1.0, 1.0, "bone")
    c.put(8, 4, "m", 0)
    c.put(7, 5, "m", 0)
    if cooked:
        c.put(11, 7, "m", 4)
        c.put(9, 8, "m", 4)
    return c


def coins():
    c = Cv()
    for (cx, cy) in [(6.0, 11.0), (10.5, 11.5), (8.0, 7.5)]:
        c.ell(cx, cy, 3.4, 2.6, "m")
        c.ell(cx, cy, 1.8, 1.2, "m", 3) if False else None
    for (x, y) in [(7, 7), (5, 11), (10, 11)]:
        c.put(x, y, "m", 4)
        c.put(x + 1, y, "m", 3)
    c.put(6, 6, "white", 0)
    return c


def omelette():
    c = Cv()
    c.ell(8.0, 10.0, 7.0, 3.8, "dish")
    c.ell(8.0, 9.4, 5.0, 2.6, "m")
    for p in [(6, 9), (9, 8), (10, 10)]:
        c.put(*p, "h", 1)
    return c


def o_tailor():
    c = Cv(16, 16)
    c.art(0, 0, [
        "................",
        "................",
        "................",
        "................",
        ".aaaaaaaaaaaaaa.",
        ".bbbbbbbbbbbbbb.",
        ".bbbbbbbbbbbbbb.",
        ".cccccccccccccc.",
        ".dddddddddddddd.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".cc..........cc.",
        ".dd..........dd.",
        "................"], BASEKEY)
    # a folded cloth, a spool and shears on top
    c.rect(2, 2, 6, 4, "cloth", None)
    c.put(2, 2, "cloth", 0)
    c.rect(8, 1, 9, 4, "w", 1)
    c.rect(8, 2, 9, 3, "m", None)
    c.seg(11.0, 4.0, 14.0, 1.5, 0.45, "h", sh=1)
    c.seg(11.0, 1.5, 14.0, 4.0, 0.45, "h", sh=2)
    # a hide hanging off the front
    c.rect(4, 7, 8, 11, "l", None)
    c.put(5, 12, "l", 3)
    c.put(7, 12, "l", 3)
    return c


def bridge_tile(v):
    """Planks laid over water: the water tile shows only in the gaps."""
    img = Image.open(os.path.join(ROOT, "art", "tiles", "g_water_%d.png" % (v % 4))).convert("RGBA")
    cols = ["9a7048", "8a6040", "a47a50", "7e5838"]
    for i in range(4):
        base = ramp(cols[(i + v) % 4])
        y0 = i * 4
        for y in range(y0, y0 + 3):
            for x in range(16):
                s = 1 if y == y0 else (3 if y == y0 + 2 else 2)
                if (x + i * 5 + v) % 11 == 0 and y == y0 + 1:
                    s = 4
                img.putpixel((x, y), base[s] + (255,))
        # nails at both ends
        for x in (1, 14):
            img.putpixel((x, y0 + 1), (60, 44, 34, 255))
    return img

# ---------------------------------------------------------------- the item list (mirrors scripts/data.gd)

# [hide id, leather colour, cloth colour, trim]
LEATHERS = [("cowhide", "9a6a40", "3aa8c8", "d8c8a0"), ("snakeskin", "6a8a3a", "7aa038", "c8d870"),
            ("salamander_hide", "d0542a", "c8402a", "ffb050"), ("croc_hide", "4a8a7a", "2a8a6a", "c8e8d0"),
            ("basilisk_scale", "b89a40", "c89a28", "fff0a0"), ("hoarhide", "d8e4ee", "6a90e0", "8ad0ff"),
            ("drake_hide", "6a3ab0", "8038b8", "d0a0ff"), ("dragon_hide", "e8c060", "e0d4a8", "ff8a3a")]
CLOTH_TRIM = ["ffd860", "ffd860", "ffd860", "ffd860", "fff0a0", "e8f4ff", "ffd860", "ff9a3a"]
METALS = [("bronze", "c8894a"), ("iron", "70757c"), ("steel", "c8d4e0"), ("cobalt", "3f6fd8"),
          ("mithril", "8fe0e8"), ("adamant", "4fb06a"), ("orichalcum", "e8a040"), ("starmetal", "fff0b0")]
ORES = [("copper_ore", "e0874e"), ("tin_ore", "e4ecf4"), ("iron_ore", "b04a36"), ("cobalt_ore", "3f6fd8"),
        ("mithril_ore", "8fe0e8"), ("adamantite_ore", "4fb06a"), ("orichalcum_ore", "e8a040")]
GEMS = [("amber", "ffad3a"), ("jade", "47d98a"), ("ruby", "ff3a5a"), ("aquamarine", "5ae0ff"),
        ("topaz", "ffd54a"), ("opal", "eadcff"), ("voidstone", "8a4aff"), ("starshard", "fff6c8")]
FISH = [("fish_mossback", "6a8a3a", "c8d890", "fish"), ("fish_glowgill", "4ad0e0", "e0fff8", "fish"),
        ("fish_cinderfin", "e0582a", "ffc060", "fish"), ("fish_magma_eel", "8a2a1a", "ff8a2a", "eel"),
        ("fish_glass_perch", "8ac8e0", "e8f8ff", "fish"), ("fish_prism_koi", "e070c0", "fff0a0", "koi"),
        ("fish_brass_pike", "b8903a", "f0e0a0", "fish"), ("fish_gilded_ray", "ffcc4d", "fff4c0", "ray"),
        ("fish_frost_cod", "7a9ab8", "e0f0ff", "fish"), ("fish_aurora_trout", "60e0b0", "c0a0ff", "koi"),
        ("fish_void_angler", "4a2a6e", "c070ff", "angler"), ("fish_dusk_jelly", "a060e0", "ffd0ff", "jelly"),
        ("fish_star_guppy", "e8d890", "ffffff", "fish"), ("fish_comet_koi", "70a0ff", "fff0c0", "koi")]
BOW_KIND = ["sling", "bow", "bow", "xbow", "bow", "xbow", "bow", "bow"]


def base_pals(metal="b8c0c8", accent=None, h=None, **extra):
    p = pals_for(metal, accent=accent, h=h)
    p.update({"stone": P_STONE, "end": ramp("dcb47c"), "stem": ramp("eadfc4"), "leaf": P_GREEN, "ctr": ramp("ffd84a"),
              "paper": P_PAPER, "glass": P_GLASS, "fl": P_FLAME, "crust": ramp("d89a50"), "dish": ramp("e6e2da"),
              "bone": ramp("f0e6d0"), "rice": ramp("f4f0e6"), "spot": ramp("ff7a3a"), "cloth": P_CLOTH,
              "r": ramp("6a4a32"), "dk": ramp("6e4a2c")})
    p.update(extra)
    return p


def items():
    out = {}
    for t, (mid, mc) in enumerate(METALS, start=1):
        pm = base_pals(mc)
        out["pick_%d" % t] = (pickaxe(mc), pm)
        out["sword_%d" % t] = (sword(mc), pm)
        out["helm_%d" % t] = (helm(mc), pm)
        out["chest_%d" % t] = (chestplate(mc), pm)
        out["legs_%d" % t] = (platelegs(mc), pm)
        out["boots_%d" % t] = (boots(mc), pm)
        out["shield_%d" % t] = (shield(mc), base_pals(mc, h=ramp("5a5868")))
        kind = BOW_KIND[t - 1]
        limb = mix("9a6a40", mc, 0.55)
        if kind == "bow":
            out["ranged_%d" % t] = (bow(limb), base_pals(limb, accent=ramp(mc)))
        elif kind == "xbow":
            out["ranged_%d" % t] = (crossbow(mc), base_pals(mc))
        else:
            out["ranged_%d" % t] = (slingshot(mc), base_pals(mc))
        gc = GEMS[t - 1][1]
        out["staff_%d" % t] = (staff(gc, mc), base_pals(mc, accent=ramp(gc)))
        out[mid + "_bar"] = (bar(mc), base_pals(mc))
    for oid, oc in ORES:
        out[oid] = (ore(oc), base_pals(oc))
    out["coal"] = (ore(), base_pals("3a3842"))
    out["meteorite"] = (ore(), base_pals("fff0b0"))
    out["pick_0"] = (pickaxe("8a7a6a"), base_pals("8a7a6a"))
    out["sword_0"] = (maul("a0704a"), base_pals("7a5434"))
    for gid, gc in GEMS:
        out[gid] = (gem(gc), base_pals(gc))
        out[gid + "_charm"] = (charm(gc), base_pals(gc, h=ramp(gc)))
    for rid, col in [("rod_1", "a0704a"), ("rod_2", "b8c0c8"), ("rod_3", "ff6a2a"), ("rod_4", "ffcc4d"), ("rod_5", "fff0b0")]:
        out[rid] = (rod(col), base_pals(col))
    for tid, col in [("tome_1", "ff8a3a"), ("tome_2", "8fe06a"), ("tome_3", "8ae0ff"), ("tome_4", "fff0b0")]:
        out[tid] = (tome(col), base_pals(mix(col, "402030", 0.35), h=ramp(col)))
    for lid, col in [("lantern_1", "6fe0ff"), ("lantern_2", "ff8a40"), ("lantern_3", "ffd860"), ("lantern_4", "fff0c0")]:
        out[lid] = (lantern(col), base_pals(accent=ramp(col), h=ramp("4a4652")))
    # materials
    out["wood"] = (wood_log(), base_pals(accent=None))
    out["fiber"] = (fiber(), base_pals("b8c070", leather=None))
    out["stone"] = (stone(), base_pals("8a8078"))
    out["chitin"] = (chitin(), base_pals("c8a070"))
    out["spore_sac"] = (spore_sac(), base_pals("a8e060"))
    out["cinder_core"] = (cinder_core(), base_pals())
    out["shell_plate"] = (shell_plate(), base_pals("8ad8e8"))
    out["brass_cog"] = (cog(), base_pals("e0b040"))
    out["hoarhide"] = (hide(), base_pals("d8e4ee"))
    out["veil_silk"] = (spool(), base_pals("9a6ae0"))
    out["star_mote"] = (star("fff2a0"), base_pals("fff2a0"))
    # plants
    out["glowcap"] = (mushroom("6fe0ff"), base_pals("6fe0ff"))
    out["sporecap"] = (mushroom("c0e070", flat=True), base_pals("b8d060"))
    out["firebloom"] = (flower("ff6a40"), base_pals("ff5a3a"))
    out["lakereed"] = (reeds(), base_pals("60d0a0", wood=None))
    out["goldmoss"] = (moss(), base_pals("ffd860"))
    out["frostberry"] = (berries(), base_pals("90b8ff"))
    out["duskbloom"] = (flower("c070ff", bell=True), base_pals("b060f0"))
    out["starpetal"] = (flower("fff0c0", starry=True), base_pals("fff0a0", ctr=ramp("ff9a3a")))
    # meals
    out["glow_soup"] = (bowl("6fe0ff"), base_pals("6fe0ff"))
    out["spore_stew"] = (bowl("c0e070", "chunks"), base_pals("8aa040", h=ramp("c8a070")))
    out["ember_chili"] = (bowl("ff6a40", "chili"), base_pals("d8402a"))
    out["reed_salad"] = (bowl("60d0a0", "salad"), base_pals("6ac04a"))
    out["gold_broth"] = (bowl("ffd860"), base_pals("ffc84a"))
    out["fish_chowder"] = (bowl("e8f0f0", "chunks"), base_pals("ece4d0", h=ramp("f09070")))
    out["frost_tart"] = (pie("90b8ff"), base_pals("80a8ff"))
    out["dusk_pie"] = (pie("c070ff"), base_pals("a050e0"))
    out["star_feast"] = (plate("fff0c0", "feast"), base_pals("c87838"))
    out["fish_skewer"] = (skewer("c8a060"), base_pals("e08a4a"))
    out["fish_spiced_eel"] = (plate("e0582a", "eel"), base_pals("d0482a"))
    out["fish_frost_sushi"] = (sushi("e0f0ff"), base_pals("ff9a80"))
    out["fish_star_platter"] = (plate("fff0c0", "fish"), base_pals("e8b060"))
    for fid, body, belly, kind in FISH:
        out[fid] = (fish_icon(body, belly, kind), base_pals(body, h=ramp(belly)))
    # tonics and throwables
    for pid, col in [("tonic_1", "6fe0ff"), ("tonic_2", "a8e060"), ("tonic_3", "ff7a30"), ("tonic_4", "fff2a0")]:
        out[pid] = (potion(col), base_pals(col))
    out["bomb"] = (bomb(), base_pals(h=ramp("6a6878")))
    out["blast_charge"] = (blast_charge(), base_pals("d83a2a", h=ramp("e8d8b0")))
    out["fire_flask"] = (fire_flask(), base_pals("ff9a2a"))
    out["return_rune"] = (rune(), base_pals())
    # boss uniques
    out["rootbreaker"] = (maul("8a5a3a"), base_pals("8a8478"))
    out["bloombow"] = (bow("8ac060"), base_pals("6aa848", accent=ramp("ff80b0")))
    out["kilncrown"] = (crown("ff6a30"), base_pals("ffb040", accent=ramp("ff6a30")))
    out["mirroredge"] = (sword("8ae0ff"), base_pals("8ae0ff"))
    out["aegis"] = (chestplate("e0b040"), base_pals("e0b040", accent=ramp("ff6a40")))
    out["hoarfang_fang"] = (sword("e8f4ff"), base_pals("e8f4ff", accent=ramp("7fd0ff")))
    out["veilpiercer"] = (crossbow("8a4aff"), base_pals("8a4aff"))
    out["wall_wood"] = (block("wood"), base_pals())
    out["wall_brick"] = (block("stone"), base_pals())
    # 1.9: gauntlets, leather (ranged) and cloth (magic) armour
    for t, (mid, mc) in enumerate(METALS, start=1):
        out["hands_%d" % t] = (gauntlets(mc), base_pals(mc))
    for t in range(1, 9):
        hid, lc, cc, trim = LEATHERS[t - 1]
        lp = base_pals(lc, accent=ramp(trim))
        out["hide_helm_%d" % t] = (coif(), lp)
        out["hide_chest_%d" % t] = (leather_body(), lp)
        out["hide_legs_%d" % t] = (chaps(), lp)
        out["hide_boots_%d" % t] = (soft_boots(), lp)
        out["hide_hands_%d" % t] = (vambraces(), lp)
        if hid != "hoarhide":
            out[hid] = (hide(), base_pals(lc))
        cp = base_pals(cc, accent=ramp(CLOTH_TRIM[t - 1]))
        out["robe_helm_%d" % t] = (hood(), cp)
        out["robe_chest_%d" % t] = (robe_top(), cp)
        out["robe_legs_%d" % t] = (robe_skirt(), cp)
        out["robe_boots_%d" % t] = (soft_boots(), cp)
        out["robe_hands_%d" % t] = (vambraces(True), cp)
    out["cloth"] = (cloth_bolt(), base_pals("d8d0b8"))
    out["feather"] = (feather(), base_pals("f0ece0", h=ramp("b0a890")))
    out["egg"] = (egg(), base_pals("f4e8c8"))
    out["raw_beef"] = (meat(), base_pals("c84a4a", h=ramp("f0a0a0")))
    out["steak"] = (meat(True), base_pals("8a4a2a", h=ramp("c07a50")))
    out["raw_chicken"] = (drumstick(), base_pals("f0b0a0"))
    out["roast_hen"] = (drumstick(True), base_pals("c8803a"))
    out["omelette"] = (omelette(), base_pals("f0d060", h=ramp("8ac060")))
    out["coin"] = (coins(), base_pals("ffcc4d"))
    return out


def sheet(imgs, path, S=5, cols=16, cell=None):
    names = sorted(imgs)
    cell = cell or max(max(i.size) for i in imgs.values()) + 2
    rows = (len(names) + cols - 1) // cols
    sh = Image.new("RGBA", (cols * cell * S, rows * cell * S), (44, 40, 52, 255))
    for n, name in enumerate(names):
        im = imgs[name]
        im = im.resize((im.width * S, im.height * S), Image.NEAREST)
        x = (n % cols) * cell * S + (cell * S - im.width) // 2
        y = (n // cols) * cell * S + (cell * S - im.height) // 2
        sh.paste(im, (x, y), im)
    sh.save(path)


def make_icon():
    """Launcher icon: a pickaxe over a warm ember glow. Android rounds the corners
    of the adaptive layers itself; the legacy icon gets rounded corners here."""
    N = 48
    bg = Image.new("RGBA", (N, N))
    bands = [(9.0, (150, 62, 40)), (13.0, (104, 40, 40)), (18.0, (66, 26, 38)), (99.0, (38, 18, 32))]
    for y in range(N):
        for x in range(N):
            d = math.hypot(x + 0.5 - 24.0, y + 0.5 - 24.0)
            col = next(cl for r, cl in bands if d <= r)
            bg.putpixel((x, y), col + (255,))
    for (x, y, col) in [(15, 13, (255, 214, 120)), (33, 11, (255, 190, 90)), (36, 18, (255, 230, 150)), (12, 31, (255, 170, 80)), (34, 34, (255, 200, 110))]:
        bg.putpixel((x, y), col + (255,))
    # a flame behind the pick
    fl = Cv(20, 22)
    rows = [
        "........3...........",
        ".......33...........",
        ".......323......3...",
        "......3223.....33...",
        "......32123...323...",
        ".....3211123.3223...",
        ".....32111123221 3..",
        "....321100112211 3..",
        "...32110000111123...",
        "...321000000011123..",
        "..3210000000001123..",
        "..3210000000000123..",
        "..3210000000000123..",
        "..3211000000001123..",
        "...321100000011233..",
        "...332110000112233..",
        "....3322111122233...",
        ".....33322222333....",
        ".......3333333......"]
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch not in ". ":
                fl.put(i, j + 2, "fl", int(ch))
    flame = fl.render({"fl": P_FLAME})
    k = 1.4
    pc = pickaxe("e6ecf4", k=k, n=23)
    pick = pc.render(base_pals("e6ecf4"))
    fg = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    fg.paste(flame, (14, 10), flame)
    fg.paste(pick, (13, 13), pick)
    out = os.path.join(ROOT, "art", "icon")
    os.makedirs(out, exist_ok=True)
    # The background is a rounded tile inside the part every launcher shows (the middle
    # 72 of 108 units), with clear corners. Round, squircle and teardrop masks cut
    # inside it as usual, and a launcher with a square mask still shows round corners.
    bg432 = bg.resize((432, 432), Image.NEAREST)
    tile = Image.new("L", (432, 432), 0)
    for y in range(432):
        for x in range(432):
            u = abs((x + 0.5 - 216) / 144.0)
            v = abs((y + 0.5 - 216) / 144.0)
            if u ** 3.2 + v ** 3.2 <= 1.0:
                tile.putpixel((x, y), 255)
    rounded = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    rounded.paste(bg432, (0, 0), tile)
    rounded.save(os.path.join(out, "bg_432.png"))
    fg.resize((432, 432), Image.NEAREST).save(os.path.join(out, "fg_432.png"))
    full = bg.copy()
    full.alpha_composite(fg)
    # legacy icon: crop to the middle like a launcher would, round the corners
    crop = full.crop((6, 6, 42, 42)).resize((180, 180), Image.NEAREST)
    leg = Image.new("RGBA", (192, 192), (0, 0, 0, 0))
    mask = Image.new("L", (192, 192), 0)
    # a squircle like most launchers use, so it never shows square corners
    for y in range(192):
        for x in range(192):
            u = abs((x + 0.5) / 96.0 - 1.0)
            v = abs((y + 0.5) / 96.0 - 1.0)
            if u ** 3.2 + v ** 3.2 <= 1.0:
                mask.putpixel((x, y), 255)
    big = crop.resize((192, 192), Image.NEAREST)
    leg.paste(big, (0, 0), mask)
    leg.save(os.path.join(out, "icon_192.png"))
    leg.save(os.path.join(ROOT, "icon.png"))


def main():
    if "--icon" in sys.argv:
        make_icon()
    imgs = {k: c.render(p) for k, (c, p) in items().items()}
    objs = {k: c.render(p) for k, (c, p) in objects().items()}
    if "--sheet" in sys.argv or "--only-sheet" in sys.argv:
        sheet(imgs, os.path.join(ROOT, "build", "art_sheet.png"))
        sheet(objs, os.path.join(ROOT, "build", "obj_sheet.png"), S=4, cols=8)
    if "--only-sheet" in sys.argv:
        return
    for k, im in imgs.items():
        im.save(os.path.join(ROOT, "art", "items", k + ".png"))
    objs.update(hearth_parts())
    for k, im in objs.items():
        im.save(os.path.join(ROOT, "art", "obj", k + ".png"))
    for v in range(4):
        bridge_tile(v).save(os.path.join(ROOT, "art", "tiles", "g_bridge_%d.png" % v))
    imgs_b = bridge_tile(0)
    imgs_b.save(os.path.join(ROOT, "art", "items", "bridge.png"))
    print("items:", len(imgs), "objects:", len(objs))


if __name__ == "__main__" and "--try" not in sys.argv:
    main()
