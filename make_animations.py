#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_animations.py — Vibe Texturepack 4K ANIMATIONEN (keine Entity-Animationen!).

Erzeugt animierte Texturen als vertikale Frame-Streifen + .png.mcmeta:
  - Fluessigkeiten: water_still/flow, lava_still/flow (kachelbares Noise, scrollend)
  - Feuer: fire_0/fire_1 (16 Frames), Nether-Portal: nether_portal (Swirl)
  - Glueh-/Puls-Bloecke: glowstone, sea_lantern, shroomlight, soul_lantern, Froglights,
    jack_o_lantern, redstone_lamp_on, magma_block, crying_obsidian, Amethyst-Familie
  - Pflanzen-Sway: kelp, kelp_plant, seagrass, tall_seagrass_*
  - Partikel (textures/particle/): Einzeldateien als Streifen+mcmeta (flame, soul_fire_flame,
    lava, bubble, flash, heart, ...) UND nummerierte Vanilla-Frames (explosion_0..15,
    big_smoke_0..11, sculk_*, geyser_*, ...) als eigene 4K-Frames.

Frames werden bei 256^2 (Blöcke) bzw. 64^2 (Partikel) prozedural gezeichnet und per
Lanczos auf 1024^2 bzw. 256^2 hochskaliert — konsistent zum Rest des 4K-Packs.
Seeded -> reproduzierbar. Nutzung: python3 make_animations.py
"""
import os, json, math
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets", "minecraft", "textures")
BLOCK = os.path.join(ROOT, "block")
ITEM = os.path.join(ROOT, "item")
PART = os.path.join(ROOT, "particle")
os.makedirs(PART, exist_ok=True)

BASE_BLOCK = 256      # Frame-Basis, wird x4 auf 1024 gebracht
FIN_BLOCK = 1024
BASE_PART = 64        # wird x4 auf 256 gebracht
FIN_PART = 256

# ---------------------------------------------------------------- noise ----
def tile_noise(size, seed, octaves=4, base=3, scroll=(0.0, 0.0)):
    """Kachelbares (nahtloses) Value-Noise via Fourier-Moden; scroll=(dx,dy) in [0,1)."""
    rng = np.random.default_rng(seed)
    x = (np.arange(size) / size + scroll[0]) % 1.0
    y = (np.arange(size) / size + scroll[1]) % 1.0
    X, Y = np.meshgrid(x, y)
    out = np.zeros((size, size), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        f = max(1, base * (2 ** o))
        for _ in range(5):
            a = int(rng.integers(0, f + 1)); b = int(rng.integers(0, f + 1))
            if a == 0 and b == 0:
                a = 1
            ph = rng.random() * 2 * np.pi
            out += amp * np.sin(2 * np.pi * (a * X + b * Y) + ph)
            tot += amp
        amp *= 0.5
    return np.clip((out / max(tot, 1e-6) + 1) / 2, 0, 1)  # 0..1

def fbm(size, seed, octaves=4, base=4):
    """Nicht-kachelbares fBm (fuer Feuer/Partikel ohne Kachelung)."""
    out = np.zeros((size, size), np.float32); amp, tot = 1.0, 0.0
    rng = np.random.default_rng(seed)
    for o in range(octaves):
        c = max(2, base * (2 ** o))
        g = rng.random((c, c)).astype(np.float32)
        n = np.array(Image.fromarray((g * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC), dtype=np.float32) / 255.0
        out += amp * n; tot += amp; amp *= 0.5
    return out / tot

def ss(t):  # smoothstep
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)

# ------------------------------------------------------------- frame I/O ----
def to_img(arr):
    return Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA")

def finish_frames(frames_base, fin, noise=0.0, seed=0):
    out = []
    nz = (fbm(fin, seed, 3, 8) - 0.5) * 2 * noise if noise > 0 else None
    for fr in frames_base:
        im = to_img(fr).resize((fin, fin), Image.LANCZOS)
        if nz is not None:
            a = np.array(im).astype(np.int16)
            for c in range(3):
                a[..., c] = np.clip(a[..., c] + nz * 255, 0, 255)
            im = Image.fromarray(a.astype(np.uint8), "RGBA")
        out.append(im)
    return out

def save_anim(frames, path, frametime, interpolate=True):
    w, h = frames[0].size
    strip = Image.new("RGBA", (w, h * len(frames)))
    for i, f in enumerate(frames):
        strip.paste(f, (0, i * h))
    strip.save(path, optimize=True)
    mc = {"animation": {"frametime": frametime}}
    if interpolate:
        mc["animation"]["interpolate"] = True
    with open(path + ".mcmeta", "w") as fh:
        json.dump(mc, fh)
    return os.path.getsize(path)

def save_single(img, path):
    img.save(path, optimize=True)

# ------------------------------------------------------- block generators ----
def gen_water(size, phase, flow, seed):
    s = 2 * phase  # Scroll
    n1 = tile_noise(size, seed, 5, 4, scroll=(s * 0.7, s * 0.3 if not flow else -s * 0.5))
    n2 = tile_noise(size, seed + 7, 4, 12, scroll=(-s * 0.5, s * 0.4))
    caustic = ss((n1 - 0.50) * 4.5) * ss((n2 - 0.44) * 3.5)  # helle Lichtkaustiken
    r = 70 + 35 * n1 + 110 * caustic
    g = 130 + 45 * n1 + 110 * caustic
    b = 195 + 40 * n1 + 60 * caustic
    a = 185 + 50 * n2
    return np.stack([r, g, b, a], -1) / 255.0

def gen_lava(size, phase, flow, seed):
    s = 1.2 * phase
    crust = tile_noise(size, seed, 5, 5, scroll=(s, -s * 0.6 if flow else s * 0.3))
    cracks = tile_noise(size, seed + 13, 5, 9, scroll=(-s * 0.8, s * 0.5))
    pulse = 0.8 + 0.35 * math.sin(phase * 2 * math.pi)
    crackmask = ss((cracks - 0.55) * 5)          # breite leuchtende Adern
    hot = ss((crust - 0.48) * 3) * crackmask     # heisse Kerne
    cg = crackmask * pulse
    r = 35 + 200 * cg + 20 * hot
    g = 18 + 125 * cg + 110 * hot
    b = 14 + 30 * cg + 45 * hot
    a = np.full((size, size), 255.0)
    return np.stack([r, g, b, a], -1) / 255.0

def gen_fire(size, i, n, seed, variant=0, low_h=1.05, color=(255, 150, 30)):
    """Feuer-Frame. Y=0 unten (Vanilla-Orientierung). low_h<1 -> 'Low Fire' (flammt nur unten)."""
    ph = i / n * 2 * math.pi
    n1 = fbm(size, seed, 4, 6)
    n2 = fbm(size, seed + 3, 3, 16)
    x = (np.arange(size) / size - 0.5) * 2
    y = 1.0 - np.arange(size) / size    # Y=0 unten .. 1 oben (Bildzeile unten = letzter Index)
    X, Y = np.meshgrid(x, y)
    wob = (n1 - 0.5) * (0.9 + Y * 0.9) + 0.15 * np.sin(ph + Y * 5)
    width = (0.75 - Y * 0.55) * (1.0 - 0.25 * variant)
    shape = ss((width - np.abs(X + wob)) * 6) * ss((low_h - Y) * 8.0) * (0.6 + 0.6 * n2)
    t = np.clip(Y + (n1 - 0.5) * 0.7, 0, 1)      # 0 unten -> 1 oben
    r = 255 * (1 - t * 0.2)
    g = color[1] * (1 - t) + 255 * (1 - t) ** 2 * 0.9
    b = color[2] * (1 - t) ** 2
    a = shape * (255 if variant == 0 else 210)
    return np.stack([np.clip(r, 0, 255), np.clip(g, 0, 255), np.clip(b, 0, 255), a], -1) / 255.0

def gen_portal(size, i, n, seed):
    ph = i / n * 2 * math.pi
    x = np.arange(size) / size - 0.5
    y = np.arange(size) / size - 0.5
    X, Y = np.meshgrid(x, y)
    R = np.sqrt(X * X + Y * Y) + 1e-5
    TH = np.arctan2(Y, X)
    swirl = np.sin(5 * TH + 8 * R * 6.28 - ph * 2) * 0.5 + 0.5
    n1 = tile_noise(size, seed, 4, 6, scroll=(0.1 * math.sin(ph), 0.1 * math.cos(ph)))
    v = swirl * 0.6 + n1 * 0.4
    r = 60 + 150 * v
    g = 15 + 40 * v
    b = 110 + 145 * v
    a = 150 + 105 * np.clip(v, 0, 1)
    edge = ss((0.72 - R) * 8)  # weicher Rand
    a = a * edge + 40 * (1 - edge)
    return np.stack([r, g, b, a], -1) / 255.0

def gen_kelp(size, i, n, seed, tall=False, top=False):
    ph = i / n * 2 * math.pi
    img = np.zeros((size, size, 4), np.float32)
    rng = np.random.default_rng(seed)
    y = np.arange(size) / size
    Y = y[None, :].repeat(size, 0)
    strand_w = 5 if not tall else 6
    x0 = np.arange(0, size, 9)
    for sx in x0:
        hgt = (0.85 + 0.15 * rng.random()) * (0.55 if not tall else 1.0)
        if top:
            hgt = 0.9
        off = np.sin(Y * 7 + ph + sx * 0.11) * (10 + 26 * Y) * (0.35 if top else 1.0)
        cx = sx + off * (0.4 if top else 1.0)
        d = np.abs(np.arange(size)[None, :].repeat(size, 0) - cx[None, :].repeat(size, 0)) if False else None
        X = np.broadcast_to(np.arange(size)[None, :], (size, size))
        dist = np.abs(X - cx[None, :])
        strand = ss((strand_w - dist) / 2.5)
        inY = ss((hgt - Y) * 8) if not top else np.ones_like(Y)
        a = strand * inY
        shade = 0.75 + 0.5 * Y + 0.2 * fbm(size, seed + int(sx), 3, 8)
        r = 45 * shade; g = 130 * shade + 40 * ss((Y - 0.7) * 4); b = 45 * shade
        img[..., 0] = np.maximum(img[..., 0], r / 255 * a)
        img[..., 1] = np.maximum(img[..., 1], g / 255 * a)
        img[..., 2] = np.maximum(img[..., 2], b / 255 * a)
        img[..., 3] = np.maximum(img[..., 3], a)
    return img

def pulse_frames(base_img, n, amp, mode="glow", seed=5):
    """base_img: PIL RGBA 1024. Erzeugt n Pulse-Frames."""
    a = np.array(base_img).astype(np.float32)
    rgb, alpha = a[..., :3], a[..., 3:4]
    lum = rgb.mean(-1, keepdims=True)
    if mode == "magma":
        mask = ss((lum - 48) / 30)          # Risse leuchten additiv auf
        glow = np.array([150, 70, 15], np.float32)[None, None, :]
    elif mode == "crying":
        mask = ss((rgb[..., 2] - rgb[..., 0] - 8) / 45)[..., None]  # lila Tropfen
        glow = np.array([110, 40, 190], np.float32)[None, None, :]
    else:
        mask = None
        glow = None
    frames = []
    for i in range(n):
        ph = 2 * math.pi * i / n
        if mode == "flicker":
            f = 1 + amp * (0.7 * math.sin(ph) + 0.3 * math.sin(ph * 2.7 + 1.3))
        else:
            f = 1 + amp * math.sin(ph)
        if mode == "twinkle":
            sp = fbm(FIN_BLOCK, seed + i, 3, 24)
            sparkle = ss((sp - 0.72) * 6) * (0.6 + 0.4 * math.sin(ph * 3 + i))
            f = (f * (1 + 0.35 * sparkle))[..., None]
        if mask is not None:
            out = rgb * (0.85 + 0.3 * math.sin(ph)) + mask * glow * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(ph)))
        else:
            out = rgb * f
        out = np.clip(out, 0, 255)
        fr = np.concatenate([out, alpha], -1).astype(np.uint8)
        frames.append(Image.fromarray(fr, "RGBA"))
    return frames

def new_lantern_base(size, seed, frame_col, core_col):
    n = fbm(size, seed, 4, 5)
    x = np.arange(size) / size - 0.5
    X, Y = np.meshgrid(x, x)
    R = np.sqrt(X * X + Y * Y) * 2
    core = ss((0.85 - R) * 3) * (0.7 + 0.3 * n)
    border = ss((R - 0.8) * 6)
    r = frame_col[0] * (1 - core) + core_col[0] * core
    g = frame_col[1] * (1 - core) + core_col[1] * core
    b = frame_col[2] * (1 - core) + core_col[2] * core
    r = r * (1 - border * 0.8); g = g * (1 - border * 0.8); b = b * (1 - border * 0.8)
    a = np.full((size, size), 255.0)
    return np.stack([r, g, b, a], -1) / 255.0

def gen_furnace_on(size, i, n, seed, base=(110, 108, 105), fire=(255, 130, 40)):
    """Ofen-Front im An-Zustand: dunkles Fenster mit animiertem Feuer-Gluehen."""
    ph = i / n * 2 * math.pi
    img = np.zeros((size, size, 4), np.float32)
    n1 = fbm(size, seed, 4, 6)
    f = 1 + (n1 - 0.5) * 0.2
    img[..., 0] = base[0] / 255 * f; img[..., 1] = base[1] / 255 * f; img[..., 2] = base[2] / 255 * f
    img[..., 3] = 1.0
    # Rahmen
    edge = np.zeros((size, size), bool)
    edge[:6, :] = edge[-6:, :] = edge[:, :6] = edge[:, -6:] = True
    img[..., :3] = np.where(edge[..., None], 0.25, img[..., :3])
    # Fenster
    x0, y0, x1, y1 = int(size*0.34), int(size*0.47), int(size*0.66), int(size*0.78)
    img[y0:y1, x0:x1, :3] = 0.06
    g = fbm(size, seed + 8, 4, 8)
    glow = ss((g - 0.38 - 0.1 * math.sin(ph)) * 4) * (0.7 + 0.3 * math.sin(ph * 2))
    gw = glow[y0:y1, x0:x1]
    img[y0:y1, x0:x1, 0] = 0.95 * gw + 0.18
    img[y0:y1, x0:x1, 1] = 0.5 * gw + 0.08
    img[y0:y1, x0:x1, 2] = 0.12 * gw + 0.04
    return img

def gen_redstone_dust(size, i, n, seed, mode="line0"):
    """Redstone-Dust animiert: line0 waagerecht, line1 senkrecht, overlay flaechig, dot Punkt."""
    ph = i / n * 2 * math.pi
    img = np.zeros((size, size, 4), np.float32)
    x = np.arange(size) / size
    X, Y = np.meshgrid(x, x)
    n1 = fbm(size, seed, 3, 12)
    pulse = 0.75 + 0.25 * math.sin(ph)
    if mode == "line0":
        m = np.abs(Y - 0.5) < 0.06
    elif mode == "line1":
        m = np.abs(X - 0.5) < 0.06
    elif mode == "dot":
        m = np.sqrt((X - 0.5) ** 2 + (Y - 0.5) ** 2) < 0.12
    else:  # overlay
        m = np.ones_like(X, bool)
    m = m & (n1 > 0.25)
    r = (1.0 * pulse + 0.2) * m
    g = (0.15 * pulse) * m
    b = (0.08 * pulse) * m
    img[..., 0] = np.clip(r, 0, 1); img[..., 1] = np.clip(g, 0, 1); img[..., 2] = np.clip(b, 0, 1)
    img[..., 3] = np.where(m, 0.9, 0.0)
    return img

def gen_campfire_log(size, i, n, seed, glow_color=(255, 140, 40)):
    """Lagerfeuer-Log mit pulsierender Glut."""
    ph = i / n * 2 * math.pi
    img = np.zeros((size, size, 4), np.float32)
    n1 = fbm(size, seed, 4, 6)
    f = 1 + (n1 - 0.5) * 0.25
    img[..., 0] = 0.42 * f; img[..., 1] = 0.28 * f; img[..., 2] = 0.16 * f
    img[..., 3] = 1.0
    # Glut an den Enden
    x = np.arange(size) / size
    X, Y = np.meshgrid(x, x)
    ends = (np.sqrt((X - 0.12) ** 2 + (Y - 0.5) ** 2) < 0.16) | (np.sqrt((X - 0.88) ** 2 + (Y - 0.5) ** 2) < 0.16)
    pulse = 0.6 + 0.4 * math.sin(ph)
    g = glow_color
    img[..., 0] = np.where(ends, g[0] / 255 * pulse + 0.1, img[..., 0])
    img[..., 1] = np.where(ends, g[1] / 255 * pulse * 0.6 + 0.05, img[..., 1])
    img[..., 2] = np.where(ends, g[2] / 255 * pulse * 0.3 + 0.03, img[..., 2])
    return img

# ------------------------------------------------------- item generators ----
def gen_pearl(size, i, n, seed=11):
    """Enderperle: dunkle Kugel mit rotierendem gruen-lila Swirl + Glanz."""
    ph = i / n * 2 * math.pi
    X, Y, R = None, None, None
    x = np.arange(size) / size - 0.5
    X, Y = np.meshgrid(x, x)
    R = np.sqrt(X * X + Y * Y) * 2
    TH = np.arctan2(Y, X)
    n1 = fbm(size, seed, 4, 6)
    swirl = np.sin(3 * TH + 6 * R * 3.14 - ph * 2) * 0.5 + 0.5
    ball = ss((0.86 - R) * 6)
    rim = ss((0.86 - R) * 6) * ss((R - 0.70) * 8)
    # Basis kraeftig dunkelviolett, Swirl gruen-lila, türkiser Rand, kleiner Glanz
    r = 0.16 + 0.10 * n1 + 0.12 * swirl + 0.10 * rim
    g = 0.05 + 0.05 * n1 + 0.48 * swirl + 0.32 * rim
    b = 0.34 + 0.10 * n1 + 0.22 * swirl + 0.42 * rim
    gl = ss((0.22 - ((X + 0.28) ** 2 + (Y + 0.28) ** 2) ** 0.5) * 8) * ball
    r += gl * 0.55; g += gl * 0.55; b += gl * 0.55
    shade = 0.85 + 0.3 * (0.5 - Y)  # Licht von oben
    a = ball * 255
    return np.stack([np.clip(r * shade, 0, 1), np.clip(g * shade, 0, 1), np.clip(b * shade, 0, 1), a / 255.0], -1)

def gen_windcharge(size, i, n, seed=23):
    """Wind Charge: heller Ball mit rotierendem Windwirbel."""
    ph = i / n * 2 * math.pi
    x = np.arange(size) / size - 0.5
    X, Y = np.meshgrid(x, x)
    R = np.sqrt(X * X + Y * Y) * 2
    TH = np.arctan2(Y, X)
    n1 = fbm(size, seed, 4, 6)
    swirl = np.sin(2 * TH - 5 * R * 3.14 + ph * 2) * 0.5 + 0.5
    arms = ss((0.5 - np.abs(np.sin(TH * 2 + ph) * 0.3 + (R - 0.45) * 2)) * 4)
    ball = ss((0.88 - R) * 6)
    base = 0.72 + 0.18 * (n1 - 0.5) * 2
    r = base - 0.10 * swirl
    g = base - 0.05 * swirl
    b = base + 0.08 * swirl + 0.06 * arms
    shade = 0.8 + 0.4 * (0.5 - Y)
    gl = ss((0.32 - ((X + 0.3) ** 2 + (Y + 0.3) ** 2) ** 0.5) * 8) * ball
    r += gl * 0.5; g += gl * 0.5; b += gl * 0.5
    a = ball * 255
    return np.stack([np.clip(r * shade, 0, 1), np.clip(g * shade, 0, 1), np.clip(b * shade, 0, 1), a / 255.0], -1)

# ---------------------------------------------------- particle generators ----
def p_radial(size):
    x = np.arange(size) / size - 0.5
    X, Y = np.meshgrid(x, x)
    return X, Y, np.sqrt(X * X + Y * Y)

def p_flame(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    ph = i / n * 2 * math.pi
    n1 = fbm(size, seed, 4, 5)
    wob = (n1 - 0.5) * (0.5 + Y + 0.5)
    h = (Y + 0.5)  # 0 unten .. 1 oben
    width = 0.42 * (1 - h * 0.85)
    shape = ss((width - np.abs(X + wob)) * 10) * ss((1.05 - h) * 3)
    t = np.clip(h + (n1 - 0.5) * 0.8, 0, 1)
    r = 255 * (1 - t * 0.15)
    g = color[1] * (1 - t) + 255 * (1 - t) ** 2 * 0.9
    b = color[2] * (1 - t) ** 2
    a = shape * 255
    return np.stack([np.clip(r, 0, 255), np.clip(g, 0, 255), np.clip(b, 0, 255), a], -1) / 255.0

def p_blob(size, i, n, color, seed, grow=0.25, fade=0.75):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    r = 0.12 + grow * t
    n1 = fbm(size, seed + i, 4, 6)
    m = ss((r + 0.12 * (n1 - 0.5) * 2 - R) * 14)
    a = m * 255 * (1 - fade * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_ring(size, i, n, color, seed, grow=0.35):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    r = 0.15 + grow * t
    th = 1.6 - 1.1 * t
    m = ss((th - np.abs(R - r)) * 22) * ss((0.62 - R) * 4)
    a = m * 255 * (1 - 0.6 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_star(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    ang = np.arctan2(Y, X)
    star = ss((0.42 * (0.35 + 0.65 * np.abs(np.cos(2 * ang))) * (1 - t * 0.5) + 0.05 * (n and 1) - R) * 10)
    a = star * 255 * (1 - t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_heart(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    s = 0.3 + 0.08 * math.sin(t * 6.28)
    hx = X / s; hy = (Y + 0.12) / s
    h = (hx ** 2 + hy ** 2 - 0.55) ** 3 - hx ** 2 * hy ** 3
    m = ss((0.02 - h) * 30)
    a = m * 255 * (1 - 0.5 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_wisp(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    ph = i / n * 2 * math.pi
    cx = 0.12 * np.sin(ph + Y * 8)
    m = ss((0.16 - np.abs(X - cx * (Y + 0.5))) * 16) * ss((1.0 - Y) * 3) * ss((Y + 0.1) * 8)
    n1 = fbm(size, seed + i, 3, 8)
    a = m * (0.6 + 0.4 * n1) * 255 * (0.5 + 0.5 * math.sin(ph))
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_swirl(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    th = np.arctan2(Y, X) + i / n * 6.28
    m = ss((0.3 - np.abs(R - 0.22 - 0.1 * np.sin(th * 3))) * 20) * ss((0.5 - R) * 6)
    a = m * 255
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_drop(size, i, n, color, seed, mode="fall"):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    if mode == "hang":
        cy, ry, rx = -0.25, 0.10 + 0.10 * t, 0.07 + 0.05 * t
    elif mode == "land":
        cy, ry, rx = 0.25, 0.05 + 0.06 * (1 - t), 0.10 + 0.22 * t
    else:
        cy, ry, rx = -0.35 + 0.7 * t, 0.16, 0.07
    d = np.sqrt(((X) / rx) ** 2 + ((Y - cy) / ry) ** 2)
    m = ss((1.0 - d) * 4)
    a = m * 255
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_petal(size, i, n, color, seed, leaf=False):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    cx = 0.25 * math.sin(t * 6.28 + seed)
    cy = 0.35 - 0.7 * t
    rot = t * 3 + seed
    xr = np.cos(rot) * (X - cx) - np.sin(rot) * (Y - cy)
    yr = np.sin(rot) * (X - cx) + np.cos(rot) * (Y - cy)
    if leaf:
        m = ss((1 - (xr / 0.16) ** 2 - (yr / 0.08) ** 2)) * 0.9
    else:
        m = ss((1 - (xr / 0.10) ** 2 - (yr / 0.07) ** 2))
    a = m * 230
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_spark(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    rng = np.random.default_rng(seed + i)
    pts = rng.random((4, 2)) * 0.6 - 0.3
    m = np.zeros_like(R)
    for a in range(3):
        p0, p1 = pts[a], pts[a + 1]
        # Distanz Punkt-Gerade
        v = p1 - p0; L2 = (v ** 2).sum() + 1e-6
        tt = np.clip(((X - p0[0]) * v[0] + (Y - p0[1]) * v[1]) / L2, 0, 1)
        d = np.sqrt((X - (p0[0] + tt * v[0])) ** 2 + (Y - (p0[1] + tt * v[1])) ** 2)
        m = np.maximum(m, ss((0.03 - d) * 30))
    a = m * 255
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_mote(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    cx = 0.2 * math.cos(t * 6.28 + seed); cy = 0.3 - 0.6 * t
    m = ss((0.09 - np.sqrt((X - cx) ** 2 + (Y - cy) ** 2)) * 16)
    a = m * 255 * (1 - 0.4 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_gas(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    n1 = fbm(size, seed + i * 3, 4, 5)
    m = ss((0.34 + 0.14 * (n1 - 0.5) * 2 - R) * 8) * (1 - 0.5 * t)
    a = m * 200
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_spray(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    img = np.zeros((size, size, 4), np.float32)
    rng = np.random.default_rng(seed)
    for k in range(7):
        cx = rng.uniform(-0.2, 0.2) + 0.1 * math.sin(t * 6.28 + k)
        cy = 0.35 - 0.75 * ((t * 1.2 + k * 0.13) % 1.0)
        r = 0.05 + 0.05 * rng.random()
        m = ss((r - np.sqrt((X - cx) ** 2 + (Y - cy) ** 2)) * 20)
        a = m * 230 * (1 - 0.5 * t)
        img[..., 3] = np.maximum(img[..., 3], a)
    for c in range(3):
        img[..., c] = np.maximum(img[..., c], color[c] / 255 * img[..., 3])
    return img

def p_arc(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    th = np.arctan2(Y, X)
    m = ss((0.10 - np.abs(R - (0.25 + 0.15 * t))) * 18) * ss((np.cos(th - t * 2.2) - 0.2) * 4)
    a = m * 240 * (1 - 0.6 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_explosion(size, i, n, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    n1 = fbm(size, seed + i, 4, 6)
    core_r = 0.10 + 0.30 * t
    core = ss((core_r - R) * 8) * (1 - t * 0.7)
    ring = ss((0.06 - np.abs(R - (0.15 + 0.35 * t) + 0.1 * (n1 - 0.5))) * 12) * (1 - t)
    a = np.clip(core * 255 + ring * 200, 0, 255) * (1 - 0.35 * t)
    heat = np.clip(1 - t * 1.6, 0, 1)
    r = np.full_like(R, 255.0)
    g = np.full_like(R, 120.0) + 135 * heat
    b = np.full_like(R, 40.0) * heat
    return np.stack([r, np.clip(g, 0, 255), np.clip(b, 0, 255), a], -1) / 255.0

def p_angry(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    m1 = ss((0.05 - np.abs(X + 0.15)) * 20) * ss((0.35 - np.abs(Y - 0.05 - 0.2 * t)) * 6)
    m2 = ss((0.05 - np.abs(X - 0.15)) * 20) * ss((0.35 - np.abs(Y - 0.05 - 0.2 * t)) * 6)
    a = np.maximum(m1, m2) * 255 * (1 - 0.5 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_note(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    cx = 0.1 * math.sin(t * 6.28); cy = 0.3 - 0.55 * t
    m = ss((0.07 - np.sqrt((X - cx) ** 2 + (Y - cy) ** 2)) * 18)
    stem = ss((0.02 - np.abs(X - cx - 0.05)) * 30) * ss((0.25 - np.abs(Y - cy - 0.12)) * 8)
    a = np.maximum(m, stem) * 255 * (1 - 0.4 * t)
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_pop(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    t = i / max(n - 1, 1)
    ring = ss((0.05 - np.abs(R - 0.28)) * 20) * (1 - t)
    frags = np.zeros_like(R)
    rng = np.random.default_rng(seed)
    for k in range(6):
        ang = rng.random() * 6.28
        rr = 0.28 + 0.12 * t
        fx, fy = rr * math.cos(ang), rr * math.sin(ang)
        frags = np.maximum(frags, ss((0.035 - np.sqrt((X - fx) ** 2 + (Y - fy) ** 2)) * 24))
    a = np.clip(ring + frags * (1 - t), 0, 1) * 255
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

def p_droplet(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    img = np.zeros((size, size, 4), np.float32)
    rng = np.random.default_rng(seed)
    for k in range(5):
        cx = rng.uniform(-0.25, 0.25); cy = 0.3 - 0.6 * ((i / n + k * 0.2) % 1)
        m = ss((0.06 - np.sqrt((X - cx) ** 2 + (Y - cy) ** 2)) * 18)
        img[..., 3] = np.maximum(img[..., 3], m * 240)
    for c in range(3):
        img[..., c] = np.maximum(img[..., c], color[c] / 255 * img[..., 3])
    return img

def p_spiral(size, i, n, color, seed):
    X, Y, R = p_radial(size)
    th = np.arctan2(Y, X)
    ph = i / n * 6.28
    m = ss((0.05 - np.abs(R - 0.05 - 0.03 * (th + ph) / 6.28 * 6)) * 20) * ss((0.4 - R) * 5)
    a = m * 255
    return np.stack([np.full_like(R, color[0]), np.full_like(R, color[1]), np.full_like(R, color[2]), a], -1) / 255.0

# ------------------------------------------------------------------ main ----
def main():
    made = []
    # --- Fluessigkeiten / Feuer / Portal / Pflanzen (Block-Streifen) ---
    block_specs = [
        ("water_still", 8, 2, True, lambda s, i, n: gen_water(s, i / n * 2 * math.pi, False, 11)),
        ("water_flow", 8, 2, True, lambda s, i, n: gen_water(s, i / n * 2 * math.pi, True, 23)),
        ("lava_still", 10, 3, True, lambda s, i, n: gen_lava(s, i / n * 2 * math.pi, False, 31)),
        ("lava_flow", 10, 3, True, lambda s, i, n: gen_lava(s, i / n * 2 * math.pi, True, 47)),
        ("fire_0", 16, 1, False, lambda s, i, n: gen_fire(s, i, n, 51, 0, low_h=0.55)),
        ("fire_1", 16, 1, False, lambda s, i, n: gen_fire(s, i, n, 67, 1, low_h=0.55)),
        ("soul_fire_0", 16, 1, False, lambda s, i, n: gen_fire(s, i, n, 83, 0, low_h=0.50, color=(90, 220, 255))),
        ("soul_fire_1", 16, 1, False, lambda s, i, n: gen_fire(s, i, n, 97, 1, low_h=0.50, color=(90, 220, 255))),
        ("furnace_front_on", 8, 2, True, lambda s, i, n: gen_furnace_on(s, i, n, 61)),
        ("blast_furnace_front_on", 8, 2, True, lambda s, i, n: gen_furnace_on(s, i, n, 62, base=(60, 60, 66), fire=(255, 170, 60))),
        ("smoker_front_on", 8, 2, True, lambda s, i, n: gen_furnace_on(s, i, n, 63, base=(95, 80, 60), fire=(255, 200, 120))),
        ("campfire_fire", 10, 1, False, lambda s, i, n: gen_fire(s, i, n, 64, 0, low_h=0.85, color=(255, 160, 40))),
        ("soul_campfire_fire", 10, 1, False, lambda s, i, n: gen_fire(s, i, n, 65, 0, low_h=0.85, color=(90, 220, 255))),
        ("campfire_log_lit", 6, 2, True, lambda s, i, n: gen_campfire_log(s, i, n, 66)),
        ("soul_campfire_log_lit", 6, 2, True, lambda s, i, n: gen_campfire_log(s, i, n, 67, glow_color=(90, 220, 255))),
        ("redstone_dust_line0", 6, 2, True, lambda s, i, n: gen_redstone_dust(s, i, n, 68, "line0")),
        ("redstone_dust_line1", 6, 2, True, lambda s, i, n: gen_redstone_dust(s, i, n, 69, "line1")),
        ("redstone_dust_overlay", 6, 2, True, lambda s, i, n: gen_redstone_dust(s, i, n, 70, "overlay")),
        ("redstone_dust_dot", 6, 2, True, lambda s, i, n: gen_redstone_dust(s, i, n, 71, "dot")),
        ("nether_portal", 12, 2, True, lambda s, i, n: gen_portal(s, i, n, 71)),
        ("kelp", 8, 2, True, lambda s, i, n: gen_kelp(s, i, n, 83)),
        ("kelp_plant", 8, 2, True, lambda s, i, n: gen_kelp(s, i, n, 89)),
        ("seagrass", 8, 2, True, lambda s, i, n: gen_kelp(s, i, n, 97, tall=False)),
        ("tall_seagrass_bottom", 8, 2, True, lambda s, i, n: gen_kelp(s, i, n, 101, tall=True)),
        ("tall_seagrass_top", 8, 2, True, lambda s, i, n: gen_kelp(s, i, n, 103, tall=True, top=True)),
    ]
    for name, n, ft, interp, gen in block_specs:
        p = os.path.join(BLOCK, name + ".png")
        if os.path.exists(p + ".mcmeta"):
            print(f"  block {name}: uebersprungen (schon animiert)")
            continue
        frames = finish_frames([gen(BASE_BLOCK, i, n) for i in range(n)], FIN_BLOCK, noise=5.0, seed=hash(name) & 0xFFFF)
        sz = save_anim(frames, p, ft, interp)
        made.append(("block", name, n, sz))
        print(f"  block {name}: {n} frames, {sz/1e6:.2f} MB")

    # --- Glueh-/Puls-Bloecke ---
    pulse_specs = [
        ("glowstone", 6, 3, 0.07, "glow"),
        ("sea_lantern", 6, 3, 0.08, "glow_new", (16, 55, 65), (110, 225, 235)),
        ("shroomlight", 6, 3, 0.08, "glow"),
        ("soul_lantern", 6, 3, 0.08, "glow"),
        ("ochre_froglight", 6, 3, 0.08, "glow"),
        ("pearlescent_froglight", 6, 3, 0.08, "glow"),
        ("verdant_froglight", 6, 3, 0.08, "glow"),
        ("jack_o_lantern", 5, 2, 0.10, "flicker"),
        ("redstone_lamp_on", 6, 3, 0.10, "glow_new", (90, 35, 30), (255, 130, 60)),
        ("magma_block", 8, 2, 0.22, "magma"),
        ("crying_obsidian", 6, 3, 0.18, "crying"),
        ("amethyst_cluster", 8, 3, 0.12, "twinkle"),
        ("large_amethyst_bud", 8, 3, 0.12, "twinkle"),
        ("medium_amethyst_bud", 8, 3, 0.12, "twinkle"),
        ("small_amethyst_bud", 8, 3, 0.12, "twinkle"),
        ("budding_amethyst", 8, 3, 0.16, "twinkle"),
    ]
    for spec in pulse_specs:
        name, n, ft, amp, mode = spec[:5]
        p = os.path.join(BLOCK, name + ".png")
        if os.path.exists(p + ".mcmeta"):
            print(f"  block {name}: uebersprungen (schon animiert)")
            continue
        if mode == "glow_new" and not os.path.exists(p):
            base = finish_frames([new_lantern_base(BASE_BLOCK, hash(name) & 0xFFFF, spec[5], spec[6])], FIN_BLOCK, noise=5.0, seed=7)[0]
        else:
            base = Image.open(p).convert("RGBA")
            if base.size != (FIN_BLOCK, FIN_BLOCK):
                base = base.resize((FIN_BLOCK, FIN_BLOCK), Image.LANCZOS)
        frames = pulse_frames(base, n, amp, mode, seed=hash(name) & 0xFFFF)
        sz = save_anim(frames, p, ft, True)
        made.append(("block", name, n, sz))
        print(f"  block {name}: {n} frames (pulse {mode}), {sz/1e6:.2f} MB")

    # statisches 4K fuer redstone_lamp (Aus-Zustand), damit on/off konsistent
    if not os.path.exists(os.path.join(BLOCK, "redstone_lamp.png")):
        base = finish_frames([new_lantern_base(BASE_BLOCK, 4242, (70, 28, 25), (120, 50, 40))], FIN_BLOCK, noise=5.0, seed=9)[0]
        save_single(base, os.path.join(BLOCK, "redstone_lamp.png"))
        made.append(("block", "redstone_lamp", 1, os.path.getsize(os.path.join(BLOCK, 'redstone_lamp.png'))))
        print("  block redstone_lamp: static 4K")

    # --- Items animiert (GUI + in der Hand): Enderperle + Wind Charge ---
    item_specs = [
        ("ender_pearl", 8, 2, True, lambda s, i, n: gen_pearl(s, i, n)),
        ("wind_charge", 12, 1, True, lambda s, i, n: gen_windcharge(s, i, n)),
    ]
    for name, n, ft, interp, gen in item_specs:
        p = os.path.join(ITEM, name + ".png")
        if os.path.exists(p + ".mcmeta"):
            print(f"  item {name}: uebersprungen (schon animiert)")
            continue
        frames = finish_frames([gen(BASE_BLOCK, i, n) for i in range(n)], FIN_BLOCK, noise=5.0, seed=hash(name) & 0xFFFF)
        sz = save_anim(frames, p, ft, interp)
        made.append(("item", name, n, sz))
        print(f"  item {name}: {n} frames (in Hand/GUI animiert), {sz/1e6:.2f} MB")

    # --- Partikel: Einzel-Streifen + mcmeta ---
    strip_specs = [
        ("flame", 12, 1, False, lambda s, i, n: p_flame(s, i, n, (255, 150, 30), 5)),
        ("soul_fire_flame", 12, 1, False, lambda s, i, n: p_flame(s, i, n, (90, 220, 255), 6)),
        ("copper_fire_flame", 12, 1, False, lambda s, i, n: p_flame(s, i, n, (90, 255, 150), 8)),
        ("lava", 6, 3, True, lambda s, i, n: p_blob(s, i, n, (255, 130, 25), 11, grow=0.2, fade=0.6)),
        ("bubble", 6, 2, True, lambda s, i, n: p_ring(s, i, n, (185, 230, 255), 13, grow=0.1)),
        ("bubble_white", 6, 2, True, lambda s, i, n: p_ring(s, i, n, (255, 255, 255), 14, grow=0.1)),
        ("flash", 4, 1, False, lambda s, i, n: p_star(s, i, n, (255, 240, 180), 15)),
        ("glow", 8, 2, True, lambda s, i, n: p_blob(s, i, n, (120, 255, 150), 17, grow=0.1, fade=0.4)),
        ("heart", 6, 2, True, lambda s, i, n: p_heart(s, i, n, (255, 60, 80), 19)),
        ("note", 8, 2, True, lambda s, i, n: p_note(s, i, n, (130, 255, 130), 21)),
        ("vibration", 6, 2, True, lambda s, i, n: p_wisp(s, i, n, (120, 220, 255), 23)),
        ("enchanted_hit", 6, 2, True, lambda s, i, n: p_star(s, i, n, (185, 125, 255), 25)),
        ("critical_hit", 6, 2, True, lambda s, i, n: p_star(s, i, n, (255, 220, 120), 27)),
        ("damage", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (255, 80, 60), 29, grow=0.2, fade=0.7)),
        ("angry", 6, 2, True, lambda s, i, n: p_angry(s, i, n, (255, 255, 255), 31)),
        ("infested", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (140, 200, 120), 33, grow=0.3, fade=0.7)),
        ("firefly", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (200, 255, 120), 35, grow=0.05, fade=0.3)),
        ("nautilus", 8, 2, True, lambda s, i, n: p_spiral(s, i, n, (150, 120, 255), 37)),
        ("shriek", 6, 2, True, lambda s, i, n: p_wisp(s, i, n, (80, 200, 220), 39)),
        ("raid_omen", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (255, 220, 80), 41, grow=0.15, fade=0.5)),
        ("trial_omen", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (80, 200, 255), 43, grow=0.15, fade=0.5)),
        ("ominous_spawning", 8, 2, True, lambda s, i, n: p_wisp(s, i, n, (70, 90, 130), 45)),
        ("vault_connection", 6, 2, True, lambda s, i, n: p_wisp(s, i, n, (255, 200, 80), 47)),
        ("sulfur_cube_goo", 6, 2, True, lambda s, i, n: p_blob(s, i, n, (255, 230, 120), 49, grow=0.25, fade=0.6)),
        ("drip_fall", 4, 2, True, lambda s, i, n: p_drop(s, i, n, (200, 220, 255), 53, "fall")),
        ("drip_hang", 3, 3, True, lambda s, i, n: p_drop(s, i, n, (200, 220, 255), 55, "hang")),
        ("drip_land", 3, 2, True, lambda s, i, n: p_drop(s, i, n, (200, 220, 255), 57, "land")),
    ]
    for name, n, ft, interp, gen in strip_specs:
        p = os.path.join(PART, name + ".png")
        if os.path.exists(p + ".mcmeta"):
            continue
        frames = finish_frames([gen(BASE_PART, i, n) for i in range(n)], FIN_PART)
        sz = save_anim(frames, p, ft, interp)
        made.append(("particle", name, n, sz))
    print(f"  particle strips: {len(strip_specs)}")

    # --- Partikel: nummerierte Vanilla-Frames (JSON animiert; wir ersetzen jeden Frame) ---
    numbered = [
        ("big_smoke", 12, 1, lambda s, i, n: p_gas(s, i, n, (110, 110, 110), 101)),
        ("bubble_pop", 5, 1, lambda s, i, n: p_pop(s, i, n, (200, 235, 255), 103)),
        ("cherry", 12, 1, lambda s, i, n: p_petal(s, i, n, (255, 170, 210), 105)),
        ("explosion", 16, 1, lambda s, i, n: p_explosion(s, i, n, 107)),
        ("glitter", 8, 1, lambda s, i, n: p_blob(s, i, n, (255, 240, 180), 109, grow=0.05, fade=0.9)),
        ("goldheart", 3, 1, lambda s, i, n: p_heart(s, i, n, (255, 210, 60), 111)),
        ("gust", 12, 2, lambda s, i, n: p_swirl(s, i, n, (230, 230, 235), 113)),
        ("small_gust", 6, 2, lambda s, i, n: p_swirl(s, i, n, (230, 230, 235), 115)),
        ("leaf", 12, 1, lambda s, i, n: p_petal(s, i, n, (90, 160, 70), 117, leaf=True)),
        ("pale_oak", 12, 1, lambda s, i, n: p_petal(s, i, n, (195, 185, 145), 119, leaf=True)),
        ("orange_poplar", 3, 1, lambda s, i, n: p_petal(s, i, n, (255, 170, 80), 121, leaf=True)),
        ("red_poplar", 2, 1, lambda s, i, n: p_petal(s, i, n, (230, 70, 60), 123, leaf=True)),
        ("yellow_poplar", 4, 1, lambda s, i, n: p_petal(s, i, n, (255, 220, 90), 125, leaf=True)),
        ("sculk_charge", 7, 1, lambda s, i, n: p_wisp(s, i, n, (80, 230, 220), 127)),
        ("sculk_charge_pop", 4, 1, lambda s, i, n: p_pop(s, i, n, (80, 230, 220), 129)),
        ("sculk_soul", 11, 1, lambda s, i, n: p_wisp(s, i, n, (40, 200, 190), 131)),
        ("geyser_base", 8, 2, lambda s, i, n: p_spray(s, i, n, (220, 240, 255), 133)),
        ("geyser_plume", 8, 2, lambda s, i, n: p_spray(s, i, n, (240, 250, 255), 135)),
        ("geyser_poof", 8, 2, lambda s, i, n: p_gas(s, i, n, (235, 245, 250), 137)),
        ("noxious_gas", 8, 2, lambda s, i, n: p_gas(s, i, n, (140, 220, 90), 139)),
        ("sonic_boom", 16, 1, lambda s, i, n: p_ring(s, i, n, (200, 230, 255), 141, grow=0.4)),
        ("spark", 8, 1, lambda s, i, n: p_spark(s, i, n, (150, 220, 255), 143)),
        ("spell", 8, 2, lambda s, i, n: p_mote(s, i, n, (170, 110, 255), 145)),
        ("splash", 4, 1, lambda s, i, n: p_droplet(s, i, n, (190, 225, 255), 147)),
        ("sweep", 8, 1, lambda s, i, n: p_arc(s, i, n, (255, 255, 255), 149)),
        ("effect", 8, 2, lambda s, i, n: p_mote(s, i, n, (200, 200, 210), 151)),
        ("generic", 8, 2, lambda s, i, n: p_mote(s, i, n, (160, 160, 160), 153)),
        ("trial_spawner_detection", 4, 2, lambda s, i, n: p_wisp(s, i, n, (90, 160, 255), 155)),
        ("trial_spawner_detection_ominous", 4, 2, lambda s, i, n: p_wisp(s, i, n, (255, 140, 60), 157)),
    ]
    pad2 = {"geyser_base", "geyser_plume", "geyser_poof", "noxious_gas"}
    total_num = 0
    for name, n, pad, gen in numbered:
        p = 2 if name in pad2 else 1
        if os.path.exists(os.path.join(PART, f"{name}_{0:0{p}d}.png")):
            print(f"  particle {name}: uebersprungen")
            continue
        for i in range(n):
            fr = finish_frames([gen(BASE_PART, i, n)], FIN_PART)[0]
            fr.save(os.path.join(PART, f"{name}_{i:0{p}d}.png"), optimize=True)
            total_num += 1
        made.append(("particle_num", name, n, 0))
    print(f"  particle nummerierte Frames: {total_num} Dateien")

    total = sum(m[3] for m in made)
    print(f"DONE: {len(made)} Animationen, zus. {total/1e6:.1f} MB neu")

if __name__ == "__main__":
    main()
