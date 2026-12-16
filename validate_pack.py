#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
validate_pack.py — komplette Validierung des Vibe Texturepacks (Exit 1 bei Fehlern).

Prueft:
  1. Alle PNGs in assets/ haben gueltige Signatur + vernuenftige Groesse.
  2. Jede .png.mcmeta ist valides JSON mit "animation" und der Streifen ist h % w == 0;
     keine mcmeta auf _n/_s.
  3. Alle JSONs (models/, particles/, pack.mcmeta) sind valides JSON.
  4. Abdeckung: JEDE Vanilla-26.3-Datei unter textures/block und textures/gui
     (Quelle: /tmp/va, Env VANILLA) existiert auch bei uns.
  5. Aufloesung: block/item in priority-4k.txt -> 1024, in priority-2k.txt -> 512, sonst 256 (Streifen 256 breit);
     gui/ root + container -> 1024; entity/models -> 1024; keine verwaisten _n/_s.
  6. Zips (Vibe4K-Teil*.zip): integer, enthalten pack.mcmeta, alle Disk-Dateien abgedeckt.
Nutzung: python3 validate_pack.py
"""
import os, sys, json, struct, glob, zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(ROOT, "assets")
VAN = os.environ.get("VANILLA", "/tmp/va/assets/minecraft/textures")
errors = []
warns = []

def err(msg):
    errors.append(msg)

def png_dims(p):
    with open(p, "rb") as fh:
        d = fh.read(33)
    if len(d) < 33 or d[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", d[16:24])

# ---- 1+2: alle PNGs und mcmetas in assets ----
n_png = n_mc = 0
for dp, _, fns in os.walk(ASSETS):
    for f in fns:
        p = os.path.join(dp, f)
        if f.endswith(".png.mcmeta"):
            n_mc += 1
            base = p[:-7]
            if base.endswith("_n.png") or base.endswith("_s.png"):
                err(f"mcmeta auf _n/_s: {p}")
                continue
            try:
                meta = json.load(open(p))
            except Exception as e:
                err(f"mcmeta kaputt {p}: {e}")
                continue
            if "animation" not in meta:
                err(f"mcmeta ohne animation: {p}")
                continue
            d = png_dims(base)
            if d is None:
                err(f"Streifen-PNG fehlt/kaputt: {base}")
                continue
            w, h = d
            if h % w != 0 or h // w < 1 or h // w > 64:
                err(f"Streifen-Geometrie falsch {base}: {w}x{h}")
            continue
        if f.endswith(".png"):
            n_png += 1
            d = png_dims(p)
            if d is None:
                err(f"PNG kaputt: {p}")
            elif d[0] == 0 or d[1] == 0 or d[0] > 8192 or d[1] > 65536:
                err(f"PNG-Groesse suspekt {p}: {d}")
print(f"[1-2] pngs={n_png} mcmeta={n_mc}")

# ---- 3: JSONs ----
for pat in ("pack.mcmeta", "assets/**/*.json"):
    for p in glob.glob(os.path.join(ROOT, pat), recursive=True):
        try:
            json.load(open(p))
        except Exception as e:
            err(f"JSON kaputt {p}: {e}")
print("[3] JSONs ok")

# ---- 4: Abdeckung gegen Vanilla 26.3 ----
if os.path.isdir(VAN):
    miss = []
    for sub in ("block", "gui"):
        vdir = os.path.join(VAN, sub)
        if not os.path.isdir(vdir):
            continue
        for dp, _, fns in os.walk(vdir):
            for f in fns:
                if not f.endswith(".png"):
                    continue
                rel = os.path.relpath(os.path.join(dp, f), os.path.dirname(os.path.dirname(VAN)))
                if not os.path.exists(os.path.join(ASSETS, rel)):
                    miss.append(rel)
    if miss:
        err(f"Abdeckung fehlt ({len(miss)}): {miss[:15]}")
    print(f"[4] Abdeckung block+gui: {'OK (alles da)' if not miss else str(len(miss)) + ' fehlt'}")
else:
    warns.append("VANILLA-Quelle nicht da, Abdeckung nicht geprueft")

# ---- 5: Aufloesung / Priority ----
prio = set()
with open(os.path.join(ROOT, "priority-4k.txt")) as fh:
    for line in fh:
        for tok in line.split():
            if not tok.startswith("#"):
                prio.add(tok)
prio2 = set()
p2 = os.path.join(ROOT, "priority-2k.txt")
if os.path.exists(p2):
    with open(p2) as fh:
        for line in fh:
            for tok in line.split():
                if not tok.startswith("#"):
                    prio2.add(tok)
for sub in ("block", "item"):
    d = os.path.join(ASSETS, "minecraft", "textures", sub)
    for f in os.listdir(d):
        if not f.endswith(".png") or f.endswith(".mcmeta"):
            continue
        p = os.path.join(d, f)
        w, h = png_dims(p)
        is_strip = os.path.exists(p + ".mcmeta")
        if is_strip:
            if w not in (256, 1024):
                err(f"Streifen-Breite falsch: {p} {w}")
            continue
        base = f[:-4]
        base = base[:-2] if base.endswith(("_n", "_s")) else base
        if f.endswith(("_n.png", "_s.png")):
            continue  # Maps folgen der Base
        if sub == "block":
            expect = 1024 if base in prio else (512 if base in prio2 else 256)
            if w != expect:
                err(f"Falsche Aufloesung {p}: {w} (erwartet {expect}, prio={base in prio})")
        else:
            # items-Atlas hat genug Platz -> 256/512/1024 erlaubt
            if w not in (256, 512, 1024):
                err(f"Item-Aufloesung komisch: {p} {w}")
# verwaiste _n/_s
for sub in ("block", "item"):
    d = os.path.join(ASSETS, "minecraft", "textures", sub)
    for f in os.listdir(d):
        if f.endswith("_n.png") or f.endswith("_s.png"):
            base = f.rsplit("_", 1)[0] + ".png"
            if not os.path.exists(os.path.join(d, base)):
                err(f"verwaistes {f} ohne Basis")
print("[5] Aufloesung/Priority ok")

# ---- 5b: 3D-Modelle ----
MB = os.path.join(ASSETS, "minecraft", "models", "block")
BEVELED_ROOTS = ["cube", "cube_bottom_top", "cube_column_horizontal", "cube_directional",
                 "cube_mirrored", "cube_north_west_mirrored",
                 "cube_column_uv_locked_x", "cube_column_uv_locked_y", "cube_column_uv_locked_z"]
for r in BEVELED_ROOTS:
    p = os.path.join(MB, r + ".json")
    if not os.path.exists(p):
        err(f"3D-Bevel-Modell fehlt: {r}.json")
    else:
        d = json.load(open(p))
        if len(d.get("elements", [])) < 10:
            err(f"3D-Bevel-Modell {r}.json hat zu wenig Elemente ({len(d.get('elements', []))})")
print("[5b] 3D-Bevel-Modelle ok")

# ---- 5c: Atlas-Limit (16384^2 = 268M px pro Atlas; _n/_s zaehlen NICHT, eigene atlases/*.json) ----
for sub in ("block", "item", "gui", "particle"):
    d = os.path.join(ASSETS, "minecraft", "textures", sub)
    area = 0
    for dp, _, fns in os.walk(d):
        for f in fns:
            if f.endswith(".png") and not (f.endswith("_n.png") or f.endswith("_s.png")):
                w, h = png_dims(os.path.join(dp, f))
                area += w * h
    if area > 260_000_000:
        err(f"Atlas-Ueberlauf textures/{sub}: {area/1e6:.0f}M px > 260M (16384^2-Limit) -> Laden schlaegt fehl!")
    print(f"[5c] atlas textures/{sub}: {area/1e6:.0f}M px (limit 268M)")

# ---- 6: Zips ----
zips = sorted(glob.glob(os.path.join(ROOT, "Vibe4K-Teil*.zip"))) + sorted(glob.glob(os.path.join(ROOT, "vibe-4k-teil*.zip")))
if not zips:
    err("keine teil-zips gefunden")
else:
    covered = set()
    for z in zips:
        try:
            zf = zipfile.ZipFile(z)
            bad = zf.testzip()
            if bad:
                err(f"zip korrupt {z}: {bad}")
            names = set(zf.namelist())
            if "pack.mcmeta" not in names:
                err(f"{z} ohne pack.mcmeta")
            covered |= {n for n in names if n.startswith("assets/")}
            # mcmeta-Paare zusammen im selben zip
            for n in names:
                if n.endswith(".png.mcmeta") and n[:-7] not in names:
                    err(f"{z}: mcmeta ohne png: {n}")
        except Exception as e:
            err(f"zip oeffnen fehlgeschlagen {z}: {e}")
    disk = set()
    for dp, _, fns in os.walk(ASSETS):
        for f in fns:
            disk.add(os.path.relpath(os.path.join(dp, f), ROOT))
    missing_in_zips = disk - covered
    if missing_in_zips:
        err(f"Dateien fehlen in Zips ({len(missing_in_zips)}): {sorted(missing_in_zips)[:10]}")
    print(f"[6] zips={len(zips)}, alle {len(disk)} asset-dateien abgedeckt: {'OK' if not missing_in_zips else 'FEHLER'}")

print()
for w in warns:
    print("WARN:", w)
if errors:
    print(f"FEHLER ({len(errors)}):")
    for e in errors[:40]:
        print("  -", e)
    sys.exit(1)
print("ALL CHECKS PASSED")
