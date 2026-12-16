#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_all.py — Vibe Texturepack: ALLE Vanilla-Bloecke + ALLE GUIs abdecken (HD).

Quelle: offizieller 26.3-Asset-Mirror (github.com/InventivetalentDev/minecraft-assets,
Tag 26.3) unter /tmp/va (sparse-clone). Fehlende Bloecke werden aus der Vanilla-Textur
x16 auf HD 256x256 hochskaliert (+ Detail-Noise + _n/_s via Sobel); animierte Vanilla-
Texturen (mit .png.mcmeta) bleiben als Streifen animiert (x16, mcmeta kopiert).
Fehlende GUI/Sprite-Dateien werden x4 hochskaliert (wie unsere bestehenden GUIs).
Nutzung: python3 make_all.py   (VANILLA=/tmp/va kann per Env umgebogen werden)
"""
import os, shutil, struct
import numpy as np
from PIL import Image
import make_animations as ma

ROOT = os.path.dirname(os.path.abspath(__file__))
OURS = os.path.join(ROOT, "assets", "minecraft", "textures")
VAN = os.environ.get("VANILLA", "/tmp/va/assets/minecraft/textures")
VAN_BLOCK = os.path.join(VAN, "block")
VAN_GUI = os.path.join(VAN, "gui")

HD = 256

def noise_arr(size, seed, amp=5.0):
    return (ma.fbm(size, seed, 3, 8) - 0.5) * 2 * amp

def add_noise(im, seed, amp=5.0):
    a = np.array(im).astype(np.int16)
    nz = noise_arr(im.size[0], seed, amp) * 255
    for c in range(3):
        a[..., c] = np.clip(a[..., c] + nz, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")

def sobel_maps(im):
    a = np.array(im).astype(np.float32) / 255.0
    lum = a[..., :3].mean(-1) * a[..., 3]
    gx = np.zeros_like(lum); gy = np.zeros_like(lum)
    gx[:, 1:-1] = lum[:, 2:] - lum[:, :-2]
    gy[1:-1, :] = lum[2:, :] - lum[:-2, :]
    s = 5.0
    nx, ny, nz = -gx * s, -gy * s, np.ones_like(lum)
    L = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    n = np.stack([nx / L * .5 + .5, ny / L * .5 + .5, nz / L * .5 + .5, a[..., 3]], -1)
    metal = ((a[..., 2] > a[..., 0] + 0.05) & (a[..., 3] > 0)).astype(np.float32)
    sv = (70 + 160 * metal) * a[..., 3]
    sm = np.stack([sv, sv, sv, a[..., 3]], -1)
    return (np.clip(n, 0, 1) * 255).astype(np.uint8), (np.clip(sm, 0, 1) * 255).astype(np.uint8)

def upscale(im, factor):
    w, h = im.size
    return im.resize((w * factor, h * factor), Image.LANCZOS)

def main():
    made_block = made_gui = made_mc = 0
    # ---------- Bloecke ----------
    for f in sorted(os.listdir(VAN_BLOCK)):
        if not f.endswith(".png"):
            continue
        dst = os.path.join(OURS, "block", f)
        if os.path.exists(dst):
            continue  # unsere Version gewinnt
        src = os.path.join(VAN_BLOCK, f)
        im = Image.open(src).convert("RGBA")
        w, h = im.size
        mc = os.path.exists(src + ".mcmeta")
        if mc:  # nur echte Animations-mcmeta uebernehmen (und nur bei sauberem Streifen)
            try:
                mc = '"animation"' in open(src + ".mcmeta").read() and h % w == 0
            except Exception:
                mc = False
        factor = max(1, 256 // w) if w < 256 else 1
        big = upscale(im, factor)
        if mc:
            shutil.copyfile(src + ".mcmeta", dst + ".mcmeta")
            made_mc += 1
        else:
            big = add_noise(big, hash(f) & 0xFFFF, 5.0 if big.size[0] >= 256 else 0.0)
            # _n/_s nur bei nicht-streifen, quadratischen Texturen in HD
            if h == w and not mc:
                n8, s8 = sobel_maps(big)
                Image.fromarray(n8, "RGBA").save(dst[:-4] + "_n.png", optimize=True)
                Image.fromarray(s8, "RGBA").save(dst[:-4] + "_s.png", optimize=True)
        big.save(dst, optimize=True)
        made_block += 1
    print(f"bloecke neu: {made_block} (davon animierte Streifen: {made_mc})", flush=True)

    # ---------- GUI (alle Unterordner) ----------
    for dp, _, fns in os.walk(VAN_GUI):
        rel = os.path.relpath(dp, VAN_GUI)
        for f in sorted(fns):
            if not f.endswith(".png"):
                continue
            dst = os.path.join(OURS, "gui", rel, f)
            if os.path.exists(dst):
                continue
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            im = Image.open(os.path.join(dp, f)).convert("RGBA")
            big = upscale(im, 4)
            mcpath = os.path.join(dp, f + ".mcmeta")
            if os.path.exists(mcpath):
                try:
                    if '"animation"' in open(mcpath).read() and im.size[1] % im.size[0] == 0:
                        shutil.copyfile(mcpath, dst + ".mcmeta")
                        made_mc += 1
                except Exception:
                    pass
            big.save(dst, optimize=True)
            made_gui += 1
    print(f"gui-dateien neu: {made_gui} (mcmeta gesamt kopiert: {made_mc})", flush=True)
    print(f"DONE make_all: {made_block} bloecke + {made_gui} gui neu")

if __name__ == "__main__":
    main()
