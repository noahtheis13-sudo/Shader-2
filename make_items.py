#!/usr/bin/env python3
"""Vibe Texturepack - HD Item-Texturen (256x256) + _n/_s Maps.

Jedes Item wird aufrecht auf einem 128x128-Canvas gezeichnet, dann 45° gedreht
(Vanilla-Item-Diagonale) und auf 256x256 hochskaliert.
Item-Modelle sind nicht noetig: Vanilla-Item-Modelle referenzieren ohnehin
`item/<name>`, d.h. reine Textur-Ueberschreibung genuegt.
"""
import math, os, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
ITEM = os.path.join(ROOT, "assets", "minecraft", "textures", "item")
os.makedirs(ITEM, exist_ok=True)

RES = 128
OUT = 256

def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)

def clamp(v):
    return max(0, min(255, int(round(v))))

def shade(c, f, a=None):
    return (clamp(c[0] * f), clamp(c[1] * f), clamp(c[2] * f), clamp(c[3] * f) if a is None else clamp(a))

# ---------------- canvas ----------------
def canvas():
    return [[(0, 0, 0, 0)] * RES for _ in range(RES)]

def px(img, x, y, c):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < RES and 0 <= y < RES:
        img[y][x] = c

def rect(img, x0, y0, x1, y1, c):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            px(img, x, y, c)

def line(img, x0, y0, x1, y1, w, c):
    d = math.hypot(x1 - x0, y1 - y0)
    steps = max(1, int(d * 2))
    r = w / 2.0
    for i in range(steps + 1):
        t = i / steps
        cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        for dy in range(int(-r), int(r) + 1):
            for dx in range(int(-r), int(r) + 1):
                if dx * dx + dy * dy <= r * r + 0.5:
                    px(img, cx + dx, cy + dy, c)

def ellipse(img, cx, cy, rx, ry, c):
    for y in range(int(cy - ry), int(cy + ry) + 1):
        for x in range(int(cx - rx), int(cx + rx) + 1):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                px(img, x, y, c)

def poly(img, pts, c):
    ys = [p[1] for p in pts]
    for y in range(int(min(ys)), int(max(ys)) + 1):
        xs = []
        for i in range(len(pts)):
            x0, y0 = pts[i]
            x1, y1 = pts[(i + 1) % len(pts)]
            if (y0 <= y < y1) or (y1 <= y < y0):
                xs.append(x0 + (y - y0) / (y1 - y0) * (x1 - x0))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            for x in range(int(xs[i]), int(xs[i + 1]) + 1):
                px(img, x, y, c)

def rotate(img, deg):
    rad = math.radians(deg)
    ca, sa = math.cos(rad), math.sin(rad)
    c = RES / 2.0
    out = canvas()
    for y in range(RES):
        for x in range(RES):
            dx, dy = x - c, y - c
            sx = c + dx * ca + dy * sa
            sy = c - dx * sa + dy * ca
            x0, y0 = int(sx), int(sy)
            fx, fy = sx - x0, sy - y0
            if 0 <= x0 < RES - 1 and 0 <= y0 < RES - 1:
                p00, p10 = img[y0][x0], img[y0][x0 + 1]
                p01, p11 = img[y0 + 1][x0], img[y0 + 1][x0 + 1]
                out[y][x] = tuple(clamp(p00[i] * (1 - fx) * (1 - fy) + p10[i] * fx * (1 - fy) +
                                       p01[i] * (1 - fx) * fy + p11[i] * fx * fy) for i in range(4))
    return out

def upscale(img):
    rows = []
    for y in range(OUT):
        ly = y / 2.0; y0 = int(ly); fy = ly - y0; y1 = min(y0 + 1, RES - 1)
        row = []
        for x in range(OUT):
            lx = x / 2.0; x0 = int(lx); fx = lx - x0; x1 = min(x0 + 1, RES - 1)
            p00, p10, p01, p11 = img[y0][x0], img[y0][x1], img[y1][x0], img[y1][x1]
            row.append(tuple(clamp(p00[i] * (1 - fx) * (1 - fy) + p10[i] * fx * (1 - fy) +
                                   p01[i] * (1 - fx) * fy + p11[i] * fx * fy) for i in range(4)))
        rows.append(row)
    return rows

def normal_from_alpha(rows):
    h = [[p[3] / 255.0 for p in row] for row in rows]
    w, H = OUT, OUT
    out = []
    for y in range(H):
        row = []
        for x in range(w):
            x0, x1 = (x - 1) % w, (x + 1) % w
            y0, y1 = (y - 1) % H, (y + 1) % H
            dx = (h[y][x1] - h[y][x0]) * 2.0
            dy = (h[y1][x] - h[y0][x]) * 2.0
            nx, ny, nz = -dx, -dy, 1.0
            l = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
            row.append((clamp(nx / l * 0.5 + 0.5), clamp(ny / l * 0.5 + 0.5), clamp(nz / l * 0.5 + 0.5), 255))
        out.append(row)
    return out

def spec_rows(base):
    return [[(base, base, base, 255)] * OUT for _ in range(OUT)]

# ---------------- item recipes (upright, centered ~ (64,64)) ----------------
HANDLE = (122, 82, 48, 255)
TIER = {
    "wooden": (156, 119, 72, 255), "stone": (138, 138, 138, 255), "iron": (216, 216, 216, 255),
    "golden": (245, 215, 110, 255), "diamond": (110, 232, 224, 255), "netherite": (90, 79, 87, 255),
}

def r_sword(m):
    def fn(img):
        poly(img, [(64, 10), (72, 26), (72, 78), (56, 78)], m)            # blade
        poly(img, [(64, 10), (72, 26), (64, 30)], shade(m, 1.3))          # tip highlight
        line(img, 64, 22, 64, 74, 3, shade(m, 1.25))                     # ridge
        rect(img, 46, 78, 82, 86, shade(m, 0.7))                          # guard
        rect(img, 58, 86, 70, 112, HANDLE)                                 # grip
        ellipse(img, 64, 114, 7, 6, shade(HANDLE, 0.7))                     # pommel
    return fn

def r_pickaxe(m):
    def fn(img):
        rect(img, 60, 34, 68, 114, HANDLE)
        poly(img, [(20, 34), (40, 26), (88, 26), (108, 34), (100, 44), (28, 44)], m)
        line(img, 24, 33, 104, 33, 3, shade(m, 1.25))
    return fn

def r_axe(m):
    def fn(img):
        rect(img, 60, 40, 68, 114, HANDLE)
        poly(img, [(68, 30), (104, 40), (104, 78), (68, 88)], m)
        line(img, 70, 38, 100, 46, 3, shade(m, 1.25))
    return fn

def r_shovel(m):
    def fn(img):
        rect(img, 60, 24, 68, 92, HANDLE)
        ellipse(img, 64, 102, 17, 20, m)
        line(img, 64, 84, 64, 118, 3, shade(m, 0.75))
    return fn

def r_hoe(m):
    def fn(img):
        rect(img, 60, 24, 68, 108, HANDLE)
        poly(img, [(36, 100), (92, 100), (92, 112), (36, 112)], m)
        rect(img, 36, 100, 48, 116, m)
        rect(img, 80, 100, 92, 116, m)
    return fn

def r_gem(c):
    def fn(img):
        poly(img, [(64, 16), (96, 52), (64, 112), (32, 52)], c)
        poly(img, [(64, 16), (96, 52), (64, 52)], shade(c, 1.35))   # top facet
        poly(img, [(32, 52), (64, 52), (64, 112)], shade(c, 0.7))
        line(img, 64, 16, 64, 112, 2, shade(c, 1.15))
        line(img, 32, 52, 96, 52, 2, shade(c, 1.15))
    return fn

def r_ingot(c):
    def fn(img):
        poly(img, [(34, 84), (94, 84), (86, 52), (42, 52)], c)
        line(img, 42, 52, 86, 52, 4, shade(c, 1.35))
        line(img, 34, 84, 94, 84, 3, shade(c, 0.7))
    return fn

def r_lump(c, r=26):
    def fn(img):
        poly(img, [(64 - r, 70), (64 - r * 0.4, 44), (64 + r * 0.5, 40), (64 + r, 66), (64 + r * 0.3, 92), (64 - r * 0.5, 94)], c)
        ellipse(img, 54, 56, 6, 5, shade(c, 1.3))
    return fn

def r_ball(c, r=34, a=255):
    def fn(img):
        ellipse(img, 64, 68, r, r, (c[0], c[1], c[2], a))
        ellipse(img, 54, 56, 9, 7, shade(c, 1.4, a))
    return fn

def r_apple(c, leaf=True):
    def fn(img):
        ellipse(img, 64, 74, 30, 28, c)
        ellipse(img, 54, 62, 10, 8, shade(c, 1.3))
        line(img, 64, 46, 68, 34, 4, (90, 60, 30, 255))
        if leaf:
            ellipse(img, 74, 36, 9, 5, (90, 160, 60, 255))
    return fn

def r_stick(img):
    line(img, 60, 24, 68, 104, 6, HANDLE)

def r_string(img):
    line(img, 52, 30, 76, 46, 4, (225, 225, 220, 255))
    line(img, 76, 46, 50, 66, 4, (210, 210, 205, 255))
    line(img, 50, 66, 74, 86, 4, (225, 225, 220, 255))
    line(img, 74, 86, 58, 100, 4, (210, 210, 205, 255))

def r_feather(img):
    ellipse(img, 64, 66, 14, 42, (235, 235, 240, 255))
    line(img, 64, 24, 64, 106, 3, (200, 200, 210, 255))

def r_leather(img):
    poly(img, [(36, 36), (92, 36), (92, 92), (36, 92)], (140, 100, 65, 255))
    poly(img, [(40, 40), (88, 40), (88, 88), (40, 88)], (155, 115, 78, 255))

def r_bone(img):
    line(img, 64, 34, 64, 94, 10, (235, 232, 220, 255))
    ellipse(img, 58, 32, 8, 7, (235, 232, 220, 255))
    ellipse(img, 70, 32, 8, 7, (235, 232, 220, 255))
    ellipse(img, 58, 96, 8, 7, (235, 232, 220, 255))
    ellipse(img, 70, 96, 8, 7, (235, 232, 220, 255))

def r_arrow(img):
    line(img, 64, 30, 64, 100, 4, (150, 120, 80, 255))
    poly(img, [(64, 14), (56, 32), (72, 32)], (220, 220, 225, 255))
    poly(img, [(64, 88), (52, 104), (64, 96)], (225, 225, 230, 255))
    poly(img, [(64, 88), (76, 104), (64, 96)], (225, 225, 230, 255))

def r_bow(img):
    for i in range(200):  # arc
        a = math.radians(115 + i / 200.0 * 130)
        x, y = 64 + 52 * math.cos(a), 64 + 52 * math.sin(a)
        px(img, x, y, (150, 110, 60, 255))
        px(img, x + 2, y, (150, 110, 60, 255))
    line(img, 64 + 52 * math.cos(math.radians(115)), 64 + 52 * math.sin(math.radians(115)),
         64 + 52 * math.cos(math.radians(245)), 64 + 52 * math.sin(math.radians(245)), 2, (230, 230, 225, 255))

def r_bucket(fill=None):
    def fn(img):
        poly(img, [(38, 36), (90, 36), (84, 96), (44, 96)], (170, 170, 175, 255))
        line(img, 40, 34, 88, 34, 3, (120, 120, 125, 255))
        for i in range(60):
            a = math.radians(180 + i / 60.0 * 180)
            px(img, 64 + 26 * math.cos(a), 36 + 10 * math.sin(a), (120, 120, 125, 255))
        if fill:
            ellipse(img, 64, 42, 24, 6, fill)
    return fn

def r_rod(img):
    rect(img, 60, 20, 68, 108, (240, 170, 60, 255))
    for y in range(30, 105, 12):
        rect(img, 60, y, 68, y + 3, (200, 130, 40, 255))
    line(img, 64, 22, 64, 106, 3, (255, 210, 120, 255))

def r_bread(img):
    ellipse(img, 64, 68, 36, 24, (205, 160, 90, 255))
    line(img, 48, 56, 52, 76, 3, (170, 125, 65, 255))
    line(img, 62, 52, 66, 80, 3, (170, 125, 65, 255))
    line(img, 76, 56, 80, 76, 3, (170, 125, 65, 255))

def r_steak(img):
    ellipse(img, 64, 70, 34, 24, (150, 80, 60, 255))
    line(img, 40, 62, 88, 62, 3, (110, 55, 42, 255))
    line(img, 40, 74, 88, 74, 3, (110, 55, 42, 255))
    ellipse(img, 64, 70, 20, 13, (170, 95, 72, 255))

def r_carrot(img):
    poly(img, [(64, 100), (50, 52), (78, 52)], (230, 130, 40, 255))
    line(img, 58, 50, 54, 30, 5, (80, 160, 60, 255))
    line(img, 64, 50, 64, 26, 5, (80, 160, 60, 255))
    line(img, 70, 50, 76, 32, 5, (80, 160, 60, 255))

def r_cookie(img):
    ellipse(img, 64, 68, 30, 28, (190, 140, 75, 255))
    for (x, y) in [(52, 56), (72, 52), (80, 70), (58, 78), (68, 86), (46, 68)]:
        ellipse(img, x, y, 4, 4, (90, 60, 35, 255))

def r_melon(img):
    poly(img, [(30, 80), (98, 80), (64, 40)], (200, 60, 55, 255))
    poly(img, [(38, 80), (90, 80), (64, 48)], (230, 85, 75, 255))
    line(img, 30, 80, 98, 80, 5, (90, 170, 70, 255))

def r_wheat(img):
    for dx in (-18, -9, 0, 9, 18):
        line(img, 64 + dx * 0.3, 100, 64 + dx, 34, 5, (225, 195, 90, 255))
    ellipse(img, 64, 30, 8, 12, (235, 205, 100, 255))

def r_egg(img):
    ellipse(img, 64, 70, 20, 26, (245, 242, 230, 255))
    ellipse(img, 58, 60, 6, 8, (255, 255, 250, 255))

def r_eye(img):
    ellipse(img, 64, 68, 26, 24, (60, 200, 120, 255))
    ellipse(img, 64, 68, 14, 12, (240, 245, 240, 255))
    ellipse(img, 64, 68, 7, 6, (40, 160, 90, 255))

def r_firecharge(img):
    ellipse(img, 64, 68, 26, 24, (40, 32, 30, 255))
    ellipse(img, 64, 68, 14, 12, (255, 140, 40, 255))
    ellipse(img, 60, 62, 5, 4, (255, 210, 120, 255))

def r_snowball(img):
    ellipse(img, 64, 68, 26, 24, (250, 252, 255, 255))
    ellipse(img, 56, 58, 8, 6, (255, 255, 255, 255))

def r_helmet(m):
    def fn(img):
        poly(img, [(30, 70), (30, 44), (44, 28), (84, 28), (98, 44), (98, 70)], m)
        rect(img, 30, 70, 98, 78, shade(m, 0.7))
        rect(img, 52, 44, 76, 70, (25, 22, 28, 255))   # face opening
    return fn

def r_chestplate(m):
    def fn(img):
        poly(img, [(34, 26), (94, 26), (102, 40), (94, 44), (94, 100), (34, 100), (34, 44), (26, 40)], m)
        rect(img, 40, 30, 52, 44, shade(m, 1.1))
        line(img, 64, 26, 64, 100, 3, shade(m, 0.6))
    return fn

def r_leggings(m):
    def fn(img):
        rect(img, 36, 30, 92, 52, shade(m, 0.9))
        rect(img, 38, 52, 60, 104, m)
        rect(img, 68, 52, 90, 104, m)
        rect(img, 38, 52, 60, 60, shade(m, 0.75))
        rect(img, 68, 52, 90, 60, shade(m, 0.75))
    return fn

def r_boots(m):
    def fn(img):
        poly(img, [(38, 30), (60, 30), (60, 78), (78, 78), (78, 96), (38, 96)], m)
        poly(img, [(68, 30), (90, 30), (90, 96), (108, 96), (108, 78), (90, 78)], m)
        rect(img, 38, 88, 78, 96, shade(m, 0.65))
        rect(img, 90, 88, 108, 96, shade(m, 0.65))
    return fn

# ---------------- item table ----------------
ITEMS = {}   # name -> (fn, spec)
for tier, col in TIER.items():
    ITEMS[f"{tier}_sword"] = (r_sword(col), 90 if tier in ("diamond", "netherite", "golden") else 40)
    ITEMS[f"{tier}_pickaxe"] = (r_pickaxe(col), 90 if tier in ("diamond", "netherite", "golden") else 40)
    ITEMS[f"{tier}_axe"] = (r_axe(col), 90 if tier in ("diamond", "netherite", "golden") else 40)
    ITEMS[f"{tier}_shovel"] = (r_shovel(col), 90 if tier in ("diamond", "netherite", "golden") else 40)
    ITEMS[f"{tier}_hoe"] = (r_hoe(col), 90 if tier in ("diamond", "netherite", "golden") else 40)
    ITEMS[f"{tier}_helmet"] = (r_helmet(col), 70 if tier in ("diamond", "netherite", "iron") else 30)
    ITEMS[f"{tier}_chestplate"] = (r_chestplate(col), 70 if tier in ("diamond", "netherite", "iron") else 30)
    ITEMS[f"{tier}_leggings"] = (r_leggings(col), 70 if tier in ("diamond", "netherite", "iron") else 30)
    ITEMS[f"{tier}_boots"] = (r_boots(col), 70 if tier in ("diamond", "netherite", "iron") else 30)

ITEMS.update({
    "coal": (r_lump((35, 33, 38, 255), 24), 10),
    "charcoal": (r_lump((25, 23, 28, 255), 24), 10),
    "diamond": (r_gem((110, 235, 228, 255)), 120),
    "emerald": (r_gem((60, 220, 120, 255)), 110),
    "lapis_lazuli": (r_lump((40, 80, 200, 255), 22), 40),
    "quartz": (r_lump((240, 238, 230, 255), 20), 30),
    "amethyst_shard": (r_gem((165, 110, 215, 255)), 90),
    "iron_ingot": (r_ingot((222, 222, 224, 255)), 90),
    "gold_ingot": (r_ingot((250, 222, 100, 255)), 100),
    "copper_ingot": (r_ingot((198, 122, 82, 255)), 90),
    "netherite_ingot": (r_ingot((92, 80, 90, 255)), 100),
    "redstone": (r_lump((220, 40, 40, 255), 18), 60),
    "prismarine_shard": (r_lump((90, 200, 200, 255), 20), 60),
    "prismarine_crystals": (r_gem((120, 215, 210, 255)), 80),
    "stick": (r_stick, 10),
    "string": (r_string, 10),
    "feather": (r_feather, 10),
    "leather": (r_leather, 10),
    "bone": (r_bone, 10),
    "slime_ball": (r_ball((120, 215, 110, 255), 30, 220), 60),
    "ender_pearl": (r_ball((90, 200, 190, 255), 30), 90),
    "blaze_rod": (r_rod, 80),
    "blaze_powder": (r_ball((250, 180, 60, 255), 22), 20),
    "ghast_tear": (r_ball((245, 250, 255, 255), 24), 40),
    "gunpowder": (r_lump((110, 110, 115, 255), 20), 10),
    "spider_eye": (r_ball((60, 25, 25, 255), 24), 10),
    "rotten_flesh": (r_lump((170, 120, 100, 255), 24), 10),
    "apple": (r_apple((210, 40, 40, 255)), 20),
    "golden_apple": (r_apple((250, 210, 70, 255)), 90),
    "carrot": (r_carrot, 10),
    "bread": (r_bread, 10),
    "cookie": (r_cookie, 10),
    "melon_slice": (r_melon, 10),
    "wheat": (r_wheat, 10),
    "egg": (r_egg, 30),
    "cooked_beef": (r_steak, 10),
    "cooked_porkchop": (r_steak, 10),
    "baked_potato": (r_lump((210, 170, 110, 255), 24), 10),
    "arrow": (r_arrow, 30),
    "bow": (r_bow, 30),
    "bucket": (r_bucket(), 60),
    "water_bucket": (r_bucket((70, 130, 230, 255)), 60),
    "lava_bucket": (r_bucket((240, 110, 30, 255)), 60),
    "snowball": (r_snowball, 20),
    "fire_charge": (r_firecharge, 60),
    "ender_eye": (r_eye, 70),
})

# ---------------- expansion 2: more items ----------------
def r_bottle(liquid):
    def fn(img):
        rect(img, 58, 26, 70, 48, (205, 225, 238, 190))          # neck glass
        ellipse(img, 64, 76, 23, 25, (205, 225, 238, 190))        # body glass
        rect(img, 60, 22, 68, 30, (150, 105, 60, 255))           # cork
        # liquid lower 2/3 of body
        for y in range(64, 100):
            for x in range(42, 87):
                if ((x - 64) / 23.0) ** 2 + ((y - 76) / 25.0) ** 2 <= 1.0:
                    px(img, x, y, liquid)
        ellipse(img, 64, 64, 20, 5, shade(liquid, 1.3))           # meniscus
        line(img, 56, 44, 56, 92, 3, (255, 255, 255, 120))        # glass highlight
    return fn

def r_shears(img):
    line(img, 38, 102, 88, 34, 7, (200, 205, 212, 255))
    line(img, 90, 102, 40, 34, 7, (200, 205, 212, 255))
    for cx, cy in ((40, 106), (88, 106)):
        for i in range(64):
            a = i / 64.0 * 2 * math.pi
            px(img, cx + 9 * math.cos(a), cy + 9 * math.sin(a), (150, 60, 50, 255))
            px(img, cx + 7 * math.cos(a), cy + 7 * math.sin(a), (150, 60, 50, 255))

def r_flint_steel(img):
    line(img, 34, 100, 66, 60, 11, (70, 70, 78, 255))           # flint
    line(img, 48, 108, 96, 44, 9, (190, 195, 205, 255))          # steel
    ellipse(img, 40, 92, 5, 4, (30, 30, 34, 255))

def r_fishing_rod(img):
    line(img, 30, 108, 102, 18, 5, (130, 95, 55, 255))
    ellipse(img, 36, 98, 7, 7, (170, 170, 175, 255))
    line(img, 102, 18, 102, 92, 2, (225, 225, 220, 255))         # line
    poly(img, [(102, 92), (97, 102), (107, 102)], (200, 200, 205, 255))  # hook

def r_rod_with_tip(tip_fn):
    def fn(img):
        line(img, 34, 106, 96, 24, 5, HANDLE)
        tip_fn(img)
    return fn

def r_carrot_tip(img):
    poly(img, [(96, 24), (86, 6), (106, 8)], (235, 135, 45, 255))
    line(img, 96, 6, 94, 0, 4, (85, 165, 65, 255))

def r_warped_tip(img):
    ellipse(img, 97, 10, 8, 7, (45, 160, 165, 255))

def r_shield(img):
    poly(img, [(38, 26), (90, 26), (90, 66), (64, 102), (38, 66)], (150, 110, 70, 255))
    poly(img, [(44, 32), (84, 32), (84, 64), (64, 92), (44, 64)], (165, 125, 82, 255))
    rect(img, 60, 40, 68, 70, (120, 160, 200, 255))
    line(img, 64, 40, 64, 70, 3, (90, 120, 160, 255))

def r_crossbow(img):
    line(img, 26, 64, 102, 64, 7, (120, 85, 50, 255))           # stock
    for i in range(120):
        a = math.radians(200 + i / 120.0 * 140)
        px(img, 96 + 34 * math.cos(a), 64 + 34 * math.sin(a), (150, 110, 60, 255))
        px(img, 96 + 32 * math.cos(a), 64 + 32 * math.sin(a), (150, 110, 60, 255))
    line(img, 96 + 34 * math.cos(math.radians(200)), 64 + 34 * math.sin(math.radians(200)),
         96 + 34 * math.cos(math.radians(340)), 64 + 34 * math.sin(math.radians(340)), 2, (230, 230, 225, 255))
    line(img, 64, 64, 64, 100, 3, (210, 210, 205, 255))           # bolt

def r_spyglass(img):
    rect(img, 50, 38, 78, 92, (198, 168, 92, 255))
    rect(img, 50, 38, 78, 46, (160, 132, 70, 255))
    rect(img, 50, 84, 78, 92, (160, 132, 70, 255))
    ellipse(img, 64, 40, 13, 5, (150, 210, 235, 255))

def r_clock(compass=False):
    def fn(img):
        ellipse(img, 64, 64, 36, 36, (185, 152, 92, 255))
        ellipse(img, 64, 64, 31, 31, (238, 232, 214, 255))
        if compass:
            poly(img, [(64, 38), (70, 68), (64, 62), (58, 68)], (220, 60, 50, 255))
            poly(img, [(64, 90), (70, 60), (64, 66), (58, 60)], (240, 240, 245, 255))
        else:
            line(img, 64, 64, 64, 42, 4, (60, 55, 50, 255))
            line(img, 64, 64, 80, 70, 4, (60, 55, 50, 255))
            ellipse(img, 64, 64, 3, 3, (60, 55, 50, 255))
    return fn

def r_map(img):
    rect(img, 34, 28, 94, 100, (232, 222, 192, 255))
    rect(img, 38, 32, 90, 96, (218, 205, 170, 255))
    line(img, 38, 60, 90, 60, 2, (180, 160, 120, 255))
    line(img, 60, 32, 60, 96, 2, (180, 160, 120, 255))
    poly(img, [(70, 44), (76, 52), (64, 52)], (200, 80, 60, 255))

def r_disc(label_c):
    def fn(img):
        ellipse(img, 64, 64, 38, 38, (28, 28, 34, 255))
        ellipse(img, 64, 64, 30, 30, (44, 44, 52, 255))
        ellipse(img, 64, 64, 13, 13, label_c)
        ellipse(img, 64, 64, 4, 4, (238, 238, 242, 255))
        line(img, 40, 40, 52, 30, 2, (90, 90, 100, 255))
    return fn

def r_totem(img):
    rect(img, 52, 40, 76, 88, (212, 172, 82, 255))
    ellipse(img, 64, 32, 13, 12, (222, 186, 96, 255))
    rect(img, 56, 28, 60, 36, (60, 45, 40, 255))
    rect(img, 68, 28, 72, 36, (60, 45, 40, 255))
    rect(img, 52, 88, 76, 98, (180, 140, 65, 255))

def r_trident(img):
    line(img, 64, 30, 64, 110, 6, (150, 160, 170, 255))
    poly(img, [(64, 16), (58, 34), (70, 34)], (190, 200, 210, 255))
    line(img, 64, 34, 44, 50, 5, (150, 160, 170, 255))
    line(img, 64, 34, 84, 50, 5, (150, 160, 170, 255))
    poly(img, [(44, 50), (40, 62), (50, 58)], (190, 200, 210, 255))
    poly(img, [(84, 50), (88, 62), (78, 58)], (190, 200, 210, 255))

def r_elytra(img):
    poly(img, [(64, 30), (24, 44), (30, 96), (58, 84), (64, 60)], (120, 110, 140, 255))
    poly(img, [(64, 30), (104, 44), (98, 96), (70, 84), (64, 60)], (100, 92, 125, 255))
    line(img, 40, 50, 56, 78, 2, (70, 62, 90, 255))
    line(img, 88, 50, 72, 78, 2, (70, 62, 90, 255))

def r_shell(img):
    ellipse(img, 64, 68, 26, 24, (240, 215, 210, 255))
    for i in range(4):
        ellipse(img, 64 - i * 5, 68 - i * 3, 20 - i * 5, 18 - i * 4, (225, 190, 185, 255))
    line(img, 40, 84, 88, 52, 3, (200, 160, 155, 255))

def r_heart(img):
    poly(img, [(64, 96), (34, 66), (34, 46), (48, 34), (64, 44), (80, 34), (94, 46), (94, 66)], (60, 130, 220, 255))
    ellipse(img, 50, 48, 7, 6, (140, 190, 250, 255))

def r_shard(img):
    poly(img, [(64, 22), (88, 52), (72, 104), (52, 88), (44, 52)], (80, 210, 200, 255))
    poly(img, [(64, 22), (88, 52), (64, 56)], (150, 240, 230, 255))

def r_membrane(img):
    poly(img, [(38, 50), (60, 34), (92, 44), (96, 76), (70, 98), (44, 86)], (150, 170, 200, 170))
    line(img, 48, 52, 84, 80, 2, (190, 205, 225, 170))

def r_star(img):
    poly(img, [(64, 22), (74, 54), (106, 64), (74, 74), (64, 106), (54, 74), (22, 64), (54, 54)], (250, 245, 200, 255))
    ellipse(img, 64, 64, 10, 10, (255, 255, 240, 255))

def r_paw(img):
    ellipse(img, 64, 78, 14, 11, (150, 115, 80, 255))
    for cx, cy in ((48, 62), (60, 54), (72, 54), (82, 62)):
        ellipse(img, cx, cy, 5, 6, (150, 115, 80, 255))

def r_saddle(img):
    poly(img, [(34, 40), (94, 40), (94, 58), (78, 58), (78, 92), (50, 92), (50, 58), (34, 58)], (140, 95, 55, 255))
    rect(img, 40, 34, 88, 42, (110, 72, 40, 255))

def r_nametag(img):
    rect(img, 36, 44, 92, 84, (240, 235, 215, 255))
    rect(img, 40, 48, 88, 80, (250, 246, 228, 255))
    line(img, 40, 60, 88, 60, 2, (200, 190, 160, 255))
    line(img, 64, 24, 64, 44, 3, (180, 170, 150, 255))

DISC_COLORS = {
    "music_disc_13": (255, 130, 40), "music_disc_cat": (60, 200, 120), "music_disc_blocks": (90, 150, 240),
    "music_disc_chirp": (240, 90, 90), "music_disc_far": (90, 200, 200), "music_disc_mall": (240, 240, 120),
    "music_disc_mellohi": (240, 120, 200), "music_disc_stal": (120, 120, 130), "music_disc_strad": (90, 200, 240),
    "music_disc_ward": (60, 220, 160), "music_disc_11": (240, 240, 240), "music_disc_wait": (80, 120, 240),
    "music_disc_pigstep": (240, 80, 120), "music_disc_otherside": (150, 90, 240), "music_disc_5": (240, 200, 60),
    "music_disc_relic": (80, 180, 140),
}
ITEMS.update({
    "potion": (r_bottle((185, 60, 80, 255)), 40),
    "splash_potion": (r_bottle((185, 60, 80, 255)), 40),
    "lingering_potion": (r_bottle((150, 50, 90, 255)), 40),
    "honey_bottle": (r_bottle((232, 172, 42, 255)), 30),
    "dragon_breath": (r_bottle((190, 120, 230, 255)), 60),
    "shears": (r_shears, 80),
    "flint_and_steel": (r_flint_steel, 70),
    "fishing_rod": (r_fishing_rod, 40),
    "carrot_on_a_stick": (r_rod_with_tip(r_carrot_tip), 20),
    "warped_fungus_on_a_stick": (r_rod_with_tip(r_warped_tip), 20),
    "shield": (r_shield, 50),
    "crossbow": (r_crossbow, 50),
    "spyglass": (r_spyglass, 70),
    "clock": (r_clock(), 60),
    "compass": (r_clock(compass=True), 60),
    "empty_map": (r_map, 10),
    "totem_of_undying": (r_totem, 80),
    "trident": (r_trident, 90),
    "elytra": (r_elytra, 30),
    "nautilus_shell": (r_shell, 60),
    "heart_of_the_sea": (r_heart, 80),
    "echo_shard": (r_shard, 90),
    "phantom_membrane": (r_membrane, 20),
    "nether_star": (r_star, 120),
    "rabbit_foot": (r_paw, 10),
    "rabbit_hide": (r_leather, 10),
    "saddle": (r_saddle, 10),
    "name_tag": (r_nametag, 10),
    "lead": (r_string, 10),
    "honeycomb": (r_disc((245, 205, 80, 255)), 30),
})
for dn, dc in DISC_COLORS.items():
    ITEMS[dn] = (r_disc((dc[0], dc[1], dc[2], 255)), 60)

# ---------------- expansion 3: spawn eggs, vehicles, books, fireworks, misc ----------------
def r_spawn_egg(base_c):
    def fn(img):
        ellipse(img, 64, 68, 24, 30, (238, 232, 220, 255))       # egg
        ellipse(img, 58, 56, 7, 9, (255, 250, 240, 255))
        # mob-colored spots (lower 2/3)
        for y in range(52, 98):
            for x in range(40, 89):
                if ((x - 64) / 24.0) ** 2 + ((y - 68) / 30.0) ** 2 <= 1.0 and y > 54:
                    n = (x * 7 + y * 13) % 10
                    if n < 4:
                        px(img, x, y, base_c)
    return fn

def r_minecart(body_c, with_block=False):
    def fn(img):
        poly(img, [(28, 56), (100, 56), (92, 92), (36, 92)], (120, 120, 126, 255))   # tub
        poly(img, [(32, 60), (96, 60), (92, 88), (40, 88)], shade(body_c, 0.8))
        ellipse(img, 46, 96, 8, 5, (40, 40, 44, 255))
        ellipse(img, 82, 96, 8, 5, (40, 40, 44, 255))
        if with_block:
            poly(img, [(50, 30), (78, 30), (78, 58), (50, 58)], body_c)
    return fn

def r_boat(hull_c):
    def fn(img):
        poly(img, [(24, 66), (104, 66), (92, 92), (36, 92)], hull_c)
        poly(img, [(32, 70), (96, 70), (88, 86), (40, 86)], shade(hull_c, 0.7))
        rect(img, 58, 40, 70, 68, shade(hull_c, 1.15))
    return fn

def r_bed(c):
    def fn(img):
        rect(img, 28, 44, 100, 84, c)                            # blanket
        rect(img, 28, 44, 44, 84, (245, 242, 235, 255))         # pillow end
        line(img, 44, 44, 44, 84, 3, shade(c, 0.75))
        rect(img, 28, 84, 100, 92, shade(c, 0.7))
    return fn

def r_book(cover_c):
    def fn(img):
        rect(img, 38, 26, 92, 102, cover_c)
        rect(img, 42, 30, 88, 98, (240, 232, 210, 255))           # pages
        line(img, 64, 30, 64, 98, 3, (200, 190, 165, 255))
        rect(img, 38, 26, 44, 102, shade(cover_c, 0.75))         # spine
    return fn

def r_rocket(img):
    rect(img, 58, 40, 70, 96, (225, 225, 228, 255))
    poly(img, [(58, 40), (64, 22), (70, 40)], (220, 80, 70, 255))
    poly(img, [(58, 96), (48, 108), (58, 104)], (180, 60, 50, 255))
    poly(img, [(70, 96), (80, 108), (70, 104)], (180, 60, 50, 255))
    ellipse(img, 64, 60, 5, 7, (90, 200, 230, 255))

def r_firework_star(c):
    def fn(img):
        poly(img, [(64, 24), (72, 54), (102, 62), (74, 70), (82, 100), (64, 78), (46, 100), (54, 70), (26, 62), (56, 54)], c)
        ellipse(img, 64, 64, 8, 8, shade(c, 1.4))
    return fn

def r_bottle_plain(img):
    rect(img, 58, 26, 70, 48, (205, 225, 238, 200))
    ellipse(img, 64, 76, 23, 25, (205, 225, 238, 200))
    rect(img, 60, 22, 68, 30, (150, 105, 60, 255))

def r_exp_bottle(img):
    r_bottle_plain(img)
    ellipse(img, 64, 80, 17, 16, (120, 220, 120, 220))

def r_wart(img):
    r_lump((150, 40, 45, 255), 18)(img)

def r_magma_cream(img):
    ellipse(img, 64, 70, 24, 22, (240, 140, 60, 255))
    ellipse(img, 58, 62, 8, 7, (255, 200, 120, 255))

SPAWN = {
    "zombie_spawn_egg": (90, 140, 90), "creeper_spawn_egg": (90, 190, 70), "skeleton_spawn_egg": (210, 210, 205),
    "spider_spawn_egg": (60, 45, 40), "pig_spawn_egg": (240, 160, 160), "cow_spawn_egg": (140, 100, 65),
    "chicken_spawn_egg": (240, 240, 235), "sheep_spawn_egg": (225, 225, 220), "enderman_spawn_egg": (30, 25, 35),
    "blaze_spawn_egg": (240, 200, 60),
}
ITEMS.update({f"{n}": (r_spawn_egg((c[0], c[1], c[2], 255)), 10) for n, c in SPAWN.items()})
ITEMS.update({
    "minecart": (r_minecart((120, 120, 126, 255)), 60),
    "chest_minecart": (r_minecart((150, 110, 65, 255), with_block=True), 30),
    "furnace_minecart": (r_minecart((150, 60, 50, 255), with_block=True), 40),
    "hopper_minecart": (r_minecart((110, 110, 115, 255), with_block=True), 40),
    "tnt_minecart": (r_minecart((190, 50, 45, 255), with_block=True), 20),
    "oak_boat": (r_boat((150, 110, 65, 255)), 20), "spruce_boat": (r_boat((110, 80, 48, 255)), 20),
    "birch_boat": (r_boat((190, 175, 150, 255)), 20), "jungle_boat": (r_boat((130, 105, 62, 255)), 20),
    "acacia_boat": (r_boat((160, 110, 60, 255)), 20), "dark_oak_boat": (r_boat((95, 65, 38, 255)), 20),
    "mangrove_boat": (r_boat((130, 70, 62, 255)), 20), "cherry_boat": (r_boat((200, 160, 148, 255)), 20),
    "bamboo_raft": (r_boat((215, 190, 100, 255)), 20),
    "white_bed": (r_bed((200, 60, 55, 255)), 10),
    "painting": (r_book((150, 110, 65, 255)), 10),
    "armor_stand": (r_book((190, 190, 195, 255)), 30),
    "firework_rocket": (r_rocket, 40),
    "firework_star": (r_firework_star((240, 200, 60, 255)), 40),
    "book": (r_book((120, 85, 50, 255)), 10),
    "writable_book": (r_book((110, 75, 45, 255)), 10),
    "written_book": (r_book((100, 65, 40, 255)), 10),
    "knowledge_book": (r_book((70, 120, 90, 255)), 40),
    "ender_chest": (r_book((60, 45, 75, 255)), 50),
    "shulker_box": (r_book((150, 110, 175, 255)), 40),
    "glass_bottle": (r_bottle_plain, 60),
    "experience_bottle": (r_exp_bottle, 60),
    "fermented_spider_eye": (r_ball((90, 60, 40, 255), 20), 10),
    "magma_cream": (r_magma_cream, 50),
    "nether_wart": (r_wart, 10),
    "nether_brick": (r_ingot((110, 45, 50, 255)), 20),
    "brick": (r_ingot((150, 82, 62, 255)), 10),
    "clay_ball": (r_ball((160, 165, 178, 255), 22), 10),
    "paper": (r_nametag, 10),
    "bone_meal": (r_ball((235, 230, 215, 255), 20), 10),
    "ink_sac": (r_ball((30, 30, 34, 255), 18), 10),
    "glow_ink_sac": (r_ball((90, 230, 170, 255), 18), 60),
    "spectral_arrow": (r_arrow, 60),
})

count = 0
for name, (fn, spec) in ITEMS.items():
    img = canvas()
    fn(img)
    rot = rotate(img, 45)
    rows = upscale(rot)
    write_png(os.path.join(ITEM, name + ".png"), OUT, OUT, rows)
    write_png(os.path.join(ITEM, name + "_n.png"), OUT, OUT, normal_from_alpha(rows))
    write_png(os.path.join(ITEM, name + "_s.png"), OUT, OUT, spec_rows(spec))
    count += 1
print(f"items: {count} @ {OUT}x{OUT} (+_n/_s) -> {ITEM}")
print("DONE")
