#!/usr/bin/env python3
"""Vibe Texturepack - HD Armor-Layer (getragene Ruestung).

Vanilla: 64x32 -> hier 256x128 (4x HD) unter assets/minecraft/textures/models/armor/.
Layout (vanilla x4):
  layer_1: Helm (0,0)-(128,64), Brustplatte (64,64)-(160,128), Stiefel (0,64)-(64,128)
  layer_2: Guertel (0,0)-(64,64), Hose (0,64)-(128,128)
"""
import math, os, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
ARM = os.path.join(ROOT, "assets", "minecraft", "textures", "models", "armor")
os.makedirs(ARM, exist_ok=True)

W, H = 256, 128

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

def shade(c, f):
    return (clamp(c[0] * f), clamp(c[1] * f), clamp(c[2] * f), 255)

def canvas():
    return [[(0, 0, 0, 0)] * W for _ in range(H)]

def px(img, x, y, c):
    if len(c) == 3:
        c = (c[0], c[1], c[2], 255)
    x, y = int(round(x)), int(round(y))
    if 0 <= x < W and 0 <= y < H:
        img[y][x] = c

def rect(img, x0, y0, x1, y1, c):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            px(img, x, y, c)

def ellipse(img, cx, cy, rx, ry, c):
    for y in range(int(cy - ry), int(cy + ry) + 1):
        for x in range(int(cx - rx), int(cx + rx) + 1):
            if ((x - cx) / max(rx, 0.1)) ** 2 + ((y - cy) / max(ry, 0.1)) ** 2 <= 1.0:
                px(img, x, y, c)

MATS = {
    "leather": (150, 105, 60), "chainmail": (150, 150, 158), "iron": (214, 214, 218),
    "golden": (244, 208, 98), "diamond": (104, 224, 214), "netherite": (88, 78, 88),
}

def draw_layer1(c):
    img = canvas()
    # Helm: Kuppel im Bereich (0,0)-(128,64)
    ellipse(img, 64, 34, 34, 28, c)
    rect(img, 30, 34, 98, 62, c)
    rect(img, 48, 40, 80, 62, (20, 18, 24, 255))          # Gesicht
    rect(img, 30, 34, 98, 40, shade(c, 1.15))            # oberer Grat
    # Brustplatte: (64,64)-(160,128) -> Oberkoerper + Arme
    rect(img, 88, 66, 144, 126, c)                        # torso
    rect(img, 88, 66, 144, 74, shade(c, 1.12))
    rect(img, 66, 66, 86, 108, shade(c, 0.85))            # linker Arm
    rect(img, 146, 66, 166, 108, shade(c, 0.85))         # rechter Arm
    rect(img, 88, 118, 144, 126, shade(c, 0.7))           # unterer Saum
    # Stiefel: (0,64)-(64,128)
    rect(img, 6, 66, 28, 100, c)
    rect(img, 36, 66, 58, 100, c)
    rect(img, 6, 100, 28, 126, shade(c, 0.65))          # Sohlen
    rect(img, 36, 100, 58, 126, shade(c, 0.65))
    rect(img, 6, 66, 28, 72, shade(c, 1.15))
    rect(img, 36, 66, 58, 72, shade(c, 1.15))
    return img

def draw_layer2(c):
    img = canvas()
    # Guertel: (0,0)-(64,64)
    rect(img, 8, 8, 56, 40, c)
    rect(img, 8, 8, 56, 14, shade(c, 1.15))
    rect(img, 28, 36, 36, 44, shade(c, 0.6))             # Schnalle
    # Hose: (0,64)-(128,128) -> zwei Beine
    rect(img, 16, 64, 60, 126, c)
    rect(img, 68, 64, 112, 126, c)
    rect(img, 16, 64, 60, 70, shade(c, 1.12))
    rect(img, 68, 64, 112, 70, shade(c, 1.12))
    rect(img, 16, 118, 60, 126, shade(c, 0.7))
    rect(img, 68, 118, 112, 126, shade(c, 0.7))
    return img

for name, c in MATS.items():
    write_png(os.path.join(ARM, f"{name}_layer_1.png"), W, H, draw_layer1(c))
    write_png(os.path.join(ARM, f"{name}_layer_2.png"), W, H, draw_layer2(c))
    print(f"armor: {name}_layer_1/2.png @ {W}x{H}")
print("DONE")
