#!/usr/bin/env python3
"""Vibe Texturepack - GUI-Texturen (dunkles Panel + inset Slots).

Erzeugt assets/minecraft/textures/gui/container/generic_54.png (Doppeltruhe, 256x256).
Das Inventar (container/inventory.png) wird aus dem frueheren GUI-Pack uebernommen
(copy in dieses Verzeichnis, siehe README).
"""
import os, struct, zlib

ROOT = os.path.dirname(os.path.abspath(__file__))
GUI = os.path.join(ROOT, "assets", "minecraft", "textures", "gui", "container")
os.makedirs(GUI, exist_ok=True)

def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + b"".join(struct.pack("4B", *p) for p in row) for row in rows)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)

PANEL = (28, 28, 34, 255)
BORDER_D = (10, 10, 14, 255)
BORDER_L = (64, 64, 76, 255)
SLOT_IN = (22, 22, 28, 255)
SLOT_D = (10, 10, 14, 255)
SLOT_L = (74, 74, 86, 255)

def slot(img, sx, sy):
    for y in range(18):
        for x in range(18):
            if x == 0 or y == 0:
                img[sy + y][sx + x] = SLOT_D
            elif x == 17 or y == 17:
                img[sy + y][sx + x] = SLOT_L
            else:
                img[sy + y][sx + x] = SLOT_IN

def panel(img, w, h):
    for y in range(h):
        for x in range(w):
            if x == 0 or y == 0:
                img[y][x] = BORDER_D
            elif x == w - 1 or y == h - 1:
                img[y][x] = BORDER_L
            else:
                img[y][x] = PANEL

# --- Doppeltruhe: 176x222 GUI im 256x256-Atlas ---
img = [[(0, 0, 0, 0) for _ in range(256)] for _ in range(256)]
panel(img, 176, 222)
for r in range(6):          # Truhe 9x6 ab (7,17)
    for c in range(9):
        slot(img, 7 + c * 18, 17 + r * 18)
for r in range(3):          # Spieler-Inventar 9x3 ab (7,140)
    for c in range(9):
        slot(img, 7 + c * 18, 140 + r * 18)
for c in range(9):           # Hotbar ab (7,198)
    slot(img, 7 + c * 18, 198)
write_png(os.path.join(GUI, "generic_54.png"), 256, 256, img)
print("gui: container/generic_54.png (Doppeltruhe) 256x256")

# --- Inventar aus dem alten GUI-Pack uebernehmen, falls vorhanden ---
src_inv = os.path.join(ROOT, "..", "resourcepack-vibe-gui", "assets", "minecraft", "textures", "gui", "container", "inventory.png")
if os.path.exists(src_inv):
    import shutil
    shutil.copyfile(src_inv, os.path.join(GUI, "inventory.png"))
    print("gui: container/inventory.png uebernommen")
else:
    print("gui: inventory.png nicht gefunden (resourcepack-vibe-gui fehlt) - nur generic_54 erzeugt")
print("DONE")
