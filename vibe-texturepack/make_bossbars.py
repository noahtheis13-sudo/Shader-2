#!/usr/bin/env python3
"""Vibe Texturepack - Bossbar-Generator.

Erzeugt ALLE 22 Vanilla-Bossbar-Sprites (1.20.2+) unter
  assets/minecraft/textures/gui/sprites/boss_bar/
  - 7 Farben x (<color>_background.png + <color>_progress.png), je 182x5
  - 8 geteilte Notched-Varianten (notched_6/10/12/20 x background/progress), weiß (werden im Code getönt)
plus das Legacy-Atlas textures/gui/bars.png (256x256) für <= 1.20.1.

Boss-Farben: Enderdrache = PINK, Wither = PURPLE, Raid = PURPLE notched_10.
Weil die plain-Sprites pro Farbe eigene Dateien sind, können Drache (Magenta-Glanz)
und Wither (düsteres Violett) wirklich boss-passend gestaltet werden.
"""
import os, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
SPR = os.path.join(ROOT, "assets", "minecraft", "textures", "gui", "sprites", "boss_bar")
LEGACY = os.path.join(ROOT, "assets", "minecraft", "textures", "gui")
os.makedirs(SPR, exist_ok=True)
os.makedirs(LEGACY, exist_ok=True)

W, H = 182, 5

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
    return (clamp(c[0] * f), clamp(c[1] * f), clamp(c[2] * f))

def with_a(c, a):
    return (c[0], c[1], c[2], a)

# palette per bossbar color (base fill color)
COLORS = {
    "pink":   (255, 110, 205),   # Enderdrache
    "purple": (150, 70, 225),    # Wither / Raid
    "blue":   (90, 140, 255),
    "green":  (95, 215, 95),
    "red":    (255, 75, 75),
    "yellow": (255, 225, 95),
    "white":  (238, 238, 242),
}

def background(color, notches=0):
    """Dunkler, abgeschrägter Track mit dezenter Farbkante oben."""
    rows = []
    gaps = set()
    if notches:
        seg = W / notches
        for i in range(1, notches):
            gaps.add(int(round(i * seg)))
    for y in range(H):
        row = []
        for x in range(W):
            if x in gaps:
                row.append((0, 0, 0, 0))
                continue
            if y == 0:
                c = shade(color, 0.35); a = 235            # obere Kante, farbig dunkel
            elif y == 1:
                c = shade(color, 0.75); a = 200            # farbige Bevel-Linie
            elif y == H - 1:
                c = (5, 5, 8); a = 255                    # unterer Rand
            else:
                c = (16, 16, 22); a = 215                 # Track
            # Endkappen dunkler
            if x < 2 or x >= W - 2:
                c = shade(c, 0.55)
            row.append(with_a(c, a))
        rows.append(row)
    return rows

def progress(color, notches=0, white=False):
    """Glossy Füllung: heller Grat oben, Grundfarbe Mitte, dunkler unten."""
    base = (240, 240, 245) if white else color
    rows = []
    gaps = set()
    if notches:
        seg = W / notches
        for i in range(1, notches):
            gaps.add(int(round(i * seg)))
    for y in range(H):
        row = []
        for x in range(W):
            if x in gaps:
                row.append((0, 0, 0, 0))
                continue
            if y == 0:
                c = shade(base, 1.45); a = 255             # oberer Glanzgrat
            elif y == 1:
                c = shade(base, 1.18); a = 255
            elif y == 2:
                c = base; a = 255
            elif y == 3:
                c = shade(base, 0.62); a = 255
            else:
                c = shade(base, 0.40); a = 255           # untere Kante
            # dezenter Mittel-Ridge
            if y == 2 and x % 2 == 0:
                c = shade(c, 1.06)
            if x < 2 or x >= W - 2:
                c = shade(c, 0.7)
            row.append(with_a(c, a))
        rows.append(row)
    return rows

count = 0
# 1) per-color plain bars (progress style) - wither/dragon live here
for name, col in COLORS.items():
    write_png(os.path.join(SPR, f"{name}_background.png"), W, H, background(col))
    write_png(os.path.join(SPR, f"{name}_progress.png"), W, H, progress(col))
    count += 2
# 2) shared notched variants (white -> getönt; Raid uses notched_10)
for n in (6, 10, 12, 20):
    write_png(os.path.join(SPR, f"notched_{n}_background.png"), W, H, background((120, 120, 130), notches=n))
    write_png(os.path.join(SPR, f"notched_{n}_progress.png"), W, H, progress((255, 255, 255), notches=n, white=True))
    count += 2
print(f"sprites: {count} boss_bar files @ {W}x{H}")

# 3) legacy atlas bars.png (256x256, <=1.20.1, wird im Code getönt -> weiß)
#    Layout: y=0 bg, y=5 progress, dann Paare: notched_6 (10/15), notched_10 (20/25), notched_12 (30/35), notched_20 (40/45)
atlas = [[(0, 0, 0, 0) for _ in range(256)] for _ in range(256)]
def blit(rows, ox, oy):
    for y, row in enumerate(rows):
        for x, p in enumerate(row):
            atlas[oy + y][ox + x] = p
blit(background((140, 140, 148)), 0, 0)
blit(progress((255, 255, 255), white=True), 0, 5)
y = 10
for n in (6, 10, 12, 20):
    blit(background((140, 140, 148), notches=n), 0, y)
    blit(progress((255, 255, 255), notches=n, white=True), 0, y + 5)
    y += 10
write_png(os.path.join(LEGACY, "bars.png"), 256, 256, atlas)
print("legacy: textures/gui/bars.png 256x256")
print("DONE")
