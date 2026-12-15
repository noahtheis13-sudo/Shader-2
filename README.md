# Vibe Texturepack — Full-HD (256×256) + 3D-Blöcke

Prozedural generiertes HD-Texturpaket für Minecraft Java (1.21.x, `pack_format 34`).
Vanilla-Texturen sind 16×16 — dieses Pack rendert die Kernblöcke in **256×256 („Full HD")**, 16× schärfer.

## Inhalt
- **261 Blöcke** als 256×256-Texturen (inkl. aller 16 Terracotta-/Wolle-/Beton-Farben und weiterer Familien): Stein-Familie (stone, cobblestone, mossy, stone_bricks, deepslate, bricks), Erze (coal/iron/gold/copper/redstone/lapis/diamond/emerald — jeweils als Stone- **und** Deepslate-Variante), Erdböcke (dirt, grass, sand, sandstone, gravel, clay, mud, netherrack, end_stone), Holz (alle 9 Log-/Planks-Arten), sowie obsidian, bedrock, glowstone, snow, ice, packed_ice, terracotta, white_wool, glass, oak_leaves.
- **Normal-Maps (`_n.png`) + Specular-Maps (`_s.png`)** für jeden dieser Blöcke → echter Relief-/Tiefeneffekt mit PBR-fähigen Shadern (OptiFine liest sie von Haus aus; Iris-Packs, die Normal/Specular lesen). *Hinweis: das Vibe Shaderpack ist composite-only und liest keine Normal-Maps — dafür brauchst du OptiFine oder einen PBR-Iris-Pack (z. B. BSL).*
- **3D-Block-Modelle:** `models/block/cube.json` und `cube_bottom_top.json` werden überschrieben mit einem **abgeschrägten Rahmen (Bevel)**: erhabener Rand + zurückgesetztes Zentrum pro Fläche. Dadurch sehen **alle vollen Würfelblöcke 3D** aus (alles, was cube_all/cube_column/cube_bottom_top nutzt — Stein, Erze, dirt, planks, logs, grass …). Treppen, Slabs, Pflanzen, Zaun etc. behalten die Vanilla-Form (sind keine vollen Würfel).
- Generiert mit `make_textures.py` (pure Python, keine Abhängigkeiten, seeded → reproduzierbar): `python3 make_textures.py`

## Bossbars (Wither & Enderdrache) — boss-passend gestaltet
- Shaderpacks können die Bossbar **nicht** ändern (HUD läuft nicht durch die Shader-Pipeline) —
  dafür ist dieses Resourcepack zuständig.
- Ab 1.20.2 liegen die Bars als Sprites in `assets/minecraft/textures/gui/sprites/boss_bar/` (alle **22** Vanilla-Dateien überschrieben, je 182×5):
  - **Enderdrache = PINK**, **Wither = PURPLE** (Vanilla-Vorgabe) — beide „progress"-Stil.
    Weil die Plain-Sprites pro Farbe eigene Dateien sind (`pink_*`, `purple_*` …), bekommt der Drache
    eine **magenta-rosa Glanzleiste**, der Wither eine **düster-violette** mit dunkler Kante.
  - Alle 7 Farben (blue/green/pink/purple/red/white/yellow) + Notched-Varianten (6/10/12/20, weiß → vom Spiel getönt, z. B. Raid) neu gestaltet: dunkler abgeschrägter Track, glossige Füllung mit hellem Grat.
- Legacy ≤ 1.20.1: `assets/minecraft/textures/gui/bars.png` (256×256-Atlas, weiß → getönt) ebenfalls neu.
- Generiert mit `make_bossbars.py`.

## 4K-Overlay (1024×1024)
- Extra-Pack `vibe-texturepack-4k/` (zip: **`vibe-texturepack-4k.zip`** oben im Repo): **69 wichtigste Blöcke + 41 Items in 1024×1024** (Basis 256er bicubic-hochskaliert + Detail-Noise + Unsharp; `_n`/`_s` ebenfalls 1024)
- **Aktivierung:** beide zips in `.minecraft/resourcepacks/`, dabei das **4K-Pack in der Liste OBEN** über das Basis-Pack → F3+T
- Generiert mit `make_4k.py` (Pillow/numpy)

> **Version:** `pack.mcmeta` ist auf **26.3** eingestellt (`pack_format 97` + `min/max_format 34–97`),
> auf 26.3 erscheint das Pack also **ohne Warnung**. Aeltere Versionen (1.21.x–26.2) werden ueber den
> Format-Bereich ebenfalls aktzeptiert; ≤ 1.20.1 nur mit Warnung (HUD-Sprites brauchen 1.20.2+, Bossbar-Legacy `bars.png` deckt ≤ 1.20.1 ab).

## Installation
⚠️ **Resourcepack, nicht Shaderpack!** Zip **unverändert** nach `.minecraft/resourcepacks/` legen (nicht `shaderpacks/`!).
- **Variante A (zip):** oben im Repo **`vibe-texturepack.zip`** anklicken → Raw-Datei laden → unverändert nach `.minecraft/resourcepacks/`.
- **Variante B (Ordner):** „Code → Download ZIP" entpacken → der innere Ordner `Shader-2-main` IST bereits das fertige Pack (`pack.mcmeta` + `assets/` an der Wurzel) → nach `.minecraft/resourcepacks/` verschieben und z. B. in `VibeTexturepack` umbenennen.
- Im Spiel: **Optionen → Resource Packs → Vibe Texturepack** aktivieren → „Done" (+ **F3+T** zum Neuladen). Reihenfolge: oben in der Liste = gewinnt.

## Items (HD)
- **194 Items** als 256×256-Sprites (+ `_n`/`_s`): alle 6 Werkzeug-/Rüstungs-Tiers (Holz/Stein/Eisen/Gold/Diamant/Netherite × Schwert/Spitzhacke/Axt/Schaufel/Hoe + Helm/Rüstung/Hose/Stiefel), Materialien (Erze, Ingots, Edelsteine, Redstone, Stäbe, Federn, Knochen …), Food (Apfel, Goldapfel, Brot, Steak, Keks …), Fernkampf/Misc (Bogen, Pfeil, Eimer, Schneeball, Enderauge …)
- prozedural gezeichnet + 45°-Vanilla-Diagonale, generiert mit `make_items.py`
- Item-Modelle nicht nötig: Vanilla referenziert ohnehin `item/<name>`

## Mobs / Entities (HD)
- **31 Mobs** als 4× HD (64×32 → 256×128, 64×64 → 256×256) unter `textures/entity/` (flach + Gruppen-Unterordner, doppelt schadet nicht):
  Pig, Cow, Sheep, Chicken, Creeper, Zombie, Husk, Drowned, Skeleton, Stray, Wither-Skeleton, Spider, Cave-Spider, Enderman, Endermite, Silverfish, Slime, Magma-Cube, Blaze, Ghast, Witch, Villager, Wolf, Ocelot, Cat, Parrot, Bee, Bat, Phantom, Guardian, Wither
- Strategie: Grundfarbe + Noise auf der ganzen Sheet (UV-sicher), Gesicht in die Vanilla-Kopf-Front-Region — `make_entities.py`

## HUD (Herzen / Ruestung / Essen / Hotbar) — HD, nur 1.20.2+
- `textures/gui/sprites/hud/heart/*.png` — **alle Herz-Varianten** als 36×36 (4× HD; Vanilla 9×9):
  normal/hardcore/vergiftet/withered/gefroren/absorbierend/vehicle × voll/halb/container × blinken
- `sprites/hud/armor_{empty,half,full}(_hunger).png`, `sprites/hud/food_{empty,half,full}(_hunger).png` — 36×36
- Bonus: `hotbar.png` (728×88), `hotbar_selection.png` (96×96), `experience_bar_{background,progress}.png` (728×20), `crosshair.png` (60×60), `air_bubble*.png`
- `make_hud.py`. Hinweis: ≤ 1.20.1 liegt der HUD im `icons.png`-Atlas — dort bleibt er Vanilla.

## Ruestungs-Layer (getragene Ruestung, HD)
- `textures/models/armor/<material>_layer_1.png` + `_layer_2.png` in **256×128** (Vanilla 64×32 → 4× HD)
  für leather, chainmail, iron, golden, diamond, netherite — `make_armor.py`

## GUI (Inventar & Truhe)
- `textures/gui/container/inventory.png` (256×256) — dunkles Panel + Inset-Slots, Vanilla-Slot-Layout beibehalten
- `generic_54.png` (Doppeltruhe), `dispenser.png`, `crafting_table.png`, `furnace.png` (mit Flamme/Pfeil), `hopper.png` — alles im selben dunklen Stil
- generiert/übernommen via `make_gui.py`

## Tech
- Texturen: 256×256 RGBA PNG, prozedurale Rezepte (Value-Noise/fBm, Risse, Adern, Ziegelmuster, Jahresringe, Erz-Adern) + eingebackenes Bevel (Lichtkante oben/links, Schattenkante unten/rechts).
- Normal-Maps per Sobel aus der Höhenkarte, Specular-Maps (Erze/glänzend heller).
- Modelle: 31 Elemente pro Würfel (1 innerer Kern + 6 Flächen × (4 Rahmenbalken + 1 zurückgesetzte Platte)), komplett innerhalb 0..16 → kein Z-Fighting mit Nachbarblöcken; `cullface` bleibt gesetzt, angrenzende feste Blöcke verdecken die Seitenflächen korrekt.
