#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_more.py — Vibe Texturepack 4K: grosse Erweiterungsrunde.

  A) Fehlende Bloecke (je + _n/_s): Mineralbloecke, Erze, Maschinen (Ofen/Dispenser/Observer/
     Piston/Hopper/Verzauberung/Beacon/Amboss/Kessel/...), Redstone, Glasierte Terracotta x16,
     Prismarine, Shulker-Boxen x17, Korallen, Chiseled, Resin/Sulfur/Cinnabar (26.x), uvm.
  B) Animierte Streifen dazu (in make_animations.py): Ofenafronten _on, Campfire-Fire,
     Redstone-Dust, swayende Pflanzen/Blumen.
  C) ~45 neue Items (Rohmetalle, Nuggets, Tools/Armor/Speere aus Kupfer, Dyes x16, ...).
  D) 17 neue GUI-Screens im Stil des vorhandenen dunklen Panels.

Priority-Namen landen in 4K (1024), der Rest in HD (256) — und in priority-4k.txt eingetragen.
Nutzung: python3 make_more.py
"""
import os, json, math
import numpy as np
from PIL import Image
import make_animations as ma

ROOT = os.path.dirname(os.path.abspath(__file__))
T = os.path.join(ROOT, "assets", "minecraft", "textures")
BLOCK = os.path.join(T, "block")
ITEM = os.path.join(T, "item")
GUI = os.path.join(T, "gui", "container")
for d in (BLOCK, ITEM, GUI):
    os.makedirs(d, exist_ok=True)

BASE = 256
FIN4K = 1024

# ------------------------------------------------------------- helpers -----
def canvas(size=BASE, alpha=255.0):
    img = np.zeros((size, size, 4), np.float32)
    img[..., 3] = alpha / 255.0
    return img

def fill_noise(img, color, var=0.12, seed=1, cells=6, alpha=None):
    n = ma.fbm(img.shape[0], seed, 4, cells)
    f = 1 + (n - 0.5) * 2 * var
    for c in range(3):
        img[..., c] = np.clip(np.maximum(img[..., c], 0) * 0 + color[c] / 255.0 * f, 0, 1)
    if alpha is not None:
        img[..., 3] = alpha / 255.0
    return img

def bevel(img, strength=0.25):
    """Lichtkante oben/links, Schatten unten/rechts (wie Rest des Packs)."""
    h, w = img.shape[:2]
    a = img[..., 3]
    for c in range(3):
        ch = img[..., c]
        top = np.zeros_like(ch); top[0, :] = ch[0, :] * (1 + strength); top[1:, :] = ch[:-1, :] * (1 + strength * 0.6)
        bot = np.zeros_like(ch); bot[-1, :] = ch[-1, :] * (1 - strength); bot[:-1, :] = ch[1:, :] * (1 - strength * 0.6)
        left = np.zeros_like(ch); left[:, 0] = ch[:, 0] * (1 + strength * 0.8)
        right = np.zeros_like(ch); right[:, -1] = ch[:, -1] * (1 - strength * 0.8)
        img[..., c] = np.clip(np.maximum.reduce([ch, top, bot, left, right]) * (a > 0), 0, 1)
    return img

def bricks(img, brick_c, mortar_c, bw=64, bh=32, seed=3, jitter=0.08):
    h, w = img.shape[:2]
    n = ma.fbm(h, seed, 3, 8)
    for y in range(h):
        row = (y // bh) % 2
        for x in range(w):
            off = (bw // 2) if row else 0
            mx = (x + off) % (bw + 4) < 4 or y % (bh + 4) < 4
            if mx:
                f = 1 + (n[y, x] - 0.5) * 0.15
                img[y, x, :3] = np.array(mortar_c) / 255.0 * f
            else:
                f = 1 + (n[y, x] - 0.5) * 2 * jitter
                img[y, x, :3] = np.array(brick_c) / 255.0 * f
    img[..., 3] = 1.0
    return img

def ore_veins(img, base_c, ore_c, seed=5, cells=5, thr=0.68, var=0.10):
    h = img.shape[0]
    fill_noise(img, base_c, var, seed, cells)
    n = ma.fbm(h, seed + 9, 4, cells * 2)
    m = ma.ss((n - thr) * 8)
    n2 = ma.fbm(h, seed + 21, 3, cells * 3)
    for c in range(3):
        img[..., c] = img[..., c] * (1 - m) + (ore_c[c] / 255.0) * (1 + (n2 - 0.5) * 0.5) * m
    img[..., 3] = 1.0
    return img

def metal_block(img, color, seed=7, spots=True):
    fill_noise(img, color, 0.08, seed, 5)
    if spots:
        n = ma.fbm(img.shape[0], seed + 4, 3, 24)
        m = ma.ss((n - 0.72) * 10)
        for c in range(3):
            img[..., c] = np.clip(img[..., c] + m * 0.18, 0, 1)
    return bevel(img, 0.3)

def glazed(img, c1, c2, seed=11):
    """Glazed Terracotta: gedrehtes Quadrat-Motiv."""
    h, w = img.shape[:2]
    fill_noise(img, c1, 0.06, seed, 4)
    x = np.arange(w) / w * 2 - 1
    y = np.arange(h) / h * 2 - 1
    X, Y = np.meshgrid(x, y)
    R = np.abs(X - Y) + np.abs(X + Y)  # rotiertes Quadrat (Diamant)
    pat = (R % 0.5) < 0.25
    groove = ma.ss((np.abs(R % 0.5 - 0.25)) * 30)  # Kanten
    n = ma.fbm(h, seed + 2, 3, 16)
    for c in range(3):
        col = np.where(pat, np.array(c2)[c] / 255.0, np.array(c1)[c] / 255.0)
        img[..., c] = np.clip(col * (1 + (n - 0.5) * 0.12) * (1 - groove * 0.35), 0, 1)
    img[..., 3] = 1.0
    return bevel(img, 0.18)

def machine_front(img, base_c, detail_c, seed=13, window=None, lit=False):
    """Maschinen-Front: Platte + Details; window=(x0,y0,x1,y1) als Oeffnung/Feuer."""
    h, w = img.shape[:2]
    fill_noise(img, base_c, 0.10, seed, 6)
    n = ma.fbm(h, seed + 5, 3, 24)
    # Niet/Rahmen
    edge = np.zeros((h, w), bool)
    edge[:3, :] = edge[-3:, :] = edge[:, :3] = edge[:, -3:] = True
    for c in range(3):
        img[..., c] = np.where(edge, np.array(detail_c)[c] / 255.0 * (1 + (n - 0.5) * 0.2), img[..., c])
    if window:
        x0, y0, x1, y1 = window
        img[y0:y1, x0:x1, :3] = np.array([20, 14, 10]) / 255.0
        img[y0:y1, x0:x1, 3] = 1.0
        if lit:
            g = ma.fbm(h, seed + 8, 3, 10)
            glow = ma.ss((g - 0.35) * 3)
            img[y0:y1, x0:x1, 0] = 0.9 * glow + 0.25
            img[y0:y1, x0:x1, 1] = 0.45 * glow + 0.12
            img[y0:y1, x0:x1, 2] = 0.10 * glow + 0.05
    img[..., 3] = 1.0
    return bevel(img, 0.22)

def plain_top(img, base_c, seed=17, ring=None):
    fill_noise(img, base_c, 0.10, seed, 6)
    if ring:
        h, w = img.shape[:2]
        x = np.arange(w) / w - 0.5; y = np.arange(h) / h - 0.5
        X, Y = np.meshgrid(x, y)
        R = np.sqrt(X * X + Y * Y) * 2
        m = ma.ss((ring[1] - R) * 8) * (1 - ma.ss((ring[0] - R) * 8))
        for c in range(3):
            img[..., c] = np.where(m > 0, np.array(ring[2])[c] / 255.0, img[..., c])
    img[..., 3] = 1.0
    return bevel(img, 0.2)

def rail_tex(img, seed=23, powered=False):
    """Schiene: transparenter Hintergrund, zwei Schienenstriche + Schwellen."""
    h, w = img.shape[:2]
    img[..., 3] = 0.0
    y = np.arange(h) / h
    X, Y = np.meshgrid(y, y)
    # Schienen: zwei schraege Linien (Draufsicht-Kurve approximiert)
    d1 = np.abs(X - (0.25 + 0.5 * Y))
    d2 = np.abs(X - (0.75 - 0.5 * Y))
    rail = (d1 < 0.03) | (d2 < 0.03)
    ties = (np.arange(h) % 32) < 6
    T = np.broadcast_to(ties[:, None], (h, w))
    col = (255, 210, 90) if powered else (150, 150, 155)
    m = rail | (T & ((d1 < 0.12) | (d2 < 0.12)))
    n = ma.fbm(h, seed, 3, 16)
    for c in range(3):
        img[..., c] = np.where(m, col[c] / 255.0 * (1 + (n - 0.5) * 0.2), 0)
    img[..., 3] = np.where(m, 1.0, 0.0)
    return img

def torch_tex(img, flame_c, seed=29):
    h, w = img.shape[:2]
    img[..., 3] = 0.0
    x = np.arange(w) / w - 0.5
    X, Y = np.meshgrid(x, np.arange(h) / h)
    stick = np.abs(X) < 0.045
    stick &= (Y > 0.35)
    flame = (np.abs(X) < 0.09 * (1 - (Y - 0.18) * 1.6)) & (Y > 0.12) & (Y < 0.42)
    for c in range(3):
        img[..., c] = np.where(stick, np.array([150, 100, 50])[c] / 255.0, img[..., c])
        img[..., c] = np.where(flame, np.array(flame_c)[c] / 255.0, img[..., c])
    img[..., 3] = np.where(stick | flame, 1.0, 0.0)
    return img

def cobweb_tex(img, seed=31):
    h, w = img.shape[:2]
    img[..., 3] = 0.0
    x = np.arange(w) / w - 0.5; y = np.arange(h) / h - 0.5
    X, Y = np.meshgrid(x, y)
    R = np.sqrt(X * X + Y * Y); TH = np.arctan2(Y, X)
    web = (np.abs(np.sin(TH * 6)) < 0.12) | (np.abs(np.sin(R * 40)) < 0.10)
    n = ma.fbm(h, seed, 3, 24)
    for c in range(3):
        img[..., c] = np.where(web, 0.85 * (1 + (n - 0.5) * 0.2), 0)
    img[..., 3] = np.where(web, 0.85, 0.0)
    return img

def plant_base(kind, color, seed=37, flower=None, tall=1.0):
    """Zeichnet Pflanze aufrecht in 256² RGBA (transparent). kind: grass/fern/bush/stem."""
    img = canvas(alpha=0.0)
    h, w = img.shape[:2]
    rng = np.random.default_rng(seed)
    n = ma.fbm(h, seed, 4, 8)
    cx = w // 2
    if kind in ("grass", "fern"):
        blades = 9 if kind == "grass" else 7
        for b in range(blades):
            bx = cx + int((b - blades / 2) * 9 + rng.integers(-4, 5))
            bh = int(h * tall * (0.55 + 0.45 * rng.random()))
            lean = int(rng.integers(-14, 15))
            for yy in range(h - bh, h):
                t = (yy - (h - bh)) / max(bh, 1)
                xoff = int(lean * t)
                ww = max(1, int(3 * (1 - t * 0.6)))
                for xx in range(bx + xoff - ww, bx + xoff + ww + 1):
                    if 0 <= xx < w:
                        f = 0.75 + 0.5 * n[yy, xx]
                        img[yy, xx, :3] = np.array(color) / 255.0 * f
                        img[yy, xx, 3] = 1.0
    elif kind == "bush":
        for b in range(14):
            ang = rng.random() * 6.28
            ln = h * 0.35 * (0.6 + 0.4 * rng.random())
            for t in np.linspace(0, 1, 40):
                xx = int(cx + math.cos(ang) * ln * t + rng.integers(-2, 3))
                yy = int(h * 0.9 - math.sin(ang) * ln * t * 0.6)
                if 0 <= xx < w and 0 <= yy < h:
                    f = 0.7 + 0.6 * n[yy, xx]
                    img[yy, xx, :3] = np.array(color) / 255.0 * f
                    img[yy, xx, 3] = 1.0
    elif kind == "stem":  # Blume: Stiel + Bluete
        for yy in range(int(h * 0.45), h):
            xx = cx + int(3 * math.sin(yy / 30.0))
            for dx in (-2, -1, 0, 1, 2):
                if 0 <= xx + dx < w:
                    img[yy, xx + dx, :3] = np.array([70, 120, 50]) / 255.0
                    img[yy, xx + dx, 3] = 1.0
        # Bluete
        bx, by = cx, int(h * 0.38)
        if flower:
            for yy in range(by - 14, by + 14):
                for xx in range(bx - 14, bx + 14):
                    d = math.hypot(xx - bx, yy - by)
                    if d < 13:
                        petal = (math.sin(math.atan2(yy - by, xx - bx) * 5) > 0)
                        col = np.array(flower) / 255.0 if petal else np.array(flower) / 255.0 * 0.75
                        img[yy, xx, :3] = col * (0.85 + 0.3 * n[yy, xx])
                        img[yy, xx, 3] = 1.0
            for yy in range(by - 4, by + 4):
                for xx in range(bx - 4, bx + 4):
                    if 0 <= xx < w and 0 <= yy < h:
                        img[yy, xx, :3] = np.array([250, 220, 90]) / 255.0
                        img[yy, xx, 3] = 1.0
    return img

def sway_frames(base_img, n=8, bend=16):
    """Wind-Sway: pro Frame zeilenweise horizontal verschieben (unten fix, oben mehr)."""
    a = np.array(base_img).astype(np.float32)
    h, w = a.shape[:2]
    frames = []
    for i in range(n):
        ph = math.sin(2 * math.pi * i / n)
        out = np.zeros_like(a)
        for yy in range(h):
            t = yy / h
            shift = int(ph * bend * (t ** 1.6))
            if shift == 0:
                out[yy] = a[yy]
            else:
                out[yy] = np.roll(a[yy], shift, axis=0)
        frames.append(Image.fromarray(out.astype(np.uint8), "RGBA"))
    return frames

# ------------------------------------------------------- save helpers ------
def maps_from_arr(a):
    """a: float RGBA 0..1 (256²) -> _n/_s float RGBA."""
    lum = (a[..., :3].mean(-1)) * a[..., 3]
    gx = np.zeros_like(lum); gy = np.zeros_like(lum)
    gx[:, 1:-1] = lum[:, 2:] - lum[:, :-2]
    gy[1:-1, :] = lum[2:, :] - lum[:-2, :]
    s = 6.0
    nx, ny, nz = -gx * s, -gy * s, np.ones_like(lum)
    L = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    n = np.stack([nx / L * 0.5 + 0.5, ny / L * 0.5 + 0.5, nz / L * 0.5 + 0.5, a[..., 3]], -1)
    metal = ((a[..., 2] > a[..., 0] + 0.05) & (a[..., 3] > 0)).astype(np.float32)
    sv = (70 + 170 * metal) * a[..., 3]
    sm = np.stack([sv, sv, sv, a[..., 3]], -1)
    return n, sm

def save_tex(name, arr, priority, subdir=BLOCK, with_maps=True):
    """arr: float RGBA 0..1 bei 256². priority -> 4K (1024) + Noise, sonst HD 256."""
    a8 = (np.clip(arr, 0, 1) * 255).astype(np.uint8)
    im = Image.fromarray(a8, "RGBA")
    if priority:
        im = im.resize((FIN4K, FIN4K), Image.LANCZOS)
        nz = (ma.fbm(FIN4K, hash(name) & 0xFFFF, 3, 8) - 0.5) * 2 * 5.0
        ar = np.array(im).astype(np.int16)
        for c in range(3):
            ar[..., c] = np.clip(ar[..., c] + nz * 255, 0, 255)
        im = Image.fromarray(ar.astype(np.uint8), "RGBA")
    p = os.path.join(subdir, name + ".png")
    im.save(p, optimize=True)
    if with_maps:
        n, s = maps_from_arr(arr)
        n8 = (np.clip(n, 0, 1) * 255).astype(np.uint8)
        s8 = (np.clip(s, 0, 1) * 255).astype(np.uint8)
        ni = Image.fromarray(n8, "RGBA"); si = Image.fromarray(s8, "RGBA")
        if priority:
            ni = ni.resize((FIN4K, FIN4K), Image.LANCZOS)
            si = si.resize((FIN4K, FIN4K), Image.LANCZOS)
        ni.save(os.path.join(subdir, name + "_n.png"), optimize=True)
        si.save(os.path.join(subdir, name + "_s.png"), optimize=True)
    return os.path.getsize(p)

def save_anim_strip(name, frames_base, n, ft, interp, subdir=BLOCK):
    frames = ma.finish_frames(frames_base, FIN4K, noise=5.0, seed=hash(name) & 0xFFFF)
    return ma.save_anim(frames, os.path.join(subdir, name + ".png"), ft, interp)

# ------------------------------------------------------------- block specs --
MINERALS = {  # name -> color
    "diamond_block": (90, 220, 215), "emerald_block": (60, 200, 90), "gold_block": (250, 210, 70),
    "iron_block": (215, 210, 205), "lapis_block": (50, 80, 180), "coal_block": (25, 25, 28),
    "raw_iron_block": (215, 175, 145), "raw_gold_block": (250, 215, 130), "raw_copper_block": (230, 140, 95),
    "redstone_block": (200, 40, 30), "netherite_block": (70, 62, 70),
}
ORES_NETHER = {"nether_gold_ore": ((80, 55, 35), (250, 215, 90)), "nether_quartz_ore": ((115, 100, 90), (235, 225, 210))}
GLAZED = {  # farbe -> (c1, c2)
    "white": ((235, 230, 220), (200, 195, 185)), "orange": ((200, 110, 30), (160, 80, 20)),
    "magenta": ((190, 70, 150), (150, 50, 115)), "light_blue": ((120, 190, 215), (90, 150, 180)),
    "yellow": ((235, 200, 80), (200, 160, 50)), "lime": ((140, 200, 70), (105, 160, 50)),
    "pink": ((235, 160, 190), (200, 120, 155)), "gray": ((95, 95, 105), (70, 70, 80)),
    "light_gray": ((165, 170, 175), (130, 135, 140)), "cyan": ((90, 170, 185), (65, 130, 145)),
    "purple": ((120, 60, 160), (90, 45, 125)), "blue": ((60, 90, 190), (45, 65, 150)),
    "brown": ((140, 95, 60), (110, 70, 45)), "green": ((95, 145, 55), (70, 110, 40)),
    "red": ((175, 55, 45), (135, 40, 35)), "black": ((35, 32, 40), (20, 18, 25)),
}
SHULKER_COLORS = {"white": (225, 228, 230), "orange": (235, 140, 60), "magenta": (195, 85, 165), "light_blue": (110, 180, 220),
                  "yellow": (240, 210, 90), "lime": (150, 210, 80), "pink": (240, 175, 200), "gray": (100, 105, 115),
                  "light_gray": (170, 175, 180), "cyan": (100, 180, 195), "purple": (130, 70, 170), "blue": (70, 100, 200),
                  "brown": (145, 100, 65), "green": (100, 150, 60), "red": (185, 60, 50), "black": (40, 38, 48)}
CORALS = {"brain_coral_block": (235, 130, 170), "bubble_coral_block": (190, 110, 235), "fire_coral_block": (230, 80, 40),
          "horn_coral_block": (240, 220, 120), "tube_coral_block": (80, 130, 230)}

def build_block_specs():
    specs = []  # (name, fn(arr)->arr, priority)
    for name, col in MINERALS.items():
        specs.append((name, lambda a, c=col: metal_block(a, c, seed=hash(name) & 0xFF), True))
    for name, (base, oc) in ORES_NETHER.items():
        specs.append((name, lambda a, b=base, o=oc: ore_veins(a, b, o, seed=hash(name) & 0xFF), True))
    for col, (c1, c2) in GLAZED.items():
        specs.append((f"glazed_terracotta_{col}", lambda a, x=c1, y=c2: glazed(a, x, y, seed=hash(col) & 0xFF), True))
    # Prismarine
    specs.append(("prismarine", lambda a: fill_noise(bevel(a, 0.15), (45, 120, 140), 0.12, 5, 5), True))
    specs.append(("prismarine_bricks", lambda a: bricks(a, (60, 150, 170), (30, 90, 105), 64, 32, 6), True))
    specs.append(("dark_prismarine", lambda a: fill_noise(bevel(a, 0.15), (35, 80, 100), 0.12, 7, 5), True))
    # Maschinen
    specs.append(("furnace_side", lambda a: machine_front(a, (110, 108, 105), (70, 68, 66), 13), True))
    specs.append(("furnace_top", lambda a: plain_top(a, (120, 118, 115), 14, ring=(0.25, 0.42, (70, 68, 66))), True))
    specs.append(("furnace_front", lambda a: machine_front(a, (110, 108, 105), (70, 68, 66), 15, window=(88, 120, 168, 200)), True))
    for nm, base, seed in [("blast_furnace", (60, 60, 66), 21), ("smoker", (95, 80, 60), 22)]:
        specs.append((f"{nm}_side", lambda a, b=base, s=seed: machine_front(a, b, (30, 30, 34), s), True))
        specs.append((f"{nm}_top", lambda a, b=base, s=seed: plain_top(a, b, s + 1, ring=(0.2, 0.38, (25, 25, 30))), True))
        specs.append((f"{nm}_front", lambda a, b=base, s=seed: machine_front(a, b, (30, 30, 34), s + 2, window=(88, 120, 168, 200)), True))
    specs.append(("smoker_bottom", lambda a: plain_top(a, (80, 70, 55), 23), True))
    specs.append(("dispenser_front", lambda a: machine_front(a, (105, 103, 100), (60, 58, 56), 25, window=(98, 90, 158, 170)), True))
    specs.append(("dispenser_front_vertical", lambda a: machine_front(a, (105, 103, 100), (60, 58, 56), 26, window=(98, 60, 158, 140)), True))
    specs.append(("dropper_front", lambda a: machine_front(a, (100, 98, 95), (58, 56, 54), 27, window=(98, 90, 158, 170)), True))
    specs.append(("dropper_front_vertical", lambda a: machine_front(a, (100, 98, 95), (58, 56, 54), 28, window=(98, 60, 158, 140)), True))
    specs.append(("observer_front", lambda a: machine_front(a, (105, 105, 100), (60, 60, 58), 29, window=(98, 100, 158, 156)), True))
    specs.append(("observer_back", lambda a: machine_front(a, (95, 95, 92), (55, 55, 53), 30), True))
    specs.append(("observer_back_on", lambda a: machine_front(a, (95, 95, 92), (200, 60, 40), 31, window=(112, 30, 144, 62)), True))
    specs.append(("observer_side", lambda a: machine_front(a, (100, 100, 97), (58, 58, 56), 32), True))
    specs.append(("observer_top", lambda a: plain_top(a, (105, 105, 100), 33), True))
    specs.append(("piston_side", lambda a: fill_noise(bevel(a, 0.2), (150, 120, 80), 0.10, 34, 6), True))
    specs.append(("piston_top", lambda a: plain_top(a, (160, 130, 90), 35, ring=(0.3, 0.45, (120, 95, 60))), True))
    specs.append(("piston_top_sticky", lambda a: plain_top(a, (140, 190, 110), 36, ring=(0.3, 0.45, (100, 150, 85))), True))
    specs.append(("piston_bottom", lambda a: plain_top(a, (120, 100, 70), 37), True))
    specs.append(("piston_inner", lambda a: plain_top(a, (150, 120, 80), 38), True))
    specs.append(("hopper_outside", lambda a: machine_front(a, (100, 100, 102), (60, 60, 62), 39), True))
    specs.append(("hopper_top", lambda a: plain_top(a, (105, 105, 107), 40, ring=(0.2, 0.35, (55, 55, 57))), True))
    specs.append(("hopper_inside", lambda a: plain_top(a, (70, 70, 72), 41), True))
    specs.append(("enchanting_table_side", lambda a: machine_front(a, (120, 45, 50), (70, 25, 28), 42), True))
    specs.append(("enchanting_table_top", lambda a: plain_top(a, (130, 50, 55), 43, ring=(0.3, 0.5, (200, 180, 120))), True))
    specs.append(("enchanting_table_bottom", lambda a: plain_top(a, (60, 55, 55), 44), True))
    specs.append(("beacon", lambda a: machine_front(a, (90, 200, 210), (200, 240, 245), 45), True))
    specs.append(("anvil", lambda a: metal_block(a, (125, 125, 130), 46), True))
    specs.append(("anvil_top", lambda a: metal_block(a, (140, 140, 145), 47), True))
    specs.append(("chipped_anvil_top", lambda a: metal_block(a, (125, 125, 130), 48), False))
    specs.append(("damaged_anvil_top", lambda a: metal_block(a, (110, 110, 115), 49), False))
    specs.append(("brewing_stand", lambda a: machine_front(a, (130, 115, 90), (80, 70, 55), 50), True))
    specs.append(("brewing_stand_base", lambda a: plain_top(a, (110, 100, 85), 51), True))
    specs.append(("cauldron_side", lambda a: machine_front(a, (70, 70, 75), (40, 40, 45), 52), True))
    specs.append(("cauldron_top", lambda a: plain_top(a, (60, 60, 65), 53, ring=(0.3, 0.45, (30, 30, 35))), True))
    specs.append(("cauldron_inner", lambda a: plain_top(a, (35, 35, 40), 54), True))
    specs.append(("cauldron_bottom", lambda a: plain_top(a, (55, 55, 60), 55), True))
    specs.append(("lectern_base", lambda a: fill_noise(bevel(a, 0.2), (120, 85, 50), 0.10, 56, 6), True))
    specs.append(("lectern_front", lambda a: machine_front(a, (130, 92, 55), (80, 55, 30), 57, window=(70, 60, 186, 120)), True))
    specs.append(("lectern_sides", lambda a: fill_noise(bevel(a, 0.2), (120, 85, 50), 0.10, 58, 6), True))
    specs.append(("lectern_top", lambda a: plain_top(a, (140, 100, 62), 59), True))
    for i, s in enumerate((60, 61, 62)):
        specs.append((f"cartography_table_side{i+1}", lambda a, ss=s: fill_noise(bevel(a, 0.2), (110, 80, 50), 0.10, ss, 6), True))
    specs.append(("cartography_table_top", lambda a: plain_top(a, (150, 120, 80), 63, ring=(0.2, 0.4, (90, 200, 220))), True))
    specs.append(("fletching_table_front", lambda a: machine_front(a, (120, 90, 55), (75, 55, 35), 64, window=(90, 110, 166, 180)), True))
    specs.append(("fletching_table_side", lambda a: fill_noise(bevel(a, 0.2), (115, 85, 52), 0.10, 65, 6), True))
    specs.append(("fletching_table_top", lambda a: plain_top(a, (135, 102, 64), 66), True))
    specs.append(("smithing_table_front", lambda a: machine_front(a, (90, 85, 95), (50, 47, 55), 67, window=(80, 100, 176, 190)), True))
    specs.append(("smithing_table_side", lambda a: fill_noise(bevel(a, 0.2), (85, 80, 90), 0.10, 68, 6), True))
    specs.append(("smithing_table_top", lambda a: plain_top(a, (100, 95, 105), 69), True))
    specs.append(("smithing_table_bottom", lambda a: plain_top(a, (70, 66, 76), 70), True))
    specs.append(("grindstone_side", lambda a: fill_noise(bevel(a, 0.2), (100, 100, 105), 0.10, 71, 6), True))
    specs.append(("grindstone_round", lambda a: fill_noise(bevel(a, 0.2), (110, 90, 60), 0.10, 72, 6), True))
    specs.append(("grindstone_pivot", lambda a: plain_top(a, (90, 90, 95), 73), True))
    specs.append(("loom_front", lambda a: machine_front(a, (150, 60, 60), (95, 35, 38), 74, window=(80, 90, 176, 180)), True))
    specs.append(("loom_side", lambda a: fill_noise(bevel(a, 0.2), (120, 50, 52), 0.10, 75, 6), True))
    specs.append(("loom_top", lambda a: plain_top(a, (140, 62, 64), 76), True))
    specs.append(("loom_bottom", lambda a: plain_top(a, (90, 42, 46), 77), True))
    specs.append(("stonecutter_side", lambda a: fill_noise(bevel(a, 0.2), (105, 103, 100), 0.10, 78, 6), True))
    specs.append(("stonecutter_top", lambda a: plain_top(a, (115, 113, 110), 79), True))
    specs.append(("stonecutter_bottom", lambda a: plain_top(a, (95, 93, 90), 80), True))
    specs.append(("stonecutter_saw", lambda a: machine_front(a, (110, 108, 105), (60, 58, 56), 81, window=(40, 100, 216, 130)), True))
    specs.append(("campfire_log", lambda a: fill_noise(bevel(a, 0.25), (110, 75, 45), 0.14, 82, 8), True))
    specs.append(("note_block", lambda a: fill_noise(bevel(a, 0.2), (120, 90, 55), 0.10, 83, 6), True))
    specs.append(("jukebox_side", lambda a: fill_noise(bevel(a, 0.2), (130, 90, 45), 0.10, 84, 6), True))
    specs.append(("jukebox_top", lambda a: plain_top(a, (140, 95, 50), 85, ring=(0.15, 0.3, (40, 30, 20))), True))
    specs.append(("conduit", lambda a: machine_front(a, (90, 190, 205), (220, 245, 250), 86), True))
    specs.append(("spawner", lambda a: machine_front(a, (60, 60, 66), (30, 30, 36), 87, window=(70, 70, 186, 186)), False))
    specs.append(("dragon_egg", lambda a: fill_noise(bevel(a, 0.3), (50, 40, 60), 0.18, 88, 6), False))
    specs.append(("target_side", lambda a: fill_noise(bevel(a, 0.2), (190, 170, 140), 0.10, 89, 6), False))
    specs.append(("target_top", lambda a: plain_top(a, (200, 60, 50), 90, ring=(0.15, 0.35, (250, 240, 230))), False))
    specs.append(("ancient_debris_side", lambda a: fill_noise(bevel(a, 0.25), (90, 65, 55), 0.16, 91, 6), False))
    specs.append(("ancient_debris_top", lambda a: plain_top(a, (100, 72, 60), 92, ring=(0.2, 0.35, (60, 42, 36))), False))
    specs.append(("lodestone_side", lambda a: fill_noise(bevel(a, 0.2), (110, 110, 120), 0.10, 93, 6), False))
    specs.append(("lodestone_top", lambda a: plain_top(a, (120, 120, 130), 94, ring=(0.2, 0.4, (200, 60, 60))), False))
    specs.append(("end_portal_frame_side", lambda a: fill_noise(bevel(a, 0.2), (150, 160, 130), 0.10, 95, 6), False))
    specs.append(("end_portal_frame_top", lambda a: plain_top(a, (160, 170, 140), 96, ring=(0.25, 0.45, (60, 70, 55))), False))
    specs.append(("end_portal_frame_eye", lambda a: plain_top(a, (40, 90, 70), 97, ring=(0.15, 0.35, (120, 230, 170))), False))
    specs.append(("cobweb", lambda a: cobweb_tex(a), False))
    specs.append(("ladder", lambda a: machine_front(a, (150, 115, 70), (95, 70, 40), 99, window=(60, 0, 196, 256)), False))
    specs.append(("coarse_dirt", lambda a: fill_noise(bevel(a, 0.15), (120, 90, 65), 0.16, 100, 7), True))
    specs.append(("rooted_dirt", lambda a: fill_noise(bevel(a, 0.15), (110, 85, 60), 0.16, 101, 7), False))
    specs.append(("dirt_path_side", lambda a: fill_noise(bevel(a, 0.2), (130, 100, 70), 0.12, 102, 6), True))
    specs.append(("dirt_path_top", lambda a: plain_top(a, (140, 110, 80), 103), True))
    specs.append(("farmland", lambda a: fill_noise(bevel(a, 0.2), (105, 78, 52), 0.14, 104, 6), True))
    specs.append(("farmland_moist", lambda a: fill_noise(bevel(a, 0.2), (75, 55, 38), 0.12, 105, 6), True))
    specs.append(("powder_snow", lambda a: fill_noise(bevel(a, 0.12), (240, 245, 250), 0.06, 106, 5), True))
    specs.append(("smooth_basalt", lambda a: fill_noise(bevel(a, 0.15), (85, 85, 90), 0.10, 107, 6), True))
    specs.append(("deepslate_top", lambda a: plain_top(a, (55, 55, 60), 108), False))
    specs.append(("blackstone_top", lambda a: plain_top(a, (40, 40, 48), 109), False))
    specs.append(("polished_deepslate", lambda a: fill_noise(bevel(a, 0.15), (65, 65, 72), 0.10, 110, 5), False))
    specs.append(("cobbled_deepslate", lambda a: bricks(a, (70, 70, 78), (45, 45, 52), 48, 40, 111), False))
    specs.append(("cut_sandstone", lambda a: machine_front(a, (215, 200, 155), (170, 155, 115), 112), False))
    specs.append(("cut_red_sandstone", lambda a: machine_front(a, (200, 120, 60), (150, 85, 40), 113), False))
    specs.append(("sandstone_bottom", lambda a: plain_top(a, (210, 198, 160), 114), False))
    specs.append(("red_sandstone_bottom", lambda a: plain_top(a, (195, 118, 60), 115), False))
    for nm, s in [("chiseled_deepslate", 116), ("chiseled_polished_blackstone", 117), ("chiseled_sandstone", 118),
                  ("chiseled_red_sandstone", 119), ("chiseled_tuff", 120), ("chiseled_tuff_top", 121),
                  ("chiseled_tuff_bricks", 122), ("chiseled_tuff_bricks_top", 123), ("chiseled_nether_bricks", 124)]:
        specs.append((nm, lambda a, ss=s: bricks(a, (110, 108, 115) if ss < 118 else (95, 92, 90), (60, 58, 64), 32, 32, ss, jitter=0.12), False))
    for nm, col in CORALS.items():
        specs.append((nm, lambda a, c=col: fill_noise(bevel(a, 0.25), c, 0.20, hash(nm) & 0xFF, 8), False))
    specs.append(("resin_block", lambda a: fill_noise(bevel(a, 0.2), (220, 140, 60), 0.12, 130, 7), False))
    specs.append(("resin_bricks", lambda a: bricks(a, (215, 135, 60), (150, 90, 40), 64, 32, 131), False))
    specs.append(("resin_clump", lambda a: fill_noise(bevel(a, 0.3), (230, 150, 70), 0.18, 132, 9), False))
    specs.append(("sulfur", lambda a: fill_noise(bevel(a, 0.15), (235, 225, 120), 0.10, 133, 6), False))
    specs.append(("sulfur_bricks", lambda a: bricks(a, (230, 220, 115), (180, 170, 85), 64, 32, 134), False))
    specs.append(("cinnabar", lambda a: fill_noise(bevel(a, 0.15), (200, 60, 50), 0.14, 135, 7), False))
    specs.append(("cinnabar_bricks", lambda a: bricks(a, (195, 60, 50), (140, 40, 35), 64, 32, 136), False))
    specs.append(("polished_sulfur", lambda a: fill_noise(bevel(a, 0.15), (245, 235, 140), 0.07, 137, 5), False))
    specs.append(("polished_cinnabar", lambda a: fill_noise(bevel(a, 0.15), (215, 70, 58), 0.08, 138, 5), False))
    specs.append(("heavy_core", lambda a: machine_front(a, (60, 55, 60), (30, 27, 32), 139, window=(98, 98, 158, 158)), False))
    # Shulker-Boxen
    specs.append(("shulker_box", lambda a: plain_top(a, (140, 110, 160), 140, ring=(0.25, 0.45, (90, 65, 105))), True))
    for col, c in SHULKER_COLORS.items():
        specs.append((f"{col}_shulker_box", lambda a, cc=c: plain_top(a, cc, hash(col) & 0xFF, ring=(0.25, 0.45, tuple(int(x * 0.65) for x in cc))), True))
    # Redstone + Schienen + Torches
    specs.append(("redstone_block", lambda a: fill_noise(bevel(a, 0.2), (190, 35, 25), 0.12, 141, 6), True))
    specs.append(("redstone_torch", lambda a: torch_tex(a, (255, 120, 30)), True))
    specs.append(("redstone_torch_off", lambda a: torch_tex(a, (90, 60, 50)), False))
    specs.append(("torch", lambda a: torch_tex(a, (255, 200, 90)), True))
    specs.append(("soul_torch", lambda a: torch_tex(a, (90, 220, 255)), True))
    specs.append(("lever", lambda a: machine_front(a, (120, 100, 80), (70, 55, 40), 142, window=(100, 60, 156, 200)), False))
    specs.append(("repeater", lambda a: machine_front(a, (105, 103, 100), (60, 58, 56), 143, window=(60, 200, 196, 230)), False))
    specs.append(("repeater_on", lambda a: machine_front(a, (105, 103, 100), (220, 70, 40), 144, window=(60, 200, 196, 230)), False))
    specs.append(("comparator", lambda a: machine_front(a, (105, 103, 100), (60, 58, 56), 145, window=(60, 200, 196, 230)), False))
    specs.append(("comparator_on", lambda a: machine_front(a, (105, 103, 100), (220, 70, 40), 146, window=(60, 200, 196, 230)), False))
    for nm, pw in [("rail", False), ("rail_corner", False), ("powered_rail", True), ("powered_rail_on", True),
                   ("detector_rail", False), ("detector_rail_on", True), ("activator_rail", False), ("activator_rail_on", True)]:
        specs.append((nm, lambda a, p=pw, s=hash(nm) & 0xFF: rail_tex(a, s, p), True))
    specs.append(("honey_block_side", lambda a: fill_noise(bevel(a, 0.2), (230, 170, 60), 0.10, 147, 6), True))
    specs.append(("honey_block_top", lambda a: plain_top(a, (240, 185, 80), 148, ring=(0.2, 0.35, (210, 150, 55))), True))
    specs.append(("honey_block_bottom", lambda a: plain_top(a, (220, 160, 65), 149), True))
    return specs

# --------------------------------------------------------------- main ------
def main():
    made = 0
    prio_names = []
    # A) Bloecke
    for name, fn, prio in build_block_specs():
        p = os.path.join(BLOCK, name + ".png")
        if os.path.exists(p):
            continue
        arr = fn(canvas())
        save_tex(name, arr, prio)
        if prio:
            prio_names.append(name)
        made += 1
    print(f"blocks neu: {made} ({len(prio_names)} in 4K)", flush=True)

    # C) Items
    item_specs = build_item_specs()
    for name, fn, prio in item_specs:
        p = os.path.join(ITEM, name + ".png")
        if os.path.exists(p):
            continue
        arr = fn()
        # 45°-Diagonale wie die anderen Items
        im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA").rotate(-45, resample=Image.BICUBIC, fillcolor=(0, 0, 0, 0))
        arr2 = np.array(im).astype(np.float32) / 255.0
        save_tex(name, arr2, prio, subdir=ITEM)
        if prio:
            prio_names.append(name)
        made += 1
    print(f"items neu: {len(item_specs)} (gesamt neu: {made})", flush=True)

    # B) Animierte Pflanzen/Blumen (Wind-Sway, 8 Frames, 4K-Streifen + mcmeta)
    plants = [
        ("dandelion", "stem", (110, 150, 60), (255, 225, 60)),
        ("poppy", "stem", (90, 140, 60), (215, 45, 40)),
        ("blue_orchid", "stem", (80, 130, 80), (95, 130, 230)),
        ("allium", "stem", (90, 140, 70), (150, 110, 220)),
        ("azure_bluet", "stem", (95, 145, 65), (230, 235, 240)),
        ("cornflower", "stem", (85, 135, 65), (85, 110, 230)),
        ("lily_of_the_valley", "stem", (100, 150, 70), (240, 250, 245)),
        ("oxeye_daisy", "stem", (95, 145, 65), (245, 245, 240)),
        ("red_tulip", "stem", (95, 145, 60), (215, 60, 50)),
        ("orange_tulip", "stem", (95, 145, 60), (240, 140, 50)),
        ("pink_tulip", "stem", (95, 145, 60), (240, 150, 190)),
        ("torchflower", "stem", (100, 150, 70), (235, 120, 60)),
        ("short_grass", "grass", (110, 170, 70), None),
        ("tall_grass_bottom", "grass", (105, 165, 65), None),
        ("tall_grass_top", "grass", (115, 175, 75), None),
        ("fern", "fern", (95, 155, 70), None),
        ("large_fern_bottom", "fern", (90, 150, 65), None),
        ("large_fern_top", "fern", (100, 160, 75), None),
        ("dead_bush", "bush", (150, 120, 80), None),
        ("sugar_cane", "grass", (150, 200, 90), None),
        ("sea_pickle", "stem", (90, 140, 80), (120, 220, 130)),
        ("nether_sprouts", "grass", (90, 170, 100), None),
        ("crimson_fungus", "stem", (140, 60, 60), (200, 70, 70)),
        ("warped_fungus", "stem", (60, 140, 140), (70, 200, 200)),
        ("crimson_roots", "grass", (150, 60, 60), None),
        ("warped_roots", "grass", (60, 150, 150), None),
        ("hanging_roots", "grass", (120, 110, 90), None),
        ("glow_lichen", "bush", (150, 200, 120), None),
        ("spore_blossom", "stem", (150, 130, 200), (200, 180, 240)),
        ("vine", "bush", (90, 150, 60), None),
    ]
    n_plants = 0
    for name, kind, col, flower in plants:
        p = os.path.join(BLOCK, name + ".png")
        if os.path.exists(p + ".mcmeta"):
            continue
        base = plant_base(kind, col, seed=hash(name) & 0xFF, flower=flower)
        base_img = Image.fromarray((np.clip(base, 0, 1) * 255).astype(np.uint8), "RGBA")
        frames = sway_frames(base_img, 8, bend=14)
        frames4k = []
        nz = (ma.fbm(FIN4K, hash(name) & 0xFFFF, 3, 8) - 0.5) * 2 * 4.0
        for fr in frames:
            big = fr.resize((FIN4K, FIN4K), Image.LANCZOS)
            ar = np.array(big).astype(np.int16)
            for c in range(3):
                ar[..., c] = np.clip(ar[..., c] + nz * 255, 0, 255)
            frames4k.append(Image.fromarray(ar.astype(np.uint8), "RGBA"))
        ma.save_anim(frames4k, p, 3, True)
        n_plants += 1
    print(f"pflanzen-anims neu: {n_plants}", flush=True)

    # D) GUIs
    gui_specs = build_gui_specs()
    for name, fn in gui_specs:
        p = os.path.join(GUI, name + ".png")
        if os.path.exists(p):
            continue
        arr = fn(canvas())
        im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA")
        im = im.resize((FIN4K, FIN4K), Image.LANCZOS)
        im.save(p, optimize=True)
        made += 1
    print(f"guis neu: {len(gui_specs)} (gesamt: {made})", flush=True)

    # priority-4k.txt erweitern
    with open(os.path.join(ROOT, "priority-4k.txt"), "a") as fh:
        fh.write("\n# ---- make_more.py (neu) ----\n")
        fh.write(" ".join(sorted(set(prio_names))) + "\n")
    print(f"priority-4k.txt: +{len(set(prio_names))} Namen", flush=True)
    print("DONE make_more:", made, "neue Dateien")

# --------------------------------------------------------------- items -----
def tool_shape(kind, mat, seed=1):
    img = canvas(alpha=0.0)
    h, w = img.shape[:2]
    cx = w // 2
    n = ma.fbm(h, seed, 3, 16)
    def put(x, y, c, r=2):
        for yy in range(int(y - r), int(y + r) + 1):
            for xx in range(int(x - r), int(x + r) + 1):
                if 0 <= xx < w and 0 <= yy < h and (xx - x) ** 2 + (yy - y) ** 2 <= r * r + 0.5:
                    f = 0.8 + 0.4 * n[yy, xx]
                    img[yy, xx, :3] = np.array(c) / 255.0 * f
                    img[yy, xx, 3] = 1.0
    stick = (145, 100, 60)
    if kind == "sword":
        for yy in range(h // 2, h - 20): put(cx, yy, stick, 3)
        for yy in range(30, h // 2 + 10):
            half = int((yy - 30) * 0.35)
            for xx in range(cx - half, cx + half + 1): put(xx, yy, mat, 1)
    elif kind == "pickaxe":
        for yy in range(h // 2, h - 20): put(cx, yy, stick, 3)
        for xx in range(cx - 55, cx + 56):
            put(xx, 40 + abs(xx - cx) * 0.25, mat, 3)
    elif kind == "axe":
        for yy in range(h // 2, h - 20): put(cx, yy, stick, 3)
        for yy in range(30, 110):
            for xx in range(cx, cx + int((yy - 30) * 0.8) + 8): put(xx, yy, mat, 2)
    elif kind == "shovel":
        for yy in range(h // 2, h - 20): put(cx, yy, stick, 3)
        for yy in range(30, 100):
            half = 16 - abs(yy - 65) * 0.25
            for xx in range(cx - int(half), cx + int(half) + 1): put(xx, yy, mat, 1)
    elif kind == "hoe":
        for yy in range(h // 2, h - 20): put(cx, yy, stick, 3)
        for xx in range(cx - 40, cx + 20):
            put(xx, 45, mat, 3)
        put(cx + 18, 45 + 20, mat, 3); put(cx + 16, 45 + 32, mat, 3)
    elif kind == "spear":
        for yy in range(70, h - 20): put(cx, yy, stick, 2)
        for yy in range(20, 80):
            half = max(1, int((80 - yy) * 0.35))
            for xx in range(cx - half, cx + half + 1): put(xx, yy, mat, 1)
    return img

def armor_shape(kind, mat, seed=1):
    img = canvas(alpha=0.0)
    h, w = img.shape[:2]
    n = ma.fbm(h, seed, 3, 16)
    def put(x, y, c, r=2):
        for yy in range(int(y - r), int(y + r) + 1):
            for xx in range(int(x - r), int(x + r) + 1):
                if 0 <= xx < w and 0 <= yy < h and (xx - x) ** 2 + (yy - y) ** 2 <= r * r + 0.5:
                    f = 0.8 + 0.4 * n[yy, xx]
                    img[yy, xx, :3] = np.array(c) / 255.0 * f
                    img[yy, xx, 3] = 1.0
    if kind == "helmet":
        for yy in range(60, 130):
            half = 45 if yy < 100 else 45 - (yy - 100) * 0.8
            for xx in range(int(w/2 - half), int(w/2 + half) + 1): put(xx, yy, mat, 1)
        for yy in range(60, 100):
            for xx in range(int(w/2 - 45), int(w/2 + 46)):
                if abs(xx - w/2) > 30: img[yy, xx, 3] = 0  # Visier-Ausschnitt
    elif kind == "chestplate":
        for yy in range(50, 190):
            half = 55 if 70 <= yy else 40
            for xx in range(int(w/2 - half), int(w/2 + half) + 1): put(xx, yy, mat, 1)
    elif kind == "leggings":
        for yy in range(60, 150): 
            for xx in range(int(w/2 - 40), int(w/2 + 41)): put(xx, yy, mat, 1)
        for yy in range(150, 210):
            for xx in list(range(int(w/2 - 40), int(w/2 - 5))) + list(range(int(w/2 + 6), int(w/2 + 41))): put(xx, yy, mat, 1)
    elif kind == "boots":
        for yy in range(140, 210):
            for xx in list(range(int(w/2 - 42), int(w/2 - 5))) + list(range(int(w/2 + 6), int(w/2 + 43))): put(xx, yy, mat, 1)
    return img

def blob_item(color, seed=1, r=0.30, irregular=True):
    img = canvas(alpha=0.0)
    h, w = img.shape[:2]
    x = np.arange(w) / w - 0.5; y = np.arange(h) / h - 0.5
    X, Y = np.meshgrid(x, y)
    n = ma.fbm(h, seed, 4, 8)
    R = np.sqrt(X * X + Y * Y) * 2
    m = R < (r * (1 + (n - 0.5) * (0.5 if irregular else 0.1)))
    for c in range(3):
        img[..., c] = np.where(m, np.array(color)[c] / 255.0 * (0.75 + 0.5 * n), 0)
    img[..., 3] = np.where(m, 1.0, 0.0)
    return img

def dust_item(color, seed=1):
    img = canvas(alpha=0.0)
    h, w = img.shape[:2]
    rng = np.random.default_rng(seed)
    for k in range(60):
        xx = int(rng.random() * w); yy = int(h * 0.45 + rng.random() * h * 0.5)
        r = int(2 + rng.random() * 5)
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r and 0 <= xx + dx < w and 0 <= yy + dy < h:
                    f = 0.7 + 0.6 * rng.random()
                    img[yy + dy, xx + dx, :3] = np.array(color) / 255.0 * f
                    img[yy + dy, xx + dx, 3] = 1.0
    return img

def build_item_specs():
    specs = []
    mats = {"copper": (200, 120, 70), "wooden": (170, 130, 80), "stone": (130, 130, 130),
            "iron": (215, 215, 215), "golden": (245, 210, 90), "diamond": (90, 220, 215), "netherite": (90, 85, 95)}
    for m, col in mats.items():
        for tool in ("sword", "pickaxe", "axe", "shovel", "hoe"):
            specs.append((f"{m}_{tool}", (lambda k=tool, c=col, s=hash(m+tool) & 0xFF: tool_shape(k, c, s)), True))
        if m in ("copper", "wooden", "stone", "iron", "golden", "diamond", "netherite"):
            specs.append((f"{m}_spear", (lambda c=col, s=hash(m+'spear') & 0xFF: tool_shape("spear", c, s)), True))
    for m, col in [("copper", (200, 120, 70))]:
        for a in ("helmet", "chestplate", "leggings", "boots"):
            specs.append((f"{m}_{a}", (lambda k=a, c=col, s=hash(m+a) & 0xFF: armor_shape(k, c, s)), True))
    def add(name, fn, prio):
        specs.append((name, fn, prio))
    add("raw_iron", lambda: blob_item((215, 175, 145), 201), True)
    add("raw_gold", lambda: blob_item((250, 215, 130), 202), True)
    add("raw_copper", lambda: blob_item((230, 140, 95), 203), True)
    add("iron_nugget", lambda: blob_item((225, 225, 225), 204, 0.16), True)
    add("gold_nugget", lambda: blob_item((250, 215, 95), 205, 0.16), True)
    add("copper_nugget", lambda: blob_item((215, 130, 80), 206, 0.16), True)
    add("glowstone_dust", lambda: dust_item((255, 220, 120), 207), True)
    add("sugar", lambda: dust_item((245, 245, 240), 208), True)
    add("wheat", lambda: dust_item((230, 200, 100), 209), True)
    add("beetroot", lambda: blob_item((150, 40, 55), 210), True)
    add("beetroot_seeds", lambda: dust_item((120, 60, 40), 211), False)
    add("melon_seeds", lambda: dust_item((90, 140, 60), 212), False)
    add("pumpkin_seeds", lambda: dust_item((220, 200, 120), 213), False)
    add("wheat_seeds", lambda: dust_item((220, 190, 100), 214), False)
    add("cocoa_beans", lambda: blob_item((110, 70, 40), 215, 0.22), False)
    add("turtle_scute", lambda: blob_item((90, 160, 90), 216, 0.24), True)
    add("turtle_helmet", lambda: armor_shape("helmet", (90, 160, 90), 217), True)
    add("goat_horn", lambda: blob_item((230, 220, 200), 218, 0.20), False)
    add("sniffer_egg", lambda: blob_item((240, 230, 210), 219, 0.28), False)
    add("breeze_rod", lambda: tool_shape("spear", (150, 220, 235), 220), False)
    add("tipped_arrow", lambda: tool_shape("sword", (120, 90, 200), 221), False)
    add("shears", lambda: tool_shape("axe", (200, 200, 210), 222), True)
    add("spyglass", lambda: tool_shape("shovel", (80, 60, 45), 223), False)
    add("brush", lambda: tool_shape("hoe", (160, 130, 90), 224), False)
    dye_colors = {"black": (30, 30, 35), "red": (200, 50, 40), "green": (90, 160, 60), "brown": (140, 95, 60),
                  "blue": (60, 80, 190), "purple": (130, 60, 170), "cyan": (80, 170, 190), "light_gray": (170, 175, 180),
                  "gray": (100, 105, 115), "pink": (240, 170, 200), "lime": (140, 210, 80), "yellow": (240, 210, 90),
                  "light_blue": (110, 180, 220), "magenta": (200, 85, 165), "orange": (240, 140, 60), "white": (240, 240, 240)}
    for col, c in dye_colors.items():
        add(f"{col}_dye", (lambda cc=c, s=hash(col) & 0xFF: dust_item(cc, s + 300)), False)
    return specs

# ---------------------------------------------------------------- GUIs -----
def gui_panel(w=176, hgt=166, title=True):
    img = canvas(256, alpha=0.0)
    # dunkles Panel mit Bevel
    img[0:hgt, 0:w, :3] = np.array([26, 26, 34]) / 255.0
    img[0:hgt, 0:w, 3] = 1.0
    edge = np.zeros((256, 256), bool)
    edge[0, :w] = edge[hgt - 1, :w] = edge[:hgt, 0] = edge[:hgt, w - 1] = True
    for c in range(3):
        img[..., c] = np.where(edge, np.array([70, 70, 90])[c] / 255.0, img[..., c])
    # Titel-Leiste
    if title:
        img[6:14, 8:w - 8, :3] = np.array([200, 200, 210]) / 255.0 * 0.25
    return img, w, hgt

def gui_slot(img, x, y, s=18):
    img[y:y + s, x:x + s, :3] = np.array([18, 18, 24]) / 255.0
    img[y:y + s, x:x + s, 3] = 1.0
    # Inset-Kanten
    img[y, x:x + s, :3] = np.array([60, 60, 75]) / 255.0
    img[y + s - 1, x:x + s, :3] = np.array([8, 8, 12]) / 255.0
    img[y:y + s, x, :3] = np.array([60, 60, 75]) / 255.0
    img[y:y + s, x + s - 1, :3] = np.array([8, 8, 12]) / 255.0

def gui_grid(img, x, y, cols, rows, s=18, gap=0):
    for r in range(rows):
        for c in range(cols):
            gui_slot(img, x + c * (s + gap), y + r * (s + gap), s)

def gui_arrow(img, x, y):
    img[y:y + 10, x:x + 26, :3] = np.array([140, 220, 140]) / 255.0
    img[y:y + 10, x:x + 26, 3] = 1.0
    for i in range(10):
        img[y + i, x + 26 + i, :3] = np.array([140, 220, 140]) / 255.0
        img[y + i, x + 26 + i, 3] = 1.0

def build_gui_specs():
    specs = []
    def std_container(name, top_rows=3, extra=None):
        def fn(img):
            gui_panel()
            g, w, h = gui_panel()
            img[:] = g
            gui_grid(img, 7, 17, 9, top_rows)          # Kisten-Slots
            gui_grid(img, 7, 84, 9, 3)                  # Spieler-Inventar
            gui_grid(img, 7, 142, 9, 1)                 # Hotbar
            if extra: extra(img)
            return img
        specs.append((name, fn))
    def simple(name, extra=None):
        def fn(img):
            g, w, h = gui_panel()
            img[:] = g
            gui_grid(img, 7, 84, 9, 3)
            gui_grid(img, 7, 142, 9, 1)
            if extra: extra(img)
            return img
        specs.append((name, fn))
    std_container("shulker_box")
    def _chest_like(name):
        def fn(img):
            g, w, h = gui_panel()
            img[:] = g
            gui_grid(img, 7, 17, 9, 3)
            gui_grid(img, 7, 84, 9, 3)
            gui_grid(img, 7, 142, 9, 1)
            return img
        specs.append((name, fn))
    for nm in ("blast_furnace", "smoker"):
        def mk(nm=nm):
            def fn(img):
                g, w, h = gui_panel()
                img[:] = g
                gui_slot(img, 56, 17); gui_slot(img, 56, 53); gui_arrow(img, 102, 35); gui_slot(img, 134, 35)
                gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
                return img
            return fn
        specs.append((nm, mk()))
    def _enchant(img):
        g, w, h = gui_panel(); img[:] = g
        gui_slot(img, 15, 47)
        img[30:70, 60:100, :3] = np.array([80, 40, 110]) / 255.0; img[30:70, 60:100, 3] = 1.0  # Buch
        gui_slot(img, 143, 47)
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("enchanting_table", _enchant)
    def _anvil(img):
        g, w, h = gui_panel(); img[:] = g
        gui_slot(img, 27, 47); gui_slot(img, 76, 47); gui_arrow(img, 102, 47); gui_slot(img, 134, 47)
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("anvil", _anvil)
    def _beacon(img):
        g, w, h = gui_panel(); img[:] = g
        gui_slot(img, 80, 40)
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("beacon", _beacon)
    def _brewing(img):
        g, w, h = gui_panel(); img[:] = g
        for i, x in enumerate((46, 64, 82)): gui_slot(img, x, 51)
        gui_slot(img, 64, 17); gui_slot(img, 124, 47)  # Fuel + Result
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("brewing_stand", _brewing)
    def _villager(img):
        g, w, h = gui_panel(); img[:] = g
        gui_grid(img, 15, 17, 2, 2); gui_arrow(img, 80, 30); gui_grid(img, 120, 17, 2, 2); gui_slot(img, 155, 55)
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("villager", _villager)
    def _smith(img):
        g, w, h = gui_panel(); img[:] = g
        gui_slot(img, 27, 47); gui_slot(img, 49, 47); gui_slot(img, 76, 47); gui_arrow(img, 102, 47); gui_slot(img, 134, 47)
        gui_grid(img, 7, 84, 9, 3); gui_grid(img, 7, 142, 9, 1)
    simple("smithing", _smith)
    for nm in ("cartography_table", "grindstone", "loom", "stonecutter", "crafter", "gamemode_switcher", "horse", "nautilus"):
        simple(nm)
    return specs

if __name__ == "__main__":
    main()
