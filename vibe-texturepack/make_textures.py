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
