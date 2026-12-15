#!/usr/bin/env python3
"""Vibe Texturepack generator - pure Python (no PIL/numpy needed).

Generates:
  - 256x256 ("full HD", vanilla is 16x16) block textures for the core block set
  - matching _n.png (normal) and _s.png (specular) maps for PBR shaders (OptiFine/Iris)
  - 3D relief block models: overrides models/block/cube.json + cube_bottom_top.json
    with a beveled frame (raised border + recessed center) so every full cube block
    looks 3D
  - pack.png icon
Everything is deterministic (seeded per texture name).
"""
import json, math, os, random, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(ROOT, "assets", "minecraft", "textures", "block")
MOD = os.path.join(ROOT, "assets", "minecraft", "models", "block")
os.makedirs(TEX, exist_ok=True)
os.makedirs(MOD, exist_ok=True)

RES = 128          # render resolution, upscaled 2x -> 256
OUT = RES * 2      # 256

# ---------------------------------------------------------------- PNG writer
def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 6))
    data += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)

# ---------------------------------------------------------------- noise
_noise_cache = {}
def make_noise(seed, cells):
    key = (seed, cells)
    g = _noise_cache.get(key)
    if g is None:
        rnd = random.Random(seed)
        g = [[rnd.random() for _ in range(cells + 1)] for _ in range(cells + 1)]
        _noise_cache[key] = g
    return g

def sample_noise(g, cells, x, y):  # x,y in 0..1
    fx, fy = x * cells, y * cells
    ix, iy = int(fx) % cells, int(fy) % cells
    tx, ty = fx - int(fx), fy - int(fy)
    tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
    a, b = g[iy][ix], g[iy][(ix + 1) % cells]
    c, d = g[(iy + 1) % cells][ix], g[(iy + 1) % cells][(ix + 1) % cells]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty

def fbm(seed, cells, x, y, octaves=3):
    v, amp, tot, c = 0.0, 0.5, 0.0, cells
    for o in range(octaves):
        v += amp * sample_noise(make_noise(seed + o * 131, c), c, x, y)
        tot += amp; amp *= 0.5; c = min(c * 2, 32)
    return v / tot

# ---------------------------------------------------------------- render helpers
def render(name, fn):
    """fn(x,y in 0..1, res) -> (r,g,b,a); returns OUT x OUT rows, upscaled from RES."""
    low = [[fn(x / RES, y / RES, RES) for x in range(RES)] for y in range(RES)]
    rows = []
    for y in range(OUT):
        ly = y / 2.0; y0 = int(ly); fy = ly - y0; y1 = min(y0 + 1, RES - 1)
        row = []
        for x in range(OUT):
            lx = x / 2.0; x0 = int(lx); fx = lx - x0; x1 = min(x0 + 1, RES - 1)
            p00, p10, p01, p11 = low[y0][x0], low[y0][x1], low[y1][x0], low[y1][x1]
            px = tuple(p00[i] * (1 - fx) * (1 - fy) + p10[i] * fx * (1 - fy) +
                       p01[i] * (1 - fx) * fy + p11[i] * fx * fy for i in range(4))
            row.append(tuple(max(0, min(255, int(round(v)))) for v in px))
        rows.append(row)
    return rows

def clampc(c):
    return tuple(max(0, min(255, int(round(v)))) for v in c)

def bevel(rows, strength=26):
    """Bake an embossed bevel into the texture border: light top/left, dark bottom/right."""
    w = len(rows[0]); h = len(rows)
    bw = max(2, OUT // 16)
    out = [list(r) for r in rows]
    for y in range(h):
        for x in range(w):
            r, g, b, a = rows[y][x]
            if a == 0:
                continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d < bw:
                t = d / bw
                if x < bw or y < bw:      # top/left edge -> light
                    f = 1.0 + strength * (1 - t) / 255.0
                else:                       # bottom/right edge -> dark
                    f = 1.0 - strength * (1 - t) / 255.0
                out[y][x] = clampc((r * f, g * f, b * f, a))
    return out

def height_rows(rows):
    return [[(r * 0.299 + g * 0.587 + b * 0.114) / 255.0 for (r, g, b, a) in row] for row in rows]

def normal_map(rows):
    h = height_rows(rows); w = len(rows[0]); H = len(rows)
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
            rgb = clampc((nx / l * 0.5 + 0.5, ny / l * 0.5 + 0.5, nz / l * 0.5 + 0.5))
            row.append(rgb + (255,))
        out.append(row)
    return out

def spec_map(rows, base, hot=None):
    h = height_rows(rows); w = len(rows[0]); H = len(rows)
    out = []
    for y in range(H):
        row = []
        for x in range(w):
            v = base
            if hot is not None and h[y][x] > hot:
                v = min(255, base + 180)
            row.append((v, v, v, 255))
        out.append(row)
    return out

# ---------------------------------------------------------------- recipes
def rx_stone(base, var, seed, crack=0.0):
    def fn(x, y, res):
        n = fbm(seed, 8, x, y) * var
        v = base + (n - 0.5) * 2 * var
        c = (v, v, v + 2, 255)
        if crack > 0 and fbm(seed + 777, 6, x, y) > 1.0 - crack:
            c = (v * 0.45, v * 0.45, v * 0.47, 255)
        return c
    return fn

def rx_dirt(seed):
    def fn(x, y, res):
        n = fbm(seed, 10, x, y)
        v = 0.75 + n * 0.5
        s = fbm(seed + 55, 32, x, y)
        r, g, b = 134 * v, 96 * v, 67 * v
        if s > 0.82:
            r, g, b = r * 0.6, g * 0.6, b * 0.6
        return (r, g, b, 255)
    return fn

def rx_cobble(seed, moss=False):
    cell = 32  # at RES=128 -> 4x4 cells
    def fn(x, y, res):
        cx, cy = int(x * res / cell), int(y * res / cell)
        lx, ly = (x * res) % cell, (y * res) % cell
        rnd = random.Random(seed * 1000 + cx * 37 + cy * 91)
        shade = 0.75 + rnd.random() * 0.5
        edge = min(lx, ly, cell - lx, cell - ly)
        if edge < 3:
            return (52, 50, 48, 255)
        v = 118 * shade * (0.85 + fbm(seed + cx + cy, 4, x, y) * 0.35)
        r, g, b = v, v, v + 2
        if moss and fbm(seed + 999, 6, x, y) > 0.72:
            g = min(255, g * 1.35); r *= 0.75; b *= 0.75
        return (r, g, b, 255)
    return fn

def rx_bricks(seed, brick, mortar, h=32, w=64):
    def fn(x, y, res):
        px, py = x * res, y * res
        row = int(py // h)
        off = (w // 2) if row % 2 else 0
        bx = (px + off) % (2 * w)
        if py % h < 3 or bx < 3:
            return (*mortar, 255)
        shade = 0.85 + fbm(seed + row, 4, x, y) * 0.3
        return (brick[0] * shade, brick[1] * shade, brick[2] * shade, 255)
    return fn

def rx_planks(seed, wood):
    def fn(x, y, res):
        px, py = x * res, y * res
        board = int(py // 32)
        if py % 32 < 3 or (px + (board % 2) * 32) % 64 < 3 and py % 32 > 28:
            return (wood[0] * 0.55, wood[1] * 0.55, wood[2] * 0.55, 255)
        grain = fbm(seed + board, 48, x * 4, y)  # stretched horizontally -> grain along x? use y-stretch
        grain = fbm(seed + board, 8, x, y * 6)
        shade = 0.88 + grain * 0.24
        return (wood[0] * shade, wood[1] * shade, wood[2] * shade, 255)
    return fn

def rx_log_side(seed, bark):
    def fn(x, y, res):
        stripe = math.sin(x * res * 0.55 + fbm(seed, 4, x, y) * 6.0)
        shade = 0.7 + 0.3 * (0.5 + 0.5 * stripe) + fbm(seed + 3, 8, x, y) * 0.25
        return (bark[0] * shade, bark[1] * shade, bark[2] * shade, 255)
    return fn

def rx_log_top(seed, light, dark):
    def fn(x, y, res):
        dx, dy = x - 0.5, y - 0.5
        d = math.sqrt(dx * dx + dy * dy) * 2.0
        if d > 0.92:
            return (dark[0], dark[1], dark[2], 255)
        ring = 0.5 + 0.5 * math.sin(d * res * 0.35)
        shade = 0.75 + ring * 0.35 + fbm(seed, 8, x, y) * 0.15
        return (light[0] * shade, light[1] * shade, light[2] * shade, 255)
    return fn

def rx_grass_top(seed):
    def fn(x, y, res):
        n = fbm(seed, 12, x, y)
        v = 0.8 + n * 0.45
        patch = fbm(seed + 9, 5, x, y)
        r, g, b = 95 * v, 159 * v, 53 * v
        if patch > 0.68:
            g = min(255, g * 1.15); r *= 0.9
        return (r, g, b, 255)
    return fn

def rx_grass_side(seed):
    dirtf = rx_dirt(seed + 1)
    def fn(x, y, res):
        edge = 0.16 + fbm(seed + 4, 8, x, 0.5) * 0.06
        if y < edge:
            n = fbm(seed + 2, 12, x, y)
            v = 0.8 + n * 0.45
            return (95 * v, 159 * v, 53 * v, 255)
        return dirtf(x, y, res)
    return fn

def rx_sand(seed, base=(219, 207, 163), var=8):
    def fn(x, y, res):
        n = fbm(seed, 24, x, y)
        v = 1.0 + (n - 0.5) * 2 * var / 100.0
        return (base[0] * v, base[1] * v, base[2] * v, 255)
    return fn

def rx_sandstone(seed):
    base = rx_sand(seed + 7, (215, 200, 155), 5)
    def fn(x, y, res):
        r, g, b, a = base(x, y, res)
        if (y * res) % 16 < 2:
            return (r * 0.82, g * 0.82, b * 0.82, a)
        return (r, g, b, a)
    return fn

def rx_gravel(seed):
    def fn(x, y, res):
        n = fbm(seed, 14, x, y)
        m = fbm(seed + 31, 14, x + 0.5, y + 0.5)
        if n > 0.55:
            v = 150 + m * 90
            return (v, v - 8, v - 22, 255)
        v = 70 + m * 50
        return (v, v - 4, v - 8, 255)
    return fn

def rx_ore(seed, orec):
    stonef = rx_stone(126, 16, seed, crack=0.05)
    rnd = random.Random(seed)
    blobs = [(rnd.random(), rnd.random(), 0.02 + rnd.random() * 0.045) for _ in range(9)]
    def fn(x, y, res):
        r, g, b, a = stonef(x, y, res)
        for bx, by, br in blobs:
            dx = min(abs(x - bx), 1 - abs(x - bx)); dy = min(abs(y - by), 1 - abs(y - by))
            d = math.sqrt(dx * dx + dy * dy)
            if d < br:
                t = 1.0 - d / br
                hi = 1.0 + t * 0.6
                return (min(255, orec[0] * hi), min(255, orec[1] * hi), min(255, orec[2] * hi), 255)
        return (r, g, b, a)
    return fn

def rx_simple(seed, base, var, alpha=255):
    def fn(x, y, res):
        n = fbm(seed, 10, x, y)
        v = 1.0 + (n - 0.5) * 2 * var / 100.0
        return (base[0] * v, base[1] * v, base[2] * v, alpha)
    return fn

def rx_glowstone(seed):
    def fn(x, y, res):
        n = fbm(seed, 8, x, y)
        if n > 0.62:
            return (255, 140 + n * 80, 40, 255)
        return (255, 205 + n * 40, 95, 255)
    return fn

def rx_obsidian(seed):
    def fn(x, y, res):
        n = fbm(seed, 16, x, y)
        if n > 0.9:
            return (110, 50, 170, 255)
        v = 18 + n * 22
        return (v, v * 0.9, v * 1.5, 255)
    return fn

def rx_bedrock(seed):
    def fn(x, y, res):
        cx, cy = int(x * 8), int(y * 8)
        v = 25 + (random.Random(seed + cx * 131 + cy * 17).random()) * 65
        return (v, v, v + 3, 255)
    return fn

def rx_leaves(seed, base=(56, 118, 38)):
    def fn(x, y, res):
        n = fbm(seed, 12, x, y)
        if fbm(seed + 77, 20, x, y) > 0.78:
            return (0, 0, 0, 0)
        v = 0.7 + n * 0.6
        return (base[0] * v, base[1] * v, base[2] * v, 255)
    return fn

def rx_glass(seed):
    def fn(x, y, res):
        w = res
        d = min(x, y, 1 - x, 1 - y) * w
        if d < w * 0.06:
            return (205, 235, 250, 220)
        if abs((x - y) * w) < 2 or abs((x + y - 1.0) * w) < 2:
            return (230, 245, 255, 90)
        return (220, 240, 255, 28)
    return fn

def rx_ice(seed, packed=False):
    def fn(x, y, res):
        n = fbm(seed, 10, x, y)
        if fbm(seed + 5, 7, x, y) > 0.86:
            return (240, 250, 255, 255 if packed else 200)
        a = 255 if packed else 170
        return (140 + n * 60, 175 + n * 60, 220 + n * 30, a)
    return fn

def rx_wool(seed, base=(232, 232, 232)):
    def fn(x, y, res):
        n = fbm(seed, 20, x, y)
        v = 1.0 + (n - 0.5) * 0.12
        return (base[0] * v, base[1] * v, base[2] * v, 255)
    return fn

# ---------------------------------------------------------------- texture table
# name -> (recipe, spec_base, spec_hot or None, bevel?)
ORE = {
    "coal_ore": (35, 35, 35), "iron_ore": (216, 175, 147), "gold_ore": (250, 235, 80),
    "copper_ore": (196, 120, 78), "redstone_ore": (205, 40, 40), "lapis_ore": (40, 80, 200),
    "diamond_ore": (90, 235, 225), "emerald_ore": (45, 225, 130),
}
TABLE = {
    "stone": (rx_stone(128, 16, 11, crack=0.06), 10, None, True),
    "cobblestone": (rx_cobble(21), 10, None, True),
    "mossy_cobblestone": (rx_cobble(22, moss=True), 10, None, True),
    "stone_bricks": (rx_bricks(31, (125, 125, 128), (170, 170, 172), h=32, w=64), 10, None, True),
    "bricks": (rx_bricks(32, (152, 82, 62), (196, 188, 178), h=32, w=64), 10, None, True),
    "dirt": (rx_dirt(41), 8, None, False),
    "grass_block_top": (rx_grass_top(42), 8, None, False),
    "grass_block_side": (rx_grass_side(43), 8, None, False),
    "sand": (rx_sand(51), 6, None, False),
    "sandstone": (rx_sandstone(52), 8, None, True),
    "sandstone_top": (rx_sand(53, (226, 214, 170), 5), 8, None, True),
    "gravel": (rx_gravel(61), 10, None, False),
    "oak_log": (rx_log_side(71, (104, 70, 40)), 10, None, True),
    "oak_log_top": (rx_log_top(72, (178, 142, 90), (96, 62, 34)), 10, None, False),
    "spruce_log": (rx_log_side(73, (62, 42, 26)), 10, None, True),
    "birch_log": (rx_log_side(74, (208, 200, 180)), 10, None, True),
    "oak_planks": (rx_planks(81, (162, 130, 78)), 8, None, True),
    "spruce_planks": (rx_planks(82, (114, 84, 50)), 8, None, True),
    "birch_planks": (rx_planks(83, (192, 172, 128)), 8, None, True),
    "dark_oak_planks": (rx_planks(84, (80, 56, 32)), 8, None, True),
    "jungle_planks": (rx_planks(85, (164, 128, 88)), 8, None, True),
    "acacia_planks": (rx_planks(86, (168, 110, 60)), 8, None, True),
    "mangrove_planks": (rx_planks(87, (140, 60, 50)), 8, None, True),
    "cherry_planks": (rx_planks(88, (226, 178, 150)), 8, None, True),
    "bamboo_planks": (rx_planks(89, (190, 165, 95)), 8, None, True),
    "deepslate": (rx_stone(50, 12, 91, crack=0.08), 10, None, True),
    "netherrack": (rx_simple(101, (112, 42, 42), 22), 8, None, False),
    "end_stone": (rx_simple(102, (219, 223, 155), 8), 8, None, False),
    "obsidian": (rx_obsidian(103), 20, 0.9, True),
    "bedrock": (rx_bedrock(104), 12, None, False),
    "glowstone": (rx_glowstone(105), 10, None, False),
    "clay": (rx_simple(106, (159, 164, 177), 6), 8, None, False),
    "mud": (rx_simple(107, (60, 50, 40), 10), 8, None, False),
    "terracotta": (rx_simple(108, (186, 100, 64), 7), 8, None, False),
    "white_wool": (rx_wool(109), 6, None, False),
    "glass": (rx_glass(110), 200, None, False),
    "oak_leaves": (rx_leaves(111), 6, None, False),
    "snow": (rx_simple(112, (248, 250, 252), 3), 4, None, False),
    "ice": (rx_ice(113, packed=False), 180, None, False),
    "packed_ice": (rx_ice(114, packed=True), 200, None, False),
}
for ore, col in ORE.items():
    TABLE[ore] = (rx_ore(hash(ore) & 0xFFFF, col), 60 if ore in ("diamond_ore", "gold_ore", "emerald_ore", "redstone_ore") else 25, 0.75, True)
    TABLE["deepslate_" + ore] = (rx_ore(hash(ore) & 0xFFFF + 500, col), 60 if ore in ("diamond_ore", "gold_ore", "emerald_ore") else 25, 0.75, True)
# deepslate ore base should be deepslate-colored; patch: wrap stone base darker
def make_deepslate_ore(ore, col):
    inner = TABLE[ore][0]
    def fn(x, y, res):
        r, g, b, a = inner(x, y, res)
        # darken the stone part (ore blobs stay bright): approximate by darkening only low-saturation
        mx = max(r, g, b)
        if mx - min(r, g, b) < 30:  # grayish = stone
            return (r * 0.45, g * 0.45, b * 0.48, a)
        return (r, g, b, a)
    return fn
for ore, col in ORE.items():
    TABLE["deepslate_" + ore] = (make_deepslate_ore(ore, col), TABLE[ore][1], TABLE[ore][2], True)

# ---------------------------------------------------------------- expansion: color families + more blocks
DYE = {
    "white": (235, 235, 235), "orange": (245, 140, 40), "magenta": (200, 80, 200),
    "light_blue": (100, 170, 240), "yellow": (240, 220, 80), "lime": (130, 220, 60),
    "pink": (245, 160, 200), "gray": (70, 75, 85), "light_gray": (160, 165, 170),
    "cyan": (60, 160, 180), "purple": (130, 70, 200), "blue": (70, 90, 200),
    "brown": (120, 80, 50), "green": (90, 140, 60), "red": (200, 60, 55), "black": (30, 32, 38),
}
def blend(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
TERRA = (186, 100, 64)
for cname, dye in DYE.items():
    TABLE[f"{cname}_terracotta"] = (rx_simple(hash(cname) & 0xFFFF, blend(TERRA, dye, 0.55), 6), 8, None, False)
    TABLE[f"{cname}_wool"] = (rx_wool(hash(cname) & 0xFFFF + 1, dye), 6, None, False)
    TABLE[f"{cname}_concrete"] = (rx_simple(hash(cname) & 0xFFFF + 2, dye, 2), 6, None, False)

def rx_side_overlay(seed, topc, dirtc=(134, 96, 67)):
    dirtf = rx_dirt(seed)
    def fn(x, y, res):
        edge = 0.16 + fbm(seed + 4, 8, x, 0.5) * 0.06
        if y < edge:
            n = fbm(seed + 2, 12, x, y)
            v = 0.8 + n * 0.45
            return (topc[0] * v, topc[1] * v, topc[2] * v, 255)
        r, g, b, a = dirtf(x, y, res)
        return (r * (dirtc[0] / 134.0), g * (dirtc[1] / 96.0), b * (dirtc[2] / 67.0), 255)
    return fn

MORE = {
    "andesite": (rx_simple(201, (140, 140, 145), 8), 8, None, True),
    "diorite": (rx_simple(202, (190, 190, 192), 6), 8, None, True),
    "granite": (rx_simple(203, (150, 120, 105), 10), 8, None, True),
    "polished_andesite": (rx_simple(204, (142, 142, 148), 4), 8, None, True),
    "polished_diorite": (rx_simple(205, (195, 195, 198), 4), 8, None, True),
    "polished_granite": (rx_simple(206, (152, 122, 108), 5), 8, None, True),
    "tuff": (rx_stone(110, 10, 207, crack=0.04), 10, None, True),
    "calcite": (rx_simple(208, (228, 225, 218), 4), 8, None, False),
    "dripstone_block": (rx_simple(209, (140, 115, 95), 12), 10, None, True),
    "deepslate_bricks": (rx_bricks(210, (60, 60, 66), (95, 95, 102), 32, 64), 10, None, True),
    "deepslate_tiles": (rx_bricks(211, (58, 58, 64), (90, 90, 98), 64, 64), 10, None, True),
    "cracked_deepslate_bricks": (rx_bricks(212, (58, 58, 64), (92, 92, 100), 32, 64), 10, None, True),
    "cracked_deepslate_tiles": (rx_bricks(213, (56, 56, 62), (88, 88, 96), 64, 64), 10, None, True),
    "mossy_stone_bricks": (rx_bricks(214, (105, 120, 95), (150, 155, 140), 32, 64), 10, None, True),
    "cracked_stone_bricks": (rx_bricks(215, (120, 120, 123), (170, 170, 172), 32, 64), 10, None, True),
    "chiseled_stone_bricks": (rx_bricks(216, (128, 128, 130), (60, 60, 64), 64, 128), 10, None, True),
    "smooth_stone": (rx_simple(217, (150, 150, 152), 4), 8, None, True),
    "quartz_block": (rx_simple(218, (236, 231, 221), 4), 10, None, True),
    "quartz_bricks": (rx_bricks(219, (230, 225, 215), (200, 195, 185), 32, 64), 10, None, True),
    "chiseled_quartz_block": (rx_simple(220, (232, 227, 217), 5), 10, None, True),
    "smooth_quartz": (rx_simple(221, (231, 229, 223), 3), 10, None, True),
    "quartz_pillar": (rx_log_side(222, (225, 220, 210)), 10, None, True),
    "quartz_pillar_top": (rx_log_top(223, (232, 227, 217), (210, 205, 195)), 10, None, False),
    "purpur_block": (rx_simple(224, (172, 128, 172), 6), 8, None, True),
    "purpur_pillar": (rx_log_side(225, (172, 128, 172)), 8, None, True),
    "purpur_pillar_top": (rx_log_top(226, (178, 134, 178), (160, 116, 160)), 8, None, False),
    "bone_block_side": (rx_log_side(227, (210, 205, 190)), 8, None, True),
    "bone_block_top": (rx_log_top(228, (215, 210, 195), (190, 185, 170)), 8, None, False),
    "end_stone_bricks": (rx_bricks(229, (215, 218, 160), (190, 193, 140), 32, 64), 10, None, True),
    "nether_bricks": (rx_bricks(230, (80, 45, 48), (130, 90, 95), 32, 64), 10, None, True),
    "red_nether_bricks": (rx_bricks(231, (110, 40, 45), (160, 80, 85), 32, 64), 10, None, True),
    "cracked_nether_bricks": (rx_bricks(232, (78, 44, 47), (128, 88, 93), 32, 64), 10, None, True),
    "netherite_block": (rx_simple(233, (48, 44, 54), 6), 120, None, True),
    "amethyst_block": (rx_simple(234, (150, 100, 205), 14), 90, None, False),
    "budding_amethyst": (rx_simple(235, (70, 45, 95), 15), 60, None, False),
    "copper_block": (rx_simple(236, (190, 120, 80), 6), 90, None, True),
    "waxed_copper_block": (rx_simple(237, (168, 128, 92), 5), 40, None, True),
    "cut_copper": (rx_simple(238, (185, 115, 75), 5), 90, None, True),
    "waxed_cut_copper": (rx_simple(239, (170, 125, 90), 4), 40, None, True),
    "chiseled_copper": (rx_simple(240, (188, 118, 78), 7), 90, None, True),
    "waxed_chiseled_copper": (rx_simple(241, (172, 126, 92), 5), 40, None, True),
    "copper_grate": (rx_simple(242, (180, 112, 74), 10), 80, None, True),
    "waxed_copper_grate": (rx_simple(243, (168, 124, 90), 8), 40, None, True),
    "honeycomb_block": (rx_simple(244, (240, 190, 70), 10), 30, None, False),
    "slime_block": (rx_simple(245, (130, 220, 120), 8, alpha=180), 140, None, False),
    "hay_block_side": (rx_log_side(246, (200, 170, 80)), 8, None, True),
    "hay_block_top": (rx_log_top(247, (215, 185, 95), (185, 155, 75)), 8, None, False),
    "target": (rx_log_top(248, (230, 60, 50), (240, 235, 230)), 10, None, False),
    "tnt_side": (rx_simple(249, (200, 60, 50), 6), 8, None, True),
    "tnt_top": (rx_log_top(250, (220, 70, 55), (200, 60, 50)), 8, None, False),
    "tnt_bottom": (rx_log_top(251, (220, 70, 55), (200, 60, 50)), 8, None, False),
    "bookshelf": (rx_planks(252, (150, 120, 75)), 8, None, True),
    "crafting_table_top": (rx_simple(253, (190, 150, 95), 8), 8, None, True),
    "crafting_table_side": (rx_planks(254, (150, 120, 75)), 8, None, True),
    "crafting_table_front": (rx_simple(255, (140, 110, 70), 6), 8, None, True),
    "magma_block": (rx_simple(256, (70, 50, 42), 12), 100, 0.8, True),
    "soul_sand": (rx_simple(257, (55, 48, 42), 8), 8, None, False),
    "soul_soil": (rx_simple(258, (70, 60, 50), 10), 8, None, False),
    "basalt_side": (rx_log_side(259, (75, 72, 78)), 10, None, True),
    "basalt_top": (rx_simple(260, (95, 90, 95), 10), 10, None, False),
    "polished_basalt_side": (rx_log_side(261, (85, 82, 88)), 10, None, True),
    "polished_basalt_top": (rx_simple(262, (105, 100, 108), 8), 10, None, False),
    "blackstone": (rx_stone(40, 10, 263, crack=0.05), 10, None, True),
    "polished_blackstone": (rx_simple(264, (48, 46, 52), 6), 10, None, True),
    "polished_blackstone_bricks": (rx_bricks(265, (52, 50, 58), (80, 78, 88), 32, 64), 10, None, True),
    "gilded_blackstone": (rx_simple(266, (45, 42, 50), 8), 100, 0.85, True),
    "nether_wart_block": (rx_simple(267, (140, 40, 40), 10), 8, None, False),
    "warped_wart_block": (rx_simple(268, (30, 120, 110), 10), 8, None, False),
    "mycelium_top": (rx_simple(269, (105, 95, 115), 12), 8, None, False),
    "mycelium_side": (rx_side_overlay(270, (105, 95, 115)), 8, None, False),
    "podzol_top": (rx_simple(271, (115, 95, 65), 10), 8, None, False),
    "podzol_side": (rx_side_overlay(272, (115, 95, 65)), 8, None, False),
    "crimson_nylium_top": (rx_simple(273, (150, 65, 75), 12), 8, None, False),
    "crimson_nylium_side": (rx_side_overlay(274, (150, 65, 75), (120, 50, 55)), 8, None, False),
    "warped_nylium_top": (rx_simple(275, (45, 150, 140), 12), 8, None, False),
    "warped_nylium_side": (rx_side_overlay(276, (45, 150, 140), (50, 90, 95)), 8, None, False),
    "moss_block": (rx_simple(277, (95, 140, 60), 10), 8, None, False),
    "snow_block": (rx_simple(278, (245, 248, 252), 3), 4, None, False),
    "packed_mud": (rx_simple(279, (95, 80, 60), 8), 8, None, False),
    "mud_bricks": (rx_bricks(280, (95, 80, 62), (130, 115, 95), 32, 64), 10, None, True),
    "red_sand": (rx_sand(281, (200, 110, 60), 8), 6, None, False),
    "red_sandstone": (rx_sand(282, (205, 115, 65), 6), 8, None, True),
    "red_sandstone_top": (rx_sand(283, (215, 125, 72), 4), 8, None, True),
    "ochre_froglight": (rx_simple(284, (215, 175, 110), 8), 60, None, False),
    "pearlescent_froglight": (rx_simple(285, (215, 190, 215), 8), 60, None, False),
    "verdant_froglight": (rx_simple(286, (190, 215, 160), 8), 60, None, False),
    "shroomlight": (rx_simple(287, (255, 160, 70), 8), 80, None, False),
    "crying_obsidian": (rx_obsidian(288), 20, 0.9, True),
    "reinforced_deepslate": (rx_stone(30, 8, 289, crack=0.1), 12, None, True),
}
TABLE.update(MORE)

# ---- expansion 2: more blocks (pumpkin/melon/cactus/sponge/leaves/logs/bars/anchor) ----
def rx_jack(seed):
    base = rx_log_side(seed, (215, 135, 45))
    def fn(x, y, res):
        r, g, b, a = base(x, y, res)
        glow = (255, 205, 70, 255)
        if (0.30 < x < 0.43 and 0.28 < y < 0.42) or (0.57 < x < 0.70 and 0.28 < y < 0.42):
            return glow
        if 0.58 < y < 0.70 and 0.25 < x < 0.75 and (int(x * res) % 8) < 4:
            return glow
        return (r, g, b, a)
    return fn

def rx_cactus_top(seed):
    base = rx_simple(301, (80, 160, 70), 8)
    def fn(x, y, res):
        r, g, b, a = base(x, y, res)
        if abs(x - 0.5) < 0.05 or abs(y - 0.5) < 0.05:
            return (r * 0.6, g * 0.6, b * 0.6, a)
        return (r, g, b, a)
    return fn

def rx_sponge(seed, base_c, hole_c):
    def fn(x, y, res):
        r, g, b, a = rx_simple(seed, base_c, 10)(x, y, res)
        if fbm(seed + 5, 16, x, y) > 0.78:
            return (hole_c[0], hole_c[1], hole_c[2], 255)
        return (r, g, b, a)
    return fn

def rx_iron_bars(seed):
    def fn(x, y, res):
        if x < 0.06 or x > 0.94 or y < 0.06 or y > 0.94 or abs(x - 0.5) < 0.035 or abs(y - 0.5) < 0.035:
            v = 42 + fbm(seed, 6, x, y) * 20
            return (v, v, v + 6, 255)
        return (0, 0, 0, 0)
    return fn

def rx_anchor(seed, top=False):
    def fn(x, y, res):
        d = math.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2)
        border = min(x, y, 1 - x, 1 - y)
        if border < 0.05:
            return (30, 25, 40, 255)
        if d < 0.20:
            if d < 0.10:
                return (200, 150, 255, 255)
            return (130, 75, 190, 255)
        v = 62 + fbm(seed, 8, x, y) * 18
        return (v, v * 0.9, v * 1.2, 255)
    return fn

LEAF_COLORS = {
    "spruce_leaves": (35, 85, 38), "birch_leaves": (140, 175, 85), "jungle_leaves": (45, 115, 42),
    "acacia_leaves": (95, 145, 55), "dark_oak_leaves": (42, 92, 38), "mangrove_leaves": (85, 115, 62),
    "cherry_leaves": (228, 150, 172), "azalea_leaves": (95, 155, 75), "flowering_azalea_leaves": (125, 175, 95),
}
LOG_COLORS = {  # name -> (side bark, top light, top dark)
    "dark_oak_log": ((72, 50, 30), (105, 78, 48), (60, 42, 26)),
    "jungle_log": ((112, 92, 52), (140, 118, 75), (95, 78, 45)),
    "acacia_log": ((152, 102, 62), (175, 125, 80), (130, 88, 54)),
    "mangrove_log": ((122, 62, 56), (150, 85, 76), (100, 50, 46)),
    "cherry_log": ((192, 152, 142), (215, 180, 168), (170, 132, 122)),
    "crimson_stem": ((132, 52, 62), (160, 70, 80), (110, 42, 52)),
    "warped_stem": ((42, 112, 116), (60, 140, 144), (32, 92, 96)),
}
MORE2 = {
    "pumpkin_side": (rx_log_side(302, (220, 140, 40)), 8, None, True),
    "pumpkin_top": (rx_log_top(303, (232, 152, 52), (202, 132, 42)), 8, None, False),
    "jack_o_lantern": (rx_jack(304), 60, None, True),
    "melon_side": (rx_log_side(305, (92, 172, 62)), 8, None, True),
    "melon_top": (rx_log_top(306, (102, 182, 72), (82, 152, 56)), 8, None, False),
    "cactus_side": (rx_log_side(307, (72, 152, 62)), 8, None, True),
    "cactus_top": (rx_cactus_top(308), 8, None, False),
    "sponge": (rx_sponge(309, (228, 208, 92), (172, 152, 62)), 8, None, False),
    "wet_sponge": (rx_sponge(310, (198, 190, 82), (122, 112, 52)), 8, None, False),
    "tinted_glass": (rx_simple(311, (70, 70, 80), 4, alpha=205), 180, None, False),
    "iron_bars": (rx_iron_bars(312), 90, None, False),
    "respawn_anchor_side": (rx_anchor(313), 40, None, True),
    "respawn_anchor_top": (rx_anchor(314, top=True), 40, None, False),
}
for n, c in LEAF_COLORS.items():
    MORE2[n] = (rx_leaves(hash(n) & 0xFFFF, c), 6, None, False)
for n, (side, lt, dk) in LOG_COLORS.items():
    MORE2[n] = (rx_log_side(hash(n) & 0xFFFF, side), 10, None, True)
    MORE2[n + "_top"] = (rx_log_top(hash(n) & 0xFFFF + 7, lt, dk), 10, None, False)
MORE2["spruce_log_top"] = (rx_log_top(315, (150, 105, 60), (120, 82, 46)), 10, None, False)
MORE2["birch_log_top"] = (rx_log_top(316, (225, 218, 205), (200, 192, 178)), 10, None, False)
TABLE.update(MORE2)

# ---- expansion 3: stained glass / panes / lanterns / misc blocks ----
MORE3 = {}
for cname, dye in DYE.items():
    MORE3[f"{cname}_stained_glass"] = (rx_simple(hash(cname) & 0xFFFF + 400, dye, 6, alpha=120), 160, None, False)
def rx_glass_pane(seed):
    def fn(x, y, res):
        if x < 0.05 or x > 0.95 or y < 0.05 or y > 0.95:
            return (205, 232, 248, 230)
        return (0, 0, 0, 0)
    return fn
def rx_glass_pane_top(seed):
    def fn(x, y, res):
        if y < 0.25 or y > 0.75:
            return (205, 232, 248, 230)
        return (0, 0, 0, 0)
    return fn
def rx_chain(seed):
    def fn(x, y, res):
        cx = abs(x - 0.5)
        if cx < 0.06 and fbm(seed, 10, x, y) > 0.35:
            v = 120 + fbm(seed + 1, 8, x, y) * 60
            return (v, v, v + 8, 255)
        return (0, 0, 0, 0)
    return fn
def rx_lantern(seed, glow):
    def fn(x, y, res):
        if min(x, y, 1 - x, 1 - y) < 0.08:
            return (45, 42, 48, 255)
        d = math.sqrt((x - 0.5) ** 2 + (y - 0.5) ** 2)
        if d < 0.30:
            return glow
        v = 90 + fbm(seed, 8, x, y) * 25
        return (v, v * 0.95, v * 1.05, 255)
    return fn
MORE3.update({
    "glass_pane": (rx_glass_pane(320), 150, None, False),
    "glass_pane_top": (rx_glass_pane_top(321), 150, None, False),
    "chain": (rx_chain(322), 100, None, False),
    "lantern": (rx_lantern(323, (255, 210, 110, 255)), 200, None, False),
    "soul_lantern": (rx_lantern(324, (110, 220, 230, 255)), 200, None, False),
    "end_rod": (rx_log_side(325, (225, 222, 210)), 80, None, True),
    "pointed_dripstone": (rx_simple(326, (160, 135, 110), 15), 10, None, False),
    "amethyst_cluster": (rx_simple(327, (150, 100, 200), 18), 90, None, False),
    "small_amethyst_bud": (rx_simple(328, (160, 115, 210), 18), 90, None, False),
    "medium_amethyst_bud": (rx_simple(329, (155, 108, 205), 18), 90, None, False),
    "large_amethyst_bud": (rx_simple(330, (148, 100, 200), 18), 90, None, False),
    "composter": (rx_planks(331, (140, 105, 65)), 8, None, True),
    "barrel_side": (rx_log_side(332, (145, 105, 62)), 10, None, True),
    "barrel_top": (rx_log_top(333, (165, 125, 78), (130, 95, 58)), 10, None, False),
    "barrel_bottom": (rx_log_top(334, (150, 112, 70), (120, 88, 54)), 10, None, False),
})
TABLE.update(MORE3)

# ---------------------------------------------------------------- generate textures
count = 0
for name, (recipe, spec, hot, do_bevel) in TABLE.items():
    print(f"  tex {count+1}/{len(TABLE)}: {name}", flush=True)
    rows = render(name, recipe)
    if do_bevel:
        rows = bevel(rows)
    write_png(os.path.join(TEX, name + ".png"), OUT, OUT, rows)
    write_png(os.path.join(TEX, name + "_n.png"), OUT, OUT, normal_map(rows))
    write_png(os.path.join(TEX, name + "_s.png"), OUT, OUT, spec_map(rows, spec, hot))
    count += 1
print(f"textures: {count} blocks x3 maps (rgb/_n/_s) @ {OUT}x{OUT}")

# ---------------------------------------------------------------- 3D block models (cube parents)
def face(tex, cull=None, uv=(0, 0, 16, 16)):
    f = {"uv": list(uv), "texture": tex}
    if cull:
        f["cullface"] = cull
    return f

def box(frm, to, faces):
    return {"from": list(frm), "to": list(to), "faces": faces}

def rim_elements(face_tex):
    """Raised frame + recessed center on all 6 faces; everything stays within 0..16."""
    els = []
    # shrunk solid core (interior, no cullface needed but harmless)
    els.append(box([1, 1, 1], [15, 15, 15], {
        "down": face(face_tex["down"]), "up": face(face_tex["up"]),
        "north": face(face_tex["north"]), "south": face(face_tex["south"]),
        "west": face(face_tex["west"]), "east": face(face_tex["east"])}))
    W = 2.0  # frame width
    D = 2.0  # recess depth
    # for each of 6 faces: 4 frame bars + 1 recessed panel
    # up (y=16)
    els += [
        box([0, 16 - D, 0], [16, 16, W], {"up": face(face_tex["up"], "up"), "north": face(face_tex["up"]), "south": face(face_tex["up"]), "west": face(face_tex["up"]), "east": face(face_tex["up"])}),
        box([0, 16 - D, 16 - W], [16, 16, 16], {"up": face(face_tex["up"], "up"), "north": face(face_tex["up"]), "south": face(face_tex["up"]), "west": face(face_tex["up"]), "east": face(face_tex["up"])}),
        box([0, 16 - D, 0], [W, 16, 16], {"up": face(face_tex["up"], "up"), "north": face(face_tex["up"]), "south": face(face_tex["up"]), "west": face(face_tex["up"]), "east": face(face_tex["up"])}),
        box([16 - W, 16 - D, 0], [16, 16, 16], {"up": face(face_tex["up"], "up"), "north": face(face_tex["up"]), "south": face(face_tex["up"]), "west": face(face_tex["up"]), "east": face(face_tex["up"])}),
        box([W, 16 - D, W], [16 - W, 16 - 0.5, 16 - W], {"up": face(face_tex["up"], "up"), "north": face(face_tex["up"]), "south": face(face_tex["up"]), "west": face(face_tex["up"]), "east": face(face_tex["up"])}),
    ]
    # down (y=0)
    els += [
        box([0, 0, 0], [16, D, W], {"down": face(face_tex["down"], "down"), "north": face(face_tex["down"]), "south": face(face_tex["down"]), "west": face(face_tex["down"]), "east": face(face_tex["down"])}),
        box([0, 0, 16 - W], [16, D, 16], {"down": face(face_tex["down"], "down"), "north": face(face_tex["down"]), "south": face(face_tex["down"]), "west": face(face_tex["down"]), "east": face(face_tex["down"])}),
        box([0, 0, 0], [W, D, 16], {"down": face(face_tex["down"], "down"), "north": face(face_tex["down"]), "south": face(face_tex["down"]), "west": face(face_tex["down"]), "east": face(face_tex["down"])}),
        box([16 - W, 0, 0], [16, D, 16], {"down": face(face_tex["down"], "down"), "north": face(face_tex["down"]), "south": face(face_tex["down"]), "west": face(face_tex["down"]), "east": face(face_tex["down"])}),
        box([W, 0.5, W], [16 - W, D, 16 - W], {"down": face(face_tex["down"], "down"), "north": face(face_tex["down"]), "south": face(face_tex["down"]), "west": face(face_tex["down"]), "east": face(face_tex["down"])}),
    ]
    # north (z=0)
    els += [
        box([0, 0, 0], [W, 16, D], {"north": face(face_tex["north"], "north"), "up": face(face_tex["north"]), "down": face(face_tex["north"]), "west": face(face_tex["north"]), "east": face(face_tex["north"])}),
        box([16 - W, 0, 0], [16, 16, D], {"north": face(face_tex["north"], "north"), "up": face(face_tex["north"]), "down": face(face_tex["north"]), "west": face(face_tex["north"]), "east": face(face_tex["north"])}),
        box([0, 0, 0], [16, W, D], {"north": face(face_tex["north"], "north"), "up": face(face_tex["north"]), "down": face(face_tex["north"]), "west": face(face_tex["north"]), "east": face(face_tex["north"])}),
        box([0, 16 - W, 0], [16, 16, D], {"north": face(face_tex["north"], "north"), "up": face(face_tex["north"]), "down": face(face_tex["north"]), "west": face(face_tex["north"]), "east": face(face_tex["north"])}),
        box([W, W, 0.5], [16 - W, 16 - W, D], {"north": face(face_tex["north"], "north"), "up": face(face_tex["north"]), "down": face(face_tex["north"]), "west": face(face_tex["north"]), "east": face(face_tex["north"])}),
    ]
    # south (z=16)
    els += [
        box([0, 0, 16 - D], [W, 16, 16], {"south": face(face_tex["south"], "south"), "up": face(face_tex["south"]), "down": face(face_tex["south"]), "west": face(face_tex["south"]), "east": face(face_tex["south"])}),
        box([16 - W, 0, 16 - D], [16, 16, 16], {"south": face(face_tex["south"], "south"), "up": face(face_tex["south"]), "down": face(face_tex["south"]), "west": face(face_tex["south"]), "east": face(face_tex["south"])}),
        box([0, 0, 16 - D], [16, W, 16], {"south": face(face_tex["south"], "south"), "up": face(face_tex["south"]), "down": face(face_tex["south"]), "west": face(face_tex["south"]), "east": face(face_tex["south"])}),
        box([0, 16 - W, 16 - D], [16, 16, 16], {"south": face(face_tex["south"], "south"), "up": face(face_tex["south"]), "down": face(face_tex["south"]), "west": face(face_tex["south"]), "east": face(face_tex["south"])}),
        box([W, W, 16 - D], [16 - W, 16 - W, 16 - 0.5], {"south": face(face_tex["south"], "south"), "up": face(face_tex["south"]), "down": face(face_tex["south"]), "west": face(face_tex["south"]), "east": face(face_tex["south"])}),
    ]
    # west (x=0)
    els += [
        box([0, 0, 0], [D, 16, W], {"west": face(face_tex["west"], "west"), "up": face(face_tex["west"]), "down": face(face_tex["west"]), "north": face(face_tex["west"]), "south": face(face_tex["west"])}),
        box([0, 0, 16 - W], [D, 16, 16], {"west": face(face_tex["west"], "west"), "up": face(face_tex["west"]), "down": face(face_tex["west"]), "north": face(face_tex["west"]), "south": face(face_tex["west"])}),
        box([0, 0, 0], [D, W, 16], {"west": face(face_tex["west"], "west"), "up": face(face_tex["west"]), "down": face(face_tex["west"]), "north": face(face_tex["west"]), "south": face(face_tex["west"])}),
        box([0, 16 - W, 0], [D, 16, 16], {"west": face(face_tex["west"], "west"), "up": face(face_tex["west"]), "down": face(face_tex["west"]), "north": face(face_tex["west"]), "south": face(face_tex["west"])}),
        box([0.5, W, W], [D, 16 - W, 16 - W], {"west": face(face_tex["west"], "west"), "up": face(face_tex["west"]), "down": face(face_tex["west"]), "north": face(face_tex["west"]), "south": face(face_tex["west"])}),
    ]
    # east (x=16)
    els += [
        box([16 - D, 0, 0], [16, 16, W], {"east": face(face_tex["east"], "east"), "up": face(face_tex["east"]), "down": face(face_tex["east"]), "north": face(face_tex["east"]), "south": face(face_tex["east"])}),
        box([16 - D, 0, 16 - W], [16, 16, 16], {"east": face(face_tex["east"], "east"), "up": face(face_tex["east"]), "down": face(face_tex["east"]), "north": face(face_tex["east"]), "south": face(face_tex["east"])}),
        box([16 - D, 0, 0], [16, W, 16], {"east": face(face_tex["east"], "east"), "up": face(face_tex["east"]), "down": face(face_tex["east"]), "north": face(face_tex["east"]), "south": face(face_tex["east"])}),
        box([16 - D, 16 - W, 0], [16, 16, 16], {"east": face(face_tex["east"], "east"), "up": face(face_tex["east"]), "down": face(face_tex["east"]), "north": face(face_tex["east"]), "south": face(face_tex["east"])}),
        box([16 - D, W, W], [16 - 0.5, 16 - W, 16 - W], {"east": face(face_tex["east"], "east"), "up": face(face_tex["east"]), "down": face(face_tex["east"]), "north": face(face_tex["east"]), "south": face(face_tex["east"])}),
    ]
    return els

cube_model = {
    "parent": "minecraft:block/block",
    "elements": rim_elements({k: "#" + k for k in ("down", "up", "north", "south", "west", "east")}),
}
with open(os.path.join(MOD, "cube.json"), "w") as f:
    json.dump(cube_model, f, indent=2)

cbt_model = {
    "parent": "minecraft:block/block",
    "textures": {"particle": "#side"},
    "elements": rim_elements({"down": "#bottom", "up": "#top", "north": "#side", "south": "#side", "west": "#side", "east": "#side"}),
}
with open(os.path.join(MOD, "cube_bottom_top.json"), "w") as f:
    json.dump(cbt_model, f, indent=2)
print("models: cube.json + cube_bottom_top.json (3D beveled frame, 31 elements each)")

# ---------------------------------------------------------------- pack icon 128x128
def mini_tex(name, size=64):
    rows = render(name + "_icon", TABLE[name][0])
    return [[rows[int(y * RES / size)][int(x * RES / size)] for x in range(size)] for y in range(size)]

minis = {n: mini_tex(n, 64) for n in ("stone", "grass_block_top", "diamond_ore", "oak_planks")}
icon = []
for y in range(128):
    row = []
    for x in range(128):
        src = ("stone" if (x < 64 and y < 64) else "grass_block_top" if y < 64 else "diamond_ore" if x < 64 else "oak_planks")
        row.append(minis[src][y % 64][x % 64])
    icon.append(row)
write_png(os.path.join(ROOT, "pack.png"), 128, 128, icon)
print("pack.png: 128x128")

# pack.mcmeta
with open(os.path.join(ROOT, "pack.mcmeta"), "w") as f:
    json.dump({"pack": {"pack_format": 34, "description": "Vibe Texturepack - 256x256 HD textures, normal/specular maps, 3D beveled blocks"}}, f, indent=2)
print("pack.mcmeta written")
print("DONE")
