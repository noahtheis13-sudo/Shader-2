#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_pvp_low.py — Vibe Texturepack 4K: PvP-"Low"-Features.

  1. Low Mace:   textures/item/mace.png (+_n/_s) in 4K, UND models/item/mace.json
                 mit kleinerem GUI-/Hand-Display (Parent bleibt vanilla handheld_mace).
  2. Low Shield: models/item/shield.json + shield_blocking.json — Erste-Person-Position
                 tiefer/kleiner (Vanilla-Display kopiert, firstperson veraendert).
  3. Low Totem:  models/item/totem_of_undying.json mit kleinerem GUI-Scale.
  4. Totem Pop:  particles/totem_of_undying.json zeigt auf eigene totem_pop_0..7-Texturen
                 (kleiner goldener Funke) statt vanilla glitter_* (Endstab bleibt unangetastet).

Low Fire (fire_0/fire_1 + soul_fire_0/1 mit low_h) wird in make_animations.py erzeugt.
Nutzung: python3 make_pvp_low.py
"""
import os, json, math
import numpy as np
from PIL import Image
import make_animations as ma

ROOT = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(ROOT, "assets", "minecraft")
ITEM = os.path.join(ASSETS, "textures", "item")
PART = os.path.join(ASSETS, "textures", "particle")
MODELS = os.path.join(ASSETS, "models", "item")
PARTICLES = os.path.join(ASSETS, "particles")
for d in (ITEM, PART, MODELS, PARTICLES):
    os.makedirs(d, exist_ok=True)

FIN = 1024   # Items in 4K
FINP = 256   # Partikel

# ---------------------------------------------------------------- mace ----
def draw_mace(size=256):
    """Mace senkrecht gezeichnet (Stiel unten, Kopf oben), 45°-Vanilla-Diagonale via Rotation."""
    rng = np.random.default_rng(7)
    img = np.zeros((size, size, 4), np.float32)
    n = ma.fbm(size, 7, 4, 8)
    cx0, cy0, cx1, cy1 = 108, 232, 148, 96   # Stiel-Diagonale (unten -> oben)
    # Stiel (dick, brau mit Lichtkante)
    for t in np.linspace(0, 1, 400):
        x, y = cx0 + (cx1 - cx0) * t, cy0 + (cy1 - cy0) * t
        for dx in range(-7, 8):
            for dy in range(-7, 8):
                d = math.hypot(dx, dy)
                if d <= 7:
                    xx, yy = int(round(x + dx)), int(round(y + dy))
                    if 0 <= xx < size and 0 <= yy < size:
                        f = 0.8 + 0.4 * (1 - dx / 7.0) + 0.15 * (n[yy, xx] - 0.5)
                        img[yy, xx] = [0.38 * f, 0.25 * f, 0.14 * f, 1.0]
    # Kopf: gerundetes Quadrat um (160, 72)
    hx, hy, hr = 160, 72, 34
    for yy in range(size):
        for xx in range(size):
            d = max(abs(xx - hx), abs(yy - hy))  # Chebyshev -> Quadrat mit Ecken
            corner = math.hypot(max(0, abs(xx - hx) - (hr - 8)), max(0, abs(yy - hy) - (hr - 8)))
            if d <= hr and corner <= 8:
                edge = min(abs(xx - hx), abs(yy - hy), hr - max(abs(xx - hx), abs(yy - hy)))
                f = 0.55 + 0.5 * (n[yy, xx] - 0.5)
                if edge < 6:
                    f *= 1.5 if (xx + yy) % 2 == 0 else 0.5  # Zacken-Muster an den Kanten
                r, g, b = 0.30 * f, 0.30 * f, 0.36 * f
                # Licht von oben-links, Schatten unten-rechts
                if xx - hx < 0 and yy - hy < 0:
                    r, g, b = r * 1.6 + 0.12, g * 1.6 + 0.12, b * 1.6 + 0.14
                elif xx - hx > 0 and yy - hy > 0:
                    r, g, b = r * 0.55, g * 0.55, b * 0.6
                img[yy, xx] = [min(r, 1), min(g, 1), min(b, 1), 1.0]
    # Stacheln (4 Richtungen)
    for ang in (0, 90, 180, 270):
        a = math.radians(ang)
        for t in np.linspace(hr, hr + 22, 60):
            bx, by = hx + math.cos(a) * t, hy + math.sin(a) * t
            wdt = max(1, int(9 * (1 - (t - hr) / 22)))
            for dx in range(-wdt, wdt + 1):
                for dy in range(-wdt, wdt + 1):
                    if dx * dx + dy * dy <= wdt * wdt:
                        xx, yy = int(round(bx + dx)), int(round(by + dy))
                        if 0 <= xx < size and 0 <= yy < size:
                            f = 0.7 + 0.3 * (n[yy, xx] - 0.5)
                            img[yy, xx] = [0.34 * f, 0.34 * f, 0.40 * f, 1.0]
    # Nabe
    for yy in range(size):
        for xx in range(size):
            if math.hypot(xx - hx, yy - hy) <= 12:
                f = 0.9 + 0.3 * (n[yy, xx] - 0.5)
                img[yy, xx] = [0.45 * f, 0.45 * f, 0.52 * f, 1.0]
    im = Image.fromarray((img * 255).astype(np.uint8), "RGBA")
    im = im.rotate(-45, resample=Image.BICUBIC, expand=False, fillcolor=(0, 0, 0, 0))
    return im

def maps_from(img):
    """_n (Sobel aus Alpha/Luma) und _s (Metall hell, Holz dunkel) in 1024."""
    a = np.array(img).astype(np.float32)
    lum = (a[..., :3].mean(-1) / 255.0) * (a[..., 3] / 255.0)
    gx = np.zeros_like(lum); gy = np.zeros_like(lum)
    gx[:, 1:-1] = lum[:, 2:] - lum[:, :-2]
    gy[1:-1, :] = lum[2:, :] - lum[:-2, :]
    strength = 6.0
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(lum)
    L = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    n = np.stack([nx / L * 0.5 + 0.5, ny / L * 0.5 + 0.5, nz / L * 0.5 + 0.5], -1)
    alpha = a[..., 3:4] / 255.0
    n = np.concatenate([n, alpha], -1)
    n_img = Image.fromarray((np.clip(n, 0, 1) * 255).astype(np.uint8), "RGBA")
    # Specular: Eisenkopf (blau-grauer Anteil hoch) hell, Holz dunkel
    metal = ((a[..., 2] > a[..., 0] + 10) & (a[..., 3] > 0)).astype(np.float32)
    s = ((60 + 180 * metal) * alpha[..., 0])
    s_img = Image.fromarray(np.stack([s, s, s, a[..., 3]], -1).astype(np.uint8), "RGBA")
    return n_img, s_img

# ------------------------------------------------------------ totem pop ----
def gen_totem_pop(size, i, n=8):
    X, Y, R = ma.p_radial(size)
    t = i / (n - 1)
    ang = np.arctan2(Y, X)
    rad = 0.34 * (1 - 0.45 * t)
    star = ma.ss((rad * (0.4 + 0.6 * np.abs(np.cos(2 * ang))) - R) * 12)
    # zus. 4 Funken
    rng = np.random.default_rng(31)
    for k in range(4):
        fx = rng.uniform(-0.25, 0.25); fy = rng.uniform(-0.25, 0.25)
        star = np.maximum(star, ma.ss((0.05 * (1 - t) - np.sqrt((X - fx) ** 2 + (Y - fy) ** 2)) * 20))
    a = star * 255 * (1 - t * 0.8)
    # gold -> gruen Verlauf
    r = 255 * (1 - t * 0.3); g = 220 + 35 * t; b = 60 + 140 * t
    return np.stack([np.full_like(R, r), np.full_like(R, g), np.full_like(R, b), a], -1) / 255.0

# --------------------------------------------------------------- main -----
def main():
    # 1) Mace 4K + _n/_s (Maps klein rechnen, dann hochskalieren -> wenig RAM)
    base = draw_mace(256)
    n_small, s_small = maps_from(base)
    n_img = n_small.resize((FIN, FIN), Image.LANCZOS)
    s_img = s_small.resize((FIN, FIN), Image.LANCZOS)
    big = base.resize((FIN, FIN), Image.LANCZOS)
    # Detail-Noise wie im Rest des Packs
    nz = (ma.fbm(FIN, 4242, 3, 8) - 0.5) * 2 * 5.0
    arr = np.array(big).astype(np.int16)
    for c in range(3):
        arr[..., c] = np.clip(arr[..., c] + nz * 255, 0, 255)
    big = Image.fromarray(arr.astype(np.uint8), "RGBA")
    big.save(os.path.join(ITEM, "mace.png"), optimize=True)
    n_img.save(os.path.join(ITEM, "mace_n.png"), optimize=True)
    s_img.save(os.path.join(ITEM, "mace_s.png"), optimize=True)
    print("mace.png + _n/_s in 4K:", big.size, flush=True)

    # 2) Totem-Pop-Partikel (klein, gold-gruen) totem_pop_0..7
    for i in range(8):
        fr = ma.finish_frames([gen_totem_pop(64, i)], FINP)[0]
        fr.save(os.path.join(PART, f"totem_pop_{i}.png"), optimize=True)
    with open(os.path.join(PARTICLES, "totem_of_undying.json"), "w") as fh:
        json.dump({"textures": [f"minecraft:totem_pop_{i}" for i in range(7, -1, -1)]}, fh, indent=2)
    print("totem_pop_0..7 + particles/totem_of_undying.json")

    # 3) Low Mace — Modell mit kleinerem Display (Parent = vanilla)
    mace_model = {
        "parent": "minecraft:item/handheld_mace",
        "textures": {"layer0": "minecraft:item/mace"},
        "display": {
            "gui": {"rotation": [0, 0, 0], "translation": [1, 1, 0], "scale": [0.72, 0.72, 1.0]},
            "firstperson_righthand": {"scale": [0.78, 0.78, 0.78]},
            "firstperson_lefthand": {"scale": [0.78, 0.78, 0.78]},
            "thirdperson_righthand": {"scale": [0.85, 0.85, 0.85]},
            "thirdperson_lefthand": {"scale": [0.85, 0.85, 0.85]},
        },
    }
    with open(os.path.join(MODELS, "mace.json"), "w") as fh:
        json.dump(mace_model, fh, indent=2)

    # 4) Low Shield — Vanilla-Display, aber erste Person tiefer + kleiner
    shield_base = {
        "gui_light": "front",
        "textures": {"particle": "block/dark_oak_planks"},
        "display": {
            "thirdperson_righthand": {"rotation": [0, 90, 0], "translation": [10, 6, -4], "scale": [1, 1, 1]},
            "thirdperson_lefthand": {"rotation": [0, 90, 0], "translation": [10, 6, 12], "scale": [1, 1, 1]},
            "firstperson_righthand": {"rotation": [0, 180, 5], "translation": [-10, -6, -10], "scale": [0.9, 0.9, 0.9]},
            "firstperson_lefthand": {"rotation": [0, 180, 5], "translation": [10, -7, -10], "scale": [0.9, 0.9, 0.9]},
            "gui": {"rotation": [15, -25, -5], "translation": [2, 3, 0], "scale": [0.65, 0.65, 0.65]},
            "fixed": {"rotation": [0, 180, 0], "translation": [-4.5, 4.5, -5], "scale": [0.55, 0.55, 0.55]},
            "on_shelf": {"rotation": [0, 0, 0], "translation": [11, 18.5, 8.7], "scale": [1.4, 1.4, 1.4]},
            "ground": {"rotation": [0, 0, 0], "translation": [2, 4, 2], "scale": [0.25, 0.25, 0.25]},
        },
    }
    with open(os.path.join(MODELS, "shield.json"), "w") as fh:
        json.dump(shield_base, fh, indent=2)
    shield_blocking = {
        "gui_light": "front",
        "textures": {"particle": "block/dark_oak_planks"},
        "display": {
            "thirdperson_righthand": {"rotation": [45, 155, 0], "translation": [-3.49, 11, -2], "scale": [1, 1, 1]},
            "thirdperson_lefthand": {"rotation": [45, 155, 0], "translation": [11.51, 7, 2.5], "scale": [1, 1, 1]},
            "firstperson_righthand": {"rotation": [0, 180, -5], "translation": [-15, -5, -11], "scale": [1.0, 1.0, 1.0]},
            "firstperson_lefthand": {"rotation": [0, 180, -5], "translation": [5, -3, -11], "scale": [1.0, 1.0, 1.0]},
            "gui": {"rotation": [15, -25, -5], "translation": [2, 3, 0], "scale": [0.65, 0.65, 0.65]},
        },
    }
    with open(os.path.join(MODELS, "shield_blocking.json"), "w") as fh:
        json.dump(shield_blocking, fh, indent=2)

    # 5) Low Totem — kleineres Icon im GUI/Hotbar
    totem_model = {
        "parent": "minecraft:item/generated",
        "textures": {"layer0": "minecraft:item/totem_of_undying"},
        "display": {"gui": {"rotation": [0, 0, 0], "translation": [2, 2, 0], "scale": [0.72, 0.72, 1.0]}},
    }
    with open(os.path.join(MODELS, "totem_of_undying.json"), "w") as fh:
        json.dump(totem_model, fh, indent=2)
    print("models/item/{mace,shield,shield_blocking,totem_of_undying}.json geschrieben")
    print("DONE make_pvp_low")

if __name__ == "__main__":
    main()
