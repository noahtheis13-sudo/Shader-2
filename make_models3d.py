#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make_models3d.py — ALLE vollen Wuerfel-Bloecke bekommen das 3D-Bevel-Modell.

Vanilla-Elternkette: die meisten Wuerfel-Modelle erben von block/cube oder
block/cube_bottom_top — die ueberschreiben wir bereits mit Bevel (31 Elemente).
Die wenigen standalone-Wurzeln (parent = block/block oder keiner) ueberschreiben wir
hier ebenso, indem wir unsere Bevel-Elemente aus cube.json mit den Vanilla-Textures
der jeweiligen Wurzel kombinieren:
  cube_column_horizontal, cube_directional, cube_mirrored, cube_north_west_mirrored,
  cube_column_uv_locked_x/y/z
Damit erbt JEDER cube-basierte Block das 3D-Bevel. Treppen/Slabs/Pflanzen etc. sind
keine vollen Wuerfel und bleiben Vanilla-Form (ihre Texturen haben aber gebackenes Bevel).
Nutzung: python3 make_models3d.py   (VANILLA=/tmp/va ...)
"""
import os, json

ROOT = os.path.dirname(os.path.abspath(__file__))
OURS_MODELS = os.path.join(ROOT, "assets", "minecraft", "models", "block")
VAN_MODELS = os.path.join(os.environ.get("VANILLA", "/tmp/va/assets/minecraft"), "models", "block")
os.makedirs(OURS_MODELS, exist_ok=True)

ROOTS = ["cube_column_horizontal", "cube_directional", "cube_mirrored", "cube_north_west_mirrored",
         "cube_column_uv_locked_x", "cube_column_uv_locked_y", "cube_column_uv_locked_z"]

def load(path):
    with open(path) as fh:
        return json.load(fh)

def main():
    bevel = load(os.path.join(OURS_MODELS, "cube.json"))
    elements = bevel["elements"]
    assert len(elements) == 31, "cube.json Bevel hat nicht 31 Elemente?"
    for name in ROOTS:
        vp = os.path.join(VAN_MODELS, name + ".json")
        if not os.path.exists(vp):
            print("  vanilla fehlt:", name)
            continue
        van = load(vp)
        out = {"parent": "minecraft:block/block", "elements": elements}
        if van.get("textures"):
            out["textures"] = van["textures"]
        op = os.path.join(OURS_MODELS, name + ".json")
        with open(op, "w") as fh:
            json.dump(out, fh, indent=2)
        print(f"  override {name}.json (textures={list((van.get('textures') or {}).keys())})")

    # ---- Analyse: welche Vanilla-Blockmodelle erben NICHT von unseren Bevel-Wurzeln? ----
    def chain(name, seen=None):
        seen = seen or set()
        if name in seen or not name:
            return []
        seen.add(name)
        # unsere Override gewinnt
        op = os.path.join(OURS_MODELS, name + ".json")
        vp = os.path.join(VAN_MODELS, name + ".json")
        src = op if os.path.exists(op) else (vp if os.path.exists(vp) else None)
        if src is None:
            return [name]
        p = load(src).get("parent")
        if not p:
            return [name]
        p = p.split(":", 1)[1] if ":" in p else p
        p = p.replace("block/", "")
        return [name] + chain(p, seen)

    ours_roots = {"cube", "cube_bottom_top"} | set(ROOTS)
    covered, not_covered = [], []
    for f in sorted(os.listdir(VAN_MODELS)):
        if not f.endswith(".json"):
            continue
        name = f[:-5]
        c = chain(name)
        if any(x in ours_roots for x in c):
            covered.append(name)
        else:
            not_covered.append(name)
    print(f"\nVanilla-Blockmodelle gesamt: {len(covered) + len(not_covered)}")
    print(f"  erben 3D-Bevel (ueber cube/cube_bottom_top/roots): {len(covered)}")
    print(f"  NICHT beveled ({len(not_covered)}): {not_covered[:25]}{' ...' if len(not_covered) > 25 else ''}")
    print("DONE make_models3d")

if __name__ == "__main__":
    main()
