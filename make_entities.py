#!/usr/bin/env python3
"""Vibe Texturepack - HD Entity/Mob-Texturen.

Vanilla 64x32 (bzw. 64x64) -> 4x HD (256x128 / 256x256) unter assets/minecraft/textures/entity/.
Strategie: gesamte Flaeche mit Mob-Grundfarbe + Noise (UV-sicher), Gesicht in die
Standard-Kopf-Front-Region (8,8)-(16,16) (vanilla-Kopf 8x8x8). Einige Mobs zus. als
Gruppen-Unterordner (entity/zombie/...) — doppelt ist harmlos.
"""
import math, os, random, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
ENT = os.path.join(ROOT, "assets", "minecraft", "textures", "entity")
os.makedirs(ENT, exist_ok=True)

S = 4  # HD factor

def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)

def clamp(v):
    return max(0, min(255, int(round(v))))

def shade(c, f, a=None):
    return (clamp(c[0] * f), clamp(c[1] * f), clamp(c[2] * f), clamp(c[3] * f) if a is None else clamp(a))

def noise(seed, cells):
    rnd = random.Random(seed)
    return [[rnd.random() for _ in range(cells + 1)] for _ in range(cells + 1)]

def fbm(g, cells, x, y):
    fx, fy = x * cells, y * cells
    ix, iy = int(fx) % cells, int(fy) % cells
    tx, ty = fx - int(fx), fy - int(fy)
    tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
    a, b = g[iy][ix], g[iy][(ix + 1) % cells]
    c, d = g[(iy + 1) % cells][ix], g[(iy + 1) % cells][(ix + 1) % cells]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty

def mob_canvas(seed, vw, vh, base, alpha=255, var=10, patches=None):
    W, H = vw * S, vh * S
    g = noise(seed, 8)
    img = []
    for y in range(H):
        row = []
        for x in range(W):
            n = fbm(g, 8, x / W, y / H)
            v = 1.0 + (n - 0.5) * 2 * var / 100.0
            c = shade(base, v, alpha)
            if patches and fbm(noise(seed + 99, 4), 4, x / W, y / H) > 0.72:
                c = shade(patches, 1.0 + (n - 0.5) * 0.1, alpha)
            row.append(c)
        img.append(row)
    return img

def px(img, x, y, c):
    if len(c) == 3:
        c = (c[0], c[1], c[2], 255)
    if 0 <= x < len(img[0]) and 0 <= y < len(img):
        img[y][x] = c

def rect(img, x0, y0, x1, y1, c):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            px(img, x, y, c)

# Gesicht im 8x8-Front-Region des Kopfes (vanilla (8,8)-(16,16)) -> HD (32,32)-(64,64)
def fpx(img, fx, fy, c):  # face coords 0..8
    rect(img, 32 + fx * S, 32 + fy * S, 32 + (fx + 1) * S, 32 + (fy + 1) * S, c)

def face_eyes_mouth(img, eye=(20, 18, 22, 255), mouth=(20, 18, 22, 255), snout=None, eye_y=2, mouth_y=5):
    fpx(img, 1, eye_y, eye); fpx(img, 2, eye_y, eye)
    fpx(img, 5, eye_y, eye); fpx(img, 6, eye_y, eye)
    if snout:
        rect(img, 32 + 3 * S, 32 + 4 * S, 32 + 5 * S, 32 + 6 * S, snout)
        fpx(img, 3, 4, shade(snout, 0.6)); fpx(img, 4, 4, shade(snout, 0.6))
    else:
        fpx(img, 3, mouth_y, mouth); fpx(img, 4, mouth_y, mouth)
        fpx(img, 3, mouth_y + 1, mouth); fpx(img, 4, mouth_y + 1, mouth)

def face_creeper(img):
    black = (15, 15, 18, 255)
    fpx(img, 1, 3, black); fpx(img, 2, 3, black); fpx(img, 5, 3, black); fpx(img, 6, 3, black)
    fpx(img, 2, 4, black); fpx(img, 5, 4, black)
    fpx(img, 3, 5, black); fpx(img, 4, 5, black)
    fpx(img, 3, 6, black); fpx(img, 3, 7, black); fpx(img, 4, 6, black); fpx(img, 4, 7, black)

def face_skeleton(img):
    black = (20, 18, 20, 255)
    fpx(img, 1, 3, black); fpx(img, 2, 3, black); fpx(img, 2, 4, black)
    fpx(img, 5, 3, black); fpx(img, 6, 3, black); fpx(img, 5, 4, black)
    fpx(img, 3, 5, black); fpx(img, 4, 5, black)
    fpx(img, 2, 6, black); fpx(img, 3, 6, black); fpx(img, 4, 6, black); fpx(img, 5, 6, black)

def face_spider(img, eye=(200, 40, 40, 255)):
    for ex in (0, 1, 2, 5, 6, 7):
        fpx(img, ex, 3, eye)
    fpx(img, 3, 3, eye); fpx(img, 4, 3, eye)
    fpx(img, 3, 5, (20, 15, 15, 255)); fpx(img, 4, 5, (20, 15, 15, 255))

def face_enderman(img):
    eye = (200, 120, 255, 255)
    fpx(img, 1, 3, eye); fpx(img, 2, 3, eye); fpx(img, 5, 3, eye); fpx(img, 6, 3, eye)

def face_villager(img):
    eye = (60, 45, 35, 255)
    fpx(img, 1, 3, eye); fpx(img, 2, 3, eye); fpx(img, 5, 3, eye); fpx(img, 6, 3, eye)
    rect(img, 32 + 3 * S, 32 + 4 * S, 32 + 5 * S, 32 + 7 * S, (190, 140, 100, 255))  # Nase

def face_ghast(img):
    dark = (60, 55, 60, 255)
    fpx(img, 1, 3, dark); fpx(img, 2, 3, dark); fpx(img, 5, 3, dark); fpx(img, 6, 3, dark)
    for fx in range(2, 6):
        fpx(img, fx, 5, dark); fpx(img, fx, 6, dark)
    fpx(img, 3, 7, dark); fpx(img, 4, 7, dark)

def lower_tint(img, vh, col):
    H = vh * S
    for y in range(H // 2, H):
        for x in range(len(img[0])):
            img[y][x] = shade((col[0], col[1], col[2], img[y][x][3]), 0.9)

# name -> (vw, vh, base, alpha, face_fn or None, patches, lower_tint_col, extra_paths)
MOBS = {
    "pig": (64, 32, (238, 168, 168), 255, lambda im: face_eyes_mouth(im, snout=(205, 130, 130, 255)), None, None, ["pig/pig"]),
    "cow": (64, 32, (148, 102, 66), 255, lambda im: face_eyes_mouth(im, snout=(110, 75, 50, 255)), (245, 245, 240), None, ["cow/cow"]),
    "sheep": (64, 32, (232, 232, 230), 255, lambda im: face_eyes_mouth(im, eye=(40,38,40,255), snout=(180, 178, 175, 255)), None, None, ["sheep/sheep"]),
    "chicken": (64, 32, (240, 240, 238), 255, lambda im: (face_eyes_mouth(im, eye=(30,28,30,255)), fpx(im, 3, 5, (235, 150, 40, 255)), fpx(im, 4, 5, (235, 150, 40, 255))), None, None, ["chicken/chicken"]),
    "creeper": (64, 32, (96, 178, 72), 255, face_creeper, None, None, ["creeper/creeper"]),
    "zombie": (64, 32, (88, 138, 92), 255, lambda im: face_eyes_mouth(im), None, (96, 128, 168), ["zombie/zombie"]),
    "husk": (64, 32, (122, 128, 118), 255, lambda im: face_eyes_mouth(im), None, (110, 100, 80), ["zombie/husk"]),
    "drowned": (64, 32, (92, 140, 138), 255, lambda im: face_eyes_mouth(im, eye=(120, 200, 210, 255)), None, (60, 110, 100), ["zombie/drowned"]),
    "skeleton": (64, 32, (222, 222, 216), 255, face_skeleton, None, None, ["skeleton/skeleton"]),
    "stray": (64, 32, (140, 150, 162), 255, face_skeleton, None, (70, 90, 110), ["skeleton/stray"]),
    "wither_skeleton": (64, 32, (72, 72, 78), 255, face_skeleton, None, None, ["skeleton/wither_skeleton"]),
    "spider": (64, 32, (62, 52, 46), 255, face_spider, None, None, ["spider/spider"]),
    "cave_spider": (64, 32, (62, 52, 46), 255, lambda im: face_spider(im, eye=(230, 230, 235, 255)), None, None, ["spider/cave_spider"]),
    "enderman": (64, 32, (26, 23, 32), 255, face_enderman, None, None, ["enderman/enderman"]),
    "endermite": (64, 32, (26, 23, 32), 255, face_enderman, None, None, ["endermite/endermite"]),
    "silverfish": (64, 32, (122, 116, 106), 255, lambda im: face_eyes_mouth(im, eye=(30, 25, 25, 255)), None, None, ["silverfish/silverfish"]),
    "slime": (64, 32, (122, 214, 112), 210, None, None, None, ["slime/slime"]),
    "magma_cube": (64, 32, (62, 42, 30), 255, None, (255, 140, 40), None, ["magma_cube/magma_cube"]),
    "blaze": (64, 64, (246, 202, 82), 255, lambda im: face_eyes_mouth(im, eye=(60, 40, 10, 255)), None, None, ["blaze/blaze"]),
    "ghast": (64, 64, (238, 240, 244), 255, face_ghast, None, None, ["ghast/ghast"]),
    "witch": (64, 32, (58, 52, 62), 255, face_villager, None, None, ["witch/witch"]),
    "villager": (64, 64, (148, 108, 74), 255, face_villager, None, None, ["villager/villager"]),
    "wolf": (64, 32, (162, 162, 162), 255, lambda im: face_eyes_mouth(im, eye=(200, 60, 60, 255), snout=(120, 120, 120, 255)), None, None, ["wolf/wolf"]),
    "ocelot": (64, 32, (222, 192, 122), 255, lambda im: face_eyes_mouth(im, eye=(60, 140, 60, 255), snout=(200, 170, 110, 255)), None, None, ["ocelot/ocelot"]),
    "cat": (64, 32, (232, 162, 72), 255, lambda im: face_eyes_mouth(im, eye=(60, 140, 60, 255), snout=(210, 150, 70, 255)), None, None, ["cat/cat"]),
    "parrot": (64, 32, (220, 60, 60), 255, lambda im: face_eyes_mouth(im, eye=(30, 28, 30, 255)), (60, 120, 220), None, ["parrot/parrot"]),
    "bee": (64, 32, (240, 205, 70), 255, lambda im: face_eyes_mouth(im, eye=(30, 28, 30, 255)), (40, 36, 34), None, ["bee/bee"]),
    "bat": (64, 32, (92, 72, 62), 255, lambda im: face_eyes_mouth(im, eye=(230, 80, 80, 255)), None, None, ["bat/bat"]),
    "phantom": (64, 32, (62, 72, 122), 255, lambda im: face_eyes_mouth(im, eye=(230, 230, 120, 255), mouth=(40, 46, 80, 255)), None, None, ["phantom/phantom"]),
    "guardian": (64, 32, (92, 132, 152), 255, lambda im: face_eyes_mouth(im, eye=(240, 200, 60, 255)), None, None, ["guardian/guardian"]),
    "wither": (64, 64, (42, 40, 46), 255, face_skeleton, None, None, ["wither/wither"]),
}

count = 0
for name, (vw, vh, base, alpha, face_fn, patches, lt, extras) in MOBS.items():
    img = mob_canvas(hash(name) & 0xFFFF, vw, vh, base, alpha, patches=patches)
    if face_fn:
        face_fn(img)
    if lt:
        lower_tint(img, vh, lt)
    paths = [os.path.join(ENT, name + ".png")] + [os.path.join(ENT, e + ".png") for e in extras]
    for p in paths:
        write_png(p, vw * S, vh * S, img)
    count += 1
print(f"entities: {count} mobs @ {S}x HD ({len(MOBS)} unique, some dual-pathed)")
print("DONE")
