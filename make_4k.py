#!/usr/bin/env python3
"""Vibe Texturepack - 4K-Overlay (1024x1024) fuer die wichtigsten Texturen.

Erzeugt vibe-texturepack-4k/ (eigenes kleines Pack): pack.mcmeta + pack.png + assets/...
mit 1024x1024-Versionen der Kern-Bloecke/-Items (Basis: die 256er aus dem Hauptpack,
bicubic hochskaliert + feines Detail-Noise + leichter Unsharp, damit es nicht plastisch wirkt).
_n/_s werden auf 1024 hochskaliert.

Aktivierung: BEIDE Packs in resourcepacks, 4K-Pack OBEN in der Liste (ueber dem Basis-Pack).
"""
import json, os, random
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(ROOT, "assets", "minecraft", "textures")
DST = os.path.join(ROOT, "vibe-texturepack-4k")
DSTTEX = os.path.join(DST, "assets", "minecraft", "textures")
os.makedirs(DSTTEX, exist_ok=True)

K = 4          # 256 -> 1024
OUT = 256 * K  # 1024

BLOCKS = [
    "stone", "cobblestone", "mossy_cobblestone", "stone_bricks", "bricks", "dirt",
    "grass_block_top", "grass_block_side", "sand", "sandstone", "gravel", "deepslate",
    "oak_planks", "spruce_planks", "birch_planks", "dark_oak_planks", "jungle_planks",
    "acacia_planks", "mangrove_planks", "cherry_planks", "bamboo_planks",
    "oak_log", "oak_log_top", "coal_ore", "iron_ore", "gold_ore", "copper_ore",
    "redstone_ore", "lapis_ore", "diamond_ore", "emerald_ore",
    "deepslate_coal_ore", "deepslate_iron_ore", "deepslate_gold_ore", "deepslate_copper_ore",
    "deepslate_redstone_ore", "deepslate_lapis_ore", "deepslate_diamond_ore", "deepslate_emerald_ore",
    "netherrack", "end_stone", "obsidian", "glowstone", "glass", "oak_leaves", "snow",
    "clay", "terracotta", "white_wool", "quartz_block", "netherite_block", "amethyst_block",
    "copper_block", "honeycomb_block", "slime_block", "pumpkin_side", "jack_o_lantern",
    "melon_side", "sponge", "basalt_side", "blackstone", "nether_bricks", "purpur_block",
    "bone_block_side", "lantern", "chain", "iron_bars", "tuff", "calcite",
]
ITEMS = [
    "diamond_sword", "diamond_pickaxe", "diamond_axe", "diamond_shovel", "diamond_hoe",
    "diamond_helmet", "diamond_chestplate", "diamond_leggings", "diamond_boots",
    "iron_sword", "iron_helmet", "iron_chestplate", "iron_leggings", "iron_boots",
    "netherite_sword", "netherite_helmet", "netherite_chestplate", "netherite_leggings", "netherite_boots",
    "diamond", "emerald", "iron_ingot", "gold_ingot", "netherite_ingot", "coal", "redstone",
    "apple", "golden_apple", "bread", "cooked_beef", "bow", "arrow", "ender_pearl",
    "shield", "totem_of_undying", "elytra", "trident", "crossbow", "fishing_rod", "clock", "compass",
]

def detail_noise(seed, size):
    """Zwei Noise-Oktaven (grob + fein) als -1..1 Feld."""
    rs = np.random.RandomState(seed)
    out = np.zeros((size, size), dtype=np.float32)
    for cells, amp in ((size // 16, 1.0), (size // 48, 0.55), (size // 128, 0.3)):
        small = rs.rand(cells, cells).astype(np.float32)
        img = Image.fromarray((small * 255).astype(np.uint8), "L").resize((size, size), Image.BICUBIC)
        out += (np.asarray(img).astype(np.float32) / 255.0 - 0.5) * 2.0 * amp
    return out

def upscale_4k(src_path, dst_path, detail=True, seed=0):
    im = Image.open(src_path).convert("RGBA")
    im = im.resize((OUT, OUT), Image.LANCZOS)          # schaerfer als bicubic
    if detail:
        arr = np.asarray(im).astype(np.float32)
        n = detail_noise(seed, OUT)
        alpha = (arr[:, :, 3:4] / 255.0)
        add = (n[:, :, None] * 20.0) * alpha            # Detail nur auf sichtbaren Pixeln
        arr[:, :, :3] = np.clip(arr[:, :, :3] + add, 0, 255)
        im = Image.fromarray(arr.astype(np.uint8), "RGBA")
        im = im.filter(ImageFilter.UnsharpMask(radius=2, percent=90, threshold=2))
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    im.save(dst_path, optimize=True)

def process(kind, names):
    n = 0
    for name in names:
        src = os.path.join(SRC, kind, name + ".png")
        if not os.path.exists(src):
            print(f"  skip (fehlt): {kind}/{name}")
            continue
        upscale_4k(src, os.path.join(DSTTEX, kind, name + ".png"), detail=True, seed=hash(name) & 0xFFFF)
        for suf in ("_n", "_s"):
            sp = os.path.join(SRC, kind, name + suf + ".png")
            if os.path.exists(sp):
                upscale_4k(sp, os.path.join(DSTTEX, kind, name + suf + ".png"), detail=False)
        n += 1
    print(f"{kind}: {n} @ {OUT}x{OUT} (+_n/_s)")

process("block", BLOCKS)
process("item", ITEMS)

# pack.mcmeta + pack.png + README fuer das 4K-Pack
with open(os.path.join(DST, "pack.mcmeta"), "w") as f:
    json.dump({"pack": {"pack_format": 34,
                        "description": "Vibe Texturepack 4K-Overlay - 1024x1024 Kern-Texturen (ueber das Basis-Pack legen)"}}, f, indent=2)
import shutil
shutil.copyfile(os.path.join(ROOT, "pack.png"), os.path.join(DST, "pack.png"))
with open(os.path.join(DST, "README.md"), "w", encoding="utf-8") as f:
    f.write("""# Vibe Texturepack — 4K-Overlay (1024×1024)

Nur die wichtigsten Blöcke/Items in **1024×1024** (Basis 256×256 → bicubic + Detail-Noise + Unsharp).

**Aktivierung:** beide zips in `.minecraft/resourcepacks/` — `vibe-texturepack.zip` (Basis) UND
`vibe-texturepack-4k.zip` (dieses), dabei das **4K-Pack in der Liste OBEN** (höhere Priorität).
Im Spiel: Optionen → Resource Packs → beide aktivieren → Done → F3+T.

Generiert mit `make_4k.py` (Pillow/numpy) aus den 256ern des Hauptpacks.
""")
print("4k pack: pack.mcmeta + pack.png + README.md")
print("DONE")
