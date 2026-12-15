# Vibe Texturepack — Full-HD (256×256) + 3D-Blöcke

Prozedural generiertes HD-Texturpaket für Minecraft Java (1.21.x, `pack_format 34`).
Vanilla-Texturen sind 16×16 — dieses Pack rendert die Kernblöcke in **256×256 („Full HD")**, 16× schärfer.

## Inhalt
- **56 Kernblöcke** als 256×256-Texturen: Stein-Familie (stone, cobblestone, mossy, stone_bricks, deepslate, bricks), Erze (coal/iron/gold/copper/redstone/lapis/diamond/emerald — jeweils als Stone- **und** Deepslate-Variante), Erdböcke (dirt, grass, sand, sandstone, gravel, clay, mud, netherrack, end_stone), Holz (alle 9 Log-/Planks-Arten), sowie obsidian, bedrock, glowstone, snow, ice, packed_ice, terracotta, white_wool, glass, oak_leaves.
- **Normal-Maps (`_n.png`) + Specular-Maps (`_s.png`)** für jeden dieser Blöcke → echter Relief-/Tiefeneffekt mit PBR-fähigen Shadern (OptiFine liest sie von Haus aus; Iris-Packs, die Normal/Specular lesen). *Hinweis: das Vibe Shaderpack ist composite-only und liest keine Normal-Maps — dafür brauchst du OptiFine oder einen PBR-Iris-Pack (z. B. BSL).*
- **3D-Block-Modelle:** `models/block/cube.json` und `cube_bottom_top.json` werden überschrieben mit einem **abgeschrägten Rahmen (Bevel)**: erhabener Rand + zurückgesetztes Zentrum pro Fläche. Dadurch sehen **alle vollen Würfelblöcke 3D** aus (alles, was cube_all/cube_column/cube_bottom_top nutzt — Stein, Erze, dirt, planks, logs, grass …). Treppen, Slabs, Pflanzen, Zaun etc. behalten die Vanilla-Form (sind keine vollen Würfel).
- Generiert mit `make_textures.py` (pure Python, keine Abhängigkeiten, seeded → reproduzierbar): `python3 make_textures.py`

## Installation
⚠️ **Resourcepack, nicht Shaderpack!** Zip **unverändert** nach `.minecraft/resourcepacks/` legen (nicht `shaderpacks/`!).
- Direkt aus GitHub: oben im Repo **`vibe-texturepack.zip`** anklicken → Raw-Datei laden → in `resourcepacks/` verschieben. (GitHubs „Download ZIP" würde wieder einen Extra-Ordner `Shader-2-main/` drumlegen — beim Resourcepack ist das egal, weil die zip im Repo schon korrekt strukturiert ist.)
- Im Spiel: **Optionen → Resource Packs → Vibe Texturepack** → Pfeil nach rechts (aktivieren), „Done".
- Reihenfolge mit anderen Texturpacks: oben in der Liste = gewinnt.

## Tech
- Texturen: 256×256 RGBA PNG, prozedurale Rezepte (Value-Noise/fBm, Risse, Adern, Ziegelmuster, Jahresringe, Erz-Adern) + eingebackenes Bevel (Lichtkante oben/links, Schattenkante unten/rechts).
- Normal-Maps per Sobel aus der Höhenkarte, Specular-Maps (Erze/glänzend heller).
- Modelle: 31 Elemente pro Würfel (1 innerer Kern + 6 Flächen × (4 Rahmenbalken + 1 zurückgesetzte Platte)), komplett innerhalb 0..16 → kein Z-Fighting mit Nachbarblöcken; `cullface` bleibt gesetzt, angrenzende feste Blöcke verdecken die Seitenflächen korrekt.
