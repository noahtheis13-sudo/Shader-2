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
